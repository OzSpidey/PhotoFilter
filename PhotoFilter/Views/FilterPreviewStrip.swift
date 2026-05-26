import SwiftUI

// MARK: - Custom ViewModifier

/// Applies the shared visual treatment to every filter thumbnail cell.
struct FilterThumbnailStyle: ViewModifier {
    let isSelected: Bool

    func body(content: Content) -> some View {
        content
            .frame(width: 72, height: 72)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(
                        isSelected ? Color.accentColor : Color.clear,
                        lineWidth: 3
                    )
            )
            .shadow(color: .black.opacity(0.35), radius: 5, x: 0, y: 2)
            .scaleEffect(isSelected ? 1.07 : 1.0)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: isSelected)
    }
}

extension View {
    func filterThumbnailStyle(isSelected: Bool) -> some View {
        modifier(FilterThumbnailStyle(isSelected: isSelected))
    }
}

// MARK: - Filter Preview Strip

/// Horizontally scrollable row of filter thumbnails shown at the bottom of the editor.
struct FilterPreviewStrip: View {
    @ObservedObject var viewModel: PhotoEditorViewModel

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 14) {
                ForEach(PhotoFilter.allCases) { filter in
                    FilterThumbnailCell(
                        filter: filter,
                        image: viewModel.filterPreviews[filter],
                        isSelected: viewModel.parameters.selectedFilter == filter
                    )
                    .onTapGesture {
                        viewModel.commit { $0 = FilterParameters.defaults(for: filter) }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
        }
        .background(.ultraThinMaterial)
    }
}

// MARK: - Thumbnail Cell

private struct FilterThumbnailCell: View {
    let filter: PhotoFilter
    let image: UIImage?
    let isSelected: Bool

    var body: some View {
        VStack(spacing: 6) {
            thumbnailImage
                .filterThumbnailStyle(isSelected: isSelected)

            Text(filter.rawValue)
                .font(.caption2)
                .fontWeight(isSelected ? .semibold : .regular)
                .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                .animation(.easeInOut(duration: 0.15), value: isSelected)
        }
    }

    @ViewBuilder
    private var thumbnailImage: some View {
        if let image {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
        } else {
            ZStack {
                Color.gray.opacity(0.25)
                Image(systemName: filter.systemIcon)
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
