import 'package:material_ui/material_ui.dart';

import 'test_settings.dart';

/// Native SDK (the Flutter plugin) or Web SDK (in a WebView): which one the next test uses.
class SdkModeSelector extends StatelessWidget {
  const SdkModeSelector({
    super.key,
    required this.mode,
    required this.enabled,
    required this.onChanged,
  });

  final SdkMode mode;
  final bool enabled;
  final ValueChanged<SdkMode> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: SegmentedButton<SdkMode>(
        segments: const [
          ButtonSegment(
            value: SdkMode.native,
            icon: Icon(Icons.phone_iphone),
            label: Text('Native SDK'),
          ),
          ButtonSegment(value: SdkMode.web, icon: Icon(Icons.public), label: Text('Web SDK')),
        ],
        selected: {mode},
        onSelectionChanged: enabled ? (selection) => onChanged(selection.first) : null,
      ),
    );
  }
}
