import 'package:flutter/services.dart';
import 'package:iselfie_sdk/iselfie_sdk.dart';
import 'package:material_ui/material_ui.dart';

import '../account/account_api.dart';
import '../account/account_card.dart';
import '../account/account_summary.dart';
import '../auth/credentials.dart';
import '../auth/token_minter.dart';
import '../calibration/patient_card.dart';
import '../web_test/web_test_config.dart';
import '../web_test/web_test_outcome.dart';
import '../web_test/web_test_page.dart';
import 'options_form.dart';
import 'result_card.dart';
import 'sdk_mode_selector.dart';
import 'test_settings.dart';

/// Stored with each test and sent in the webhook, by both SDKs; also the patient the BP
/// calibration belongs to. "New patient" switches to another one for this run.
const _defaultAppUserId = 'flutter-example-user';

/// Initializes the SDK with the signed-in organization, then shows every option of the test and
/// starts it with the native SDK or with the Web SDK in a WebView.
class CardioTestPage extends StatefulWidget {
  const CardioTestPage({super.key, required this.credentials, required this.onSignOut});

  final ExampleCredentials credentials;
  final Future<void> Function() onSignOut;

  @override
  State<CardioTestPage> createState() => _CardioTestPageState();
}

class _CardioTestPageState extends State<CardioTestPage> {
  final _settings = ExampleSettings();
  bool _isBusy = true;
  bool _isInitialized = false;

  /// Bumped after each test, so the form re-reads what the test may have changed on the device
  /// (e.g. "Don't show this again").
  int _testsRun = 0;
  CardioResult? _result;
  String _status = 'Starting…';

  /// The User ID field: the appUserId of the next initialize (each action initializes again).
  final _userId = TextEditingController(text: _defaultAppUserId);
  String get _appUserId => _userId.text.trim().isEmpty ? _defaultAppUserId : _userId.text.trim();

  /// The patient as the last calibration or status check returned it.
  CardioPatientStatus? _patient;

  AccountSummary? _account;
  bool _isLoadingAccount = true;
  bool _accountRefreshFailed = false;

  @override
  void initState() {
    super.initState();
    // The SDK selector changes the button and the form.
    _settings.addListener(_onSettingsChanged);
    // Signed in: initialize right away, after the first frame (setState isn't allowed in initState).
    WidgetsBinding.instance.addPostFrameCallback((_) => _initialize());
  }

  @override
  void dispose() {
    _settings
      ..removeListener(_onSettingsChanged)
      ..dispose();
    _userId.dispose();
    super.dispose();
  }

  void _onSettingsChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _confirmSignOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text(
          'The organization ID and API key are removed from this device. You can sign in with '
          'other credentials.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (confirmed == true) await widget.onSignOut();
  }

  /// Runs before every test too: a token lasts 60 min and an expired one can't be renewed.
  Future<bool> _initialize() async {
    _setBusy('Minting an access token…');
    _isInitialized = false;

    final credentials = widget.credentials;
    final environment = credentials.environment;
    final token = await ExampleTokenMinter.mint(
      environment: environment,
      organizationId: credentials.organizationId,
      apiKey: credentials.apiKey,
    );
    if (token == null) {
      _showAccount(null);
      _finish(
        'Could not mint an access token — check your connection, or sign out and check the credentials',
      );
      return false;
    }

    _loadAccount(token);
    _setBusy('Initializing the SDK…');
    try {
      final availability = await ISelfieCardio.initialize(
        accessToken: token,
        organizationId: credentials.organizationId,
        appUserId: _appUserId,
        environment: environment,
      );
      _isInitialized = availability.isAvailable;
      _finish(
        availability.isAvailable
            ? 'Available — the SDK is ready to start a test'
            : 'Unavailable: ${availability.error}',
      );
    } on PlatformException catch (error) {
      _finish('Native error: ${error.code} ${error.message}');
    }
    return _isInitialized;
  }

