import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

const _steps = [
  (
    'Add the plugin',
    'pubspec.yaml',
    '''
dependencies:
  qsvpalm:
    path: ../qsvpalm'''
  ),
  (
    'Create the SDK',
    'Once, with the license for your app ID',
    '''
final sdk = await QsvPalm.create(license);'''
  ),
  (
    'Detect and extract',
    'A photo file',
    '''
final image = await PalmImage.fromFile(path);
final palm = await sdk.detect(image);
if (palm != null && palm.isUsable) {
  final template = await sdk.extractTemplate(image);
}
await image.dispose();'''
  ),
  (
    'Camera frames',
    'From the camera plugin: YUV 4:2:0 on Android, BGRA on iOS',
    '''
final image = await PalmImage.fromCameraFrame(
  width: frame.width,
  height: frame.height,
  planes: [
    for (final p in frame.planes)
      PalmPlane(p.bytes, p.bytesPerRow, p.bytesPerPixel)
  ],
  rotation: Platform.isIOS ? 0 : camera.sensorOrientation,
  mirror: Platform.isIOS &&
      camera.lensDirection == CameraLensDirection.front,
);'''
  ),
  (
    'Compare',
    'Scores above 0.71 are the same palm',
    '''
final score = await QsvPalm.verify(first, second);
final samePalm = score > 0.71;'''
  ),
];

/// How to add the SDK and read a first result.
class QuickstartScreen extends StatelessWidget {
  const QuickstartScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Quickstart')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text('Detect and compare palms on the device, in a photo or a camera frame.'),
        for (final (i, (title, note, code)) in _steps.indexed) ...[
          const SizedBox(height: 20),
          Text('${i + 1}. $title', style: theme.textTheme.titleMedium),
          Text(note, style: theme.textTheme.bodySmall),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.all(12),
                  child: Text(code, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
                ),
              ),
              IconButton(
                  tooltip: 'Copy',
                  icon: const Icon(Icons.copy, size: 18),
                  onPressed: () => Clipboard.setData(ClipboardData(text: code))),
            ]),
          ),
        ],
      ]),
    );
  }
}
