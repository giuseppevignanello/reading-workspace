import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/audio/voice_pack_catalog.dart';
import 'package:mobile/audio/voice_pack_store.dart';

class Headers implements HttpHeaders {
  final String? location;
  Headers(this.location);
  @override
  String? value(String name) =>
      name == HttpHeaders.locationHeader ? location : null;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class Response extends Stream<List<int>> implements HttpClientResponse {
  @override
  final int statusCode, contentLength;
  final List<int> body;
  @override
  final HttpHeaders headers;
  Response(this.statusCode, this.body, {int? length, String? redirect})
    : contentLength = length ?? body.length,
      headers = Headers(redirect);
  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int>)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => Stream.value(body).listen(
    onData,
    onError: onError,
    onDone: onDone,
    cancelOnError: cancelOnError,
  );
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class Request implements HttpClientRequest {
  final Response response;
  Request(this.response);
  @override
  bool followRedirects = true;
  @override
  Future<HttpClientResponse> close() async => response;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class DownloadClient implements HttpClient {
  final List<Response> responses;
  final requested = <Uri>[];
  DownloadClient(this.responses);
  @override
  Future<HttpClientRequest> getUrl(Uri url) async {
    requested.add(url);
    return Request(responses.removeAt(0));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  final original = voicePacks.first;
  final pack = VoicePack(
    id: original.id,
    name: original.name,
    locale: original.locale,
    archive: original.archive,
    sha256: original.sha256,
    model: original.model,
    attribution: original.attribution,
    downloadBytes: 3,
  );
  late Directory root;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('voice-download-test-');
  });
  tearDown(() async {
    await root.delete(recursive: true);
  });
  test('download sends only public asset URLs and follows an approved HTTPS asset redirect', () async {
    final client = DownloadClient([
      Response(
        302,
        [],
        redirect: 'https://release-assets.githubusercontent.com/test/model',
      ),
      Response(200, [1, 2, 3]),
    ]);
    final file = File('${root.path}/download');
    var progress = 0;
    await downloadVoicePack(pack, file, client, (n) => progress = n);
    expect(client.requested.first, pack.url);
    expect(client.requested.length, 2);
    expect(client.requested.every((u) => u.userInfo.isEmpty), isTrue);
    expect(await file.readAsBytes(), [1, 2, 3]);
    expect(progress, 3);
  });
  for (final redirect in [
    'http://github.com/insecure',
    'https://example.com/model',
  ]) {
    test(
      'redirect $redirect is rejected before making another request',
      () async {
        final client = DownloadClient([Response(302, [], redirect: redirect)]);
        await expectLater(
          downloadVoicePack(
            pack,
            File('${root.path}/download'),
            client,
            (_) {},
          ),
          throwsFormatException,
        );
        expect(client.requested, [pack.url]);
      },
    );
  }
  for (final body in [
    [1, 2],
    [1, 2, 3, 4],
  ]) {
    test(
      'unknown-length response of ${body.length} bytes cannot bypass size checks',
      () async {
        final client = DownloadClient([Response(200, body, length: -1)]);
        await expectLater(
          downloadVoicePack(
            pack,
            File('${root.path}/download'),
            client,
            (_) {},
          ),
          throwsFormatException,
        );
      },
    );
  }
}
