import 'package:material_ui/material_ui.dart';

import 'kit.dart';

/// Plain Material controls for Windows and Linux.
class MaterialKit extends Kit {
  const MaterialKit();

  @override
  Brightness brightness(BuildContext context) => Theme.of(context).brightness;

  @override
  TextStyle baseText(BuildContext context) =>
      Theme.of(context).textTheme.bodyMedium!;

  @override
  Color accent(BuildContext context) => Theme.of(context).colorScheme.primary;

  @override
  Widget segmented(BuildContext context, List<String> labels, int index,
          ValueChanged<int> onChanged) =>
      SegmentedButton<int>(
        showSelectedIcon: false,
        style: const ButtonStyle(visualDensity: VisualDensity.compact),
        segments: [
          for (var i = 0; i < labels.length; i++)
            ButtonSegment(value: i, label: Text(labels[i])),
        ],
        selected: {index},
        onSelectionChanged: (s) => onChanged(s.first),
      );

  @override
  Widget button(BuildContext context, String label, VoidCallback onPressed) =>
      OutlinedButton(
        // Narrow enough for three buttons next to each other.
        style: const ButtonStyle(
          visualDensity: VisualDensity.compact,
          padding: WidgetStatePropertyAll(
              EdgeInsets.symmetric(horizontal: 14)),
        ),
        onPressed: onPressed,
        child: Text(label),
      );

  @override
  Widget toggle(
          BuildContext context, bool value, ValueChanged<bool> onChanged) =>
      Switch(value: value, onChanged: onChanged);

  @override
  Widget dropdown<T>(BuildContext context, T value, Map<T, String> items,
          ValueChanged<T> onChanged) =>
      DropdownButton<T>(
        value: value,
        isDense: true,
        underline: const SizedBox.shrink(),
        onChanged: (v) {
          if (v != null) onChanged(v);
        },
        items: [
          for (final e in items.entries)
            DropdownMenuItem(value: e.key, child: Text(e.value)),
        ],
      );
}
