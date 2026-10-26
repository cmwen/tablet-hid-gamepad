import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:tablet_hid_gamepad/local_ai_commands/commands.dart';
import 'package:tablet_hid_gamepad/natural_language_settings.dart';

class FakeInterpreter implements CommandInterpreter {
  FakeInterpreter(
    this.answer, {
    this.expected = const ['layout', 'leftDeadzone', 'rightDeadzone'],
  });
  final List<String> expected;
  final Future<Interpretation> Function() answer;
  @override
  Future<Interpretation> interpret(
    String text,
    List<SettingDefinition> availableTools,
  ) {
    expect(availableTools.map((e) => e.id), expected);
    return answer();
  }
}

void main() {
  late Map<String, Object> values;
  late SettingsCommands commands;
  var writes = 0;
  setUp(() {
    values = {'layout': 'full', 'leftDeadzone': 8, 'rightDeadzone': 8};
    writes = 0;
    commands = SettingsCommands(
      registry: settingsRegistry,
      interpreter: RuleInterpreter(),
      read: () => values,
      write: (next) async {
        writes++;
        values = Map.of(next);
      },
    );
  });
  test('rule evaluation dataset (30 curated commands)', () async {
    final dataset =
        jsonDecode(File('test/data/commands.json').readAsStringSync()) as List;
    var matched = 0;
    for (final entry in dataset) {
      // Each case gets an independent baseline; layout full starts at switch-style.
      values = {
        'layout': 'switch-style',
        'leftDeadzone': 8,
        'rightDeadzone': 8,
      };
      if ((entry as Map)['input'] == 'set layout to switch-style') {
        values['layout'] = 'full';
      }
      var accepted = false;
      try {
        await commands.preview(entry['input'] as String);
        accepted = true;
      } on CommandFailure {
        /* Expected rejection cases. */
      }
      expect(accepted, entry['accept'], reason: entry['input'] as String);
      if (accepted == entry['accept']) matched++;
    }
    expect(matched, 30);
    expect(writes, 0);
  });
  test(
    'multi action preview has no side effects, confirm and undo share writer',
    () async {
      final preview = await commands.preview(
        'set layout to simple-rpg and increase left deadzone a little',
      );
      expect(values['layout'], 'full');
      expect(writes, 0);
      expect(preview.after['leftDeadzone'], 9);
      await commands.confirm(preview);
      expect(values, {
        'layout': 'simple-rpg',
        'leftDeadzone': 9,
        'rightDeadzone': 8,
      });
      expect(commands.canUndo, true);
      await commands.undo();
      expect(values['layout'], 'full');
      expect(values['leftDeadzone'], 8);
      expect(writes, 2);
      expect(commands.canUndo, false);
    },
  );
  test(
    'invalid mixed clause and out-of-range relative changes write nothing',
    () async {
      await expectLater(
        commands.preview('set layout to simple-rpg and start bluetooth'),
        throwsA(isA<CommandFailure>()),
      );
      values['leftDeadzone'] = 30;
      await expectLater(
        commands.preview('set layout to simple-rpg and increase left deadzone'),
        throwsA(isA<CommandFailure>()),
      );
      expect(writes, 0);
      expect(values['layout'], 'full');
    },
  );
  test(
    'manual change, cancellation and repeated confirmation invalidate previews',
    () async {
      final first = await commands.preview('set layout to simple-rpg');
      commands.cancel();
      await expectLater(
        commands.confirm(first),
        throwsA(isA<CommandFailure>()),
      );
      final second = await commands.preview('set left deadzone to 12');
      values['rightDeadzone'] = 10;
      await expectLater(
        commands.confirm(second),
        throwsA(isA<CommandFailure>()),
      );
      final third = await commands.preview('set left deadzone to 12');
      await commands.confirm(third);
      await expectLater(
        commands.confirm(third),
        throwsA(isA<CommandFailure>()),
      );
      commands.changed();
      expect(commands.canUndo, false);
    },
  );
  test('canceling an outstanding interpretation discards it', () async {
    final pending = Completer<Interpretation>();
    commands = SettingsCommands(
      registry: settingsRegistry,
      read: () => values,
      write: (_) async {
        writes++;
      },
      interpreter: FakeInterpreter(() => pending.future),
    );
    final result = commands.preview('anything');
    commands.cancel();
    pending.complete(
      const Interpretation([
        SettingCall('layout', Operation.set, 'simple-rpg'),
      ]),
    );
    await expectLater(result, throwsA(isA<CommandFailure>()));
    expect(writes, 0);
  });
  test('timeout and interpreter failures never write', () async {
    commands = SettingsCommands(
      registry: settingsRegistry,
      read: () => values,
      write: (_) async {
        writes++;
      },
      interpreter: FakeInterpreter(() => Completer<Interpretation>().future),
      timeout: Duration.zero,
    );
    await expectLater(
      commands.preview('anything'),
      throwsA(isA<CommandFailure>()),
    );
    commands = SettingsCommands(
      registry: settingsRegistry,
      read: () => values,
      write: (_) async {
        writes++;
      },
      interpreter: FakeInterpreter(() async => throw StateError('bad model')),
    );
    await expectLater(
      commands.preview('anything'),
      throwsA(isA<CommandFailure>()),
    );
    expect(writes, 0);
  });
  test('all model output is independently validated', () async {
    for (final result in [
      const Interpretation([], confidence: 1),
      const Interpretation([
        SettingCall('layout', Operation.set, 'simple-rpg'),
      ], confidence: .89),
      const Interpretation([SettingCall('root', Operation.set, true)]),
      const Interpretation([SettingCall('leftDeadzone', Operation.set, 31)]),
      const Interpretation([SettingCall('leftDeadzone', Operation.set, 10.0)]),
      const Interpretation([SettingCall('layout', Operation.increase)]),
      const Interpretation([
        SettingCall('leftDeadzone', Operation.increase, 10),
      ]),
      const Interpretation([
        SettingCall('layout', Operation.set, 'simple-rpg'),
        SettingCall('layout', Operation.set, 'full'),
      ]),
    ]) {
      commands = SettingsCommands(
        registry: settingsRegistry,
        read: () => values,
        write: (_) async {
          writes++;
        },
        interpreter: FakeInterpreter(() async => result),
      );
      await expectLater(
        commands.preview('model input'),
        throwsA(isA<CommandFailure>()),
      );
    }
    expect(writes, 0);
  });
  test('failed storage keeps current state and offers no undo', () async {
    commands = SettingsCommands(
      registry: settingsRegistry,
      interpreter: RuleInterpreter(),
      read: () => values,
      write: (_) async => throw StateError('disk full'),
    );
    final preview = await commands.preview('set left deadzone to 12');
    await expectLater(commands.confirm(preview), throwsStateError);
    expect(values['leftDeadzone'], 8);
    expect(commands.canUndo, false);
  });
  test(
    'second app registry provides independent schema, constraints and undo policy',
    () async {
      var other = <String, Object>{'speed': 50};
      final engine = SettingsCommands(
        registry: const [
          SettingDefinition(
            'speed',
            'Playback speed',
            SettingKind.percentage,
            minimum: 25,
            maximum: 200,
            relativeStep: 5,
            supportsUndo: false,
          ),
        ],
        read: () => other,
        write: (next) async => other = Map.of(next),
        interpreter: FakeInterpreter(
          () async =>
              const Interpretation([SettingCall('speed', Operation.increase)]),
          expected: ['speed'],
        ),
      );
      final preview = await engine.preview('faster');
      expect(preview.after['speed'], 55);
      await engine.confirm(preview);
      expect(other['speed'], 55);
      expect(engine.canUndo, false);
    },
  );
}