  bool get _isWeb => _settings.sdkMode == SdkMode.web;

  Future<void> _startTest() => switch (_settings.sdkMode) {
    SdkMode.native => _startNativeTest(),
    SdkMode.web => _startWebTest(),
  };

  Future<void> _startNativeTest() async {
    if (!await _initialize()) return;
    _setBusy('Opening the test…');
    _result = null;
    try {
      final outcome = await ISelfieCardio.startCardioTest(
        options: _settings.toOptions(),
        onStatus: (status) => _setBusy('Test: ${status.step.webName}'),
      );
      _testsRun++;
      _refreshAccount(); // a completed test counts against the plan
      switch (outcome) {
        case CardioTestCompleted(:final result):
          _result = result;
          _finish('Completed');
        case CardioTestFailed(:final failure):
          _finish(_describe(failure));
      }
    } on PlatformException catch (error) {
      _finish('Native error: ${error.code} ${error.message}');
    }
  }

  /// The SDK's BP calibration: date of birth and sex (only while missing), the cuff reading, the
  /// scan, then its "Calibration Complete!" — where Start test runs the test right away.
  Future<void> _startCalibration() async {
    if (!await _initialize()) return;
    _setBusy('Opening the calibration…');
    _result = null;
    try {
      final outcome = await ISelfieCardio.startCalibration(
        options: _settings.toOptions(),
        onTestStatus: (status) => _setBusy('Test: ${status.step.webName}'),
      );
      switch (outcome) {
        case CardioCalibrationCompleted(:final patient, :final test):
          _patient = patient;
          switch (test) {
            case null:
              _finish('Calibrated (closed without a test)');
            case CardioTestCompleted(:final result):
              _testsRun++;
              _refreshAccount(); // the test counts against the plan; the calibration doesn't
              _result = result;
              _finish('Calibrated, then test completed');
            case CardioTestFailed(:final failure):
              _testsRun++;
              _finish('Calibrated; test: ${_describe(failure)}');
          }
        case CardioCalibrationFailed(:final failure):
          _finish('Calibration: ${_describe(failure)}');
      }
    } on PlatformException catch (error) {
      _finish('Native error: ${error.code} ${error.message}');
    }
  }

  /// TeleHealth appointment: the SDK reads the patient's status and asks what it needs.
  Future<void> _startAppointmentScan() async {
    if (!await _initialize()) return;
    _setBusy('Opening the appointment scan…');
    _result = null;
    try {
      final outcome = await ISelfieCardio.startAppointmentScan(
        options: _settings.toOptions(),
        onStatus: (status) => _setBusy('Scan: ${status.step.webName}'),
      );
      _testsRun++;
      _refreshAccount();
      switch (outcome) {
        case CardioTestCompleted(:final result):
          _result = result;
          _finish('Appointment scan completed');
        case CardioTestFailed(:final failure):
          _finish('Appointment scan: ${_describe(failure)}');
      }
    } on PlatformException catch (error) {
      _finish('Native error: ${error.code} ${error.message}');
    }
  }

  /// What an app checks before offering the calibration (the SDK never blocks it).
  Future<void> _checkPatient() async {
    if (!await _initialize()) return;
    _setBusy('Reading the patient…');
    try {
      _patient = await ISelfieCardio.patientStatus();
      _finish('Patient status loaded');
    } on CardioError catch (error) {
      _finish('Patient status: $error');
    } on PlatformException catch (error) {
      _finish('Native error: ${error.code} ${error.message}');
    }
  }

  /// Another appUserId, to see date of birth and sex asked again (the SDK is initialized again).
  Future<void> _newPatient() async {
    setState(() {
      _userId.text = 'flutter-example-${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}';
      _patient = null;
      _result = null;
    });
    await _initialize();
  }

  /// A User ID typed by hand: the patient shown belonged to the previous one.
  void _onUserIdChanged(String _) {
    if (_patient != null && _patient!.appUserId != _appUserId) setState(() => _patient = null);
  }

