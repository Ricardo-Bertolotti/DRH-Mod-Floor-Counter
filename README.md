# Floor Counter

A mod for [Dungeon Rampage Haxe](https://github.com/Tutez64/Dungeon-Rampage-Haxe), made from [DRH-Mods-Template](https://github.com/Tutez64/DRH-Mods-Template).

<!-- drh:show -->
Shows which floor you are on and how many floors the dungeon has, while you are in a dungeon:

- `FLOOR 1/1` in a one-floor dungeon
- `FLOOR 2/3` on the second floor of three
- `FLOOR 1/4` at the start of a four-floor boss dungeon
- `FLOOR 1/55` in Ultimate Rampage: the current floor over the last floor the game sets for the run

Options in the game's **MODS** tab:

- **Show floor counter**: on or off. The options below need it on.
- **Mode**:
  - **Original** (default): the game's own floor label, in its usual place, shows the last floor too.
  - **Custom**: a counter you can place anywhere on the screen (top center at first).
  - **Both**: the two at once.
- **Allow move** (Custom or Both): while it is on, drag the custom counter with the mouse as often as you like (it shows a gold frame). Turn it off to lock the counter, so it never catches your clicks while you play. The place is saved.
- **Text size** (Custom or Both): the custom counter's size, from 14 to 48. The HUD label keeps the game's own size.

Allow move and Text size only apply to the custom counter: while the counter is hidden or in Original mode, a change to them is undone at once.

Works with **Dungeon Timer**: its clocks stay after the floor, as in `FLOOR 1/4  01:19 | ...`.

In Ultimate Rampage, with Dungeon Timer on, the icons of the active kill switches stand above the floor text, so its clocks never run under them. Pointing at one still tells what it does. Without Dungeon Timer they stay where the game puts them.

The floors come from the official `api`. The HUD's label and the kill switch icons are found in the game's HUD, which the `api` does not offer, so the mod is marked `extends`. It changes the label's text and the place of those icons, nothing else in the game, and it sends nothing to the servers. No key is bound.
<!-- /drh:show -->

## Changelog

### 1.0.2

- In Ultimate Rampage the kill switch icons no longer cover Dungeon Timer's clocks. With that mod on, they stand above the text on every floor.
- The last floor now comes from the official api, so nothing has to be watched in the game for it.

### 1.0.1

- The counter reads `FLOOR 1/2`, with a space, in the HUD and in the custom counter.
- Lighter: the HUD check runs only during dungeon floors, and the HUD's label is let go back in town.

### 1.0.0

- First release: the current and last floor in the game's HUD label, in a custom counter you can move and resize, or both.

## License

GPL-3.0, see [LICENSE](LICENSE).
