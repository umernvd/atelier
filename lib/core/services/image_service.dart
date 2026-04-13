import 'dart:typed_data';

import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';

class ImageService {
  factory ImageService() => instance;

  ImageService._internal();

  static final ImageService instance = ImageService._internal();

  static const int _maxCompressedBytes = 500 * 1024;
  final ImagePicker _picker = ImagePicker();

  Future<XFile?> captureImage({required bool fromCamera}) async {
    try {
      final source = fromCamera ? ImageSource.camera : ImageSource.gallery;
      return await _picker.pickImage(source: source);
    } catch (e, st) {
      print('ImageService.captureImage error: $e');
      print(st);
      return null;
    }
  }

  Future<Uint8List?> compressImage(XFile file) async {
    try {
      if (file.path.isEmpty) {
        print('ImageService.compressImage error: file path is empty.');
        return null;
      }

      int quality = 70;
      Uint8List? compressed;

      while (quality >= 20) {
        compressed = await FlutterImageCompress.compressWithFile(
          file.path,
          minWidth: 800,
          minHeight: 800,
          quality: quality,
          format: CompressFormat.jpeg,
        );

        if (compressed == null) {
          print('ImageService.compressImage error: compression returned null.');
          return null;
        }

        if (compressed.lengthInBytes < _maxCompressedBytes) {
          return compressed;
        }

        quality -= 10;
      }

      final size = compressed?.lengthInBytes ?? -1;
      print(
        'ImageService.compressImage warning: unable to compress below 500KB. Final size: $size bytes.',
      );
      return null;
    } catch (e, st) {
      print('ImageService.compressImage error: $e');
      print(st);
      return null;
    }
  }
}