  /// The same flows through the Web SDK, in a WebView (lib/web_test/), with a fresh token: the
  /// Web SDK verifies it itself.
  Future<void> _startWebTest([WebTestFlow flow = WebTestFlow.test]) async {
    final name = switch (flow) {
      WebTestFlow.test => 'test',
      WebTestFlow.calibration => 'calibration',
      WebTestFlow.appointment => 'appointment scan',
    };
    _setBusy('Minting an access token…');
    _result = null;
    final credentials = widget.credentials;
    final token = await ExampleTokenMinter.mint(
      environment: credentials.environment,
      organizationId: credentials.organizationId,
      apiKey: credentials.apiKey,
    );
    if (!mounted) return;
    if (token == null) {
      _finish('Could not mint an access token — check your connection');
      return;
    }

    _setBusy('Web SDK $name open…');
    final outcome = await WebTestPage.open(
      context,
      origin: _settings.webOrigin.isEmpty ? 'https://localhost' : _settings.webOrigin,
      config: WebTestConfig.build(
        credentials: credentials,
        accessToken: token,
        appUserId: _appUserId,
        settings: _settings,
        deviceIsDark: MediaQuery.platformBrightnessOf(context) == Brightness.dark,
        flow: flow,
      ),
    );
    _testsRun++;
    _refreshAccount(); // a completed test counts against the plan
    switch (outcome) {
      case WebTestCompleted(:final result, :final patient):
        _result = result;
        _patient = patient ?? _patient;
        _finish(
          flow == WebTestFlow.calibration
              ? 'Calibrated, then test completed (Web SDK)'
              : 'Web SDK $name completed',
        );
      case WebTestCalibrated(:final patient):
        _patient = patient;
        _finish('Calibrated (closed without a test) (Web SDK)');
      case WebTestCancelled():
        _finish('The user closed the web $name');
      case WebTestFailed():
        _finish('Web SDK $name: $outcome');
    }
  }

  /// Organization name and plan, read in the background so the test screen isn't held up.
  Future<void> _loadAccount(String accessToken) async {
    final summary = await AccountApi.load(
      environment: widget.credentials.environment,
      organizationId: widget.credentials.organizationId,
      accessToken: accessToken,
    );
    _showAccount(summary);
  }

  /// With a fresh token: the one from initialize may have expired since.
  Future<void> _refreshAccount() async {
    if (mounted) setState(() => _isLoadingAccount = true);
    final credentials = widget.credentials;
    final token = await ExampleTokenMinter.mint(
      environment: credentials.environment,
      organizationId: credentials.organizationId,
      apiKey: credentials.apiKey,
    );
    if (token == null) {
      _showAccount(null); // keeps what is shown, flagged as out of date
      return;
    }
    await _loadAccount(token);
  }

  void _showAccount(AccountSummary? summary) {
    if (!mounted) return;
    debugPrint(
      summary == null
          ? '[example] plan refresh failed'
          : '[example] plan: ${summary.used}/${summary.limit} used, ${summary.remaining} left',
    );
    setState(() {
      _accountRefreshFailed = summary == null && _account != null;
      _account = summary ?? _account;
      _isLoadingAccount = false;
    });
  }

  String _describe(CardioScanFailure failure) => switch (failure) {
    UnavailableFailure(:final error) => 'Unavailable (nothing was shown): $error',
    ResultErrorFailure(:final error) => 'No result: $error',
    TooManyInvalidFramesFailure() => 'The face was not usable for too long',
    InterruptedFailure() => 'The camera was interrupted',
    CameraPermissionDeniedFailure() => 'Camera permission denied — turn it on in Settings',
    CancelledFailure() => 'The user closed the test',
  };

  void _setBusy(String status) {
    if (!mounted) return;
    setState(() {
      _isBusy = true;
      _status = status;
    });
  }

