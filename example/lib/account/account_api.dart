import 'package:iselfie_sdk/iselfie_sdk.dart';

import '../api/iselfie_api.dart';
import 'account_summary.dart';

/// Reads the organization's name and plan with an access token — the same calls the SDK makes
/// inside `initialize`, which doesn't expose them.
abstract final class AccountApi {
  /// The summary, or null when either call fails.
  static Future<AccountSummary?> load({
    required ISelfieEnvironment environment,
    required String organizationId,
    required String accessToken,
  }) async {
    final verified = await ISelfieApi.postJson(environment, '/sdk/central/access-token/verify', {
      'access_token': accessToken,
      'organizationId': organizationId,
    });
    final organization = verified?['organization'];
    if (organization is! Map<String, dynamic>) return null;

    final status = await ISelfieApi.postJson(environment, '/sdk/central/orgStatus', {
      'organizationId': organization['_id'] ?? organizationId,
    }, accessToken: accessToken);
    final data = status?['data'];
    if (data is! Map<String, dynamic>) return null;

    return AccountSummary.fromJson(organization: organization, orgStatus: data);
  }
}
