# Perch

<img src="assets/demo.gif" width="720" alt="Perch demo: an island opens from the notch, takes four files, shrinks to a count beside the notch, and reopens">

A shelf for files in transit that lives in the notch. Start dragging a file anywhere and an island grows out of the notch. Drop files on it, switch apps or spaces, then drag them back out where you need them.

- Lives in the menu bar; no Dock icon.
- Holds references to the originals. Nothing is copied or moved.
- Also takes drags from apps like Photos and Mail. Those have no file on disk yet, so Perch has the app write one into its cache folder, which is emptied on each launch.
- Drag one file out, or drag from the header to take them all. Files leave the shelf once dropped elsewhere.
- While it holds files, a small count sits beside the notch; hover it to open the island again.
- Disappears into the notch when empty. **⌃⌥P** opens or closes it by hand.
- On screens without a notch, the island hangs from the top centre of the menu bar.
- **Start at Login** in the menu bar menu (needs the app in /Applications).
- Right-click a file for *Show in Finder* and *Remove from Shelf*.

## Install

Download **Perch-x.y.z.dmg** from the [latest release](../../releases/latest), open it, and drag **Perch** onto **Applications**. The first launch needs one extra step because the app isn't from the App Store or a registered developer; *Read Me First.txt* in the disk image walks through it. Works on Apple Silicon and Intel.

## Build and run

```
./build.sh run      # builds build/Perch.app and launches it
./build.sh install  # builds, copies to /Applications and launches from there
./test.sh           # unit tests for the store and island geometry
./scripts/release.sh  # universal app in dist/Perch-<version>.dmg
```

Only the Command Line Tools are needed, no Xcode. Requires macOS 14 or later.

## Not yet

Text and image snippets, multiple shelves, and keeping the shelf across restarts.

The demo above is recorded with `Perch --demo <files>`, which plays a fixed sequence over a plain backdrop.
