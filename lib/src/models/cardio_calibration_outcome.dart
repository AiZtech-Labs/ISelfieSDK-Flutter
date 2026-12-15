import 'package:meta/meta.dart';

import 'cardio_patient.dart';
import 'cardio_scan_failure.dart';
import 'cardio_test_outcome.dart';

/// How the calibration flow ended.
@immutable
sealed class CardioCalibrationOutcome {
  const CardioCalibrationOutcome();
}

/// The patient is calibrated. [test] is the test started from "Calibration Complete!" (Start
/// test), or null when the user closed the flow there.
final class CardioCalibrationCompleted extends CardioCalibrationOutcome {
  const CardioCalibrationCompleted(this.patient, {this.test});

  final CardioPatientStatus patient;
  final CardioTestOutcome? test;

  @override
  String toString() => 'CardioCalibrationCompleted($patient, test: $test)';
}

/// No calibration: [UnavailableFailure] (no session, no appUserId, API unreachable — nothing was
/// shown), [CancelledFailure] (the user closed it), or the scan failure the user saw.
final class CardioCalibrationFailed extends CardioCalibrationOutcome {
  const CardioCalibrationFailed(this.failure);

  final CardioScanFailure failure;

  @override
  String toString() => 'CardioCalibrationFailed($failure)';
}
