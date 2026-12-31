# Test checklist

Test one device per row to cover everything. Support ranges come from the
Dopamine README. Check that your RootHide build supports your version.

| # | iOS | Chip | Jailbreak | Why it matters |
|---|---|---|---|---|
| 1 | 15 or 16 | A8-A11 | rootless | Keyboard inside the app, arm64 |
| 2 | 15 or 16 | A12+ | rootless | Keyboard inside the app, arm64e |
| 3 | 17.0-17.3.1 | A12+ | rootless | Keyboard in its own process |
| 4 | 18.0-18.7.1 | A8-A13 | rootless | Same, newer system |
| 5 | 26.0-26.0.1 | A12-A13 | rootless | Newest system and keyboard design |
| 6 | any supported | A12+ | RootHide | Different paths and settings access |

On each device, in Notes, Messages, Safari and one App Store app:

1. Type quickly. No missed letters, no delay.
2. Tap backspace, then hold it. Deletes one, then repeats.
3. Drag left from backspace. Ruler appears and text is marked.
   If it does not appear on iOS 17+, the keyboard process is not loading the tweak.
   If it appears but nothing is marked, the two halves are not talking.
4. Drag back right, then let go. Only marked text is deleted.
5. Scrub over emoji and flags. None are cut in half.
6. Slide the finger up while scrubbing. Nothing is deleted.
7. Swipe up from backspace. The last scrubbed text returns.
8. Change the color in Settings, also with the color picker. It applies on the next scrub.
9. In a password field, scrub, then swipe up. Nothing returns.
10. While dragging, slide down over the space bar. The key's symbol changes and whole sentences are marked.
11. Remove three things, then swipe up three times. They come back newest first.
12. Let go after marking a few words. They turn to dust, and typing stays smooth.
13. With the ringer up and silent mode off, each letter ticks and letting go plays the sound of the chosen animation.
14. Remove some text, then open Settings. The counter has gone up. Reset Stats sets it to zero, and it counts again after the next removal.
15. Hold backspace until it repeats, then slide left without lifting. The ruler appears.
16. Tap backspace quickly 20 times. 20 characters go.
17. Hold backspace 10 times in a row. It repeats every time.
18. Update from 0.4.0. Only one Unsaid is installed, and settings and stats are still there.
19. Swipe up from backspace and keep holding. The Trash Drawer opens above the keyboard. Lift, then tap a row. That text returns. Try it after a slide, after holding backspace normally, and after deleting selected text.
20. Swipe up and lift quickly. The newest text returns and no drawer opens.
21. Leave the app with the drawer open. It is gone, also in the app switcher, and its list is empty.
22. Remove text five times within a few seconds. x2 to x5 appear, and the effects grow.
23. Try each of the twenty rulers in light and dark mode. No corner of a key shows around the ruler, also not on the row above.
24. Try each sound pack. The animation's own sound can still be heard.
25. Tap the dice in Settings a few times. It rolls, and a different animation plays each time. Then remove text in Notes twice: two different animations.
26. Pick each Ruler Pet, then drag slowly in Notes. It runs ahead of the thumb on top of the ruler, turns around when you drag back, eats as text is marked, and falls asleep when you hold still.
27. Turn on Boss Fight and slide in a message of 60 letters or more. The health bar drops with each slide, swiping up heals it, and removing the last word shows K.O. A short message and a password field show no bar.
