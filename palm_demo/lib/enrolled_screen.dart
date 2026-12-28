import 'package:material_ui/material_ui.dart';

import 'palm_store.dart';
import 'services.dart';
import 'ui.dart';

/// Grid of enrolled people with their initials.
class EnrolledScreen extends StatefulWidget {
  const EnrolledScreen({super.key});

  @override
  State<EnrolledScreen> createState() => _EnrolledScreenState();
}

class _EnrolledScreenState extends State<EnrolledScreen> {
  List<Person> _people = const [];
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _change((_) async {});
  }

  /// Runs a store change, reports a failure, then reloads the grid.
  Future<void> _change(Future<void> Function(PalmStore store) task) async {
    final store = await Services.store();
    try {
      await task(store);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(error))));
    }
    if (mounted) {
      setState(() {
        _people = store.people;
        _loaded = true;
      });
    }
  }

  Future<bool> _confirm(String title, String message, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
            TextButton(onPressed: () => Navigator.pop(context, true), child: Text(action)),
          ],
        ),
      ) ??
      false;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Enrolled palms'),
            Text(people(_people.length), style: Theme.of(context).textTheme.bodySmall),
          ]),
          actions: [
            if (_people.isNotEmpty)
              IconButton(
                  tooltip: 'Delete all',
                  icon: const Icon(Icons.delete_sweep_outlined),
                  onPressed: () async {
                    if (await _confirm('Delete all enrolled palms?',
                        "Everyone's palm data will be removed from this device.", 'Delete all')) {
                      _change((store) => store.clear());
                    }
                  }),
          ],
        ),
        body: !_loaded
            ? const SizedBox()
            : _people.isEmpty
                ? const Center(
                    child: Padding(
                        padding: EdgeInsets.all(32),
                        child: Text('No palms enrolled\n\nUse Enroll palm on the home screen to add people.',
                            textAlign: TextAlign.center)))
                : GridView.count(
                    crossAxisCount: 2,
                    padding: const EdgeInsets.all(12),
                    childAspectRatio: 0.85,
                    children: [
                      for (final p in _people)
                        Card(
                          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                            Avatar(p.name, size: 80),
                            const SizedBox(height: 10),
                            Text(p.name, style: Theme.of(context).textTheme.titleMedium),
                            Text(
                                '${p.photoCount} ${p.photoCount == 1 ? 'photo' : 'photos'}\n'
                                '${MaterialLocalizations.of(context).formatShortDate(p.enrolledAt)}',
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.bodySmall),
                            IconButton(
                                tooltip: 'Delete',
                                icon: const Icon(Icons.delete_outline),
                                onPressed: () async {
                                  if (await _confirm('Delete ${p.name}?',
                                      'Their palm data will be removed from this device.', 'Delete')) {
                                    _change((store) => store.delete(p.id));
                                  }
                                }),
                          ]),
                        ),
                    ],
                  ),
      );
}
