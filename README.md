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
  - Nudge the minimap
  - Switch individual HUD elements on and off
  - Saved per player, survives reconnects

- Built-in fuel script
- Player health, armor, stamina, voice, and weapon
- Posted Speed Limit
- Built-in "Priority Status" script with display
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
[game-icons.net](https://game-icons.net), **CC BY 3.0** — attribution is
required if you publish this, so keep this section:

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

That isn't a free choice: the postal map and the `stream/` minimap assets above
are GPL-3, so anything shipping them has to be GPL-3 too. Replace both with your
own build and you're free to relicense.
