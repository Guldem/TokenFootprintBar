import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter_test/flutter_test.dart';
import 'package:tokenfootprint/core/format.dart';
import 'package:macos_ui/macos_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tokenfootprint/app/controller.dart';
import 'package:tokenfootprint/app/strings.dart';
import 'package:tokenfootprint/core/factors.dart';
import 'package:tokenfootprint/core/models.dart';
import 'package:tokenfootprint/ui/kit.dart';
import 'package:tokenfootprint/ui/macos_kit.dart';
import 'package:tokenfootprint/ui/material_kit.dart';
import 'package:tokenfootprint/ui/popover.dart';

/// Set TOKENFOOTPRINT_SHOTS to a folder to also write PNGs of each screen.
final shotsDir = Platform.environment['TOKENFOOTPRINT_SHOTS'];

Future<void> loadFonts() async {
  final system = File('/System/Library/Fonts/SFNS.ttf');
  if (system.existsSync()) {
    final bytes = system.readAsBytesSync();
    for (final family in ['.AppleSystemUIFont', '.SF Pro Text', 'Roboto']) {
      await (FontLoader(family)
            ..addFont(Future.value(ByteData.sublistView(bytes))))
          .load();
    }
  }
  await (FontLoader('packages/cupertino_icons/CupertinoIcons')
        ..addFont(rootBundle
            .load('packages/cupertino_icons/assets/CupertinoIcons.ttf')))
      .load();
}

AppController fakeController() {
  final now = DateTime(2026, 12, 2, 15);
  TokenCounts t(int k) => TokenCounts(
      input: 40 * k, output: 900 * k, cacheWrite: 30000 * k, cacheRead: 400000 * k);
  return AppController(AppPaths(dataDir: '/nonexistent', home: '/nonexistent'))
    ..factors = Factors.parse(File('assets/factors.yaml').readAsStringSync())
    ..hasSynced = true
    ..daily = [
      for (var i = 0; i < 7; i++) ...[
        DailyUsage(
            day: dayKey(DateTime(now.year, now.month, now.day - i)),
            source: 'claude_code',
            model: 'claude-opus-4-6',
            tokens: t(3 + (i * 5) % 7)),
        DailyUsage(
            day: dayKey(DateTime(now.year, now.month, now.day - i)),
            source: 'opencode',
            model: i.isEven ? 'gemini-3.8-flash' : 'some-new-model',
            tokens: t(8 - i)),
      ],
    ];
}

