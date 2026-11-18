import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:html/dom.dart' as html_dom;
import 'package:html/parser.dart' as html;
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as paths;
import 'package:reader_mode/reader_mode.dart' as reader;
import 'package:xml/xml.dart';

import 'mobi.dart';

class LocalContent {
  static const maxFileBytes = 100 * 1024 * 1024;
  final http.Client sourceClient;
  final Future<List<Map<String, dynamic>>> Function(Uint8List)? pdfText;
  LocalContent({http.Client? sourceClient, this.pdfText})
    : sourceClient = sourceClient ?? http.Client();
  static String hash(List<int> bytes) => sha256.convert(bytes).toString();
  static String contentHash(List<Map<String, dynamic>> passages) =>
      hash(utf8.encode(passages.map((p) => p['text']).join('\n\n')));
  static bool supportedUrl(Uri uri) =>
      ['http', 'https'].contains(uri.scheme) &&
      uri.host.isNotEmpty &&
      uri.userInfo.isEmpty;
  static Uri? resolveUrl(String raw, Uri? base) {
    final uri = Uri.tryParse(raw);
    return uri == null ? null : base?.resolveUri(uri) ?? uri;
  }

  Future<Map<String, dynamic>> article(String source) async {
    var uri = Uri.parse(source);
    if (!supportedUrl(uri)) {
      throw const FormatException(
        'Only HTTP and HTTPS article URLs are supported.',
      );
    }
    final deadline = DateTime.now().add(const Duration(seconds: 25));
    for (var redirect = 0; redirect <= 4; redirect++) {
      final remaining = deadline.difference(DateTime.now());
      if (remaining <= Duration.zero) {
        throw TimeoutException('Article download timed out.');
      }
      final request = http.Request('GET', uri)
        ..followRedirects = false
        ..headers['Accept'] = 'text/html,application/xhtml+xml';
      final response = await sourceClient.send(request).timeout(remaining);
      if ([301, 302, 303, 307, 308].contains(response.statusCode)) {
        await response.stream.listen(null).cancel();
        final location = response.headers['location'];
        if (location == null || redirect == 4) {
          throw const FormatException('Too many redirects.');
        }
        uri = uri.resolve(location);
        if (!supportedUrl(uri)) {
          throw const FormatException('Unsupported redirect.');
        }
        continue;
      }
      if (response.statusCode != 200) {
        await response.stream.listen(null).cancel();
        throw const FormatException(
          'The source could not be downloaded. Open the original website or retry.',
        );
      }
      final type = (response.headers['content-type'] ?? '').toLowerCase();
      if (!type.contains('text/html') &&
          !type.contains('application/xhtml+xml')) {
        throw const FormatException('This URL is not a readable HTML article.');
      }
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response.stream.timeout(remaining)) {
        if (DateTime.now().isAfter(deadline)) {
          throw TimeoutException('Article download timed out.');
        }
        if (bytes.length + chunk.length > 2 * 1024 * 1024) {
          throw const FormatException(
            'Article exceeds the 2 MiB download limit.',
          );
        }
        bytes.add(chunk);
      }
      final article = parseArticle(
        utf8.decode(bytes.takeBytes(), allowMalformed: true),
        uri.toString(),
      );
      await cacheImages(article);
      return article;
    }
    throw const FormatException('Too many redirects.');
  }

  Map<String, dynamic> parseArticle(String source, String url) {
    final result = reader.parse(
      source,
      // Real web HTML permits unquoted attributes and omitted closing tags.
      // The default JSDOM parser requires well-formed markup and loses these pages.
      parser: reader.ParserType.html,
      baseUri: url,
      charThreshold: 100,
      maxElemsToParse: 25000,
    );
    if (result == null) {
      throw const FormatException('No readable article content was found.');
    }
    final original = html.parse(source);
    final body = htmlPassages(result.content, baseUri: Uri.parse(url));
    final scope =
        original.querySelector('article') ?? original.querySelector('main');
    final introduction = <Map<String, dynamic>>[];
    if (scope != null) {
      final candidates = scope.querySelectorAll(
        'header h2, header h3, .subtitle, .standfirst, .excerpt, '
        '[itemprop="description"], .authorBio__bio, .author-bio, .author-description',
      );
      String normalized(String text) =>
          text.replaceAll(RegExp(r'\s+'), ' ').trim();
      final known = body.map((p) => normalized(p['text'] as String)).toList();
      for (final element in candidates) {
        if (element.querySelector('nav,form,script') != null) continue;
        final extra = htmlPassages(
          '<p>${element.innerHtml}</p>',
          baseUri: Uri.parse(url),
        );
        for (final passage in extra) {
          final text = normalized(passage['text'] as String);
          if (text.length > 4000 ||
              known.any((existing) => existing.contains(text))) {
            continue;
          }
          known.add(text);
          passage['type'] = element.localName == 'h2' ? 'h2' : 'p';
          introduction.add(passage);
        }
      }
    }
    final passages = [...introduction, ...body];
    for (var i = 0; i < passages.length; i++) {
      passages[i]['id'] = 'p$i';
    }
    Map<String, dynamic>? featured;
    for (final selector in [
      'meta[property="og:image"]',
      'meta[name="twitter:image"]',
    ]) {
      final raw = original.querySelector(selector)?.attributes['content'];
      final uri = raw == null ? null : resolveUrl(raw, Uri.parse(url));
      if (uri != null && supportedUrl(uri)) {
        featured = {'src': uri.toString(), 'alt': result.title};
        break;
      }
    }
    featured ??= passages
        .expand((p) => p['images'] as List? ?? [])
        .cast<Map<String, dynamic>>()
        .firstOrNull;
    if (passages.isEmpty) {
      throw const FormatException('No readable paragraphs were recovered.');
    }
    return {
      'title': result.title.isEmpty ? Uri.parse(url).host : result.title,
      'author': result.byline,
      'publisher': result.siteName ?? Uri.parse(url).host,
      'language': result.lang,
      'canonical_url': url,
      'featured_image': ?featured,
      ...representation(passages),
    };
  }

  static Map<String, dynamic> representation(
    List<Map<String, dynamic>> passages,
  ) => {
    'passages': passages,
    'extracted_text': passages.map((p) => p['text']).join('\n\n'),
    'content_hash': contentHash(passages),
    'extraction_status':
        passages.any((p) => (p['text'] as String).trim().isNotEmpty)
        ? 'ready'
        : 'partial',
  };
  static List<Map<String, dynamic>> htmlPassages(
    String source, {
    Uri? baseUri,
    String prefix = 'p',
    String? Function(Uri)? embeddedImage,
  }) {
    final dom = html.parse(source);
    for (final node in dom.querySelectorAll(
      'script,style,iframe,object,embed,form,nav',
    )) {
      node.remove();
    }
    final passages = <Map<String, dynamic>>[];
    final pendingImages = <Map<String, dynamic>>[];
    for (final node in dom.querySelectorAll(
      'h1,h2,h3,h4,p,li,blockquote,pre,img',
    )) {
      if (node.localName == 'img') {
        final raw =
            node.attributes['data-src'] ??
            node.attributes['data-original'] ??
            node.attributes['data-lazy-src'] ??
            node.attributes['src'];
        final uri = raw == null ? null : resolveUrl(raw, baseUri);
        if (uri == null) continue;
        final data = embeddedImage?.call(uri);
        if (!supportedUrl(uri) &&
            !(uri.scheme == 'epub' && embeddedImage != null) &&
            data == null) {
          continue;
        }
        final image = <String, dynamic>{
          'src': uri.toString(),
          'alt': node.attributes['alt'] ?? '',
          'data': ?data,
        };
        if (passages.isEmpty) {
          pendingImages.add(image);
        } else {
          (passages.last.putIfAbsent(
            'images',
            () => <Map<String, dynamic>>[],
          ) as List).add(image);
        }
        continue;
      }
      if (node.parent?.localName == 'li' ||
          node.parent?.localName == 'blockquote') {
        continue;
      }
      // Track anchor ownership through the same whitespace normalization as text.
      final characters = <String>[];
      final owners = <html_dom.Element?>[];
      final pre = node.localName == 'pre';
      void walk(html_dom.Node child, html_dom.Element? anchor) {
        if (child is html_dom.Element) {
          if (child.localName == 'a') anchor = child;
          if (child.localName == 'br') {
            characters.add('\n');
            owners.add(anchor);
            return;
          }
        }
        if (child is html_dom.Text) {
          for (final rune in child.data.runes) {
            final value = String.fromCharCode(rune);
            final char = !pre && RegExp(r'[ \t\r\n\f]').hasMatch(value)
                ? ' '
                : value;
            if (!pre &&
                char == ' ' &&
                (characters.isEmpty ||
                    characters.last == ' ' ||
                    characters.last == '\n')) {
              continue;
            }
            characters.add(char);
            owners.add(anchor);
          }
        } else {
          for (final descendant in child.nodes) {
            walk(descendant, anchor);
          }
        }
      }

      walk(node, null);
      if (!pre) {
        for (var i = characters.length - 1; i >= 0; i--) {
          if (characters[i] == ' ' &&
              (i == characters.length - 1 || characters[i + 1] == '\n')) {
            characters.removeAt(i);
            owners.removeAt(i);
          }
        }
      }
      final text = characters.join();
      if (text.trim().isEmpty) continue;
      final links = <Map<String, dynamic>>[];
      for (var i = 0; i < owners.length;) {
        final anchor = owners[i];
        var end = i + 1;
        while (end < owners.length && owners[end] == anchor) {
          end++;
        }
        final uri = anchor == null
            ? null
            : resolveUrl(anchor.attributes['href'] ?? '', baseUri);
        if (anchor != null &&
            anchor.attributes.containsKey('href') &&
            uri != null &&
            supportedUrl(uri)) {
          links.add({
            'text': characters.sublist(i, end).join(),
            'url': uri.toString(),
            'start': i,
            'end': end,
          });
        }
        i = end;
      }
      passages.add({
        'id': '$prefix${passages.length}',
        'type': node.localName ?? 'p',
        'text': text,
        'links': links,
        if (pendingImages.isNotEmpty) 'images': [...pendingImages],
      });
      pendingImages.clear();
    }
    return passages;
  }

  // Leave room for the rest of the existing 4,000,000-character migration row.
  static void fitImageBudget(
    List<Map<String, dynamic>> passages, {
    int maxCharacters = 3500000,
  }) {
    var remaining = maxCharacters - jsonEncode(representation(passages)).length;
    if (remaining >= 0) return;
    for (final passage in passages.reversed) {
      for (final image in (passage['images'] as List? ?? []).reversed) {
        final data = image.remove('data') as String?;
        remaining += data?.length ?? 0;
        if (remaining >= 0) return;
      }
    }
  }

  static const imageLimit = 2 * 1024 * 1024;
  static String? imageMime(String extension) =>
      switch (extension.toLowerCase()) {
        '.png' => 'image/png',
        '.jpg' || '.jpeg' => 'image/jpeg',
        '.gif' => 'image/gif',
        '.webp' => 'image/webp',
        _ => null,
      };

  /// Optional media must never turn successfully extracted text into a failure.
  Future<void> cacheImages(Map<String, dynamic> article) async {
    final deadline = DateTime.now().add(const Duration(seconds: 15));
    var total = 0, count = 0;
    final cached = <String, String?>{};
    final media = <Map<String, dynamic>>[
      if (article['featured_image'] != null)
        {
          'images': [article['featured_image']],
          'text': '',
        },
      ...(article['passages'] as List).cast<Map<String, dynamic>>(),
    ];
    for (final passage in media) {
      for (final image in (passage['images'] as List? ?? [])) {
        final source = image['src'] as String;
        if (cached.containsKey(source)) {
          if (cached[source] != null) image['data'] = cached[source];
          continue;
        }
        cached[source] = null;
        if (++count > 24 ||
            total >= 8 * 1024 * 1024 ||
            DateTime.now().isAfter(deadline)) {
          continue;
        }
        try {
          var uri = Uri.parse(source);
          for (var redirects = 0; redirects <= 4; redirects++) {
            if (!supportedUrl(uri)) break;
            final remaining = deadline.difference(DateTime.now());
            if (remaining <= Duration.zero) break;
            final response = await sourceClient
                .send(http.Request('GET', uri)..followRedirects = false)
                .timeout(remaining);
            if ([301, 302, 303, 307, 308].contains(response.statusCode)) {
              await response.stream.listen(null).cancel();
              final location = response.headers['location'];
              if (location == null) break;
              uri = uri.resolve(location);
              continue;
            }
            final mime = (response.headers['content-type'] ?? '')
                .split(';')
                .first
                .toLowerCase()
                .trim();
            if (response.statusCode != 200 ||
                ![
                  'image/png',
                  'image/jpeg',
                  'image/gif',
                  'image/webp',
                ].contains(mime)) {
              await response.stream.listen(null).cancel();
              break;
            }
            final bytes = BytesBuilder(copy: false);
            final chunks = StreamIterator(response.stream);
            try {
              while (await chunks.moveNext().timeout(
                deadline.difference(DateTime.now()),
              )) {
                final chunk = chunks.current;
                if (DateTime.now().isAfter(deadline) ||
                    bytes.length + chunk.length > imageLimit ||
                    total + chunk.length > 8 * 1024 * 1024) {
                  throw const FormatException('Image exceeds capture limits.');
                }
                total += chunk.length;
                bytes.add(chunk);
              }
            } finally {
              await chunks.cancel();
            }
            if (bytes.isNotEmpty) {
              image['data'] = cached[source] =
                  'data:$mime;base64,${base64Encode(bytes.takeBytes())}';
            }
            break;
          }
        } catch (_) {
          // Retain the source URL/alt text when offline, oversized or unsupported.
        }
      }
    }
    // Include the featured image in the same serialized media budget.
    fitImageBudget(media);
  }

  Future<Map<String, dynamic>> document(
    Uint8List bytes,
    String filename,
  ) async {
    if (bytes.length > maxFileBytes) {
      throw const FormatException('Files must be at most 100 MiB.');
    }
    final extension = paths.extension(filename).toLowerCase();
    List<Map<String, dynamic>> passages;
    String type;
    String? originalText;
    Map<String, dynamic>? cover;
    String title = paths.basename(filename);
    if (extension == '.txt') {
      type = 'text';
      final text = originalText = utf8.decode(bytes);
      passages = [];
      // Keep paragraph-sized lazy items, including their exact separators.
      // Concatenating the passages must reconstruct the original UTF-8 text.
      var start = 0;
      for (final boundary in RegExp(
        r'(?:\r\n|\r(?!\n)|\n)[ \t]*(?:\r\n|\r(?!\n)|\n)(?:[ \t]*(?:\r\n|\r(?!\n)|\n))*',
      ).allMatches(text)) {
        passages.add({
          'id': 'p${passages.length}',
          'type': 'p',
          'text': text.substring(start, boundary.end),
        });
        start = boundary.end;
      }
      if (start < text.length) {
        passages.add({
          'id': 'p${passages.length}',
          'type': 'p',
          'text': text.substring(start),
        });
      }
    } else if (extension == '.pdf') {
      type = 'pdf';
      if (pdfText == null) {
        throw StateError('The bundled PDF engine is unavailable.');
      }
      passages = await pdfText!(bytes);
    } else if (extension == '.epub') {
      type = 'epub';
      final result = parseEpub(bytes);
      passages = result.$2;
      title = result.$1 ?? title;
      cover = result.$3;
    } else if (extension == '.mobi') {
      type = 'mobi';
      final book = MobiBook.read(bytes);
      title = book.title ?? title;
      passages = htmlPassages(book.markup);
      if (passages.isEmpty) {
        throw const FormatException('MOBI contains no readable text.');
      }
    } else {
      throw const FormatException(
        'Supported local documents are PDF, EPUB, MOBI, and UTF-8 TXT.',
      );
    }
    fitImageBudget([
      if (cover != null)
        {
          'text': '',
          'images': [cover],
        },
      ...passages,
    ]);
    return {
      'type': type,
      'featured_image': ?cover,
      'title': title,
      'filename': paths.basename(filename),
      'file_hash': hash(bytes),
      'has_file': true,
      ...representation(passages),
      'extracted_text': ?originalText,
    };
  }

  (String?, List<Map<String, dynamic>>, Map<String, dynamic>?) parseEpub(
    Uint8List bytes,
  ) {
    final archive = ZipDecoder().decodeBytes(bytes);
    if (archive.files.length > 2000 ||
        archive.files.fold<int>(0, (n, f) => n + f.size) > 100 * 1024 * 1024) {
      throw const FormatException('EPUB archive exceeds processing limits.');
    }
    final entries = {
      for (final file in archive.files.where((f) => f.isFile)) file.name: file,
    };
    String read(String name) {
      final file = entries[name];
      if (file == null || file.size > 2 * 1024 * 1024) {
        throw const FormatException('Missing or oversized EPUB entry.');
      }
      return utf8.decode(file.content);
    }

    if (entries.containsKey('META-INF/encryption.xml')) {
      throw const FormatException(
        'Encrypted or DRM-protected EPUBs are not supported.',
      );
    }
    final container = XmlDocument.parse(read('META-INF/container.xml'));
    final root = container.descendants
        .whereType<XmlElement>()
        .where((e) => e.name.local == 'rootfile')
        .first
        .getAttribute('full-path');
    if (root == null) throw const FormatException('EPUB package is missing.');
    final package = XmlDocument.parse(read(root));
    final manifest = <String, String>{};
    for (final element in package.descendants.whereType<XmlElement>().where(
      (e) => e.name.local == 'item',
    )) {
      final id = element.getAttribute('id'),
          href = element.getAttribute('href');
      if (id != null && href != null) manifest[id] = href;
    }
    Map<String, dynamic>? cover;
    final elements = package.descendants.whereType<XmlElement>();
    final coverId = elements
        .where(
          (e) => e.name.local == 'meta' && e.getAttribute('name') == 'cover',
        )
        .firstOrNull
        ?.getAttribute('content');
    final coverItem = elements
        .where(
          (e) =>
              e.name.local == 'item' &&
              ((e.getAttribute('properties') ?? '')
                      .split(' ')
                      .contains('cover-image') ||
                  (coverId != null && e.getAttribute('id') == coverId)),
        )
        .firstOrNull;
    final coverHref = coverItem?.getAttribute('href');
    if (coverHref != null) {
      final path = paths.posix.normalize(
        paths.posix.join(
          paths.posix.dirname(root),
          Uri.decodeComponent(coverHref),
        ),
      );
      final entry = entries[path];
      final mime = imageMime(paths.extension(path));
      if (!path.startsWith('../') &&
          !path.startsWith('/') &&
          entry != null &&
          entry.size <= imageLimit &&
          mime != null) {
        cover = {
          'src': 'epub:/$path',
          'alt': 'Book cover',
          'data': 'data:$mime;base64,${base64Encode(entry.content)}',
        };
      }
    }
    final titleNodes = package.descendants.whereType<XmlElement>().where(
      (e) => e.name.local == 'title',
    );
    final title = titleNodes.isEmpty ? null : titleNodes.first.innerText;
    final passages = <Map<String, dynamic>>[];
    var chapter = 0, imageBytes = 0, imageCount = 0;
    for (final item in package.descendants.whereType<XmlElement>().where(
      (e) => e.name.local == 'itemref',
    )) {
      final href = manifest[item.getAttribute('idref')];
      if (href == null) {
        throw const FormatException('EPUB spine references a missing chapter.');
      }
      final filename = paths.posix.normalize(
        paths.posix.join(
          paths.posix.dirname(root),
          Uri.decodeComponent(href.split('#').first),
        ),
      );
      if (filename.startsWith('../') || filename.startsWith('/')) {
        throw const FormatException('Invalid EPUB chapter path.');
      }
      passages.addAll(
        htmlPassages(
          read(filename),
          prefix: 'chapter${chapter++}p',
          baseUri: Uri(scheme: 'epub', path: '/$filename'),
          embeddedImage: (uri) {
            if (uri.scheme != 'epub') return null;
            final path = Uri.decodeComponent(uri.path)
                .replaceFirst(RegExp(r'^/'), '');
            final entry = entries[path];
            final mime = imageMime(paths.extension(path));
            if (entry == null ||
                entry.size > imageLimit ||
                mime == null ||
                ++imageCount > 24 ||
                imageBytes + entry.size > 8 * 1024 * 1024) {
              return null;
            }
            imageBytes += entry.size;
            return 'data:$mime;base64,${base64Encode(entry.content)}';
          },
        ),
      );
      if (chapter > 1000) {
        throw const FormatException('EPUB contains too many chapters.');
      }
    }
    if (passages.isEmpty) {
      throw const FormatException('EPUB contains no readable chapters.');
    }
    return (title, passages, cover);
  }
}
