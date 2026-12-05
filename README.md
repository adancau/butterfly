# Butterfly

A fast and lightweight, no-frills Godot 4.8+ addon for side-by-side script editing, with split panes and tabs

<img width="3073" height="1706" alt="Butterfly split-pane script editor" src="https://github.com/user-attachments/assets/df8637d0-0ff3-4668-a767-8c52077de5a3" />

## Note

I vibe-coded this for my own use, based on my own preferences and use cases. I was interested in getting something set up quickly and efficiently, with 'it just works' and 'it's stable and fast' being the only considerations. Code quality was not amongst them. I am not planning to turn this into a major project (I am using it for my daily work, not making it my daily work), nor to implement new features beyond my immediate needs. Even so, I believe some people might find it useful.

The addon is built using Godot's own controls. This helps it look and behave consistently with the rest of the Godot IDE. Simplicity helps keep things stable. E.g. the tab bar - it's single line, because it uses Godot's `TabBar` implementation, and I have no plans to roll my own, even if that means multi-line won't happen.


## Features

- Dual script panes with drag-and-drop support for tabs
- Custom split by dragging the divider. Double-clicking the divider resets the split to 50/50
- Persistent split layout state across sessions. Tabs are restored when re-opening Godot
- Option to have Help pages and definition lookups always open in the opposite pane
- Configurable preferences under **Editor -> Editor Settings -> Butterfly**. Some of the highlights:
  - show / hide all tab close buttons, or show close buttons only on the active tabs
  - show / hide all icons / file extensions on tabs, or show / hide them only for a custom list of file extensions
  - set a maximum tab width
  - dim the inactive pane by a custom amount
  - extend the active pane by a custom amount (can be temporarily overridden by dragging the divider)

## Installation

1. Copy `addons/butterfly` into your Godot project's `addons/` directory
2. Open **Project -> Project Settings -> Plugins** and enable **Butterfly**

## License

MIT — see [LICENSE](LICENSE) for details.
