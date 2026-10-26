import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:ffi/ffi.dart';
import 'package:flutter/services.dart';

const needleModelHash =
    'c9d915eca282ed42d1a09b143b592adb4cc6744ffe2d294adf5cfc5548170c38';
const whistleModelHash =
    'b6e02f048568ac5d01a2042556c658061e699acbc0aa2a1439f52f3d461dffeb';

/// All instances share a queue: the upstream engine is process-global.
/// Models are verified, loaded lazily, and released after each operation.
class LocalAiRuntime {
  static Future<void> _tail = Future<void>.value();
  int _generation = 0;
  static Future<String> get modelDirectory async => (await const MethodChannel(
    'tablet_hid_gamepad/local_ai',
  ).invokeMethod<String>('getModelDirectory'))!;
  static final Map<String, Future<void>> _installing = {};
  static String modelIdentity(String model) => model == 'needle3'
      ? 'Needle 3 / engine 3.3.3 / SHA256 $needleModelHash'
      : 'Whistle / SHA256 $whistleModelHash';

  Future<String?> availabilityProblem(String model) async {
    if (!Platform.isAndroid || Abi.current() != Abi.androidArm64) {
      return 'Local AI requires an Android ARM64 device.';
    }
    try {
      DynamicLibrary.open('libgamepad_ai.so');
    } catch (_) {
      return 'This build does not include the native AI runtime.';
    }
    if (!await File('${await modelDirectory}/$model.cact').exists()) {
      return 'The $model model has not been downloaded.';
    }
    return null;
  }

  Future<bool> available(String model) async =>
      await availabilityProblem(model) == null;

  Future<void> installModel(String model) => _installing.putIfAbsent(model, () {
    return _installModel(model).whenComplete(() => _installing.remove(model));
  });

  Future<void> _installModel(String model) async {
    if (model != 'needle3' && model != 'whistle') {
      throw ArgumentError.value(model, 'model');
    }
    final revision = model == 'needle3'
        ? 'd6c7d6a2e9655505e0f8e23339356dd1705900eb'
        : '741118687e1f008f06d1351a402a731274789790';
    final expected = model == 'needle3' ? needleModelHash : whistleModelHash;
    final directory = Directory(await modelDirectory);
    await directory.create(recursive: true);
    final temporary = File('${directory.path}/$model.download');
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    try {
      final request = await client.getUrl(
        Uri.parse(
          'https://huggingface.co/Cactus-Compute/$model/resolve/$revision/$model.cact',
        ),
      );
      final response = await request.close().timeout(
        const Duration(seconds: 30),
      );
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException(
          'Model download failed: HTTP ${response.statusCode}',
        );
      }
      final expectedBytes = model == 'needle3' ? 35335380 : 16919407;
      if (response.contentLength > 50 * 1024 * 1024) {
        throw StateError('Model download exceeds the 50 MB limit.');
      }
      var received = 0;
      final sink = temporary.openWrite();
      try {
        await for (final chunk in response.timeout(
          const Duration(seconds: 60),
        )) {
          received += chunk.length;
          if (received > 50 * 1024 * 1024) {
            throw StateError('Model download exceeds the 50 MB limit.');
          }
          sink.add(chunk);
        }
        await sink.flush();
      } finally {
        await sink.close();
      }
      // The digest is the authoritative version identity; the size bound also
      // limits responses from an unexpected or misconfigured download endpoint.
      if (received != expectedBytes) {
        throw StateError('Model download is empty or invalid.');
      }
      final digest = await sha256.bind(temporary.openRead()).first;
      if (digest.toString() != expected) {
        throw StateError('Downloaded model checksum mismatch.');
      }
      await temporary.rename('${directory.path}/$model.cact');
    } finally {
      client.close(force: true);
      if (await temporary.exists()) await temporary.delete();
    }
  }

  /// Cancels delivery. Native inference has no interrupt API; its worker still
  /// completes, closes the runtime and releases the queue before the next call.
  void cancel() => _generation++;

  Future<Map<String, dynamic>> run({
    required String model,
    String? text,
    String? tools,
    Float32List? pcm,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    final generation = ++_generation;
    final path = '${await modelDirectory}/$model.cact';
    final request = <String, Object?>{
      'path': path,
      'hash': model == 'needle3' ? needleModelHash : whistleModelHash,
      'kind': model == 'needle3' ? 0 : 1,
      'text': text,
      'tools': tools,
      'pcm': pcm,
    };
    final job = _tail.then((_) async {
      if (generation != _generation) throw StateError('AI request cancelled.');
      final result = await Isolate.run(() => _infer(request));
      if (generation != _generation) throw StateError('AI request cancelled.');
      return result;
    });
    _tail = job.then<void>(
      (_) {},
      onError: (Object error, StackTrace stack) {},
    );
    return job.timeout(
      timeout,
      onTimeout: () {
        if (generation == _generation) _generation++;
        throw TimeoutException(
          'Local inference timed out. No settings changed.',
        );
      },
    );
  }
}

