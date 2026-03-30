import AppKit
import UniformTypeIdentifiers

@MainActor
final class DragDropWindowController: NSWindowController {
    private let titleLabel = NSTextField(labelWithString: "Copy a URL to prepare a draggable download")
    private let detailLabel = NSTextField(labelWithString: "Drag the file card below into Finder or onto the Desktop.")
    private let dragView = DownloadDragView()

    init() {
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 220),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        panel.title = "CopyIt"
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.center()

        super.init(window: panel)
        setupUI()
        update(url: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(url: URL?) {
        dragView.sourceURL = url

        if let url {
            let filename = suggestedFilename(for: url)
            titleLabel.stringValue = filename
            detailLabel.stringValue = "Drag this item into Finder or onto the Desktop to start downloading."
        } else {
            titleLabel.stringValue = "Copy a URL to prepare a draggable download"
            detailLabel.stringValue = "The latest copied http/https URL will appear here."
        }
    }

    private func setupUI() {
        guard let contentView = window?.contentView else { return }

        titleLabel.font = .systemFont(ofSize: 18, weight: .semibold)
        titleLabel.lineBreakMode = .byTruncatingMiddle

        detailLabel.textColor = .secondaryLabelColor
        detailLabel.maximumNumberOfLines = 2
        detailLabel.lineBreakMode = .byWordWrapping

        let stackView = NSStackView(views: [titleLabel, detailLabel, dragView])
        stackView.orientation = .vertical
        stackView.spacing = 14
        stackView.translatesAutoresizingMaskIntoConstraints = false

        contentView.addSubview(stackView)
        NSLayoutConstraint.activate([
            stackView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 20),
            stackView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -20),
            stackView.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 24),
            stackView.bottomAnchor.constraint(lessThanOrEqualTo: contentView.bottomAnchor, constant: -20),
            dragView.heightAnchor.constraint(equalToConstant: 92),
        ])
    }

    private func suggestedFilename(for url: URL) -> String {
        let lastPathComponent = url.lastPathComponent
        if !lastPathComponent.isEmpty {
            return lastPathComponent
        }

        let host = url.host?.replacingOccurrences(of: ".", with: "-") ?? "download"
        let pathExtension = UTType.data.preferredFilenameExtension ?? "bin"
        return "\(host).\(pathExtension)"
    }
}

@MainActor
private final class DownloadDragView: NSView, NSDraggingSource {
    var sourceURL: URL? {
        didSet {
            needsDisplay = true
            toolTip = sourceURL?.absoluteString
        }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        registerForDraggedTypes([])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func draw(_ dirtyRect: NSRect) {
        let bounds = self.bounds
        let isActive = sourceURL != nil

        NSColor.windowBackgroundColor.setFill()
        bounds.fill()

        let cardRect = bounds.insetBy(dx: 0, dy: 0)
        let backgroundColor = isActive
            ? NSColor.controlAccentColor.withAlphaComponent(0.12)
            : NSColor.quaternaryLabelColor.withAlphaComponent(0.12)
        let borderColor = isActive ? NSColor.controlAccentColor : NSColor.quaternaryLabelColor
        let card = NSBezierPath(roundedRect: cardRect, xRadius: 16, yRadius: 16)
        backgroundColor.setFill()
        card.fill()
        borderColor.withAlphaComponent(0.5).setStroke()
        card.lineWidth = 1
        card.stroke()

        let iconConfig = NSImage.SymbolConfiguration(pointSize: 24, weight: .medium)
        let iconName = isActive ? "arrow.down.doc.fill" : "doc.badge.plus"
        let icon = NSImage(systemSymbolName: iconName, accessibilityDescription: nil)?
            .withSymbolConfiguration(iconConfig)
        icon?.isTemplate = true
        let iconRect = NSRect(x: 20, y: bounds.midY - 16, width: 32, height: 32)
        icon?.draw(in: iconRect)

        let title = sourceURL.map(Self.suggestedFilename(for:)) ?? "No URL prepared yet"
        let subtitle = sourceURL == nil
            ? "Copy an http or https URL, then drag from here."
            : "Drag to Finder or the Desktop to download."

        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 14, weight: .semibold),
            .foregroundColor: NSColor.labelColor,
        ]
        let subtitleAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12),
            .foregroundColor: NSColor.secondaryLabelColor,
        ]

        title.draw(in: NSRect(x: 64, y: bounds.midY + 4, width: bounds.width - 84, height: 20), withAttributes: titleAttrs)
        subtitle.draw(in: NSRect(x: 64, y: bounds.midY - 18, width: bounds.width - 84, height: 18), withAttributes: subtitleAttrs)
    }

    override func mouseDown(with event: NSEvent) {
        guard sourceURL != nil else {
            NSSound.beep()
            return
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let sourceURL else { return }

        let provider = makeFilePromiseProvider(for: sourceURL)
        let draggingItem = NSDraggingItem(pasteboardWriter: provider)
        let draggingFrame = bounds.insetBy(dx: 8, dy: 8)
        draggingItem.setDraggingFrame(draggingFrame, contents: dragPreviewImage())
        beginDraggingSession(with: [draggingItem], event: event, source: self)
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        .copy
    }

    func ignoreModifierKeys(for session: NSDraggingSession) -> Bool {
        true
    }

    private func dragPreviewImage() -> NSImage {
        let image = NSImage(size: bounds.size)
        image.lockFocus()
        draw(bounds)
        image.unlockFocus()
        return image
    }

    private func makeFilePromiseProvider(for url: URL) -> NSFilePromiseProvider {
        let delegate = FilePromiseDownloadDelegate(sourceURL: url)
        let provider = NSFilePromiseProvider(
            fileType: Self.fileType(for: url),
            delegate: delegate
        )
        FilePromiseDelegateRetainer.retain(delegate, for: provider)
        return provider
    }

    private static func suggestedFilename(for url: URL) -> String {
        let lastPathComponent = url.lastPathComponent
        if !lastPathComponent.isEmpty {
            return lastPathComponent
        }

        let host = url.host?.replacingOccurrences(of: ".", with: "-") ?? "download"
        return "\(host).bin"
    }

    private static func fileType(for url: URL) -> String {
        let pathExtension = url.pathExtension
        if let type = UTType(filenameExtension: pathExtension) {
            return type.identifier
        }
        return UTType.data.identifier
    }
}

@MainActor
private enum FilePromiseDelegateRetainer {
    private static var associationKey: UInt8 = 0

    static func retain(_ delegate: FilePromiseDownloadDelegate, for provider: NSFilePromiseProvider) {
        objc_setAssociatedObject(
            provider,
            &associationKey,
            delegate,
            .OBJC_ASSOCIATION_RETAIN_NONATOMIC
        )
    }
}
