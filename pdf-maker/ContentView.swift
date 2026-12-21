//
//  ContentView.swift
//  pdf-maker
//
//  Created by Aayush Poudel on 21/12/2026.
//
import SwiftUI
import PhotosUI
import PDFKit
import AVFoundation
import ImageIO
import UniformTypeIdentifiers

struct ContentView: View {
    @State private var picked: [PhotosPickerItem] = []
    @State private var pdfURL: URL?
    @State private var isWorking = false
    @State private var errorMessage: String?
    @State private var exportFile: PDFFile?
    @State private var isSaving = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                if let pdfURL {
                    PDFPreview(url: pdfURL)
                    HStack {
                        Button("Save PDF") { save(pdfURL) }
                            .buttonStyle(.borderedProminent)
                        ShareLink("Share", item: pdfURL)
                            .buttonStyle(.bordered)
                    }
                } else if isWorking {
                    ProgressView("Making your PDF…")
                        .frame(maxHeight: .infinity)
                } else {
                    ContentUnavailableView(
                        "No PDF yet",
                        systemImage: "doc.badge.plus",
                        description: Text("Choose photos in the order you want the pages.")
                    )
                }

                if let errorMessage {
                    Text(errorMessage).foregroundStyle(.red)
                }

                PhotosPicker("Choose photos",
                             selection: $picked,
                             selectionBehavior: .ordered,
                             matching: .images)
                    .buttonStyle(.bordered)
            }
            .padding()
            .navigationTitle("PDF Maker")
            .task(id: picked) { await makePDF() }
            .fileExporter(isPresented: $isSaving,
                          document: exportFile,
                          contentType: .pdf,
                          defaultFilename: "MyDocument") { result in
                if case .failure = result {
                    errorMessage = "The PDF couldn't be saved. Try another folder."
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 450, minHeight: 550)
        #endif
    }

    private func save(_ url: URL) {
        guard let data = try? Data(contentsOf: url) else {
            errorMessage = "The PDF couldn't be read. Choose your photos again."
            return
        }
        exportFile = PDFFile(data: data)
        isSaving = true
    }

    private func makePDF() async {
        pdfURL = nil
        errorMessage = nil
        guard !picked.isEmpty else { return }
        isWorking = true

        var images: [CGImage] = []
        for item in picked {
            if let data = try? await item.loadTransferable(type: Data.self),
               let image = loadImage(data) {
                images.append(image)
            }
        }
        if Task.isCancelled { return }
        isWorking = false

        guard images.count == picked.count else {
            errorMessage = "Some photos couldn't be loaded. Choose them again."
            return
        }

        // A4 size in points
        var page = CGRect(x: 0, y: 0, width: 595, height: 842)
        let url = URL.temporaryDirectory.appending(path: "MyDocument.pdf")

        guard let context = CGContext(url as CFURL, mediaBox: &page, nil) else {
            errorMessage = "The PDF couldn't be made. Free up some storage and try again."
            return
        }
        for image in images {
            context.beginPDFPage(nil)
            let size = CGSize(width: image.width, height: image.height)
            let area = page.insetBy(dx: 24, dy: 24)
            context.draw(image, in: AVMakeRect(aspectRatio: size, insideRect: area))
            context.endPDFPage()
        }
        context.closePDF()
        pdfURL = url
    }

    // Works on both platforms, keeps photos upright and limits their size
    private func loadImage(_ data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 2400
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}

nonisolated struct PDFFile: FileDocument {
    static var readableContentTypes: [UTType] { [.pdf] }
    var data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

#if os(macOS)
struct PDFPreview: NSViewRepresentable {
    let url: URL

    func makeNSView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.document = PDFDocument(url: url)
        return view
    }

    func updateNSView(_ view: PDFView, context: Context) {}
}
#else
struct PDFPreview: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.document = PDFDocument(url: url)
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {}
}
#endif

#Preview {
    ContentView()
}


