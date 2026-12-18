# Security Policy

## Supported versions

SpaceJumper Local is a manually built fork. Rebuild and install the latest source to apply fixes.

## Reporting a vulnerability

Report a vulnerability privately through GitHub: open the [Security tab](https://github.com/alberti42/SpaceJumper/security) of this repository and choose **Report a vulnerability**. Do not open a public issue for a vulnerability.

Include the SpaceJumper version (select SpaceJumper.app in the Finder and choose File → Get Info), the macOS version, and the steps to reproduce the problem.

## What SpaceJumper does that matters for security

- It uses private macOS interfaces: SkyLight's bridged window-management operations, to show, hide and move Spaces and make one current. It loads no code into other processes.
- With "Switch instantly on trackpad swipes" on, it needs Accessibility access. It uses that access for an event tap that sees only the trackpad's gesture and Dock swipe events, and drops or changes them before the Dock does. It does not read the keyboard. Before macOS 27.2.1, when a swipe begins, it reads the identifiers of the Dock's top-level accessibility elements, to tell whether App Exposé is open.
- With "Switch instantly with ⌘Tab" on, "Move the pointer to the app you switch to" on, or an app shortcut set, it runs the event tap described below, which needs Accessibility access. The ⌘Tab switch and the app shortcuts use it only to tell whether you pressed a key or clicked since the last Space change.
- With "Move the pointer to the app you switch to" on, it needs Accessibility access. It watches which window has the keyboard focus (`kAXFocusedWindowChangedNotification`), asks which app is under a click (`AXUIElementCopyElementAtPosition`), and notes that a key was pressed, not which one. An event tap sees mouse and key events before the apps do and passes them on unchanged; it records a click's position, and of a key event only whether a key or modifier went down. It moves the pointer with `CGWarpMouseCursorPosition`.
- The keyboard shortcuts are registered with `RegisterEventHotKey`, which needs no permission.
- It reads the trackpad and Dock preferences it reports in Settings: `com.apple.AppleMultitouchTrackpad` (`TrackpadThreeFingerHorizSwipeGesture`, `TrackpadFourFingerHorizSwipeGesture`) and `com.apple.dock` (`mru-spaces`, `autohide`, `autohide-delay`, `digduration-duration`, `autohide-time-modifier`).
- It writes macOS preferences only when you change them in its Settings: `AppleSpacesSwitchOnActivate` in the global domain, in `com.apple.dock` `mru-spaces` and the keys of Settings → macOS → Dock, and for the menu bar `com.apple.controlcenter AutoHideMenuBarOption` and the global `_HIHideMenuBar` and `AppleMenuBarVisibleInFullscreen` (with `CGSSetMenuBarAutohideEnabled`, as System Settings does). It turns "Automatically hide and show the Dock" on or off through `CoreDockSetAutoHideEnabled`, as System Settings does, and after a change to `mru-spaces` or the other Dock keys it restarts the Dock (`SIGTERM`, as `killall Dock` does).
- With "Show the menu bar sooner" on, it reads the pointer's position 60 times a second (`NSEvent.mouseLocation`, no permission) and shows the menu bar through WindowServer's override (`SLSSetMenuBarVisibilityOverrideOnDisplay`).
- The local fork does not check for or download updates. Open at Login creates a per-user LaunchAgent only when enabled; disabling it removes the agent.
- The Mission Control fallback uses Accessibility scoped to `WindowManager` (`com.apple.WindowManager`) to select the target Space; when the targeted Accessibility option is unavailable, **Ask Again** opens `Privacy_Accessibility` instead of prompting for all-application access. On macOS 27.3, `WindowManager` Accessibility can still be rejected despite a scoped UI grant. When wrapping is enabled, it uses a listen-only event tap (requiring Input Monitoring via `Privacy_ListenEvent`, not global Accessibility) to observe edge swipes without blocking or modifying native events; `CGRequestListenEventAccess` is called only on explicit user action.
- As an opt-in fallback route, **Settings → Spaces → Use macOS desktop shortcuts** switches non-fullscreen targets on a single display by posting existing enabled system `Ctrl+number` (`1`–`9`) shortcuts (**Keyboard → Keyboard Shortcuts → Mission Control → Switch to Desktop N**). Event-posting access is checked without prompting via `CGPreflightPostEventAccess` (plus Input Monitoring via `Privacy_ListenEvent` for wrap-around swipes). It makes no automatic macOS settings changes and never prompts automatically; **Request Event Posting…** calls `CGRequestPostEventAccess` only on explicit user action when this route is active and access is missing (the OS may present broad permissions in that prompt—cancel if unacceptable). If event posting remains denied, manual help is shown, only manual native keys work, and automatic wrap-around cannot be promised.
- The following verification applies only to upstream release ZIPs, not local builds:

  ```sh
  gh attestation verify SpaceJumper.zip --repo alberti42/SpaceJumper
  ```

  The attestation names the workflow (`.github/workflows/draft-release.yml`), the tag and the commit the ZIP was built from.
