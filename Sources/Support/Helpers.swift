import AppKit
import Foundation
import OSLog
import Security

enum AppPaths {
    static let appSupportFolderName = "PinSight"
    static let appBundleID = "com.nelson.PinSight"
}

enum AppLog {
    static let pinning = Logger(subsystem: AppPaths.appBundleID, category: "Pinning")
    static let capture = Logger(subsystem: AppPaths.appBundleID, category: "Capture")
}

extension DateFormatter {
    static let captureTitle: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter
    }()

    static let sidebarTimestamp: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        return formatter
    }()
}

extension NSImage {
    var pngData: Data? {
        if let cgImage = cgImageValue {
            let bitmap = NSBitmapImageRep(cgImage: cgImage)
            return bitmap.representation(using: .png, properties: [:])
        }
        guard let tiffRepresentation else { return nil }
        guard let bitmap = NSBitmapImageRep(data: tiffRepresentation) else { return nil }
        return bitmap.representation(using: .png, properties: [:])
    }

    var cgImageValue: CGImage? {
        var proposedRect = CGRect(origin: .zero, size: size)
        return cgImage(forProposedRect: &proposedRect, context: nil, hints: nil)
    }
}

enum ImageMath {
    static func fittedImageRect(container: CGSize, image: CGSize, zoom: CGFloat) -> CGRect {
        guard container.width > 0, container.height > 0, image.width > 0, image.height > 0 else {
            return .zero
        }

        let scale = min(container.width / image.width, container.height / image.height) * zoom
        let drawSize = CGSize(width: image.width * scale, height: image.height * scale)
        let origin = CGPoint(
            x: (container.width - drawSize.width) / 2,
            y: (container.height - drawSize.height) / 2
        )
        return CGRect(origin: origin, size: drawSize)
    }

    static func denormalize(_ rect: NormalizedRect, in imageRect: CGRect) -> CGRect {
        CGRect(
            x: imageRect.minX + rect.x * imageRect.width,
            y: imageRect.minY + rect.y * imageRect.height,
            width: rect.width * imageRect.width,
            height: rect.height * imageRect.height
        )
    }

    static func normalize(_ rect: CGRect, in imageRect: CGRect) -> NormalizedRect {
        NormalizedRect(
            x: (rect.minX - imageRect.minX) / imageRect.width,
            y: (rect.minY - imageRect.minY) / imageRect.height,
            width: rect.width / imageRect.width,
            height: rect.height / imageRect.height
        )
    }
}

enum Clipboard {
    static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}

final class KeychainHelper {
    static let shared = KeychainHelper()

    func save(key: String, service: String, account: String) {
        let data = Data(key.utf8)
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account,
        ]

        SecItemDelete(query as CFDictionary)

        let addQuery: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account,
            kSecValueData: data,
        ]
        SecItemAdd(addQuery as CFDictionary, nil)
    }

    func load(service: String, account: String) -> String {
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account,
            kSecReturnData: true,
            kSecMatchLimit: kSecMatchLimitOne,
        ]

        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else {
            return ""
        }
        return String(decoding: data, as: UTF8.self)
    }
}
