import AppKit
import ScreenSaver

final class ArenaFrameScreensaverView: ScreenSaverView {
    private let bottomImageView = NSImageView()
    private let topImageView = NSImageView()
    private let captionField = NSTextField(labelWithString: "")

    private var configController: ConfigureSheetController?

    private var slides: [ArenaSlide] = []
    private var order: [Int] = []
    private var orderIndex = 0

    private var lastTick = CFAbsoluteTimeGetCurrent()
    private var dwellRemaining: Double = 0
    private var crossfadeProgress: CGFloat = 0
    private let crossfadeDuration: CGFloat = 1.35

    private var isLoading = true
    private var statusMessage = "Loading Are.na…"

    private var loadTask: Task<Void, Never>?

    private var isCrossfading = false
    private var isPreparingNext = false

    override init?(frame: NSRect, isPreview: Bool) {
        super.init(frame: frame, isPreview: isPreview)
        animationTimeInterval = 1.0 / 60.0
        commonInit()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        commonInit()
    }

    private func commonInit() {
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor

        for v in [bottomImageView, topImageView] {
            v.imageScaling = .scaleProportionallyUpOrDown
            v.imageAlignment = .alignCenter
            v.wantsLayer = true
        }
        topImageView.alphaValue = 0

        captionField.textColor = .white
        captionField.font = .systemFont(ofSize: isPreview ? 10 : 14, weight: .medium)
        captionField.backgroundColor = NSColor.black.withAlphaComponent(0.35)
        captionField.isBezeled = false
        captionField.isBordered = false
        captionField.alignment = .center
        captionField.isHidden = true

        addSubview(bottomImageView)
        addSubview(topImageView)
        addSubview(captionField)

        autoresizingMask = [.width, .height]
    }

    override var hasConfigureSheet: Bool { true }

    override var configureSheet: NSWindow? {
        if configController == nil {
            configController = ConfigureSheetController()
        } else {
            configController?.reloadFromDefaults()
        }
        return configController?.window
    }

    override func startAnimation() {
        super.startAnimation()
        lastTick = CFAbsoluteTimeGetCurrent()
        restartSlideshow()
    }

    override func stopAnimation() {
        super.stopAnimation()
        loadTask?.cancel()
        loadTask = nil
    }

    override func layout() {
        super.layout()
        let inset: CGFloat = isPreview ? 6 : 28
        let imageRect = bounds.insetBy(dx: inset, dy: inset)
        bottomImageView.frame = imageRect
        topImageView.frame = imageRect

        let captionHeight: CGFloat = isPreview ? 22 : 36
        captionField.frame = NSRect(
            x: inset,
            y: inset * 0.35,
            width: bounds.width - inset * 2,
            height: captionHeight
        )
    }

