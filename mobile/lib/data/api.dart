import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

class ApiFailure implements Exception {
  final int status;
  final String message;
  final Map<String, dynamic>? current;
  ApiFailure(this.status, this.message, [this.current]);
  @override
  String toString() => message;
}

class WorkspaceApi {
  final String origin;
  String? token;
  bool backendEnabled = false;
  final http.Client client;
  WorkspaceApi({
    http.Client? client,
    this.origin = const String.fromEnvironment('QUOLIVRA_CLOUD_ORIGIN'),
  }) : client = client ?? http.Client();

  Uri? get base {
    final uri = Uri.tryParse(origin);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        (uri.path.isNotEmpty && uri.path != '/')) {
      return null;
    }
    return uri;
  }

  void requireBackend() {
    if (!backendEnabled || base == null || token == null) {
      throw StateError('Connect a Premium account to use cloud sync.');
    }
  }

  Uri endpoint(String path) => base!.resolve('/api/v1/$path');

  Future<Map<String, dynamic>> login(String email, String password) async {
    if (base == null) {
      throw StateError('Cloud sync is unavailable in this build.');
    }
    final result = await _json('auth/login', 'POST', {
      'email': email.trim(),
      'password': password,
      'client': 'mobile',
    }, authenticated: false);
    if (result['token'] is! String || result['user'] is! Map<String, dynamic>) {
      throw const FormatException('Invalid cloud session.');
    }
    return result;
  }

  Future<http.Response> _send(
    http.BaseRequest request, {
    bool authenticated = true,
  }) async {
    request.followRedirects = false;
    if (authenticated) request.headers['Authorization'] = 'Bearer $token';
    final response = await http.Response.fromStream(await client.send(request))
        .timeout(const Duration(minutes: 5));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      Map<String, dynamic>? error;
      try {
        error =
            jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      } catch (_) {
        // A proxy can return an HTML error page.
      }
      throw ApiFailure(
        response.statusCode,
        error?['message'] as String? ??
            'Cloud request failed (${response.statusCode}).',
        error?['current'] as Map<String, dynamic>?,
      );
    }
    return response;
  }

  Future<dynamic> _json(
    String path,
    String method,
    Map<String, dynamic>? body, {
    bool authenticated = true,
  }) async {
    final request = http.Request(method, endpoint(path));
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.bodyBytes = utf8.encode(jsonEncode(body));
    }
    final response = await _send(request, authenticated: authenticated);
    if (response.statusCode == 204) return null;
    return jsonDecode(utf8.decode(response.bodyBytes));
  }

  Future<dynamic> call(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? body,
  }) async {
    requireBackend();
    return _json(path, method, body);
  }

  Future<Uint8List> file(int id) async {
    requireBackend();
    return (await _send(http.Request('GET', endpoint('documents/$id/file'))))
        .bodyBytes;
  }

  Future<dynamic> upload(String path) async {
    requireBackend();
    throw UnsupportedError('Use the verified snapshot upload.');
  }

  Future<dynamic> uploadBytes(
    String endpoint,
    Uint8List bytes,
    String filename,
  ) async {
    requireBackend();
    final request = http.MultipartRequest('POST', this.endpoint(endpoint))
      ..files.add(
        http.MultipartFile.fromBytes('file', bytes, filename: filename),
      );
    return jsonDecode(utf8.decode((await _send(request)).bodyBytes));
  }
}
