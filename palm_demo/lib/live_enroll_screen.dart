import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:qsvpalm/qsvpalm.dart';

import 'camera_view.dart';
import 'config.dart';
import 'live_camera.dart';
import 'palm_gate.dart';
import 'palm_store.dart';
import 'services.dart';
import 'ui.dart';

/// Enrolls from the live camera without a shutter: takes [samples] templates of the same palm
/// while it is held still, then asks for a name.
class LiveEnrollScreen extends StatefulWidget {
  const LiveEnrollScreen({super.key});

  static const samples = 3;

  @override
  State<LiveEnrollScreen> createState() => _LiveEnrollScreenState();
}

class _LiveEnrollScreenState extends LiveCameraState<LiveEnrollScreen> {
  static const _sampleGap = Duration(milliseconds: 400);

  final _gate = PalmGate(Zone.enrollment);
  final List<Uint8List> _templates = [];
  DateTime _lastSample = DateTime(0);
  String _hint = hintNoPalm;
  bool _holding = false;

  @override
  String get title => 'Enroll palm';

  @override
  Rect? get guide => Zone.enrollment.guide;

  @override
  bool get holding => _holding;

  @override
  Future<void> process(LiveFrame frame) async {
    var message = _gate.check(frame.palm, frame.image.width, frame.image.height);
    int? extractMs;
    // A short pause between samples so they are not the same instant.
    if (message == null && DateTime.now().difference(_lastSample) >= _sampleGap) {
      // A blurred scan would be stored and weaken every later match.
      if (await frame.sdk.sharpness(frame.image) < Config.minSharpness) {
        message = 'Image is blurry. Hold still';
      } else {
        final watch = Stopwatch()..start();
        final template = await frame.sdk.extractTemplate(frame.image);
        extractMs = watch.elapsedMilliseconds;
        if (_templates.isNotEmpty &&
            await QsvPalm.verify(_templates.first, template) <= Config.matchThreshold) {
          message = 'Keep showing the same palm';
        } else {
          _templates.add(template);
          _lastSample = DateTime.now();
        }
      }
    }
    if (!mounted) return;
    final done = _templates.length >= LiveEnrollScreen.samples;
    if (done) _holding = true;
    setState(() {
      showTiming(frame, extractMs);
      showPalm(frame, message == null ? AppColors.live : AppColors.brandAccent);
      final count = _templates.length;
      _hint = message != null && count == 0
          ? message
          : '${message ?? hintStill}  $count/${LiveEnrollScreen.samples}';
    });
    if (done) _askName([..._templates]);
  }

  Future<void> _askName(List<Uint8List> samples) async {
    final store = await Services.store();
    final best = (await store.search(samples.first, 1)).firstOrNull;
    final similar = best != null && best.score > Config.matchThreshold ? best.person : null;
    final names = [for (final p in store.people) p.name];
    if (!mounted) return;
    final name = TextEditingController(text: similar?.name ?? randomName(names));
    name.selection = TextSelection(baseOffset: 0, extentOffset: name.text.length);
    final choice = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (context) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: const Text('Name'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            if (similar != null)
              Text('This palm looks like ${similar.name}. Saving under the same name adds these scans to them.'),
            TextField(controller: name),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, 'again'), child: const Text('Scan again')),
            TextButton(onPressed: () => Navigator.pop(context, 'cancel'), child: const Text('Cancel')),
            TextButton(onPressed: () => Navigator.pop(context, 'save'), child: const Text('Enroll')),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (choice == 'again') {
      _templates.clear();
      _gate.reset();
      _holding = false;
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    if (choice == 'save') {
      final value = name.text.trim().isEmpty ? randomName(names) : name.text.trim();
      try {
        await store.enroll(value, samples);
        messenger.showSnackBar(SnackBar(content: Text('$value enrolled')));
      } catch (error) {
        messenger.showSnackBar(SnackBar(content: Text(errorText(error))));
      }
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget bottom(BuildContext context) => CameraHint(_hint);
}
