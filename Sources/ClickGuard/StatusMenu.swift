import AppKit
import ClickGuardCore

/// Menu bar icon and menu. Works without Accessibility access too.
/// All titles are (re)assigned in refresh(), so a language switch applies immediately.
@MainActor
final class StatusMenu: NSObject, NSMenuDelegate {
    private unowned let controller: AppController
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let menu = NSMenu()

    private let statusItem = NSMenuItem()
    private let detailItem = NSMenuItem()
    private let resumeItem = NSMenuItem()
    private let accessItem = NSMenuItem()
    private let recheckItem = NSMenuItem()
    private let relaunchItem = NSMenuItem()
    private let accessSeparator = NSMenuItem.separator()
    private let toggleItem = NSMenuItem()
    private let radiusItem = NSMenuItem()
    private let radiusView = RadiusSliderView()
    private let increaseItem = NSMenuItem()
    private let decreaseItem = NSMenuItem()
    private let hintItem = NSMenuItem()
    private let resetRadiusItem = NSMenuItem()
    private let testItem = NSMenuItem()
    private let exclusionsItem = NSMenuItem()
    private let loginItem = NSMenuItem()
    private let languageItem = NSMenuItem()
    private let languageMenu = NSMenu()
    private var languageItems: [AppLanguage: NSMenuItem] = [:]
    private let quitItem = NSMenuItem()

    init(controller: AppController) {
        self.controller = controller
        super.init()
        buildMenu()
        item.menu = menu
        menu.delegate = self
        refresh()
    }

    private func configure(_ i: NSMenuItem, _ action: Selector, key: String = "", modifiers: NSEvent.ModifierFlags = []) {
        i.action = action
        i.target = self
        i.keyEquivalent = key
        i.keyEquivalentModifierMask = modifiers
        menu.addItem(i)
    }

