import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:web/web.dart' as web;

VoidCallback listenForDrops(
  GlobalKey target,
  Future<void> Function(XFile) onFile,
) {
  bool inside(web.DragEvent e) {
    final context = target.currentContext;
    if (context == null || ModalRoute.of(context)?.isCurrent != true) {
      return false;
    }
    final box = context.findRenderObject() as RenderBox;
    return box.hasSize &&
        box.paintBounds.contains(
          box.globalToLocal(Offset(e.clientX.toDouble(), e.clientY.toDouble())),
        );
  }

  final over = ((web.DragEvent e) {
    if (inside(e)) e.preventDefault();
  }).toJS;
  final drop = ((web.DragEvent e) {
    if (!inside(e)) return;
    e.preventDefault();
    final file = e.dataTransfer?.files.item(0);
    if (file == null) return;
    final url = web.URL.createObjectURL(file);
    onFile(
      XFile(url, name: file.name, mimeType: file.type, length: file.size),
    ).whenComplete(() => web.URL.revokeObjectURL(url));
  }).toJS;
  web.window.addEventListener('dragover', over);
  web.window.addEventListener('drop', drop);
  return () {
    web.window.removeEventListener('dragover', over);
    web.window.removeEventListener('drop', drop);
  };
}

Future<XFile?> capturePhoto(BuildContext context) async {
  final stream = await web.window.navigator.mediaDevices
      .getUserMedia(
        web.MediaStreamConstraints(video: true.toJS, audio: false.toJS),
      )
      .toDart;
  final video = web.HTMLVideoElement()
    ..muted = true
    ..playsInline = true
    ..srcObject = stream;
  try {
    await video.play().toDart.timeout(const Duration(seconds: 10));
    if (!context.mounted) return null;
    return await showDialog<XFile>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Capture lesion'),
        content: SizedBox(
          width: 540,
          child: AspectRatio(
            aspectRatio: video.videoWidth / video.videoHeight,
            child: HtmlElementView.fromTagName(
              tagName: 'div',
              onElementCreated: (element) {
                video.style
                  ..width = '100%'
                  ..height = '100%';
                (element as web.HTMLDivElement).append(video);
              },
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Cancel'),
          ),
          FilledButton.icon(
            icon: const Icon(Icons.camera_alt),
            label: const Text('Capture'),
            onPressed: () {
              final canvas = web.HTMLCanvasElement()
                ..width = video.videoWidth
                ..height = video.videoHeight;
              canvas.context2D.drawImage(video, 0, 0);
              final data = canvas.toDataURL('image/jpeg', 0.92.toJS);
              Navigator.pop(
                dialog,
                XFile.fromData(
                  base64Decode(data.split(',').last),
                  name: 'capture.jpg',
                  mimeType: 'image/jpeg',
                ),
              );
            },
          ),
        ],
      ),
    );
  } finally {
    for (final track in stream.getTracks().toDart) {
      track.stop();
    }
    video.srcObject = null;
    video.remove();
  }
}
