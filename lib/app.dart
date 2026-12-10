import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'features/shell/app_shell.dart';
import 'theme/app_theme.dart';
import 'theme/theme_controller.dart';

class FontLabApp extends StatelessWidget {
  const FontLabApp({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ThemeController>();
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'FontLab',
      theme: buildLightTheme(),
      darkTheme: buildDarkTheme(),
      themeMode: controller.mode,
      home: const AppShell(),
    );
  }
}
