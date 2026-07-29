import AppKit
import Foundation

// ---------------------------------------------------------------------------
// ConfigSheetController — tabbed preferences UI
// ---------------------------------------------------------------------------
// Three tabs: Template | Colors | Font
// Works correctly whether presented as a sheet (sheetParent set) or modally.
// ---------------------------------------------------------------------------

final class ConfigSheetController: NSWindowController {

    // Template
    private var templateButtons: [NSButton] = []
    private var selectedTemplate: SaverTemplate = PreferencesManager.shared.selectedTemplate

    // Gradient rows (4 stops)
    private var presetPopup:   NSPopUpButton!
    private var cycleCheckbox: NSButton!
    private var colorWells:    [NSColorWell] = []
    private var threshSliders: [NSSlider]    = []
    private var threshLabels:  [NSTextField] = []

    // Font color
    private var fontColorWell: NSColorWell!

    // Font selector
    private var filterButtons:   [NSButton]  = []
    private var fontTableView:   NSTableView!
    private var fontScrollView:  NSScrollView!
    private var downloadButton:  NSButton!
    private var downloadSpinner: NSProgressIndicator!
    private var statusLabel:     NSTextField!

    // State
    private var currentCategory: FontCategory    = PreferencesManager.shared.selectedFontCategory
    private var filteredFonts:   [GoogleFontEntry] = []
    private var selectedFontIdx: Int = 0

