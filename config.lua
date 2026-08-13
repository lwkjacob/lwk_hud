Config = {}

-- Starting unit, 'mph' or 'kmh'. Once a player changes it in /hud their saved
-- choice wins; this is only the default for a fresh install.
Config.SpeedUnit = 'mph'

-- Starting colours, as #rrggbb. Once a player picks their own in /hud their
-- saved choice wins; these are only the defaults for a fresh install, so a
-- server can ship its own livery without every player having to set it.
--
-- PRIMARY is everything you read: the speed, the gauges, the text, the lit
-- tell-tales. ACCENT is everything that wants your eye: the redline, a low
-- tank, a warning lamp, an active priority, the over-limit sign, a toast.
-- White for both is the stock monochrome look.
Config.Colours = {
    primary = '#ffffff',
    accent = '#ffffff'
}

-- Turn-signal flash cadence, in ms. The game exposes which indicators are on
-- but never the lamp's on/off phase, so the HUD derives it from the game clock
-- at this period. If your arrows run against the vehicle's own lamps, nudge
-- the offset until they line up.
-- Full cycle, so 1000 = 500ms lit, 500ms dark.
Config.IndicatorBlinkMs = 1000
Config.IndicatorBlinkOffsetMs = 0

-- Milliseconds between HUD updates while in a vehicle.
Config.UpdateRate = 10

-- Milliseconds between player HUD updates (health, street, compass, clock).
Config.PlayerUpdateRate = 200


-- The minimap is squared off and measured at runtime from your resolution,
-- aspect ratio and safezone, so there is nothing to configure here. Nudge it
-- with the MINIMAP sliders in /hud if it doesn't sit where you want.

-- Hide the HUD while the pause menu / a NUI-focused resource is open.
Config.HideWhenPaused = true

-- Seatbelt handling. When enabled, [B] toggles the belt and an unbelted
-- crash can throw the player through the windscreen.
Config.Seatbelt = {
    enabled = true,
    key = 'B',                -- default key; rebindable in FiveM key bindings
    ejectSpeedMph = 40.0,     -- minimum speed for an ejection
    ejectDeltaMph = 25.0,     -- speed lost in one tick that counts as a crash
    alarmSpeedMph = 15.0,     -- unbelted above this speed starts the chime
    alarmVolume = 0.35,
    clickVolume = 0.5
}

-- Refuelling at the world's petrol pumps. The tank is 0-100 throughout, the
-- same scale GetVehicleFuelLevel uses.
Config.Fuel = {
    enabled = true,
    consumption = false,      -- false leaves the tank alone and only adds refuelling

    pumpDistance = 4.5,      -- metres from a pump prop
    stopSpeed = 1.0,         -- m/s below which you count as parked

    refillPerSecond = 5.0,   -- ~20 seconds from empty to full
    usagePerSecond = 0.05,   -- multiplied by engine revs, so idling is cheap

    engineKey = 38,          -- E
    refuelKey = 76           -- SPACE while in a vehicle
}

-- Check-engine tell-tale, as fractions of full engine health (1000). The lamp
-- lights at warnAt and blinks below criticalAt.
Config.Engine = {
    warnAt = 0.5,
    criticalAt = 0.2
}

-- Door-ajar tell-tale. Ratios below this count as shut -- doors rest a hair
-- off zero on some models, which would otherwise leave the lamp on forever.
Config.DoorAjarRatio = 0.01

-- Nearest postal, read from the OCRP postal map in data/postals.json.
Config.Postal = {
    enabled = true,
    file = 'data/postals.json',
    updateRate = 250,   -- ms between checks
    distanceStep = 5,   -- only redraw once the distance moves this many metres

    -- /postal draws its own blip instead of using the game's waypoint, because
    -- the waypoint's colour is fixed. Colours are blip palette indices --
    -- 0 white, 45 off-white, 62 light grey, 55 silver, 40 dark grey,
    -- 4 white, 5 yellow, 1 red, 3 blue, 2 green, 17 orange, 27 purple.
    blipSprite = 8,     -- 8 is the waypoint pin; 1 is a plain dot
    blipColour = 0,     -- the marker on the map
    routeColour = 0,    -- the GPS line drawn to it

    -- Get within this many metres and the route clears itself. Postals sit
    -- roughly 200m apart, so this wants to stay well under that.
    arriveDistance = 40.0
}

-- Weapon pod, bottom right: the glyph for whatever you're holding and its
-- clip / reserve. Hides itself while unarmed.
Config.Weapon = {
    enabled = true,
    updateRate = 100    -- ms; low enough that the count keeps up with firing
}

