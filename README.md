# lwk_hud

Minimal black & white HUD for FiveM.

![Banner](images/banner.png)

![Feature showcase](images/showcase.png)

---

## Features

- **Landcraft HUD**
  - Speed
  - RPM dial with redline
  - Gear
  - Turn signals and hazards
  - Dashboard indicators (headlights, seatbelt, door ajar, check engine, handbrake)
  - Fuel Gauge

- **Aircraft HUD**
  - Air speed
  - Attitude Indicator
  - Altitude Gauge
  - Landing gear indicator (planes only)
  - Fuel and engine gauges

- **Watercraft HUD**
  - Speed
  - Status Indicators
  - Built-in anchor script

- **Settings Panel**
  - Drag the dial and the weapon pod anywhere
  - Size, opacity, MPH/KM-H, alarm and click volumes
  - Primary and accent colours, from a preset or the hue/saturation/brightness
    sliders
  - Nudge the minimap
  - Switch individual HUD elements on and off
  - Saved per player, survives reconnects

- Built-in fuel script
- Player health, armor, stamina, voice, and weapon
- Posted Speed Limit
- Built-in "Priority Status" script with display, optionally split into two
  (a city and a county priority) for statewide servers
- Built-in "AOP" script with display
- Built-in "Nearest Postal" script with display
- Built-in "PeaceTime" script with display
- Compass, street name, zone, and clock display
- All of the above can be disabled individually

---

## Commands

| Command | Description | Context |
|---------|-------------|---------|
| `/hud` | Open the settings panel | — |
| `/hud reset` | Restore default position and settings | — |
| `/postal [code]` | Set a route to a postal; no code clears it | — |
| `/peacetime` `/pt` | Toggle PeaceTime | Admin |
| `/aop [area]` | Set AOP status; `none` clears it | Admin |
| `/priority` `/pr` | Start a priority call | — |
| `/priority end` `/prioend` | End the priority | Holder or admin |
| `/priority cooldown [mins]` `/pr cd` | Initiate priority cooldown | Admin |
| `/priority onhold` `/pr hold` | Set priority on hold | Admin |
| `/priority reset` `/pr r` | Reset the priority timer | Admin |

Admin means the `lwk_hud.admin` ACE.

