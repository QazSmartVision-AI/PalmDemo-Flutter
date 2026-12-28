import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'home_screen.dart';
import 'ui.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(const PalmDemoApp());
}

class PalmDemoApp extends StatelessWidget {
  const PalmDemoApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Palm Demo',
        theme: appTheme(Brightness.light),
        darkTheme: appTheme(Brightness.dark),
        home: const HomeScreen(),
      );
}
