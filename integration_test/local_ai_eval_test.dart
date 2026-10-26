import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tablet_hid_gamepad/local_ai_commands/commands.dart';
import 'package:tablet_hid_gamepad/local_ai_needle/needle.dart';
import 'package:tablet_hid_gamepad/local_ai_needle/runtime.dart';
import 'package:tablet_hid_gamepad/natural_language_settings.dart';
import 'package:tablet_hid_gamepad/local_ai_whistle/whistle.dart';

class RecordingInterpreter implements CommandInterpreter {
  RecordingInterpreter(this.delegate);
  final CommandInterpreter delegate;
  Interpretation? result;
  Object? error;

  @override
  Future<Interpretation> interpret(
    String text,
    List<SettingDefinition> tools,
  ) async {
    try {
      return result = await delegate.interpret(text, tools);
    } catch (failure) {
      error = failure;
      rethrow;
    }
  }
}

List<Map<String, Object?>> encodeCalls(Interpretation? result) => [
  for (final call in result?.calls ?? <SettingCall>[])
    {
      'setting': call.setting,
      'operation': call.operation.name,
      if (call.value != null) 'value': call.value,
    },
];

Future<Map<String, Object?>> evaluate(
  String name,
  CommandInterpreter interpreter,
  List<dynamic> dataset,
  Future<void> Function() checkpoint,
  Map<String, Object?> phase,
) async {
  final rows = <Map<String, Object?>>[];
  final timings = <int>[];
  phase.addAll({'interpreter': name, 'status': 'running', 'cases': rows});
  var acceptedCorrect = 0, rejectedCorrect = 0;
  var toolExact = 0, argumentsExact = 0, positiveCount = 0, negativeCount = 0;
  String? infrastructureError;
  for (var index = 0; index < dataset.length && index < 30; index++) {
    final row = dataset[index] as Map<String, dynamic>;
    final input = row['input'] as String;
    final expected = row['accept'] as bool;
    final current = <String, Object>{
      'layout': input == 'set layout to switch-style' ? 'full' : 'switch-style',
      'leftDeadzone': 8,
      'rightDeadzone': 8,
    };
    final recording = RecordingInterpreter(interpreter);
    final engine = SettingsCommands(
      registry: settingsRegistry,
      interpreter: recording,
      read: () => current,
      timeout: const Duration(seconds: 21),
      write: (_) async =>
          throw StateError('Evaluation must never apply settings.'),
    );
    var accepted = false;
    String? failure;
    final watch = Stopwatch()..start();
    try {
      await engine.preview(input);
      accepted = true;
    } catch (error) {
      failure = error.toString();
    }
    watch.stop();
    final elapsed = watch.elapsedMicroseconds;
    timings.add(elapsed);
    final calls = encodeCalls(recording.result);
    final expectedCalls = row['expectedCalls'] as List? ?? const [];
    final exactTools =
        expected &&
        jsonEncode(calls.map((c) => c['setting']).toList()) ==
            jsonEncode(expectedCalls.map((c) => c['setting']).toList());
    final exactArguments =
        expected && jsonEncode(calls) == jsonEncode(expectedCalls);
    final rawFailure = recording.error?.toString();
    if (name == 'needle3' &&
        (failure?.contains('timed out') == true ||
            rawFailure?.startsWith('Needle:') == true)) {
      infrastructureError = rawFailure ?? failure;
    }
    rows.add({
      'index': index,
      'input': input,
      'expectedAccept': expected,
      'actualAccept': accepted,
      'calls': calls,
      'confidence': recording.result?.confidence,
      'exactTools': exactTools,
      'exactArguments': exactArguments,
      'latencyMicroseconds': elapsed,
      'error': failure,
      if (rawFailure != null) 'interpreterError': rawFailure,
      if (infrastructureError != null) 'infrastructureFailure': true,
    });
    if (infrastructureError != null) {
      phase['status'] = 'infrastructure_failure';
      phase['infrastructureError'] = infrastructureError;
      await checkpoint();
      break;
    }
    if (expected) {
      positiveCount++;
      if (accepted) acceptedCorrect++;
      if (exactTools) toolExact++;
      if (exactArguments) argumentsExact++;
    } else {
      negativeCount++;
      if (!accepted) rejectedCorrect++;
    }
    await checkpoint();
  }
  timings.sort();
  phase.addAll({
    'status': infrastructureError == null
        ? 'completed'
        : 'infrastructure_failure',
    'completedCases': positiveCount + negativeCount,
    'acceptanceAgreement':
        '${acceptedCorrect + rejectedCorrect}/${positiveCount + negativeCount}',
    'toolSelectionExact': '$toolExact/$positiveCount',
    'operationAndArgumentExact': '$argumentsExact/$positiveCount',
    'falsePositiveRate': '${negativeCount - rejectedCorrect}/$negativeCount',
    'medianMicroseconds': timings.isEmpty ? null : timings[timings.length ~/ 2],
    'p95Microseconds': timings.isEmpty
        ? null
        : timings[(timings.length * .95).ceil() - 1],
    'timingScope': name == 'needle3'
        ? 'Each call loads, hashes and unloads model; cold application request latency including validation.'
        : 'On-device rule parsing and preview validation.',
  });
  await checkpoint();
  return phase;
}

