import 'package:flutter_test/flutter_test.dart';
import 'package:iselfie_sdk/iselfie_sdk.dart';
import 'package:iselfie_sdk_example/auth/credentials.dart';
import 'package:iselfie_sdk_example/cardio_test/options_form.dart';
import 'package:iselfie_sdk_example/cardio_test/samples.dart';
import 'package:iselfie_sdk_example/cardio_test/test_settings.dart';
import 'package:iselfie_sdk_example/web_test/web_test_config.dart';
import 'package:iselfie_sdk_example/web_test/web_test_outcome.dart';
import 'package:material_ui/material_ui.dart';

const _credentials = ExampleCredentials(
  organizationId: 'org-1',
  apiKey: 'key',
  isProduction: false,
);

Map<String, Object?> _build(ExampleSettings settings, {bool deviceIsDark = false}) =>
    WebTestConfig.build(
      credentials: _credentials,
      accessToken: 'token',
      appUserId: 'user-1',
      settings: settings,
      deviceIsDark: deviceIsDark,
    );

void main() {
  group('WebTestConfig', () {
    test('passes the credentials and the dev environment', () {
      final config = _build(ExampleSettings());

      expect(config['accessToken'], 'token');
      expect(config['organizationId'], 'org-1');
      expect(config['appUserId'], 'user-1');
      expect(config['environment'], 'dev');
      expect(config['flow'], 'test');
    });

    test('passes the flow the page should start', () {
      final config = WebTestConfig.build(
        credentials: _credentials,
        accessToken: 'token',
        appUserId: 'user-1',
        settings: ExampleSettings(),
        deviceIsDark: false,
        flow: WebTestFlow.appointment,
      );

      expect(config['flow'], 'appointment');
    });

    test('sends every option explicitly, under the Web SDK names', () {
      final settings = ExampleSettings()
        ..language = CardioLanguage.spanish
        ..enableResultSharing = true
        ..progressBarPosition = CardioProgressBarPosition.top
        ..terminateTestIfConditionPersisted = true
        ..testTerminationTimeOutSeconds = 9;
      final options = _build(settings)['options']! as Map<String, Object?>;

      expect(options['language'], 'es');
      expect(options['enablePDFSharing'], isTrue);
      expect(options['progressBarPosition'], 'top');
      expect(options['terminateTestIfConditionPersisted'], isTrue);
      expect(options['testTerminationTimeOut'], 9);
      expect(options['timezone'], isNull); // the page fills in the device's
      expect(options.containsKey('allowsDontShowAgain'), isFalse); // native only
    });

    test('the result page is off by default on the web, on for native, and can be turned on', () {
      final settings = ExampleSettings();
      expect(settings.displayResults, isTrue); // native default unchanged
      expect((_build(settings)['options']! as Map)['displayResults'], isFalse);

      settings.webDisplayResults = true;
      expect((_build(settings)['options']! as Map)['displayResults'], isTrue);
    });

    test('System style follows the device theme', () {
      final settings = ExampleSettings()..style = ExampleStyle.system;
      final dark = _build(settings, deviceIsDark: true)['options']! as Map<String, Object?>;
      final light = _build(settings)['options']! as Map<String, Object?>;

      expect(dark['isDarkMode'], isTrue);
      expect(light['isDarkMode'], isFalse);
    });

    test('built-in looks send no colors; the brand look sends its palette as CSS', () {
      final plain = WebTestConfig.styles(ExampleSettings(), isDark: false);
      final brand = WebTestConfig.styles(
        ExampleSettings()
          ..style = ExampleStyle.brand
          ..fontFamily = 'Avenir Next',
        isDark: false,
      );

      expect(plain, isEmpty);
      expect(brand['buttonColor'], '#00897BFF');
      expect(brand['pageBackgroundColor'], 'linear-gradient(180deg, #E0F2F1FF, #FFFFFFFF)');
      expect(brand['fontFace'], 'Avenir Next');
    });

    test('custom instructions convert to the Web SDK JSON and back', () {
      final json = WebTestConfig.instructionsToWebJson(ExampleSamples.itemInstructions);
      final roundTrip = CardioInstructionContent.fromWebJson(json)!;

      expect(json['type'], 'text');
      expect(roundTrip.translations.map((t) => t.language), [
        CardioLanguage.english,
        CardioLanguage.spanish,
        CardioLanguage.arabic,
      ]);
      expect(roundTrip.translations.last.isRightToLeft, isTrue);

      final html = WebTestConfig.instructionsToWebJson(ExampleSamples.htmlInstructions);
      expect(html['type'], 'html');
    });
  });

  group('WebTestOutcome', () {
    test('reads a completed test with object fields', () {
      final outcome = WebTestOutcome.fromMessage({
        'type': 'completed',
        'result': {
          'test': {
            'hr': {'value': 76, 'confidence': 'medium'},
            'bp': {'sys': 129, 'dia': 79, 'bp_label': 'Normal'},
            'spo2': 98,
            'hrv': 26,
            'rr': 20,
            'createdAt': '2026-11-18T18:24:34.779Z',
          },
        },
      });

      final result = (outcome as WebTestCompleted).result;
      expect(result.heartRate, 76);
      expect(result.heartRateConfidence, 'medium');
      expect(result.bloodPressure?.systolic, 129);
      expect(result.bloodPressure?.diastolic, 79);
      expect(result.bloodPressure?.label, 'Normal');
      expect((result.spo2, result.hrv, result.respiratoryRate), (98, 26, 20));
      expect(result.createdAt, DateTime.utc(2026, 11, 18, 18, 24, 34, 779));
    });

    test('reads plain numbers too', () {
      final outcome = WebTestOutcome.fromMessage({
        'type': 'completed',
        'result': {
          'test': {
            'hr': 81,
            'bp': {'systolic': 120, 'diastolic': 70},
          },
        },
      });

      final result = (outcome as WebTestCompleted).result;
      expect(result.heartRate, 81);
      expect(result.bloodPressure?.systolic, 120);
      expect(result.spo2, isNull); // missing metrics stay missing
    });

    test('a completed test without vitals is reported, not shown empty', () {
      // What the iSelfie page sends when its result page had no test data: {test: undefined}.
      final outcome = WebTestOutcome.fromMessage({'type': 'completed', 'result': {}});

      expect(outcome, isA<WebTestFailed>());
      expect((outcome as WebTestFailed).code, 'WEB_EMPTY_RESULT');
    });

    test('an appointment scan without a fit reads the color, not numbers', () {
      final outcome = WebTestOutcome.fromMessage({
        'type': 'completed',
        'result': {
          'test': {
            'hr': {'value': 96},
            'bp': {'color': 'amber', 'label': 'Elevated', 'message': 'amber_monitor'},
          },
        },
      });

      final result = (outcome as WebTestCompleted).result;
      expect(result.bloodPressure, isNull);
      expect(
        result.bloodPressureClassification,
        const CardioBloodPressureClassification(
          color: CardioBloodPressureColor.amber,
          label: 'Elevated',
          message: 'amber_monitor',
        ),
      );
    });

    test('an appointment scan with a fit reads the numbers and the fit dates', () {
      final outcome = WebTestOutcome.fromMessage({
        'type': 'completed',
        'result': {
          'test': {
            'bp': {
              'systolic': 111,
              'diastolic': 72,
              'calibrated_at': '2026-12-11T15:00:00.000Z',
              'valid_until': '2027-03-11T15:00:00.000Z',
              'calibration_expired': false,
            },
          },
        },
      });

      final bp = (outcome as WebTestCompleted).result.bloodPressure!;
      expect((bp.systolic, bp.diastolic), (111, 72));
      expect(bp.calibration?.validUntil, DateTime.utc(2027, 3, 11, 15));
      expect(bp.calibration?.isExpired, isFalse);
    });

    test('calibration closed without a test returns the patient', () {
      final outcome = WebTestOutcome.fromMessage({
        'type': 'completed',
        'result': {
          'status': {
            'app_user_id': 'user-1',
            'profile': {'dob': '1980-05-17', 'sex': 'female'},
            'calibration': {
              'calibrated': true,
              'expired': false,
              'calibratedAt': '2026-12-11T15:00:00.000Z',
              'validUntil': '2027-03-11T15:00:00.000Z',
              'readings': 1,
            },
          },
        },
      });

      final patient = (outcome as WebTestCalibrated).patient;
      expect(patient.appUserId, 'user-1');
      expect(patient.dateOfBirth, DateTime.utc(1980, 5, 17));
      expect(patient.sexAtBirth, CardioSexAtBirth.female);
      expect(patient.calibration.isCalibrated, isTrue);
      expect(patient.calibration.readings, 1);
    });

    test('calibration then test returns both', () {
      final outcome = WebTestOutcome.fromMessage({
        'type': 'completed',
        'result': {
          'test': {'hr': 70},
          'status': {'app_user_id': 'user-1', 'profile': {}, 'calibration': {'calibrated': true}},
        },
      });

      final completed = outcome as WebTestCompleted;
      expect(completed.result.heartRate, 70);
      expect(completed.patient?.calibration.isCalibrated, isTrue);
      expect(completed.patient?.dateOfBirth, isNull);
    });

    test('reads cancelled and failed', () {
      expect(WebTestOutcome.fromMessage({'type': 'cancelled'}), isA<WebTestCancelled>());

      final failed = WebTestOutcome.fromMessage({
        'type': 'failed',
        'code': 'AIZERR002',
        'message': 'Trial usage limit exceeded',
      });
      expect(failed, isA<WebTestFailed>());
      expect('$failed', 'AIZERR002: Trial usage limit exceeded');
    });
  });

  group('OptionsForm in web mode', () {
    testWidgets('shows the page origin and turns off the native-only option', (tester) async {
      final settings = ExampleSettings()..sdkMode = SdkMode.web;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: OptionsForm(settings: settings, enabled: true)),
          ),
        ),
      );

      expect(find.text('Web SDK'), findsOneWidget);
      expect(find.text('Page origin'), findsOneWidget);
      expect(find.text('Native SDK only'), findsOneWidget);
      expect(find.textContaining('shares a PDF'), findsOneWidget);
    });
  });
}
