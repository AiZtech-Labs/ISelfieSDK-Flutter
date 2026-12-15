import 'package:iselfie_sdk/iselfie_sdk.dart';
import 'package:material_ui/material_ui.dart';

/// The patient's profile and BP calibration, as `ISelfieCardio.patientStatus()` /
/// `startCalibration()` return them.
class PatientCard extends StatelessWidget {
  const PatientCard({super.key, required this.patient});

  final CardioPatientStatus patient;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final calibration = patient.calibration;
    final state = calibration.isCalibrated
        ? 'Calibrated'
        : calibration.isExpired
        ? 'Expired — calibrate again'
        : 'Not calibrated';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 6,
          children: [
            Text('Patient ${patient.appUserId}', style: theme.textTheme.titleMedium),
            Text('Date of birth: ${_day(patient.dateOfBirth) ?? 'not given'}'),
            Text('Sex at birth: ${patient.sexAtBirth?.name ?? 'not given'}'),
            Text(state, style: theme.textTheme.titleSmall),
            if (calibration.validUntil case final until?) Text('Valid until ${_day(until)}'),
            Text('Readings: ${calibration.readings}'),
          ],
        ),
      ),
    );
  }

  static String? _day(DateTime? date) => date?.toIso8601String().substring(0, 10);
}
