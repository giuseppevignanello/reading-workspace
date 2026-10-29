import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'store.dart';

enum ReaderFont {
  serif('Book serif'),
  sans('Noto Sans'),
  mono('Monospace');

  final String label;
  const ReaderFont(this.label);
  String get family => switch (this) {
    ReaderFont.sans => 'ReaderNotoSans',
    ReaderFont.serif =>
      defaultTargetPlatform == TargetPlatform.iOS ||
              defaultTargetPlatform == TargetPlatform.macOS
          ? 'Georgia'
          : 'serif',
    ReaderFont.mono =>
      defaultTargetPlatform == TargetPlatform.iOS ||
              defaultTargetPlatform == TargetPlatform.macOS
          ? 'Courier'
          : 'monospace',
  };
}

enum ReaderBackground {
  system('App theme', Color(0xfffaf8f1), Color(0xff3d4639)),
  white('White', Color(0xffffffff), Color(0xff252525)),
  paper('Paper', Color(0xfffaf8f1), Color(0xff3d4639)),
  sepia('Sepia', Color(0xfff1e3c8), Color(0xff493923)),
  sage('Sage', Color(0xffe4eddf), Color(0xff293c2c)),
  night('Night', Color(0xff202520), Color(0xffe3e8dd));

  final String label;
  final Color background, foreground;
  const ReaderBackground(this.label, this.background, this.foreground);
}

/// Display-only preferences in the current local workspace's metadata.
class ReaderAppearance {
  static const fontKey = 'reader_font';
  static const backgroundKey = 'reader_background';
  static const sizeKey = 'reader_text_size';
  static const sizes = [14.0, 16.0, 19.0, 21.0, 23.0, 27.0, 30.0, 34.0];
  final ReaderFont font;
  final ReaderBackground background;
  final double size;
  const ReaderAppearance({
    this.font = ReaderFont.serif,
    this.background = ReaderBackground.system,
    this.size = 19,
  });

  bool isDark(bool appDark) => background == ReaderBackground.system
      ? appDark
      : background == ReaderBackground.night;
  Color surface(bool appDark) =>
      background == ReaderBackground.system && appDark
      ? const Color(0xff253229)
      : background.background;
  Color text(bool appDark) => background == ReaderBackground.system && appDark
      ? const Color(0xffe3e8dd)
      : background.foreground;

  ReaderAppearance copyWith({
    ReaderFont? font,
    ReaderBackground? background,
    double? size,
  }) => ReaderAppearance(
    font: font ?? this.font,
    background: background ?? this.background,
    size: size ?? this.size,
  );

  static Future<ReaderAppearance> load(LocalStore store) async {
    final font = await store.meta(fontKey);
    final background = await store.meta(backgroundKey);
    final size = double.tryParse(await store.meta(sizeKey) ?? '');
    return ReaderAppearance(
      font:
          ReaderFont.values.where((v) => v.name == font).firstOrNull ??
          ReaderFont.serif,
      background:
          ReaderBackground.values
              .where((v) => v.name == background)
              .firstOrNull ??
          ReaderBackground.system,
      size: sizes.contains(size) ? size! : 19,
    );
  }
}
