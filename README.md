# Unsaid

Slide the backspace key to take words back.

| Gesture | Result |
|---|---|
| Tap or hold backspace | Normal delete and key repeat |
| Drag left from backspace | Ruler appears, text is marked for deletion |
| Drag back right | Text is unmarked |
| Let go | Marked text is deleted |
| Drag fast | Snaps to whole words |
| Hold at the left end | Keeps going through long text |
| Slide your finger up while scrubbing | Cancels |
| Slide your finger down while scrubbing | Takes whole sentences |
| Swipe up from backspace and hold | Opens the Trash Drawer: tap one of the last 10 removals to get it back |
| Swipe up from backspace | Restores the last scrubbed text; again for older ones, up to 10 |

You can also hold backspace first and slide left afterwards. Removed text turns to
dust, is vacuumed into the key, shatters, burns, becomes confetti, falls into a black
hole, glitches, melts, turns to ink or pixelates. Several removals in a row make a combo.
Settings has ruler themes and sound packs, and counts what you have taken back.

## Building

`.github/workflows/build.yml` builds the rootless and RootHide packages on a Mac
runner. Push this folder as the root of a GitHub repository and download the
.deb files from the Actions run.

Locally (rootless): `make clean package FINALPACKAGE=1`

A Linux/WSL build produces the old arm64e format. Use the Mac build for A12 and
newer devices.

## How it works

- `Scrubber.m` runs where the keyboard is drawn: gesture, ruler, haptics.
- `TextEngine.m` runs in the app: marking, deleting, restoring.
- `Drawer.m` is the Trash Drawer. It is drawn in the app, so removed text never leaves it.
- `Crumble.m` draws the animations, `Sounds.m` makes and plays the sounds (in the app).
- `Sounds.m` writes its small sounds to the app's temporary folder. Each animation has its own.
- `Shared.h` is the link between them. From iOS 17 they are separate processes,
  so they exchange small Darwin notification states. No text is ever sent, only
  a character count.

## Not yet tested on a device

- That backspace taps and key repeat feel normal
- iOS 17+: that the tweak loads in the keyboard process, and the two halves talk
- Haptics from the keyboard process on iOS 17+
- Settings reaching sandboxed apps, especially on RootHide
- Apps that filter typing in their own code may not see a scrub as a normal edit

## Known limits

- Web pages: no marked preview, only the count on the ruler
- Apple's keyboard only, not third-party ones
- One scrub reaches at most 4000 characters (500 in web pages)
- Any process on the device can send the same notifications, so a malicious app
  could trigger a deletion in the app you are typing in
