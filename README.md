# Claude Agent

A small macOS app that runs the Claude CLI in tabs, one agent per tab.

- On launch, and for every new tab (⌘T or the tab bar's +), it asks which agent to run.
  The list comes from `~/.claude/agents/*.md`. Named aliases show as "Moriarty (qa)", "Holmes (rca)" and so on.
  "Claude" opens a plain session with no agent.
- Each tab runs `claude --agent <name>` in a login zsh, so PATH matches Terminal. It starts in the folder you pick (home by default).
- ⌘W closes a tab and asks first if Claude is still running. ⌘R restarts an ended session. ⌘⇧[ and ⌘⇧] switch tabs.
- The app remembers the last agent and folder you picked.
- **Closing the window keeps sessions running.** The red close button (or ⌘⇧W) hides the window and the Dock icon. Every `claude` session keeps running.
- **Menu bar icon** (the black robot): Open Claude Code, New Agent Session, About, and Exit Claude Code. It also shows how many sessions are running.
- **Settings (⌘,)**: font, size, text, background, opacity, cursor and selection colors, theme presets, cursor shape and blink, Option as Meta, mouse reporting, scrollback, starting folder, extra `claude` arguments, and whether to confirm before closing a running tab.
- **About** shows the Claude account you're signed in with (from `claude auth status`) and your Mac user.

The terminal is [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm), pulled in with Swift Package Manager.

## Build

    ./build.sh            # builds build/Claude Agent.app
    ./build.sh --install  # also copies it to ~/Applications
