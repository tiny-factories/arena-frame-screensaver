import AppKit
import ScreenSaver

/// `NSWindowController` is `NSResponder`; `@objcMembers` keeps AppKit target/action dispatch reliable for OK/Cancel.
@objcMembers
final class ConfigureSheetController: NSWindowController, NSWindowDelegate {
    private let slugField = NSTextField(string: "")
    private let tokenField = NSSecureTextField(string: "")
    private let dwellSlider = NSSlider()
    private let dwellLabel = NSTextField(labelWithString: "")
    private let shuffleCheckbox = NSButton(checkboxWithTitle: "Shuffle order", target: nil, action: nil)
    private let captionCheckbox = NSButton(checkboxWithTitle: "Show caption", target: nil, action: nil)
    private let qualityPopup = NSPopUpButton()

    init() {
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 460, height: 300))
        let window = NSWindow(
            contentRect: root.frame,
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "Are.na Frame Screensaver"
        window.contentView = root
        window.isReleasedWhenClosed = false
        super.init(window: window)
        window.delegate = self
        layout(in: root)
        reloadFromDefaults()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func layout(in root: NSView) {
        func label(_ text: String) -> NSTextField {
            let f = NSTextField(labelWithString: text)
            f.font = .systemFont(ofSize: 11, weight: .semibold)
            return f
        }

        slugField.placeholderString = "e.g. arena-influences or paste channel URL"
        slugField.cell?.lineBreakMode = .byTruncatingTail

        tokenField.placeholderString = "From are.na/settings — stored in Keychain"

        dwellSlider.minValue = 3
        dwellSlider.maxValue = 120
        dwellSlider.target = self
        dwellSlider.action = #selector(dwellChanged)

        dwellLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        dwellLabel.alignment = .right

        qualityPopup.removeAllItems()
        for q in ImageQuality.allCases {
            qualityPopup.addItem(withTitle: q.displayName)
            qualityPopup.lastItem?.representedObject = q.rawValue
        }

        let dwellRow = NSStackView(views: [dwellSlider, dwellLabel])
        dwellRow.orientation = .horizontal
        dwellRow.spacing = 12
        dwellRow.alignment = .centerY
        dwellSlider.widthAnchor.constraint(equalToConstant: 280).isActive = true

        let ok = NSButton(title: "OK", target: self, action: #selector(okTapped))
        ok.keyEquivalent = "\r"
        let cancel = NSButton(title: "Cancel", target: self, action: #selector(cancelTapped))
        cancel.keyEquivalent = "\u{1b}"

        let buttonSpacer = NSView()
        buttonSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let buttons = NSStackView(views: [buttonSpacer, cancel, ok])
        buttons.orientation = .horizontal
        buttons.alignment = .centerY
        buttons.spacing = 12

        let sep = NSBox()
        sep.boxType = .separator

        let stack = NSStackView(views: [
            label("Channel slug or Are.na URL"),
            slugField,
            label("Access token (optional, for private channels)"),
            tokenField,
            label("Seconds per image"),
            dwellRow,
            shuffleCheckbox,
            captionCheckbox,
            label("Image quality"),
            qualityPopup,
            sep,
            buttons,
        ])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -20),
            stack.topAnchor.constraint(equalTo: root.topAnchor, constant: 20),
            slugField.widthAnchor.constraint(equalTo: stack.widthAnchor),
            tokenField.widthAnchor.constraint(equalTo: stack.widthAnchor),
            qualityPopup.widthAnchor.constraint(equalToConstant: 240),
            buttons.leadingAnchor.constraint(equalTo: stack.leadingAnchor),
            buttons.trailingAnchor.constraint(equalTo: stack.trailingAnchor),
        ])

        updateDwellLabel()
    }

    func dwellChanged() {
        updateDwellLabel()
    }

    private func updateDwellLabel() {
        let v = Int(round(dwellSlider.doubleValue))
        dwellLabel.stringValue = "\(v)s"
    }

    func reloadFromDefaults() {
        let s = AppSettings()
        slugField.stringValue = s.channelSlug
        tokenField.stringValue = KeychainHelper.loadToken() ?? ""
        dwellSlider.doubleValue = s.dwellSeconds
        shuffleCheckbox.state = s.shuffle ? .on : .off
        captionCheckbox.state = s.showCaption ? .on : .off
        if let idx = ImageQuality.allCases.firstIndex(of: s.imageQuality) {
            qualityPopup.selectItem(at: idx)
        }
        updateDwellLabel()
    }

    func applyToDefaults() {
        var s = AppSettings()
        s.channelSlug = slugField.stringValue
        s.dwellSeconds = dwellSlider.doubleValue
        s.shuffle = shuffleCheckbox.state == .on
        s.showCaption = captionCheckbox.state == .on
        if let raw = qualityPopup.selectedItem?.representedObject as? String,
           let q = ImageQuality(rawValue: raw)
        {
            s.imageQuality = q
        }
        KeychainHelper.saveToken(tokenField.stringValue)
        AppSettings.flushIfNeeded()
    }

    func okTapped() {
        applyToDefaults()
        dismissConfiguration(returnCode: .OK)
    }

    func cancelTapped() {
        reloadFromDefaults()
        dismissConfiguration(returnCode: .cancel)
    }

    /// Screen Settings presents this window modally. Dismiss **synchronously** on the main thread so `stopModal` pairs with the host’s `runModal` / sheet.
    private func dismissConfiguration(returnCode: NSApplication.ModalResponse) {
        guard let w = window else { return }

        if let parent = w.sheetParent {
            parent.endSheet(w, returnCode: returnCode)
            return
        }

        NSApp.activate(ignoringOtherApps: true)

        // `runModal(for:)` — stop the loop, then hide. Order matters for some hosts.
        NSApp.stopModal(withCode: returnCode)
        w.orderOut(nil)
        w.close()
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        true
    }
}
