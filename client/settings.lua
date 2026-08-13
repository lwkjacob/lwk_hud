local KVP_KEY = 'lwk_hud:settings'

local defaults = {
    -- Bottom centre. The dial is 240 design px wide, so half of it (6.25% of a
    -- 16:9 screen) comes off the middle to leave the left edge here.
    x = 43.75,         -- % of screen width  (left edge of the dial)
    y = 73.0,          -- % of screen height (top edge of the dial)
    scale = 1.0,       -- 0.5 .. 2.0
    opacity = 1.0,     -- 0.2 .. 1.0
    unit = Config.SpeedUnit,
    alarmVolume = Config.Seatbelt.alarmVolume,
    clickVolume = Config.Seatbelt.clickVolume,
    -- #rrggbb. The NUI takes these apart into channels itself; Lua only ever
    -- checks the shape, because the HUD has no reason to reason about colour.
    -- Guarded because a server that keeps its old config.lua across an update
    -- has no Config.Colours, and a missing livery shouldn't take the whole
    -- settings file down with it -- the checks below fill in white.
    primaryColour = Config.Colours and Config.Colours.primary,
    accentColour = Config.Colours and Config.Colours.accent,
    -- Weapon pod, same scheme as the dial: the left/top corner as a percentage
    -- of the screen. Defaults put it in the bottom-right corner.
    weaponX = 92.2,
    weaponY = 86.1,
    weaponScale = 1.0,
    -- Pixel nudge applied to the real minimap; our frame is measured from it,
    -- so the two can never drift apart.
    mapOffX = 0.0,
    mapOffY = 0.0,
    -- What's on screen. All on by default except the over-limit flash, which
    -- is deliberately opt-in: it's useful, but it moves in the corner of your
    -- eye every time you're a few over, which not everyone wants.
    showPriority = true,
    showAop = true,
    showPeacetime = true,
    showPostal = true,
    showLocation = true,
    showPods = true,
    showWeapon = true,
    showLimit = true,
    limitFlash = false
}

local TOGGLES = {
    'showPriority', 'showAop', 'showPeacetime', 'showPostal',
    'showLocation', 'showPods', 'showWeapon', 'showLimit', 'limitFlash'
}

HudSettings = {}

local settingsOpen = false

local function clamp(v, lo, hi)
    if type(v) ~= 'number' then return nil end
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

-- Anything that isn't a six-digit hex colour is rejected outright rather than
-- repaired, so a mangled KVP value falls back to the config default instead of
-- feeding a half-parsed string into the stylesheet. Normalised to a leading
-- hash and lower case so the panel's preset ring can match on the string.
local function colour(v)
    if type(v) ~= 'string' then return nil end
    local hex = v:match('^#?(%x%x%x%x%x%x)$')
    if not hex then return nil end
    return '#' .. hex:lower()
end

-- A typo in Config.Colours would otherwise become every player's default, so
-- the defaults get the same check a saved value does.
defaults.primaryColour = colour(defaults.primaryColour) or '#ffffff'
defaults.accentColour = colour(defaults.accentColour) or '#ffffff'

local function sanitise(raw)
    local out = {}
    for k, v in pairs(defaults) do out[k] = v end
    if type(raw) ~= 'table' then return out end

    out.x = clamp(raw.x, 0.0, 98.0) or out.x
    out.y = clamp(raw.y, 0.0, 96.0) or out.y
    out.scale = clamp(raw.scale, 0.5, 2.0) or out.scale
    out.weaponX = clamp(raw.weaponX, 0.0, 98.0) or out.weaponX
    out.weaponY = clamp(raw.weaponY, 0.0, 96.0) or out.weaponY
    out.weaponScale = clamp(raw.weaponScale, 0.5, 2.0) or out.weaponScale
    out.opacity = clamp(raw.opacity, 0.2, 1.0) or out.opacity
    out.alarmVolume = clamp(raw.alarmVolume, 0.0, 1.0) or out.alarmVolume
    out.clickVolume = clamp(raw.clickVolume, 0.0, 1.0) or out.clickVolume
    if raw.unit == 'mph' or raw.unit == 'kmh' then out.unit = raw.unit end

    out.primaryColour = colour(raw.primaryColour) or out.primaryColour
    out.accentColour = colour(raw.accentColour) or out.accentColour

    out.mapOffX = clamp(raw.mapOffX, -400.0, 400.0) or out.mapOffX
    out.mapOffY = clamp(raw.mapOffY, -400.0, 400.0) or out.mapOffY

    -- Anything that isn't a real boolean keeps the default, so settings saved
    -- by an older build simply pick up the new switches turned on.
    for _, key in ipairs(TOGGLES) do
        if type(raw[key]) == 'boolean' then out[key] = raw[key] end
    end

    return out
end

local function load()
    local stored = GetResourceKvpString(KVP_KEY)
    local ok, decoded = pcall(json.decode, stored or '')
    HudSettings = sanitise(ok and decoded or nil)
    if HudPatchMinimap then HudPatchMinimap() end
end

local function save()
    SetResourceKvp(KVP_KEY, json.encode(HudSettings))
end

function HudApplySettings()
    SendNUIMessage({
        action = 'settings',
        settings = HudSettings
    })
end

local function closeSettings()
    if not settingsOpen then return end
    settingsOpen = false
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'settings:close' })
    if HudRefreshVisible then HudRefreshVisible() end
end

local function openSettings()
    if settingsOpen then return end
    settingsOpen = true
    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'settings:open', settings = HudSettings })
end

RegisterCommand('hud', function(_, args)
    local sub = args[1] and string.lower(args[1]) or nil

    if sub == 'reset' then
        HudSettings = sanitise(nil)
        if HudPatchMinimap then HudPatchMinimap() end
        save()
        HudApplySettings()
        return
    end

    if settingsOpen then closeSettings() else openSettings() end
end, false)

TriggerEvent('chat:addSuggestion', '/hud', 'Open the HUD settings panel', {
    { name = 'reset', help = 'restore default position and settings' }
})

RegisterNUICallback('settings:save', function(data, cb)
    local oldX, oldY = HudSettings.mapOffX, HudSettings.mapOffY
    HudSettings = sanitise(data)

    -- Moving the minimap means re-applying the component positions.
    if HudSettings.mapOffX ~= oldX or HudSettings.mapOffY ~= oldY then
        if HudPatchMinimap then HudPatchMinimap() end
    end

    save()
    HudApplySettings()
    cb('ok')
end)

RegisterNUICallback('settings:close', function(_, cb)
    closeSettings()
    cb('ok')
end)

RegisterNUICallback('log', function(data, cb)
    print(('[lwk_hud] %s'):format(data.message or 'nil'))
    cb('ok')
end)

RegisterNUICallback('settings:reset', function(_, cb)
    HudSettings = sanitise(nil)
    if HudPatchMinimap then HudPatchMinimap() end
    save()
    HudApplySettings()
    cb(HudSettings)
end)

AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() and settingsOpen then
        SetNuiFocus(false, false)
    end
end)

CreateThread(function()
    load()
    Wait(500)          -- let the NUI frame come up before pushing state
    HudApplySettings()
end)
