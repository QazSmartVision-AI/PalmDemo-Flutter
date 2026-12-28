import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:qsvpalm/qsvpalm.dart';

import 'config.dart';
import 'palm_gate.dart';
import 'palm_store.dart';
import 'services.dart';
import 'ui.dart';

/// The template and a small copy of one photo, or the message explaining why there is none.
class _Analysis {
  const _Analysis({this.template, this.photo, this.error});

  final Uint8List? template;
  final Uint8List? photo;
  final String? error;

  /// Enrolling also rejects cut-off and blurred palms.
  static Future<_Analysis> run(String path, {bool enrolling = false}) async {
    final sdk = await Services.sdk();
    final image = await PalmImage.fromFile(path, maxEdge: Config.maxImageEdge);
    try {
      final palm = await sdk.detect(image);
      if (palm == null) return const _Analysis(error: 'No palm was found in this photo.');
      if (!palm.isUsable) {
        return const _Analysis(error: 'Show the inner side of the hand, flat and facing the camera.');
      }
      if (enrolling && PalmGate.isCut(palm, image.width, image.height)) {
        return const _Analysis(
            error: 'Part of the palm is cut off. Use a photo with the whole palm inside it.');
      }
      if (enrolling && await sdk.sharpness(image) < Config.minSharpness) {
        return const _Analysis(error: 'This photo is too blurry to enroll. Use a sharper one.');
      }
      return _Analysis(template: await sdk.extractTemplate(image), photo: await image.toJpeg());
    } finally {
      await image.dispose();
    }
  }
}

Widget _photo(Uint8List bytes, double size) => ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.14),
      child: Image.memory(bytes, width: size, height: size, fit: BoxFit.cover),
    );

const _progress = Center(
    child: Column(mainAxisSize: MainAxisSize.min, children: [
  CircularProgressIndicator(),
  SizedBox(height: 16),
  Text('Analyzing palm…'),
]));

/// Analyzes a photo and enrolls its palm under a name.
class EnrollScreen extends StatefulWidget {
  const EnrollScreen({super.key, required this.path});

  final String path;

  @override
  State<EnrollScreen> createState() => _EnrollScreenState();
}

class _EnrollScreenState extends State<EnrollScreen> {
  final _name = TextEditingController();
  _Analysis? _analysis;
  String? _error;
  Match? _similar;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _analyze();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _analyze() async {
    try {
      final result = await _Analysis.run(widget.path, enrolling: true);
      final store = await Services.store();
      final template = result.template;
      final best = template == null ? null : (await store.search(template, 1)).firstOrNull;
      if (!mounted) return;
      setState(() {
        _analysis = result;
        _error = result.error;
        // Probably someone already enrolled: suggest adding this photo to them.
        _similar = best != null && best.score > Config.matchThreshold ? best : null;
        _name.text = _similar?.person.name ?? randomName(store.people.map((p) => p.name));
      });
    } catch (error) {
      if (mounted) setState(() => _error = errorText(error));
    }
  }

  Future<void> _enroll() async {
    final template = _analysis?.template;
    final name = _name.text.trim();
    if (template == null || name.isEmpty || _saving) return;
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final store = await Services.store();
      final existing = store.find(name) != null;
      final person = await store.enroll(name, [template]);
      messenger.showSnackBar(SnackBar(
          content: Text(existing
              ? 'Added photo ${person.photoCount} for ${person.name}'
              : '${person.name} enrolled')));
      if (mounted) Navigator.pop(context);
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(errorText(error))));
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final photo = _analysis?.photo;
    return Scaffold(
      appBar: AppBar(title: const Text('Enroll palm')),
      body: _error != null
          ? ErrorView(_error!)
          : photo == null
              ? _progress
              : ListView(padding: const EdgeInsets.all(24), children: [
                  Center(child: _photo(photo, 220)),
                  if (_similar != null) ...[
                    const SizedBox(height: 16),
                    Text(
                        'This looks like ${_similar!.person.name} (score ${_similar!.score.toStringAsFixed(2)}). '
                        'Saving under the same name adds this photo to them.',
                        textAlign: TextAlign.center),
                  ],
                  const SizedBox(height: 24),
                  TextField(
                    controller: _name,
                    decoration: const InputDecoration(labelText: 'Name', border: OutlineInputBorder()),
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                      onPressed: _name.text.trim().isEmpty || _saving ? null : _enroll,
                      child: const Text('Enroll')),
                ]),
    );
  }
}