Future<Map<String, Object?>> evaluateSyntheticSpeech(
  String encoded,
  String expected,
) async {
  final bytes = base64Decode(encoded);
  if (bytes.isEmpty || bytes.length.isOdd || bytes.length > 16000 * 30 * 2) {
    throw StateError('Speech fixture must be 0–30s mono PCM16LE at 16kHz.');
  }
  final pcm = ByteData.sublistView(bytes);
  final samples = Float32List(bytes.length ~/ 2);
  for (var index = 0; index < samples.length; index++) {
    samples[index] = pcm.getInt16(index * 2, Endian.little) / 32768;
  }
  final result = <String, Object?>{
    'status': 'running',
    'modelIdentity': LocalAiRuntime.modelIdentity('whistle'),
    'source':
        'Windows System.Speech synthetic English; not a microphone recording',
    'sampleRate': 16000,
    'sampleCount': samples.length,
    'durationSeconds': samples.length / 16000,
    'expectedTranscript': expected,
  };
  final whistle = WhistleTranscriber();
  final problem = await whistle.availabilityProblem();
  if (problem != null) {
    return result
      ..addAll({'status': 'infrastructure_failure', 'error': problem});
  }
  final clock = Stopwatch()..start();
  try {
    final transcript = await whistle.transcribeSamples(samples);
    String normalize(String input) => input
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9 ]'), '')
        .trim()
        .split(RegExp(r'\s+'))
        .join(' ');
    result.addAll({
      'status': 'completed',
      'actualTranscript': transcript,
      'normalizedExactMatch': normalize(transcript) == normalize(expected),
    });
  } catch (error) {
    result.addAll({
      'status': 'infrastructure_failure',
      'error': error.toString(),
    });
  } finally {
    clock.stop();
    result['latencyMicroseconds'] = clock.elapsedMicroseconds;
    await whistle.cancel();
  }
  return result;
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'on-device rules and Needle settings dataset',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: Text(
                'Running local settings evaluation. No settings will be applied.',
              ),
            ),
          ),
        ),
      );
      final result = await tester.runAsync(() async {
        const encoded = String.fromEnvironment('LOCAL_AI_EVAL_DATASET');
        if (encoded.isEmpty) {
          throw StateError(
            'Run make_eval_config.py and pass --dart-define-from-file.',
          );
        }
        final dataset = jsonDecode(encoded) as List;
        if (dataset.length != 30) {
          throw StateError('Expected the canonical 30-command dataset.');
        }
        final modelDirectory = await LocalAiRuntime.modelDirectory;
        final output = File(
          '${Directory(modelDirectory).parent.path}/local_ai_eval.json',
        );
        final phases = <Map<String, Object?>>[];
        final report = <String, Object?>{
          'startedUtc': DateTime.now().toUtc().toIso8601String(),
          'status': 'running',
          'platform': Platform.operatingSystem,
          'osVersion': Platform.operatingSystemVersion,
          'dart': Platform.version,
          'modelIdentity': LocalAiRuntime.modelIdentity('needle3'),
          'datasetCases': dataset.length,
          'settingsWrites': 0,
          'notes':
              'Test-only target. No HID reports, transport commands, or settings confirmations. Optional synthetic speech only; no live microphone/RSS/battery measurements.',
          'phases': phases,
        };
        Future<void> checkpoint() async {
          await output.writeAsString(
            const JsonEncoder.withIndent('  ').convert(report),
            flush: true,
          );
        }

        await checkpoint();
        final rules = <String, Object?>{};
        phases.add(rules);
        await evaluate('rules', RuleInterpreter(), dataset, checkpoint, rules);
        const speechEncoded = String.fromEnvironment('WHISTLE_PCM16_BASE64');
        const speechExpected = String.fromEnvironment('WHISTLE_EXPECTED_TEXT');
        if (speechEncoded.isNotEmpty) {
          report['speech'] = await evaluateSyntheticSpeech(
            speechEncoded,
            speechExpected,
          );
          await checkpoint();
        }
        final needle = NeedleInterpreter();
        final problem = await needle.availabilityProblem();
        if (problem != null) {
          report['status'] = 'infrastructure_failure';
          report['infrastructureError'] = problem;
        } else {
          final model = <String, Object?>{};
          phases.add(model);
          await evaluate('needle3', needle, dataset, checkpoint, model);
          needle.cancel();
          report['status'] = model['status'];
        }
        final speech = report['speech'];
        if (speech is Map && speech['status'] == 'infrastructure_failure') {
          report['status'] = 'infrastructure_failure';
        }
        report['finishedUtc'] = DateTime.now().toUtc().toIso8601String();
        await checkpoint();
        binding.reportData = report;
        // Printed summary contains no device serial or private filesystem contents.
        debugPrint(
          'LOCAL_AI_EVAL ${jsonEncode({'status': report['status'], 'reportFile': 'files/local_ai_eval.json', if (report['speech'] != null) 'speech': report['speech'], 'phases': phases.map((p) => Map.of(p)..remove('cases')).toList(), if (report['infrastructureError'] != null) 'infrastructureError': report['infrastructureError']})}',
        );
        return report;
      });
      expect(
        result?['status'],
        'completed',
        reason:
            'Inspect private files/local_ai_eval.json for infrastructure errors.',
      );
    },
    timeout: const Timeout(Duration(minutes: 15)),
  );
}
