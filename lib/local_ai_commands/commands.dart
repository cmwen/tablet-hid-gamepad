import 'dart:async';

/// Typed, app-owned capabilities. Interpreters can only propose these calls.
enum SettingKind { choice, percentage }

enum Operation { set, increase, decrease }

class SettingDefinition {
  const SettingDefinition(
    this.id,
    this.label,
    this.kind, {
    this.choices = const [],
    this.description = '',
    this.requiresConfirmation = true,
    this.supportsUndo = true,
    this.minimum = 0,
    this.maximum = 30,
    this.relativeStep = 1,
  });
  final String id;
  final String label;
  final String description;
  final bool requiresConfirmation, supportsUndo;
  final SettingKind kind;
  final List<String> choices;
  final int minimum, maximum, relativeStep;
  bool accepts(Object value) => kind == SettingKind.choice
      ? value is String && choices.contains(value)
      : value is int && value >= minimum && value <= maximum;
}

class SettingCall {
  const SettingCall(this.setting, this.operation, [this.value]);
  final String setting;
  final Operation operation;
  final Object? value;
}

class Interpretation {
  const Interpretation(this.calls, {this.confidence = 1});
  final List<SettingCall> calls;
  final double confidence;
}

abstract interface class CommandInterpreter {
  Future<Interpretation> interpret(
    String text,
    List<SettingDefinition> availableTools,
  );
}

class CommandFailure implements Exception {
  const CommandFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

class SettingsPreview {
  SettingsPreview._(
    Map<String, Object> before,
    Map<String, Object> after,
    this.revision,
  ) : before = Map.unmodifiable(before),
      after = Map.unmodifiable(after);
  final Map<String, Object> before;
  final Map<String, Object> after;
  final int revision;
}

bool sameSettings(Map<String, Object> a, Map<String, Object> b) =>
    a.length == b.length && a.entries.every((e) => b[e.key] == e.value);

typedef SettingsWriter = Future<void> Function(Map<String, Object> values);

class SettingsCommands {
  SettingsCommands({
    required this.read,
    required this.write,
    required this.interpreter,
    this.timeout = const Duration(seconds: 10),
    required this.registry,
  });
  final Map<String, Object> Function() read;
  final SettingsWriter write;
  CommandInterpreter interpreter;
  final Duration timeout;
  final List<SettingDefinition> registry;
  int _generation = 0;
  int _revision = 0;
  bool _writing = false;
  SettingsPreview? _undo;

  void useInterpreter(CommandInterpreter next) {
    cancel();
    interpreter = next;
  }

  void cancel() {
    _generation++;
    _revision++;
  }

  void changed() {
    _revision++;
    cancel();
    _undo = null;
  }

  Future<SettingsPreview> preview(String text) async {
    final generation = ++_generation;
    final revision = ++_revision;
    final before = Map<String, Object>.from(read());
    Interpretation result;
    try {
      result = await interpreter.interpret(text, registry).timeout(timeout);
    } on TimeoutException {
      throw const CommandFailure(
        'Interpretation timed out. No settings changed.',
      );
    } catch (error) {
      if (error is CommandFailure) rethrow;
      throw const CommandFailure('Interpreter failed. No settings changed.');
    }
    if (generation != _generation ||
        revision != _revision ||
        !sameSettings(before, read())) {
      throw const CommandFailure(
        'Request canceled or settings changed. Preview again.',
      );
    }
    if (!result.confidence.isFinite ||
        result.confidence < .9 ||
        result.confidence > 1 ||
        result.calls.isEmpty ||
        result.calls.length > registry.length) {
      throw const CommandFailure(
        'Uncertain or invalid proposal. No settings changed.',
      );
    }
    final after = Map<String, Object>.from(before);
    final used = <String>{};
    for (final call in result.calls) {
      final definitions = registry.where((s) => s.id == call.setting);
      if (definitions.isEmpty || !used.add(call.setting)) {
        throw const CommandFailure('Unknown or duplicate setting.');
      }
      final definition = definitions.single;
      Object? next = call.value;
      if (call.operation != Operation.set) {
        if (definition.kind != SettingKind.percentage ||
            call.value != null ||
            before[call.setting] is! int) {
          throw const CommandFailure('Invalid relative operation.');
        }
        next =
            (before[call.setting] as int) +
            (call.operation == Operation.increase
                ? definition.relativeStep
                : -definition.relativeStep);
      }
      if (next == null || !definition.accepts(next)) {
        throw const CommandFailure(
          'Value outside the allowed setting constraints.',
        );
      }
      after[call.setting] = next;
    }
    if (sameSettings(before, after)) {
      throw const CommandFailure('Settings are already at those values.');
    }
    return SettingsPreview._(before, after, revision);
  }

  Future<void> confirm(SettingsPreview preview) async {
    if (_writing ||
        preview.revision != _revision ||
        !sameSettings(preview.before, read())) {
      throw const CommandFailure('Preview is stale. Preview again.');
    }
    _writing = true;
    try {
      await write(preview.after);
      _revision++;
      _generation++;
      _undo =
          registry
              .where((s) => preview.before[s.id] != preview.after[s.id])
              .every((s) => s.supportsUndo)
          ? SettingsPreview._(preview.after, preview.before, _revision)
          : null;
    } finally {
      _writing = false;
    }
  }

  bool get isWriting => _writing;

  bool get canUndo => _undo != null && sameSettings(_undo!.before, read());
  Future<void> undo() async {
    final undo = _undo;
    if (undo == null) throw const CommandFailure('Nothing to undo.');
    await confirm(SettingsPreview._(undo.before, undo.after, _revision));
    _undo = null;
  }
}
