import 'dart:convert';
import '../local_ai_commands/commands.dart';
import 'runtime.dart';

class NeedleInterpreter implements CommandInterpreter {
  NeedleInterpreter({LocalAiRuntime? runtime})
    : runtime = runtime ?? LocalAiRuntime();
  final LocalAiRuntime runtime;
  Future<bool> available() => runtime.available('needle3');
  Future<String?> availabilityProblem() =>
      runtime.availabilityProblem('needle3');
  Future<void> installModel() => runtime.installModel('needle3');
  void cancel() => runtime.cancel();

  @override
  Future<Interpretation> interpret(
    String text,
    List<SettingDefinition> availableTools,
  ) async {
    if (text.trim().isEmpty || text.length > 300) {
      throw const CommandFailure('Enter a command of 1–300 characters.');
    }
    final schema = <Map<String, Object?>>[];
    for (final setting in availableTools) {
      schema.add({
        'type': 'function',
        'function': {
          'name': 'set_${setting.id}',
          'description':
              'Set ${setting.label} to the exact requested value. ${setting.description}',
          'parameters': {
            'type': 'object',
            'properties': {
              'value': setting.kind == SettingKind.choice
                  ? {'type': 'string', 'enum': setting.choices}
                  : {
                      'type': 'integer',
                      'minimum': setting.minimum,
                      'maximum': setting.maximum,
                    },
            },
            'required': ['value'],
            'additionalProperties': false,
          },
        },
      });
      if (setting.kind == SettingKind.percentage) {
        for (final operation in ['increase', 'decrease']) {
          schema.add({
            'type': 'function',
            'function': {
              'name': '${operation}_${setting.id}',
              'description':
                  '$operation ${setting.label} by the app-owned small '
                  'increment (${setting.relativeStep} units). No numeric argument.',
              'parameters': {
                'type': 'object',
                'properties': <String, Object?>{},
                'additionalProperties': false,
              },
            },
          });
        }
      }
    }
    try {
      final result = await runtime.run(
        model: 'needle3',
        text: text,
        tools: jsonEncode(schema),
      );
      return parseNeedleResult(result, availableTools, input: text);
    } on CommandFailure {
      rethrow;
    } catch (error) {
      throw CommandFailure('Needle: $error');
    }
  }
}

/// Strict adapter validation precedes the command core's transactional checks.
Interpretation parseNeedleResult(
  Map<String, dynamic> result,
  List<SettingDefinition> tools, {
  String? input,
}) {
  final confidence = result['confidence'];
  final calls = result['function_calls'];
  if (confidence is! num ||
      !confidence.isFinite ||
      confidence < 0 ||
      confidence > 1 ||
      calls is! List) {
    throw const CommandFailure('Needle returned an invalid response.');
  }
  final allowed = <String, (SettingDefinition, Operation)>{};
  for (final tool in tools) {
    allowed['set_${tool.id}'] = (tool, Operation.set);
    if (tool.kind == SettingKind.percentage) {
      allowed['increase_${tool.id}'] = (tool, Operation.increase);
      allowed['decrease_${tool.id}'] = (tool, Operation.decrease);
    }
  }
  final parsed = <SettingCall>[];
  for (final call in calls) {
    if (call is! Map || call['name'] is! String || call['arguments'] is! Map) {
      throw const CommandFailure('Needle returned a malformed tool call.');
    }
    final entry = allowed[call['name']];
    if (entry == null) {
      throw const CommandFailure('Needle requested an unknown tool.');
    }
    final (tool, operation) = entry;
    final arguments = call['arguments'] as Map;
    if (operation != Operation.set) {
      if (arguments.isNotEmpty) {
        throw const CommandFailure(
          'Relative tool calls cannot supply an amount.',
        );
      }
      parsed.add(SettingCall(tool.id, operation));
      continue;
    }
    if (arguments.length != 1 || !arguments.containsKey('value')) {
      throw const CommandFailure('Needle returned unexpected arguments.');
    }
    final value = arguments['value'];
    if (value == null || !tool.accepts(value)) {
      throw const CommandFailure('Needle returned an invalid setting value.');
    }
    if (tool.kind == SettingKind.percentage && input != null) {
      final numbers = RegExp(
        r'(?<![\w.])-?\d+(?![\w.])',
      ).allMatches(input).map((match) => int.parse(match.group(0)!));
      if (!numbers.contains(value)) {
        throw const CommandFailure('Specify the exact numeric value to set.');
      }
    }
    parsed.add(SettingCall(tool.id, operation, value));
  }
  return Interpretation(parsed, confidence: confidence.toDouble());
}

/// Retained for callers that explicitly choose an unavailable implementation.
class UnavailableNeedleInterpreter implements CommandInterpreter {
  @override
  Future<Interpretation> interpret(
    String text,
    List<SettingDefinition> tools,
  ) async => throw const CommandFailure(
    'Needle is not installed. Use the rule interpreter.',
  );
}