/// Analyzes a photo and identifies its palm against the enrolled people (1:N).
class IdentifyScreen extends StatefulWidget {
  const IdentifyScreen({super.key, required this.path});

  final String path;

  @override
  State<IdentifyScreen> createState() => _IdentifyScreenState();
}

class _IdentifyScreenState extends State<IdentifyScreen> {
  _Analysis? _analysis;
  String? _error;
  List<Match> _candidates = const [];
  int _enrolled = 0;
  double _searchMillis = 0;

  @override
  void initState() {
    super.initState();
    _identify();
  }

  Future<void> _identify() async {
    try {
      final result = await _Analysis.run(widget.path);
      final store = await Services.store();
      final watch = Stopwatch()..start();
      final template = result.template;
      final candidates =
          template == null ? const <Match>[] : await store.search(template, Config.topMatches);
      if (!mounted) return;
      setState(() {
        _analysis = result;
        _error = result.error;
        _candidates = candidates;
        _searchMillis = watch.elapsedMicroseconds / 1000;
        _enrolled = store.size;
      });
    } catch (error) {
      if (mounted) setState(() => _error = errorText(error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final photo = _analysis?.photo;
    return Scaffold(
      appBar: AppBar(title: const Text('Identify palm')),
      body: _error != null
          ? ErrorView(_error!)
          : photo == null
              ? _progress
              : _result(context, photo),
    );
  }

  Widget _result(BuildContext context, Uint8List photo) {
    final text = Theme.of(context).textTheme;
    final best = _candidates.firstOrNull;
    final match = best != null && best.score > Config.matchThreshold ? best : null;
    const threshold = Config.matchThreshold;
    return ListView(padding: const EdgeInsets.all(20), children: [
      Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
        Column(children: [_photo(photo, 140), const SizedBox(height: 8), const Text('Photo')]),
        Column(children: [
          SizedBox(height: 140, child: Center(child: Avatar(match?.person.name, size: 120))),
          const SizedBox(height: 8),
          const Text('Best match'),
        ]),
      ]),
      const SizedBox(height: 20),
      Text(
          _enrolled == 0 ? 'No one is enrolled yet' : match?.person.name ?? 'Unknown person',
          textAlign: TextAlign.center,
          style: text.headlineSmall?.copyWith(color: match == null ? null : AppColors.live)),
      const SizedBox(height: 4),
      Text(
          _enrolled == 0
              ? 'Enroll a palm first, then identify.'
              : match != null
                  ? 'Match score ${match.score.toStringAsFixed(2)} (threshold ${threshold.toStringAsFixed(2)})'
                  : 'No enrolled person scored above ${threshold.toStringAsFixed(2)}.',
          textAlign: TextAlign.center),
      const SizedBox(height: 20),
      if (_enrolled > 0)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Top matches · ${people(_enrolled)} searched in ${_searchMillis.toStringAsFixed(1)} ms',
                  style: text.titleSmall),
              for (final c in _candidates)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Row(children: [
                    Avatar(c.person.name, size: 40),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(c.person.name),
                        const SizedBox(height: 4),
                        LinearProgressIndicator(
                            value: c.score.clamp(0, 1),
                            color: c.score > threshold ? AppColors.live : AppColors.neutralBar),
                      ]),
                    ),
                    const SizedBox(width: 12),
                    Text(c.score.toStringAsFixed(2)),
                  ]),
                ),
            ]),
          ),
        ),
      const SizedBox(height: 16),
      FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Done')),
    ]);
  }
}