void main() {
  setUpAll(() async {
    await loadFonts();
    // macos_ui asks a native plugin for the system accent colour.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('appkit_ui_element_colors'),
            (call) async => {'hueComponent': 0.6});
  });

  final boundaryKey = GlobalKey();

  Future<void> pump(WidgetTester tester, Kit kit, Brightness brightness,
      AppController controller, String language) async {
    tester.view
      ..physicalSize = popoverSize * 2
      ..devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.platformBrightnessTestValue = brightness;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

    final popover = Popover(
      controller: controller,
      kit: kit,
      strings: Strings.forLanguage(language),
      onQuit: () {},
      now: () => DateTime(2026, 12, 2, 15),
    );
    final dark = brightness == Brightness.dark;
    await tester.pumpWidget(RepaintBoundary(
      key: boundaryKey,
      child: kit is MacosKit
          ? ColoredBox(
              // Stand-in for the native popover material behind the UI.
              color: dark ? const Color(0xFF2A2A2C) : const Color(0xFFECECEC),
              child: MacosApp(
                debugShowCheckedModeBanner: false,
                theme: MacosThemeData.light(),
                darkTheme: MacosThemeData.dark(),
                home: popover,
              ),
            )
          : MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: ThemeData(colorSchemeSeed: const Color(0xFF2E9E5C)),
              darkTheme: ThemeData(
                  colorSchemeSeed: const Color(0xFF2E9E5C),
                  brightness: Brightness.dark),
              home: Scaffold(body: popover),
            ),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> shot(WidgetTester tester, String name) async {
    final dir = shotsDir;
    if (dir == null) return;
    await tester.runAsync(() async {
      final boundary = boundaryKey.currentContext!.findRenderObject()
          as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 2);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$dir/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
    });
  }

  for (final (name, kit) in <(String, Kit)>[
    ('macos', const MacosKit()),
    ('material', const MaterialKit()),
  ]) {
    testWidgets('$name: a metric row works with keyboard and screen reader',
        (tester) async {
      final semantics = tester.ensureSemantics();
      final controller = fakeController();
      await pump(tester, kit, Brightness.light, controller, 'nl');

      final row = find.text('Water');
      expect(tester.getSemantics(row),
          isSemantics(isButton: true, isSelected: false));
      Focus.of(tester.element(row)).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(controller.menuBarMetric, Metric.water);
      expect(tester.getSemantics(row),
          isSemantics(isButton: true, isSelected: true));
      semantics.dispose();
    });

    testWidgets('$name: details per model and a picked grid region',
        (tester) async {
      final controller = fakeController();
      await pump(tester, kit, Brightness.light, controller, 'nl');
      await tester.tap(find.text('Details…'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Per model · CO₂'), findsOneWidget);
      expect(find.text('claude-opus-4-6'), findsOneWidget);
      expect(find.text('some-new-model'), findsNothing); // not used today
      await shot(tester, '$name-details');
      await tester.tap(find.text('Week'));
      await tester.pumpAndSettle();
      expect(find.text('some-new-model'), findsOneWidget);

      await tester.tap(find.textContaining('Terug'));
      await tester.pumpAndSettle();
      controller.setGridRegion('eu');
      await tester.tap(find.text('Aannames…'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Stroomnet voor CO₂'), findsOneWidget);
      expect(find.text('Europese Unie'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('210 · 210 · 210'), 80,
          scrollable: find.byType(Scrollable).first);
      await shot(tester, '$name-region');
    });

    testWidgets('$name: warnings fit and new defaults can be kept',
        (tester) async {
      final controller = fakeController()
        ..failedSources = ['opencode']
        ..storageError = 'Permission denied: /nonexistent'
        ..newDefaultsAvailable = true;
      await pump(tester, kit, Brightness.light, controller, 'nl');
      expect(tester.takeException(), isNull);
      expect(find.textContaining('niet beschrijfbaar'), findsOneWidget);
      await shot(tester, '$name-warnings');

      await tester.tap(find.text('Aannames…'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Open logbestand'), findsOneWidget);
      expect(find.textContaining('nieuwe standaardwaarden'), findsOneWidget);
      expect(find.textContaining('Permission denied'), findsOneWidget);
      await shot(tester, '$name-new-defaults');
      await tester.tap(find.text('Behoud mijne'));
      await tester.pumpAndSettle();
      expect(controller.newDefaultsAvailable, isFalse);
      expect(find.text('Behoud mijne'), findsNothing);
    });

    testWidgets('$name: overview and assumptions fit without overflow',
        (tester) async {
      final controller = fakeController();
      await pump(tester, kit, Brightness.light, controller, 'nl');

      expect(find.text('Energie'), findsOneWidget);
      expect(find.textContaining('meter autorijden'), findsOneWidget);
      expect(find.text('Tokens'), findsOneWidget);

      // Hovering the last bar shows that day in the heading.
      final heading = find.text('CO₂ per dag, afgelopen 7 dagen');
      final below = tester.getRect(heading).bottom + 20;
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(Offset(popoverSize.width - 20, below));
      await tester.pump();
      expect(find.textContaining('wo 2 dec · '), findsOneWidget);
      expect(heading, findsNothing);
      await mouse.moveTo(Offset(20, below));
      await tester.pump();
      expect(find.textContaining('do 26 nov · '), findsOneWidget);
      await mouse.moveTo(Offset.zero);
      await tester.pump();
      expect(heading, findsOneWidget);
      expect(find.textContaining('Claude Code'), findsOneWidget);
      expect(find.textContaining('OpenCode'), findsOneWidget);
      await shot(tester, '${name}_overview_light');

      // Clicking a metric row makes the chart follow it.
      await tester.tap(find.text('Water'));
      await tester.pump();
      expect(find.text('Water per dag, afgelopen 7 dagen'), findsOneWidget);
      expect(controller.menuBarMetric, Metric.water);
      await shot(tester, '${name}_overview_water');

      // Tokens can be picked in the same way.
      await tester.tap(find.text('Tokens'));
      await tester.pump();
      expect(find.text('Tokens per dag, afgelopen 7 dagen'), findsOneWidget);
      expect(controller.menuBarMetric, Metric.tokens);
      await tester.tap(find.text('Water'));
      await tester.pump();

      await tester.tap(find.text('Week'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aannames…'));
      await tester.pumpAndSettle();
      expect(find.text('*opus*'), findsOneWidget);
      expect(find.textContaining('some-new-model'), findsOneWidget);
      await shot(tester, '${name}_assumptions_light');
      expect(tester.takeException(), isNull);
    });

    testWidgets('$name: dark, English, config error and empty period',
        (tester) async {
      final controller = fakeController()
        ..daily = const []
        ..configError = 'line 12: expected a number'
        ..failedSources = const ['opencode'];
      await pump(tester, kit, Brightness.dark, controller, 'en');
      expect(find.textContaining('line 12'), findsOneWidget);
      expect(find.text('No usage found in this period.'), findsOneWidget);
      expect(find.text('OpenCode could not be read.'), findsOneWidget);
      await shot(tester, '${name}_empty_dark');
      expect(tester.takeException(), isNull);
    });
  }
}
