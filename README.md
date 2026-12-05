<p align="center"><img src="assets/logo.svg" alt="Jdru ClassCodex" width="420"></p>

# Jdru ClassCodex

Every class's spellbook and talents, because you should know what's about to hit you.

Browse any class's spells and talent trees in game, with the game's own tooltips
and a role tag on each spell. For **WoW: Forever**.

## Install

Get it from [CurseForge](https://www.curseforge.com/wow/addons/jdru-class-codex).

To install it by hand, download the zip from
[GitHub releases](https://github.com/jdrudev/jdru-classcodex/releases) and copy
the `JdruClassCodex` folder into:

```
World of Warcraft\_forever_\Interface\AddOns\
```

If you have the old ClassCodex, turn it off first. Both use `/codex`.

## Using the codex

- **Open it:** click the minimap button or the book tab on your spellbook or
  talent window, type `/codex`, or set a key under **Options > Keybindings > AddOns**.
- **The minimap button:** drag it around the edge. Its right-click menu can pin it.
- **Pick a class:** use the tabs on the left, then pick all specs, one spec or
  weapon skills from the icons at the top.
- **Search:** type in the box above the Spellbook and Talents buttons to find the class's spells
  by name. Pick a tab or press Escape to clear it.
- **Filter by role:** use the tabs on the right, such as interrupts, crowd control
  or defensives. Click the tab again to show everything.
- **Look up a spell:** each rank has its own entry. Hover over it for its tooltip
  and the talents that change it. Shift-click to link it in chat. To group the
  ranks under one entry, untick the option (see Options); then tap Shift to step
  down a rank.
- **See talents:** click **Talents** for all three trees. They're read-only.
- **Move it:** drag the window anywhere. It remembers where you put it.

## What can I train

Click the **plus tab** on your spellbook for your own class's list:

- available now, including weapon skills and which city teaches them
- coming soon, within two levels
- later, one row per spell, including ranks that need a talent first
- what your class trainer doesn't sell, such as books and quest rewards
- what you already know

Costs appear once you've visited your class trainer. The Honored price (10% off)
is in the tooltip.

## Options

Go to **Options > AddOns > Jdru ClassCodex** or type `/codex options` to change
the window size, hide What can I train, group spell ranks under one entry, or
hide the minimap button.

## Commands

| Command | What it does |
|---|---|
| `/codex` | Opens ClassCodex, on your target's class if you're targeting a player |
| `/codex <class> [talents]` | Opens a class, e.g. `/codex rogue` or `/codex mage talents` |
| `/codex target [talents]` | Opens your target's class |
| `/codex train` | Shows what you can train, with your spellbook open |
| `/codex scale 0.5-1.5` | Changes the window size |
| `/codex reset` | Puts the window back in place, at the default size |
| `/codex options` | Opens the options page |

## Is something wrong?

- Tooltips show base values, not another player's talents, gear or rank.
- Spell lists and talent trees are part of the addon, so they need an update after
  a patch.
- Talent text and the interface are English only.
- Something not working? Tick **Report all errors** at the bottom of the options page, and have BugSack on (or type `/console scriptErrors 1`). Every error the addon catches then shows, ready to copy into a report.

## Links

- [CurseForge](https://www.curseforge.com/wow/addons/jdru-class-codex)
- [GitHub](https://github.com/jdrudev/jdru-classcodex)
- [Report a problem](https://github.com/jdrudev/jdru-classcodex/issues)