    private func buildMenu() {
        menu.autoenablesItems = false

        statusItem.isEnabled = false
        menu.addItem(statusItem)
        detailItem.isEnabled = false
        menu.addItem(detailItem)

        configure(resumeItem, #selector(resume))
        configure(accessItem, #selector(requestAccess))
        configure(recheckItem, #selector(recheck))
        configure(relaunchItem, #selector(relaunch))
        menu.addItem(accessSeparator)

        configure(toggleItem, #selector(toggle), key: "p")
        menu.addItem(.separator())

        radiusView.onChange = { [weak self] value in self?.controller.setRadius(value) }
        radiusItem.view = radiusView
        menu.addItem(radiusItem)
        configure(increaseItem, #selector(increaseRadius), key: "=")
        configure(decreaseItem, #selector(decreaseRadius), key: "-")
        hintItem.isEnabled = false
        menu.addItem(hintItem)
        configure(resetRadiusItem, #selector(resetRadius))

        menu.addItem(.separator())
        configure(testItem, #selector(showTest), key: "t")
        configure(exclusionsItem, #selector(showExclusions), key: "e")
        configure(loginItem, #selector(toggleLogin))

        for language in AppLanguage.allCases {
            let li = NSMenuItem(title: language.nativeName, action: #selector(chooseLanguage(_:)), keyEquivalent: "")
            li.target = self
            li.representedObject = language.rawValue
            languageMenu.addItem(li)
            languageItems[language] = li
        }
        languageItem.submenu = languageMenu
        menu.addItem(languageItem)

        menu.addItem(.separator())
        configure(quitItem, #selector(quit), key: "q", modifiers: .command)
    }

    // MARK: - Refresh

    func refresh() {
        let status = controller.status
        statusItem.attributedTitle = NSAttributedString(
            string: tr(.menuStatusFmt, status.title),
            attributes: [.font: NSFont.boldSystemFont(ofSize: NSFont.systemFontSize)])

        if let detail = controller.statusDetail {
            detailItem.isHidden = false
            detailItem.attributedTitle = small(wrap(tr(detail)))
        } else {
            detailItem.isHidden = true
        }

        resumeItem.title = tr(.menuResume)
        accessItem.title = tr(.menuGrantAccess)
        recheckItem.title = tr(.menuCheckAgain)
        relaunchItem.title = tr(.menuRelaunch)
        toggleItem.title = tr(.menuProtection)
        increaseItem.title = tr(.menuIncrease)
        decreaseItem.title = tr(.menuDecrease)
        hintItem.attributedTitle = small(tr(.menuRadiusHint))
        resetRadiusItem.title = tr(.menuResetRadius)
        testItem.title = tr(.menuTest)
        exclusionsItem.title = tr(.menuExclusions)
        // Bilingual label so the menu can be found even in an unfamiliar language.
        languageItem.title = Lang.current == .en ? tr(.menuLanguage) : "\(tr(.menuLanguage)) / Language"
        quitItem.title = tr(.menuQuit)

        let needsAccess = status == .needsAccess
        accessItem.isHidden = !needsAccess
        recheckItem.isHidden = !needsAccess
        relaunchItem.isHidden = !(needsAccess || status == .error)
        resumeItem.isHidden = !((status == .error || status == .paused) && controller.filterEnabled && !needsAccess)
        accessSeparator.isHidden = accessItem.isHidden && relaunchItem.isHidden && resumeItem.isHidden

        toggleItem.state = controller.filterEnabled ? .on : .off

        let r = controller.radius
        radiusView.setValue(r)
        radiusView.setLabel(tr(.menuRadiusFmt, r))
        radiusView.setTooltip(tr(.radiusTooltip))

        switch controller.loginItemState {
        case .enabled:
            loginItem.state = .on
            loginItem.title = tr(.menuLogin)
        case .disabled, .unavailable:
            // macOS also reports .notFound before the first registration, so it is not an error.
            // If enabling fails, toggleLoginItem() shows the reason.
            loginItem.state = .off
            loginItem.title = tr(.menuLogin)
        case .requiresApproval:
            loginItem.state = .mixed
            loginItem.title = tr(.menuLoginPending)
        }

        for (language, li) in languageItems {
            li.state = language == controller.language ? .on : .off
        }

        updateIcon(status)
    }

    private func small(_ text: String) -> NSAttributedString {
        NSAttributedString(string: text,
                           attributes: [.font: NSFont.menuFont(ofSize: NSFont.smallSystemFontSize),
                                        .foregroundColor: NSColor.secondaryLabelColor])
    }

    private func wrap(_ text: String, width: Int = 52) -> String {
        var lines: [String] = []
        var line = ""
        for word in text.split(separator: " ") {
            if line.count + word.count + 1 > width, !line.isEmpty {
                lines.append(line); line = ""
            }
            line += line.isEmpty ? String(word) : " " + word
        }
        if !line.isEmpty { lines.append(line) }
        return lines.joined(separator: "\n")
    }

    private func updateIcon(_ status: GuardStatus) {
        guard let button = item.button else { return }
        let candidates: [String]
        switch status {
        case .active: candidates = ["cursorarrow.rays", "cursorarrow"]
        case .paused: candidates = ["pause.circle", "cursorarrow"]
        case .needsAccess: candidates = ["exclamationmark.triangle", "exclamationmark.circle"]
        case .error: candidates = ["xmark.octagon", "exclamationmark.circle"]
        }
        let label = tr(.menuStatusFmt, status.title)
        let image = candidates.lazy.compactMap {
            NSImage(systemSymbolName: $0, accessibilityDescription: label)
        }.first
        if let image {
            image.isTemplate = true // follows the light and dark system appearance
            button.image = image
            button.title = ""
        } else {
            button.image = nil
            button.title = "CG"
        }
        button.toolTip = label
        button.setAccessibilityLabel(label)
    }

    // MARK: - NSMenuDelegate

    func menuWillOpen(_ menu: NSMenu) {
        guard menu === self.menu else { return }
        controller.menuWillOpen()
    }

    // MARK: - Actions

    @objc private func toggle() { controller.toggleFilter() }
    @objc private func resume() { controller.resumeAfterSuspension() }
    @objc private func requestAccess() { controller.requestAccess() }
    @objc private func recheck() { controller.reconcile() }
    @objc private func relaunch() { controller.relaunch() }
    @objc private func increaseRadius() { controller.setRadius(controller.radius + 1) }
    @objc private func decreaseRadius() { controller.setRadius(controller.radius - 1) }
    @objc private func resetRadius() { controller.resetRadius() }
    @objc private func showTest() { controller.showTestWindow() }
    @objc private func showExclusions() { controller.showExclusions() }
    @objc private func toggleLogin() { controller.toggleLoginItem() }
    @objc private func quit() { controller.quit() }

    @objc private func chooseLanguage(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let language = AppLanguage(rawValue: raw) else { return }
        controller.setLanguage(language)
    }
}

/// Radius slider inside the menu: 1…15, step 1.
final class RadiusSliderView: NSView {
    private let label = NSTextField(labelWithString: "")
    private let slider = NSSlider(value: 4, minValue: 1, maxValue: 15, target: nil, action: nil)
    var onChange: ((Int) -> Void)?

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: 300, height: 50))
        label.font = NSFont.menuFont(ofSize: 0)
        label.frame = NSRect(x: 20, y: 28, width: 270, height: 18)
        slider.frame = NSRect(x: 18, y: 4, width: 264, height: 22)
        slider.numberOfTickMarks = 15
        slider.allowsTickMarkValuesOnly = true
        slider.isContinuous = true
        slider.target = self
        slider.action = #selector(changed)
        addSubview(label)
        addSubview(slider)
    }

    required init?(coder: NSCoder) { fatalError() }

    func setValue(_ v: Int) { slider.integerValue = v }
    func setLabel(_ s: String) { label.stringValue = s }
    func setTooltip(_ s: String) {
        slider.toolTip = s
        label.toolTip = s
    }

    @objc private func changed() {
        let v = Int(slider.doubleValue.rounded())
        label.stringValue = tr(.menuRadiusFmt, v)
        onChange?(v)
    }
}
