# Web Wallpaper 🖥

A creative macOS menu bar app that turns **any local website** into your live desktop wallpaper. Select a folder containing an `index.html`, and the page renders fullscreen behind your desktop icons on every screen — with animated backgrounds, live clocks, anything the web can do.

## Build

```bash
./build.sh
open "build/Web Wallpaper.app"
```

## Use

1. Launch the app — a 🖥 icon appears in the menu bar (no Dock icon).
2. Click it → **Choose Website Folder…** → pick a folder that contains `index.html` (a [SampleSite/](SampleSite/index.html) is included for testing).
3. The site now plays as your wallpaper on all displays. Click anywhere — mouse clicks pass through to the desktop.

## Settings (menu bar icon)

| Setting | What it does |
|---|---|
| **Hide / Show Wallpaper** | Toggle the wallpaper off (windows removed) and back on |
| **Refresh Now** | Force-reload the page immediately |
| **Auto-Refresh** | Reload interval: 5 s → 1 hour; keeps dynamic sites alive |
| **Reload Page to Refresh** | Master switch for the auto-refresh timer |
| **Start at Login** | Launch automatically when you log in (macOS 13+) |
| **Quit** | Stop the app |

The chosen folder is remembered via a security-scoped bookmark, so the wallpaper restores automatically on the next launch.

## Architecture

- [Sources/main.swift](Sources/main.swift) — single-file Swift app:
  - `Settings` — UserDefaults-backed preferences + security-scoped folder bookmark
  - `WallpaperWindow` — borderless `NSWindow` at desktop level (`CGWindowLevelForKey(.desktopWindow)`), joins all Spaces, ignores mouse events
  - `WallpaperController` — one `WKWebView` per screen, auto-refresh timer, loads `index.html` with file access to the whole folder
  - `AppDelegate` — menu bar status item, `SMAppService` login-item registration
- [build.sh](build.sh) — compiles with `swiftc`, assembles the `.app` bundle, ad-hoc codesigns it.

## Notes

- Requires macOS 13+ (arm64 build; change `-target` in [build.sh](build.sh) for Intel).
- The wallpaper window sits at desktop level, so it stays behind your windows and desktop icons.