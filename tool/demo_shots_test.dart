// Renders the images for the README with made-up demo data:
//
//   flutter test tool/demo_shots_test.dart
//   ./tool/make_demo_gif.sh
//
// The frames are drawn by the widget test renderer, not captured from a
// running app, so the window chrome around the popover is an illustration.
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:macos_ui/macos_ui.dart';
import 'package:tokenfootprint/app/controller.dart';
import 'package:tokenfootprint/app/strings.dart';
import 'package:tokenfootprint/core/factors.dart';
import 'package:tokenfootprint/core/format.dart';
import 'package:tokenfootprint/core/models.dart';
import 'package:tokenfootprint/core/summary.dart';
import 'package:tokenfootprint/ui/macos_kit.dart';
import 'package:tokenfootprint/ui/popover.dart';

const outDir = 'docs/images';
const sceneSize = Size(440, 640);
const popoverOrigin = Offset(50, 40);
final now = DateTime(2026, 11, 19, 16);
late final ui.Image trayIcon;

Future<void> loadFonts() async {
  Future<void> load(String family, String path) async {
    final file = File(path);
    if (!file.existsSync()) return;
    await (FontLoader(family)
          ..addFont(Future.value(ByteData.sublistView(file.readAsBytesSync()))))
        .load();
  }

  for (final family in ['.AppleSystemUIFont', '.SF Pro Text']) {
    await load(family, '/System/Library/Fonts/SFNS.ttf');
  }
  await load('Apple Color Emoji', '/System/Library/Fonts/Apple Color Emoji.ttc');
  await (FontLoader('packages/cupertino_icons/CupertinoIcons')
        ..addFont(rootBundle
            .load('packages/cupertino_icons/assets/CupertinoIcons.ttf')))
      .load();
}

AppController demoController() {
  final random = math.Random(7);
  final daily = <DailyUsage>[];
  for (var i = 0; i < 30; i++) {
    final day = DateTime(now.year, now.month, now.day - i);
    if (day.weekday > 5) continue; // quiet weekends
    final busy = 0.4 + random.nextDouble() * 1.4;
    TokenCounts t(double scale) => TokenCounts(
          input: (9000 * scale * busy).round(),
          output: (260000 * scale * busy).round(),
          cacheWrite: (4.5e6 * scale * busy).round(),
          cacheRead: (95e6 * scale * busy).round(),
        );
    daily
      ..add(DailyUsage(
          day: dayKey(day),
          source: 'claude_code',
          model: 'claude-opus-4-6',
          tokens: t(1)))
      ..add(DailyUsage(
          day: dayKey(day),
          source: 'claude_code',
          model: 'claude-sonnet-4-6',
          tokens: t(0.5)))
      ..add(DailyUsage(
          day: dayKey(day),
          source: 'opencode',
          model: 'gemini-3-pro',
          tokens: t(0.6)));
  }
  return AppController(AppPaths(dataDir: '/nonexistent', home: '/nonexistent'))
    ..factors = Factors.parse(File('assets/factors.yaml').readAsStringSync())
    ..hasSynced = true
    ..daily = daily;
}

/// A desktop backdrop, a menu bar with the tray item, and the popover.
class Scene extends StatelessWidget {
  const Scene({
    super.key,
    required this.controller,
    required this.dark,
    required this.cursor,
  });

  final AppController controller;
  final bool dark;
  final ValueNotifier<Offset?> cursor;

  @override
  Widget build(BuildContext context) {
    const strings = Strings('en');
    final ink = dark ? const Color(0xFFFFFFFF) : const Color(0xFF000000);
    return Stack(
      children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: dark
                    ? const [Color(0xFF12322A), Color(0xFF1B2440)]
                    : const [Color(0xFF9FD8B8), Color(0xFF8DB8E8)],
              ),
            ),
          ),
        ),
        // Menu bar.
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: 28,
          child: ColoredBox(
            color: (dark ? const Color(0xFF000000) : const Color(0xFFFFFFFF))
                .withValues(alpha: 0.35),
            child: ListenableBuilder(
              listenable: controller,
              builder: (context, _) {
                final metric = controller.menuBarMetric;
                final today = summarize(
                    controller.factors!, controller.daily, Period.today, now);
                return Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    RawImage(
                        image: trayIcon,
                        width: 16,
                        height: 16,
                        color: ink,
                        colorBlendMode: BlendMode.srcIn),
                    const SizedBox(width: 5),
                    Text(
                      formatMetric(
                          metric, today.impact.mid.of(metric), strings.locale),
                      style: TextStyle(
                          fontFamily: '.AppleSystemUIFont',
                          fontSize: 13,
                          color: ink,
                          decoration: TextDecoration.none),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
        Positioned(
          left: popoverOrigin.dx,
          top: popoverOrigin.dy,
          width: popoverSize.width,
          height: popoverSize.height,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              boxShadow: const [
                BoxShadow(
                    color: Color(0x55000000), blurRadius: 30, offset: Offset(0, 12)),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: ColoredBox(
                color: dark ? const Color(0xF22A2A2C) : const Color(0xF2ECECEC),
                child: MacosApp(
                  debugShowCheckedModeBanner: false,
                  theme: MacosThemeData.light(),
                  darkTheme: MacosThemeData.dark(),
                  home: Popover(
                    controller: controller,
                    kit: const MacosKit(),
                    strings: strings,
                    onQuit: () {},
                    now: () => now,
                  ),
                ),
              ),
            ),
          ),
        ),
        ValueListenableBuilder(
          valueListenable: cursor,
          builder: (context, at, _) => at == null
              ? const SizedBox()
              : Positioned(
                  left: at.dx,
                  top: at.dy,
                  child: const IgnorePointer(
                    child: CustomPaint(
                        size: Size(14, 20), painter: _CursorPainter()),
                  ),
                ),
        ),
      ],
    );
  }
}

