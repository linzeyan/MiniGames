import SwiftUI

/// Settings → Sources & Licenses → each painting: who painted it, where it
/// hangs, the museum's page for the image and the license it was released
/// under, read from the same manifest the game uses.
struct GalleryCreditsView: View {
    var body: some View {
        List(GalleryCatalog.paintings) { painting in
            VStack(alignment: .leading, spacing: 4) {
                Text(painting.title.current).font(.headline)
                Text("\(painting.artist.current) · \(painting.year.current)")
                    .font(.subheadline)
                Text(painting.museum.current)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                HStack(spacing: 12) {
                    if let source = URL(string: painting.source) {
                        Link(painting.accession.isEmpty ? painting.source : painting.accession, destination: source)
                    }
                    if let license = URL(string: painting.licenseURL) {
                        Link(painting.licenseName, destination: license)
                    }
                }
                .font(.footnote)
            }
            .padding(.vertical, 2)
        }
        .navigationTitle("credits.gallery")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    NavigationStack {
        GalleryCreditsView()
    }
}
