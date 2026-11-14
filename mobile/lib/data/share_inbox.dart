import 'dart:convert';

/// Serializes native startup/stream deliveries and acknowledges one saved URL.
class ShareInbox {
  final Future<String?> Function() read;
  final Future<void> Function(String) write;
  final List<String> _urls = [];
  Future<void> _operations = Future.value();
  bool _loaded = false;
  ShareInbox({required this.read, required this.write});
  List<String> get pending => List.unmodifiable(_urls);

  Future<void> _run(Future<void> Function() action) {
    final result = _operations.then((_) async {
      if (!_loaded) {
        final raw = await read();
        if (raw != null) {
          final decoded = jsonDecode(raw);
          if (decoded is List) _urls.addAll(decoded.whereType<String>());
        }
        _loaded = true;
      }
      await action();
    });
    _operations = result.catchError((Object _) {});
    return result;
  }

  Future<void> load() => _run(() async {});
  Future<void> add(String url) => _run(() async {
    if (_urls.contains(url)) return;
    final next = [..._urls, url];
    await write(jsonEncode(next));
    _urls.add(url);
  });
  Future<void> acknowledge(String url) => _run(() async {
    final next = [..._urls]..remove(url);
    await write(jsonEncode(next));
    _urls
      ..clear()
      ..addAll(next);
  });

  static String? urlFromText(String text) {
    final matches = RegExp(
      r'https?://[^\s<>"\u201c\u201d]+',
      caseSensitive: false,
    ).allMatches(text);
    for (final match in matches) {
      var url = match.group(0)!;
      // Remove a caption's unmatched closing wrapper, preserving punctuation
      // inside a bare URL/query (which can be significant for signed links).
      if (RegExp(r'\)[.,!?]*$').hasMatch(url) &&
          ')'.allMatches(url).length > '('.allMatches(url).length) {
        url = url.replaceFirst(RegExp(r'\)[.,!?]*$'), '');
      }
      if (match.start > 0 &&
          text[match.start - 1] == "'" &&
          url.endsWith("'")) {
        url = url.substring(0, url.length - 1);
      }
      final uri = Uri.tryParse(url);
      if (uri != null && uri.host.isNotEmpty && uri.userInfo.isEmpty) {
        return url;
      }
    }
    return null;
  }
}
