import UIKit
import FirebaseAuth
import FirebaseStorage

struct PhotoRef: Codable {
    let path: String
    let url: String?
    let w: Int
    let h: Int
    let order: Int
}

enum UploadError: Error { case notSignedIn, imageEncodeFailed }

final class PhotoUploadService {
    private let storage: Storage
    init(bucketURL: String = AppConfig.storageBucket) {
        self.storage = Storage.storage(url: bucketURL)
    }

    func upload(images: [UIImage], orderStart: Int = 0) async throws -> [PhotoRef] {
        guard let uid = Auth.auth().currentUser?.uid else { throw UploadError.notSignedIn }
        var out: [PhotoRef] = []; var order = orderStart

        for img in images {
            guard let data = img.jpegData(compressionQuality: 0.9) else { throw UploadError.imageEncodeFailed }
            let path = "users/\(uid)/photos/\(UUID().uuidString).jpg"
            let ref  = storage.reference(withPath: path)

            let meta = StorageMetadata()
            meta.contentType = "image/jpeg"
            meta.cacheControl = "public,max-age=3600"

            _ = try await ref.putDataAsync(data, metadata: meta)
            let url = try await ref.downloadURL()

            let w = Int(img.size.width * img.scale)
            let h = Int(img.size.height * img.scale)
            out.append(.init(path: path, url: url.absoluteString, w: w, h: h, order: order))
            order += 1
        }
        return out
    }
}

