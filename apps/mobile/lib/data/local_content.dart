import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:html/parser.dart' as html;
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as paths;
import 'package:reader_mode/reader_mode.dart' as reader;
import 'package:xml/xml.dart';

class LocalContent {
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
      return parseArticle(
        utf8.decode(bytes.takeBytes(), allowMalformed: true),
        uri.toString(),
      );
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
    final passages = htmlPassages(result.content, baseUri: Uri.parse(url));
    if (passages.isEmpty) {
      throw const FormatException('No readable paragraphs were recovered.');
    }
    return {
      'title': result.title.isEmpty ? Uri.parse(url).host : result.title,
      'author': result.byline,
      'publisher': result.siteName ?? Uri.parse(url).host,
      'language': result.lang,
      'canonical_url': url,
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
  }) {
    final dom = html.parse(source);
    for (final node in dom.querySelectorAll(
      'script,style,iframe,object,embed,form,nav',
    )) {
      node.remove();
    }
    final passages = <Map<String, dynamic>>[];
    for (final node in dom.querySelectorAll('h1,h2,h3,h4,p,li,blockquote')) {
      if (node.parent?.localName == 'li' ||
          node.parent?.localName == 'blockquote') {
        continue;
      }
      final text = node.text.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (text.isEmpty) continue;
      final links = <Map<String, String>>[];
      for (final anchor in node.querySelectorAll('a[href]')) {
        final uri = (baseUri ?? Uri()).resolve(anchor.attributes['href']!);
        if (supportedUrl(uri)) {
          links.add({'text': anchor.text, 'url': uri.toString()});
        }
      }
      passages.add({
        'id': '$prefix${passages.length}',
        'type': node.localName ?? 'p',
        'text': text,
        'links': links,
      });
    }
    return passages;
  }

  Future<Map<String, dynamic>> document(
    Uint8List bytes,
    String filename,
  ) async {
    if (bytes.length > 20 * 1024 * 1024) {
      throw const FormatException('Files must be at most 20 MiB.');
    }
    final extension = paths.extension(filename).toLowerCase();
    List<Map<String, dynamic>> passages;
    String type;
    String title = paths.basename(filename);
    if (extension == '.txt') {
      type = 'text';
      final text = utf8.decode(bytes);
      passages = [];
      for (final paragraph in text.split(RegExp(r'\n\s*\n'))) {
        if (paragraph.trim().isNotEmpty) {
          passages.add({
            'id': 'p${passages.length}',
            'type': 'p',
            'text': paragraph.trim(),
          });
        }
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
    } else {
      throw const FormatException(
        'Supported local documents are PDF, EPUB, and UTF-8 TXT.',
      );
    }
    return {
      'type': type,
      'title': title,
      'filename': paths.basename(filename),
      'file_hash': hash(bytes),
      'has_file': true,
      ...representation(passages),
    };
  }

  (String?, List<Map<String, dynamic>>) parseEpub(Uint8List bytes) {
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
    final titleNodes = package.descendants.whereType<XmlElement>().where(
      (e) => e.name.local == 'title',
    );
    final title = titleNodes.isEmpty ? null : titleNodes.first.innerText;
    final passages = <Map<String, dynamic>>[];
    var chapter = 0;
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
        htmlPassages(read(filename), prefix: 'chapter${chapter++}p'),
      );
      if (chapter > 1000) {
        throw const FormatException('EPUB contains too many chapters.');
      }
    }
    if (passages.isEmpty) {
      throw const FormatException('EPUB contains no readable chapters.');
    }
    return (title, passages);
  }
}
