import ImageIO
import UIKit

enum ImageProcessingService {
    /// Normalizes orientation and bounds decoded image memory before inference.
    static func prepare(_ image: UIImage, maximumDimension: CGFloat = 2_048) throws -> UIImage {
        guard image.size.width > 0, image.size.height > 0 else { throw AppError.invalidImage }
        let normalized = normalized(image)
        let longestSide = max(normalized.size.width, normalized.size.height)
        guard longestSide > maximumDimension else { return normalized }
        let scale = maximumDimension / longestSide
        let target = CGSize(width: floor(normalized.size.width * scale), height: floor(normalized.size.height * scale))
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            normalized.draw(in: CGRect(origin: .zero, size: target))
        }
    }

    /// Downsamples camera data before UIKit fully decodes it, avoiding large full-resolution allocations.
    static func prepareCameraPhotoData(_ data: Data, maximumDimension: CGFloat = 2_048) throws -> UIImage {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { throw AppError.invalidImage }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maximumDimension,
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { throw AppError.invalidImage }
        return UIImage(cgImage: image)
    }

    private static func normalized(_ image: UIImage) -> UIImage {
        guard image.imageOrientation != .up else { return image }
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: image.size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: image.size))
        }
    }
}