typedef _OpenNative = Int32 Function();
typedef _Open = int Function();
typedef _CloseNative = Void Function();
typedef _Close = void Function();
typedef _ErrorNative = Pointer<Utf8> Function();
typedef _Error = Pointer<Utf8> Function();
typedef _LoadNative = Int32 Function(Pointer<Uint8>, Uint64, Int32);
typedef _Load = int Function(Pointer<Uint8>, int, int);
typedef _TextNative =
    Int32 Function(Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>, Int32);
typedef _Text = int Function(Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>, int);
typedef _AudioNative =
    Int32 Function(Pointer<Float>, Int32, Pointer<Utf8>, Int32);
typedef _Audio = int Function(Pointer<Float>, int, Pointer<Utf8>, int);

Future<Map<String, dynamic>> _infer(Map<String, Object?> request) async {
  final watch = Stopwatch()..start();
  final file = File(request['path']! as String);
  if (!await file.exists()) {
    throw StateError(
      'Model is not installed. See local AI setup instructions.',
    );
  }
  final digest = await sha256.bind(file.openRead()).first;
  if (digest.toString() != request['hash']) {
    throw StateError('Model checksum mismatch. Reinstall the pinned model.');
  }
  final library = DynamicLibrary.open('libgamepad_ai.so');
  final open = library.lookupFunction<_OpenNative, _Open>('gamepad_ai_open');
  final close = library.lookupFunction<_CloseNative, _Close>(
    'gamepad_ai_close',
  );
  final error = library.lookupFunction<_ErrorNative, _Error>(
    'gamepad_ai_error',
  );
  final load = library.lookupFunction<_LoadNative, _Load>('gamepad_ai_load');
  final arena = Arena();
  try {
    if (open() < 0) throw StateError(error().toDartString());
    final bytes = await file.readAsBytes();
    final data = arena<Uint8>(bytes.length);
    data.asTypedList(bytes.length).setAll(0, bytes);
    if (load(data, bytes.length, request['kind']! as int) < 0) {
      throw StateError(error().toDartString());
    }
    const capacity = 262144;
    final output = arena<Uint8>(capacity).cast<Utf8>();
    int code;
    if (request['pcm'] case final Float32List samples) {
      if (samples.isEmpty ||
          samples.length > 16000 * 30 ||
          samples.any((sample) => !sample.isFinite || sample.abs() > 1)) {
        throw StateError(
          'Audio must be 0–30 seconds of 16 kHz mono float PCM.',
        );
      }
      final pcm = arena<Float>(samples.length);
      pcm.asTypedList(samples.length).setAll(0, samples);
      code = library.lookupFunction<_AudioNative, _Audio>('gamepad_ai_audio')(
        pcm,
        samples.length,
        output,
        capacity,
      );
    } else {
      code = library.lookupFunction<_TextNative, _Text>('gamepad_ai_text')(
        (request['tools']! as String).toNativeUtf8(allocator: arena),
        (request['text']! as String).toNativeUtf8(allocator: arena),
        output,
        capacity,
      );
    }
    if (code < 0) throw StateError(error().toDartString());
    final result = jsonDecode(output.toDartString()) as Map<String, dynamic>;
    result['app_latency_ms'] = watch.elapsedMilliseconds;
    return result;
  } finally {
    close();
    arena.releaseAll();
  }
}
