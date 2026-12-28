import 'package:material_ui/material_ui.dart';
import 'package:qsvpalm/qsvpalm.dart';

/// Brand and status colors (from the QazSmartVision.AI logo: navy to sky blue).
class AppColors {
  static const brandPrimary = Color(0xFF0A2A5C);
  static const brandBright = Color(0xFF2F74E0);
  static const brandAccent = Color(0xFFA9D0F5);
  static const primary = Color(0xFF1F5FC9);
  static const live = Color(0xFF1B7F3B);
  static const liveContainer = Color(0xFFD3F5DC);
  static const spoof = Color(0xFFBA1A1A);
  static const spoofContainer = Color(0xFFFFDAD6);
  static const unknown = Color(0xFFE39B00);
  static const neutralBar = Color(0xFF8A9397);

  // Camera overlays: light text on dark glass.
  static const cameraPanel = Color(0xA6101418);
  static const cameraPanelStroke = Color(0x26FFFFFF);
  static const cameraOnPanelVariant = Color(0xC7FFFFFF);
  static const cameraLive = Color(0xFF6DD58C);
  static const cameraSpoof = Color(0xFFFFB4AB);
}

ThemeData appTheme(Brightness brightness) => ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: ColorScheme.fromSeed(seedColor: AppColors.primary, brightness: brightness),
    );

/// A full-screen error with a button back.
class ErrorView extends StatelessWidget {
  const ErrorView(this.message, {super.key, this.button = 'Choose another photo'});

  final String message;
  final String button;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.error_outline, size: 48, color: Theme.of(context).colorScheme.error),
            const SizedBox(height: 16),
            Text(message, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
            const SizedBox(height: 24),
            FilledButton.tonal(onPressed: () => Navigator.pop(context), child: Text(button)),
          ]),
        ),
      );
}

/// The QazSmartVision mark: a gradient tile with a magnifier and a spark.
class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, this.size = 40});

  final double size;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _LogoPainter());
}

class _LogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 40);
    final tile = RRect.fromRectAndRadius(const Rect.fromLTWH(0, 0, 40, 40), const Radius.circular(12));
    canvas.drawRRect(
        tile,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment(-0.7, -1),
            end: Alignment(0.7, 1),
            colors: [AppColors.brandAccent, AppColors.brandBright, AppColors.brandPrimary],
          ).createShader(const Rect.fromLTWH(0, 0, 40, 40)));
    final stroke = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.6
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(const Offset(18.5, 18.5), 9, stroke);
    canvas.drawLine(const Offset(21.8, 21.8), const Offset(29.4, 29.4), stroke);
    final spark = Path()
      ..moveTo(18.5, 13.6)
      ..cubicTo(18.95, 16.9, 20.1, 18.05, 23.4, 18.5)
      ..cubicTo(20.1, 18.95, 18.95, 20.1, 18.5, 23.4)
      ..cubicTo(18.05, 20.1, 16.9, 18.95, 13.6, 18.5)
      ..cubicTo(16.9, 18.05, 18.05, 16.9, 18.5, 13.6)
      ..close();
    canvas.drawPath(spark, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_LogoPainter oldDelegate) => false;
}

const _avatarColors = [
  Color(0xFF1F5FC9), Color(0xFF00796B), Color(0xFF2E7D32), Color(0xFF8E24AA),
  Color(0xFFC2185B), Color(0xFFD84315), Color(0xFF5D4037), Color(0xFF455A64),
];

/// The round pictures that stand for people: the name's initial on a color, or a hand on gray
/// for a palm that matches nobody. A palm crop would not tell a person who it is, and is
/// biometric data, so none is shown or stored.
class Avatar extends StatelessWidget {
  const Avatar(this.name, {super.key, this.size = 96});

  final String? name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final clean = name?.trim();
    // The same string hash as the Android demo, so a name gets the same color there.
    var hash = 0;
    for (final unit in (clean ?? '').toLowerCase().codeUnits) {
      hash = (hash * 31 + unit) & 0xFFFFFFFF;
    }
    if (hash >= 0x80000000) hash -= 0x100000000;
    return CircleAvatar(
      radius: size / 2,
      backgroundColor: clean == null ? AppColors.neutralBar : _avatarColors[hash % _avatarColors.length],
      foregroundColor: Colors.white,
      child: clean == null
          ? Icon(Icons.front_hand_outlined, size: size * 0.5)
          : Text(clean.isEmpty ? '?' : String.fromCharCode(clean.runes.first).toUpperCase(),
              style: TextStyle(fontSize: size * 0.46, fontWeight: FontWeight.w700)),
    );
  }
}

String people(int count) => '$count ${count == 1 ? 'person' : 'people'}';

String errorText(Object error) =>
    error is PalmException ? error.message : 'Something went wrong: $error';
