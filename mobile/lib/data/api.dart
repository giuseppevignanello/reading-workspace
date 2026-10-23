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

/// Disabled transport seam for a future independently deployed HTTP API.
/// No endpoint, request construction or authentication flow exists in this build.
class WorkspaceApi {
  String? token;
  bool backendEnabled = false;
  final http.Client client;
  WorkspaceApi({http.Client? client}) : client = client ?? http.Client();

  Never requireBackend() => throw StateError(
    'Backend transport is unavailable in this standalone mobile application.',
  );

  Future<dynamic> call(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? body,
  }) async => requireBackend();

  Future<Uint8List> file(int id) async => requireBackend();
  Future<dynamic> upload(String path) async => requireBackend();
  Future<dynamic> uploadBytes(
    String endpoint,
    Uint8List bytes,
    String filename,
  ) async => requireBackend();
}
