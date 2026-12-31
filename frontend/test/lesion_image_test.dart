import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:oral_ulcer_ai/lesion_image.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('A picker can supply a PNG without a local path', () async {
    final png = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
    );
    final file = XFile.fromData(png, name: 'test.png', mimeType: 'image/png');
    expect(await readLesionImage(file), orderedEquals(png));
  });

  test('Reject invalid and oversized images before preview', () async {
    for (final bytes in [Uint8List(24), Uint8List(12 * 1024 * 1024 + 1)]) {
      final file = XFile.fromData(bytes, name: 'invalid.jpg');
      await expectLater(readLesionImage(file), throwsFormatException);
    }
  });
}
