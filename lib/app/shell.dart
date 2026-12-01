import 'dart:io';
import 'dart:ui' show Offset, Size;

import 'package:nativeapi/nativeapi.dart' as na;
import 'package:nativeapi_flutter/nativeapi_flutter.dart';

import '../core/calculator.dart';
import '../core/format.dart';
import '../core/summary.dart';
import '../ui/popover.dart' show popoverSize;
import 'controller.dart';
import 'strings.dart';

/// The tray icon and the popover window it toggles.
class Shell {
  Shell(this.controller, this.strings);

  final AppController controller;
  final Strings strings;

  late final na.Window _window;
  na.TrayIcon? _tray;
  // Native menu objects must stay referenced or they are finalized.
  final _keepAlive = <Object>[];
  DateTime _hiddenAt = DateTime.fromMillisecondsSinceEpoch(0);

  void init() {
    _window = na.WindowManager.instance.getCurrent()!;
    _window
      ..titleBarStyle = na.TitleBarStyle.hidden
      ..isWindowControlButtonsVisible = false
      ..isResizable = false
      ..isMovable = false
      ..isMinimizable = false
      ..isMaximizable = false
      ..isAlwaysOnTop = true
      ..isVisibleInTaskbar = false
      ..setSize(popoverSize.toNative(), false);
    if (Platform.isMacOS) {
      _window.setVisualEffect(na.VisualEffect.popover);
    }
    na.WindowManager.instance.addListener((event) {
      if (event is na.WindowBlurredEvent) _hide();
    });

    final tray = _tray = na.TrayIcon.create();
    if (tray == null) {
      // No tray on this desktop: fall back to a normal window.
      _window
        ..isVisibleInTaskbar = true
        ..center()
        ..show();
      return;
    }
    tray
      ..icon = ImageAsset.fromAsset(Platform.isMacOS
          ? 'assets/tray_template.png'
          : 'assets/tray_color.png')
      ..isIconTemplate = Platform.isMacOS
      ..iconSize = const Size(18, 18).toNative()
      ..setTooltip(strings.tooltip)
      ..setVisible(true);

    final menu = na.Menu.create();
    if (menu != null) {
      _keepAlive.add(menu);
      _addMenuItem(menu, strings.open, _show);
      _addMenuItem(menu, strings.quit, quit);
      tray.setContextMenu(menu);
      if (Platform.isLinux) {
        // Linux panels show the menu themselves.
        tray.setContextMenuTrigger(na.ContextMenuTrigger.rightClicked);
      }
    }

    tray.addListener((event) {
      switch (event) {
        case na.TrayIconClickedEvent():
          _toggle();
        case na.TrayIconRightClickedEvent():
          if (!Platform.isLinux) tray.openContextMenu();
        default:
          break;
      }
    });

    controller.addListener(_updateTitle);
    _updateTitle();

    // Development aid: open the popover shortly after launch (the tray icon
    // needs a moment before it reports its position).
    if (Platform.environment['TOKENFOOTPRINT_SHOW'] == '1') {
      Future.delayed(const Duration(seconds: 2), _show);
    }
  }

  void _addMenuItem(na.Menu menu, String label, void Function() onClick) {
    final item =
        na.MenuItem.createWithLabelAndType(label, na.MenuItemType.normal);
    if (item == null) return;
    item.addListener((event) {
      if (event is na.MenuItemClickedEvent) onClick();
    });
    menu.addItem(item);
    _keepAlive.add(item);
  }

  /// The menu bar shows today's mid estimate (macOS only has room for text).
  void _updateTitle() {
    final tray = _tray;
    final factors = controller.factors;
    if (tray == null || factors == null || !Platform.isMacOS) return;
    final today =
        summarize(factors, controller.daily, Period.today, DateTime.now());
    final metric = controller.menuBarMetric;
    final Impact mid = today.impact.mid;
    tray.setTitle(
        ' ${formatMetric(metric, mid.of(metric), strings.locale)}');
  }

  void _toggle() {
    if (_window.isVisible) {
      _hide();
      return;
    }
    // Clicking the icon while open first blurs (and hides) the window; that
    // click must not reopen it.
    if (DateTime.now().difference(_hiddenAt).inMilliseconds < 300) return;
    _show();
  }

  void _show() {
    _place();
    _window
      ..show()
      ..focus();
    controller.refresh();
  }

  void _hide() {
    if (_tray == null || !_window.isVisible) return;
    _window.hide();
    _hiddenAt = DateTime.now();
  }

  void _place() {
    final icon = _tray!.getBounds().toRect();
    if (icon.width <= 0 || icon.height <= 0) {
      _window.center();
      return;
    }
    final size = popoverSize;
    var x = icon.center.dx - size.width / 2;
    // Menu bar on top (macOS): open below. Taskbar at the bottom: open above.
    var y = Platform.isMacOS ? icon.bottom + 6 : icon.top - size.height - 6;

    final area = na.DisplayManager.instance
        .getAll()
        .map((d) => (d.position.toOffset() & d.size.toSize()))
        .where((r) => r.contains(icon.center))
        .firstOrNull;
    if (area == null) {
      // The icon is not on any screen (yet): do not guess.
      _window.center();
      return;
    }
    x = x.clamp(area.left + 8, area.right - size.width - 8);
    y = y.clamp(area.top, area.bottom - size.height - 8);
    _window.position = Offset(x, y).toNative();
  }

  void quit() {
    _tray?.setVisible(false);
    exit(0);
  }
}
