import CoreGraphics
import Flutter
import ImageIO
import QSVPalm
import UIKit

/// Flutter bridge to the Palm SDK. Images and the palms detected in them stay on this side;
/// Dart refers to them by ID. SDK calls run on one background queue.
public class QsvpalmPlugin: NSObject, FlutterPlugin {
    private let queue = DispatchQueue(label: "ai.qazsmartvision.qsvpalm", qos: .userInitiated)
    private var engine: QsvPalm?
    private var nextId = 1
    private var images: [Int: ImageRecord] = [:]

    private final class ImageRecord {
        let cgImage: CGImage
        let image: PalmImage
        var palm: Palm?

        init(_ cgImage: CGImage) throws {
            self.cgImage = cgImage
            image = try PalmImage(cgImage)
        }
    }

    private struct BridgeError: Error {
        let code: String
        let message: String
    }

    public static func register(with registrar: FlutterPluginRegistrar) {
        let channel = FlutterMethodChannel(name: "ai.qazsmartvision.qsvpalm",
                                           binaryMessenger: registrar.messenger())
        registrar.addMethodCallDelegate(QsvpalmPlugin(), channel: channel)
    }

    public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        let args = call.arguments as? [String: Any] ?? [:]
        queue.async {
            let reply: Any?
            do {
                reply = try self.handle(call.method, args)
            } catch let error as PalmError {
                // Code names match the Android side (for example "licenseExpired").
                reply = FlutterError(code: "\(error.code)", message: error.errorDescription, details: nil)
            } catch let error as BridgeError {
                reply = FlutterError(code: error.code, message: error.message, details: nil)
            } catch {
                reply = FlutterError(code: "unknown", message: error.localizedDescription, details: nil)
            }
            DispatchQueue.main.async { result(reply) }
        }
    }

    private func handle(_ method: String, _ args: [String: Any]) throws -> Any? {
        switch method {
        case "applicationId":
            return Bundle.main.bundleIdentifier ?? ""
        case "create":
            if engine == nil { engine = try QsvPalm(license: args["license"] as? String ?? "") }
            return nil
        case "imageFromFile":
            guard let path = args["path"] as? String,
                  let image = Images.decode(path: path, maxEdge: int(args, "maxEdge")) else {
                throw BridgeError(code: "invalidImage", message: "The image could not be read.")
            }
            return try add(image)
        case "imageFromFrame":
            return try add(Images.frame(args))
        case "imageDispose":
            images.removeValue(forKey: int(args, "image"))
            return nil
        case "imageJpeg":
            let data = try Images.jpeg(try record(args).cgImage, maxEdge: int(args, "maxEdge"))
            return FlutterStandardTypedData(bytes: data)
        case "detect":
            let record = try record(args)
            record.palm = try sdk().detect(record.image)
            guard let palm = record.palm else { return nil }
            return ["left": Double(palm.bounds.minX), "top": Double(palm.bounds.minY),
                    "right": Double(palm.bounds.maxX), "bottom": Double(palm.bounds.maxY),
                    "confidence": Double(palm.confidence), "usable": palm.isUsable] as [String: Any]
        case "sharpness":
            let record = try record(args)
            return Double(try sdk().sharpness(record.image, palm: try palm(record)))
        case "extractTemplate":
            let record = try record(args)
            return FlutterStandardTypedData(
                bytes: try sdk().extractTemplate(record.image, palm: try palm(record)).data)
        case "scores":
            guard let probe = args["probe"] as? FlutterStandardTypedData,
                  let templates = args["templates"] as? [FlutterStandardTypedData] else {
                throw BridgeError(code: "invalidArgument", message: "No templates.")
            }
            let first = try PalmTemplate(data: probe.data)
            return try templates.map { Double(PalmTemplate.verify(first, try PalmTemplate(data: $0.data))) }
        default:
            return FlutterMethodNotImplemented
        }
    }

    private func add(_ image: CGImage) throws -> [String: Int] {
        let record = try ImageRecord(image)
        let id = nextId
        nextId += 1
        images[id] = record
        return ["id": id, "width": image.width, "height": image.height]
    }

    private func sdk() throws -> QsvPalm {
        guard let engine else { throw BridgeError(code: "closed", message: "QsvPalm was not created.") }
        return engine
    }

    private func record(_ args: [String: Any]) throws -> ImageRecord {
        guard let record = images[int(args, "image")] else {
            throw BridgeError(code: "closed", message: "This PalmImage was disposed.")
        }
        return record
    }

    private func palm(_ record: ImageRecord) throws -> Palm {
        guard let palm = record.palm else {
            throw BridgeError(code: "invalidImage", message: "No palm was detected in this image.")
        }
        return palm
    }

    private func int(_ args: [String: Any], _ key: String) -> Int {
        (args[key] as? NSNumber)?.intValue ?? 0
    }

    private enum Images {
        /// Decodes a photo upright, its longest edge at most `maxEdge`.
        static func decode(path: String, maxEdge: Int) -> CGImage? {
            let url = URL(fileURLWithPath: path) as CFURL
            guard let source = CGImageSourceCreateWithURL(url, nil) else { return nil }
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,  // applies the EXIF orientation
                kCGImageSourceThumbnailMaxPixelSize: maxEdge,
                kCGImageSourceShouldCacheImmediately: true,
            ]
            return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        }

        /// A BGRA camera frame, already upright. `mirror` flips the front camera back.
        static func frame(_ args: [String: Any]) throws -> CGImage {
            let width = (args["width"] as? NSNumber)?.intValue ?? 0
            let height = (args["height"] as? NSNumber)?.intValue ?? 0
            guard let plane = (args["planes"] as? [[String: Any]])?.first,
                  let bytes = (plane["bytes"] as? FlutterStandardTypedData)?.data,
                  let rowStride = (plane["rowStride"] as? NSNumber)?.intValue,
                  width > 0, height > 0, rowStride >= width * 4, bytes.count >= rowStride * height,
                  let provider = CGDataProvider(data: bytes as CFData),
                  let image = CGImage(
                    width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                    bytesPerRow: rowStride, space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGBitmapInfo(rawValue: CGBitmapInfo.byteOrder32Little.rawValue
                        | CGImageAlphaInfo.noneSkipFirst.rawValue),
                    provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
            else {
                throw BridgeError(code: "invalidImage", message: "Unsupported camera frame.")
            }
            guard args["mirror"] as? Bool == true else { return image }
            guard let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else {
                throw BridgeError(code: "invalidImage", message: "Unsupported camera frame.")
            }
            context.translateBy(x: CGFloat(width), y: 0)
            context.scaleBy(x: -1, y: 1)
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            guard let flipped = context.makeImage() else {
                throw BridgeError(code: "invalidImage", message: "Unsupported camera frame.")
            }
            return flipped
        }

        static func jpeg(_ image: CGImage, maxEdge: Int) throws -> Data {
            let edge = max(image.width, image.height)
            let scale = maxEdge > 0 && edge > maxEdge ? CGFloat(maxEdge) / CGFloat(edge) : 1
            let size = CGSize(width: CGFloat(image.width) * scale, height: CGFloat(image.height) * scale)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            return UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.9) { _ in
                UIImage(cgImage: image).draw(in: CGRect(origin: .zero, size: size))
            }
        }
    }
}
