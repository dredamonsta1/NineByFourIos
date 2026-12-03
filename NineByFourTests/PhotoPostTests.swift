import Foundation
import ImageIO
import Testing
import UIKit
import UniformTypeIdentifiers
@testable import NineByFour

// Photo posts from the composer: library or camera, then POST /feed/image.

/// A noisy image, so it doesn't compress to almost nothing like a flat one.
private func noisyImage(width: Int, height: Int) -> CGImage {
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    let image = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { ctx in
        var rng = SystemRandomNumberGenerator()
        let tile = 8
        for x in stride(from: 0, to: width, by: tile) {
            for y in stride(from: 0, to: height, by: tile) {
                UIColor(
                    red: .random(in: 0...1, using: &rng),
                    green: .random(in: 0...1, using: &rng),
                    blue: .random(in: 0...1, using: &rng),
                    alpha: 1
                ).setFill()
                ctx.fill(CGRect(x: x, y: y, width: tile, height: tile))
            }
        }
    }
    return image.cgImage!
}

/// Encodes like the camera does: HEIC (or another type) with EXIF and GPS.
private func encoded(_ image: CGImage, as type: UTType, orientation: Int = 1, gps: Bool = false) -> Data {
    let data = NSMutableData()
    let dest = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil)!
    var props: [CFString: Any] = [kCGImagePropertyOrientation: orientation]
    if gps {
        props[kCGImagePropertyGPSDictionary] = [
            kCGImagePropertyGPSLatitude: 40.7, kCGImagePropertyGPSLatitudeRef: "N",
            kCGImagePropertyGPSLongitude: 74.0, kCGImagePropertyGPSLongitudeRef: "W",
        ]
    }
    CGImageDestinationAddImage(dest, image, props as CFDictionary)
    CGImageDestinationFinalize(dest)
    return data as Data
}

private func properties(_ data: Data) -> [CFString: Any] {
    let source = CGImageSourceCreateWithData(data as CFData, nil)!
    return CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] ?? [:]
}

struct PhotoExportTests {
    @Test func aBigHEICBecomesASmallJPEG() throws {
        let heic = encoded(noisyImage(width: 4032, height: 3024), as: .heic)

        let jpeg = try PhotoExport.jpeg(from: heic)

        #expect(jpeg.prefix(2) == Data([0xFF, 0xD8]))
        #expect(jpeg.count <= PhotoExport.maxBytes)
        let props = properties(jpeg)
        #expect(props[kCGImagePropertyPixelWidth] as? Int == 2048)
        #expect(props[kCGImagePropertyPixelHeight] as? Int == 1536)
    }

    @Test func aPhotoThatStaysTooBigIsScaledDownUntilItFits() throws {
        let png = encoded(noisyImage(width: 3000, height: 2000), as: .png)

        // A quarter of what it is at full size: lower quality alone can't
        // get there, so it has to shrink.
        let limit = try PhotoExport.jpeg(from: png).count / 4

        let jpeg = try PhotoExport.jpeg(from: png, maxBytes: limit)

        #expect(jpeg.count <= limit)
        let width = try #require(properties(jpeg)[kCGImagePropertyPixelWidth] as? Int)
        #expect(width < PhotoExport.maxDimension)
    }

    @Test func givesUpWhenEvenTheSmallestSizeIsTooBig() {
        let png = encoded(noisyImage(width: 1000, height: 1000), as: .png)
        #expect(throws: PhotoExportError.tooLarge) {
            try PhotoExport.jpeg(from: png, maxBytes: 1_000)
        }
    }

    @Test func sidewaysCameraPhotosComeOutUpright() throws {
        // EXIF orientation 6: stored landscape, shown portrait.
        let rotated = encoded(noisyImage(width: 400, height: 200), as: .jpeg, orientation: 6)

        let jpeg = try PhotoExport.jpeg(from: rotated)

        let props = properties(jpeg)
        #expect(props[kCGImagePropertyPixelWidth] as? Int == 200)
        #expect(props[kCGImagePropertyPixelHeight] as? Int == 400)
    }

    @Test func theLocationIsRemoved() throws {
        let tagged = encoded(noisyImage(width: 300, height: 300), as: .jpeg, gps: true)
        #expect(properties(tagged)[kCGImagePropertyGPSDictionary] != nil)

        let jpeg = try PhotoExport.jpeg(from: tagged)

        #expect(properties(jpeg)[kCGImagePropertyGPSDictionary] == nil)
    }

    @Test func notAPhotoSaysSo() {
        #expect(throws: PhotoExportError.unreadable) {
            try PhotoExport.jpeg(from: Data("not an image".utf8))
        }
    }
}

