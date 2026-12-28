import 'package:camera/camera.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qsvpalm/qsvpalm.dart';

import 'camera_frames.dart';
import 'camera_view.dart';
import 'services.dart';
import 'ui.dart';

/// One analyzed camera frame. The image is disposed once [LiveCameraState.process] returns.
class LiveFrame {
  const LiveFrame(this.sdk, this.image, this.palm, this.detectMs, this.mirrored);

  final QsvPalm sdk;
  final PalmImage image;
  final Palm? palm;
  final int detectMs;

  /// True when the preview, and so the overlay, is mirrored.
  final bool mirrored;
}

/// Full-screen camera that hands frames with their detected palm to the subclass, one at a time.
abstract class LiveCameraState<T extends StatefulWidget> extends State<T> with WidgetsBindingObserver {
  late final PalmCamera _camera = PalmCamera(_onFrame);
  String? _error;
  PalmBox? _box;
  int _imageWidth = 0, _imageHeight = 0;
  bool _mirrored = false;
  String _timing = '';

  String get title;
  Rect? get guide => null;

  /// True while frames should be skipped, for example while a dialog is open.
  bool get holding;

  Future<void> process(LiveFrame frame);

  /// Controls below the hint, above the bottom edge.
  Widget bottom(BuildContext context);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _open();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _camera.close();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive) {
      _camera.close();
    } else if (state == AppLifecycleState.resumed && _camera.controller == null) {
      _open();
    }
  }

  Future<void> _open() async {
    final error = await _camera.open();
    if (mounted) setState(() => _error = error);
  }

  void clearBox() => _box = null;

  /// Draws the frame's palm. Call from [process].
  void showPalm(LiveFrame frame, Color color, [String? label]) {
    final palm = frame.palm;
    _imageWidth = frame.image.width;
    _imageHeight = frame.image.height;
    _mirrored = frame.mirrored;
    _box = palm == null
        ? null
        : PalmBox(Rect.fromLTRB(palm.left, palm.top, palm.right, palm.bottom), color, label);
  }

  /// Shows how long the last frame took; null means the step did not run.
  void showTiming(LiveFrame frame, [int? extractMs]) {
    _timing = 'Detect ${frame.detectMs} ms · Extract ${extractMs == null ? '-' : '$extractMs ms'}';
    debugPrint('PalmTime: $_timing');
  }

  Future<void> _onFrame(CameraImage raw, CameraDescription camera) async {
    if (holding || !mounted) return;
    PalmImage? image;
    try {
      final sdk = await Services.sdk();
      image = await CameraFrames.toPalmImage(raw, camera);
      final watch = Stopwatch()..start();
      final palm = await sdk.detect(image);
      if (!mounted) return;
      await process(LiveFrame(sdk, image, palm, watch.elapsedMilliseconds,
          camera.lensDirection == CameraLensDirection.front));
    } on PalmException catch (error) {
      // A license problem cannot be recovered from; anything else may pass.
      if (error.code.startsWith('license') && mounted) setState(() => _error = error.message);
    } finally {
      await image?.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _camera.controller;
    return Scaffold(
      backgroundColor: Colors.black,
      body: _error != null
          ? SafeArea(child: ColoredBox(color: Theme.of(context).colorScheme.surface, child: ErrorView(_error!, button: 'Back')))
          : Stack(fit: StackFit.expand, children: [
              if (controller != null)
                CameraPreviewBox(
                    controller: controller,
                    overlay: PalmBoxPainter(_box, _imageWidth, _imageHeight, _mirrored, guide: guide)),
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: MediaQuery.paddingOf(context).top + 96,
                child: const IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.black54, Colors.transparent]),
                    ),
                  ),
                ),
              ),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(children: [
                    Row(children: [
                      GlassButton(icon: Icons.close, tooltip: 'Close', onPressed: () => Navigator.pop(context)),
                      Expanded(
                          child: Text(title,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                  color: Colors.white, fontSize: 18, fontWeight: FontWeight.w600))),
                      GlassButton(
                          icon: Icons.cameraswitch_outlined,
                          tooltip: 'Switch camera',
                          onPressed: () async {
                            _camera.front = !_camera.front;
                            setState(clearBox);
                            await _open();
                          }),
                    ]),
                    const SizedBox(height: 8),
                    Text(_timing, style: const TextStyle(color: Colors.white70, fontSize: 12)),
                    const Spacer(),
                    bottom(context),
                  ]),
                ),
              ),
            ]),
    );
  }
}

