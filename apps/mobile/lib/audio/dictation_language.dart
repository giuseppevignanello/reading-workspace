import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'speech_copy.dart';

/// Installation-wide, contains only a language tag: no transcript/account data.
class DictationLanguage extends ValueNotifier<String> {
  final Future<String?> Function() read;
  final Future<void> Function(String) write;
  Future<void>? _loading;
  Future<void> _writes = Future.value();
  bool _loaded = false;
  int _revision = 0;
  DictationLanguage({required this.read, required this.write})
    : super(defaultSpeechLocale());
  Future<void> load() {
    if (_loaded) return Future.value();
    return _loading ??= _load().whenComplete(() {
      _loading = null;
    });
  }

  Future<void> _load() async {
    final revision = _revision;
    final saved = await read();
    if (_revision == revision && speechLocales.containsKey(saved)) {
      value = saved!;
    }
    _loaded = true;
  }

  Future<void> choose(String locale) {
    if (!speechLocales.containsKey(locale)) throw ArgumentError.value(locale);
    _revision++;
    _loaded = true;
    value = locale;
    final result = _writes.then((_) => write(locale));
    _writes = result.catchError((Object _) {});
    return result;
  }
}

final dictationLanguage = DictationLanguage(
  read: () => const FlutterSecureStorage().read(key: 'dictation_language'),
  write: (locale) => const FlutterSecureStorage().write(
    key: 'dictation_language',
    value: locale,
  ),
);
