# DepthCalibrationRepro

Minimal reproduction project for an iOS 27 regression in AVFoundation:

> When `AVCapturePhotoOutput.isDepthDataDeliveryEnabled` is `true`, the **Ultra Wide**
> constituent photo delivered by the Dual Wide virtual camera has a **nil**
> `AVCapturePhoto.cameraCalibrationData`, even though
> `AVCapturePhotoSettings.isCameraCalibrationDataDeliveryEnabled` is `true`.
> The Wide Angle constituent photo is not affected.
> The same code delivers calibration data for both photos on iOS 26.

## Requirements

- An iPhone with a back Dual Wide camera (Wide + Ultra Wide), e.g. iPhone 17 Pro.
- iOS 27 to observe the bug. iOS 26 to observe the correct behavior.
- Xcode 26.3 or later.

## How to run

1. Open `DepthCalibrationRepro.xcodeproj`, set your development team, and run on a device.
2. Grant camera permission.

## Steps to reproduce

1. Leave the **Depth Data Delivery** switch **OFF** and tap the shutter button.
   - The result sheet shows two constituent photos (Wide Angle + Ultra Wide),
     both with a green "Calibration OK" badge and their full calibration data.
2. Turn the **Depth Data Delivery** switch **ON** and tap the shutter button again.
   - **Expected:** both photos still carry calibration data.
   - **Actual (iOS 27):** the Ultra Wide photo shows a red "Calibration NIL" badge —
     its `cameraCalibrationData` is nil. The Wide Angle photo is fine.

The same information is also printed to the Xcode console on every capture:

```
photo #1 from AVCaptureDeviceTypeBuiltInWideAngleCamera: cameraCalibrationData = delivered
photo #2 from AVCaptureDeviceTypeBuiltInUltraWideCamera: cameraCalibrationData = NIL
```

## Capture configuration used

- `AVCaptureDevice.default(.builtInDualWideCamera, for: .video, position: .back)`
- `AVCaptureSession.sessionPreset = .photo` (highest-quality photo format)
- `device.isGeometricDistortionCorrectionEnabled = false`
  (required for camera calibration data delivery)
- `AVCapturePhotoOutput`:
  - `isVirtualDeviceConstituentPhotoDeliveryEnabled = true`
  - `maxPhotoDimensions` = largest supported dimensions of the active format
  - `maxPhotoQualityPrioritization = .quality`
- Per capture (`AVCapturePhotoSettings`):
  - `virtualDeviceConstituentPhotoDeliveryEnabledDevices = device.constituentDevices`
  - `isCameraCalibrationDataDeliveryEnabled = true`
  - `isDepthDataDeliveryEnabled` = the state of the switch (the only variable)
  - `embedsDepthDataInPhoto = false`

All relevant code lives in `DepthCalibrationRepro/CameraManager.swift`.
