import 'dart:typed_data';

import 'package:flutter/services.dart';

/// Foreground push-to-talk audio, normalized mono PCM at 16 kHz.
/// Permission approval never starts recording. Call [start] explicitly, then
/// [stop] to obtain at most 30 seconds of samples, or [cancel] to discard them.
abstract interface class AudioCapture {
  Future<bool> requestPermission();
  Future<void> start();
  Future<Float32List> stop();
  Future<void> cancel();
}

class MethodChannelAudioCapture implements AudioCapture {
  const MethodChannelAudioCapture({
    MethodChannel channel = const MethodChannel(
      'tablet_hid_gamepad/local_audio',
    ),
  }) : _channel = channel;

  static const sampleRate = 16000;
  static const maxDurationSeconds = 30;
  final MethodChannel _channel;

  @override
  Future<bool> requestPermission() async =>
      await _channel.invokeMethod<bool>('requestPermission') ?? false;

  @override
  Future<void> start() => _channel.invokeMethod<void>('start');

  @override
  Future<Float32List> stop() async {
    final bytes = await _channel.invokeMethod<Uint8List>('stop');
    if (bytes == null ||
        bytes.lengthInBytes % 4 != 0 ||
        bytes.lengthInBytes > sampleRate * maxDurationSeconds * 4) {
      throw const FormatException('Invalid microphone PCM response');
    }
    final data = ByteData.sublistView(bytes);
    return Float32List.fromList([
      for (var offset = 0; offset < data.lengthInBytes; offset += 4)
        data.getFloat32(offset, Endian.little),
    ]);
  }

  @override
  Future<void> cancel() => _channel.invokeMethod<void>('cancel');
}
