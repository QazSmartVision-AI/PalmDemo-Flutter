import 'package:material_ui/material_ui.dart';

import 'config.dart';
import 'ui.dart';

/// The live camera's "Stop on match" result. "Scan again" (or Back) returns to the camera;
/// "Done" pops true, which closes the camera too.
class LiveMatchScreen extends StatelessWidget {
  const LiveMatchScreen({super.key, required this.name, required this.score});

  final String name;
  final double score;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Person identified')),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(children: [
              const Spacer(),
              Avatar(name, size: 160),
              const SizedBox(height: 24),
              Text(name, style: Theme.of(context).textTheme.headlineMedium?.copyWith(color: AppColors.live)),
              const SizedBox(height: 8),
              Text('Match score ${score.toStringAsFixed(2)} '
                  '(threshold ${Config.matchThreshold.toStringAsFixed(2)})'),
              const Spacer(),
              Row(children: [
                Expanded(
                    child: OutlinedButton(
                        onPressed: () => Navigator.pop(context, false), child: const Text('Scan again'))),
                const SizedBox(width: 12),
                Expanded(
                    child: FilledButton(
                        onPressed: () => Navigator.pop(context, true), child: const Text('Done'))),
              ]),
            ]),
          ),
        ),
      );
}
