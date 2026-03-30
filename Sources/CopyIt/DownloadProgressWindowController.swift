import AppKit

@MainActor
final class DownloadProgressWindowController: NSWindowController {
    private let titleLabel = NSTextField(labelWithString: "Preparing download…")
    private let detailLabel = NSTextField(labelWithString: "")
    private let progressIndicator = NSProgressIndicator()

    init() {
        let contentRect = NSRect(x: 0, y: 0, width: 360, height: 130)
        let panel = NSPanel(
            contentRect: contentRect,
            styleMask: [.titled, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        panel.title = "CopyIt"
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.center()
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.standardWindowButton(.zoomButton)?.isHidden = true
        panel.standardWindowButton(.miniaturizeButton)?.isHidden = true

        super.init(window: panel)
        setupUI()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show(filename: String) {
        titleLabel.stringValue = "Downloading \(filename)"
        detailLabel.stringValue = "Waiting for transfer progress…"
        progressIndicator.isIndeterminate = false
        progressIndicator.doubleValue = 0
        window?.center()
        showWindow(nil)
        window?.orderFrontRegardless()
    }

    func updateProgress(_ progress: Double?) {
        guard let progress else {
            progressIndicator.isIndeterminate = true
            progressIndicator.startAnimation(nil)
            detailLabel.stringValue = "Downloading…"
            return
        }

        if progressIndicator.isIndeterminate {
            progressIndicator.stopAnimation(nil)
            progressIndicator.isIndeterminate = false
        }

        progressIndicator.doubleValue = progress * 100
        detailLabel.stringValue = "\(Int(progress * 100))%"
    }

    func finish(with result: Result<Void, Error>) {
        switch result {
        case .success:
            progressIndicator.doubleValue = 100
            detailLabel.stringValue = "Download complete"
        case .failure(let error):
            detailLabel.stringValue = error.localizedDescription
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            self?.close()
        }
    }

    private func setupUI() {
        guard let contentView = window?.contentView else { return }

        let stackView = NSStackView()
        stackView.orientation = .vertical
        stackView.spacing = 10
        stackView.translatesAutoresizingMaskIntoConstraints = false

        titleLabel.font = .systemFont(ofSize: 15, weight: .semibold)
        detailLabel.textColor = .secondaryLabelColor
        detailLabel.lineBreakMode = .byTruncatingMiddle

        progressIndicator.minValue = 0
        progressIndicator.maxValue = 100
        progressIndicator.isIndeterminate = false
        progressIndicator.controlSize = .regular

        stackView.addArrangedSubview(titleLabel)
        stackView.addArrangedSubview(detailLabel)
        stackView.addArrangedSubview(progressIndicator)
        contentView.addSubview(stackView)

        NSLayoutConstraint.activate([
            stackView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 20),
            stackView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -20),
            stackView.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
        ])
    }
}

@MainActor
final class ProgressWindowCenter {
    static let shared = ProgressWindowCenter()

    private var controllers: [UUID: DownloadProgressWindowController] = [:]

    private init() {}

    func show(id: UUID, filename: String) {
        let controller = DownloadProgressWindowController()
        controllers[id] = controller
        controller.show(filename: filename)
    }

    func update(id: UUID, progress: Double?) {
        controllers[id]?.updateProgress(progress)
    }

    func finish(id: UUID, result: Result<Void, Error>) {
        controllers[id]?.finish(with: result)
        controllers[id] = nil
    }
}
