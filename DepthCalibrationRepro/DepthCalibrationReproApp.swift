//
//  DepthCalibrationReproApp.swift
//  DepthCalibrationRepro
//
//  Minimal reproduction for: AVCapturePhoto.cameraCalibrationData is nil for the
//  Ultra Wide constituent photo when depth data delivery is enabled (iOS 27 regression).
//

import SwiftUI

@main
struct DepthCalibrationReproApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
