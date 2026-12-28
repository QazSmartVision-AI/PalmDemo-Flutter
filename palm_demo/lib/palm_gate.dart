import 'dart:math';
import 'dart:ui';

import 'package:qsvpalm/qsvpalm.dart';

/// Where a live palm must be: [guide] holds the whole palm, as parts of the frame (null:
/// anywhere in it); its middle may be [maxOffCenter] from the frame's; it may move [maxShift]
/// between frames and still count as held still; [minSpan] is its smallest size, as a part of
/// the short side.
class Zone {
  const Zone(this.guide, this.maxOffCenter, this.maxShift, this.minSpan);

  final Rect? guide;
  final double maxOffCenter, maxShift, minSpan;

  /// Strict: an enrolled scan is used for every later match.
  static const enrollment = Zone(Rect.fromLTRB(0.09, 0.15, 0.91, 0.85), 0.10, 0.07, 0.5);

  /// Loose, so that identifying stays quick: the palm only has to be whole in the frame.
  static const identification = Zone(null, 0, 0.12, 0.4);
}

const hintNoPalm = 'Show your open palm';
const hintStill = 'Hold still…';

/// Decides when a live frame is good enough to use: a usable palm, large enough, inside the
/// frame and held still.
class PalmGate {
  PalmGate(this.zone);

  final Zone zone;
  double _x = 0, _y = 0;
  int _still = 0;

  static const _stillFrames = 2;

  void reset() => _still = 0;

  /// Returns the hint to show, or null when this frame can be used.
  String? check(Palm? palm, int width, int height) {
    String? refuse(String hint) {
      reset();
      return hint;
    }

    if (palm == null) return refuse(hintNoPalm);
    if (!palm.isUsable) return refuse('Turn your palm toward the camera');
    final box = Rect.fromLTRB(palm.left, palm.top, palm.right, palm.bottom);
    final side = min(width, height);
    if (max(box.width, box.height) < zone.minSpan * side) return refuse('Move your palm closer');
    final part = zone.guide;
    if (part != null) {
      final guide = Rect.fromLTRB(
          part.left * width, part.top * height, part.right * width, part.bottom * height);
      if (box.width > guide.width || box.height > guide.height) {
        return refuse('Move your palm farther away');
      }
      if (box.left < guide.left ||
          box.top < guide.top ||
          box.right > guide.right ||
          box.bottom > guide.bottom ||
          (box.center.dx - width / 2).abs() > zone.maxOffCenter * width ||
          (box.center.dy - height / 2).abs() > zone.maxOffCenter * height) {
        return refuse('Put your whole palm in the center of the frame');
      }
    } else if (box.left < 1 || box.top < 1 || box.right > width - 1 || box.bottom > height - 1) {
      return refuse('Keep your whole palm in view');
    }
    final moved = (box.center - Offset(_x, _y)).distance;
    _still = _still > 0 && moved < zone.maxShift * side ? _still + 1 : 1;
    _x = box.center.dx;
    _y = box.center.dy;
    return _still < _stillFrames ? hintStill : null;
  }

  /// Whether the palm reaches the edge of the image, so part of it is probably missing.
  static bool isCut(Palm palm, int width, int height) {
    final margin = 0.01 * min(width, height);
    return palm.left < margin ||
        palm.top < margin ||
        palm.right > width - margin ||
        palm.bottom > height - margin;
  }
}
