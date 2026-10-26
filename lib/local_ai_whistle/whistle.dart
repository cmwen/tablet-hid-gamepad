import 'dart:typed_data';
import '../local_ai_needle/runtime.dart';
import 'audio_capture.dart';

abstract interface class SpeechTranscriber {
  Future<String> transcribe();
  Future<void> cancel();
}

class WhistleTranscriber implements SpeechTranscriber {
  WhistleTranscriber({AudioCapture? capture, LocalAiRuntime? runtime})
    : capture = capture ?? MethodChannelAudioCapture(),
      runtime = runtime ?? LocalAiRuntime();
  final AudioCapture capture;
  final LocalAiRuntime runtime;
  int? lastLatencyMs;
  bool _recording = false;
  Future<bool> available() => runtime.available('whistle');
  Future<String?> availabilityProblem() =>
      runtime.availabilityProblem('whistle');
  Future<void> installModel() => runtime.installModel('whistle');
  Future<void> start() async {
    if (!await available()) throw StateError('Whistle model is not installed.');
    if (!await capture.requestPermission()) {
      throw StateError('Microphone permission denied.');
    }
    await capture.start();
    _recording = true;
  }

  @override
  Future<String> transcribe() async {
    if (!_recording) throw StateError('Start push-to-talk recording first.');
    _recording = false;
    return transcribeSamples(await capture.stop());
  }

  Future<String> transcribeSamples(Float32List samples) async {
    final result = await runtime.run(model: 'whistle', pcm: samples);
    lastLatencyMs = result['app_latency_ms'] as int?;
    final text = result['text'];
    if (text is! String) {
      throw StateError('Whistle returned malformed transcription.');
    }
    return text;
  }

  @override
  Future<void> cancel() async {
    runtime.cancel();
    _recording = false;
    await capture.cancel();
  }
}

class UnavailableWhistle implements SpeechTranscriber {
  @override
  Future<String> transcribe() =>
      Future.error(StateError('Whistle is unavailable; type a command.'));
  @override
  Future<void> cancel() async {}
}
