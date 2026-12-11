import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'state/conversion_controller.dart';
import 'state/converter_controller.dart';
import 'state/destination_controller.dart';
import 'state/library_controller.dart';
import 'state/online_settings_controller.dart';
import 'theme/theme_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final themeController = ThemeController();
  final libraryController = LibraryController();
  final onlineSettingsController = OnlineSettingsController();

  await Future.wait([
    themeController.load(),
    libraryController.load(),
    onlineSettingsController.load(),
  ]);

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<ThemeController>.value(value: themeController),
        ChangeNotifierProvider<LibraryController>.value(
          value: libraryController,
        ),
        ChangeNotifierProvider<ConverterController>(
          create: (_) => ConverterController(),
        ),
        ChangeNotifierProvider<ConversionController>(
          create: (_) => ConversionController(),
        ),
        ChangeNotifierProvider<DestinationController>(
          create: (_) => DestinationController()..load(),
        ),
        ChangeNotifierProvider<OnlineSettingsController>.value(
          value: onlineSettingsController,
        ),
      ],
      child: const FontLabApp(),
    ),
  );
}
