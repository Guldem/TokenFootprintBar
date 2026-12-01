import 'package:flutter/widgets.dart';

/// The controls that differ per platform. The layout in `popover.dart` is
/// shared; a new platform look only needs another implementation of this.
abstract class Kit {
  const Kit();

  Brightness brightness(BuildContext context);
  TextStyle baseText(BuildContext context);
  Color accent(BuildContext context);

  Widget segmented(BuildContext context, List<String> labels, int index,
      ValueChanged<int> onChanged);

  Widget button(BuildContext context, String label, VoidCallback onPressed);

  Widget toggle(BuildContext context, bool value, ValueChanged<bool> onChanged);

  Widget dropdown<T>(BuildContext context, T value, Map<T, String> items,
      ValueChanged<T> onChanged);
}
