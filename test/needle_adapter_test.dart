import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:tablet_hid_gamepad/local_ai_commands/commands.dart';
import 'package:tablet_hid_gamepad/local_ai_needle/needle.dart';
import 'package:tablet_hid_gamepad/local_ai_needle/runtime.dart';

const tools = [
  SettingDefinition(
    'volume',
    'Volume',
    SettingKind.percentage,
    minimum: 2,
    maximum: 80,
    relativeStep: 3,
  ),
  SettingDefinition(
    'mode',
    'Mode',
    SettingKind.choice,
    choices: ['quiet', 'loud'],
  ),
];
Map<String, dynamic> response(
  String name,
  Map<String, Object?> arguments, {
  Object? confidence = .97,
}) => {
  'confidence': confidence,
  'function_calls': [
    {'name': name, 'arguments': arguments},
  ],
};

class FakeRuntime extends LocalAiRuntime {
  String? schema;
  @override
  Future<Map<String, dynamic>> run({
    required String model,
    String? text,
    String? tools,
    Float32List? pcm,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    schema = tools;
    return response('increase_volume', {});
  }
}

void main() {
  test('parses app-owned relative action without invented amount', () {
    final parsed = parseNeedleResult(response('increase_volume', {}), tools);
    expect(parsed.calls.single.operation, Operation.increase);
    expect(parsed.calls.single.value, isNull);
    expect(parsed.confidence, .97);
  });
  test('relative action rejects model supplied amount', () {
    expect(
      () =>
          parseNeedleResult(response('increase_volume', {'amount': 7}), tools),
      throwsA(isA<CommandFailure>()),
    );
  });
  test('rejects unavailable tools and out of range values', () {
    for (final result in [
      response('set_dangerous', {'value': 1}),
      response('set_volume', {'value': 90}),
      response('set_mode', {'value': 'other'}),
    ]) {
      expect(
        () => parseNeedleResult(result, tools),
        throwsA(isA<CommandFailure>()),
      );
    }
  });
  test('missing or malformed confidence fails closed', () {
    for (final confidence in [null, '0.99', double.nan, 1.1]) {
      expect(
        () => parseNeedleResult(
          response('set_volume', {'value': 4}, confidence: confidence),
          tools,
        ),
        throwsA(isA<CommandFailure>()),
      );
    }
  });
  test('adapter forwards actual model confidence including low confidence', () {
    expect(
      parseNeedleResult(
        response('set_volume', {'value': 4}, confidence: .15),
        tools,
      ).confidence,
      .15,
    );
  });
  test(
    'schema uses supplied registry ranges and argument-free relative calls',
    () async {
      final runtime = FakeRuntime();
      await NeedleInterpreter(
        runtime: runtime,
      ).interpret('a little louder', tools);
      final schema = jsonDecode(runtime.schema!) as List;
      final functions = schema.map((tool) => tool['function'] as Map).toList();
      final setVolume = functions.singleWhere(
        (tool) => tool['name'] == 'set_volume',
      );
      expect(setVolume['parameters']['properties']['value']['minimum'], 2);
      expect(setVolume['parameters']['properties']['value']['maximum'], 80);
      final increase = functions.singleWhere(
        (tool) => tool['name'] == 'increase_volume',
      );
      expect(increase['parameters']['properties'], isEmpty);
      expect(
        functions.any((tool) => (tool['name'] as String).contains('Deadzone')),
        isFalse,
      );
    },
  );
  test('numeric set requires matching explicit numeric literal', () {
    final invented = response('set_volume', {'value': 12});
    expect(
      () =>
          parseNeedleResult(invented, tools, input: 'increase volume a little'),
      throwsA(isA<CommandFailure>()),
    );
    expect(
      () => parseNeedleResult(invented, tools, input: 'set volume to thirteen'),
      throwsA(isA<CommandFailure>()),
    );
    expect(
      parseNeedleResult(
        invented,
        tools,
        input: 'set volume to 12',
      ).calls.single.value,
      12,
    );
  });
}
