import 'dart:ui' show Color;

import 'package:iselfie_sdk/iselfie_sdk.dart';

import '../auth/credentials.dart';
import '../cardio_test/samples.dart';
import '../cardio_test/test_settings.dart';

/// The Web SDK entry the page calls: startCardioTest, startCalibration or startAppointmentScan.
enum WebTestFlow { test, calibration, appointment }

/// What the web page hands to the Web SDK (`@aiztechlabs/cardio-sdk`): the credentials and the
/// example's options, translated to the Web SDK's names. See assets/web/cardio_web_test.html.
abstract final class WebTestConfig {
  static Map<String, Object?> build({
    required ExampleCredentials credentials,
    required String accessToken,
    required String appUserId,
    required ExampleSettings settings,
    required bool deviceIsDark,
    WebTestFlow flow = WebTestFlow.test,
  }) {
    final isDark = switch (settings.style) {
      ExampleStyle.system || ExampleStyle.brand => deviceIsDark,
      ExampleStyle.light => false,
      ExampleStyle.dark => true,
    };
    return {
      'flow': flow.name,
      'accessToken': accessToken,
      'organizationId': credentials.organizationId,
      'appUserId': appUserId,
      // The Web SDK picks its backend from this: 'dev' or anything else for production.
      'environment': credentials.isProduction ? 'production' : 'dev',
      'options': options(settings, isDark: isDark),
      'styles': styles(settings, isDark: isDark),
    };
  }

  /// The Web SDK's `options`. Its defaults differ from the native SDK's for some (e.g.
  /// terminateTestIfConditionPersisted, progressBarPosition), so every value is sent explicitly.
  static Map<String, Object?> options(ExampleSettings settings, {required bool isDark}) => {
    'language': settings.language.code,
    'showLanguageSelector': settings.showLanguageSelector,
    'isDarkMode': isDark,
    'instructionPage': {
      'hidden': settings.instructionsHidden,
      'instructionContent': switch (settings.instructions) {
        ExampleInstructions.defaultTips => null,
        ExampleInstructions.customItems => instructionsToWebJson(ExampleSamples.itemInstructions),
        ExampleInstructions.customHtml => instructionsToWebJson(ExampleSamples.htmlInstructions),
      },
    },
    'displayResults': settings.webDisplayResults,
    // The web shares a PDF where the native SDK shares an image.
    'enablePDFSharing': settings.enableResultSharing,
    // Null: the page fills in the device's time zone.
    'timezone': settings.timeZoneId,
    'disableAudio': settings.disableAudio,
    'disableMotionDetection': settings.disableMotionDetection,
    'disableLightCheck': settings.disableLightCheck,
    'disableDistanceCheck': settings.disableDistanceCheck,
    'terminateTestIfConditionPersisted': settings.terminateTestIfConditionPersisted,
    'testTerminationTimeOut': settings.testTerminationTimeOutSeconds,
    'progressBarPosition': settings.progressBarPosition.name,
    'enableMobileCameraSwap': settings.enableMobileCameraSwap,
  };

  /// The Web SDK's `styles`. Empty for the built-in looks (isDarkMode picks them); the brand
  /// colors of the palette for the current light/dark mode otherwise.
  static Map<String, String> styles(ExampleSettings settings, {required bool isDark}) {
    final font = settings.fontFamily.trim();
    final fontStyle = <String, String>{if (font.isNotEmpty) 'fontFace': font};
    if (settings.style != ExampleStyle.brand) return fontStyle;

    final style = ExampleSamples.brandStyle;
    final palette = isDark ? (style.darkPalette ?? style.palette) : style.palette;
    final backgrounds = palette.pageBackgroundColors.map(cssColor).toList();
    return {
      'pageBackgroundColor': backgrounds.length == 1
          ? backgrounds.first
          : 'linear-gradient(180deg, ${backgrounds.join(', ')})',
      'cardBackgroundColor': cssColor(palette.cardBackgroundColor),
      'cardHeaderBackgroundColor': cssColor(palette.cardHeaderBackgroundColor),
      'primaryTextColor': cssColor(palette.primaryTextColor),
      'secondaryTextColor': cssColor(palette.secondaryTextColor),
      'buttonColor': cssColor(palette.buttonColor),
      'buttonTextColor': cssColor(palette.buttonTextColor),
      'iconColor': cssColor(palette.iconColor),
      ...fontStyle,
    };
  }

  /// `#RRGGBBAA`, which every browser engine the WebView uses understands.
  static String cssColor(Color color) {
    final argb = color.toARGB32();
    String hex(int value) => value.toRadixString(16).padLeft(2, '0').toUpperCase();
    return '#${hex((argb >> 16) & 0xFF)}${hex((argb >> 8) & 0xFF)}${hex(argb & 0xFF)}'
        '${hex((argb >> 24) & 0xFF)}';
  }

  /// The plugin's instruction content in the Web SDK's JSON shape (the reverse of
  /// `CardioInstructionContent.fromWebJson`).
  static Map<String, Object?> instructionsToWebJson(CardioInstructionContent content) {
    final isHtml = content.translations.any((t) => t.body is CardioInstructionHtml);
    return {
      'type': isHtml ? 'html' : 'text',
      'instructions': [
        for (final translation in content.translations)
          {
            'lang': translation.language.code,
            'direction': translation.isRightToLeft ? 'rtl' : 'ltr',
            'header': translation.header,
            'content': switch (translation.body) {
              CardioInstructionHtml(:final html) => html,
              CardioInstructionItems(:final items) => [
                for (final item in items)
                  {
                    'icon': item.iconUrl?.toString() ?? '',
                    'title': item.title,
                    'subtitle': item.subtitle ?? '',
                  },
              ],
            },
          },
      ],
    };
  }
}
