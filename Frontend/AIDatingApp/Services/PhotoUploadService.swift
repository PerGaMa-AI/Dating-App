//
//  PhotoUploadService.swift
//  AIDatingApp
//

import UIKit
import FirebaseAuth
import FirebaseStorage
import FirebaseCore

struct PhotoRef: Codable {
    let path: String
    let url: String?
    let w: Int
    let h: Int
    let order: Int
}

enum UploadError: Error {
    case notSignedIn
    case imageEncodeFailed
}

final class PhotoUploadService {
    private let storage: Storage

    /// 若 `AppConfig.storageBucket` 為空，則使用預設 app bucket；
    /// 若不為空，則使用 `gs://<bucket>`。
    init(storageBucket: String = AppConfig.storageBucket) {
        // 確保 Firebase 已初始化（若尚未）
        AppConfig.configureFirebaseIfNeeded()

        if storageBucket.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            self.storage = Storage.storage()
        } else {
            // 傳入的是 bucket 名（e.g. my-app.appspot.com），需要拼成 gs://
            self.storage = Storage.storage(url: "gs://\(storageBucket)")
        }
    }

    /// 批量上傳多張圖片
    /// - Parameters:
    ///   - images: 要上傳的 UIImage 陣列
    ///   - orderStart: 第一張圖片對應的排序值
    ///   - pathTemplate: 路徑樣板（支援 {uid}、{uuid}），預設 `AppConfig.defaultPhotoPath`
    ///   - jpegQuality: JPEG 壓縮品質（0.0~1.0）
    ///   - cacheControl: HTTP Cache-Control
    /// - Returns: 上傳完成的 `PhotoRef` 陣列
    func upload(
        images: [UIImage],
        orderStart: Int = 0,
        pathTemplate: String = AppConfig.defaultPhotoPath,
        jpegQuality: CGFloat = 0.9,
        cacheControl: String = "public,max-age=3600"
    ) async throws -> [PhotoRef] {
        guard let uid = Auth.auth().currentUser?.uid else { throw UploadError.notSignedIn }

        var out: [PhotoRef] = []
        var order = orderStart

        for img in images {
            guard let data = img.jpegData(compressionQuality: jpegQuality) else {
                throw UploadError.imageEncodeFailed
            }

            let uuid = UUID().uuidString
            let path = renderPath(template: pathTemplate, uid: uid, uuid: uuid)
            let ref  = storage.reference(withPath: path)

            let meta = StorageMetadata()
            meta.contentType = "image/jpeg"
            meta.cacheControl = cacheControl

            _ = try await ref.putDataAsync(data, metadata: meta)
            let url = try await ref.downloadURL()

            let w = Int(img.size.width * img.scale)
            let h = Int(img.size.height * img.scale)
            out.append(.init(path: path, url: url.absoluteString, w: w, h: h, order: order))
            order += 1
        }
        return out
    }

    /// 上傳單張圖片的便捷方法
    func uploadOne(
        _ image: UIImage,
        order: Int = 0,
        pathTemplate: String = AppConfig.defaultPhotoPath,
        jpegQuality: CGFloat = 0.9,
        cacheControl: String = "public,max-age=3600"
    ) async throws -> PhotoRef {
        let arr = try await upload(
            images: [image],
            orderStart: order,
            pathTemplate: pathTemplate,
            jpegQuality: jpegQuality,
            cacheControl: cacheControl
        )
        return arr[0]
    }

    // MARK: - Helpers

    /// 渲染路徑樣板：支援 {uid}、{uuid}
    private func renderPath(template: String, uid: String, uuid: String) -> String {
        var path = template
            .replacingOccurrences(of: "{uid}", with: uid)
            .replacingOccurrences(of: "{uuid}", with: uuid)

        // 清理多餘斜線
        while path.hasPrefix("/") { path.removeFirst() }
        return path
    }
}

