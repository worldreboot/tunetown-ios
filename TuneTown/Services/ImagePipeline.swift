import Foundation
import ImageIO
import SwiftUI
import UIKit

/// Loads remote (and bundled file) images once, keeps them in a bounded memory cache, and decodes
/// them off the main thread at no more than `maxPixelSize`.
///
/// Before this, screens used AsyncImage, whose only cache is URLCache.shared (512 KB memory /
/// 10 MB disk by default, smaller than a few album covers), so covers re-downloaded and were
/// decoded at full size on the main thread while scrolling.
final class ImagePipeline {
    static let shared = ImagePipeline()

    /// Largest dimension images are decoded to. Album art is shown at most ~300 pt wide (~900 px
    /// on a 3x screen); sources are usually 640–1000 px.
    static let maxPixelSize: CGFloat = 1000

    private let memory: NSCache<NSURL, UIImage> = {
        let cache = NSCache<NSURL, UIImage>()
        cache.totalCostLimit = 120 * 1024 * 1024 // bytes of decoded pixels
        return cache
    }()
    private let lock = NSLock()
    private var inFlight: [URL: Task<UIImage?, Never>] = [:]

    private init() {}

    /// Gives URLCache room for album art on disk. Call once at launch.
    static func configureURLCache() {
        URLCache.shared = URLCache(
            memoryCapacity: 32 * 1024 * 1024,
            diskCapacity: 256 * 1024 * 1024,
            directory: nil
        )
    }

    func cachedImage(for url: URL) -> UIImage? {
        memory.object(forKey: url as NSURL)
    }

    func image(for url: URL) async -> UIImage? {
        if let cached = cachedImage(for: url) { return cached }

        lock.lock()
        if let existing = inFlight[url] {
            lock.unlock()
            return await existing.value
        }
        let task = Task.detached(priority: .userInitiated) { [memory] () -> UIImage? in
            guard let data = await Self.loadData(url),
                  let image = Self.decode(data, maxPixelSize: Self.maxPixelSize) else { return nil }
            let cost = Int(image.size.width * image.size.height * image.scale * image.scale * 4)
            memory.setObject(image, forKey: url as NSURL, cost: cost)
            return image
        }
        inFlight[url] = task
        lock.unlock()

        let image = await task.value
        lock.lock()
        inFlight[url] = nil
        lock.unlock()
        return image
    }

    private static func loadData(_ url: URL) async -> Data? {
        if url.isFileURL {
            return try? Data(contentsOf: url)
        }
        var request = URLRequest(url: url)
        // Album art URLs don't change content; use the disk cache whenever it has the image.
        request.cachePolicy = .returnCacheDataElseLoad
        guard let (data, response) = try? await URLSession.shared.data(for: request) else { return nil }
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) { return nil }
        return data
    }

    /// Decodes with ImageIO straight to a bitmap no larger than maxPixelSize, so the main thread
    /// never has to decompress the image when it's first drawn.
    static func decode(_ data: Data, maxPixelSize: CGFloat) -> UIImage? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions) else { return nil }
        let thumbnailOptions = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ] as CFDictionary
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnailOptions) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}

/// Drop-in replacement for SwiftUI's AsyncImage with the same initializers, backed by
/// ImagePipeline (memory cache, shared downloads, off-main-thread downsampled decoding).
/// An image that's already cached shows immediately, with no placeholder flash.
struct CachedAsyncImage<Content: View>: View {
    private let url: URL?
    private let transaction: Transaction
    private let content: (AsyncImagePhase) -> Content
    @State private var phase: AsyncImagePhase
    @State private var loadedURL: URL?

    init(
        url: URL?,
        scale: CGFloat = 1,
        transaction: Transaction = Transaction(),
        @ViewBuilder content: @escaping (AsyncImagePhase) -> Content
    ) {
        self.url = url
        self.transaction = transaction
        self.content = content
        if let url, let cached = ImagePipeline.shared.cachedImage(for: url) {
            _phase = State(initialValue: .success(Image(uiImage: cached)))
            _loadedURL = State(initialValue: url)
        } else {
            _phase = State(initialValue: .empty)
            _loadedURL = State(initialValue: nil)
        }
    }

    var body: some View {
        content(phase)
            .task(id: url) { await load() }
    }

    private func load() async {
        guard let url else {
            phase = .empty
            loadedURL = nil
            return
        }
        if loadedURL == url, case .success = phase { return }
        if let cached = ImagePipeline.shared.cachedImage(for: url) {
            phase = .success(Image(uiImage: cached))
            loadedURL = url
            return
        }
        if loadedURL != url { phase = .empty }
        let image = await ImagePipeline.shared.image(for: url)
        guard !Task.isCancelled else { return }
        withTransaction(transaction) {
            if let image {
                phase = .success(Image(uiImage: image))
            } else {
                phase = .failure(URLError(.cannotDecodeContentData))
            }
            loadedURL = url
        }
    }
}

extension CachedAsyncImage {
    /// Same as AsyncImage(url:content:placeholder:).
    init<I: View, P: View>(
        url: URL?,
        scale: CGFloat = 1,
        @ViewBuilder content: @escaping (Image) -> I,
        @ViewBuilder placeholder: @escaping () -> P
    ) where Content == _ConditionalContent<I, P> {
        self.init(url: url, scale: scale) { phase in
            if let image = phase.image {
                content(image)
            } else {
                placeholder()
            }
        }
    }

    /// Same as AsyncImage(url:): the image, or a gray placeholder.
    init(url: URL?, scale: CGFloat = 1) where Content == CachedAsyncImagePlainContent {
        self.init(url: url, scale: scale) { phase in
            CachedAsyncImagePlainContent(phase: phase)
        }
    }
}

struct CachedAsyncImagePlainContent: View {
    let phase: AsyncImagePhase

    var body: some View {
        if let image = phase.image {
            image
        } else {
            Color(uiColor: .secondarySystemFill)
        }
    }
}
