/// The signed-in organization and its heart test plan, as shown on the account card.
class AccountSummary {
  const AccountSummary({
    required this.organizationName,
    required this.plan,
    required this.isEntitled,
    required this.isExpired,
    required this.isUnlimited,
    this.used,
    this.limit,
    this.remaining,
    this.planEnds,
  });

  final String organizationName;

  /// The account type ("free", "trial", "active"…), or the plan source when the server sends none.
  final String plan;
  final bool isEntitled;
  final bool isExpired;
  final bool isUnlimited;
  final int? used;
  final int? limit;
  final int? remaining;

  /// End of the trial or of the current subscription period.
  final DateTime? planEnds;

  bool get canTest =>
      isEntitled && !isExpired && (isUnlimited || remaining == null || remaining! > 0);

  /// Reads the organization from `/sdk/central/access-token/verify` and the plan from
  /// `/sdk/central/orgStatus`. Prefers the server's entitlement block (`entitlement.products.cardio`);
  /// older servers without it fall back to the legacy fields.
  factory AccountSummary.fromJson({
    required Map<String, dynamic> organization,
    required Map<String, dynamic> orgStatus,
  }) {
    final name = (organization['name'] as String?)?.trim();
    final organizationName = (name == null || name.isEmpty) ? 'Unnamed organization' : name;

    final accountType = _string(orgStatus['accountType']) ?? _string(organization['accountType']);

    final entitlement = orgStatus['entitlement'];
    final products = entitlement is Map ? entitlement['products'] : null;
    final cardio = products is Map ? products['cardio'] : null;
    if (cardio is Map) {
      final isEntitled = cardio['entitled'] != false;
      // A free account's plan is unlimited. The server may still send a number as `limit`: the
      // platform's fair-use ceiling, which it doesn't tell apart from a plan limit in this block.
      final isUnlimited = cardio['unlimited'] == true || (accountType == 'free' && isEntitled);
      return AccountSummary(
        organizationName: organizationName,
        plan: accountType ?? _string(cardio['source']) ?? 'unknown',
        isEntitled: isEntitled,
        isExpired: cardio['expired'] == true || cardio['reason'] == 'trial_expired',
        isUnlimited: isUnlimited,
        // Unlimited: all the organization's tests. The block's `used` only counts the meter's
        // window, which can be stale (an operator override keeps its old windowEnd).
        used: isUnlimited
            ? _int(orgStatus['totalCardioTestCount']) ?? _int(cardio['used'])
            : _int(cardio['used']),
        limit: isUnlimited ? null : _int(cardio['limit']),
        remaining: isUnlimited ? null : _int(cardio['remaining']),
        planEnds: _date(cardio['windowEnd']),
      );
    }

    // Legacy servers: the same rules as the SDK's legacy plan check.
    final used = _int(orgStatus['totalCardioTestCount']);
    switch (accountType) {
      case 'free':
        return AccountSummary(
          organizationName: organizationName,
          plan: 'free',
          isEntitled: true,
          isExpired: false,
          isUnlimited: true,
          used: used,
        );
      case 'trial' || 'trial_expired':
        final limit = _int(organization['cardioTrialTestLimit']);
        final trialEnd = _date(organization['trialEnd']);
        return AccountSummary(
          organizationName: organizationName,
          plan: 'trial',
          isEntitled: true,
          isExpired:
              accountType == 'trial_expired' ||
              (trialEnd != null && DateTime.now().isAfter(trialEnd)),
          isUnlimited: false,
          used: used,
          limit: limit,
          remaining: (limit != null && used != null) ? (limit - used).clamp(0, limit) : null,
          planEnds: trialEnd,
        );
      default:
        return AccountSummary(
          organizationName: organizationName,
          plan: accountType ?? 'unknown',
          isEntitled: accountType == 'active',
          isExpired: false,
          isUnlimited: false,
          used: used,
        );
    }
  }

  static String? _string(Object? value) => value is String && value.isNotEmpty ? value : null;

  static int? _int(Object? value) => value is num ? value.toInt() : null;

  static DateTime? _date(Object? value) => value is String ? DateTime.tryParse(value) : null;
}
