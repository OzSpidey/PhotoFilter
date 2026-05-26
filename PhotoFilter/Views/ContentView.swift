import SwiftUI
import PhotosUI

struct ContentView: View {
    @StateObject private var viewModel = PhotoEditorViewModel()

    @State private var selectedItem: PhotosPickerItem?
    @State private var showControlPanel = true

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                Color.black.ignoresSafeArea()
                photoCanvas
                editorOverlay
            }
            .navigationTitle("PhotoFilter")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbarBackground(Color.black.opacity(0.75), for: .navigationBar)
            .toolbar { toolbarContent }
            .onChange(of: selectedItem) { _, item in loadPhoto(from: item) }
            .overlay(alignment: .top) { saveToast }
            .alert("Save Failed", isPresented: .init(
                get: { viewModel.saveError != nil },
                set: { if !$0 { viewModel.saveError = nil } }
            )) {
                Button("OK", role: .cancel) { viewModel.saveError = nil }
            } message: {
                Text(viewModel.saveError?.localizedDescription ?? "")
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: - Sub-Views

    @ViewBuilder
    private var photoCanvas: some View {
        if let image = viewModel.renderedImage ?? viewModel.sourceImage {
            GeometryReader { geo in
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(width: geo.size.width, height: geo.size.height)
                    .overlay(alignment: .center) {
                        if viewModel.isRendering {
                            ProgressView()
                                .tint(.white)
                                .scaleEffect(1.4)
                                .padding(14)
                                .background(.ultraThinMaterial, in: Circle())
                        }
                    }
            }
        } else {
            emptyState
        }
    }

    @ViewBuilder
    private var editorOverlay: some View {
        if viewModel.sourceImage != nil {
            VStack(spacing: 0) {
                if showControlPanel {
                    FilterControlPanel(viewModel: viewModel)
                        .frame(maxHeight: 180)
                        .padding(.horizontal, 12)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                FilterPreviewStrip(viewModel: viewModel)
            }
            .animation(.spring(response: 0.3, dampingFraction: 0.75), value: showControlPanel)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 22) {
            Image(systemName: "photo.stack.fill")
                .font(.system(size: 64))
                .foregroundStyle(.white.opacity(0.45))

            Text("Select a Photo to Begin")
                .font(.title3.weight(.medium))
                .foregroundStyle(.white.opacity(0.65))

            PhotosPicker(selection: $selectedItem, matching: .images) {
                Label("Choose Photo", systemImage: "photo.on.rectangle")
                    .font(.headline)
                    .padding(.horizontal, 26)
                    .padding(.vertical, 13)
                    .background(Color.accentColor)
                    .foregroundStyle(.white)
                    .clipShape(Capsule())
            }
        }
    }

    @ViewBuilder
    private var saveToast: some View {
        if viewModel.showSaveSuccess {
            HStack(spacing: 8) {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                Text("Saved to Camera Roll").font(.subheadline.weight(.medium))
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(.ultraThinMaterial, in: Capsule())
            .padding(.top, 8)
            .transition(.move(edge: .top).combined(with: .opacity))
            .onAppear {
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
                    withAnimation { viewModel.showSaveSuccess = false }
                }
            }
        }
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            PhotosPicker(selection: $selectedItem, matching: .images) {
                Label("Photo", systemImage: "photo.on.rectangle")
                    .foregroundStyle(.white)
            }
        }

        if viewModel.sourceImage != nil {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    withAnimation { showControlPanel.toggle() }
                } label: {
                    Image(systemName: showControlPanel ? "slider.horizontal.3"
                                                       : "slider.horizontal.below.rectangle")
                    .foregroundStyle(.white)
                }

                Button { viewModel.undo() } label: {
                    Image(systemName: "arrow.uturn.backward")
                        .foregroundStyle(viewModel.canUndo ? .white : .white.opacity(0.3))
                }
                .disabled(!viewModel.canUndo)

                Button { viewModel.redo() } label: {
                    Image(systemName: "arrow.uturn.forward")
                        .foregroundStyle(viewModel.canRedo ? .white : .white.opacity(0.3))
                }
                .disabled(!viewModel.canRedo)

                Button { viewModel.saveToPhotoLibrary() } label: {
                    Image(systemName: "square.and.arrow.down")
                        .foregroundStyle(.white)
                }
            }
        }
    }

    // MARK: - Helpers

    private func loadPhoto(from item: PhotosPickerItem?) {
        guard let item else { return }
        Task {
            guard let data  = try? await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: data) else { return }
            viewModel.loadImage(image)
        }
    }
}
