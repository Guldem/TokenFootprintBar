import 'package:flutter/widgets.dart';
import 'package:macos_ui/macos_ui.dart';

import 'kit.dart';

class MacosKit extends Kit {
  const MacosKit();

  @override
  Brightness brightness(BuildContext context) =>
      MacosTheme.of(context).brightness;

  @override
  TextStyle baseText(BuildContext context) =>
      MacosTheme.of(context).typography.body;

  @override
  Color accent(BuildContext context) => MacosTheme.of(context).primaryColor;

  @override
  Widget segmented(BuildContext context, List<String> labels, int index,
          ValueChanged<int> onChanged) =>
      _Segmented(labels: labels, index: index, onChanged: onChanged);

  @override
  Widget button(BuildContext context, String label, VoidCallback onPressed) =>
      PushButton(
        controlSize: ControlSize.regular,
        secondary: true,
        onPressed: onPressed,
        child: Text(label),
      );

  @override
  Widget toggle(
          BuildContext context, bool value, ValueChanged<bool> onChanged) =>
      MacosSwitch(value: value, size: ControlSize.small, onChanged: onChanged);

  @override
  Widget dropdown<T>(BuildContext context, T value, Map<T, String> items,
          ValueChanged<T> onChanged) =>
      MacosPopupButton<T>(
        value: value,
        onChanged: (v) {
          if (v != null) onChanged(v);
        },
        items: [
          for (final e in items.entries)
            MacosPopupMenuItem(value: e.key, child: Text(e.value)),
        ],
      );
}

class _Segmented extends StatefulWidget {
  const _Segmented(
      {required this.labels, required this.index, required this.onChanged});

  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  State<_Segmented> createState() => _SegmentedState();
}

class _SegmentedState extends State<_Segmented> {
  late final MacosTabController _controller = MacosTabController(
      initialIndex: widget.index, length: widget.labels.length)
    ..addListener(_changed);

  void _changed() {
    if (_controller.index != widget.index) widget.onChanged(_controller.index);
  }

  @override
  void didUpdateWidget(_Segmented old) {
    super.didUpdateWidget(old);
    if (_controller.index != widget.index) _controller.index = widget.index;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MacosSegmentedControl(
        controller: _controller,
        tabs: [for (final l in widget.labels) MacosTab(label: l)],
      );
}
