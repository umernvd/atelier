import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:atelierapp/core/services/image_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const assetPath = 'test/assets/test_shirt.png';
  const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
  const onnxChannel = MethodChannel('flutter_onnxruntime');

  final Map<String, Map<String, dynamic>> ortValues =
      <String, Map<String, dynamic>>{};
  int ortValueCounter = 0;

  List<double> buildMockMaskData() {
    final elementCount = 320 * 320;
    return List<double>.filled(elementCount, 1.0, growable: false);
  }

  setUpAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, (call) async {
          if (call.method == 'getTemporaryDirectory') {
            return '${Directory.systemTemp.path}/atelier_test';
          }
          return null;
        });

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(onnxChannel, (call) async {
          switch (call.method) {
            case 'createSession':
              return <Object?, Object?>{
                'sessionId': 'mock-session-1',
                'inputNames': <String>['input.1'],
                'outputNames': <String>['output'],
              };
            case 'createOrtValue':
              final args =
                  (call.arguments as Map?) ?? const <String, Object?>{};
              final valueId = 'value-${ortValueCounter++}';
              final shape =
                  (args['shape'] as List?)
                      ?.map((e) => (e as num).toInt())
                      .toList() ??
                  <int>[];
              final sourceType = (args['sourceType'] as String?) ?? 'float32';
              final data = args['data'];
              final List<dynamic> flattened = data is List
                  ? List<dynamic>.from(data)
                  : (data is Uint8List
                        ? data.toList(growable: false)
                        : (data is Float32List
                              ? data.toList(growable: false)
                              : const <dynamic>[]));

              ortValues[valueId] = <String, dynamic>{
                'dataType': sourceType,
                'shape': shape,
                'data': flattened,
              };

              return <Object?, Object?>{
                'valueId': valueId,
                'dataType': sourceType,
                'shape': shape,
              };
            case 'runInference':
              final outputValueId = 'value-${ortValueCounter++}';
              ortValues[outputValueId] = <String, dynamic>{
                'dataType': 'float32',
                'shape': <int>[1, 1, 320, 320],
                'data': buildMockMaskData(),
              };
              return <Object?, Object?>{
                'output': <Object?>[
                  outputValueId,
                  'float32',
                  <int>[1, 1, 320, 320],
                ],
              };
            case 'getOrtValueData':
              final args =
                  (call.arguments as Map?) ?? const <String, Object?>{};
              final valueId = args['valueId'] as String?;
              final value = valueId == null ? null : ortValues[valueId];
              if (value == null) {
                return <Object?, Object?>{'data': <double>[]};
              }
              return <Object?, Object?>{'data': value['data'] as List<dynamic>};
            case 'releaseOrtValue':
              final args =
                  (call.arguments as Map?) ?? const <String, Object?>{};
              final valueId = args['valueId'] as String?;
              if (valueId != null) {
                ortValues.remove(valueId);
              }
              return null;
            case 'closeSession':
              return null;
            default:
              return null;
          }
        });
  });

  tearDownAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(onnxChannel, null);
  });

  Future<Uint8List> loadTestImage() async {
    final byteData = await rootBundle.load(assetPath);
    return byteData.buffer.asUint8List(
      byteData.offsetInBytes,
      byteData.lengthInBytes,
    );
  }

  bool isPng(Uint8List bytes) {
    if (bytes.length < 8) {
      return false;
    }

    return bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47 &&
        bytes[4] == 0x0D &&
        bytes[5] == 0x0A &&
        bytes[6] == 0x1A &&
        bytes[7] == 0x0A;
  }

  test('removeBackgroundOnDevice returns non-empty Uint8List', () async {
    final service = ImageService();
    final imageBytes = await loadTestImage();

    await service.initializeBackgroundRemover();
    try {
      final result = await service.removeBackgroundOnDevice(imageBytes);

      expect(result, isNotNull);
      expect(result.length, greaterThan(0));
      expect(result[0], 137);
      expect(isPng(result), isTrue);
    } finally {
      await service.disposeBackgroundRemover();
    }
  });

  test('on-device pipeline completes under 15000ms', () async {
    final service = ImageService();
    final imageBytes = await loadTestImage();
    final stopwatch = Stopwatch()..start();

    await service.initializeBackgroundRemover();
    try {
      final result = await service.removeBackgroundOnDevice(imageBytes);

      stopwatch.stop();

      expect(result, isNotNull);
      expect(result.length, greaterThan(0));
      expect(result[0], 137);
      expect(stopwatch.elapsedMilliseconds, lessThan(15000));
    } finally {
      await service.disposeBackgroundRemover();
    }
  });
}
