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
  static const base = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:8000/api/v1',
  );
  String? token;
  final http.Client client;
  WorkspaceApi({http.Client? client}) : client = client ?? http.Client();
  Map<String, String> get headers => {
    'Accept': 'application/json',
    'Content-Type': 'application/json',
    if (token != null) 'Authorization': 'Bearer $token',
  };
  Future<dynamic> call(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? body,
  }) async {
    final request = http.Request(method, Uri.parse('$base/$path'))
      ..headers.addAll(headers);
    if (body != null) request.body = jsonEncode(body);
    final response = await http.Response.fromStream(
      await client.send(request).timeout(const Duration(seconds: 60)),
    );
    if (response.statusCode == 204) return null;
    final data = jsonDecode(response.body);
    if (response.statusCode >= 400) {
      throw ApiFailure(
        response.statusCode,
        data['errors'] != null
            ? (data['errors'] as Map).values.expand((v) => v as List).join(' ')
            : data['message'] ?? 'Request failed',
        data['current'],
      );
    }
    return data;
  }

  Future<Uint8List> file(int id) async {
    final r = await client
        .get(Uri.parse('$base/documents/$id/file'), headers: headers)
        .timeout(const Duration(seconds: 60));
    if (r.statusCode != 200) {
      throw ApiFailure(r.statusCode, 'Could not download file');
    }
    return r.bodyBytes;
  }

  Future<dynamic> upload(String path) async {
    final req = http.MultipartRequest('POST', Uri.parse('$base/documents'))
      ..headers.addAll({
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      })
      ..files.add(await http.MultipartFile.fromPath('file', path));
    final response = await http.Response.fromStream(await client.send(req));
    final data = jsonDecode(response.body);
    if (response.statusCode >= 400) {
      throw ApiFailure(response.statusCode, data['message'] ?? 'Upload failed');
    }
    return data;
  }
}
