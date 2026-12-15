import 'package:meta/meta.dart';

@immutable
class CardioBloodPressure {
  const CardioBloodPressure({required this.systolic, required this.diastolic, this.label, this.calibration});

  /// mmHg.
  final int systolic;

  /// mmHg.
  final int diastolic;

  /// Server classification, e.g. "Normal".
  final String? label;

  /// Set when the numbers come from the patient's calibration (appointment scan).
  final CardioBloodPressureCalibration? calibration;

  @override
  bool operator ==(Object other) =>
      other is CardioBloodPressure &&
      other.systolic == systolic &&
      other.diastolic == diastolic &&
      other.label == label &&
      other.calibration == calibration;

  @override
  int get hashCode => Object.hash(systolic, diastolic, label, calibration);

  @override
  String toString() => '$systolic/$diastolic${label == null ? '' : ' ($label)'}';
}

/// The calibration an appointment scan's numbers came from.
@immutable
class CardioBloodPressureCalibration {
  const CardioBloodPressureCalibration({this.calibratedAt, this.validUntil, required this.isExpired});

  final DateTime? calibratedAt;
  final DateTime? validUntil;

  /// The 90 days had passed and the patient chose not to recalibrate.
  final bool isExpired;

  @override
  bool operator ==(Object other) =>
      other is CardioBloodPressureCalibration &&
      other.calibratedAt == calibratedAt &&
      other.validUntil == validUntil &&
      other.isExpired == isExpired;

  @override
  int get hashCode => Object.hash(calibratedAt, validUntil, isExpired);
}

/// Yellow and amber are two stages of elevated. Gray: the scan was inconclusive twice.
enum CardioBloodPressureColor { green, yellow, amber, red, gray }

/// An uncalibrated appointment scan's blood pressure: a colour and its label, never numbers.
@immutable
class CardioBloodPressureClassification {
  const CardioBloodPressureClassification({
    required this.color,
    required this.label,
    this.message,
    this.localizedLabel,
    this.text,
  });

  final CardioBloodPressureColor color;

  /// "Normal", "Elevated", "High" or "Indeterminate".
  final String label;

  /// The traffic light row the server picked, e.g. "amber_monitor".
  final String? message;

  /// [label] in the SDK's language, as the result page shows it.
  final String? localizedLabel;

  /// The advice the result page shows with the colour, in the SDK's language.
  final String? text;

  @override
  bool operator ==(Object other) =>
      other is CardioBloodPressureClassification &&
      other.color == color &&
      other.label == label &&
      other.message == message &&
      other.localizedLabel == localizedLabel &&
      other.text == text;

  @override
  int get hashCode => Object.hash(color, label, message, localizedLabel, text);

  @override
  String toString() => '$label (${color.name})';
}

/// The vitals of a completed test. Every metric is optional: the server leaves out (null) the
/// ones the organization's plan doesn't include, and a measurement can also be missing on its own.
@immutable
class CardioResult {
  const CardioResult({
    this.testId,
    this.createdAt,
    this.heartRate,
    this.heartRateConfidence,
    this.bloodPressure,
    this.bloodPressureClassification,
    this.spo2,
    this.hrv,
    this.respiratoryRate,
    this.appUserId,
    this.elapsed,
    this.raw = const {},
  });

  /// Id of the test stored on the iSelfie server (also sent in the webhook).
  final String? testId;

  /// When the server stored the test (UTC).
  final DateTime? createdAt;

  /// Beats per minute.
  final int? heartRate;

  /// Server confidence for the heart rate, e.g. "medium".
  final String? heartRateConfidence;

  final CardioBloodPressure? bloodPressure;

  /// Instead of [bloodPressure] on an uncalibrated appointment scan.
  final CardioBloodPressureClassification? bloodPressureClassification;

  /// Blood oxygen saturation, in %.
  final int? spo2;

  /// Heart rate variability, in ms.
  final int? hrv;

  /// Breaths per minute.
  final int? respiratoryRate;

  /// The appUserId this test was recorded with.
  final String? appUserId;

  /// How long the signal collection took.
  final Duration? elapsed;

  /// The full server response, for fields this type doesn't model yet.
  final Map<String, Object?> raw;

  @override
  String toString() =>
      'CardioResult(hr: $heartRate, bp: ${bloodPressure ?? bloodPressureClassification}, spo2: $spo2, hrv: $hrv, '
      'rr: $respiratoryRate, testId: $testId)';
}
