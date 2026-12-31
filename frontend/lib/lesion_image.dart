import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:image_picker/image_picker.dart';

/// Match the server's upload limits before replacing a valid preview.
Future<Uint8List> readLesionImage(XFile file) async {
  if (await file.length() > 12 * 1024 * 1024) {
    throw const FormatException('Image exceeds 12 MB');
  }
  final bytes = await file.readAsBytes();
  if (bytes.length < 12 ||
      !(bytes[0] == 0xff && bytes[1] == 0xd8 ||
          bytes[0] == 0x89 && String.fromCharCodes(bytes, 1, 4) == 'PNG' ||
          String.fromCharCodes(bytes, 0, 4) == 'RIFF' &&
              String.fromCharCodes(bytes, 8, 12) == 'WEBP')) {
    throw const FormatException('Choose a JPEG, PNG or WebP image');
  }
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  try {
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    try {
      // Encoded descriptors expose dimensions only on native platforms.
      if (!kIsWeb && descriptor.width * descriptor.height > 20000000) {
        throw const FormatException('Choose an image under 20 megapixels');
      }
      final codec = await descriptor.instantiateCodec(
        targetWidth: kIsWeb ? null : 64,
      );
      try {
        final image = (await codec.getNextFrame()).image;
        final pixels = image.width * image.height;
        image.dispose();
        if (pixels > 20000000) {
          throw const FormatException('Choose an image under 20 megapixels');
        }
      } finally {
        codec.dispose();
      }
    } finally {
      descriptor.dispose();
    }
  } finally {
    buffer.dispose();
  }
  return bytes;
}
