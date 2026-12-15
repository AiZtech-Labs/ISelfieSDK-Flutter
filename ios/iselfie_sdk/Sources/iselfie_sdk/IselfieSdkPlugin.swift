import Flutter
import ISelfieSDK
import UIKit

/// Forwards the Dart API to the native iSelfie SDK. Holds no logic of its own.
public final class ISelfieSdkPlugin: NSObject, FlutterPlugin, ISelfieCardioHostApi {
  private let flutterApi: ISelfieCardioFlutterApi

  /// The test, calibration or appointment scan that's open (or starting), so a second start can't
  /// orphan its caller.
  private var openTest: AnyObject?

  init(flutterApi: ISelfieCardioFlutterApi) {
    self.flutterApi = flutterApi
  }

  public static func register(with registrar: FlutterPluginRegistrar) {
    let messenger = registrar.messenger()
    let plugin = ISelfieSdkPlugin(flutterApi: ISelfieCardioFlutterApi(binaryMessenger: messenger))
    ISelfieCardioHostApiSetup.setUp(binaryMessenger: messenger, api: plugin)
  }

  // MARK: - ISelfieCardioHostApi

  func initialize(request: InitializeRequest) async throws -> AvailabilityMessage {
    let environment: ISelfieCardio.Environment
    if let message = request.environment {
      guard let native = message.toNative() else {
        return AvailabilityMessage(
          isAvailable: false,
          error: CardioErrorMessage(
            code: nil,
            message: "Environment.custom must be an https URL (got \(message.customUrl ?? ""))"
          )
        )
      }
      environment = native
    } else {
      environment = .buildDefault
    }

    // The native completion always fires exactly once, on the main thread.
    return await withCheckedContinuation { continuation in
      ISelfieCardio.initialize(
        accessToken: request.accessToken,
        organizationId: request.organizationId,
        appUserId: request.appUserId,
        environment: environment,
        entitlementSource: request.entitlementSource.toNative()
      ) { availability in
        continuation.resume(returning: availability.toMessage())
      }
    }
  }

  func isInitialized() throws -> Bool {
    ISelfieCardio.isInitialized
  }

  func setLogLevel(level: LogLevelMessage) throws {
    ISelfieCardio.logLevel = level.toNative()
  }

  func startCardioTest(options: CardioTestOptionsMessage) async throws -> CardioTestOutcomeMessage {
    try await presentTest(options: options)
  }

  func isInstructionPageDismissedByUser() throws -> Bool {
    CardioInstructionPage.isDismissedByUser
  }

  func resetInstructionPageDontShowAgain() throws {
    CardioInstructionPage.resetDontShowAgain()
  }

  func patientStatus() async throws -> CardioPatientStatusOutcomeMessage {
    // The native completion always fires exactly once, on the main thread.
    await withCheckedContinuation { continuation in
      ISelfieCardio.patientStatus { result in
        switch result {
        case .success(let patient):
          continuation.resume(returning: CardioPatientStatusOutcomeMessage(patient: patient.toMessage()))
        case .failure(let error):
          continuation.resume(returning: CardioPatientStatusOutcomeMessage(error: error.toMessage()))
        }
      }
    }
  }

  func startCalibration(options: CardioTestOptionsMessage) async throws -> CardioCalibrationOutcomeMessage {
    try await presentCalibration(options: options)
  }

  func startAppointmentScan(options: CardioTestOptionsMessage) async throws -> CardioTestOutcomeMessage {
    try await presentAppointmentScan(options: options)
  }

  // MARK: - Helpers

  /// UIKit work, so on the main thread.
  @MainActor
  private func presentTest(options: CardioTestOptionsMessage) async throws -> CardioTestOutcomeMessage {
    guard openTest == nil else {
      throw PigeonError(code: "test-in-progress", message: "A cardio test is already open", details: nil)
    }
    guard let presenter = Self.topViewController() else {
      throw PigeonError(code: "no-view-controller", message: "No view controller to present the test from", details: nil)
    }

    let test = ISelfieCardioTestViewController(options: options.toNative())
    openTest = test
    defer { openTest = nil }

    // Exactly one of onCompleted / onFailed fires, on the main thread, when the test closes.
    return await withCheckedContinuation { continuation in
      test.onStatus = { [weak self] status in self?.send(status.toMessage()) }
      test.onCompleted = { result in
        continuation.resume(returning: CardioTestOutcomeMessage(result: result.toMessage()))
      }
      test.onFailed = { failure in
        continuation.resume(returning: CardioTestOutcomeMessage(failure: failure.toMessage()))
      }
      test.start(from: presenter)
    }
  }

  /// UIKit work, so on the main thread.
  @MainActor
  private func presentCalibration(options: CardioTestOptionsMessage) async throws -> CardioCalibrationOutcomeMessage {
    guard openTest == nil else {
      throw PigeonError(code: "test-in-progress", message: "A cardio test or calibration is already open", details: nil)
    }
    guard let presenter = Self.topViewController() else {
      throw PigeonError(code: "no-view-controller", message: "No view controller to present the calibration from", details: nil)
    }

    let calibration = ISelfieCardioCalibrationViewController(options: options.toNative())
    openTest = calibration
    defer { openTest = nil }

    // Exactly one of onCompleted / onFailed fires, on the main thread, when the flow closes.
    return await withCheckedContinuation { continuation in
      calibration.onTestStatus = { [weak self] status in self?.send(status.toMessage()) }
      calibration.onCompleted = { patient, test in
        continuation.resume(returning: CardioCalibrationOutcomeMessage(patient: patient.toMessage(), test: test?.toMessage()))
      }
      calibration.onFailed = { failure in
        continuation.resume(returning: CardioCalibrationOutcomeMessage(failure: failure.toMessage()))
      }
      calibration.start(from: presenter)
    }
  }

  /// UIKit work, so on the main thread.
  @MainActor
  private func presentAppointmentScan(options: CardioTestOptionsMessage) async throws -> CardioTestOutcomeMessage {
    guard openTest == nil else {
      throw PigeonError(code: "test-in-progress", message: "A cardio test or calibration is already open", details: nil)
    }
    guard let presenter = Self.topViewController() else {
      throw PigeonError(code: "no-view-controller", message: "No view controller to present the scan from", details: nil)
    }

    let scan = ISelfieCardioAppointmentScan(options: options.toNative())
    openTest = scan
    defer { openTest = nil }

    // Exactly one of onCompleted / onFailed fires, on the main thread, when the flow closes.
    return await withCheckedContinuation { continuation in
      scan.onStatus = { [weak self] status in self?.send(status.toMessage()) }
      scan.onCompleted = { result in
        continuation.resume(returning: CardioTestOutcomeMessage(result: result.toMessage()))
      }
      scan.onFailed = { failure in
        continuation.resume(returning: CardioTestOutcomeMessage(failure: failure.toMessage()))
      }
      scan.start(from: presenter)
    }
  }

  @MainActor
  private func send(_ status: CardioTestStatusMessage) {
    // A status the Dart side can't take (engine going away) is dropped: it's informational.
    Task { try? await flutterApi.onTestStatus(status: status) }
  }

  /// The view controller on top of the app's foreground window — the Flutter view, or whatever
  /// the app presented over it.
  @MainActor
  private static func topViewController() -> UIViewController? {
    let windows = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .filter { $0.activationState == .foregroundActive }
      .flatMap(\.windows)
    var top = (windows.first(where: \.isKeyWindow) ?? windows.first)?.rootViewController
    while let presented = top?.presentedViewController, !presented.isBeingDismissed {
      top = presented
    }
    return top
  }
}
