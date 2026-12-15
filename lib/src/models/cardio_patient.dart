import 'package:meta/meta.dart';

/// Sex at birth, as the patient gave it in the calibration flow.
enum CardioSexAtBirth { male, female }

/// The patient's blood-pressure calibration.
@immutable
class CardioCalibrationState {
  const CardioCalibrationState({
    required this.isCalibrated,
    required this.isExpired,
    this.calibratedAt,
    this.validUntil,
    required this.readings,
  });

  /// A calibration within the last 90 days.
  final bool isCalibrated;

  /// Calibrated before, but more than 90 days ago: offer to calibrate again.
  final bool isExpired;

  /// UTC; null when never calibrated.
  final DateTime? calibratedAt;

  /// UTC; [calibratedAt] + 90 days.
  final DateTime? validUntil;

  /// Cuff readings behind the current calibration.
  final int readings;

  @override
  String toString() =>
      'CardioCalibrationState(isCalibrated: $isCalibrated, isExpired: $isExpired, '
      'validUntil: $validUntil, readings: $readings)';
}

/// The session's patient (the `appUserId` passed to `ISelfieCardio.initialize`): what the
/// calibration flow asked them, and their calibration.
@immutable
class CardioPatientStatus {
  const CardioPatientStatus({
    required this.appUserId,
    this.dateOfBirth,
    this.sexAtBirth,
    required this.calibration,
  });

  final String appUserId;

  /// A calendar day (UTC midnight); null while the patient hasn't given it.
  final DateTime? dateOfBirth;

  /// Null while the patient hasn't given it.
  final CardioSexAtBirth? sexAtBirth;

  final CardioCalibrationState calibration;

  @override
  String toString() =>
      'CardioPatientStatus(appUserId: $appUserId, dateOfBirth: $dateOfBirth, '
      'sexAtBirth: $sexAtBirth, calibration: $calibration)';
}