    // -----------------------------------------------------------------------
    convenience init() {
        // No close button — the screensaver host provides no close affordance,
        // and having one confuses dismiss (endSheet vs orderOut).
        let w = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 460, height: 480),
            styleMask:   [.titled],
            backing:     .buffered,
            defer:       false)
        w.title = "Reaction Diffusion — Preferences"
        w.isReleasedWhenClosed = false
        self.init(window: w)
        buildUI()
        loadCurrentPrefs()
    }

    // -----------------------------------------------------------------------
    // MARK: - UI Construction
    // -----------------------------------------------------------------------

    private func buildUI() {
        guard let content = window?.contentView else { return }

        // Tab view occupies everything except a 52 pt footer for OK / Cancel
        let tabView = NSTabView(frame: NSRect(x: 0, y: 52, width: 460, height: 420))
        tabView.autoresizingMask = [.width, .height]

        let templateItem = NSTabViewItem(identifier: "template")
        templateItem.label = "Template"
        templateItem.view  = buildTemplateTab()
        tabView.addTabViewItem(templateItem)

        let colorsItem = NSTabViewItem(identifier: "colors")
        colorsItem.label = "Colors"
        colorsItem.view  = buildColorsTab()
        tabView.addTabViewItem(colorsItem)

        let fontItem = NSTabViewItem(identifier: "font")
        fontItem.label = "Font"
        fontItem.view  = buildFontTab()
        tabView.addTabViewItem(fontItem)

        content.addSubview(tabView)

        // Footer separator
        let sep = NSBox(frame: NSRect(x: 0, y: 50, width: 460, height: 1))
        sep.boxType = .separator
        content.addSubview(sep)

        // OK / Cancel
        let okBtn = NSButton(frame: NSRect(x: 364, y: 13, width: 80, height: 28))
        okBtn.title          = "OK"
        okBtn.bezelStyle     = .rounded
        okBtn.keyEquivalent  = "\r"
        okBtn.target = self; okBtn.action = #selector(okTapped)
        content.addSubview(okBtn)

        let cancelBtn = NSButton(frame: NSRect(x: 276, y: 13, width: 80, height: 28))
        cancelBtn.title         = "Cancel"
        cancelBtn.bezelStyle    = .rounded
        cancelBtn.keyEquivalent = "\u{1b}"
        cancelBtn.target = self; cancelBtn.action = #selector(cancelTapped)
        content.addSubview(cancelBtn)
    }

    // -----------------------------------------------------------------------
    // MARK: - Tab content builders
    // -----------------------------------------------------------------------

    /// Tab 1: Template selection
    private func buildTemplateTab() -> NSView {
        let view = NSView()
        let innerH: CGFloat = 395
        var y = innerH - 12 - 20

        addSectionLabel("Theme", y: y, to: view)
        y -= 18
        addHintLabel("Choose a reaction-diffusion pattern. Clock themes optionally overlay a clock.", y: y - 14, to: view)
        y -= 44

        let templates: [(SaverTemplate, String)] = [
            (.digitalClock,     "Digital Clock"),
            (.analogClock,      "Analog Clock"),
            (.tiledRD,          "Tiled Waves"),
            (.cellularMembrane, "Cellular Membrane"),
            (.reactionWaves,    "Reaction Waves"),
        ]

        // Two rows of buttons: 3 on top, 2 on bottom
        for (i, (tmpl, title)) in templates.enumerated() {
            let col = i % 3; let row = i / 3
            let bx = 16 + CGFloat(col) * 146
            let by = y - CGFloat(row) * 34
            let btn = NSButton(frame: NSRect(x: bx, y: by, width: 136, height: 26))
            btn.title         = title
            btn.bezelStyle    = .rounded
            btn.setButtonType(.toggle)
            btn.state         = tmpl == selectedTemplate ? .on : .off
            btn.tag           = i
            btn.target        = self
            btn.action        = #selector(templateChanged(_:))
            view.addSubview(btn)
            templateButtons.append(btn)
        }

        y -= 80

        // Clock visibility toggle (only relevant for clock themes)
        let clockCheck = NSButton(checkboxWithTitle: "Show clock overlay",
                                  target: self, action: #selector(clockVisibleChanged(_:)))
        clockCheck.frame = NSRect(x: 16, y: y, width: 200, height: 22)
        clockCheck.state = PreferencesManager.shared.clockVisible ? .on : .off
        clockCheck.tag   = 99
        view.addSubview(clockCheck)

        addHintLabel("(Applies to Digital Clock and Analog Clock themes only)",
                     y: y - 22, to: view)

        return view
    }

    /// Tab 2: Gradient color stops + clock font color
    private func buildColorsTab() -> NSView {
        let view = NSView()
        let innerH: CGFloat = 395
        var y = innerH - 12 - 20

        addSectionLabel("Palette", y: y, to: view)
        y -= 18
        addHintLabel("Presets from the macOS Tahoe Macintosh wallpaper tints. Picking one fills in the four stops below.", y: y - 14, to: view)
        y -= 36

        let popup = NSPopUpButton(frame: NSRect(x: 16, y: y - 4, width: 300, height: 26), pullsDown: false)
        popup.addItem(withTitle: "Custom")
        popup.menu?.addItem(.separator())
        for preset in MacintoshPalette.presets { popup.addItem(withTitle: preset.name) }
        popup.target = self
        popup.action = #selector(presetChanged(_:))
        view.addSubview(popup)
        presetPopup = popup
        y -= 28

        let cycle = NSButton(checkboxWithTitle: "Cycle through all Macintosh colours",
                             target: self, action: #selector(cycleColorsChanged(_:)))
        cycle.frame = NSRect(x: 16, y: y, width: 320, height: 20)
        view.addSubview(cycle)
        cycleCheckbox = cycle
        y -= 18
        addHintLabel("Sweeps red → orange → yellow → green → blue → purple, "
                     + "\(Int(MacintoshPalette.cycleSecondsPerTint))s per colour. Overrides the stops below.",
                     y: y - 12, to: view)
        y -= 30

        addSectionLabel("Pattern Colors", y: y, to: view)
        y -= 18
        addHintLabel("Each stop maps a V-channel value to a colour. Stops must be in ascending threshold order.", y: y - 14, to: view)
        y -= 36

        for i in 0..<4 {
            y -= 36

            // Color well
            let well = NSColorWell(frame: NSRect(x: 16, y: y, width: 28, height: 28))
            well.tag = i
            well.action = #selector(colorWellChanged(_:))
            well.target = self
            view.addSubview(well)
            colorWells.append(well)

            // Row label
            let rowLbl = makeLabel("Stop \(i + 1)  threshold:", frame: NSRect(x: 52, y: y + 6, width: 120, height: 18))
            view.addSubview(rowLbl)

            // Slider
            let slider = NSSlider(frame: NSRect(x: 176, y: y + 4, width: 190, height: 22))
            slider.minValue     = 0
            slider.maxValue     = 1
            slider.doubleValue  = 0
            slider.tag          = i
            slider.target       = self
            slider.action       = #selector(sliderChanged(_:))
            slider.isContinuous = true
            view.addSubview(slider)
            threshSliders.append(slider)

            // Value readout
            let lbl = makeLabel("0.00", frame: NSRect(x: 372, y: y + 6, width: 52, height: 18))
            lbl.alignment = .right
            view.addSubview(lbl)
            threshLabels.append(lbl)
        }

        y -= 28
        addSectionLabel("Clock Font Color", y: y, to: view)
        y -= 36

        let fcWell = NSColorWell(frame: NSRect(x: 16, y: y, width: 28, height: 28))
        fcWell.action = #selector(fontColorChanged(_:))
        fcWell.target = self
        view.addSubview(fcWell)
        fontColorWell = fcWell

        let fcHint = makeLabel("Colour used to draw the clock overlay on the simulation.",
                               frame: NSRect(x: 52, y: y + 6, width: 360, height: 18))
        view.addSubview(fcHint)

        return view
    }

    /// Tab 3: Font category filter + font table + download
    private func buildFontTab() -> NSView {
        let view = NSView()
        let innerH: CGFloat = 395
        var y = innerH - 12 - 20

        addSectionLabel("Clock Font", y: y, to: view)
        y -= 18
        addHintLabel("Select a font for the clock overlay. Fonts are downloaded on demand and cached locally.", y: y - 14, to: view)
        y -= 38

        // Category filter buttons
        let categories: [(FontCategory, String)] = [
            (.serif,     "Serif"),
            (.sansSerif, "Sans-Serif"),
            (.monospace, "Monospace"),
        ]
        for (i, (cat, title)) in categories.enumerated() {
            let btn = NSButton(frame: NSRect(x: 16 + CGFloat(i) * 110, y: y, width: 100, height: 26))
            btn.title         = title
            btn.bezelStyle    = .rounded
            btn.setButtonType(.toggle)
            btn.state         = cat == currentCategory ? .on : .off
            btn.tag           = i
            btn.target        = self
            btn.action        = #selector(filterChanged(_:))
            view.addSubview(btn)
            filterButtons.append(btn)
        }
        y -= 8

        // Font table — takes up the bulk of the space
        let tableH: CGFloat = 180
        y -= tableH

        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("FontName"))
        column.title = "Font"
        column.width = 250

        fontTableView = NSTableView(frame: .zero)
        fontTableView.addTableColumn(column)
        fontTableView.headerView         = nil
        fontTableView.delegate           = self
        fontTableView.dataSource         = self
        fontTableView.rowHeight          = 22
        fontTableView.allowsEmptySelection = false
        fontTableView.target             = self
        fontTableView.action             = #selector(tableRowClicked)

        fontScrollView = NSScrollView(frame: NSRect(x: 16, y: y, width: 270, height: tableH))
        fontScrollView.documentView        = fontTableView
        fontScrollView.hasVerticalScroller = true
        fontScrollView.borderType          = .bezelBorder
        view.addSubview(fontScrollView)

        // Right panel: Download button, spinner, status
        let panelX: CGFloat = 300

        downloadButton = NSButton(frame: NSRect(x: panelX, y: y + tableH - 32, width: 140, height: 26))
        downloadButton.title      = "Download Font"
        downloadButton.bezelStyle = .rounded
        downloadButton.target     = self
        downloadButton.action     = #selector(downloadTapped)
        view.addSubview(downloadButton)

        downloadSpinner = NSProgressIndicator(frame: NSRect(x: panelX + 58, y: y + tableH - 66, width: 24, height: 24))
        downloadSpinner.style                  = .spinning
        downloadSpinner.isDisplayedWhenStopped = false
        view.addSubview(downloadSpinner)

        statusLabel = makeLabel("", frame: NSRect(x: panelX, y: y + tableH - 96, width: 148, height: 38))
        statusLabel.maximumNumberOfLines = 3
        statusLabel.lineBreakMode        = .byWordWrapping
        view.addSubview(statusLabel)

        // Hint below table
        let hint2 = makeLabel("✓ = downloaded and available",
                              frame: NSRect(x: 16, y: y - 20, width: 270, height: 16))
        hint2.textColor = .secondaryLabelColor
        view.addSubview(hint2)

        return view
    }

    // -----------------------------------------------------------------------
    // MARK: - Load / Save
    // -----------------------------------------------------------------------

    private func updateTemplateButtonStates() {
        let templates: [SaverTemplate] = [.digitalClock, .analogClock,
                                          .tiledRD, .cellularMembrane, .reactionWaves]
        for (i, btn) in templateButtons.enumerated() where i < templates.count {
            btn.state = templates[i] == selectedTemplate ? .on : .off
        }
    }

    private func loadCurrentPrefs() {
        let prefs = PreferencesManager.shared
        selectedTemplate = prefs.selectedTemplate
        updateTemplateButtonStates()

        applyStops(prefs.gradientStops)
        selectMatchingPreset(for: prefs.gradientStops)
        cycleCheckbox.state = prefs.cycleColors ? .on : .off
        updateColorControlsEnabled()

        fontColorWell.color = prefs.fontColor
        currentCategory     = prefs.selectedFontCategory
        updateFilterButtonStates()
        reloadFontTable()
    }

    private func saveToPrefs() {
        let prefs = PreferencesManager.shared
        prefs.gradientStops = (0..<4).map { i in
            (color: colorWells[i].color, threshold: Float(threshSliders[i].doubleValue))
        }
        prefs.cycleColors          = cycleCheckbox.state == .on
        prefs.fontColor            = fontColorWell.color
        prefs.selectedFontCategory = currentCategory
        prefs.selectedTemplate     = selectedTemplate
        // clockVisible is saved immediately on toggle, but ensure it's saved here too
        if selectedFontIdx < filteredFonts.count {
            prefs.selectedFontName = filteredFonts[selectedFontIdx].displayName
        }
        prefs.save()
    }

    // -----------------------------------------------------------------------
    // MARK: - Font table helpers
    // -----------------------------------------------------------------------

    private func reloadFontTable() {
        filteredFonts = curatedFonts.filter { $0.category == currentCategory }
        fontTableView.reloadData()

        let prefs  = PreferencesManager.shared
        let selIdx = filteredFonts.firstIndex(where: { $0.displayName == prefs.selectedFontName }) ?? 0
        selectedFontIdx = selIdx
        if !filteredFonts.isEmpty {
            fontTableView.selectRowIndexes(IndexSet(integer: selIdx), byExtendingSelection: false)
            fontTableView.scrollRowToVisible(selIdx)
        }
        updateDownloadButton()
    }

    private func updateDownloadButton() {
        guard selectedFontIdx < filteredFonts.count else {
            downloadButton.isHidden = true; return
        }
        let entry = filteredFonts[selectedFontIdx]
        let downloaded = PreferencesManager.shared.isFontDownloaded(entry.displayName)
        downloadButton.isHidden = downloaded
        statusLabel.stringValue = downloaded ? "✓ Ready" : ""
    }

    private func updateFilterButtonStates() {
        let cats: [FontCategory] = [.serif, .sansSerif, .monospace]
        for (i, btn) in filterButtons.enumerated() {
            btn.state = cats[i] == currentCategory ? .on : .off
        }
    }

    // -----------------------------------------------------------------------
    // MARK: - Actions
    // -----------------------------------------------------------------------

    @objc private func templateChanged(_ sender: NSButton) {
        let templates: [SaverTemplate] = [.digitalClock, .analogClock,
                                          .tiledRD, .cellularMembrane, .reactionWaves]
        guard sender.tag < templates.count else { return }
        selectedTemplate = templates[sender.tag]
        updateTemplateButtonStates()
    }

    @objc private func clockVisibleChanged(_ sender: NSButton) {
        PreferencesManager.shared.clockVisible = sender.state == .on
    }

    @objc private func colorWellChanged(_ sender: NSColorWell) {
        presetPopup.selectItem(at: 0)   // hand-edited — no longer a preset
    }
    @objc private func fontColorChanged(_ sender: NSColorWell) {}

    @objc private func sliderChanged(_ sender: NSSlider) {
        let i = sender.tag
        guard i < threshLabels.count else { return }
        threshLabels[i].stringValue = String(format: "%.2f", sender.doubleValue)
        presetPopup.selectItem(at: 0)
    }

    @objc private func cycleColorsChanged(_ sender: NSButton) {
        updateColorControlsEnabled()
    }

    /// The stop editors do nothing while cycling drives the gradient — grey them
    /// out rather than letting them look live.
    private func updateColorControlsEnabled() {
        let manual = cycleCheckbox.state != .on
        presetPopup.isEnabled = manual
        for w in colorWells    { w.isEnabled = manual }
        for s in threshSliders { s.isEnabled = manual }
    }

    @objc private func presetChanged(_ sender: NSPopUpButton) {
        // Item 0 is "Custom", item 1 the separator, presets start at index 2.
        let idx = sender.indexOfSelectedItem - 2
        guard idx >= 0, idx < MacintoshPalette.presets.count else { return }
        applyStops(MacintoshPalette.presets[idx].stops)
    }

    private func applyStops(_ stops: [(color: NSColor, threshold: Float)]) {
        for (i, stop) in stops.enumerated() where i < colorWells.count {
            colorWells[i].color          = stop.color
            threshSliders[i].doubleValue = Double(stop.threshold)
            threshLabels[i].stringValue  = String(format: "%.2f", stop.threshold)
        }
    }

    /// Show the preset name in the popup when the saved stops still match one.
    private func selectMatchingPreset(for stops: [(color: NSColor, threshold: Float)]) {
        func sameColor(_ a: NSColor, _ b: NSColor) -> Bool {
            guard let x = a.usingColorSpace(.sRGB), let y = b.usingColorSpace(.sRGB) else { return false }
            var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
            var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
            x.getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
            y.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
            return abs(r1-r2) < 0.004 && abs(g1-g2) < 0.004 && abs(b1-b2) < 0.004
        }

        let match = MacintoshPalette.presets.firstIndex { preset in
            preset.stops.count == stops.count
                && zip(preset.stops, stops).allSatisfy {
                    sameColor($0.color, $1.color) && abs($0.threshold - $1.threshold) < 0.005
                }
        }
        presetPopup.selectItem(at: match.map { $0 + 2 } ?? 0)
    }

    @objc private func filterChanged(_ sender: NSButton) {
        let cats: [FontCategory] = [.serif, .sansSerif, .monospace]
        guard sender.tag < cats.count else { return }
        currentCategory = cats[sender.tag]
        updateFilterButtonStates()
        reloadFontTable()
    }

    @objc private func tableRowClicked() {
        let row = fontTableView.selectedRow
        guard row >= 0 else { return }
        selectedFontIdx = row
        updateDownloadButton()
    }

    @objc private func downloadTapped() {
        guard selectedFontIdx < filteredFonts.count else { return }
        let entry = filteredFonts[selectedFontIdx]
        downloadButton.isEnabled = false
        downloadSpinner.startAnimation(nil)
        statusLabel.stringValue = "Downloading…"

        PreferencesManager.shared.downloadFont(entry) { [weak self] success in
            DispatchQueue.main.async {
                guard let self else { return }
                self.downloadSpinner.stopAnimation(nil)
                self.downloadButton.isEnabled = true
                if success {
                    self.downloadButton.isHidden = true
                    self.statusLabel.stringValue = "✓ Downloaded"
                    self.fontTableView.reloadData()
                } else {
                    self.statusLabel.stringValue = "Download failed.\nCheck internet."
                }
            }
        }
    }

    @objc private func okTapped() {
        saverLog.info("Config sheet OK tapped")
        saveToPrefs()
        dismissSheet()
    }

    @objc private func cancelTapped() {
        dismissSheet()
    }

    /// Robustly dismiss whether we were presented as a sheet or modally.
    private func dismissSheet() {
        guard let w = window else { return }
        if let parent = w.sheetParent {
            // Standard sheet presentation (e.g. System Settings on macOS ≥ 14)
            parent.endSheet(w)
        } else {
            // Fallback: modal or non-standard presentation — just hide the window
            w.orderOut(nil)
        }
    }

    // -----------------------------------------------------------------------
    // MARK: - View helpers
    // -----------------------------------------------------------------------

    private func addSectionLabel(_ text: String, y: CGFloat, to view: NSView) {
        let lbl = NSTextField(frame: NSRect(x: 16, y: y, width: 420, height: 20))
        lbl.stringValue     = text
        lbl.isEditable      = false
        lbl.isBezeled       = false
        lbl.drawsBackground = false
        lbl.font            = NSFont.boldSystemFont(ofSize: NSFont.systemFontSize)
        lbl.textColor       = .labelColor
        view.addSubview(lbl)
    }

    private func addHintLabel(_ text: String, y: CGFloat, to view: NSView) {
        let lbl = NSTextField(frame: NSRect(x: 16, y: y, width: 428, height: 28))
        lbl.stringValue          = text
        lbl.isEditable           = false
        lbl.isBezeled            = false
        lbl.drawsBackground      = false
        lbl.font                 = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        lbl.textColor            = .secondaryLabelColor
        lbl.maximumNumberOfLines = 2
        lbl.lineBreakMode        = .byWordWrapping
        view.addSubview(lbl)
    }

    private func addDescriptionBox(_ title: String, detail detailText: String,
                                   x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat,
                                   to view: NSView) {
        let box = NSBox(frame: NSRect(x: x, y: y, width: w, height: h))
        box.titlePosition = .atTop
        box.title         = title
        box.boxType       = .primary

        let lbl = NSTextField(frame: NSRect(x: 4, y: 4, width: w - 28, height: h - 32))
        lbl.stringValue          = detailText
        lbl.isEditable           = false
        lbl.isBezeled            = false
        lbl.drawsBackground      = false
        lbl.font                 = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        lbl.textColor            = .secondaryLabelColor
        lbl.maximumNumberOfLines = 5
        lbl.lineBreakMode        = .byWordWrapping
        box.addSubview(lbl)
        view.addSubview(box)
    }

    private func makeLabel(_ text: String, frame: NSRect) -> NSTextField {
        let lbl = NSTextField(frame: frame)
        lbl.stringValue     = text
        lbl.isEditable      = false
        lbl.isBezeled       = false
        lbl.drawsBackground = false
        lbl.textColor       = .labelColor
        lbl.font            = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        return lbl
    }
}

// ---------------------------------------------------------------------------
// NSTableViewDataSource / Delegate
// ---------------------------------------------------------------------------

extension ConfigSheetController: NSTableViewDataSource, NSTableViewDelegate {

    func numberOfRows(in tableView: NSTableView) -> Int {
        filteredFonts.count
    }

    func tableView(_ tableView: NSTableView,
                   viewFor tableColumn: NSTableColumn?,
                   row: Int) -> NSView? {
        let entry      = filteredFonts[row]
        let downloaded = PreferencesManager.shared.isFontDownloaded(entry.displayName)

        let cell = NSTextField(frame: .zero)
        cell.isEditable      = false
        cell.isBezeled       = false
        cell.drawsBackground = false
        cell.stringValue     = entry.displayName + (downloaded ? " ✓" : "")
        cell.font            = NSFont.systemFont(ofSize: 13)
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        let row = fontTableView.selectedRow
        guard row >= 0 else { return }
        selectedFontIdx = row
        updateDownloadButton()
    }
}