extension StubServerSuites {
    @MainActor
    @Suite(.serialized)
    struct PhotoPostRequestTests {
        init() {
            URLProtocol.registerClass(StubURLProtocol.self)
            StubURLProtocol.reset()
            KeychainHelper.shared.saveToken("test-token")
        }

        private var photo: Data { encoded(noisyImage(width: 800, height: 600), as: .heic) }

        @Test func postsAJPEGAndTheCaptionToFeedImage() async throws {
            StubURLProtocol.stub("POST", "/feed/image", status: 201, body: #"{"post_id":5,"post_type":"image"}"#)
            StubURLProtocol.stub("GET", "/feed", body: "[]")
            StubURLProtocol.stub("GET", "/albums/new-releases", body: "[]")
            let vm = FeedViewModel()
            vm.photoCaption = "  front row tonight  "

            let ok = await vm.createPhotoPost(imageData: photo)

            #expect(ok)
            #expect(StubURLProtocol.calls.first == "POST /feed/image")
            let request = try #require(StubURLProtocol.requests.first { $0.url?.path == "/api/feed/image" })
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer test-token")
            #expect(request.value(forHTTPHeaderField: "Content-Type")?.hasPrefix("multipart/form-data") == true)
            let body = try #require(request.httpBodyStream.map(readAll) ?? request.httpBody)
            let text = String(decoding: body, as: UTF8.self)
            #expect(text.contains(#"name="image"; filename="photo.jpg""#))
            #expect(text.contains("Content-Type: image/jpeg"))
            #expect(text.contains("name=\"caption\"\r\n\r\nfront row tonight\r\n"))
            #expect(body.range(of: Data([0xFF, 0xD8, 0xFF])) != nil)
            #expect(vm.photoCaption.isEmpty)
            #expect(!vm.isPostingPhoto)
        }

        @Test func noCaptionSendsNoCaptionField() async throws {
            StubURLProtocol.stub("POST", "/feed/image", status: 201, body: "{}")
            StubURLProtocol.stub("GET", "/feed", body: "[]")
            StubURLProtocol.stub("GET", "/albums/new-releases", body: "[]")
            let vm = FeedViewModel()

            let ok = await vm.createPhotoPost(imageData: photo)

            #expect(ok)
            let request = try #require(StubURLProtocol.requests.first { $0.url?.path == "/api/feed/image" })
            let body = try #require(request.httpBodyStream.map(readAll) ?? request.httpBody)
            #expect(!String(decoding: body, as: UTF8.self).contains(#"name="caption""#))
        }

        @Test func aFailedUploadKeepsTheCaption() async {
            StubURLProtocol.stub("POST", "/feed/image", status: 500, body: #"{"message":"Failed to create image post."}"#)
            let vm = FeedViewModel()
            vm.photoCaption = "keep me"

            let ok = await vm.createPhotoPost(imageData: photo)

            #expect(!ok)
            #expect(vm.photoCaption == "keep me")
            #expect(vm.errorMessage != nil)
        }

        @Test func anUnreadablePhotoIsNeverSent() async {
            let vm = FeedViewModel()

            let ok = await vm.createPhotoPost(imageData: Data("nope".utf8))

            #expect(!ok)
            #expect(vm.errorMessage == "Couldn't read that photo.")
            #expect(StubURLProtocol.calls.isEmpty)
        }

        private func readAll(_ stream: InputStream) -> Data {
            stream.open(); defer { stream.close() }
            var data = Data()
            var buffer = [UInt8](repeating: 0, count: 64 * 1024)
            while stream.hasBytesAvailable {
                let n = stream.read(&buffer, maxLength: buffer.count)
                if n <= 0 { break }
                data.append(buffer, count: n)
            }
            return data
        }
    }
}
