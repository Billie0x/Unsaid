<p align="center">
  <img src="docs/hero.svg" alt="Unsaid: the backspace key slides left, words are marked and turn to dust, and a swipe up brings them back" width="100%">
</p>

<p align="center">
  <a href="https://github.com/Billie0x/Unsaid/releases"><img src="https://img.shields.io/github/v/release/Billie0x/Unsaid?include_prereleases&label=download&color=ff453a" alt="Latest release"></a>
  <img src="https://img.shields.io/badge/iOS-15%20to%2026-b3202e" alt="Made for iOS 15 to 26">
  <img src="https://img.shields.io/badge/jailbreak-rootless%20%7C%20roothide-4a0f1a" alt="Rootless and roothide">
</p>

<p align="center">
  <b>Unsaid turns the backspace key into a slider.</b><br>
  Drag left to mark words, drag back to keep them, let go and they are gone.
</p>

<p align="center">
  <a href="https://github.com/Billie0x/Unsaid/releases"><b>⬇️ Download Unsaid</b></a>
</p>

## Ten ways to go

<p align="center">
  <img src="docs/animations.svg" alt="Dust, Vacuum, Shatter, Burn, Confetti, Black Hole, Glitch, Melt, Ink and Pixelate" width="100%">
</p>

Each animation has its own sound. Pick one in Settings, or roll the 🎲 for a different one each time.

## Twenty rulers

<p align="center">
  <img src="docs/themes.svg" alt="The rulers: Classic, Glass, Neon, Minimal, Wave, Dots, Rainbow, Candy, Tape, Wood, Katana, Pixel, Galaxy, Lava, Ice, Piano, Circuit, Bamboo, Sunset and Film" width="100%">
</p>

In five colors, or any color you pick.

## Pets and boss fights

<p align="center">
  <img src="docs/pets.png" width="300" alt="A sleeping cat on the Galaxy ruler in Unsaid's settings">
  &nbsp;&nbsp;
  <img src="docs/boss.png" width="300" alt="A big red K.O. under a beaten boss">
</p>

- 🐈 **Ruler Pets:** a cat, a ghost or a small samurai runs along the ruler and eats your words. It falls asleep when you stop.
- 👾 **Boss Fight:** a long message gets a health bar. Each slide hits it, and removing the last word is a K.O.

Both are off until you turn them on in Settings.

## What it does

| | |
|---|---|
| ⌫ **Slide to delete** | Drag left from backspace. The bottom letter row becomes a ruler and the text is marked as you go. Drag back right to keep it. |
| ⚡ **Fast takes words** | Quick drags snap to whole words, slow drags go letter by letter. |
| 📏 **Down for sentences** | Slide your finger down while dragging to take whole sentences. |
| ✋ **Up to cancel** | Slide up before you let go, and nothing happens. |
| ↩️ **Swipe up to restore** | Swipe up from backspace to bring the last text back, and again for older text. |
| 🗑️ **Trash Drawer** | Swipe up and keep holding to see the last 10 things you deleted, with a slide or the normal way. Tap the one you want back. |
| 🔥 **Combo Mode** | Remove text several times in a row and the effects grow, with an x2, x3, x4 counter. |
| 🔊 **Sound packs** | Natural, Keyboard, Retro or Samurai, on top of each animation's own sound. Quiet in silent mode. |
| 🖍️ **Marked your way** | Highlight, strikethrough or a normal selection. |
| 📊 **Stats** | How many letters, words and swipes you have taken back. Only the numbers are kept. |
| ⚙️ **Try it in Settings** | The settings page has a live backspace key to play with, and most features have their own switch. |

<p align="center">
  <img src="docs/settings-light.png" width="260" alt="Unsaid's settings page with its live demo">
  &nbsp;
  <img src="docs/settings-dark.png" width="260" alt="Speed, animations with the dice, and sounds in dark mode">
  &nbsp;
  <img src="docs/drawer.png" width="260" alt="The Trash Drawer above the keyboard">
</p>

**Your text stays yours.** Unsaid never saves text to disk or sends it anywhere. The Trash Drawer lives in the app you are typing in and empties when you leave it. Passwords are never kept or counted.

## Install

1. Open [Releases](https://github.com/Billie0x/Unsaid/releases) on your iPhone and download the file for your jailbreak:

   | Your jailbreak | File |
   |---|---|
   | Rootless | `Unsaid_…_rootless.deb` |
   | roothide | `Unsaid_…_roothide.deb` |

2. Open it in Sileo or Zebra and install it. It needs PreferenceLoader and your jailbreak's tweak loader.
3. Respring, open Notes, type something and drag left from backspace. Everything else is in **Settings → Unsaid**.

> [!NOTE]
> Unsaid is in beta. It is written for iOS 15 to 26, but it has mostly been tested in a simulator, not on real iPhones. If something goes wrong, enter your jailbreak's safe mode and remove Unsaid.

**Good to know**
- It works with Apple's keyboard, not with third-party ones.
- On web pages you see the ruler and the count, but no marked text, animations or restore.

**Found a bug?** [Open an issue](https://github.com/Billie0x/Unsaid/issues) with your iPhone model, iOS version and jailbreak.

<details>
<summary><b>Build it yourself</b></summary>

<br>

You need a Mac with [Theos](https://theos.dev) ([roothide's version](https://github.com/roothide/theos) for roothide) and the iPhoneOS 16.5 SDK.

```sh
make clean package FINALPACKAGE=1 THEOS_PACKAGE_SCHEME=rootless   # or roothide
```

Packages built on Linux or Windows only work on A11 and older iPhones (iPhone X and earlier).

| Where | What |
|---|---|
| `Scrubber.m` | Runs where the keyboard is drawn: the gestures, the ruler and the haptics |
| `TextEngine.m` | Runs in the app: marking, removing and restoring |
| `Drawer.m` | The Trash Drawer |
| `RulerView.m` | The ruler and its themes |
| `Pet.m` | The pets on the ruler |
| `Boss.m` | Boss Fight |
| `Crumble.m` | The animations and the combo counter |
| `Sounds.m` | Makes every sound from scratch |
| `Shared.h` | Links the two halves |
| `Settings/` | The settings page |
| `tools/sim/` | Tests Unsaid in a simulated iPhone |
| `tools/make_pictures.py` | Draws the moving pictures above |
| `TESTING.md` | What to check on a real iPhone |

From iOS 17 the keyboard and the app are separate processes. The two halves talk through small system notifications that carry numbers only, never text. Any app or tweak on the phone could send the same notifications, so a malicious one could trigger a removal in the app you are typing in.

</details>

<br>

<p align="center">
  <img src="docs/billie.png" width="64" alt=""><br>
  <b>Made By Billie</b>
</p>
