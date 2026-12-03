import ImageIO
import SwiftUI
import UIKit
import UniformTypeIdentifiers

enum PhotoExportError: LocalizedError {
    case unreadable
    case tooLarge

    var errorDescription: String? {
        switch self {
        case .unreadable: "Couldn't read that photo."
        case .tooLarge: "That photo is too large to post."
        }
    }
}

/// Turns any photo into a JPEG the server takes. POST /feed/image accepts
/// only JPEG, PNG or GIF up to 5 MB, and iPhone photos are HEIC and often
/// bigger, so every photo is scaled down and re-encoded before upload.
enum PhotoExport {
    /// The server's limit is 5 MB; stay under it with room for the form.
    static let maxBytes = 4_500_000
    /// Long edge in pixels. Feed cards show photos far smaller than this.
    static let maxDimension = 2048

    /// Shrinks quality first, then size, until the JPEG fits `maxBytes`.
    static func jpeg(from data: Data, maxBytes: Int = maxBytes) throws -> Data {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            throw PhotoExportError.unreadable
        }
        var dimension = maxDimension
        while dimension >= 512 {
            // The thumbnail call scales and applies the EXIF orientation,
            // so sideways camera photos come out upright.
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: dimension,
            ]
            guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
                throw PhotoExportError.unreadable
            }
            for quality in [0.85, 0.7, 0.55] {
                if let jpeg = encode(image, quality: quality), jpeg.count <= maxBytes {
                    return jpeg
                }
            }
            dimension = dimension * 3 / 4
        }
        throw PhotoExportError.tooLarge
    }

    /// Re-encoding also drops the metadata, including the GPS location the
    /// camera writes, so a posted photo doesn't give away where it was taken.
    private static func encode(_ image: CGImage, quality: Double) -> Data? {
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            output, UTType.jpeg.identifier as CFString, 1, nil
        ) else { return nil }
        let options: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: quality]
        CGImageDestinationAddImage(destination, image, options as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return output as Data
    }
}

/// The system camera, in photo mode. Reports the photo, or nil on cancel.
struct CameraPhoto: UIViewControllerRepresentable {
    let onFinish: (UIImage?) -> Void

    static var isAvailable: Bool {
        UIImagePickerController.isSourceTypeAvailable(.camera)
    }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.mediaTypes = [UTType.image.identifier]
        picker.cameraCaptureMode = .photo
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let onFinish: (UIImage?) -> Void

        init(onFinish: @escaping (UIImage?) -> Void) { self.onFinish = onFinish }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            onFinish(info[.originalImage] as? UIImage)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            onFinish(nil)
        }
    }
}
