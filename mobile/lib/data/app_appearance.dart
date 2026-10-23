import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Installation preference, deliberately independent of account databases/sync.
class AppAppearance extends ValueNotifier<ThemeMode> {
  final Future<String?> Function() read;
  final Future<void> Function(String) write;
  Future<void> _writes = Future.value();
  AppAppearance({required this.read, required this.write})
    : super(ThemeMode.light);

  Future<void> load() async {
    value = await read() == 'dark' ? ThemeMode.dark : ThemeMode.light;
  }

  Future<void> toggle() {
    value = value == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    final choice = value == ThemeMode.dark ? 'dark' : 'light';
    final result = _writes.then((_) => write(choice));
    // A failed write must not block subsequent preference changes.
    _writes = result.catchError((Object _) {});
    return result;
  }
}

final appAppearance = AppAppearance(
  read: () => const FlutterSecureStorage().read(key: 'app_theme'),
  write: (value) =>
      const FlutterSecureStorage().write(key: 'app_theme', value: value),
);

ThemeData workspaceTheme(Brightness brightness) => ThemeData(
  useMaterial3: true,
  colorScheme: ColorScheme.fromSeed(
    seedColor: const Color(0xff365e43),
    brightness: brightness,
    surface: brightness == Brightness.dark
        ? const Color(0xff253229)
        : const Color(0xfffafbf7),
  ),
  scaffoldBackgroundColor: brightness == Brightness.dark
      ? const Color(0xff1b261f)
      : const Color(0xfffafbf7),
);