-- Watercraft. A boat has no doors to leave ajar, no handbrake and nothing to be
-- thrown through, so the dial drops those tell-tales and the belt entirely and
-- shows an anchor instead.
Config.Boat = {
    enabled = true,
    anchorKey = 'X',         -- rebindable under Settings -> Key Bindings -> FiveM
    anchorSpeedMph = 5.0,    -- fastest you can drop it; above this it's refused
    knots = false            -- true shows boat speed in knots, not MPH/KM/H
}

-- Posted speed limit, bottom right of the minimap.
--
-- The game posts no limits anywhere, so these are ours: a street-name lookup,
-- with the list itself in data/street_limits.json because it runs to a couple
-- of hundred streets. Street names there are the ones GetStreetNameFromHashKey
-- returns -- the abbreviated form the HUD already shows in the bar above the
-- map ('Del Perro Fwy', not 'Del Perro Freeway'). Drive a road and copy what
-- you see there.
--
-- Values are mph. On km/h they're converted and rounded to the nearest 10, the
-- way a sign would actually be posted rather than reading 56. A negative limit
-- means the street is deliberately unposted and gets no sign.
Config.SpeedLimit = {
    enabled = true,
    updateRate = 500,    -- ms; the sign only changes when the street does

    default = 35,        -- any named street missing from the file
    toleranceMph = 5,    -- how far over before the sign starts flashing

    -- Overrides, applied on top of the file, so a server can change a street
    -- or add one without editing data/street_limits.json.
    limits = {}
}

-- Aircraft. Planes and helicopters put an artificial horizon behind the
-- readout, swap the gear pill for altitude above ground, and light a
-- landing-gear lamp. Altitude is height above the ground rather than sea level:
-- terrain clearance is what you actually need at GTA altitudes.
Config.Aircraft = {
    enabled = true,
    knots = false,   -- true shows airspeed in knots, not MPH/KM/H
    feet = true      -- altitude in feet; false for metres
}

-- Arrow keys drive the indicators. These are the defaults; players can rebind
-- them under Settings -> Key Bindings -> FiveM.
Config.Indicators = {
    enabled = true,
    leftKey = 'LEFT',
    rightKey = 'RIGHT',
    hazardKey = 'DOWN'
}

-- Disable the stock GTA minimap-adjacent HUD components while driving.
Config.HideDefaultVehicleHud = true

-- ---------- server state (priority / AOP / peacetime) ----------

-- ACE permission required for /peacetime, /pt, /aop and force-ending someone
-- else's priority. Grant it in server.cfg, e.g.
--   add_ace group.admin lwk_hud.admin allow
Config.AdminAce = 'lwk_hud.admin'

-- Shown until an admin runs /aop. Empty string means "None".
Config.AOPDefault = 'Los Santos'
Config.AOPMaxLength = 24

-- Default length of a priority cooldown, in seconds. `/priority cooldown 10`
-- overrides it for one run.
Config.PriorityCooldownSeconds = 15 * 60

-- Start that cooldown automatically whenever a priority ends. Turn this off if
-- you'd rather admins call `/priority cooldown` by hand.
Config.AutoCooldownOnEnd = true

-- Dual priority. A server big enough to roleplay the whole state has the same
-- problem every time: one pursuit in Sandy Shores locks out everybody working
-- Los Santos, because there is only one priority to claim. Turning this on
-- splits it in two -- each zone gets its own holder, its own cooldown, its own
-- hold, and its own row on the HUD.
--
-- Off, everything below is ignored and the commands behave exactly as they
-- always have: `/priority` claims the one and only priority.
--
-- On, every command takes a zone, and it can go either side of the
-- subcommand -- people type it both ways:
--   /pr city              claim the city priority
--   /pr end county        end the county one
--   /pr county end        the same thing
--   /pr cd 10 city        ten-minute cooldown on the city
--   /pr reset all         both at once (admin subcommands only)
--
-- `/pr end` on its own still works when you only hold one of them, because
-- there is nothing to be ambiguous about.
Config.Priority = {
    dual = false,

    -- Whether one player may hold both zones at once. On a server that split
    -- them to spread the roleplay out, letting one person take the lot rather
    -- defeats the point -- so this defaults to refusing the second claim.
    onePerPlayer = true,

    -- Read only when dual is on, and drawn on the HUD in this order.
    --   id       what the zone is keyed on internally; must be unique
    --   label    the HUD row's key, and the word in its toasts. The status
    --            rows are narrow, so short labels leave the most room for
    --            the holder's name
    --   aliases  what a player may type; the id itself always works
    --   cooldownSeconds  optional, overrides Config.PriorityCooldownSeconds
    zones = {
        {
            id = 'city',
            label = 'CITY',
            aliases = { 'c', 'ls', 'lossantos' }
        },
        {
            id = 'county',
            label = 'COUNTY',
            aliases = { 'co', 'bc', 'blaine' }
        }
    }
}
