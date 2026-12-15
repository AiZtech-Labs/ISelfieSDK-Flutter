import 'dart:convert';
import 'dart:io';

import 'package:iselfie_sdk/iselfie_sdk.dart';

/// The few iSelfie API calls the example makes on its own (the SDK makes the rest). JSON in, JSON
/// out; null when the call fails or the server can't be reached.
abstract final class ISelfieApi {
  static Future<Map<String, dynamic>?> postJson(
    ISelfieEnvironment environment,
    String path,
    Map<String, Object?> body, {
    String? accessToken,
  }) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      final request = await client.postUrl(environment.baseUrl.resolve(path));
      request.headers.contentType = ContentType.json;
      if (accessToken != null) request.headers.set('X-Api-Key', accessToken);
      request.write(jsonEncode(body));
      final response = await request.close();
      final text = await response.transform(utf8.decoder).join();
      if (response.statusCode < 200 || response.statusCode >= 300) return null;
      final json = jsonDecode(text);
      return json is Map<String, dynamic> ? json : null;
    } on Exception {
      return null;
    } finally {
      client.close();
    }
  }
}
