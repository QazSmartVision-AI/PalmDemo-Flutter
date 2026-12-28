import 'dart:io';

import 'package:camera/camera.dart';
import 'package:qsvpalm/qsvpalm.dart';

/// Turns camera frames into upright, unmirrored [PalmImage]s, as the SDK expects.
///
/// Android (CameraX) delivers YUV frames in the sensor's orientation, unmirrored: they are
/// rotated by the sensor orientation (the app is portrait-only). iOS delivers BGRA frames
/// already upright (capture orientation locked to portrait) and mirrored for the front
/// camera: they are flipped back.
class CameraFrames {
  static ImageFormatGroup get format =>
      Platform.isIOS ? ImageFormatGroup.bgra8888 : ImageFormatGroup.yuv420;

  static Future<PalmImage> toPalmImage(CameraImage frame, CameraDescription camera) {
    final front = camera.lensDirection == CameraLensDirection.front;
    return PalmImage.fromCameraFrame(
      width: frame.width,
      height: frame.height,
      planes: [for (final p in frame.planes) PalmPlane(p.bytes, p.bytesPerRow, p.bytesPerPixel)],
      rotation: Platform.isIOS ? 0 : camera.sensorOrientation,
      mirror: Platform.isIOS && front,
    );
  }
}

/// Opens a camera by lens direction, falling back to any camera.
Future<CameraDescription?> findCamera(CameraLensDirection direction) async {
  final cameras = await availableCameras();
  if (cameras.isEmpty) return null;
  return cameras.firstWhere((c) => c.lensDirection == direction, orElse: () => cameras.first);
}
