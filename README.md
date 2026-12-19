# Perch

A shelf for files in transit. Start dragging a file anywhere and a small shelf slides in at the nearest screen edge. Drop files on it, switch apps or spaces, then drag them back out where you need them.

- Lives in the menu bar; no Dock icon.
- Holds references to the originals. Nothing is copied or moved.
- Drag one file out, or drag from the header to take them all. Files leave the shelf once dropped elsewhere.
- Hides itself when empty. **⌃⌥P** shows or hides it by hand.
- Right-click a file for *Show in Finder* and *Remove from Shelf*.

## Build and run

```
./build.sh run    # builds build/Perch.app and launches it
./test.sh         # unit tests for the store and shelf placement
```

Only the Command Line Tools are needed, no Xcode. Requires macOS 14 or later.

## Not yet

Text and image snippets, file promises (drags from Photos or Mail), multiple shelves, and keeping the shelf across restarts.
