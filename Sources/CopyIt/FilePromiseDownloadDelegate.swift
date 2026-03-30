import AppKit
import Foundation

final class FilePromiseDownloadDelegate: NSObject, NSFilePromiseProviderDelegate {
    private let sourceURL: URL
    private let suggestedFilename: String
    private var activeDownload: RemoteFileDownload?

    init(sourceURL: URL) {
        self.sourceURL = sourceURL
        self.suggestedFilename = Self.filename(for: sourceURL)
        super.init()
    }

    func filePromiseProvider(_ filePromiseProvider: NSFilePromiseProvider, fileNameForType fileType: String) -> String {
        suggestedFilename
    }

    func filePromiseProvider(
        _ filePromiseProvider: NSFilePromiseProvider,
        writePromiseTo url: URL,
        completionHandler: @escaping (Error?) -> Void
    ) {
        let destinationURL = resolvedDestinationURL(for: url)
        let download = RemoteFileDownload(
            sourceURL: sourceURL,
            destinationURL: destinationURL
        )
        activeDownload = download

        let progressID = UUID()
        let filename = suggestedFilename

        Task { @MainActor in
            ProgressWindowCenter.shared.show(id: progressID, filename: filename)
        }

        download.onProgress = { progress in
            Task { @MainActor in
                ProgressWindowCenter.shared.update(id: progressID, progress: progress)
            }
        }

        download.onCompletion = { [weak self] error in
            Task { @MainActor in
                if let error {
                    ProgressWindowCenter.shared.finish(id: progressID, result: .failure(error))
                } else {
                    ProgressWindowCenter.shared.finish(id: progressID, result: .success(()))
                }
            }
            self?.activeDownload = nil
            completionHandler(error)
        }

        download.start()
    }

    func operationQueue(for filePromiseProvider: NSFilePromiseProvider) -> OperationQueue {
        let queue = OperationQueue()
        queue.name = "copyit.file-promise"
        queue.maxConcurrentOperationCount = 1
        return queue
    }

    private func resolvedDestinationURL(for url: URL) -> URL {
        if url.hasDirectoryPath {
            return url.appendingPathComponent(suggestedFilename)
        }
        return url
    }

    private static func filename(for url: URL) -> String {
        let lastPathComponent = url.lastPathComponent
        if !lastPathComponent.isEmpty {
            return lastPathComponent
        }

        let host = url.host?.replacingOccurrences(of: ".", with: "-") ?? "download"
        return "\(host).bin"
    }
}
