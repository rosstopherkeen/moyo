import AppKit
import Foundation

// ---------------------------------------------------------------------------
// ConfigSheetController — programmatic preferences UI
// ---------------------------------------------------------------------------

final class ConfigSheetController: NSWindowController {

    // Template
    private var templateButtons: [NSButton] = []
    private var selectedTemplate: SaverTemplate = PreferencesManager.shared.selectedTemplate

    // Gradient rows
    private var colorWells:    [NSColorWell]  = []
    private var threshSliders: [NSSlider]     = []
    private var threshLabels:  [NSTextField]  = []

    // Font color
    private var fontColorWell: NSColorWell!

    // Font selector
    private var filterButtons:   [NSButton]   = []
    private var fontTableView:   NSTableView!
    private var fontScrollView:  NSScrollView!
    private var downloadButton:  NSButton!
    private var downloadSpinner: NSProgressIndicator!

    // State
    private var currentCategory: FontCategory = PreferencesManager.shared.selectedFontCategory
    private var filteredFonts:   [GoogleFontEntry] = []
    private var selectedFontIdx: Int = 0

    // -----------------------------------------------------------------------
    convenience init() {
        let w = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 480, height: 540),
            styleMask:   [.titled, .closable],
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
        var y: CGFloat = 500

        // --- Section: Template ----------------------------------------------
        y -= 28
        addLabel("Template", frame: NSRect(x: 20, y: y, width: 200, height: 20),
                 bold: true, to: content)
        y -= 28

        let templates: [SaverTemplate] = [.digitalClock, .analogClock]
        var tx: CGFloat = 20
        for tmpl in templates {
            let btn = NSButton(frame: NSRect(x: tx, y: y, width: 130, height: 22))
            btn.title         = tmpl.rawValue
            btn.bezelStyle    = .rounded
            btn.setButtonType(.toggle)
            btn.state         = tmpl == selectedTemplate ? .on : .off
            btn.tag           = templates.firstIndex(of: tmpl) ?? 0
            btn.target        = self
            btn.action        = #selector(templateChanged(_:))
            content.addSubview(btn)
            templateButtons.append(btn)
            tx += 138
        }
        y -= 10

        // --- Section: Pattern Colors ----------------------------------------
        y -= 28
        addLabel("Pattern Colors", frame: NSRect(x: 20, y: y, width: 200, height: 20),
                 bold: true, to: content)
        y -= 6
        addLabel("Each stop: colour + threshold (0–1). Lower threshold = more of that colour.",
                 frame: NSRect(x: 20, y: y - 14, width: 440, height: 30),
                 bold: false, to: content)
        y -= 30

        for i in 0..<4 {
            y -= 32
            // Colour well
            let well = NSColorWell(frame: NSRect(x: 20, y: y, width: 28, height: 28))
            well.tag = i
            well.action = #selector(colorWellChanged(_:))
            well.target = self
            content.addSubview(well)
            colorWells.append(well)

            // Label
            addLabel("Stop \(i + 1)  threshold:", frame: NSRect(x: 56, y: y + 6, width: 130, height: 18),
                     bold: false, to: content)

            // Slider
            let slider = NSSlider(frame: NSRect(x: 188, y: y + 4, width: 180, height: 22))
            slider.minValue = 0; slider.maxValue = 1; slider.doubleValue = 0
            slider.tag = i
            slider.target = self; slider.action = #selector(sliderChanged(_:))
            slider.isContinuous = true
            content.addSubview(slider)
            threshSliders.append(slider)

            // Value label
            let lbl = makeLabel("0.00", frame: NSRect(x: 374, y: y + 6, width: 50, height: 18))
            content.addSubview(lbl)
            threshLabels.append(lbl)
        }

        // --- Section: Font Colour -------------------------------------------
        y -= 40
        addLabel("Clock Font Color", frame: NSRect(x: 20, y: y, width: 200, height: 20),
                 bold: true, to: content)
        y -= 34
        let fcWell = NSColorWell(frame: NSRect(x: 20, y: y, width: 28, height: 28))
        fcWell.action = #selector(fontColorChanged(_:)); fcWell.target = self
        content.addSubview(fcWell)
        fontColorWell = fcWell
        addLabel("Select the colour used to draw the clock overlay.",
                 frame: NSRect(x: 56, y: y + 6, width: 360, height: 18),
                 bold: false, to: content)

