local DIRECTIONS = { 'N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW' }

local lastStreet, lastZone = '', ''

local function sendUi(action, data)
    data = data or {}
    data.action = action
    SendNUIMessage(data)
end

-- Heading is counter-clockwise from north; a compass bearing is clockwise.
local function bearingOf(ped)
    return (360.0 - GetEntityHeading(ped)) % 360.0
end

local function compassOf(bearing)
    local index = math.floor((bearing + 22.5) / 45.0) % 8
    return DIRECTIONS[index + 1]
end

local function streetOf(coords)
    local street, crossing = GetStreetNameAtCoord(coords.x, coords.y, coords.z)
    local name = street ~= 0 and GetStreetNameFromHashKey(street) or ''
    local cross = crossing ~= 0 and GetStreetNameFromHashKey(crossing) or ''
    if cross ~= '' and cross ~= name then
        return name .. ' / ' .. cross
    end
    return name
end

CreateThread(function()
    while true do
        local ped = PlayerPedId()
        local player = PlayerId()
        local coords = GetEntityCoords(ped)

        local maxHealth = GetEntityMaxHealth(ped)
        local health = 0.0
        if maxHealth > 100 then
            health = (GetEntityHealth(ped) - 100) / (maxHealth - 100)
        end

        -- The native reports stamina *used*, so full stamina reads as 0.
        local stamina = 1.0 - (GetPlayerSprintStaminaRemaining(player) / 100.0)

        local street = streetOf(coords)
        local zone = GetLabelText(GetNameOfZone(coords.x, coords.y, coords.z))
        if street ~= '' then lastStreet = street end
        if zone ~= '' and zone ~= 'NULL' then lastZone = zone end

        local bearing = bearingOf(ped)

        sendUi('player', {
            health = health,
            armour = GetPedArmour(ped) / 100.0,
            stamina = stamina,
            underwater = GetPlayerUnderwaterTimeRemaining(player) / 10.0,
            swimming = IsPedSwimmingUnderWater(ped),
            voice = NetworkIsPlayerTalking(player),
            street = lastStreet,
            zone = lastZone,
            bearing = math.floor(bearing + 0.5),
            compass = compassOf(bearing),
            time = ('%02d:%02d'):format(GetClockHours(), GetClockMinutes())
        })

        Wait(Config.PlayerUpdateRate)
    end
end)

-- The stock health and armour bars are removed by the replacement minimap
-- scaleform in stream/ (see client/minimap.lua), not by turning the HUD off,
-- so the reticle, wanted stars and cash display all stay intact.
