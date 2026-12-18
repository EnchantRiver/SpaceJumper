<p align="center"><img src="Images/AppIcon.png" width="160" alt="SpaceJumper Local's icon: a desktop monitor whose screen shows a jump to lightspeed, in front of a night sky with stars"></p>

# SpaceJumper Local

A GPL-3.0 local fork of [SpaceJumper](https://github.com/alberti42/SpaceJumper) by Andrea Alberti. The app is named **SpaceJumper Local** and has the bundle identifier `io.enchantriver.SpaceJumperLocal`; its executable remains `SpaceJumper`.

**A menu-bar app for macOS that sets how long the animations take when you switch Spaces and when the hidden menu bar and Dock appear, down to no animation at all. It also launches apps with keyboard shortcuts.**

Ever wished you could jump between your Mac's Spaces like a Star Wars starship
making the jump to lightspeed? SpaceJumper Local switches Spaces instantly, without macOS's slide. And
if you'd like to see the jump, you can set how long it takes.

This fork does not include an automatic updater or publish prebuilt releases. See [Installation](#installation) to build it yourself.

Free and open source (GPL-3.0). Requires macOS 15 Sequoia or later; runs natively on
Apple silicon and Intel Macs. Works with System Integrity Protection (SIP)
enabled, as it is on every Mac by default: you do not need to turn it off.

> [!NOTE]
> **Using an older macOS?** [Open an issue](https://github.com/alberti42/SpaceJumper/issues/new) with your macOS version and Mac model. SpaceJumper may be able to support it. The private interfaces for switching Spaces can differ between macOS versions, so you would get a preview build for your macOS; all it takes is to try it and tell what you see in the issue.

macOS has no setting to turn off the animation that plays when you switch
Spaces. "Reduce motion" replaces the slide with a cross-fade, which is still an
animation. SpaceJumper switches with no animation at all: the new Space
appears at once. If you prefer a slide, set its duration: SpaceJumper slides
the Spaces through the same WindowServer operations the Dock uses, and you
choose how long the slide takes.

<p><em>The screenshots below are from upstream SpaceJumper and may differ from this fork; update controls shown in them are not included here.</em></p>

<table>
  <tr>
    <td valign="middle" width="40%"><img src="Images/Menu.png" width="100%" alt="Upstream SpaceJumper menu-bar screenshot; the update command shown is not included in SpaceJumper Local"></td>
    <td valign="middle" width="60%">
      <p>The menu-bar item shows a number for every Space, with the Spaces not
      shown on their display dimmed: the bright number is the Space you are on.</p>
      <p>With more than one display, each display numbers its Spaces from 1, as
      ⌃1 … ⌃9 do, and the current Space of the display where you last clicked,
      activated an app or switched Spaces is underlined. The shortcuts and swipes
      act on the display under the pointer, as in macOS.</p>
    </td>
  </tr>
</table>

<table>
  <tr>
    <td valign="top" width="50%"><img src="Images/Settings-General.png" width="100%" alt="Upstream SpaceJumper Settings, General tab; update controls shown are not included in SpaceJumper Local"></td>
    <td valign="top" width="50%"><img src="Images/Settings-Spaces.png" width="100%" alt="SpaceJumper's Settings, Spaces tab: the transition with Duration, wrap-around and Reduce motion, the shortcuts with the modifier-key field, Go to the previous Space and numbering, and trackpad swipes"></td>
  </tr>
</table>
<table>
  <tr>
    <td valign="top" width="50%"><img src="Images/Settings-Apps.png" width="100%" alt="SpaceJumper's Settings, Apps tab: a list of apps with their recorded shortcuts, such as LibreWolf ⌃⌘L, Emacs ⌃⌘E and MailMate ⌃⌘M; BusyCal's ⌃⌘B is used by another app and forced to take priority over it"></td>
    <td valign="top" width="50%"><img src="Images/Settings-macOS.png" width="100%" alt="SpaceJumper's Settings, macOS tab: Switch instantly with ⌘Tab, Move the pointer to the app you switch to and the two Mission Control options, the menu bar's hiding, and the Dock's hiding with its wait, push and slide sliders"></td>
  </tr>
</table>

---

## Table of Contents

- [Features](#features)
- [Status](#status)
- [Installation](#installation)
- [Permissions and privacy](#permissions-and-privacy)
- [Troubleshooting](#troubleshooting)
- [How it works](#how-it-works)
- [Building from source](#building-from-source)
- [Related projects](#related-projects)
- [Credits](#credits)
- [License](#license)

---

## Features

- **Keyboard shortcuts**: the modifier keys you choose in Settings, followed by
  ← or → to move one Space, or by 1 … 9 to go to the Space with that number. The modifier
  keys are ⌃ by default, as in macOS's own Mission Control shortcuts; to
  change them, click the field in Settings → Spaces and hold any set of ⌃ ⌥
  ⇧ ⌘ that includes ⌃, ⌥ or ⌘. Both groups use the same modifier keys.
  Either group can be switched off.
- **Previous Space**: a shortcut you record in Settings → Spaces goes back
  to the last Space where you clicked or typed, on the display under the
  pointer; Spaces you only swiped or switched through do not count (this
  needs Accessibility access). Pressed again, it returns. It has no keys until you record some, and it gets the
  same check against other apps as the app shortcuts.
- **App shortcuts**: in Settings → Apps, give an app a shortcut (⌃⌘M for
  MailMate, for example) that switches to the Space with the app's frontmost
  window, full-screen or not, and brings the app forward. An app that is not
  open is opened. A new app gets ⌃⌘ and a letter of its name; click the
  shortcut and press any other combination to change it, as in System
  Settings. With Accessibility access, SpaceJumper checks whether another app
  already uses the combination and, if one does, does not listen for it
  unless you switch on "Force … to take priority over the other app"; it
  also brings the app
  forward again if macOS gives the focus to another app during the switch.
- **Trackpad swipes** between Spaces switch instantly too (on by default; can be
  switched off in Settings). This needs Accessibility access; see
  [Permissions and privacy](#permissions-and-privacy).
- **⌘Tab** (off by default): when ⌘Tab or the Dock activates an app with no
  window on the current Space, SpaceJumper switches to the Space of its
  frontmost window, instantly or with your slide. Turn it on in Settings →
  macOS, and turn off macOS's own option below it, which would slide. It
  needs Accessibility access.
- **Pointer follows the focus** (off by default): when a window gets the
  keyboard focus (⌘Tab, ⌘\`, an app shortcut, a click in the Dock or Mission
  Control), the pointer moves to its centre. If your last click was on that
  app, the pointer stays where it is. When you quit or hide the active app,
  the pointer stays too. Turn it on in Settings → macOS; it
  needs Accessibility access.
- **Menu-bar item** showing a number for every Space, with the Spaces not
  shown on their display dimmed. Instead it can show the number of each
  display's current Space, or the number of the current Space alone (Settings
  → General → Menu Bar). Each display numbers its Spaces from 1, as ⌃1 … ⌃9
  do. The numbers can have a frame, to tell them apart from other numbers
  in the menu bar: an outline or a filled shape with the number cut out, as a
  rounded rectangle or a capsule. With the current Space alone, a full-screen
  Space can also show the name Mission Control shows: the app, or both apps
  in split view (off by default). With more than one display, the current
  Space of the display where you last clicked, activated an app or
  switched Spaces is underlined (can be switched off).
- **Settings window** (Settings… in the menu, ⌘,), shown
  [above](#spacejumper-local). Besides the options in this list, it lists the
  macOS shortcuts that use the same keys, and
  shows the macOS settings that affect SpaceJumper: how swiping between Spaces
  is set in Trackpad settings, whether macOS switches Spaces when an app is
  activated, whether macOS rearranges Spaces by recent use, and whether the
  Dock hides. The last three have a switch; System Settings… opens the pane
  where macOS shows a setting.
- **Numbering**, for the menu bar and ⌃1 … ⌃9, chosen in Settings →
  Shortcuts. Every Space (the default): each Space by its position in Mission
  Control, full-screen apps included. Desktops only: only desktops, as Mission
  Control names them ("Desktop 1", "Desktop 2", …) and macOS's "Switch to
  Desktop N" shortcuts count them; the menu bar shows "F" on a full-screen
  Space. ⌃← and ⌃→ include full-screen Spaces and stop at the first and last
  Space, as macOS does without SpaceJumper.
- **Transition** (off by default): a slide of the duration you choose, 0 to
  500 ms in 10 ms steps, for the shortcuts, swipes and ⌘Tab. SpaceJumper
  slides the Spaces through the same WindowServer operations the Dock uses,
  and ⌃1 … ⌃9 slide straight to the Space. With Reduce motion on
  (System Settings → Accessibility → Motion), the Spaces cross-fade instead,
  as macOS does without SpaceJumper; to keep the slide while Reduce motion
  stays on for the rest of macOS, turn off "Cross-fade when Reduce motion is
  on" in Settings → Spaces.
- **Wrap around** (off by default): ⌃← ⌃→ and trackpad swipes go from the last
  Space to the first and back. When macOS requires the Mission Control
  fallback, SpaceJumper observes edge swipes in listen-only mode (requiring
  Input Monitoring) and wraps through Mission Control without blocking the
  native event; ordinary swipes keep macOS's native animation. If macOS 27.3
  rejects `WindowManager` Accessibility despite a scoped grant, the opt-in
  **Settings → Spaces → Use macOS desktop shortcuts** option can route
  single-display, non-fullscreen switches and wraps through existing enabled
  `⌃1`–`⌃9` (*Switch to Desktop N*) shortcuts when event posting
  (`CGPreflightPostEventAccess`) is allowed.
- **Hidden menu bar** (Settings → macOS → Menu Bar): choose macOS's
  "Automatically hide and show the menu bar", and, with "Show the menu bar
  sooner" (off by default), the hidden menu bar slides in when the pointer
  reaches the top edge instead of after macOS's wait (350 ms or longer). See
  [The hidden menu bar](#the-hidden-menu-bar).
- **Hidden Dock** (Settings → macOS → Dock): switch macOS's "Automatically
  hide and show the Dock" on or off, and set how long the hidden Dock waits
  on desktops, how long the pointer pushes in full-screen apps (0 for both
  makes it appear as soon as the pointer reaches the edge), and how long it
  slides. Restore Defaults removes these settings. See
  [The hidden Dock](#the-hidden-dock).
- **Several displays**: the shortcuts and swipes act on the display under the pointer, as in macOS.
- **Open at login**, through a per-user LaunchAgent managed by the app.
- **No automatic updates**: this fork has no updater and does not check for or
  download releases. Build a newer revision from source when you choose.
- **Works with System Integrity Protection (SIP) enabled**, as it is on every
  Mac by default: you do not need to turn it off. SpaceJumper loads no code
  into other processes.

## Status

SpaceJumper relies on private macOS interfaces (see
[How it works](#how-it-works)), which Apple can change in any update.

Tested on macOS 27.0.1 and 27.2.1, with one display and with two (the second
an iPad through Sidecar); also reported working on macOS 15 Sequoia.

Not yet tested:

- macOS 26. If you find a problem, please open an
  [issue](https://github.com/alberti42/SpaceJumper/issues).

## Installation

Build the app from this checkout and open it:

```sh
make app
open build/SpaceJumper.app
```

1. On macOS 27.3 or later, open System Settings → Privacy & Security →
   System & App Protection Override. Select **SpaceJumper Local**, then
   **Choose Apps** and `/System/Library/CoreServices/WindowManager.app` if offered.
   Cancel any full override prompt. Even with a scoped UI grant, macOS 27.3
   can still reject `WindowManager` Accessibility (and if the target is
   unavailable, the scoped `WindowManager` fallback cannot be enabled). In that
   case, you can opt into **Settings → Spaces → Use macOS desktop shortcuts**
   to switch non-fullscreen desktops on one display using existing enabled
   `⌃1`–`⌃9` (*Switch to Desktop N*) shortcuts (requires event posting via
   `CGPreflightPostEventAccess`, plus Input Monitoring via
   `Privacy_ListenEvent` for wrap-around swipes; if event posting is not
   allowed, only manual native keys work and automatic wrap cannot be promised).
   Earlier versions use the Accessibility pane. Wrap-around swipes on the
   Mission Control fallback also require Input Monitoring
   (`Privacy_ListenEvent`). See [Permissions and privacy](#permissions-and-privacy).
2. This fork has a different bundle identifier from upstream SpaceJumper, so
   macOS treats it as a separate app. Grant Accessibility permission to
   **SpaceJumper Local** even if you already granted it to SpaceJumper.
3. If macOS's own shortcuts use the same keys, Settings → Spaces lists them
   under Conflicts, with a button that opens Keyboard Shortcuts, where you
   turn them off.
4. To start SpaceJumper Local when you log in, turn on Open at Login in Settings.

To report a security problem privately, see [SECURITY.md](SECURITY.md).

## Permissions and privacy

- The keyboard shortcuts normally need no permission: they are registered
  with `RegisterEventHotKey`, which does not require Accessibility access.
  When SpaceJumper uses the Mission Control fallback, switching with those
  shortcuts needs Accessibility access to `WindowManager`
  (`com.apple.WindowManager`) to select a Space in Mission Control. On macOS
  27.3 and later, SpaceJumper checks specifically for `WindowManager` access
  (a per-app grant for an unrelated app is not treated as sufficient). When
  **Ask Again** is used on the fallback path, it requests `WindowManager`
  access if the targeted option is available, or opens
  `Privacy_Accessibility` in System Settings instead of prompting for
  all-application access if the target key is unavailable. On macOS 27.3,
  `WindowManager` Accessibility can still be rejected despite a scoped UI grant.
  For manual setup in
  System Settings → Privacy & Security → System & App Protection Override, choose apps where
  Apple offers per-app selection and pick
  `/System/Library/CoreServices/WindowManager.app`, and cancel any prompt for a
  full all-application override. As an alternative on the fallback path, the
  opt-in GUI setting **Settings → Spaces → Use macOS desktop shortcuts**
  switches non-fullscreen targets on a single display by posting existing enabled
  system `⌃1`–`⌃9` shortcuts (**Keyboard → Keyboard Shortcuts → Mission Control
  → Switch to Desktop N**); this requires event-posting access
  (`CGPreflightPostEventAccess`), plus Input Monitoring (`Privacy_ListenEvent`)
  for swipe wraps, and makes no automatic system settings changes or automatic
  permission prompts. If event posting is missing, Settings offers
  **Request Event Posting…** to call `CGRequestPostEventAccess()` only on
  explicit user action; note that the OS may present broad permissions in that
  prompt, so cancel it if that is unacceptable. If event posting remains denied,
  Settings shows manual help, only manual native keys work, and automatic wrap
  cannot be promised.
- Instant trackpad swipes on the direct switching path need full Accessibility
  access (System & App Protection Override on macOS 27.3 and later):
  SpaceJumper reads the swipe events before the Dock, drops them and switches
  instead. On the Mission Control fallback, ordinary swipes remain native and
  global Accessibility is not required; when Wrap around is on, SpaceJumper
  uses a listen-only event tap once `WindowManager` access and Input
  Monitoring (`Privacy_ListenEvent`) are granted. Input Monitoring is checked
  without prompting (`CGPreflightListenEventAccess`) and requested
  (`CGRequestListenEventAccess`) only after an explicit user action, opening
  `Privacy_ListenEvent` if needed. Because the fallback wrap-around tap is
  listen-only, it observes edge swipes and triggers Mission Control without
  blocking or modifying the native Dock swipe event; macOS still receives the
  boundary gesture, and full instant swipe interception is not available on
  this path. Settings shows whether access is granted; the app does not request
  permissions automatically at startup. Without access, swipes stay native.
  SpaceJumper only looks at the trackpad's Dock swipe events and, before macOS
  27.2.1, when a swipe begins, at the Dock's accessibility elements to tell
  whether App Exposé is open. It does not read the keyboard.
- Moving the pointer with the focus needs Accessibility access: SpaceJumper
  watches which window has the keyboard focus, asks which app is under a
  click, and notes that a key was pressed, not which one. An event tap sees
  clicks and key presses before the apps do and passes them on unchanged.
- The switch on ⌘Tab needs Accessibility access for the same event tap: on
  every Space change macOS makes an app of the new Space active, and
  SpaceJumper tells that apart from your choice by whether you pressed a key
  or clicked since the change. App shortcuts use it too, to bring the app
  forward again when macOS gives the focus to another app during the switch.
  The previous-Space shortcut uses it to tell the Spaces where you clicked
  or typed from those you only passed through.
- App shortcuts use Accessibility access in three more ways. While you record
  a shortcut, SpaceJumper switches off every app's global shortcuts, so that
  the keys reach the field. After you record one, it presses the combination
  for you once (a posted key event) and watches with a second event tap
  whether the press gets past the other apps; it swallows the press there, so
  no app receives it, unless another app took it first. And a shortcut you
  force to take priority is caught by a third event tap, before the other
  app's shortcut; that tap swallows only the combinations you took and passes
  every other key on unchanged.
  SpaceJumper reads the window list
  for window numbers and owners only (not titles or contents, which would
  need Screen Recording access) and asks WindowServer which Space each window
  is on. The switches for macOS settings in Settings → macOS change the
  macOS preferences `AppleSpacesSwitchOnActivate` and `mru-spaces` and the
  Dock's keys (see [The hidden Dock](#the-hidden-dock)); SpaceJumper changes
  them only when you use one of them.
- SpaceJumper Local includes no software updater and makes no network requests
  to check for or download updates. To update, build a newer revision yourself.
- SpaceJumper Local collects no data.
- Its settings (modifier keys, shortcut groups, swipes, wrapping, ⌘Tab) are stored in
  `~/Library/Preferences/io.enchantriver.SpaceJumperLocal.plist`.

## Troubleshooting

When something does not work as expected, choose **Copy Diagnostics…** in
SpaceJumper's menu. SpaceJumper copies a report to your clipboard: versions,
permissions, your displays and Spaces, the settings of SpaceJumper and macOS,
the apps that intercept swipes or key presses, and SpaceJumper's recent
activity. Nothing is sent over the Internet: it is plain text you can read
and edit. The report may show the cause, for example a missing permission or
another app that takes the swipes away; if not, paste it into an
[issue](https://github.com/alberti42/SpaceJumper/issues) and say what you did.

Common cases:

- **Swipes switch with macOS's animation.** SpaceJumper lacks Accessibility
  access, or "Switch instantly on trackpad swipes" is off. Settings →
  Shortcuts shows both.
- **Swipes do nothing.** Check how many fingers macOS uses: Settings →
  Shortcuts shows "Swipe set in macOS" (Trackpad → More Gestures → Swipe
  between full-screen applications). Choosing Dragging style Three Finger Drag
  in Accessibility → Pointer Control → Trackpad Options moves this swipe to
  four fingers.
- **A swipe at the first or last desktop does nothing.** There is no Space
  in that direction. Turn on "Wrap around from the last Space to the first"
  to go to the other end. On macOS's Mission Control fallback, this requires
  `WindowManager` Accessibility access and Input Monitoring
  (`Privacy_ListenEvent`), or—if 27.3 rejects `WindowManager` despite a scoped
  grant—the opt-in **Settings → Spaces → Use macOS desktop shortcuts** route
  with `CGPreflightPostEventAccess`, Input Monitoring (`Privacy_ListenEvent`),
  and enabled `⌃1`–`⌃9` (*Switch to Desktop N*) shortcuts for one-display
  non-fullscreen targets. Without required permissions (or if event posting is
  not allowed), macOS handles the swipe natively, only manual native keys work,
  and automatic wrap cannot be promised.
- **A shortcut switches with the animation, or twice.** A macOS shortcut on the
  same keys is still on. Settings → Spaces lists it under Conflicts, with a
  button to Keyboard Shortcuts. Or choose other modifier keys.
- **An app shortcut does nothing, or another app reacts too.** Another app uses
  the same keys. macOS lets two apps register the same keys without an error:
  both then receive the key press, or an app that intercepts keys takes it
  first. Settings → Apps shows "Another app uses …" when SpaceJumper's check
  found it (it needs Accessibility access); shortcuts added before
  SpaceJumper 0.9 are not checked until you click Check All. Record another
  combination, change the other app's shortcut, or switch on "Force … to
  take priority over the other app". The check presses the keys for you, so
  the other app reacts once. Menu shortcuts of apps (⌘Q, ⌥⌘←) are not found:
  a global shortcut takes them from every app.
- **⌘Tab to an app on another Space still slides.** The macOS option "When
  switching to an application, switch to a Space with open windows for the
  application" is on, or "Switch instantly with ⌘Tab" is off. Settings →
  macOS shows both.
- **⌘Tab to a hidden app on another Space slides.** This is macOS's own
  switch. When ⌘Tab shows a hidden app (⌘H) again on another Space, macOS
  switches there with its own slide, even with its option "When switching to
  an application, switch to a Space with open windows for the application"
  off. This is inconsistent in macOS: it ignores the option you turned off for
  hidden apps, and only Apple can fix it. macOS can start this switch before
  SpaceJumper learns that the app was activated; if SpaceJumper switched too,
  the two switches would compete. SpaceJumper therefore leaves hidden apps to
  macOS. The cost is small: a hidden app on another Space is rare, and for it
  you get macOS's usual slide; everything else works as before.
- **⌘Tab no longer changes the Space.** SpaceJumper's "Switch instantly with
  ⌘Tab" and macOS's own option "When switching to an application, switch to a
  Space with open windows for the application" are both off, so neither
  switches. Turn one of them on in Settings → macOS: SpaceJumper's for an
  instant switch, or macOS's (the switch below it) for macOS's slide.
- **Desktops show no name in the menu bar.** macOS gives desktops no names:
  Mission Control calls them "Desktop 1", "Desktop 2", …, and with Numbering
  set to Every Space that name can differ from the number in the menu bar
  (Desktop 2 is Space 3 when a full-screen app comes before it). SpaceJumper
  therefore shows the name of full-screen Spaces only. Naming desktops
  yourself, in Mission Control too, takes code loaded into the Dock, which
  requires System Integrity Protection (SIP) to be disabled. SpaceJumper is
  made to work with SIP enabled and loads no code into other processes. If
  you accept disabling SIP,
  [spaces-renamer](https://github.com/dado3212/spaces-renamer) names your
  Spaces.
- **Space numbers change by themselves.** macOS's "Automatically rearrange
  Spaces based on most recent use" is on. Turn it off in Settings → macOS, or in
  Desktop & Dock → Mission Control, to keep the order you set.
- **Mission Control flickers and shows dark frames when a top hot corner opens
  it.** This is macOS's own behaviour. In Mission Control, the bar of Spaces at
  the top expands into thumbnails of every Space when the pointer is near the
  top, and macOS draws all of them at once. A top corner leaves the pointer
  there, so the bar expands right after Mission Control opens. F3, a swipe or a
  bottom corner leave the pointer lower, and the bar keeps showing names only.
  Use a bottom corner (Desktop & Dock → Hot Corners). The Dock reads
  `spacesbar-delay` (0.1 s when not set), `spacesbar-distance` (64) and
  `spacesbar-angle`, which seem to set when the bar expands; changing them is
  untested.

For a detailed log to attach to an issue, run

```sh
/usr/bin/log stream --level debug --predicate 'subsystem == "io.alberti42.SpaceJumper"'
```

in Terminal, repeat the problem, and attach the output.

## How it works

### Keyboard shortcuts

The animation is drawn by the Dock: the macOS process that shows the Dock at
the edge of the screen also manages Spaces, Mission Control and the slide
between Spaces. When you switch Spaces, the Dock shows both Spaces, slides them
across the screen, and then tells WindowServer, the macOS process that puts
all windows on screen, to make the new Space current. WindowServer makes that
change at once.

SpaceJumper sends WindowServer the same three requests the Dock sends,
without the slide: show the new Space, make it current, hide the other Spaces.
It uses SkyLight's bridged window-management operations
(`SLSBridgedShowSpacesOperation`, `SLSBridgedManagedDisplaySetCurrentSpaceOperation`,
`SLSBridgedHideSpacesOperation`). SkyLight is the private framework through
which apps and the Dock talk to WindowServer.

The plain SkyLight functions are not enough. Called from an app other than the
Dock, `SLSManagedDisplaySetCurrentSpace` changes the Space, but
`SLSShowSpaces` and `SLSHideSpaces` are refused, so the windows of both Spaces
stay on screen. The bridged operations are accepted on supported macOS builds.
Some newer builds may reject them even though the asynchronous submit call
returns success. SpaceJumper checks this with a synchronous, read-only bridge
operation on macOS 27.3 and later. If WindowServer rejects that probe,
SpaceJumper's Space-switch actions (including keyboard shortcuts and
command-line switches) use Mission Control's accessibility tree instead: the
app opens Mission Control, presses the target Space button, then checks the
current Space reported by WindowServer for the selected display. The GUI
runs this work in the background so an AX timeout cannot stall the menu bar.
The CLI waits synchronously, polls the requested display for up to three
seconds for WindowServer to confirm the switch, and reports failures. Copy
Diagnostics… and `--list` identify this fallback.

The fallback uses `WindowManager` (`com.apple.WindowManager`)
accessibility controls (`mc.spaces.list`) and may change in a future macOS
release. On macOS 27.3 and later, SpaceJumper dynamically looks up
`kAXTrustedCheckOptionTargetBundleIdentifier` for `com.apple.WindowManager` for
Mission Control switching and `kAXTrustedCheckTargetAllApplications` (System &
App Protection Override) for direct-path event-tap checks (preserving
`AXIsProcessTrusted()` on earlier macOS releases and compiling on older SDKs).
On the Mission Control fallback path, **Ask Again** requests only
`com.apple.WindowManager` access when the target key is available, and opens
`Privacy_Accessibility` instead of prompting for all-application access when it
is not; for manual setup, choose apps where Apple offers per-app selection,
pick `/System/Library/CoreServices/WindowManager.app`, and cancel any prompt
for a full override. Wrap-around edge swipes on the fallback use a listen-only
event tap (`CGEvent.tapCreate`) gated by non-prompting Input Monitoring
preflight (`CGPreflightListenEventAccess`) and `WindowManager` access, without
requiring global Accessibility; `CGRequestListenEventAccess` is called only
after an explicit user action, opening `Privacy_ListenEvent` if needed.
SpaceJumper does not change privacy settings or request access automatically.
Without access, its Space-switching hotkeys are left unregistered so they do
not consume keys they cannot handle; the menu and Settings point to
`Privacy_Accessibility` or `Privacy_ListenEvent` as needed. If Mission Control
cannot expose an unambiguous target, or WindowServer does not confirm it, the
switch fails instead of claiming success. SpaceJumper reads the selected
display's current Space from its entry in WindowServer's managed display-spaces
list, not from a global active-Space ID: the pointer display may differ from
the keyboard-active display. On multi-display setups, SpaceJumper identifies
that display's AX list by its display ID or by a frame contained unambiguously
within that display. It never infers the target display from list/button
counts; if identity or geometry is ambiguous, switching and cleanup fail
closed. The fallback uses macOS's Mission Control animation, so SpaceJumper's
custom slide/fade duration does not apply. On these builds, ordinary trackpad
swipes and Mission Control shortcuts remain native. With Wrap around on, the
listen-only tap observes Dock swipe events at an end Space and selects the
opposite end through Mission Control; because it is listen-only, it cannot
block or modify the native swipe event before the Dock sees it, so macOS still
receives the boundary gesture while SpaceJumper wraps. The `WindowManager`
Mission Control fallback does not synthesize keyboard events or Dock swipes,
avoiding a native and SpaceJumper switch for one gesture; unrelated keyboard
combinations remain untouched. However, macOS 27.3 can still reject
`WindowManager` Accessibility despite a scoped UI grant. When that happens,
users can opt into **Settings → Spaces → Use macOS desktop shortcuts** in the
GUI: for non-fullscreen targets on a single display, SpaceJumper posts existing
enabled system `⌃1`–`⌃9` shortcuts (**Keyboard → Keyboard Shortcuts → Mission
Control → Switch to Desktop N**), checked without prompting via
`CGPreflightPostEventAccess` (and Input Monitoring via `Privacy_ListenEvent`
for swipe wraps), without changing macOS settings automatically or prompting
at startup. When event posting is missing, **Request Event Posting…** calls
`CGRequestPostEventAccess()` only on explicit user action; the OS may present
broad permissions in that prompt—cancel if unacceptable. If event posting is
still denied, Settings shows manual help, only manual native keys work, and
automatic wrap cannot be promised.
Native swipe behavior still depends on the user's Trackpad settings. Other
macOS builds keep the existing direct SkyLight path. Synthetic Dock-swipe
events are not used: the old field-based recipe no longer works on macOS 27, and
newer recipes depend on undocumented HID-event attachment behavior.

With a transition duration set, SpaceJumper slides the Spaces with the
operations the Dock uses, and sets the duration itself: it shows the new
Space shifted one screen width to the side, moves both Spaces across the
screen about 120 times a second
(`SLSBridgedSpaceSetTransformOperation`), and then sends the same three
requests and puts both Spaces back in place.

With Reduce motion on, SpaceJumper asks WindowServer to freeze the screen
(`SLSNewTransition`, a fade), switches at once underneath, and lets
WindowServer dissolve the frozen picture into the new Space
(`SLSInvokeTransition`). The whole picture fades, so the windows keep their
order throughout.

### App shortcuts

Each app shortcut is a global hotkey (`RegisterEventHotKey`). macOS accepts
a hotkey that another app has registered too, and then gives the key press
to both apps. To find out whether another app uses a combination, SpaceJumper
posts the key press and watches for it with an event tap at the annotated
session level. Key presses pass, in order: event taps at the HID level, event
taps at the session level, the hotkeys of all apps, event taps at the
annotated session level, and the frontmost app. A press that reaches
SpaceJumper's tap was taken by no hotkey and no other tap, and the tap
swallows it. While the check runs, SpaceJumper's own hotkeys are
unregistered.

A shortcut forced to take priority is caught by an event tap at the HID level
instead, which comes before the other app's hotkey and swallows the press.
While a shortcut field records, SpaceJumper calls
`PushSymbolicHotKeyMode(kHIHotKeyModeAllDisabled)`, which switches off the
hotkeys of every app, so that a combination another app uses reaches the
field.

### Trackpad swipes

A swipe between Spaces reaches the Dock as a series of "Dock swipe" events:
began, changed (with the distance moved), ended. SpaceJumper watches them
with an event tap placed before the Dock. It drops the began event, so the
Dock never starts its slide; at the first changed event that moved, it
switches one Space in that direction, as the keyboard shortcuts do. From macOS
27 on, the ended event is passed on with its motion set to zero, because the
Dock needs it to finish the gesture. Swipes inside Mission Control are
intercepted in the same way. Before macOS 27.2.1, swipes inside App Exposé
are left to the Dock, which does not switch Spaces there; SpaceJumper
recognises App Exposé from the Dock's accessibility elements when a swipe
begins. From macOS 27.2.1 on, macOS switches Spaces in App Exposé too, so
SpaceJumper intercepts those swipes as well.

### ⌘Tab

With the macOS option "When switching to an application, switch to a Space
with open windows for the application" on, an app that ⌘Tab activates brings
its windows forward, even on another Space. WindowServer tells the Dock that a
window appeared on a Space you are not on, and the Dock slides there. With the
option off, macOS honors your choice: the app becomes active, but no window
comes forward on another Space, and the Dock does not switch.

SpaceJumper takes over from there. macOS tells every app when another app
becomes active. SpaceJumper then lists that app's windows, front to back, asks
WindowServer which Space each one is on (`SLSCopySpacesForWindows`) and whether
it is shown (window attributes from SkyLight's window iterator), and switches
to the Space of the frontmost shown window. A minimized window is not shown,
so an app whose windows are all minimized leaves the Space as it is, as macOS
does without SpaceJumper.

On every Space change, whoever starts it, WindowServer also makes an app of
the new Space active, sometimes one with no window there, such as Finder.
SpaceJumper must not follow that activation, or it would switch away from the
Space just reached. An activation counts as WindowServer's while WindowServer
already reports the new Space and macOS has not yet announced the change, and
after the announcement until you press a key or click. The event tap that
sees your key presses and clicks needs Accessibility access. When
SpaceJumper's own switch makes WindowServer activate another app, SpaceJumper
activates the app you chose again, once.

SpaceJumper does not handle ⌘Tab to a hidden app (⌘H) on another Space, by
design: macOS switches there with its own slide.
[Troubleshooting](#troubleshooting) explains why.

### The hidden menu bar

macOS shows a hidden menu bar after the pointer has rested at the top edge;
the wait measured 347–1181 ms on macOS 27.0.1. No setting changes it. With
"Show the menu bar sooner" on, SpaceJumper samples the pointer 60 times a
second and, when it reaches the top edge (after "Wait before showing", 0 by
default), asks WindowServer to show the menu bar on that display
(`SLSSetMenuBarVisibilityOverrideOnDisplay`). The menu bar then slides in as
it does for macOS, for 0.15 s; only macOS can change that.

SpaceJumper gives the menu bar back to macOS in one of two ways:

- When macOS shows the menu bar itself, which it announces to every app,
  SpaceJumper lets go at once. Nothing changes on screen, and macOS hides
  the menu bar later, as usual.
- Otherwise, when the pointer has been below the menu bar for 0.2 s, the menu
  bar hides. An open menu keeps it shown, as macOS does.

The 0.2 s has no control in Settings. To try another value (in
milliseconds; SpaceJumper reads it within 5 s):

```sh
defaults write io.enchantriver.SpaceJumperLocal menuBarHideDelayMilliseconds -int 300
defaults delete io.enchantriver.SpaceJumperLocal menuBarHideDelayMilliseconds   # back to 200
```

A value close to 0 can make the menu bar hide and show again, when macOS's
own wait was still counting.

"Automatically hide and show the menu bar" is the setting in System Settings
→ Menu Bar. SpaceJumper changes it as System Settings does:
`com.apple.controlcenter AutoHideMenuBarOption` for the choice, the global
`_HIHideMenuBar` and `CGSSetMenuBarAutohideEnabled` for desktops, and the
global `AppleMenuBarVisibleInFullscreen` for full-screen apps.

### The hidden Dock

With "Automatically hide and show the Dock" on, the Dock waits before it
appears, and it waits differently on a desktop and in a full-screen app:

- On a desktop, it appears after the pointer has rested at the edge for
  `autohide-delay` seconds (0.15 s when the key is not set).
- In a full-screen app, `autohide-delay` has no effect. The pointer must keep
  pushing against the edge for `digduration-duration` seconds (0.25 s when
  the key is not set). A pause of more than 0.1 s, or a push that drifts
  sideways, starts the count again, and a pointer resting at the edge never
  shows the Dock.

The Dock then slides in, for a time multiplied by `autohide-time-modifier`
(1 when the key is not set; 0 shows the Dock without the slide).

These are keys of `com.apple.dock` that System Settings does not show.
SpaceJumper changes them in Settings → macOS → Dock:

| Setting in SpaceJumper | Keys it writes |
|---|---|
| Wait on desktops | `autohide-delay`, in seconds; macOS's 150 ms deletes it |
| Push in full-screen apps | `digduration-duration`, in seconds; macOS's 250 ms deletes it |
| Slide duration | `autohide-time-modifier`, the share shown (0 for Off); 100 % deletes it |
| Restore Defaults | deletes all three |

The Dock reads these keys only when it starts, so SpaceJumper restarts it
after a change, as `killall Dock` does. "Automatically hide and show the Dock"
itself is the setting in System Settings → Desktop & Dock; SpaceJumper changes
it through the same call as System Settings, and the Dock follows without a
restart.

To do the same in Terminal, or to undo it without SpaceJumper:

```sh
# No wait on desktops and no push in full-screen apps
defaults write com.apple.dock autohide-delay -float 0
defaults write com.apple.dock digduration-duration -float 0
# No slide
defaults write com.apple.dock autohide-time-modifier -float 0
killall Dock

# Undo
defaults delete com.apple.dock autohide-delay
defaults delete com.apple.dock digduration-duration
defaults delete com.apple.dock autohide-time-modifier
killall Dock
```

## Building from source

Requires the Swift 6.2 toolchain or later (Xcode or the Command Line Tools).
No Xcode project is involved.

```sh
make app     # build/SpaceJumper.app, signed ad hoc
make run     # build and open it
make test    # run the tests
```

Open the app from the Finder or with `open build/SpaceJumper.app`. Started
from a shell as `Contents/MacOS/SpaceJumper`, macOS attributes its
Accessibility request to the shell. macOS also ties the Accessibility
permission to the app's signature: an app signed ad hoc gets a new signature
with every build, so the permission has to be granted again after each build.
A build signed with a Developer ID keeps it.

`ARCHS=universal make app` builds for Apple silicon and Intel; the default is
this Mac's architecture. To sign with a Developer ID, set `SIGN_IDENTITY`:

```sh
SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" make app
```

The app uses the fork-specific bundle identifier
`io.enchantriver.SpaceJumperLocal`. The fork does not include an updater or
automatic update checks; rebuild from source to use a newer revision.

The executable also takes commands, which switch once and exit:

```sh
build/SpaceJumper.app/Contents/MacOS/SpaceJumper --list            # displays and Spaces
build/SpaceJumper.app/Contents/MacOS/SpaceJumper --move right
build/SpaceJumper.app/Contents/MacOS/SpaceJumper --desktop 2
```

## Related projects

- [InstantSpaceSwitcher](https://github.com/jurplel/InstantSpaceSwitcher) skips
  the animation by sending the Dock a trackpad swipe with a very high velocity,
  so the Dock still makes the switch. On its direct path, SpaceJumper creates
  no swipe events of its own: it switches through WindowServer itself (see
  [How it works](#how-it-works)), and it adds a slide of the duration you
  choose, the menu-bar number, ⌃1 … ⌃9 and wrap-around.
- [yabai](https://github.com/asmvik/yabai) is a tiling window manager that
  also moves windows between Spaces and switches Spaces, partly through code it
  loads into the Dock, which requires System Integrity Protection to be partly
  disabled. SpaceJumper manages no windows and loads no code into the Dock; it
  only switches Spaces.
- [SpaceHopper](https://github.com/Mor-Li/SpaceHopper) switches desktops through
  yabai, or in its "lite" version through macOS's own "Switch to Desktop N"
  shortcuts, which keep macOS's animation.

## Credits

- [InstantSpaceSwitcher](https://github.com/jurplel/InstantSpaceSwitcher) by
  jurplel: its findings on the Dock's swipe events, namely the event fields and
  the handling of the ended event on macOS 27. SpaceJumper intercepts trackpad
  swipes with them.
- [yabai](https://github.com/asmvik/yabai) by asmvik: how to look up SkyLight's
  private perform function for the bridged operations
  ([#2788](https://github.com/asmvik/yabai/issues/2788)).
- [SpaceId](https://github.com/dshnkao/SpaceId) by dshnkao: the idea of a
  menu-bar label for every Space or every display
  ([#4](https://github.com/alberti42/SpaceJumper/issues/4)). SpaceJumper's
  code for it is its own.

The app was created with AI assistance (Claude).

## License

[GNU General Public License v3.0](LICENSE)
