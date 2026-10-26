import 'dart:async';
import 'package:flutter/material.dart';
import 'local_ai_commands/commands.dart';
import 'natural_language_settings.dart';
import 'local_ai_needle/needle.dart';
import 'local_ai_whistle/whistle.dart';

class SettingsPanel extends StatefulWidget {
  const SettingsPanel({
    super.key,
    required this.commands,
    required this.read,
    required this.manualWrite,
  });
  final SettingsCommands commands;
  final Map<String, Object> Function() read;
  final SettingsWriter manualWrite;
  @override
  State<SettingsPanel> createState() => _SettingsPanelState();
}

class _SettingsPanelState extends State<SettingsPanel>
    with WidgetsBindingObserver {
  final text = TextEditingController();
  SettingsPreview? preview;
  bool busy = false;
  String? message;
  int request = 0;
  final needle = NeedleInterpreter();
  final whistle = WhistleTranscriber();
  String? needleProblem = 'Checking model availability…';
  String? whistleProblem = 'Checking model availability…';
  bool useNeedle = false, recording = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.commands.useInterpreter(RuleInterpreter());
    checkModels();
  }

  Future<void> checkModels() async {
    final problems = await Future.wait([
      needle.availabilityProblem(),
      whistle.availabilityProblem(),
    ]);
    if (mounted) {
      setState(() {
        needleProblem = problems[0];
        whistleProblem = problems[1];
      });
    }
  }

  Future<void> voice() async {
    if (!recording) {
      await whistle.start();
      if (mounted) setState(() => recording = true);
    } else {
      setState(() => recording = false);
      final id = request;
      final transcript = await whistle.transcribe();
      if (mounted && id == request) {
        setState(() {
          text.text = transcript;
          preview = null;
          widget.commands.cancel();
          message = 'Review the transcript, then tap Preview.';
        });
      }
    }
  }

  Future<void> run(Future<void> Function() action) async {
    final id = ++request;
    setState(() {
      busy = true;
      message = null;
    });
    try {
      await action();
    } catch (error) {
      if (mounted && id == request) setState(() => message = error.toString());
    } finally {
      if (mounted && id == request) setState(() => busy = false);
    }
  }

  void cancel() {
    if (widget.commands.isWriting) return;
    request++;
    widget.commands.cancel();
    needle.cancel();
    unawaited(whistle.cancel().catchError((Object _) {}));
    setState(() {
      recording = false;
      preview = null;
      busy = false;
      message = 'Canceled. No settings changed.';
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    request++;
    widget.commands.cancel();
    needle.cancel();
    unawaited(whistle.cancel().catchError((Object _) {}));
    text.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && mounted) cancel();
  }

  @override
  Widget build(BuildContext context) {
    final current = widget.read();
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          24,
          16,
          24,
          MediaQuery.viewInsetsOf(context).bottom + 24,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Controller settings', style: TextStyle(fontSize: 24)),
            const Text(
              'Settings stay on this tablet. Every command needs a preview and confirmation.',
            ),
            DropdownButton<bool>(
              value: useNeedle,
              items: [
                const DropdownMenuItem(
                  value: false,
                  child: Text('Rule interpreter'),
                ),
                DropdownMenuItem(
                  value: true,
                  enabled: needleProblem == null,
                  child: const Text('Needle3 local model'),
                ),
              ],
              onChanged: busy || recording
                  ? null
                  : (value) {
                      setState(() {
                        useNeedle = value!;
                        preview = null;
                      });
                      widget.commands.useInterpreter(
                        useNeedle ? needle : RuleInterpreter(),
                      );
                    },
            ),
            if (needleProblem != null) Text('Needle3: $needleProblem'),
            if (whistleProblem != null) Text('Whistle: $whistleProblem'),
            Wrap(
              spacing: 12,
              children: [
                if (needleProblem?.contains('has not been downloaded') == true)
                  OutlinedButton(
                    onPressed: busy || recording
                        ? null
                        : () => run(() async {
                            await needle.installModel();
                            await checkModels();
                          }),
                    child: const Text('Download Needle3 (~35 MB)'),
                  ),
                if (whistleProblem?.contains('has not been downloaded') == true)
                  OutlinedButton(
                    onPressed: busy || recording
                        ? null
                        : () => run(() async {
                            await whistle.installModel();
                            await checkModels();
                          }),
                    child: const Text('Download Whistle (~17 MB)'),
                  ),
                OutlinedButton.icon(
                  onPressed: busy || whistleProblem != null
                      ? null
                      : () => run(voice),
                  icon: Icon(recording ? Icons.stop : Icons.mic),
                  label: Text(
                    recording
                        ? 'Stop and transcribe'
                        : 'Record command (max 30s)',
                  ),
                ),
              ],
            ),
            if (recording)
              const Text(
                'Microphone recording. Tap Stop and transcribe or Cancel.',
              ),
            for (final setting in settingsRegistry)
              Row(
                children: [
                  Expanded(child: Text(setting.label)),
                  if (setting.kind == SettingKind.choice)
                    DropdownButton<String>(
                      value: current[setting.id] as String,
                      items: setting.choices
                          .map(
                            (v) => DropdownMenuItem(value: v, child: Text(v)),
                          )
                          .toList(),
                      onChanged: busy || recording
                          ? null
                          : (value) => run(() async {
                              await widget.manualWrite({
                                ...widget.read(),
                                setting.id: value!,
                              });
                              if (mounted) setState(() => preview = null);
                            }),
                    )
                  else ...[
                    IconButton(
                      tooltip: 'Decrease ${setting.label}',
                      onPressed:
                          busy || recording || (current[setting.id] as int) <= 0
                          ? null
                          : () => run(() async {
                              await widget.manualWrite({
                                ...widget.read(),
                                setting.id: (current[setting.id] as int) - 1,
                              });
                              if (mounted) setState(() => preview = null);
                            }),
                      icon: const Icon(Icons.remove),
                    ),
                    Text('${current[setting.id]}%'),
                    IconButton(
                      tooltip: 'Increase ${setting.label}',
                      onPressed:
                          busy ||
                              recording ||
                              (current[setting.id] as int) >= 30
                          ? null
                          : () => run(() async {
                              await widget.manualWrite({
                                ...widget.read(),
                                setting.id: (current[setting.id] as int) + 1,
                              });
                              if (mounted) setState(() => preview = null);
                            }),
                      icon: const Icon(Icons.add),
                    ),
                  ],
                ],
              ),
            const Divider(),
            TextField(
              controller: text,
              enabled: !busy && !recording,
              maxLength: 300,
              decoration: const InputDecoration(
                labelText: 'Describe a settings change',
                hintText:
                    'set layout to simple-rpg and increase left deadzone a little',
              ),
              onChanged: (_) {
                widget.commands.cancel();
                setState(() => preview = null);
              },
            ),
            const Text(
              'Examples: set layout to full • set right deadzone to 12% • decrease left deadzone a little\nJoin commands with “ and ”. Deadzone range: 0–30%; a little = 1 percentage point.',
            ),
            Wrap(
              spacing: 12,
              children: [
                FilledButton(
                  onPressed: busy || recording
                      ? null
                      : () => run(() async {
                          final id = request;
                          final result = await widget.commands.preview(
                            text.text,
                          );
                          if (mounted && id == request) {
                            setState(() => preview = result);
                          }
                        }),
                  child: Text(busy ? 'Working…' : 'Preview'),
                ),
                TextButton(onPressed: cancel, child: const Text('Cancel')),
                TextButton(
                  onPressed: busy || recording || !widget.commands.canUndo
                      ? null
                      : () => run(() async {
                          await widget.commands.undo();
                          if (mounted) {
                            setState(() {
                              preview = null;
                              message = 'Previous settings restored.';
                            });
                          }
                        }),
                  child: const Text('Undo last change'),
                ),
              ],
            ),
            if (preview != null) ...[
              const Text('Review changes (current → proposed)'),
              for (final setting in settingsRegistry)
                if (preview!.before[setting.id] != preview!.after[setting.id])
                  Text(
                    '${setting.label}: ${preview!.before[setting.id]} → ${preview!.after[setting.id]}',
                  ),
              FilledButton(
                onPressed: busy || recording
                    ? null
                    : () => run(() async {
                        await widget.commands.confirm(preview!);
                        if (mounted) {
                          setState(() {
                            preview = null;
                            message = 'Settings applied.';
                          });
                        }
                      }),
                child: const Text('Confirm changes'),
              ),
            ],
            if (message != null)
              Text(message!, key: const Key('settings-message')),
          ],
        ),
      ),
    );
  }
}
