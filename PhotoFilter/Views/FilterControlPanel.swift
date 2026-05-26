import SwiftUI

// MARK: - Filter Control Panel

/// Slide-up panel containing per-filter sliders.
struct FilterControlPanel: View {
    @ObservedObject var viewModel: PhotoEditorViewModel

    var body: some View {
        VStack(spacing: 0) {
            dragIndicator
            filterControls
                .padding(.horizontal, 20)
                .padding(.bottom, 16)
        }
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var dragIndicator: some View {
        Capsule()
            .fill(Color.secondary.opacity(0.4))
            .frame(width: 36, height: 4)
            .padding(.top, 8)
            .padding(.bottom, 14)
    }

    @ViewBuilder
    private var filterControls: some View {
        switch viewModel.parameters.selectedFilter {
        case .original:
            emptyState

        case .brightness:
            SliderRow(
                label: "Brightness", icon: "sun.max.fill",
                value: Binding(
                    get: { Double(viewModel.parameters.brightness) },
                    set: { viewModel.updateLive { $0.brightness = Float($1) } }
                ),
                range: -1.0...1.0, defaultValue: 0,
                onEditingChanged: sliderEditHandler
            )

        case .contrast:
            SliderRow(
                label: "Contrast", icon: "circle.lefthalf.filled",
                value: Binding(
                    get: { Double(viewModel.parameters.contrast) },
                    set: { viewModel.updateLive { $0.contrast = Float($1) } }
                ),
                range: 0.25...4.0, defaultValue: 1.0,
                onEditingChanged: sliderEditHandler
            )

        case .saturation:
            SliderRow(
                label: "Saturation", icon: "paintpalette.fill",
                value: Binding(
                    get: { Double(viewModel.parameters.saturation) },
                    set: { viewModel.updateLive { $0.saturation = Float($1) } }
                ),
                range: 0.0...4.0, defaultValue: 1.0,
                onEditingChanged: sliderEditHandler
            )

        case .vignette:
            VStack(spacing: 18) {
                SliderRow(
                    label: "Intensity", icon: "camera.aperture",
                    value: Binding(
                        get: { Double(viewModel.parameters.vignetteIntensity) },
                        set: { viewModel.updateLive { $0.vignetteIntensity = Float($1) } }
                    ),
                    range: 0.0...2.0, defaultValue: 0.8,
                    onEditingChanged: sliderEditHandler
                )
                SliderRow(
                    label: "Radius", icon: "circle.dashed",
                    value: Binding(
                        get: { Double(viewModel.parameters.vignetteRadius) },
                        set: { viewModel.updateLive { $0.vignetteRadius = Float($1) } }
                    ),
                    range: 0.25...2.0, defaultValue: 1.5,
                    onEditingChanged: sliderEditHandler
                )
            }

        case .sepia:
            SliderRow(
                label: "Intensity", icon: "photo.artframe",
                value: Binding(
                    get: { Double(viewModel.parameters.sepiaIntensity) },
                    set: { viewModel.updateLive { $0.sepiaIntensity = Float($1) } }
                ),
                range: 0.0...1.0, defaultValue: 0.8,
                onEditingChanged: sliderEditHandler
            )
        }
    }

    private var emptyState: some View {
        Text("Select a filter below to adjust its settings")
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
    }

    /// Bridges SwiftUI's `onEditingChanged` bool into the ViewModel's coalesced-undo API.
    private func sliderEditHandler(editing: Bool) {
        if editing { viewModel.beginSliderEdit() }
        else       { viewModel.endSliderEdit()   }
    }
}

// MARK: - Slider Row

struct SliderRow: View {
    let label: String
    let icon: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let defaultValue: Double
    let onEditingChanged: (Bool) -> Void

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Label(label, systemImage: icon)
                    .font(.subheadline.weight(.medium))
                Spacer()
                Text(String(format: "%.2f", value))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(width: 42, alignment: .trailing)
            }
            HStack(spacing: 10) {
                Slider(value: $value, in: range, onEditingChanged: onEditingChanged)
                    .tint(.accentColor)

                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.65)) {
                        value = defaultValue
                    }
                    // A reset is an instant commit, not a drag.
                    onEditingChanged(true)
                    onEditingChanged(false)
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
    }
}
