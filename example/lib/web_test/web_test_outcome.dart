import 'package:iselfie_sdk/iselfie_sdk.dart';

/// How a Web SDK flow ended, from the page's message (assets/web/cardio_web_test.html).
sealed class WebTestOutcome {
  const WebTestOutcome();

  /// Reads `{ type: 'completed' | 'failed' | 'cancelled', ... }`.
  factory WebTestOutcome.fromMessage(Map<String, dynamic> message) {
    switch (message['type']) {
      case 'completed':
        final result = message['result'];
        final test = result is Map ? result['test'] : null;
        final status = result is Map ? result['status'] : null;
        final patient = status is Map ? webStatusToPatient(status) : null;
        if (test is Map && test.isNotEmpty) {
          return WebTestCompleted(webResultToCardioResult(test), patient: patient);
        }
        // Calibration closed without its test: only the patient's status comes back.
        if (patient != null) return WebTestCalibrated(patient);
        // The Web SDK resolved without the vitals (its result page had no test data and closed
        // itself): report it instead of showing an empty result.
        return const WebTestFailed(
          code: 'WEB_EMPTY_RESULT',
          message: 'The Web SDK finished without returning the vitals',
        );
      case 'cancelled':
        return const WebTestCancelled();
      default:
        return WebTestFailed(
          code: message['code'] is String ? message['code'] as String : null,
          message: message['message'] is String ? message['message'] as String : 'Test failed',
        );
    }
  }
}

final class WebTestCompleted extends WebTestOutcome {
  const WebTestCompleted(this.result, {this.patient});

  /// The same type as the native SDK's, so the example shows both the same way.
  final CardioResult result;

  /// Set when the test ran from the calibration's "Start test".
  final CardioPatientStatus? patient;
}

/// The calibration was saved and closed without a test.
final class WebTestCalibrated extends WebTestOutcome {
  const WebTestCalibrated(this.patient);

  final CardioPatientStatus patient;
}

final class WebTestFailed extends WebTestOutcome {
  const WebTestFailed({this.code, required this.message});

  /// The Web SDK's code (e.g. AIZERR002), or one of the page's own (WEB_SDK_NOT_LOADED…).
  final String? code;
  final String message;

  @override
  String toString() => code == null ? message : '$code: $message';
}

final class WebTestCancelled extends WebTestOutcome {
  const WebTestCancelled();
}

int? _number(Object? value) => switch (value) {
  num() => value.round(),
  String() => num.tryParse(value)?.round(),
  _ => null,
};

DateTime? _date(Object? value) => value is String ? DateTime.tryParse(value) : null;

String? _string(Object? value) => value is String ? value : null;

/// The Web SDK's `test` object → [CardioResult]. Its fields come straight from the test page
/// (iselfieuiv2), where `hr` and `bp` may be a number or an object.
CardioResult webResultToCardioResult(Map<dynamic, dynamic> test) {
  final hr = test['hr'];
  final bp = test['bp'];
  CardioBloodPressure? bloodPressure;
  CardioBloodPressureClassification? classification;
  if (bp is Map) {
    final systolic = _number(bp['systolic'] ?? bp['sys']);
    final diastolic = _number(bp['diastolic'] ?? bp['dia']);
    final label = _string(bp['bp_label'] ?? bp['label']);
    if (systolic != null && diastolic != null) {
      // Appointment scan with a cuff fit: the numbers plus when that fit was taken.
      final hasFit = bp.containsKey('calibrated_at') || bp.containsKey('calibration_expired');
      bloodPressure = CardioBloodPressure(
        systolic: systolic,
        diastolic: diastolic,
        label: label,
        calibration: hasFit
            ? CardioBloodPressureCalibration(
                calibratedAt: _date(bp['calibrated_at']),
                validUntil: _date(bp['valid_until']),
                isExpired: bp['calibration_expired'] == true,
              )
            : null,
      );
    } else if (CardioBloodPressureColor.values.asNameMap()[bp['color']] case final color?) {
      // Appointment scan without a fit: a color and its label, never numbers.
      classification = CardioBloodPressureClassification(
        color: color,
        label: label ?? color.name,
        message: _string(bp['message']),
      );
    }
  }

  return CardioResult(
    testId: _string(test['_id']),
    createdAt: _date(test['createdAt']),
    heartRate: hr is Map ? _number(hr['value']) : _number(hr),
    heartRateConfidence: hr is Map ? _string(hr['confidence']) : null,
    bloodPressure: bloodPressure,
    bloodPressureClassification: classification,
    spo2: _number(test['spo2']),
    hrv: _number(test['hrv']),
    respiratoryRate: _number(test['rr']),
    appUserId: _string(test['app_user_id']),
    raw: Map<String, Object?>.from(test),
  );
}

/// The Web SDK's `patientStatus()` object → [CardioPatientStatus], as the native SDK returns it.
CardioPatientStatus webStatusToPatient(Map<dynamic, dynamic> status) {
  final profile = status['profile'] is Map ? status['profile'] as Map : const {};
  final calibration = status['calibration'] is Map ? status['calibration'] as Map : const {};
  final dob = _date(profile['dob']);
  return CardioPatientStatus(
    appUserId: _string(status['app_user_id']) ?? '',
    dateOfBirth: dob == null ? null : DateTime.utc(dob.year, dob.month, dob.day),
    sexAtBirth: CardioSexAtBirth.values.asNameMap()[profile['sex']],
    calibration: CardioCalibrationState(
      isCalibrated: calibration['calibrated'] == true,
      isExpired: calibration['expired'] == true,
      calibratedAt: _date(calibration['calibratedAt']),
      validUntil: _date(calibration['validUntil']),
      readings: _number(calibration['readings']) ?? 0,
    ),
  );
}