        // --- Section: Clock Font --------------------------------------------
        y -= 40
        addLabel("Clock Font", frame: NSRect(x: 20, y: y, width: 200, height: 20),
                 bold: true, to: content)
        y -= 28

        // Filter buttons (segmented-style using NSButton radio group)
        let categories: [(FontCategory, String)] = [
            (.serif,     "Serif"),
            (.sansSerif, "Sans-Serif"),
            (.monospace, "Monospace"),
        ]
        var bx: CGFloat = 20
        for (cat, title) in categories {
            let btn = NSButton(frame: NSRect(x: bx, y: y, width: 100, height: 22))
            btn.title          = title
            btn.bezelStyle     = .rounded
            btn.setButtonType  (.toggle)
            btn.state          = cat == currentCategory ? .on : .off
            btn.tag            = categories.firstIndex(where: { $0.0 == cat }) ?? 0
            btn.target         = self
            btn.action         = #selector(filterChanged(_:))
            content.addSubview(btn)
            filterButtons.append(btn)
            bx += 108
        }

        y -= 4
        // Font table
        let tableWidth: CGFloat = 280
        let tableHeight: CGFloat = 100
        y -= tableHeight

        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("FontName"))
        column.title = "Font"
        column.width = tableWidth - 4

        fontTableView = NSTableView(frame: .zero)
        fontTableView.addTableColumn(column)
        fontTableView.headerView = nil
        fontTableView.delegate   = self
        fontTableView.dataSource = self
        fontTableView.rowHeight  = 20
        fontTableView.allowsEmptySelection = false
        fontTableView.target = self
        fontTableView.action = #selector(tableRowClicked)

        fontScrollView = NSScrollView(frame: NSRect(x: 20, y: y, width: tableWidth, height: tableHeight))
        fontScrollView.documentView      = fontTableView
        fontScrollView.hasVerticalScroller = true
        fontScrollView.borderType        = .bezelBorder
        content.addSubview(fontScrollView)

        // Download button + spinner (right of table)
        downloadButton = NSButton(frame: NSRect(x: 316, y: y + tableHeight - 26, width: 140, height: 22))
        downloadButton.title        = "Download Font"
        downloadButton.bezelStyle   = .rounded
        downloadButton.target       = self
        downloadButton.action       = #selector(downloadTapped)
        content.addSubview(downloadButton)

        downloadSpinner = NSProgressIndicator(frame: NSRect(x: 370, y: y + tableHeight - 56, width: 24, height: 24))
        downloadSpinner.style        = .spinning
        downloadSpinner.isDisplayedWhenStopped = false
        content.addSubview(downloadSpinner)

        // Status label
        let statusLbl = makeLabel("", frame: NSRect(x: 316, y: y + tableHeight - 80, width: 145, height: 36))
        statusLbl.identifier = NSUserInterfaceItemIdentifier("statusLabel")
        statusLbl.maximumNumberOfLines = 2
        content.addSubview(statusLbl)

        // --- OK / Cancel ----------------------------------------------------
        y -= 14
        let okBtn = NSButton(frame: NSRect(x: 380, y: y - 32, width: 80, height: 28))
        okBtn.title       = "OK"
        okBtn.bezelStyle  = .rounded
        okBtn.keyEquivalent = "\r"
        okBtn.target = self; okBtn.action = #selector(okTapped)
        content.addSubview(okBtn)

        let cancelBtn = NSButton(frame: NSRect(x: 292, y: y - 32, width: 80, height: 28))
        cancelBtn.title       = "Cancel"
        cancelBtn.bezelStyle  = .rounded
        cancelBtn.keyEquivalent = "\u{1b}"
        cancelBtn.target = self; cancelBtn.action = #selector(cancelTapped)
        content.addSubview(cancelBtn)
    }

    // -----------------------------------------------------------------------
    // MARK: - Load / Save
    // -----------------------------------------------------------------------

    private func updateTemplateButtonStates() {
        let templates: [SaverTemplate] = [.digitalClock, .analogClock]
        for (i, btn) in templateButtons.enumerated() {
            btn.state = templates[i] == selectedTemplate ? .on : .off
        }
    }

    private func loadCurrentPrefs() {
        let prefs = PreferencesManager.shared
        selectedTemplate = prefs.selectedTemplate
        updateTemplateButtonStates()

        for (i, stop) in prefs.gradientStops.enumerated() where i < 4 {
            colorWells[i].color       = stop.color
            threshSliders[i].doubleValue = Double(stop.threshold)
            threshLabels[i].stringValue  = String(format: "%.2f", stop.threshold)
        }

        fontColorWell.color = prefs.fontColor
        currentCategory     = prefs.selectedFontCategory
        updateFilterButtonStates()
        reloadFontTable()
    }

    private func saveToPrefs() {
        let prefs = PreferencesManager.shared
        prefs.gradientStops = (0..<4).map { i in
            (colorWells[i].color, Float(threshSliders[i].doubleValue))
        }
        prefs.fontColor            = fontColorWell.color
        prefs.selectedFontCategory = currentCategory
        prefs.selectedTemplate     = selectedTemplate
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

        let prefs   = PreferencesManager.shared
        let selIdx  = filteredFonts.firstIndex(where: { $0.displayName == prefs.selectedFontName }) ?? 0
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
        downloadButton.isHidden = PreferencesManager.shared.isFontDownloaded(entry.displayName)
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
        let templates: [SaverTemplate] = [.digitalClock, .analogClock]
        guard sender.tag < templates.count else { return }
        selectedTemplate = templates[sender.tag]
        updateTemplateButtonStates()
    }

    @objc private func colorWellChanged(_ sender: NSColorWell) {}   // live preview optional
    @objc private func fontColorChanged(_ sender: NSColorWell)  {}

    @objc private func sliderChanged(_ sender: NSSlider) {
        let i = sender.tag
        guard i < threshLabels.count else { return }
        threshLabels[i].stringValue = String(format: "%.2f", sender.doubleValue)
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
        setStatus("")

        PreferencesManager.shared.downloadFont(entry) { [weak self] success in
            guard let self else { return }
            self.downloadSpinner.stopAnimation(nil)
            self.downloadButton.isEnabled = true
            if success {
                self.downloadButton.isHidden = true
                self.setStatus("Downloaded ✓")
                // Register immediately so it's usable
            } else {
                self.setStatus("Download failed. Check internet connection.")
            }
        }
    }

    @objc private func okTapped() {
        saveToPrefs()
        window?.sheetParent?.endSheet(window!)
    }

    @objc private func cancelTapped() {
        window?.sheetParent?.endSheet(window!)
    }

    // -----------------------------------------------------------------------
    // MARK: - Helpers
    // -----------------------------------------------------------------------

    private func setStatus(_ msg: String) {
        (window?.contentView?.viewWithTag(99) as? NSTextField)?.stringValue = msg
    }

    @discardableResult
    private func addLabel(_ text: String, frame: NSRect, bold: Bool, to view: NSView) -> NSTextField {
        let lbl = makeLabel(text, frame: frame)
        if bold { lbl.font = NSFont.boldSystemFont(ofSize: NSFont.systemFontSize) }
        view.addSubview(lbl)
        return lbl
    }

    private func makeLabel(_ text: String, frame: NSRect) -> NSTextField {
        let lbl = NSTextField(frame: frame)
        lbl.stringValue       = text
        lbl.isEditable        = false
        lbl.isBezeled         = false
        lbl.drawsBackground   = false
        lbl.textColor         = .labelColor
        lbl.font              = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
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
        let entry = filteredFonts[row]
        let cell  = NSTextField(frame: .zero)
        cell.isEditable      = false
        cell.isBezeled       = false
        cell.drawsBackground = false

        let downloaded = PreferencesManager.shared.isFontDownloaded(entry.displayName)
        let mark = downloaded ? " ✓" : ""
        cell.stringValue = entry.displayName + mark
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        let row = fontTableView.selectedRow
        guard row >= 0 else { return }
        selectedFontIdx = row
        updateDownloadButton()
    }
}
