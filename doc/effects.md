# Effects

## Bundled shaders

`EffectShaders` loads every bundled shader at once and draws each with a typed helper.

```dart
final effects = EffectShaders();
await effects.load();
```

| Helper | Draws |
| --- | --- |
| `grass` | Tall grass swaying in the wind and parting around an actor. Call it again with `foreground: true` after the actors so blades cover their feet. Supports frost. |
| `water` | Animated water with ripples, splashes, rain rings and day or night tones. |
| `waterfall` | A falling sheet of water. |
| `reflection` | A sprite mirrored in water or on a polished floor. |
| `ice` | Frozen ground with glints and cracks. |
| `glass` | A window pane with reflections, lit from inside at night. |
| `smoke` | Rising smoke, for chimneys and campfires. |
| `precipitation` | Rain or snow in a rect. |
| `energy` | An elemental strike, see below. |
| `dissolve` | A sprite dissolving into particles, for creatures leaving the field. |
| `transition` | Screen transitions: `wipe`, `ring`, `halo` and `radiant`. |
| `bloom` | Blurs an emission image, used by `LightingPass`. |

`CanopyAtlas` bakes poses of a tree swaying in the wind, with their shadows, so a forest costs
one image draw per tree.

## Element styles

An `ElementPalette` links your game's elements to an `ElementStyle`: a colour and one of ten
`EnergyMotif`s (`burst`, `flame`, `wave`, `lightning`, `ripples`, `haze`, `frost`, `bubbles`,
`quake` and `stream`). The motif shapes the strike effect and the matching screen distortion
of `LightingPass`.

```dart
const palette = ElementPalette<Affinity>({
  Affinity.flare: ElementStyle(Color(0xffff7a2f), motif: EnergyMotif.flame),
  Affinity.tide: ElementStyle(Color(0xff3aa0ff), motif: EnergyMotif.wave),
}, fallback: ElementStyle(Color(0xffffffff)));

final style = palette[technique.affinity];
effects.energy(canvas, target, 40, style, progress: u, time: clock);
lighting
  ..impact = targetOnScreen
  ..impactStrength = sin(u * pi) * .7
  ..impactMotif = style.motif;
```

## Weather

`WeatherLayer` paints rain, snow, autumn leaves, fireflies at night and dust in the sun,
following `Ambience.weather`, the hour and the visual settings. Add it above the world, for
example in the camera viewport:

```dart
final weather = WeatherLayer(effects);
weather.paint(canvas, viewSize, ambience, time: clock, worldOrigin: worldOriginOnScreen);
```

`worldOrigin` keeps particles attached to the world when the camera moves. `breeze(time, x, y)`
is the shared wind field: use it to sway grass, smoke and particles together.

## Cave atmosphere

`CaveAtmosphere` paints the air of a cave from the surfaces of a `FieldMap`:

- dark water lapping at its banks, with glints that follow the waves;
- drops falling from the bottom of walls and rippling on the floor;
- thin shafts of light from cracks in the ceiling;
- rising embers or glowing motes;
- cold mist at the foot of waterfalls, with `EffectShaders`.

Only the visible cells are painted, with a margin for shafts and mist whose
source lies just off screen. The `CaveStyle` sets the colour of the
minerals, the light level and the particles. When given the `LightingPass`,
the atmosphere also turns it indoors, sets its light level, and adds mist when
the fog effect is on. A cave open to the sky with `daylight` follows the time
of day.

```dart
final cave = CaveAtmosphere(effects: effects);
const crystal = CaveStyle(accent: Color(0xffb7a6ff), particles: CaveParticles.motes, exposure: .45);
const volcano = CaveStyle(accent: Color(0xffff8a3d), particles: CaveParticles.embers, shafts: false);

// After the ground, before the characters, in map pixels:
cave.paint(canvas, map, crystal, ambience,
    time: clock, visible: cameraRect, lighting: lighting,
    waterfall: (cell) => falls.contains(cell));
```

Each effect follows the player's settings: particles, fog, reflections and
light rays.
