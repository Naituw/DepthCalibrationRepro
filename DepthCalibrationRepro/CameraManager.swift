//
//  CameraManager.swift
//  DepthCalibrationRepro
//
//  Sets up an AVCaptureSession with the back Dual Wide virtual camera and an
//  AVCapturePhotoOutput configured for virtual device constituent photo delivery
//  with camera calibration data delivery.
//
//  The only variable in this reproduction is `photoOutput.isDepthDataDeliveryEnabled`
//  (mirrored into `AVCapturePhotoSettings.isDepthDataDeliveryEnabled`):
//    - OFF: both constituent photos carry cameraCalibrationData (expected).
//    - ON:  on iOS 27, the Ultra Wide constituent photo's cameraCalibrationData is nil (bug).
//           On iOS 26 the same code delivers calibration data for both photos.
//

import AVFoundation
import UIKit

// MARK: - Result models

struct ConstituentPhotoResult: Identifiable {
    let id = UUID()
    let photoIndex: Int                       // AVCapturePhoto.photoCount (1-based)
    let sourceDeviceType: AVCaptureDevice.DeviceType?
    let image: UIImage?
    let calibrationData: AVCameraCalibrationData?
    let hasDepthData: Bool

    var sourceDeviceDisplayName: String {
        switch sourceDeviceType {
        case .some(.builtInWideAngleCamera): return "Wide Angle"
        case .some(.builtInUltraWideCamera): return "Ultra Wide"
        case .some(.builtInTelephotoCamera): return "Telephoto"
        case .some(let other): return other.rawValue
        case .none: return "Unknown Device"
        }
    }
}

struct CaptureResult: Identifiable {
    let id = UUID()
    let depthDataDeliveryWasEnabled: Bool
    let photos: [ConstituentPhotoResult]
    let error: String?
}

// MARK: - Camera manager

final class CameraManager: NSObject, ObservableObject {
    let session = AVCaptureSession()

    @Published var depthDataDeliveryEnabled = false {
        didSet { applyDepthDataDeliverySetting() }
    }
    @Published private(set) var depthDataDeliverySupported = false
    @Published private(set) var calibrationDataDeliverySupported = false
    @Published private(set) var setupErrorMessage: String?
    @Published private(set) var isCapturing = false
    @Published var latestResult: CaptureResult?

    private let sessionQueue = DispatchQueue(label: "camera.session.queue")
    private let photoOutput = AVCapturePhotoOutput()
    private var videoDevice: AVCaptureDevice?
    private var inFlightDelegates: [Int64: PhotoCaptureDelegate] = [:]

    // MARK: Setup

