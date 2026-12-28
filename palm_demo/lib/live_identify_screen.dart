import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'camera_view.dart';
import 'config.dart';
import 'live_camera.dart';
import 'live_match_screen.dart';
import 'palm_gate.dart';
import 'palm_store.dart';
import 'services.dart';
import 'ui.dart';

/// What the bottom panel shows for one frame.
class _Result {
  const _Result(this.enrolled, this.score, this.person);

  final int enrolled;
  final double score;
  final Person? person;
}

/// Identifies from the live camera (1:N).
///
/// Two modes: "Real-time" keeps analyzing and updating the result; "Stop on match" stops once a
/// palm is identified as an enrolled person and opens [LiveMatchScreen]. "Scan again" there
/// resumes; "Done" closes this screen too.
class LiveIdentifyScreen extends StatefulWidget {
  const LiveIdentifyScreen({super.key});

  @override
  State<LiveIdentifyScreen> createState() => _LiveIdentifyScreenState();
}

class _LiveIdentifyScreenState extends LiveCameraState<LiveIdentifyScreen> {
  static const _prefStopOnMatch = 'stopOnMatch';

  final _gate = PalmGate(Zone.identification);
  bool _stopOnMatch = true;
  bool _holding = false;
  String? _hint = hintNoPalm;
  _Result? _result;

  @override
  String get title => 'Identify palm';

  @override
  bool get holding => _holding;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((prefs) {
      if (mounted) setState(() => _stopOnMatch = prefs.getBool(_prefStopOnMatch) ?? true);
    });
  }

  void _setMode(bool stop) {
    setState(() => _stopOnMatch = stop);
    SharedPreferences.getInstance().then((prefs) => prefs.setBool(_prefStopOnMatch, stop));
  }

  @override
  Future<void> process(LiveFrame frame) async {
    final message = _gate.check(frame.palm, frame.image.width, frame.image.height);
    if (message != null) {
      setState(() {
        showTiming(frame);
        showPalm(frame, AppColors.brandAccent);
        // While the palm settles, keep the last result on screen.
        if (message != hintStill) {
          _result = null;
          _hint = message;
        }
      });
      return;
    }
    final watch = Stopwatch()..start();
    final template = await frame.sdk.extractTemplate(frame.image);
    final extractMs = watch.elapsedMilliseconds;
    final store = await Services.store();
    final best = (await store.search(template, 1)).firstOrNull;
    final person = best != null && best.score > Config.matchThreshold ? best.person : null;
    final score = best?.score ?? 0;
    if (!mounted) return;
    // In "Stop on match" mode, an enrolled match ends analysis and opens the result.
    final stop = _stopOnMatch && person != null;
    if (stop) _holding = true;
    setState(() {
      showTiming(frame, extractMs);
      showPalm(frame, person != null ? AppColors.live : AppColors.unknown,
          person?.name ?? 'Unknown person');
      _hint = null;
      _result = _Result(store.size, score, person);
    });
    if (stop) _openMatch(person.name, score);
  }

  Future<void> _openMatch(String name, double score) async {
    final done = await Navigator.push<bool>(
        context, MaterialPageRoute(builder: (_) => LiveMatchScreen(name: name, score: score)));
    if (!mounted) return;
    if (done == true) return Navigator.pop(context);
    // "Scan again", or Back.
    setState(() {
      clearBox();
      _result = null;
      _hint = hintNoPalm;
    });
    _gate.reset();
    _holding = false;
  }

  Widget _mode(String label, bool stop) {
    final selected = _stopOnMatch == stop;
    return Expanded(
      child: GestureDetector(
        onTap: () => _setMode(stop),
        child: Container(
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
              color: selected ? Colors.white : Colors.transparent,
              borderRadius: BorderRadius.circular(100)),
          child: Text(label,
              style: TextStyle(
                  color: selected ? AppColors.brandPrimary : Colors.white, fontWeight: FontWeight.w600)),
        ),
      ),
    );
  }

  @override
  Widget bottom(BuildContext context) {
    final result = _result;
    final person = result?.person;
    final threshold = Config.matchThreshold.toStringAsFixed(2);
    return Column(children: [
      if (result == null)
        CameraHint(_hint ?? hintNoPalm)
      else
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
              color: AppColors.cameraPanel,
              border: Border.all(color: AppColors.cameraPanelStroke),
              borderRadius: BorderRadius.circular(20)),
          child: Row(children: [
            Avatar(person?.name, size: 64),
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                    person?.name ?? (result.enrolled == 0 ? 'No one is enrolled yet' : 'Unknown person'),
                    style: TextStyle(
                        color: person != null ? AppColors.cameraLive : Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w700)),
                Text(
                    person != null
                        ? 'Match score ${result.score.toStringAsFixed(2)} (threshold $threshold)'
                        : result.enrolled == 0
                            ? 'Enroll a palm first, then identify.'
                            : 'Closest score ${result.score.toStringAsFixed(2)} (threshold $threshold)',
                    style: const TextStyle(color: AppColors.cameraOnPanelVariant)),
              ]),
            ),
          ]),
        ),
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: AppColors.cameraPanel, borderRadius: BorderRadius.circular(100)),
        child: Row(children: [_mode('Real-time', false), _mode('Stop on match', true)]),
      ),
    ]);
  }
}
