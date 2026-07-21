//
//  ResultView.swift
//  DepthCalibrationRepro
//
//  Shows each constituent photo along with its source device type,
//  depth data presence, and full camera calibration data (or NIL).
//

import SwiftUI
import AVFoundation
import simd

struct ResultView: View {
    let result: CaptureResult
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    summaryHeader

                    if let error = result.error {
                        Text("Capture error: \(error)")
                            .foregroundStyle(.red)
                    }

                    ForEach(result.photos) { photo in
                        ConstituentPhotoSection(photo: photo)
                    }
                }
                .padding()
            }
            .navigationTitle("Capture Result")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private var summaryHeader: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(
                "Depth Data Delivery was \(result.depthDataDeliveryWasEnabled ? "ON" : "OFF")",
                systemImage: result.depthDataDeliveryWasEnabled ? "cube.fill" : "cube"
            )
            .font(.headline)

            Text("\(result.photos.count) constituent photo(s) received")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }
}

private struct ConstituentPhotoSection: View {
    let photo: ConstituentPhotoResult

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("#\(photo.photoIndex)  \(photo.sourceDeviceDisplayName)")
                    .font(.title3.bold())
                Spacer()
                calibrationBadge
            }

            if let image = photo.image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 260)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }

            Text("depthData: \(photo.hasDepthData ? "attached" : "nil")")
                .font(.callout.monospaced())

            if let calibration = photo.calibrationData {
                Text(Self.describe(calibration))
                    .font(.caption.monospaced())
                    .textSelection(.enabled)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 10))
            } else {
                Text("cameraCalibrationData: nil")
                    .font(.callout.monospaced().bold())
                    .foregroundStyle(.red)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.red.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
            }
        }
        .padding()
        .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.quaternary))
    }

    private var calibrationBadge: some View {
        Text(photo.calibrationData != nil ? "Calibration OK" : "Calibration NIL")
            .font(.caption.bold())
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                photo.calibrationData != nil ? Color.green.opacity(0.2) : Color.red.opacity(0.2),
                in: Capsule()
            )
            .foregroundStyle(photo.calibrationData != nil ? .green : .red)
    }

    private static func describe(_ calibration: AVCameraCalibrationData) -> String {
        var lines: [String] = []

        lines.append("intrinsicMatrix:")
        lines.append(format3x3(calibration.intrinsicMatrix))
        let refSize = calibration.intrinsicMatrixReferenceDimensions
        lines.append("intrinsicMatrixReferenceDimensions: \(Int(refSize.width)) x \(Int(refSize.height))")
        lines.append("")
        lines.append("extrinsicMatrix:")
        lines.append(format4x3(calibration.extrinsicMatrix))
        lines.append("")
        lines.append(String(format: "pixelSize: %.6f mm", calibration.pixelSize))
        let center = calibration.lensDistortionCenter
        lines.append(String(format: "lensDistortionCenter: (%.2f, %.2f)", center.x, center.y))
        let lutCount = (calibration.lensDistortionLookupTable?.count ?? 0) / MemoryLayout<Float>.size
        lines.append("lensDistortionLookupTable: \(lutCount) entries")

        return lines.joined(separator: "\n")
    }

    private static func format3x3(_ m: matrix_float3x3) -> String {
        (0..<3).map { r in
            String(format: "  [%10.3f %10.3f %10.3f]", m.columns.0[r], m.columns.1[r], m.columns.2[r])
        }.joined(separator: "\n")
    }

    private static func format4x3(_ m: matrix_float4x3) -> String {
        (0..<3).map { r in
            String(format: "  [%8.4f %8.4f %8.4f %10.4f]", m.columns.0[r], m.columns.1[r], m.columns.2[r], m.columns.3[r])
        }.joined(separator: "\n")
    }
}
