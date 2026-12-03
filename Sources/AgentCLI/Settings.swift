import AppKit
import Combine
import SwiftTerm

/// App-wide preferences, persisted in UserDefaults and applied live to every tab.
final class AppSettings: ObservableObject {
    static let shared = AppSettings()
    private let d = UserDefaults.standard

    // Appearance
    @Published var fontName: String { didSet { d.set(fontName, forKey: "fontName") } }
    @Published var fontSize: Double { didSet { d.set(fontSize, forKey: "fontSize") } }
    @Published var foreground: NSColor { didSet { d.set(foreground.hex, forKey: "foreground") } }
    @Published var background: NSColor { didSet { d.set(background.hex, forKey: "background") } }
    @Published var backgroundOpacity: Double { didSet { d.set(backgroundOpacity, forKey: "backgroundOpacity") } }
    @Published var cursorColor: NSColor { didSet { d.set(cursorColor.hex, forKey: "cursorColor") } }
    @Published var selectionColor: NSColor { didSet { d.set(selectionColor.hex, forKey: "selectionColor") } }
    @Published var cursorShape: CursorShape { didSet { d.set(cursorShape.rawValue, forKey: "cursorShape") } }
    @Published var cursorBlink: Bool { didSet { d.set(cursorBlink, forKey: "cursorBlink") } }
    @Published var showCLITitle: Bool { didSet { d.set(showCLITitle, forKey: "showCLITitle") } }

    // Terminal
    @Published var optionAsMeta: Bool { didSet { d.set(optionAsMeta, forKey: "optionAsMeta") } }
    @Published var mouseReporting: Bool { didSet { d.set(mouseReporting, forKey: "mouseReporting") } }
    @Published var scrollback: Int { didSet { d.set(scrollback, forKey: "scrollback") } }

    // Sessions
    @Published var useLastFolder: Bool { didSet { d.set(useLastFolder, forKey: "useLastFolder") } }
    @Published var defaultFolder: String { didSet { d.set(defaultFolder, forKey: "defaultFolder") } }
    @Published var extraArguments: String { didSet { d.set(extraArguments, forKey: "extraArguments") } }
    @Published var confirmClose: Bool { didSet { d.set(confirmClose, forKey: "confirmClose") } }
    @Published var closeTabOnExit: Bool { didSet { d.set(closeTabOnExit, forKey: "closeTabOnExit") } }
    @Published var useClaudeForRunOptions: Bool { didSet { d.set(useClaudeForRunOptions, forKey: "useClaudeForRunOptions") } }

    enum CursorShape: String, CaseIterable, Identifiable {
        case block, underline, bar
        var id: String { rawValue }
        var title: String { rawValue.capitalized }
    }

    struct Theme: Identifiable {
        let name: String
        let foreground: String, background: String, cursor: String, selection: String
        var id: String { name }
    }

    static let themes: [Theme] = [
        Theme(name: "Claude Dark", foreground: "#E6E6E6", background: "#1C1C1F", cursor: "#D97857", selection: "#3A5A7A"),
        Theme(name: "Claude Light", foreground: "#1F1E1D", background: "#FAF9F5", cursor: "#C96442", selection: "#B4D5FE"),
        Theme(name: "Solarized Dark", foreground: "#839496", background: "#002B36", cursor: "#93A1A1", selection: "#073642"),
        Theme(name: "Solarized Light", foreground: "#657B83", background: "#FDF6E3", cursor: "#586E75", selection: "#EEE8D5"),
        Theme(name: "Midnight", foreground: "#C8D3F5", background: "#0B0E1A", cursor: "#82AAFF", selection: "#2F334D"),
        Theme(name: "Terminal Basic", foreground: "#000000", background: "#FFFFFF", cursor: "#7F7F7F", selection: "#A5CDFF"),
    ]

    static let systemFontName = "System Monospaced"

    private init() {
        d.register(defaults: [
            "fontName": BundledFonts.defaultFontName, "fontSize": 13.0,
            "foreground": "#E6E6E6", "background": "#1C1C1F", "backgroundOpacity": 1.0,
            "cursorColor": "#D97857", "selectionColor": "#3A5A7A",
            "cursorShape": CursorShape.block.rawValue, "cursorBlink": false, "showCLITitle": true,
            "optionAsMeta": true, "mouseReporting": true, "scrollback": 10_000,
            "useLastFolder": true, "defaultFolder": FileManager.default.homeDirectoryForCurrentUser.path,
            "extraArguments": "", "confirmClose": true, "closeTabOnExit": true, "useClaudeForRunOptions": true,
        ])
        fontName = d.string(forKey: "fontName")!
        fontSize = d.double(forKey: "fontSize")
        foreground = NSColor(hex: d.string(forKey: "foreground")!) ?? .white
        background = NSColor(hex: d.string(forKey: "background")!) ?? .black
        backgroundOpacity = d.double(forKey: "backgroundOpacity")
        cursorColor = NSColor(hex: d.string(forKey: "cursorColor")!) ?? .orange
        selectionColor = NSColor(hex: d.string(forKey: "selectionColor")!) ?? .selectedTextBackgroundColor
        cursorShape = CursorShape(rawValue: d.string(forKey: "cursorShape")!) ?? .block
        cursorBlink = d.bool(forKey: "cursorBlink")
        showCLITitle = d.bool(forKey: "showCLITitle")
        optionAsMeta = d.bool(forKey: "optionAsMeta")
        mouseReporting = d.bool(forKey: "mouseReporting")
        scrollback = d.integer(forKey: "scrollback")
        useLastFolder = d.bool(forKey: "useLastFolder")
        defaultFolder = d.string(forKey: "defaultFolder")!
        extraArguments = d.string(forKey: "extraArguments")!
        confirmClose = d.bool(forKey: "confirmClose")
        closeTabOnExit = d.bool(forKey: "closeTabOnExit")
        useClaudeForRunOptions = d.bool(forKey: "useClaudeForRunOptions")
    }

