# Night Shift

A synthwave block puzzle. Carry blocks, build steps and reach the door before the night is over.

The first 35 levels teach one idea at a time: blocks, laser gates, power cells, conveyor belts, blinking bridges, cracked floors, portals, springs, light beams and coated blocks. After those, the game makes new levels for as long as you like. Each one is solved by the game before you see it, so there is always a way out.

## Play

Open the project in [Godot 4.7](https://godotengine.org) and press F5. There are export presets for Windows and macOS, which write to a `builds` folder. Create that folder first.

| | Keyboard | Controller |
|---|---|---|
| Walk | ← → or A D | Left stick or D-pad |
| Climb | ↑ or W | Up |
| Lift or drop a block | ↓, S, E or Space | A or Down |
| Wait a beat | X | X |
| Undo | U or Backspace | B |
| Restart the level | R | Y |
| Next, previous level | N, P | RB, LB |
| Autopilot | Z | Back |
| Autopilot at full speed | F | |
| Menu | Esc | Start |
| Full screen | F11 or Alt + Enter | |
| FPS counter | F3 | |

The autopilot always takes the fewest moves possible.

## The code

| File | What it does |
|---|---|
| `BlockLevel.gd` | The rules, and the solver |
| `Levels.gd` | The 35 fixed levels |
| `LevelMaker.gd` | Makes the endless levels |
| `Main.gd` | Playing, saving and drawing |
| `Menu.gd`, `Settings.gd` | The menu and its choices |
| `Effects.gd`, `*.gdshader` | Sky, weather, light and particles |
| `Sound.gd` | Sound effects and music |

The marks used in the level maps are explained at the top of `BlockLevel.gd`.