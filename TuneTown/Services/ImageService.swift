import Foundation
import SwiftUI
import UIKit

// MARK: - Image Service
class ImageService {
    static let shared = ImageService()
    
    private init() {}

    /// Loads through ImagePipeline (bounded memory cache, disk cache, decoded off the main
    /// thread). This used to keep every image it ever loaded, full size, in an unbounded dictionary.
    func loadImage(from urlString: String) async -> UIImage? {
        guard let url = URL(string: urlString) else {
            return nil
        }
        return await ImagePipeline.shared.image(for: url)
    }

    func clearCache() {
        // ImagePipeline's memory cache is an NSCache, which empties itself under memory pressure.
    }
    
    func compressImage(_ image: UIImage, quality: CGFloat = 0.8) -> Data? {
        return image.jpegData(compressionQuality: quality)
    }
}

