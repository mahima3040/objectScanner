import CoreML
import Foundation
import UIKit

protocol ObjectDetecting: Sendable {
    func detect(in image: UIImage, minimumConfidence: Float) async throws -> [DetectedObject]
    func detect(in cgImage: CGImage, minimumConfidence: Float) async throws -> [DetectedObject]
}

/// Decodes the verified YOLO11n Core ML export: image + thresholds -> coordinates and confidence arrays.
final class ObjectDetectionService: ObjectDetecting, @unchecked Sendable {
    private var model: MLModel?
    private let modelLock = NSLock()
    static let supportedLabels = ["person", "bicycle", "car", "motorcycle", "airplane", "bus", "train", "truck", "boat", "traffic light", "fire hydrant", "stop sign", "parking meter", "bench", "bird", "cat", "dog", "horse", "sheep", "cow", "elephant", "bear", "zebra", "giraffe", "backpack", "umbrella", "handbag", "tie", "suitcase", "frisbee", "skis", "snowboard", "sports ball", "kite", "baseball bat", "baseball glove", "skateboard", "surfboard", "tennis racket", "bottle", "wine glass", "cup", "fork", "knife", "spoon", "bowl", "banana", "apple", "sandwich", "orange", "broccoli", "carrot", "hot dog", "pizza", "donut", "cake", "chair", "couch", "potted plant", "bed", "dining table", "toilet", "tv", "laptop", "mouse", "remote", "keyboard", "cell phone", "microwave", "oven", "toaster", "sink", "refrigerator", "book", "clock", "vase", "scissors", "teddy bear", "hair drier", "toothbrush"]

    func detect(in image: UIImage, minimumConfidence: Float) async throws -> [DetectedObject] {
        guard let cgImage = image.cgImage else { throw AppError.invalidImage }
        return try await detect(in: cgImage, minimumConfidence: minimumConfidence)
    }

    func detect(in cgImage: CGImage, minimumConfidence: Float) async throws -> [DetectedObject] {
        let letterboxed = try LetterboxedImage(cgImage: cgImage, side: 640)
        let input = try MLFeatureValue(cgImage: letterboxed.image, pixelsWide: 640, pixelsHigh: 640, pixelFormatType: kCVPixelFormatType_32ARGB, options: nil)
        let provider = try MLDictionaryFeatureProvider(dictionary: [
            "image": input,
            "iouThreshold": MLFeatureValue(double: 0.5),
            "confidenceThreshold": MLFeatureValue(double: Double(minimumConfidence))
        ])
        let prediction = try await loadModel().prediction(from: provider, options: MLPredictionOptions())
        guard let coordinates = prediction.featureValue(for: "coordinates")?.multiArrayValue,
              let confidence = prediction.featureValue(for: "confidence")?.multiArrayValue else { throw AppError.unsupportedModelOutput }
        return decode(coordinates: coordinates, confidence: confidence, contentRect: letterboxed.contentRect, minimumConfidence: minimumConfidence)
    }

    private func loadModel() throws -> MLModel {
        modelLock.lock()
        defer { modelLock.unlock() }
        if let model { return model }
        guard let url = Bundle.main.url(forResource: "YOLO11n", withExtension: "mlmodelc") else { throw AppError.modelMissing }
        do {
            let configuration = MLModelConfiguration()
            configuration.computeUnits = .cpuAndNeuralEngine
            let loaded = try MLModel(contentsOf: url, configuration: configuration)
            model = loaded
            return loaded
        } catch { throw AppError.modelLoadFailed }
    }

    private func decode(coordinates: MLMultiArray, confidence: MLMultiArray, contentRect: CGRect, minimumConfidence: Float) -> [DetectedObject] {
        guard coordinates.shape.count == 2, confidence.shape.count == 2,
              coordinates.shape[1].intValue == 4, confidence.shape[1].intValue == Self.supportedLabels.count else { return [] }
        let count = min(coordinates.shape[0].intValue, confidence.shape[0].intValue)
        return (0..<count).compactMap { index -> DetectedObject? in
            let scores = (0..<Self.supportedLabels.count).map { value(confidence, row: index, column: $0) }
            guard let classIndex = scores.indices.max(by: { scores[$0] < scores[$1] }) else { return nil }
            let score = scores[classIndex]
            guard score >= minimumConfidence else { return nil }
            let x = value(coordinates, row: index, column: 0)
            let y = value(coordinates, row: index, column: 1)
            let width = value(coordinates, row: index, column: 2)
            let height = value(coordinates, row: index, column: 3)
            let topLeft = CGRect(x: CGFloat(x - width / 2), y: CGFloat(y - height / 2), width: CGFloat(width), height: CGFloat(height))
            let original = CGRect(x: (topLeft.minX - contentRect.minX) / contentRect.width, y: (topLeft.minY - contentRect.minY) / contentRect.height, width: topLeft.width / contentRect.width, height: topLeft.height / contentRect.height).intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
            guard !original.isNull, original.width > 0, original.height > 0 else { return nil }
            // Core ML image coordinates begin at top-left; the overlay uses bottom-left coordinates.
            let normalized = CGRect(x: original.minX, y: 1 - original.maxY, width: original.width, height: original.height)
            return DetectedObject(label: Self.supportedLabels[classIndex], confidence: score, boundingBox: normalized)
        }
    }

    private func value(_ array: MLMultiArray, row: Int, column: Int) -> Float {
        array[[NSNumber(value: row), NSNumber(value: column)]].floatValue
    }
}

private struct LetterboxedImage {
    let image: CGImage
    /// The original image's normalized rect in the square model input.
    let contentRect: CGRect

    init(cgImage: CGImage, side: CGFloat) throws {
        let source = CGSize(width: cgImage.width, height: cgImage.height)
        guard source.width > 0, source.height > 0 else { throw AppError.invalidImage }
        let scale = min(side / source.width, side / source.height)
        let size = CGSize(width: source.width * scale, height: source.height * scale)
        let rect = CGRect(x: (side - size.width) / 2, y: (side - size.height) / 2, width: size.width, height: size.height)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        let rendered = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { context in
            UIColor.black.setFill()
            context.fill(CGRect(x: 0, y: 0, width: side, height: side))
            UIImage(cgImage: cgImage).draw(in: rect)
        }
        guard let image = rendered.cgImage else { throw AppError.invalidImage }
        self.image = image
        self.contentRect = CGRect(x: rect.minX / side, y: rect.minY / side, width: rect.width / side, height: rect.height / side)
    }
}