    override func animateOneFrame() {
        let now = CFAbsoluteTimeGetCurrent()
        let dt = max(0, now - lastTick)
        lastTick = now

        if isLoading { return }

        if isCrossfading {
            crossfadeProgress += CGFloat(dt) / crossfadeDuration
            if crossfadeProgress >= 1 {
                topImageView.alphaValue = 1
                finishCrossfade()
            } else {
                topImageView.alphaValue = CGFloat(smoothstep(Double(crossfadeProgress)))
            }
            return
        }

        dwellRemaining -= dt
        if dwellRemaining <= 0, !slides.isEmpty, !isPreparingNext {
            beginCrossfadeToNext()
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        if isLoading {
            drawCentered(text: statusMessage, color: .lightGray)
            return
        }
        if slides.isEmpty {
            drawCentered(text: statusMessage, color: .lightGray)
        }

        let inset: CGFloat = isPreview ? 6 : 28
        NSColor.white.withAlphaComponent(0.22).setStroke()
        let border = NSBezierPath(rect: bounds.insetBy(dx: inset * 0.35, dy: inset * 0.35))
        border.lineWidth = isPreview ? 1 : 2
        border.stroke()
    }

    private func drawCentered(text: String, color: NSColor) {
        let attrs: [NSAttributedString.Key: Any] = [
            .foregroundColor: color,
            .font: NSFont.systemFont(ofSize: isPreview ? 11 : 18, weight: .regular),
        ]
        let s = NSAttributedString(string: text, attributes: attrs)
        let sz = s.size()
        let origin = NSPoint(x: (bounds.width - sz.width) / 2, y: (bounds.height - sz.height) / 2)
        s.draw(at: origin)
    }

    private func restartSlideshow() {
        loadTask?.cancel()
        slides = []
        order = []
        orderIndex = 0
        isLoading = true
        isCrossfading = false
        isPreparingNext = false
        crossfadeProgress = 0
        bottomImageView.image = nil
        topImageView.image = nil
        topImageView.alphaValue = 0
        captionField.isHidden = true
        statusMessage = "Loading Are.na…"

        let preview = isPreview
        loadTask = Task { [weak self] in
            guard let self else { return }
            var settings = AppSettings()
            let slug = settings.channelSlug
            let token = KeychainHelper.loadToken()
            let quality = settings.imageQuality
            do {
                let fetched = try await ArenaClient.fetchAllSlides(
                    channelSlug: slug,
                    accessToken: token,
                    quality: quality
                )
                if Task.isCancelled { return }
                await MainActor.run {
                    self.applyLoadedSlides(fetched, settings: settings, preview: preview)
                }
            } catch {
                if Task.isCancelled { return }
                await MainActor.run {
                    self.isLoading = false
                    self.slides = []
                    self.statusMessage = "Can’t load channel.\n\(error.localizedDescription)"
                    self.setNeedsDisplay(self.bounds)
                }
            }
        }
    }

    private func applyLoadedSlides(_ fetched: [ArenaSlide], settings: AppSettings, preview: Bool) {
        slides = fetched
        if slides.isEmpty {
            isLoading = false
            statusMessage = "No images in this channel."
            setNeedsDisplay(bounds)
            return
        }

        order = Array(slides.indices)
        if settings.shuffle {
            order.shuffle()
        }
        orderIndex = 0

        isLoading = false
        statusMessage = ""
        setNeedsDisplay(bounds)

        let dwell = preview ? min(settings.dwellSeconds, 4) : settings.dwellSeconds
        dwellRemaining = dwell

        Task { await self.presentInitialSlide(settings: settings) }
    }

    private func presentInitialSlide(settings: AppSettings) async {
        guard !slides.isEmpty, !order.isEmpty else { return }
        let slide = slides[order[0]]
        do {
            let img = try await ImageCache.shared.image(for: slide.imageURL)
            await MainActor.run {
                self.bottomImageView.image = img
                self.updateCaption(slide: slide, settings: settings)
            }
        } catch {
            await MainActor.run {
                self.statusMessage = "Image failed to load.\n\(error.localizedDescription)"
                self.setNeedsDisplay(self.bounds)
            }
        }
    }

    private func updateCaption(slide: ArenaSlide, settings: AppSettings) {
        guard settings.showCaption, let t = slide.title?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else {
            captionField.isHidden = true
            return
        }
        captionField.stringValue = t
        captionField.isHidden = false
    }

    private func beginCrossfadeToNext() {
        guard slides.count > 1 else {
            dwellRemaining = effectiveDwell()
            return
        }
        guard !isPreparingNext, !isCrossfading else { return }

        isPreparingNext = true
        dwellRemaining = .infinity

        let nextIdxInOrder = (orderIndex + 1) % order.count
        let slide = slides[order[nextIdxInOrder]]
        let settings = AppSettings()

        Task { [weak self] in
            guard let self else { return }
            do {
                let img = try await ImageCache.shared.image(for: slide.imageURL)
                await MainActor.run {
                    self.topImageView.image = img
                    self.topImageView.alphaValue = 0
                    self.isPreparingNext = false
                    self.isCrossfading = true
                    self.crossfadeProgress = 0
                    self.updateCaption(slide: slide, settings: settings)
                }
            } catch {
                await MainActor.run {
                    self.isPreparingNext = false
                    self.dwellRemaining = self.effectiveDwell()
                }
            }
        }
    }

    private func finishCrossfade() {
        bottomImageView.image = topImageView.image
        topImageView.image = nil
        topImageView.alphaValue = 0
        isCrossfading = false
        crossfadeProgress = 0
        orderIndex = (orderIndex + 1) % order.count
        dwellRemaining = effectiveDwell()
    }

    private func effectiveDwell() -> Double {
        var settings = AppSettings()
        let base = settings.dwellSeconds
        return isPreview ? min(base, 4) : base
    }
}

private func smoothstep(_ t: Double) -> Double {
    let x = min(1, max(0, t))
    return x * x * (3 - 2 * x)
}