    func apply(theme: Theme) {
        foreground = NSColor(hex: theme.foreground) ?? foreground
        background = NSColor(hex: theme.background) ?? background
        cursorColor = NSColor(hex: theme.cursor) ?? cursorColor
        selectionColor = NSColor(hex: theme.selection) ?? selectionColor
    }

    func resetToDefaults() {
        for key in d.dictionaryRepresentation().keys where Self.keys.contains(key) {
            d.removeObject(forKey: key)
        }
        let fresh = AppSettings.makeFresh()
        fontName = fresh.fontName; fontSize = fresh.fontSize
        foreground = fresh.foreground; background = fresh.background
        backgroundOpacity = fresh.backgroundOpacity; cursorColor = fresh.cursorColor
        selectionColor = fresh.selectionColor; cursorShape = fresh.cursorShape
        cursorBlink = fresh.cursorBlink; showCLITitle = fresh.showCLITitle
        optionAsMeta = fresh.optionAsMeta; mouseReporting = fresh.mouseReporting
        scrollback = fresh.scrollback; useLastFolder = fresh.useLastFolder
        defaultFolder = fresh.defaultFolder; extraArguments = fresh.extraArguments
        confirmClose = fresh.confirmClose
        closeTabOnExit = fresh.closeTabOnExit
        useClaudeForRunOptions = fresh.useClaudeForRunOptions
    }

    private static let keys: Set<String> = [
        "fontName", "fontSize", "foreground", "background", "backgroundOpacity", "cursorColor",
        "selectionColor", "cursorShape", "cursorBlink", "showCLITitle", "optionAsMeta",
        "mouseReporting", "scrollback", "useLastFolder", "defaultFolder", "extraArguments", "confirmClose", "closeTabOnExit", "useClaudeForRunOptions",
    ]
    private static func makeFresh() -> AppSettings { AppSettings() }

    // MARK: Derived values

    var font: NSFont {
        let size = CGFloat(fontSize)
        if fontName != Self.systemFontName, let f = NSFont(name: fontName, size: size) { return f }
        return NSFont.monospacedSystemFont(ofSize: size, weight: .regular)
    }

    var cursorStyle: CursorStyle {
        switch (cursorShape, cursorBlink) {
        case (.block, true): return .blinkBlock
        case (.block, false): return .steadyBlock
        case (.underline, true): return .blinkUnderline
        case (.underline, false): return .steadyUnderline
        case (.bar, true): return .blinkBar
        case (.bar, false): return .steadyBar
        }
    }

    var decscusr: Int {
        switch cursorStyle {
        case .blinkBlock: return 1
        case .steadyBlock: return 2
        case .blinkUnderline: return 3
        case .steadyUnderline: return 4
        case .blinkBar: return 5
        case .steadyBar: return 6
        }
    }

    /// Options for a new terminal view (scrollback is fixed when the view is created).
    var terminalOptions: TerminalOptions {
        TerminalOptions(cursorStyle: cursorStyle, scrollback: scrollback)
    }

    /// Folder a new tab's picker starts with.
    var startFolder: String {
        // Not checked here, so opening the picker never touches a protected folder.
        useLastFolder ? Prefs.lastDirectory : defaultFolder
    }

    static var monospacedFontNames: [String] {
        let names = NSFontManager.shared.availableFontNames(with: .fixedPitchFontMask) ?? []
        let families = Set(names.compactMap { NSFont(name: $0, size: 12)?.familyName })
        // Use each family's regular face so the list stays short.
        let regular = families.compactMap { fam -> String? in
            NSFontManager.shared.font(withFamily: fam, traits: [], weight: 5, size: 12)?.fontName
        }
        return [systemFontName] + regular.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    /// Pushes the current settings into a terminal view and its window.
    func apply(to tv: LocalProcessTerminalView, window: NSWindow?) {
        if tv.font != font { tv.font = font }
        tv.nativeForegroundColor = foreground.usingColorSpace(.sRGB) ?? foreground
        tv.nativeBackgroundColor = (background.usingColorSpace(.sRGB) ?? background)
            .withAlphaComponent(CGFloat(backgroundOpacity))
        tv.caretColor = cursorColor
        tv.selectedTextBackgroundColor = selectionColor
        tv.optionAsMetaKey = optionAsMeta
        tv.allowMouseReporting = mouseReporting
        // DECSCUSR: set the cursor style the same way a program would.
        tv.feed(text: "\u{1b}[\(decscusr) q")
        if let window {
            let translucent = backgroundOpacity < 0.999
            window.isOpaque = !translucent
            window.backgroundColor = translucent ? .clear : (background.usingColorSpace(.sRGB) ?? background)
        }
    }
}

extension NSColor {
    convenience init?(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return nil }
        self.init(srgbRed: CGFloat((v >> 16) & 0xFF) / 255,
                  green: CGFloat((v >> 8) & 0xFF) / 255,
                  blue: CGFloat(v & 0xFF) / 255, alpha: 1)
    }

    var hex: String {
        let c = usingColorSpace(.sRGB) ?? self
        let r = Int(round(c.redComponent * 255)), g = Int(round(c.greenComponent * 255)), b = Int(round(c.blueComponent * 255))
        return String(format: "#%02X%02X%02X", r, g, b)
    }
}
