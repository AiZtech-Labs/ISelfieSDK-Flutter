import 'package:flutter_test/flutter_test.dart';
import 'package:iselfie_sdk_example/account/account_card.dart';
import 'package:iselfie_sdk_example/account/account_summary.dart';
import 'package:iselfie_sdk_example/auth/credentials.dart';
import 'package:material_ui/material_ui.dart';

const _organization = {'_id': 'org-1', 'name': 'test org'};

Map<String, dynamic> _withCardio(Map<String, Object?> cardio) => {
  'accountType': 'trial',
  'entitlement': {
    'mode': 'enforce',
    'products': {'cardio': cardio},
  },
};

void main() {
  group('AccountSummary.fromJson', () {
    test('reads a limited trial from the entitlement block', () {
      final summary = AccountSummary.fromJson(
        organization: _organization,
        orgStatus: _withCardio({
          'entitled': true,
          'limit': 100,
          'used': 26,
          'remaining': 74,
          'unlimited': false,
          'expired': false,
          'windowEnd': '2026-11-20T16:37:36.080Z',
          'source': 'trial',
        }),
      );

      expect(summary.organizationName, 'test org');
      expect(summary.plan, 'trial');
      expect((summary.used, summary.limit, summary.remaining), (26, 100, 74));
      expect(summary.planEnds, DateTime.utc(2026, 11, 20, 16, 37, 36, 80));
      expect(summary.canTest, isTrue);
    });

    test('an unlimited plan can always test', () {
      final summary = AccountSummary.fromJson(
        organization: _organization,
        orgStatus: _withCardio({
          'entitled': true,
          'used': 900,
          'remaining': 0,
          'unlimited': true,
          'source': 'subscription',
        }),
      );

      expect(summary.isUnlimited, isTrue);
      expect(summary.canTest, isTrue);
    });

    test('a free account is unlimited, even with a fair-use ceiling as limit', () {
      final summary = AccountSummary.fromJson(
        organization: {'_id': 'org-2', 'name': 'Alex corp'},
        // Shape of a real production response: an operator override with a window that ended,
        // so the block's `used` is stuck at 3 while the organization has run 7 tests.
        orgStatus: {
          'accountType': 'free',
          'totalCardioTestCount': 7,
          'entitlement': {
            'mode': 'enforce',
            'products': {
              'cardio': {
                'entitled': true,
                'limit': 5000,
                'used': 3,
                'remaining': 4997,
                'unlimited': false,
                'source': 'override',
                'windowEnd': '2026-11-15T18:46:12.623Z',
              },
            },
          },
        },
      );

      expect(summary.plan, 'free');
      expect(summary.isUnlimited, isTrue);
      expect(summary.used, 7);
      expect(summary.limit, isNull);
      expect(summary.canTest, isTrue);
    });

    test('the account type names the plan, not the meter source', () {
      final summary = AccountSummary.fromJson(
        organization: _organization,
        orgStatus: {
          'accountType': 'active',
          'entitlement': {
            'products': {
              'cardio': {'entitled': true, 'limit': 500, 'used': 10, 'source': 'plan'},
            },
          },
        },
      );

      expect(summary.plan, 'active');
      expect(summary.isUnlimited, isFalse);
      expect(summary.limit, 500);
    });

    test('no tests left, expired and not entitled cannot test', () {
      AccountSummary read(Map<String, Object?> cardio) =>
          AccountSummary.fromJson(organization: _organization, orgStatus: _withCardio(cardio));

      expect(read({'entitled': true, 'limit': 5, 'used': 5, 'remaining': 0}).canTest, isFalse);
      expect(read({'entitled': true, 'expired': true}).canTest, isFalse);
      expect(read({'entitled': false, 'reason': 'plan'}).canTest, isFalse);
    });

    test('legacy servers: a free account is unlimited', () {
      final summary = AccountSummary.fromJson(
        organization: _organization,
        orgStatus: {'accountType': 'free', 'totalCardioTestCount': 3},
      );

      expect(summary.plan, 'free');
      expect(summary.isUnlimited, isTrue);
      expect(summary.used, 3);
    });

    test('legacy servers: a trial uses the organization limit', () {
      final summary = AccountSummary.fromJson(
        organization: {
          ..._organization,
          'cardioTrialTestLimit': 10,
          'trialEnd': DateTime.now().add(const Duration(days: 3)).toIso8601String(),
        },
        orgStatus: {'accountType': 'trial', 'totalCardioTestCount': 4},
      );

      expect((summary.used, summary.limit, summary.remaining), (4, 10, 6));
      expect(summary.canTest, isTrue);
    });

    test('a missing name still shows something', () {
      final summary = AccountSummary.fromJson(organization: {'_id': 'x'}, orgStatus: {});
      expect(summary.organizationName, 'Unnamed organization');
    });
  });

  group('AccountCard', () {
    const credentials = ExampleCredentials(
      organizationId: 'org-1',
      apiKey: 'key',
      isProduction: true,
    );

    Future<void> pump(WidgetTester tester, {AccountSummary? summary, bool isLoading = false}) =>
        tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: AccountCard(
                credentials: credentials,
                summary: summary,
                isLoading: isLoading,
                onRetry: () {},
              ),
            ),
          ),
        );

    testWidgets('shows the organization, environment and usage', (tester) async {
      await pump(
        tester,
        summary: const AccountSummary(
          organizationName: 'test org',
          plan: 'trial',
          isEntitled: true,
          isExpired: false,
          isUnlimited: false,
          used: 26,
          limit: 100,
          remaining: 74,
        ),
      );

      expect(find.text('test org'), findsOneWidget);
      expect(find.text('Production'), findsOneWidget);
      expect(find.text('Free trial'), findsOneWidget);
      expect(find.text('Active'), findsOneWidget);
      expect(find.text('26'), findsOneWidget);
      expect(find.text(' / 100 tests used'), findsOneWidget);
      expect(find.text('74 left'), findsOneWidget);
    });

    testWidgets('shows an unlimited plan', (tester) async {
      await pump(
        tester,
        summary: const AccountSummary(
          organizationName: 'test org',
          plan: 'subscription',
          isEntitled: true,
          isExpired: false,
          isUnlimited: true,
          used: 12,
        ),
      );

      expect(find.text('Subscription'), findsOneWidget);
      expect(find.text('12'), findsOneWidget);
      expect(find.text(' / ∞ tests used'), findsOneWidget);
      expect(find.text('Unlimited'), findsOneWidget);
    });

    testWidgets('has a refresh button, and flags numbers that could not be refreshed', (
      tester,
    ) async {
      var refreshes = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AccountCard(
              credentials: credentials,
              summary: const AccountSummary(
                organizationName: 'test org',
                plan: 'trial',
                isEntitled: true,
                isExpired: false,
                isUnlimited: false,
                used: 26,
                limit: 100,
                remaining: 74,
              ),
              isLoading: false,
              refreshFailed: true,
              onRetry: () => refreshes++,
            ),
          ),
        ),
      );

      expect(find.textContaining("Couldn't refresh"), findsOneWidget);
      await tester.tap(find.byTooltip('Refresh the plan'));
      expect(refreshes, 1);
    });

    testWidgets('offers a retry when the plan could not be read', (tester) async {
      await pump(tester);

      expect(find.text("Couldn't load the plan."), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
    });
  });
}
