import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Installation-wide audio language, shared by reading and dictated notes.
class DictationLanguage extends ValueNotifier<String> {
  final Future<String?> Function() read;
  final Future<void> Function(String) write;
  Future<void>? _loading;
  Future<void> _writes = Future.value();
  bool _loaded = false;
  int _revision = 0;
  bool hasSavedChoice = false;
  DictationLanguage({required this.read, required this.write}) : super('auto');
  static bool valid(String? locale) =>
      locale == 'auto' ||
      (locale != null &&
          RegExp(r'^[a-z]{2,3}(?:-[A-Za-z0-9]{2,8})*$').hasMatch(locale));
  Future<void> load() {
    if (_loaded) return Future.value();
    return _loading ??= _load().whenComplete(() {
      _loading = null;
    });
  }

  Future<void> _load() async {
    final revision = _revision;
    final saved = await read();
    if (_revision == revision && valid(saved)) {
      value = saved!;
      hasSavedChoice = true;
    }
    _loaded = true;
  }

  Future<void> choose(String locale) {
    if (!valid(locale)) throw ArgumentError.value(locale);
    _revision++;
    _loaded = true;
    hasSavedChoice = true;
    value = locale;
    final result = _writes.then((_) => write(locale));
    _writes = result.catchError((Object _) {});
    return result;
  }
}

final dictationLanguage = DictationLanguage(
  read: () async =>
      await const FlutterSecureStorage().read(key: 'audio_language') ??
      await const FlutterSecureStorage().read(key: 'dictation_language'),
  write: (locale) =>
      const FlutterSecureStorage().write(key: 'audio_language', value: locale),
);
