import 'package:iselfie_sdk/iselfie_sdk.dart';

import '../api/iselfie_api.dart';

/// EXAMPLE ONLY — mints the SDK access token from the API key
/// (`POST /sdk/central/access-token`). In a real app this call lives on the integrator's
/// backend and the app only receives the token: the API key must never ship inside an app.
abstract final class ExampleTokenMinter {
  /// The access token, or null when the API refused the credentials or couldn't be reached.
  static Future<String?> mint({
    required ISelfieEnvironment environment,
    required String organizationId,
    required String apiKey,
  }) async {
    final json = await ISelfieApi.postJson(environment, '/sdk/central/access-token', {
      'organizationId': organizationId,
      'apikey': apiKey,
    });
    final token = json?['access_token'];
    return token is String && token.isNotEmpty ? token : null;
  }
}
