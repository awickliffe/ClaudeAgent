import AppKit

/// Asks for a folder with the standard open panel.
///
/// The panel opens as a sheet on the window you clicked in, and only after the current
/// event (a SwiftUI button action) has finished. Running it as a blocking app-wide dialog
/// from inside a SwiftUI action could leave the app spinning without ever showing it.
enum FolderChooser {
    static func choose(startingAt path: String, message: String? = nil,
                       completion: @escaping (String) -> Void) {
        DispatchQueue.main.async {
            let panel = NSOpenPanel()
            panel.canChooseDirectories = true
            panel.canChooseFiles = false
            panel.allowsMultipleSelection = false
            panel.canCreateDirectories = true
            panel.prompt = "Use Folder"
            if let message { panel.message = message }
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: path, isDirectory: &isDir), isDir.boolValue {
                panel.directoryURL = URL(fileURLWithPath: path, isDirectory: true)
            }
            let finish: (NSApplication.ModalResponse) -> Void = { response in
                if response == .OK, let url = panel.url { completion(url.path) }
            }
            NSApp.activate(ignoringOtherApps: true)
            if let window = NSApp.keyWindow ?? NSApp.mainWindow, window.isVisible, window.attachedSheet == nil {
                panel.beginSheetModal(for: window, completionHandler: finish)
            } else {
                panel.begin(completionHandler: finish)
            }
        }
    }
}