class _CursorPainter extends CustomPainter {
  const _CursorPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(0, 16)
      ..lineTo(4, 12.5)
      ..lineTo(7, 19)
      ..lineTo(9.5, 18)
      ..lineTo(6.5, 11.5)
      ..lineTo(12, 11.5)
      ..close();
    canvas
      ..drawPath(path, Paint()..color = const Color(0xFF000000))
      ..drawPath(
          path,
          Paint()
            ..color = const Color(0xFFFFFFFF)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2
            ..strokeJoin = StrokeJoin.round);
  }

  @override
  bool shouldRepaint(_CursorPainter old) => false;
}

void main() {
  final boundaryKey = GlobalKey();
  final cursor = ValueNotifier<Offset?>(null);

  setUpAll(() async {
    await loadFonts();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('appkit_ui_element_colors'),
            (call) async => {'hueComponent': 0.6});
    Directory(outDir).createSync(recursive: true);
  });

  Future<void> pump(WidgetTester tester, AppController controller,
      {required bool dark}) async {
    tester.view
      ..physicalSize = sceneSize * 2
      ..devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.platformBrightnessTestValue =
        dark ? Brightness.dark : Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    cursor.value = null;
    debugDisableShadows = false; // tests draw shadows as solid blocks otherwise
    addTearDown(() => debugDisableShadows = true);
    await tester.pumpWidget(const SizedBox()); // drop the previous state
    await tester.pumpWidget(Directionality(
      textDirection: TextDirection.ltr,
      child: RepaintBoundary(
        key: boundaryKey,
        child: Scene(controller: controller, dark: dark, cursor: cursor),
      ),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> shot(WidgetTester tester, String name) async {
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      final boundary = boundaryKey.currentContext!.findRenderObject()
          as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 2);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$outDir/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
    });
  }

  testWidgets('stills', (tester) async {
    await tester.runAsync(() async {
      final codec = await ui.instantiateImageCodec(
          File('assets/tray_template.png').readAsBytesSync());
      trayIcon = (await codec.getNextFrame()).image;
    });
    await pump(tester, demoController(), dark: false);
    await tester.tap(find.text('Week'));
    await shot(tester, 'overview-light');
    await tester.tap(find.text('Assumptions…'));
    await shot(tester, 'assumptions-light');

    await pump(tester, demoController(), dark: true);
    await tester.tap(find.text('Week'));
    await shot(tester, 'overview-dark');
  });

  testWidgets('frames for the demo GIF', (tester) async {
    final controller = demoController();
    await pump(tester, controller, dark: false);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    var n = 0;

    Future<void> frame() => shot(tester, 'frame-${(n++).toString().padLeft(2, '0')}');
    Future<void> moveTo(Offset at) async {
      cursor.value = at;
      await mouse.moveTo(at);
    }

    Future<void> click(String text) async {
      final at = tester.getCenter(find.text(text));
      await moveTo(at);
      await frame();
      await tester.tap(find.text(text));
      await frame();
    }

    await frame(); // today
    await click('Week');
    await click('Month');

    // Sweep over the bar chart.
    final heading = tester.getRect(find.textContaining('per day, last 7 days'));
    final left = popoverOrigin.dx + 16;
    final width = popoverSize.width - 32;
    for (final i in [1, 3, 4, 6]) {
      await moveTo(Offset(left + width * (i + 0.5) / 7, heading.bottom + 28));
      await frame();
    }

    await click('Water');
    await click('Energy');
    await click('Assumptions…');
  });
}
