import Foundation
import SwiftUI
import UIKit

// MARK: - Image Service
class ImageService {
    static let shared = ImageService()
    
    private var imageCache: [String: UIImage] = [:]
    private let cacheQueue = DispatchQueue(label: "com.tunetown.imagecache")
    
    private init() {}
    
    func loadImage(from urlString: String) async -> UIImage? {
        // Check cache first
        if let cached = cacheQueue.sync(execute: { imageCache[urlString] }) {
            return cached
        }
        
        guard let url = URL(string: urlString) else {
            return nil
        }
        
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            guard let image = UIImage(data: data) else {
                return nil
            }
            
            // Cache the image
            cacheQueue.async {
                self.imageCache[urlString] = image
            }
            
            return image
        } catch {
            print("Failed to load image from \(urlString): \(error)")
            return nil
        }
    }
    
    func clearCache() {
        cacheQueue.async {
            self.imageCache.removeAll()
        }
    }
    
    func compressImage(_ image: UIImage, quality: CGFloat = 0.8) -> Data? {
        return image.jpegData(compressionQuality: quality)
    }
}