See [Dual priority](#dual-priority) for how these change on a server running
two priorities at once.

---

## Default Keybinds

| Action | Key | Context |
|--------|-----|---------|
| Seatbelt | `B` | While in landcraft |
| Boat Anchor | `X` | While in watercraft |
| Left Turn Signal | `Left Arrow` | While in landcraft |
| Right Turn Signal | `Right Arrow` | While in landcraft |
| Hazards | `Down Arrow` | While in landcraft |
| Fuel - Engine Toggle | `E` | While next to a fuel pump |
| Fuel - Refuel | `Spacebar` | While next to a fuel pump |

The first five are `RegisterKeyMapping` bindings, so each can be re-bound per
client under Settings → Key Bindings → FiveM. The two fuel keys are raw controls
set in `config.lua` (`Config.Fuel.engineKey` / `refuelKey`).

---

## Previews

### Vehicle Modules

**Landcraft module**

![Landcraft module](images/land.png)

**Aircraft module**

![Aircraft module](images/air.png)

**Watercraft module**

![Watercraft module](images/water.png)

### Player Module

![Player module](images/player.png)

### Weapon Pod

![Weapon pod](images/weapon.png)

### Roleplay Module

![Roleplay module](images/info.png)

### Settings Panel

![Settings panel](images/config.png)

---

## Colour

The HUD ships monochrome, and both colours default to white — a fresh install
looks exactly as it always has. Players change theirs under **COLOUR** in
`/hud`, and the choice is saved with the rest of their settings.

| Colour | What it paints |
|--------|----------------|
| **Primary** | Everything you read: speed, gauges, text, lit tell-tales, the compass bar, the pods |
| **Accent** | Everything that wants your eye: the redline, a low tank or engine, warning lamps, turn signals, an active priority, the over-limit sign, toasts |

Set the server-wide defaults in `config.lua`:

```lua
Config.Colours = {
    primary = '#ffffff',
    accent = '#ffffff'
}
```

Text drawn on top of a filled block of either colour — the speed-limit sign's
number, the DONE button's label — flips between black and white on its own, so
a dark primary stays readable.

---

## Dual priority

A server big enough to roleplay the whole state runs into the same thing every
time: one pursuit in Sandy Shores locks out everyone working Los Santos,
because there is only one priority to claim. Turning this on splits it in two —
each zone gets its own holder, its own hold, its own cooldown and its own row
on the HUD.

It is off by default, and while it is off nothing changes: `/priority` claims
the one and only priority exactly as it always has.

```lua
Config.Priority = {
    dual = true,
    onePerPlayer = true,   -- refuse a second claim from someone already holding one

    zones = {
        { id = 'city',   label = 'CITY',   aliases = { 'c', 'ls', 'lossantos' } },
        { id = 'county', label = 'COUNTY', aliases = { 'co', 'bc', 'blaine' } }
    }
}
```

| Field | Meaning |
|-------|---------|
| `id` | What the zone is keyed on, and always a valid word to type. Must be unique |
| `label` | The HUD row's key and the word in its toasts. The rows are narrow, so short labels leave the most room for the holder's name |
| `aliases` | Anything else a player may type for it |
| `cooldownSeconds` | Optional; overrides `Config.PriorityCooldownSeconds` for that zone alone |

Two or more zones are needed — with fewer, the resource says so in the console
and falls back to the single priority rather than booting with rows that share
one state.

### Commands

Every command takes a zone, and it can go either side of the subcommand,
because people type it both ways:

```
/pr city              claim the city priority
/pr end county        end the county one
/pr county end        the same thing
/pr cd 10 city        ten-minute cooldown on the city
/pr reset all         both at once
```

`all` (or `both`) works on the admin subcommands — `reset`, `cooldown`,
`onhold`, `end` — but not on claiming, which is one at a time by design.
`/pr end` on its own still works when you only hold one of them, since there is
nothing to be ambiguous about.

### For other resources

`isPriorityActive` and `getPriorityMode` take an optional zone id. Without one
they answer for the server as a whole the way they always have, so anything
written before dual priority keeps working once it's switched on. `getPriorities`
returns every zone — id, label, mode, holder and cooldown seconds — and returns
a list of one on a single-priority server.

```lua
exports.lwk_hud:isPriorityActive('county')   --> true / false
exports.lwk_hud:getPriorityMode('city')      --> 'cooldown', 412
exports.lwk_hud:getPriorities()
```

---

## Installation

1. Place the `lwk_hud` folder into your server's `resources` folder.
2. Add the line `ensure lwk_hud` somewhere in your server config.
3. Add the line `add_ace group.admin lwk_hud.admin allow` somewhere in your
   server config to give admins the AOP, PeaceTime and priority commands.

---

## Support

**Source:** [DOWNLOAD](https://github.com/lwkjacob/lwk_hud)

**Support:** [SUPPORT](https://discord.gg/99EuV7rzSp)

---

## Specifications

| Property | Value |
|----------|-------|
| Code Accessible | Yes |
| License | GPL-3.0 |
| Subscription-based | No |
| Lines (approximately) | 4400 |
| Requirements | None |
| Support | Yes |

---

## Credits

Inspiration from:
[**rHUD** by Raxdiam](https://forum.cfx.re/t/rhud/4855534). None of its code or
assets are used here; lwk_hud is written from scratch with its own look.

The weapon glyphs in `nui/index.html` are from
[game-icons.net](https://game-icons.net), **CC BY 3.0**

> Glock, AK-47, Lee-Enfield and bowie knife by **Skoll**; Uzi, sawn-off shotgun
> and Panzerfaust by **Delapouite**; grenade by **Lorc** —
> [game-icons.net](https://game-icons.net), CC BY 3.0.

`data/postals.json` is the OCRP postal map, taken from
`ScrachStack/nearest-postal` (**GPL-3**).

The minimap technique (squaremap textures, component positions, the geometry
maths) follows `cx-hud`, which is **GPL-3 licensed**. The three assets in
`stream/` — `minimap.gfx`, `minimap.ytd`, `squaremap.ytd` — were copied from it.

---

## License

**GPL-3.0.** See [LICENSE](LICENSE) for the full text.


