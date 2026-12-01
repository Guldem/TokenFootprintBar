import 'dart:io' show Platform;
import 'dart:ui' show PlatformDispatcher;

import 'package:macos_ui/macos_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'app/controller.dart';
import 'app/shell.dart';
import 'app/strings.dart';
import 'ui/macos_kit.dart';
import 'ui/material_kit.dart';
import 'ui/popover.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final controller = AppController(await AppPaths.resolve());
  await controller.init();
  final strings =
      Strings.forLanguage(PlatformDispatcher.instance.locale.languageCode);
  final shell = Shell(controller, strings)..init();

  runApp(TokenFootprintApp(
      controller: controller, strings: strings, onQuit: shell.quit));
}

class TokenFootprintApp extends StatelessWidget {
  const TokenFootprintApp({
    super.key,
    required this.controller,
    required this.strings,
    required this.onQuit,
  });

  final AppController controller;
  final Strings strings;
  final VoidCallback onQuit;

  @override
  Widget build(BuildContext context) {
    if (Platform.isMacOS) {
      // No background here: the window's native popover material shows through.
      return MacosApp(
        title: 'TokenFootprint',
        debugShowCheckedModeBanner: false,
        theme: MacosThemeData.light(),
        darkTheme: MacosThemeData.dark(),
        home: Popover(
          controller: controller,
          kit: const MacosKit(),
          strings: strings,
          onQuit: onQuit,
        ),
      );
    }
    const seed = Color(0xFF2E9E5C);
    return MaterialApp(
      title: 'TokenFootprint',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: seed),
      darkTheme: ThemeData(colorSchemeSeed: seed, brightness: Brightness.dark),
      home: Scaffold(
        body: Popover(
          controller: controller,
          kit: const MaterialKit(),
          strings: strings,
          onQuit: onQuit,
        ),
      ),
    );
  }
}
