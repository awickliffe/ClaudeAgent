# Agent CLI

A native macOS app that runs the [Claude Code](https://docs.claude.com/en/docs/claude-code) CLI in tabs, one agent per tab.

When the app starts, and each time you open a new tab, it asks which agent to run (for example **Moriarty (qa)**). It then starts `claude --agent <name>` in that tab. Close the window and your sessions keep running in the background. Bring them back from the Agent CLI icon (`</>` with a cursor) in the menu bar.

## Features

- **Agent picker:** lists the agents in `~/.claude/agents/*.md`, the same files `claude --agent` reads.
  Agents described as `Alias for the qa agent (display name moriarty)` are shown by name, e.g. *Moriarty (qa)*. Their base agents are left out so each one appears only once.
  **Claude** starts a plain session with no agent.
  Below it, the agents you start most often come first, then the rest A–Z. Restarting a session doesn't count as a new use.
- **Run options:** after you pick an agent, the app asks how it should run and starts it with that request. For example, Moriarty offers *One issue* (asks for the issue), *All*, *Loop*, *Sync blockers* and *Demo*. **Custom instructions…** and **Just open** are always there too.
  The options come from the agent's own definition. Claude reads the agent's file (for an alias, also the base file it points to) and your roster notes in `~/.claude/agents/README.txt`. It uses the small Haiku model with no tools and no MCP servers, so nothing can be changed. Each lookup takes a few seconds and costs a fraction of a cent. The result is saved and reused until those files change, so new agents and changed switches are picked up automatically. Agents without a saved result are read in the background when the picker opens. To ask again, use the ↻ button on the options screen.
- **Tabs:** uses native macOS window tabs. ⌘T or the tab bar's **+** opens a new tab and asks for an agent again.
- **Closing the window keeps sessions running:** the red close button (or ⌘⇧W) hides the window and the Dock icon. Every `claude` process keeps running.
- **Menu bar icon:**
  - **Open Current Session**
  - **New Agent Session**
  - **About**
  - **Exit Agent CLI**, which asks first if sessions are still running.

  The menu also shows how many sessions are running.
- **Settings (⌘,):** font, colors, cursor, terminal behavior and session defaults, applied live to open tabs.
- **About:** shows the Claude account you're signed in with (from `claude auth status`) and your Mac user.
- Remembers the last agent and folder you picked.

## Requirements

- macOS 13 Ventura or later
- Xcode 26 or later to build (its `actool` compiles the Icon Composer app icon); the app itself runs on macOS 13+
- The Claude CLI installed and signed in (`claude` on your `PATH` in zsh)

## Build and install

```bash
git clone https://github.com/awickliffe/AgentCLI.git
cd AgentCLI
./build.sh --install
```

`./build.sh` builds `build/Agent CLI.app`. With `--install` it also copies the app to `~/Applications`.

The build signs the app with your first *Apple Development* or *Developer ID Application* certificate. Set `SIGN_IDENTITY` to choose a different one. A stable signature lets macOS remember the permissions you grant. If no certificate is found, the app is signed ad-hoc, and macOS asks again after every rebuild.

To work on the code from the command line:

```bash
swift build
swift run
```

`swift run` starts a bare executable, not an app bundle. It has no menu bar icon and no bundled font. Use Xcode or `./build.sh` to see the real app.

### Working in Xcode

Open `AgentCLI.xcodeproj` and run the **Agent CLI** scheme (⌘R). The project builds the same app bundle as `build.sh`. The bundle includes the icon, the menu bar icon, the bundled font, and the license texts.

- **First open.** Xcode fetches SwiftTerm and asks you to trust its *SwiftTermBuildInfoPlugin*. Click **Trust & Enable**.
- **Signing.** Shared settings live in `Config/Base.xcconfig`. Put your team in `Config/Local.xcconfig`, which git ignores:

  ```
  DEVELOPMENT_TEAM = ABCDE12345
  CODE_SIGN_IDENTITY = Apple Development
  ```

  Without that file, Xcode signs the app to run locally only, and macOS asks for permissions again after each rebuild.
- **Command line.** `xcodebuild` needs a flag to skip the plug-in trust prompt:

  ```bash
  xcodebuild -project AgentCLI.xcodeproj -scheme "Agent CLI" -skipPackagePluginValidation build
  ```

If you add a source file, add it to the Xcode target. `Package.swift` picks it up on its own.

## Keyboard shortcuts

| Shortcut | Action |
| --- | --- |
| ⌘T | New tab (asks for an agent) |
| ⌘W | Close tab (ends that session; asks first if Claude is running) |
| ⌘⇧W | Close window: hides the app, sessions keep running |
| ⌘R | Restart the session in this tab |
| ⌘⇧[ / ⌘⇧] | Previous / next tab |
| ⌘, | Settings |
| ⌘Q | Quit (asks first if sessions are running) |

In the agent picker, use the arrow keys and Return, or double-click an agent.

## Settings

**Appearance**
- Font and size. The default is **Courier Prime Code**, bundled with the app; any installed monospaced font also works
- Theme presets: Claude Dark, Claude Light, Solarized Dark, Solarized Light, Midnight, Terminal Basic
- Text, background, cursor and selection colors
- Background opacity (the window becomes translucent below 100%)
- Cursor shape (block, underline, bar) and blinking

**Terminal**
- Use Option as the Meta key
- Allow mouse reporting (hold Option to select text anyway)
- Scrollback length (applies to new and restarted tabs)
- Show the CLI's task title in the window title

**Sessions**
- Start new tabs in the last folder you used, or in a fixed folder
- Extra arguments added to every `claude` command, e.g. `--model opus` (applies to new and restarted sessions)
- Ask before closing a tab while Claude is running
- Close the tab when Claude exits normally (on by default; after `quit` or `/exit`). If Claude stops with an error, the tab stays open and shows the exit code
- Ask Claude to work out each agent's run options (on by default), and re-read every agent's options
- Reset all settings

## Permissions

The app asks for nothing when it launches. macOS asks only when something actually uses a protected resource. Usually that's a Claude session working with files in Desktop, Documents, Downloads, a cloud-storage folder, an external or network drive, or your Photos or Music library. The prompt says a Claude session started by you wants the access. The app never checks your saved starting folder until you open a session there.

macOS asks for any app that runs the Claude CLI, because the CLI and everything it runs count as this app. To review or change what you've allowed, open **System Settings › Privacy & Security** and look under **Files & Folders** and the related sections.

**If your home folder is a git repository:** Claude Code runs `git status` when it starts. In a repo at `~`, that looks inside every folder in your home directory (Desktop, Documents, Pictures, Library…), so macOS can ask for several folders as soon as a session starts. To stop that, start sessions in a project folder, or tell git not to list untracked files for that one repo:

```bash
git -C ~ config status.showUntrackedFiles no
```

## How it works

Each tab runs:

```
/bin/zsh -l -i -c "exec claude [--agent <name>] [extra arguments] ['<first message>']"
```

It starts in the chosen folder. Running zsh as an interactive login shell gives the session the same `PATH` and environment as Terminal. Environment variables from a parent Claude Code session (`CLAUDECODE`, `CLAUDE_CODE_*`) are removed so they don't affect the child CLI.

The terminal is [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm), pulled in with Swift Package Manager.

The bundled font is registered for this app only when it launches. Nothing is installed system-wide.

## Project layout

```
Package.swift                  SwiftPM manifest (SwiftTerm dependency)
build.sh                       Builds and optionally installs the .app bundle
AgentCLI.xcodeproj             Xcode project (app target, shared scheme)
Config/
  Base.xcconfig                Xcode build settings
  Local.xcconfig               Your signing team (not in git)
Resources/
  Info.plist                   App bundle metadata
  AppIcon.icon                 App icon (Icon Composer; compiled by actool)
  Fonts/                       Courier Prime Code (regular, italic) and its OFL.txt license
  MenuIcon.svg                 Menu bar icon source
  MenuIcon.png, @2x            Menu bar template icon, rendered from MenuIcon.svg
Sources/AgentCLI/
  main.swift                   App entry point
  AppDelegate.swift            Menus, menu bar item, tabs, Dock show/hide, quit
  TabWindowController.swift    One tab: agent picker, then a terminal session
  AgentPickerView.swift        SwiftUI agent picker
  AgentCatalog.swift           Reads ~/.claude/agents; remembers last choices
  Settings.swift               Settings model, persisted in UserDefaults
  SettingsView.swift           SwiftUI Settings window
  About.swift                  About panel with the signed-in Claude account
  BundledFonts.swift           Registers the bundled font; font copyright notice
  Migration.swift              Carries settings over from the old "Claude Agent" app
```

## Troubleshooting

- **An agent's run options look wrong or are missing one:** click ↻ on the options screen to have Claude read the definition again, or use **Custom instructions…**. The more clearly an agent's file (or `~/.claude/agents/README.txt`) says how to start each mode, the better the options will be.

- **"command not found: claude" in a tab:** make sure `claude` is on your `PATH` in an interactive zsh (`zsh -l -i -c 'which claude'`).
- **An agent is missing from the picker:** the agent's `.md` file needs YAML front matter with a `name:` field, and it must be in `~/.claude/agents`.
- **About says "Not signed in":** run `claude auth login` in a tab.
- **The window is gone but the app is running:** click the Agent CLI icon in the menu bar and choose **Open Current Session**.

## Credits and licenses

**Courier Prime Code** is bundled unmodified in `Resources/Fonts`.
Copyright (c) 2015 Quote-Unquote Apps (http://quoteunquoteapps.com), with Reserved Font Name Courier Prime Code. Designed by Alan Dague-Greene.
It's licensed under the [SIL Open Font License, Version 1.1](https://openfontlicense.org). The full license is in [`Resources/Fonts/OFL.txt`](Resources/Fonts/OFL.txt) and ships inside the app at `Contents/Resources/Fonts/OFL.txt`. The About box also shows this notice.

**SwiftTerm**, copyright (c) 2019-2026 Miguel de Icaza and contributors, is used under the MIT License. Swift Package Manager downloads it, so it isn't stored in this repository. Because it's compiled into the app, `build.sh` copies its license into the app at `Contents/Resources/Licenses/SwiftTerm-LICENSE.txt`, next to the font's license.
