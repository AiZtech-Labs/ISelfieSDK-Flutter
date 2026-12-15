import 'package:material_ui/material_ui.dart';

import '../auth/credentials.dart';
import 'account_summary.dart';

/// The signed-in organization: name, environment, plan and how many tests are left.
class AccountCard extends StatelessWidget {
  const AccountCard({
    super.key,
    required this.credentials,
    required this.summary,
    required this.isLoading,
    required this.onRetry,
    this.refreshFailed = false,
  });

  final ExampleCredentials credentials;

  /// Null while loading, or when the plan couldn't be read.
  final AccountSummary? summary;
  final bool isLoading;

  /// Reloads the plan (the refresh button, and Retry).
  final VoidCallback onRetry;

  /// The last refresh failed: the numbers shown may be out of date.
  final bool refreshFailed;

  @override
  Widget build(BuildContext context) {
    final summary = this.summary;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Header(
              credentials: credentials,
              organizationName: summary?.organizationName,
              isLoading: isLoading,
              onRefresh: onRetry,
            ),
            const Divider(height: 24),
            if (summary != null) ...[
              _Plan(summary: summary),
              if (refreshFailed && !isLoading) ...[
                const SizedBox(height: 8),
                Text(
                  "Couldn't refresh — these numbers may be out of date.",
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: Theme.of(context).colorScheme.error),
                ),
              ],
            ] else if (isLoading)
              const _Loading()
            else
              _LoadFailed(onRetry: onRetry),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.credentials,
    required this.organizationName,
    required this.isLoading,
    required this.onRefresh,
  });

  final ExampleCredentials credentials;
  final String? organizationName;
  final bool isLoading;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = organizationName;
    return Row(
      children: [
        CircleAvatar(
          backgroundColor: theme.colorScheme.primaryContainer,
          foregroundColor: theme.colorScheme.onPrimaryContainer,
          child: Text(name == null || name.isEmpty ? '?' : name.characters.first.toUpperCase()),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name ?? 'Organization',
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                credentials.organizationId,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        _EnvironmentBadge(isProduction: credentials.isProduction),
        SizedBox.square(
          dimension: 40,
          child: isLoading
              ? const Padding(
                  padding: EdgeInsets.all(12),
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : IconButton(
                  tooltip: 'Refresh the plan',
                  icon: const Icon(Icons.refresh, size: 20),
                  onPressed: onRefresh,
                ),
        ),
      ],
    );
  }
}

class _EnvironmentBadge extends StatelessWidget {
  const _EnvironmentBadge({required this.isProduction});

  final bool isProduction;

  @override
  Widget build(BuildContext context) {
    final color = isProduction ? Colors.green : Colors.orange;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        isProduction ? 'Production' : 'Development',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: isProduction ? Colors.green.shade800 : Colors.orange.shade900,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _Plan extends StatelessWidget {
  const _Plan({required this.summary});

  final AccountSummary summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final status = _status(summary);
    final ends = summary.planEnds;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.favorite_outline, size: 18, color: theme.colorScheme.primary),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                _planName(summary.plan),
                style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
            Text(
              status.label,
              style: theme.textTheme.labelMedium?.copyWith(
                color: status.isOk ? Colors.green.shade700 : theme.colorScheme.error,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        if (ends != null) ...[
          const SizedBox(height: 4),
          Text(
            _endsText(summary.plan, ends),
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ],
        const SizedBox(height: 12),
        _Usage(summary: summary),
      ],
    );
  }

  static ({String label, bool isOk}) _status(AccountSummary summary) {
    if (!summary.isEntitled) return (label: 'Not in plan', isOk: false);
    if (summary.isExpired) return (label: 'Expired', isOk: false);
    if (!summary.canTest) return (label: 'No tests left', isOk: false);
    return (label: 'Active', isOk: true);
  }

  static String _planName(String plan) => switch (plan) {
    'trial' || 'trial_expired' => 'Free trial',
    'subscription' || 'active' => 'Subscription',
    'free' => 'Free plan',
    'none' => 'No plan',
    _ => plan.isEmpty ? 'Plan' : '${plan[0].toUpperCase()}${plan.substring(1)}',
  };

  static String _endsText(String plan, DateTime ends) {
    final local = ends.toLocal();
    final date = '${_months[local.month - 1]} ${local.day}, ${local.year}';
    final days = local.difference(DateTime.now()).inHours / 24;
    final verb = plan == 'trial' ? 'Ends' : 'Period ends';
    if (days < 0) return '${plan == 'trial' ? 'Ended' : 'Period ended'} $date';
    final left = days < 1 ? 'less than a day left' : '${days.floor()} days left';
    return '$verb $date · $left';
  }

  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
}

class _Usage extends StatelessWidget {
  const _Usage({required this.summary});

  final AccountSummary summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final used = summary.used ?? 0;
    final limit = summary.limit;

    if (summary.isUnlimited) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text(
            '$used',
            style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
          Text(' / ∞ tests used', style: theme.textTheme.bodyMedium),
          const Spacer(),
          Icon(Icons.all_inclusive, size: 18, color: theme.colorScheme.primary),
          const SizedBox(width: 4),
          Text(
            'Unlimited',
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.primary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      );
    }

    if (limit == null || limit <= 0) {
      return Text('$used tests used', style: theme.textTheme.bodyMedium);
    }

    final remaining = summary.remaining ?? (limit - used).clamp(0, limit);
    final fraction = (used / limit).clamp(0.0, 1.0);
    final isLow = remaining <= limit * 0.1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              '$used',
              style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            Text(' / $limit tests used', style: theme.textTheme.bodyMedium),
            const Spacer(),
            Text(
              '$remaining left',
              style: theme.textTheme.labelLarge?.copyWith(
                color: isLow ? theme.colorScheme.error : theme.colorScheme.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: fraction,
            minHeight: 8,
            color: isLow ? theme.colorScheme.error : null,
          ),
        ),
      ],
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) {
    return const Row(
      children: [
        SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2)),
        SizedBox(width: 12),
        Text('Loading the plan…'),
      ],
    );
  }
}

class _LoadFailed extends StatelessWidget {
  const _LoadFailed({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Expanded(child: Text("Couldn't load the plan.")),
        TextButton(onPressed: onRetry, child: const Text('Retry')),
      ],
    );
  }
}