  void _finish(String status) {
    if (!mounted) return;
    setState(() {
      _isBusy = false;
      _status = status;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('iSelfie SDK Flutter example'),
        actions: [
          IconButton(
            tooltip: 'Sign out',
            icon: const Icon(Icons.logout),
            onPressed: _isBusy ? null : _confirmSignOut,
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.all(24),
          children: [
            AccountCard(
              credentials: widget.credentials,
              summary: _account,
              isLoading: _isLoadingAccount,
              refreshFailed: _accountRefreshFailed,
              onRetry: _refreshAccount,
            ),
            const SizedBox(height: 24),
            if (_isInitialized) ...[
              SdkModeSelector(
                mode: _settings.sdkMode,
                enabled: !_isBusy,
                onChanged: (mode) => _settings.update((s) => s.sdkMode = mode),
              ),
              const SizedBox(height: 16),
            ],
            Text(_status, style: Theme.of(context).textTheme.titleMedium),
            if (_result case final result?) ...[
              const SizedBox(height: 16),
              ResultCard(result: result),
            ],
            const SizedBox(height: 16),
            if (!_isInitialized)
              _primaryButton()
            else ...[
              _calibrationAndScreening(),
              const SizedBox(height: 16),
              _section(
                title: 'Standard test',
                description: 'The regular cardio test: vitals only, no calibration or BP screening.',
                children: [_primaryButton()],
              ),
              OptionsForm(key: ValueKey(_testsRun), settings: _settings, enabled: !_isBusy),
            ],
          ],
        ),
      ),
    );
  }

  /// BP calibration and the TeleHealth appointment scan, for the User ID entered, with the SDK
  /// picked above. Check status always reads through the native SDK (same backend).
  Widget _calibrationAndScreening() => _section(
    title: 'Calibration and screening flow',
    description:
        'BP calibration with a cuff, and the TeleHealth appointment scan. Both are saved per '
        'User ID: type one, or use New patient to start from scratch. The same patient works '
        'in both SDKs.',
    children: [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Expanded(
            child: TextField(
              controller: _userId,
              enabled: !_isBusy,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'User ID',
                hintText: _defaultAppUserId,
                border: OutlineInputBorder(),
                isDense: true,
              ),
              onChanged: _onUserIdChanged,
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: TextButton.icon(
              onPressed: _isBusy ? null : _newPatient,
              icon: const Icon(Icons.person_add_alt),
              label: const Text('New patient'),
            ),
          ),
        ],
      ),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          FilledButton(
            onPressed: _isBusy
                ? null
                : () => _isWeb ? _startWebTest(WebTestFlow.calibration) : _startCalibration(),
            child: const Text('Calibrate'),
          ),
          FilledButton(
            onPressed: _isBusy
                ? null
                : () => _isWeb ? _startWebTest(WebTestFlow.appointment) : _startAppointmentScan(),
            child: const Text('Appointment scan'),
          ),
          OutlinedButton(
            onPressed: _isBusy ? null : _checkPatient,
            child: const Text('Check status'),
          ),
        ],
      ),
      if (_patient case final patient?) PatientCard(patient: patient),
    ],
  );

  /// A bordered group with a title and a line on what it does.
  Widget _section({
    required String title,
    required String description,
    required List<Widget> children,
  }) {
    final theme = Theme.of(context);
    return Card.outlined(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 4,
              children: [
                Text(title, style: theme.textTheme.titleMedium),
                Text(description, style: theme.textTheme.bodySmall),
              ],
            ),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _primaryButton() {
    final VoidCallback? onPressed;
    final String label;
    if (_isInitialized) {
      onPressed = _startTest;
      label = _settings.sdkMode == SdkMode.web ? 'Start web test' : 'Start test';
    } else {
      onPressed = _initialize;
      label = 'Try again';
    }
    return FilledButton(
      onPressed: _isBusy ? null : onPressed,
      child: _isBusy
          ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
          : Text(label),
    );
  }
}
