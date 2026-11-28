<!-- TODO: place a 5–10 s demo GIF here, at the very top:
![Gesture Workspaces demo](assets/demo.gif)
-->
# Gesture Workspaces

Switch workspaces on an [Omarchy](https://omarchy.org/) desktop with a
three- or four-finger touchpad swipe — with the same animation as the
`SUPER + 1..0` key bindings.

The plugin adds a bar widget that writes the gesture into Hyprland's config and
lets you change it without editing files:

- enable / disable the swipe
- 3 or 4 fingers
- keyboard-style animation or “follow finger” dragging
- inverted direction
- swipe sensitivity (follow-finger mode)

## Requirements

- Omarchy with Hyprland 0.51 or newer (the `hl.gesture` API)
- A touchpad that reports multi-finger gestures

## Install

```bash
omarchy plugin add https://github.com/xpmaekr/nazk.omarchy-gesture-workspaces --enable
```

Then remove any manual workspace gesture from `~/.config/hypr/input.lua`, so the
two do not fight over the same swipe:

```lua
-- remove lines like this one, if present
hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })
```

Reload once:

```bash
hyprctl reload
```

The widget appears in the bar (right section by default). Click it to configure,
right-click to toggle the gesture on and off.

## How it works

Omarchy's `default/hypr/toggles.lua` loads every `*.lua` file from
`~/.local/state/omarchy/toggles/hypr` on each Hyprland config reload. The widget
generates `gesture-workspaces.lua` there and runs `hyprctl reload`:

- **Keyboard mode** declares gestures whose action calls Omarchy's own
  `o.workspaces.focus()`, the same dispatcher the key bindings use, so the
  transition is the standard workspace animation.
- **Follow finger mode** declares Hyprland's native `workspace` swipe action and
  tunes `workspace_swipe_distance`, `workspace_swipe_min_speed_to_force` and the
  gesture `scale`.

Settings live in `~/.config/omarchy/shell.json` under the widget's entry, so they
survive restarts and plugin updates. The generated file contains only literals
the widget produced; nothing read from the system is interpolated into it.

## Languages

The panel follows the shell language under Setup > Language: all 50 Omarchy
languages ship as flat catalogs in `i18n/` and switch live, no restart needed.

## Uninstall

```bash
omarchy plugin remove nazk.gesture-workspaces
rm -f ~/.local/state/omarchy/toggles/hypr/gesture-workspaces.lua
hyprctl reload
```

## Development

```bash
omarchy plugin validate .
omarchy plugin add . --enable      # local checkout
```

Model.js holds the pure helpers and the Lua builder; Panel.qml is the bar button
and popup. `node --test` is not wired up, but `Model.js` exports its helpers for
quick checks:

```bash
node -e 'const M=require("./Model.js"); console.log(M.buildLua({enabled:true,fingers:3,mode:"keys"}))'
```

## License

MIT
