import 'package:iselfie_sdk/iselfie_sdk.dart';
import 'package:material_ui/material_ui.dart';

import 'samples.dart';

enum ExampleStyle { system, light, dark, brand }

enum ExampleInstructions { defaultTips, customItems, customHtml }

/// Which SDK runs the test: the native one (the Flutter plugin) or the Web SDK in a WebView.
enum SdkMode { native, web }

/// What the example's options form edits; [toOptions] turns it into the SDK's options (and
/// WebTestConfig into the Web SDK's).
class ExampleSettings extends ChangeNotifier {
  SdkMode sdkMode = SdkMode.native;

  /// The Web SDK page's origin (web mode only), checked by the iSelfie API (CORS). It accepts
  /// localhost for any organization; any other domain must be in the organization's allowed
  /// domains (Developer Console), as for a client's own site.
  String webOrigin = 'https://localhost';

  CardioLanguage language = CardioLanguage.english;
  bool showLanguageSelector = true;
  ExampleStyle style = ExampleStyle.system;
  String fontFamily = '';

  bool instructionsHidden = false;
  ExampleInstructions instructions = ExampleInstructions.defaultTips;
  bool allowsDontShowAgain = false;

  // On by default in the example, to show the whole flow (the SDK's own defaults are off).
  bool displayResults = true;
  bool enableResultSharing = true;

  /// The Web SDK's result page (web mode). Off by default: in this WebView it opens without the
  /// test data and closes itself, so the app gets an empty result. The vitals come back to the
  /// app with it off.
  bool webDisplayResults = false;
  String? timeZoneId;

  bool disableAudio = false;
  bool disableMotionDetection = false;
  bool disableLightCheck = false;
  bool disableDistanceCheck = false;
  bool terminateTestIfConditionPersisted = true;
  int testTerminationTimeOutSeconds = 7;
  CardioProgressBarPosition progressBarPosition = CardioProgressBarPosition.top;
  bool enableMobileCameraSwap = false;

  void update(void Function(ExampleSettings settings) change) {
    change(this);
    notifyListeners();
  }

  CardioTestOptions toOptions() {
    final baseStyle = switch (style) {
      ExampleStyle.system => CardioStyle.system,
      ExampleStyle.light => CardioStyle.light,
      ExampleStyle.dark => CardioStyle.dark,
      ExampleStyle.brand => ExampleSamples.brandStyle,
    };
    final font = fontFamily.trim();
    return CardioTestOptions(
      language: language,
      style: font.isEmpty ? baseStyle : baseStyle.copyWith(fontFamily: font),
      showLanguageSelector: showLanguageSelector,
      instructionPage: CardioInstructionPage(
        hidden: instructionsHidden,
        content: switch (instructions) {
          ExampleInstructions.defaultTips => null,
          ExampleInstructions.customItems => ExampleSamples.itemInstructions,
          ExampleInstructions.customHtml => ExampleSamples.htmlInstructions,
        },
        allowsDontShowAgain: allowsDontShowAgain,
      ),
      displayResults: displayResults,
      timeZoneId: timeZoneId,
      enableResultSharing: enableResultSharing,
      disableAudio: disableAudio,
      disableMotionDetection: disableMotionDetection,
      disableLightCheck: disableLightCheck,
      disableDistanceCheck: disableDistanceCheck,
      terminateTestIfConditionPersisted: terminateTestIfConditionPersisted,
      testTerminationTimeOut: Duration(seconds: testTerminationTimeOutSeconds),
      progressBarPosition: progressBarPosition,
      enableMobileCameraSwap: enableMobileCameraSwap,
    );
  }
}
