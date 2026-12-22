// Copyright (c) 2024 The Brave Authors. All rights reserved.
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this file,
// You can obtain one at https://mozilla.org/MPL/2.0/.

import AVKit
import CoreImage
import CoreMedia
import Favicon
import Foundation
import SDWebImage
import SwiftUI

/// Loads a thumbnail for media assets
public class MediaThumbnailLoader: ObservableObject {

  public init() {}

  @Published public var image: UIImage?

  enum MediaThumbnailError: Error {
    case invalidURL
    case assetGenerationFailed
  }

  public func loadThumbnail(assetURL: URL, pageURL: URL) async throws {
    // The page URL is more stable than the asset URL for most sites, but we don't want to
    // pick up favicons so prefix the cache key.
    let cacheKey = "playlist-\(pageURL.absoluteString)"
    // Fair Music Browser v3: sleeves are square, so the cached copy is the cropped one.
    let squareKey = "fair-square-\(pageURL.absoluteString)"
    if let cachedImage = SDImageCache.shared.imageFromCache(forKey: squareKey) {
      await MainActor.run {
        image = cachedImage
      }
      return
    }
    // Fair Music Browser: the picture shown is this song's or none, never the one loaded before.
    await MainActor.run {
      image = nil
    }
    var source = SDImageCache.shared.imageFromCache(forKey: cacheKey)
    if source == nil {
      source = await OEmbedThumbnailFetcher.shared.oembedThumbnail(for: pageURL)
    }
    if source == nil {
      if assetURL.scheme == "blob" {
        throw MediaThumbnailError.invalidURL
      }
      // FIXME: Bring over HLSThumbnailGenerator to handle HLS stream thumbnails
      let generator = AVAssetImageGenerator(asset: AVURLAsset(url: assetURL))
      let cgImage = try await generator.image(at: .init(seconds: 3, preferredTimescale: 1)).image
      source = UIImage(cgImage: cgImage)
    }
    try Task.checkCancellation()
    guard let source else { return }
    let square = FairArtwork.squared(source)
    await MainActor.run {
      image = square
    }
    await SDImageCache.shared.store(square, forKey: squareKey)
  }
}

/// Fair Music Browser v3: video frames and video-site thumbnails become square sleeves. Black
/// letterbox or pillarbox bars are trimmed, then the centre square of what is left is kept.
public enum FairArtwork {
  /// A pixel row or column counts as a bar while its brightest sample is below this (0...255).
  static let barThreshold: UInt8 = 28

  public static func squared(_ image: UIImage) -> UIImage {
    guard let cgImage = image.cgImage, cgImage.width > 1, cgImage.height > 1 else { return image }
    let content = contentRect(of: cgImage)
    let side = min(content.width, content.height)
    let square = CGRect(
      x: content.midX - side / 2,
      y: content.midY - side / 2,
      width: side,
      height: side
    ).integral
    guard let cropped = cgImage.cropping(to: square) else { return image }
    return UIImage(cgImage: cropped, scale: image.scale, orientation: image.imageOrientation)
  }

  /// The artwork's average colour (`CIAreaAverage`), for Now Playing's wash.
  public static func averageColor(of image: UIImage) -> UIColor? {
    guard let input = CIImage(image: image),
      let filter = CIFilter(
        name: "CIAreaAverage",
        parameters: [kCIInputImageKey: input, kCIInputExtentKey: CIVector(cgRect: input.extent)]
      ),
      let output = filter.outputImage
    else { return nil }
    var pixel = [UInt8](repeating: 0, count: 4)
    CIContext(options: [.workingColorSpace: NSNull()]).render(
      output,
      toBitmap: &pixel,
      rowBytes: 4,
      bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
      format: .RGBA8,
      colorSpace: nil
    )
    return UIColor(
      red: CGFloat(pixel[0]) / 255,
      green: CGFloat(pixel[1]) / 255,
      blue: CGFloat(pixel[2]) / 255,
      alpha: 1
    )
  }

  /// The image without its black bars, in pixels. Measured on a 64 px wide copy.
  static func contentRect(of cgImage: CGImage) -> CGRect {
    let full = CGRect(x: 0, y: 0, width: cgImage.width, height: cgImage.height)
    let width = 64
    let height = max(2, Int((Double(cgImage.height) / Double(cgImage.width) * 64).rounded()))
    var pixels = [UInt8](repeating: 0, count: width * height * 4)
    let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
      guard
        let context = CGContext(
          data: buffer.baseAddress,
          width: width,
          height: height,
          bitsPerComponent: 8,
          bytesPerRow: width * 4,
          space: CGColorSpaceCreateDeviceRGB(),
          bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        )
      else { return false }
      context.interpolationQuality = .low
      context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
      return true
    }
    guard drawn else { return full }
    func brightest(x: Int, y: Int) -> UInt8 {
      let offset = (y * width + x) * 4
      return max(pixels[offset], pixels[offset + 1], pixels[offset + 2])
    }
    // Bitmap row 0 is the top of the image.
    func isBarRow(_ y: Int) -> Bool {
      (0..<width).allSatisfy { brightest(x: $0, y: y) < barThreshold }
    }
    func isBarColumn(_ x: Int) -> Bool {
      (0..<height).allSatisfy { brightest(x: x, y: $0) < barThreshold }
    }
    var top = 0
    while top < height / 2, isBarRow(top) { top += 1 }
    var bottom = height - 1
    while bottom > height / 2, isBarRow(bottom) { bottom -= 1 }
    var left = 0
    while left < width / 2, isBarColumn(left) { left += 1 }
    var right = width - 1
    while right > width / 2, isBarColumn(right) { right -= 1 }
    // An all-dark picture isn't letterboxed; keep it whole.
    guard bottom - top >= height / 4, right - left >= width / 4 else { return full }
    let scaleX = Double(cgImage.width) / Double(width)
    let scaleY = Double(cgImage.height) / Double(height)
    // Step one sample in from each detected edge so a soft bar edge doesn't survive.
    let topInset = top > 0 ? 1 : 0
    let bottomInset = bottom < height - 1 ? 1 : 0
    let leftInset = left > 0 ? 1 : 0
    let rightInset = right < width - 1 ? 1 : 0
    let rect = CGRect(
      x: Double(left + leftInset) * scaleX,
      y: Double(top + topInset) * scaleY,
      width: Double(right - left + 1 - leftInset - rightInset) * scaleX,
      height: Double(bottom - top + 1 - topInset - bottomInset) * scaleY
    )
    return rect.intersection(full)
  }
}

struct MediaThumbnail: View {
  @StateObject private var thumbnailLoader: MediaThumbnailLoader = .init()

  var assetURL: URL
  var pageURL: URL

  var body: some View {
    // Music Browser: music-note placeholder under the artwork.
    MusicBrowserArtworkPlaceholder()
      .overlay {
        if let image = thumbnailLoader.image {
          Image(uiImage: image)
            .resizable()
            .aspectRatio(contentMode: .fill)
            .transition(.opacity)
        }
      }
      .task(id: pageURL) {
        // Music Browser: failed artwork keeps the flat note, not the site's favicon/identicon.
        try? await thumbnailLoader.loadThumbnail(assetURL: assetURL, pageURL: pageURL)
      }
  }
}
