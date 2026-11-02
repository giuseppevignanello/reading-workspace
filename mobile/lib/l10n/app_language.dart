import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Installation-only UI preference; independent of workspace and speech settings.
class AppLanguage extends ValueNotifier<String> {
  AppLanguage({required this.read, required this.write}) : super('system');
  final Future<String?> Function() read;
  final Future<void> Function(String) write;
  static const choices = ['system', 'en', 'it', 'ca', 'es'];
  static const locales = [
    Locale('en'),
    Locale('it'),
    Locale('ca'),
    Locale('es'),
  ];
  Future<void> _writes = Future.value();
  int _revision = 0;

  static Locale resolve(Iterable<Locale> preferred) {
    for (final locale in preferred) {
      if (choices.contains(locale.languageCode)) {
        return Locale(locale.languageCode);
      }
    }
    return const Locale('en');
  }

  Locale get effectiveLocale => value == 'system'
      ? resolve(PlatformDispatcher.instance.locales)
      : Locale(value);

  Future<void> load() async {
    final revision = _revision;
    final saved = await read();
    if (revision == _revision) {
      value = choices.contains(saved) ? saved! : 'system';
    }
  }

  Future<void> choose(String choice) {
    if (!choices.contains(choice)) throw ArgumentError.value(choice);
    _revision++;
    value = choice;
    final result = _writes.then((_) => write(choice));
    _writes = result.catchError((Object _) {});
    return result;
  }
}

final appLanguage = AppLanguage(
  read: () => const FlutterSecureStorage().read(key: 'app_language'),
  write: (value) =>
      const FlutterSecureStorage().write(key: 'app_language', value: value),
);
