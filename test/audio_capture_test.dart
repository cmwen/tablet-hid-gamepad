import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tablet_hid_gamepad/local_ai_whistle/audio_capture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('test_audio_capture');
  const capture = MethodChannelAudioCapture(channel: channel);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));
  test('explicit lifecycle and little endian float samples', () async {
    final calls = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      if (call.method == 'requestPermission') return true;
      if (call.method == 'stop') {
        final data = ByteData(12)
          ..setFloat32(0, -1, Endian.little)
          ..setFloat32(4, 0, Endian.little)
          ..setFloat32(8, 32767 / 32768, Endian.little);
        return data.buffer.asUint8List();
      }
      return null;
    });
    expect(await capture.requestPermission(), true);
    expect(calls, ['requestPermission']);
    await capture.start();
    expect(await capture.stop(), [-1, 0, 32767 / 32768]);
    await capture.cancel();
    expect(calls, ['requestPermission', 'start', 'stop', 'cancel']);
  });
  test('rejects malformed and oversized PCM', () async {
    for (final size in [3, 16000 * 30 * 4 + 4]) {
      messenger.setMockMethodCallHandler(channel, (_) async => Uint8List(size));
      await expectLater(capture.stop(), throwsFormatException);
    }
  });
  test('permission denial and native failures propagate', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'requestPermission') return false;
      throw PlatformException(code: 'audio_capture', message: 'Denied');
    });
    expect(await capture.requestPermission(), false);
    await expectLater(capture.start(), throwsA(isA<PlatformException>()));
  });
}
