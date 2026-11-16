/// Stable local storage values; unknown legacy colors render as yellow.
enum HighlightColor {
  yellow('Yellow', 0xffffd966),
  green('Green', 0xffb8e6a3),
  blue('Blue', 0xffadd8ff),
  pink('Pink', 0xffffb8d2),
  orange('Orange', 0xffffc78a);

  final String label;
  final int argb;
  const HighlightColor(this.label, this.argb);
  static const preferenceKey = 'reader_highlight_color';
  static HighlightColor parse(Object? value) =>
      values.where((color) => color.name == value).firstOrNull ?? yellow;
}
