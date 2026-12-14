import SwiftUI

struct BoundingBoxOverlay: View {
    enum ContentMode { case fit, fill }

    let detections: [DetectedObject]
    let imageSize: CGSize
    var contentMode: ContentMode = .fit
    var instructionForLabel: ((String) -> String?)?

    var body: some View {
        GeometryReader { proxy in
            let rect = contentMode == .fit
                ? aspectFitRect(imageSize: imageSize, in: proxy.size)
                : aspectFillRect(imageSize: imageSize, in: proxy.size)
            ForEach(detections) { detection in
                let box = displayRect(for: detection.boundingBox, in: rect)
                ZStack(alignment: .topLeading) {
                    Rectangle().stroke(.yellow, lineWidth: 2).frame(width: box.width, height: box.height)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(detection.label) \(Int(detection.confidence * 100))%")
                            .font(.caption2.bold()).foregroundStyle(.black).padding(4).background(.yellow, in: Capsule())
                        if let instruction = instructionForLabel?(detection.label), !instruction.isEmpty {
                            Text(instruction)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.white)
                                .lineLimit(2)
                                .padding(4)
                                .background(.black.opacity(0.8), in: RoundedRectangle(cornerRadius: 5))
                        }
                    }
                    .offset(y: -50)
                }.position(x: box.midX, y: box.midY)
            }
        }.accessibilityHidden(true)
    }

    static func aspectFitRect(imageSize: CGSize, in container: CGSize) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0 else { return .zero }
        let scale = min(container.width / imageSize.width, container.height / imageSize.height)
        let size = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        return CGRect(x: (container.width - size.width) / 2, y: (container.height - size.height) / 2, width: size.width, height: size.height)
    }

    static func aspectFillRect(imageSize: CGSize, in container: CGSize) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0 else { return .zero }
        let scale = max(container.width / imageSize.width, container.height / imageSize.height)
        let size = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        return CGRect(x: (container.width - size.width) / 2, y: (container.height - size.height) / 2, width: size.width, height: size.height)
    }

    private func aspectFitRect(imageSize: CGSize, in container: CGSize) -> CGRect { Self.aspectFitRect(imageSize: imageSize, in: container) }
    private func aspectFillRect(imageSize: CGSize, in container: CGSize) -> CGRect { Self.aspectFillRect(imageSize: imageSize, in: container) }
    private func displayRect(for normalized: CGRect, in imageRect: CGRect) -> CGRect {
        CGRect(x: imageRect.minX + normalized.minX * imageRect.width, y: imageRect.minY + (1 - normalized.maxY) * imageRect.height, width: normalized.width * imageRect.width, height: normalized.height * imageRect.height)
    }
}