    func start() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            sessionQueue.async { self.configureSession() }
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                if granted {
                    self.sessionQueue.async { self.configureSession() }
                } else {
                    self.publishSetupError("Camera access was denied.")
                }
            }
        default:
            publishSetupError("Camera access was denied. Enable it in Settings.")
        }
    }

    private func configureSession() {
        guard let device = AVCaptureDevice.default(.builtInDualWideCamera, for: .video, position: .back) else {
            publishSetupError("This device has no back Dual Wide camera. Run on an iPhone with Wide + Ultra Wide cameras.")
            return
        }
        videoDevice = device

        session.beginConfiguration()
        session.sessionPreset = .photo

        do {
            let input = try AVCaptureDeviceInput(device: device)
            guard session.canAddInput(input) else {
                session.commitConfiguration()
                publishSetupError("Can't add camera input to the session.")
                return
            }
            session.addInput(input)
        } catch {
            session.commitConfiguration()
            publishSetupError("Failed to create camera input: \(error.localizedDescription)")
            return
        }

        // Camera calibration data delivery is only supported when geometric
        // distortion correction is disabled on the device.
        do {
            try device.lockForConfiguration()
            if device.isGeometricDistortionCorrectionSupported {
                device.isGeometricDistortionCorrectionEnabled = false
            }
            device.unlockForConfiguration()
        } catch {
            session.commitConfiguration()
            publishSetupError("Failed to lock camera for configuration: \(error.localizedDescription)")
            return
        }

        guard session.canAddOutput(photoOutput) else {
            session.commitConfiguration()
            publishSetupError("Can't add photo output to the session.")
            return
        }
        session.addOutput(photoOutput)

        photoOutput.maxPhotoQualityPrioritization = .quality
        photoOutput.isContentAwareDistortionCorrectionEnabled = false
        if photoOutput.isVirtualDeviceConstituentPhotoDeliverySupported {
            photoOutput.isVirtualDeviceConstituentPhotoDeliveryEnabled = true
        }
        if let largestDimensions = device.activeFormat.supportedMaxPhotoDimensions.max(by: {
            $0.width * $0.height < $1.width * $1.height
        }) {
            photoOutput.maxPhotoDimensions = largestDimensions
        }

        session.commitConfiguration()
        session.startRunning()

        DispatchQueue.main.async {
            self.depthDataDeliverySupported = self.photoOutput.isDepthDataDeliverySupported
            self.calibrationDataDeliverySupported = self.photoOutput.isCameraCalibrationDataDeliverySupported
        }
    }

    private func publishSetupError(_ message: String) {
        DispatchQueue.main.async { self.setupErrorMessage = message }
    }

    // MARK: Depth toggle

    private func applyDepthDataDeliverySetting() {
        let enabled = depthDataDeliveryEnabled
        sessionQueue.async {
            self.session.beginConfiguration()
            self.photoOutput.isDepthDataDeliveryEnabled = enabled && self.photoOutput.isDepthDataDeliverySupported
            self.session.commitConfiguration()
        }
    }

    // MARK: Capture

    func capturePhoto() {
        DispatchQueue.main.async { self.isCapturing = true }

        sessionQueue.async {
            guard let device = self.videoDevice else { return }

            var format: [String: Any] = [:]
            if self.photoOutput.availablePhotoCodecTypes.contains(.hevc) {
                format[AVVideoCodecKey] = AVVideoCodecType.hevc
            }
            let settings = AVCapturePhotoSettings(format: format)

            // Request one photo per constituent camera (Wide + Ultra Wide),
            // each with its camera calibration data. Calibration data delivery
            // requires constituent photo delivery and geometric distortion
            // correction disabled on the device (done during setup).
            settings.virtualDeviceConstituentPhotoDeliveryEnabledDevices = device.constituentDevices
            settings.isCameraCalibrationDataDeliveryEnabled = self.photoOutput.isCameraCalibrationDataDeliverySupported

            // The variable under test.
            settings.isDepthDataDeliveryEnabled = self.photoOutput.isDepthDataDeliveryEnabled
            settings.embedsDepthDataInPhoto = false

            settings.maxPhotoDimensions = self.photoOutput.maxPhotoDimensions
            settings.photoQualityPrioritization = self.photoOutput.maxPhotoQualityPrioritization

            if let connection = self.photoOutput.connection(with: .video),
               connection.isVideoRotationAngleSupported(90) {
                connection.videoRotationAngle = 90 // portrait
            }

            let uniqueID = settings.uniqueID
            let depthWasEnabled = self.photoOutput.isDepthDataDeliveryEnabled
            let delegate = PhotoCaptureDelegate(depthDataDeliveryWasEnabled: depthWasEnabled) { result in
                DispatchQueue.main.async {
                    self.isCapturing = false
                    self.latestResult = result
                }
                self.sessionQueue.async {
                    self.inFlightDelegates[uniqueID] = nil
                }
            }
            self.inFlightDelegates[uniqueID] = delegate

            self.photoOutput.capturePhoto(with: settings, delegate: delegate)
        }
    }
}

// MARK: - Capture delegate

private final class PhotoCaptureDelegate: NSObject, AVCapturePhotoCaptureDelegate {
    private let depthDataDeliveryWasEnabled: Bool
    private let completion: (CaptureResult) -> Void
    private var photos: [AVCapturePhoto] = []

    init(depthDataDeliveryWasEnabled: Bool, completion: @escaping (CaptureResult) -> Void) {
        self.depthDataDeliveryWasEnabled = depthDataDeliveryWasEnabled
        self.completion = completion
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        if let error {
            print("didFinishProcessingPhoto error: \(error)")
        } else {
            photos.append(photo)

            let deviceType = photo.sourceDeviceType?.rawValue ?? "unknown"
            let calibration = photo.cameraCalibrationData == nil ? "NIL" : "delivered"
            print("photo #\(photo.photoCount) from \(deviceType): cameraCalibrationData = \(calibration)")
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings, error: Error?) {
        let results = photos
            .sorted { $0.photoCount < $1.photoCount }
            .map { photo in
                ConstituentPhotoResult(
                    photoIndex: photo.photoCount,
                    sourceDeviceType: photo.sourceDeviceType,
                    image: Self.displayImage(from: photo),
                    calibrationData: photo.cameraCalibrationData,
                    hasDepthData: photo.depthData != nil
                )
            }
        completion(CaptureResult(
            depthDataDeliveryWasEnabled: depthDataDeliveryWasEnabled,
            photos: results,
            error: error.map { String(describing: $0) }
        ))
    }

    private static func displayImage(from photo: AVCapturePhoto) -> UIImage? {
        guard let cgImage = photo.previewCGImageRepresentation() ?? photo.cgImageRepresentation() else {
            return nil
        }
        var orientation = UIImage.Orientation.up
        if let rawOrientation = photo.metadata[kCGImagePropertyOrientation as String] as? UInt32,
           let cgOrientation = CGImagePropertyOrientation(rawValue: rawOrientation) {
            orientation = UIImage.Orientation(cgOrientation)
        }
        return UIImage(cgImage: cgImage, scale: 1, orientation: orientation)
    }
}

private extension UIImage.Orientation {
    init(_ cgOrientation: CGImagePropertyOrientation) {
        switch cgOrientation {
        case .up: self = .up
        case .upMirrored: self = .upMirrored
        case .down: self = .down
        case .downMirrored: self = .downMirrored
        case .left: self = .left
        case .leftMirrored: self = .leftMirrored
        case .right: self = .right
        case .rightMirrored: self = .rightMirrored
        }
    }
}
