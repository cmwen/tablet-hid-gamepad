import 'local_ai_commands/commands.dart';

const settingsRegistry = [
  SettingDefinition(
    'layout',
    'Layout',
    SettingKind.choice,
    description: 'Touch control layout preset. Does not change HID identity.',
    choices: ['full', 'switch-style', 'simple-rpg'],
  ),
  SettingDefinition(
    'leftDeadzone',
    'Left stick deadzone (%)',
    SettingKind.percentage,
    description:
        'Ignore left stick movement within this percentage of touch radius.',
  ),
  SettingDefinition(
    'rightDeadzone',
    'Right stick deadzone (%)',
    SettingKind.percentage,
    description:
        'Ignore right stick movement within this percentage of touch radius.',
  ),
];

/// Intentionally exact: an unrecognized clause rejects the entire request.
class RuleInterpreter implements CommandInterpreter {
  @override
  Future<Interpretation> interpret(
    String text,
    List<SettingDefinition> availableTools,
  ) async {
    if (text.trim().isEmpty || text.length > 300) {
      throw const CommandFailure('Enter a command of 1–300 characters.');
    }
    final calls = <SettingCall>[];
    for (final clause in text.toLowerCase().trim().split(' and ')) {
      final layout = RegExp(
        r'^set layout to (full|switch-style|simple-rpg)$',
      ).firstMatch(clause);
      final absolute = RegExp(
        r'^set (left|right) deadzone to ([0-9]{1,2})(?:%)?$',
      ).firstMatch(clause);
      final relative = RegExp(
        r'^(increase|decrease) (left|right) deadzone(?: a little)?$',
      ).firstMatch(clause);
      if (layout != null) {
        calls.add(SettingCall('layout', Operation.set, layout[1]!));
      } else if (absolute != null) {
        calls.add(
          SettingCall(
            '${absolute[1]}Deadzone',
            Operation.set,
            int.parse(absolute[2]!),
          ),
        );
      } else if (relative != null) {
        calls.add(
          SettingCall(
            '${relative[2]}Deadzone',
            relative[1] == 'increase' ? Operation.increase : Operation.decrease,
          ),
        );
      } else {
        throw const CommandFailure(
          'Unsupported or ambiguous command. Use the examples below.',
        );
      }
    }
    return Interpretation(calls);
  }
}
