import 'dart:convert';
import 'dart:io';
import 'package:tablet_hid_gamepad/local_ai_commands/commands.dart';
import 'package:tablet_hid_gamepad/natural_language_settings.dart';

/// Host baseline only. No model/device numbers or test timing assertions.
Future<void> main() async {
  final dataset =
      jsonDecode(File('test/data/commands.json').readAsStringSync()) as List;
  var acceptedExpected = 0, rejectedExpected = 0, acceptedCorrect = 0;
  var rejectedCorrect = 0, toolExact = 0, argumentsExact = 0;
  final timings = <int>[];
  final rows = <Map<String, Object>>[];
  final interpreter = RuleInterpreter();
  for (final raw in dataset) {
    final row = raw as Map<String, dynamic>;
    final expected = row['accept'] as bool;
    if (expected) {
      acceptedExpected++;
    } else {
      rejectedExpected++;
    }
    final values = <String, Object>{
      'layout': row['input'] == 'set layout to switch-style'
          ? 'full'
          : 'switch-style',
      'leftDeadzone': 8,
      'rightDeadzone': 8,
    };
    final engine = SettingsCommands(
      registry: settingsRegistry,
      interpreter: interpreter,
      read: () => values,
      write: (_) async => throw StateError('Evaluation must not write'),
    );
    var accepted = false;
    final clock = Stopwatch()..start();
    try {
      await engine.preview(row['input'] as String);
      accepted = true;
    } on CommandFailure {
      /* Rejected. */
    }
    clock.stop();
    timings.add(clock.elapsedMicroseconds);
    if (expected && accepted) {
      acceptedCorrect++;
      final result = await interpreter.interpret(
        row['input'] as String,
        settingsRegistry,
      );
      final calls = [
        for (final call in result.calls)
          {
            'setting': call.setting,
            'operation': call.operation.name,
            if (call.value != null) 'value': call.value,
          },
      ];
      final wanted = row['expectedCalls'] as List;
      final tools = calls.map((c) => c['setting']).toList();
      final wantedTools = wanted.map((c) => c['setting']).toList();
      if (jsonEncode(tools) == jsonEncode(wantedTools)) toolExact++;
      if (jsonEncode(calls) == jsonEncode(wanted)) argumentsExact++;
    }
    if (!expected && !accepted) rejectedCorrect++;
    rows.add({
      'input': row['input'] as String,
      'expectedAccept': expected,
      'actualAccept': accepted,
    });
  }
  timings.sort();
  final report = {
    'baseline':
        'strict rules, host only; curated dataset, not general language accuracy',
    'host': '${Platform.operatingSystem} ${Platform.operatingSystemVersion}',
    'dart': Platform.version,
    'cases': dataset.length,
    'acceptanceAgreement':
        '${acceptedCorrect + rejectedCorrect}/${dataset.length}',
    'toolSelectionExact': '$toolExact/$acceptedExpected',
    'argumentExtractionExact': '$argumentsExact/$acceptedExpected',
    'falsePositiveRate':
        '${rejectedExpected - rejectedCorrect}/$rejectedExpected',
    'rulePreviewMedianMicroseconds': timings[timings.length ~/ 2],
    'rulePreviewP95Microseconds': timings[(timings.length * .95).ceil() - 1],
    'notes':
        'One cold host pass; timings include async parsing and validation. No inference, Android, voice, RSS or battery measurements.',
    'results': rows,
  };
  stdout.writeln(const JsonEncoder.withIndent('  ').convert(report));
}
