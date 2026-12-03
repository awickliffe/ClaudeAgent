// Bundled font: Courier Prime Code
// Copyright (c) 2015 Quote-Unquote Apps (http://quoteunquoteapps.com),
// with Reserved Font Name Courier Prime Code. Designed by Alan Dague-Greene.
// Licensed under the SIL Open Font License, Version 1.1 (https://openfontlicense.org).
// The full license ships with the app at Contents/Resources/Fonts/OFL.txt
// (Resources/Fonts/OFL.txt in the source). The font files are included unmodified.

import AppKit
import CoreText

enum BundledFonts {
    static let defaultFontName = "CourierPrimeCode-Regular"
    static let displayName = "Courier Prime Code"
    static let notice = "Courier Prime Code © 2015 Quote-Unquote Apps, licensed under the SIL Open Font License 1.1.\n"
        + "Terminal by SwiftTerm © Miguel de Icaza and contributors, MIT License.\n"
        + "License texts: Claude Agent.app/Contents/Resources/Licenses"

    /// Makes the bundled fonts available to this app only (nothing is installed system-wide).
    static func register() {
        guard let dir = Bundle.main.resourceURL?.appendingPathComponent("Fonts", isDirectory: true),
              let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
        else { return }
        let fonts = files.filter { ["ttf", "otf"].contains($0.pathExtension.lowercased()) }
        // Already-registered fonts (e.g. also installed in ~/Library/Fonts) just report an error we can ignore.
        CTFontManagerRegisterFontURLs(fonts as CFArray, .process, true, nil)
    }

    static var licenseURL: URL? {
        Bundle.main.resourceURL?.appendingPathComponent("Fonts/OFL.txt")
    }
}
