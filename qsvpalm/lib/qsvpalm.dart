/// On-device palm recognition. Create a [QsvPalm] with your license, load a [PalmImage], detect
/// the palm, extract its template and compare templates.
library;

import 'dart:typed_data';

import 'package:flutter/services.dart';

const MethodChannel _channel = MethodChannel('ai.qazsmartvision.qsvpalm');

/// The license cannot be used, or a call failed.
class PalmException implements Exception {
  const PalmException(this.code, this.message);

  /// For example `licenseExpired`, `licenseAppMismatch`, `licenseInvalid`, `invalidImage`.
  final String code;
  final String message;

  @override
  String toString() => 'PalmException($code): $message';
}

Future<T?> _call<T>(String method, [Map<String, Object?>? arguments]) async {
  try {
    return await _channel.invokeMethod<T>(method, arguments);
  } on PlatformException catch (error) {
    throw PalmException(error.code, error.message ?? error.code);
  }
}

/// One plane of a camera frame.
class PalmPlane {
  const PalmPlane(this.bytes, this.rowStride, [this.pixelStride]);

  final Uint8List bytes;
  final int rowStride;
  final int? pixelStride;
}

/// An upright, unmirrored image held on the native side. Call [dispose] when done.
class PalmImage {
  PalmImage._(this._id, this.width, this.height);

  final int _id;
  final int width;
  final int height;

  static Future<PalmImage> _make(String method, Map<String, Object?> arguments) async {
    final value = (await _channel.invokeMapMethod<String, int>(method, arguments)
        .onError<PlatformException>((e, _) => throw PalmException(e.code, e.message ?? e.code)))!;
    return PalmImage._(value['id']!, value['width']!, value['height']!);
  }

  /// A photo file, turned upright and scaled down so its longest edge is at most [maxEdge].
  static Future<PalmImage> fromFile(String path, {int maxEdge = 1600}) =>
      _make('imageFromFile', {'path': path, 'maxEdge': maxEdge});

  /// A camera frame: three YUV 4:2:0 planes on Android, one BGRA plane on iOS. [rotation]
  /// (0, 90, 180 or 270, Android) turns it upright; [mirror] (iOS) flips a mirrored frame back.
  static Future<PalmImage> fromCameraFrame({
    required int width,
    required int height,
    required List<PalmPlane> planes,
    int rotation = 0,
    bool mirror = false,
  }) =>
      _make('imageFromFrame', {
        'width': width,
        'height': height,
        'rotation': rotation,
        'mirror': mirror,
        'planes': [
          for (final p in planes)
            {'bytes': p.bytes, 'rowStride': p.rowStride, 'pixelStride': p.pixelStride}
        ],
      });

  /// A JPEG copy for display, at most [maxEdge] on its longest side.
  Future<Uint8List> toJpeg({int maxEdge = 512}) async =>
      (await _call<Uint8List>('imageJpeg', {'image': _id, 'maxEdge': maxEdge}))!;

  Future<void> dispose() => _call<void>('imageDispose', {'image': _id});
}

/// One detected palm, in the pixels of the image passed to detect.
class Palm {
  const Palm._(this.left, this.top, this.right, this.bottom, this.confidence, this.isUsable);

  final double left, top, right, bottom;
  final double confidence;

  /// False when the hand side contradicts the landmarks, for example the back of the hand.
  final bool isUsable;
}

/// The Palm SDK. One instance serves the whole app.
class QsvPalm {
  QsvPalm._();

  /// The application ID (bundle ID) the license must be issued for.
  static Future<String> applicationId() async => (await _call<String>('applicationId'))!;

  /// Checks the license and loads the models.
  static Future<QsvPalm> create(String license) async {
    await _call<void>('create', {'license': license});
    return QsvPalm._();
  }

  /// The palm in the image, or null when there is none.
  Future<Palm?> detect(PalmImage image) async {
    final Map<String, Object?>? v;
    try {
      v = await _channel.invokeMapMethod<String, Object?>('detect', {'image': image._id});
    } on PlatformException catch (error) {
      throw PalmException(error.code, error.message ?? error.code);
    }
    if (v == null) return null;
    double n(String key) => (v![key] as num).toDouble();
    return Palm._(n('left'), n('top'), n('right'), n('bottom'), n('confidence'), v['usable'] as bool);
  }

  /// How sharp the palm that [detect] last found in [image] is: higher is sharper.
  Future<double> sharpness(PalmImage image) async =>
      (await _call<double>('sharpness', {'image': image._id}))!;

  /// The 512-byte template of the palm that [detect] last found in [image].
  Future<Uint8List> extractTemplate(PalmImage image) async =>
      (await _call<Uint8List>('extractTemplate', {'image': image._id}))!;

  /// The 1:1 score of [probe] against each of [templates], each in [0, 1].
  static Future<List<double>> scores(Uint8List probe, List<Uint8List> templates) async {
    final values = await _call<List<Object?>>('scores', {'probe': probe, 'templates': templates});
    return [for (final v in values!) (v as num).toDouble()];
  }

  /// The 1:1 score of two templates, in [0, 1].
  static Future<double> verify(Uint8List a, Uint8List b) async => (await scores(a, [b])).single;
}
