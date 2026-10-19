import 'store.dart';

class ReadingPreferences {
  static const headersKey = 'reader_hide_repeated_headers';
  static const footersKey = 'reader_hide_repeated_footers';
  final bool hideHeaders, hideFooters;
  const ReadingPreferences({
    this.hideHeaders = false,
    this.hideFooters = false,
  });

  static Future<ReadingPreferences> load(LocalStore store) async =>
      ReadingPreferences(
        hideHeaders: await store.meta(headersKey) == 'true',
        hideFooters: await store.meta(footersKey) == 'true',
      );
}
