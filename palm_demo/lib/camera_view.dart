import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'camera_frames.dart';

/// Opens a camera at 1280x720 and streams its frames. Only one frame is handled at a time;
/// frames that arrive meanwhile are dropped.
class PalmCamera {
  PalmCamera(this.onFrame);

  /// Handles one frame. Frames are dropped until the returned future completes.
  final Future<void> Function(CameraImage frame, CameraDescription camera) onFrame;

  CameraController? controller;
  CameraDescription? camera;
  bool front = false;
  bool _busy = false;
  int _generation = 0;

  Future<void> _last = Future.value();

  /// Runs camera opens and closes one at a time: the camera plugin fails if they overlap.
  Future<T> _inTurn<T>(Future<T> Function() task) {
    final result = _last.then((_) => task());
    _last = result.then((_) {}, onError: (_) {});
    return result;
  }

  /// Opens (or reopens) the camera. Returns an error message, or null.
  Future<String?> open() {
    final generation = ++_generation;
    return _inTurn(() => _open(generation));
  }

  Future<void> close() {
    _generation++;
    return _inTurn(_release);
  }

  Future<String?> _open(int generation) async {
    if (generation != _generation) return null;
    await _release();
    final description =
        await findCamera(front ? CameraLensDirection.front : CameraLensDirection.back);
    if (description == null) return 'The camera is not available.';
    front = description.lensDirection == CameraLensDirection.front;
    final next = CameraController(description, ResolutionPreset.high,
        enableAudio: false, imageFormatGroup: CameraFrames.format);
    try {
      await next.initialize();
      // Keep iOS frames portrait and upright whatever the device orientation.
      if (Platform.isIOS) await next.lockCaptureOrientation(DeviceOrientation.portraitUp);
      // The torch stays off.
      try {
        await next.setFlashMode(FlashMode.off);
      } on CameraException {
        // No flash on this camera.
      }
      if (generation != _generation) {
        await next.dispose();
        return null;
      }
      camera = description;
      controller = next;
      await next.startImageStream((frame) {
        if (_busy || generation != _generation) return;
        _busy = true;
        onFrame(frame, description).whenComplete(() => _busy = false);
      });
      return null;
    } on CameraException catch (error) {
      await next.dispose();
      return error.code == 'CameraAccessDenied' || error.code.contains('Permission')
          ? 'Camera permission is needed.'
          : 'The camera is not available.';
    }
  }

  Future<void> _release() async {
    final old = controller;
    controller = null;
    if (old != null) {
      try {
        if (old.value.isStreamingImages) await old.stopImageStream();
      } on CameraException {
        // Already stopped.
      }
      await old.dispose();
    }
  }
}

/// The camera preview filling its space, with [overlay] drawn in upright image coordinates
/// on top. [imageSize] is the analyzed frame size (upright).
class CameraPreviewBox extends StatelessWidget {
  const CameraPreviewBox({super.key, required this.controller, this.overlay});

  final CameraController controller;
  final CustomPainter? overlay;

  @override
  Widget build(BuildContext context) {
    final size = controller.value.previewSize;
    if (!controller.value.isInitialized || size == null) return const ColoredBox(color: Colors.black);
    // previewSize is in sensor orientation (landscape); the app is portrait.
    final width = size.shortestSide;
    final height = size.longestSide;
    return ClipRect(
      child: SizedBox.expand(
        child: FittedBox(
          fit: BoxFit.cover,
          child: SizedBox(
            width: width,
            height: height,
            child: Stack(fit: StackFit.expand, children: [
              CameraPreview(controller),
              if (overlay != null) CustomPaint(painter: overlay),
            ]),
          ),
        ),
      ),
    );
  }
}

/// A palm box with an optional label, in upright image coordinates.
class PalmBox {
  const PalmBox(this.rect, this.color, [this.label]);

  final Rect rect;
  final Color color;
  final String? label;
}

/// Draws the palm box, mirrored for the front camera so it lines up with the preview, and the
/// dashed [guide] frame (parts of the image).
class PalmBoxPainter extends CustomPainter {
  PalmBoxPainter(this.box, this.imageWidth, this.imageHeight, this.mirrored, {this.guide});

  final PalmBox? box;
  final int imageWidth;
  final int imageHeight;
  final bool mirrored;
  final Rect? guide;

  @override
  void paint(Canvas canvas, Size size) {
    final part = guide;
    if (part != null) {
      final dashes = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.width / 200
        ..color = const Color(0xB3FFFFFF);
      final outline = Path()
        ..addRRect(RRect.fromRectAndRadius(
            Rect.fromLTRB(part.left * size.width, part.top * size.height, part.right * size.width,
                part.bottom * size.height),
            Radius.circular(size.width / 16)));
      for (final metric in outline.computeMetrics()) {
        final dash = size.width / 40;
        for (var at = 0.0; at < metric.length; at += dash * 1.8) {
          canvas.drawPath(metric.extractPath(at, at + dash), dashes);
        }
      }
    }
    final current = box;
    if (current == null || imageWidth == 0) return;
    final sx = size.width / imageWidth;
    final sy = size.height / imageHeight;
    var r = Rect.fromLTRB(current.rect.left * sx, current.rect.top * sy, current.rect.right * sx,
        current.rect.bottom * sy);
    if (mirrored) r = Rect.fromLTRB(size.width - r.right, r.top, size.width - r.left, r.bottom);
    final stroke = size.width / 160;
    canvas.drawRRect(
        RRect.fromRectAndRadius(r, Radius.circular(size.width / 32)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..color = current.color);
    final label = current.label;
    if (label == null) return;
    final text = TextPainter(
      text: TextSpan(
          text: label,
          style: TextStyle(color: Colors.white, fontSize: size.width / 22, fontWeight: FontWeight.w600)),
      textDirection: TextDirection.ltr,
    )..layout();
    final pad = size.width / 80;
    final tag = Rect.fromLTWH(r.left, r.top - text.height - pad * 2 - stroke, text.width + pad * 2,
        text.height + pad * 2);
    canvas.drawRRect(RRect.fromRectAndRadius(tag, Radius.circular(pad)), Paint()..color = current.color);
    text.paint(canvas, Offset(tag.left + pad, tag.top + pad));
  }

  @override
  bool shouldRepaint(PalmBoxPainter old) => true;
}

/// A round translucent button for camera screens.
class GlassButton extends StatelessWidget {
  const GlassButton({super.key, required this.icon, required this.tooltip, required this.onPressed});

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.black.withValues(alpha: 0.4),
        shape: const CircleBorder(),
        child: IconButton(
          tooltip: tooltip,
          icon: Icon(icon, color: Colors.white),
          onPressed: onPressed,
        ),
      );
}

/// A text hint on dark glass.
class CameraHint extends StatelessWidget {
  const CameraHint(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(100),
        ),
        child: Text(text, style: const TextStyle(color: Colors.white, fontSize: 15)),
      );
}
