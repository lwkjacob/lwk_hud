-- Posted speed limit, in the bottom-right corner of the minimap.
--
-- The limits are ours, because the game has none to read: there is no native
-- for a posted limit and no sign geometry to query. What we can read is the
-- street you're on, which is the same thing a sign is attached to, so the limit
-- is looked up by street name.
--
-- The list lives in data/street_limits.json -- a couple of hundred streets, too
-- much to sit in config.lua. Config.SpeedLimit.limits still works and is
-- applied on top, so a server can override a street without editing the file.

local MPS_TO_MPH = 2.236936
local MPH_TO_KMH = 1.609344

-- Boats, helicopters and planes. Nothing is posted on the water or in the air,
-- and a sign on the heli HUD would just be noise.
local NO_LIMIT_CLASS = { [14] = true, [15] = true, [16] = true }

local shown = false
local lastValue, lastOver = nil, nil

-- Street name -> mph, read once at startup. A negative limit means the street
-- is deliberately unposted (the airport runway), which is not the same thing as
-- a street we simply have no entry for.
local limits = {}

local function loadLimits()
    local raw = LoadResourceFile(GetCurrentResourceName(), 'data/street_limits.json')
    local ok, decoded = pcall(json.decode, raw or '')

    if not ok or type(decoded) ~= 'table' then
        print('[lwk_hud] street_limits.json missing or malformed - ' ..
              'only Config.SpeedLimit.limits will be used')
        decoded = {}
    end

    for name, mph in pairs(decoded) do
        if type(mph) == 'number' then limits[name] = mph end
    end

    -- Config wins, so an override doesn't need the file touched.
    for name, mph in pairs(Config.SpeedLimit.limits) do
        limits[name] = mph
    end
end

local function hide()
    if not shown then return end
    shown = false
    lastValue, lastOver = nil, nil
    SendNUIMessage({ action = 'limit', show = false })
end

local function push(value, over)
    if shown and value == lastValue and over == lastOver then return end

    shown = true
    lastValue, lastOver = value, over

    SendNUIMessage({
        action = 'limit',
        show = true,
        value = value,
        over = over
    })
end

-- No named street means nothing is posted there, which is the honest answer for
-- the desert and the dirt trails -- so those get no sign rather than a guess.
local function limitFor(coords)
    local street = GetStreetNameAtCoord(coords.x, coords.y, coords.z)
    if street == 0 then return nil end

    local name = GetStreetNameFromHashKey(street)
    local mph = limits[name]

    if mph == nil then return Config.SpeedLimit.default end
    if mph < 0 then return nil end
    return mph
end

-- Limits are authored in mph, so km/h is a conversion rounded to the nearest
-- 10; a sign reading 56 would give the game away.
local function displayValue(mph)
    if HudSettings and HudSettings.unit == 'kmh' then
        return math.floor((mph * MPH_TO_KMH) / 10 + 0.5) * 10
    end
    return mph
end

CreateThread(function()
    if not Config.SpeedLimit.enabled then return end

    loadLimits()

    while true do
        local ped = PlayerPedId()
        local veh = GetVehiclePedIsIn(ped, false)

        -- Switched off in /hud means no street lookup at all, not just a
        -- hidden sign.
        local driving = veh ~= 0
            and HudSettings.showLimit ~= false
            and GetPedInVehicleSeat(veh, -1) == ped
            and not NO_LIMIT_CLASS[GetVehicleClass(veh)]
            and not (Config.HideWhenPaused and IsPauseMenuActive())

        local limit = driving and limitFor(GetEntityCoords(veh)) or nil

        if not limit then
            hide()
        else
            -- Compared in mph whatever the sign reads, so the tolerance means
            -- the same thing on both units.
            local over = (GetEntitySpeed(veh) * MPS_TO_MPH)
                > (limit + Config.SpeedLimit.toleranceMph)

            push(displayValue(limit), over)
        end

        Wait(Config.SpeedLimit.updateRate)
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() then
        SendNUIMessage({ action = 'limit', show = false })
    end
end)

exports('getSpeedLimit', function()
    return lastValue
end)
