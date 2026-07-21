//
//  ContentView.swift
//  DepthCalibrationRepro
//
//  Live preview with a "Depth Data Delivery" switch and a shutter button.
//  After each capture, a result sheet lists both constituent photos and
//  their camera calibration data.
//

import SwiftUI
import AVFoundation

struct ContentView: View {
    @StateObject private var camera = CameraManager()

    var body: some View {
        ZStack {
            CameraPreviewView(session: camera.session)
                .ignoresSafeArea()

            VStack {
                Spacer()
                controls
            }

            if let message = camera.setupErrorMessage {
                Text(message)
                    .foregroundStyle(.white)
                    .padding()
                    .background(.red.opacity(0.8), in: RoundedRectangle(cornerRadius: 12))
                    .padding()
            }
        }
        .onAppear { camera.start() }
        .sheet(item: $camera.latestResult) { result in
            ResultView(result: result)
        }
        .preferredColorScheme(.dark)
    }

    private var controls: some View {
        VStack(spacing: 16) {
            Toggle(isOn: $camera.depthDataDeliveryEnabled) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Depth Data Delivery")
                        .font(.headline)
                    Text("depth delivery \(camera.depthDataDeliverySupported ? "supported" : "NOT supported") · "
                         + "calibration delivery \(camera.calibrationDataDeliverySupported ? "supported" : "NOT supported")")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .disabled(!camera.depthDataDeliverySupported)
            .padding(.horizontal)

            Button(action: camera.capturePhoto) {
                ZStack {
                    Circle()
                        .strokeBorder(.white, lineWidth: 4)
                        .frame(width: 72, height: 72)
                    Circle()
                        .fill(.white)
                        .frame(width: 58, height: 58)
                }
            }
            .disabled(camera.isCapturing || camera.setupErrorMessage != nil)
            .opacity(camera.isCapturing ? 0.4 : 1)
        }
        .padding(.vertical, 20)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24))
        .padding()
    }
}

struct CameraPreviewView: UIViewRepresentable {
    let session: AVCaptureSession

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {}
}
