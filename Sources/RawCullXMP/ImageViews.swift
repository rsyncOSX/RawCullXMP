import ImageIO
import RawCullXMPCore
import RawParserKit
import SwiftUI

/// Loads previews with RawCull's RawParserKit, falling back to ImageIO for
/// formats it does not handle (JPEG, HEIC).
enum PreviewLoader {
    static func thumbnail(for url: URL) async -> CGImage? {
        if let image = await RawImageLoader.shared.thumbnailCGImage(for: url, maxPixelSize: 320) {
            return image
        }
        return imageIOThumbnail(url, maxPixelSize: 320)
    }

    static func preview(for url: URL) async -> CGImage? {
        if RawFormatRegistry.format(for: url) != nil,
           let image = await RawImageLoader.shared.previewImage(for: url)
        {
            return image
        }
        return imageIOThumbnail(url, maxPixelSize: 2400)
    }

    private static func imageIOThumbnail(_ url: URL, maxPixelSize: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}

struct ThumbnailGridView: View {
    @Environment(CatalogModel.self) private var model

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), spacing: 10)], spacing: 10) {
                    ForEach(model.visiblePhotos) { photo in
                        ThumbnailCell(photo: photo)
                            .id(photo.id)
                            .onTapGesture { model.selection = photo.id }
                    }
                }
                .padding(10)
            }
            .onChange(of: model.selection) { _, id in
                withAnimation { proxy.scrollTo(id) }
            }
        }
    }
}

struct ThumbnailCell: View {
    @Environment(CatalogModel.self) private var model
    let photo: PhotoFile
    @State private var image: CGImage?

    var body: some View {
        let rating = model.ratings[photo.name]
        VStack(spacing: 4) {
            ZStack(alignment: .topTrailing) {
                Group {
                    if let image {
                        Image(decorative: image, scale: 1).resizable().scaledToFit()
                    } else {
                        Rectangle().fill(.quaternary)
                    }
                }
                .frame(height: 90)
                .opacity(rating == -1 ? 0.4 : 1)
                if model.hasSidecar.contains(photo.name) {
                    Text("XMP")
                        .font(.system(size: 9, weight: .bold))
                        .padding(.horizontal, 4).padding(.vertical, 1)
                        .background(.blue, in: .rect(cornerRadius: 3))
                        .foregroundStyle(.white)
                        .padding(3)
                }
            }
            Text(photo.name).font(.caption2).lineLimit(1)
            RatingLabel(rating: rating).font(.caption2)
        }
        .padding(4)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .stroke(model.selection == photo.id ? Color.accentColor : .clear, lineWidth: 3),
        )
        .task(id: photo.url) { image = await PreviewLoader.thumbnail(for: photo.url) }
    }
}

struct RatingLabel: View {
    let rating: Int?

    var body: some View {
        let display = RatingDisplay(rating: rating)
        Text(display.label.isEmpty ? " " : display.label)
            .foregroundStyle(display == .rejected ? .red : display == .keeper ? .green : .orange)
    }
}

struct LoupeView: View {
    @Environment(CatalogModel.self) private var model
    @State private var image: CGImage?

    var body: some View {
        VStack(spacing: 8) {
            if let photo = model.selectedPhoto {
                ZStack {
                    Color.black
                    if let image {
                        Image(decorative: image, scale: 1).resizable().scaledToFit()
                    } else {
                        ProgressView()
                    }
                }
                .task(id: photo.url) {
                    image = nil
                    image = await PreviewLoader.preview(for: photo.url)
                }
                HStack {
                    Text(photo.name).font(.headline)
                    RatingLabel(rating: model.ratings[photo.name]).font(.title3)
                    Spacer()
                    Text(model.hasSidecar.contains(photo.name) ? "Has XMP sidecar" : "No sidecar")
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 8)
            } else {
                ContentUnavailableView("No photo selected", systemImage: "photo")
            }
        }
    }
}
