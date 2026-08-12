-- Nearest postal, from the OCRP postal map.
--
-- The dataset is a flat list of { code, x, y } -- 865 markers, so a brute-force
-- sweep is cheaper than any index would be and never goes stale.

local postals = {}
local lastCode, lastDist = nil, -1

local function load()
    if not Config.Postal.enabled then return end

    local raw = LoadResourceFile(GetCurrentResourceName(), Config.Postal.file)
    if not raw then
        print('[lwk_hud] postal data missing: ' .. Config.Postal.file)
        return
    end

    local ok, data = pcall(json.decode, raw)
    if not ok or type(data) ~= 'table' then
        print('[lwk_hud] postal data could not be parsed')
        return
    end

    for _, entry in ipairs(data) do
        local x, y = tonumber(entry.x), tonumber(entry.y)
        if x and y and entry.code then
            postals[#postals + 1] = { code = tostring(entry.code), x = x, y = y }
        end
    end

    print(('[lwk_hud] loaded %d postals'):format(#postals))
end

-- Squared distance throughout: the sqrt only matters for the one we keep.
local function nearest(coords)
    local bestCode, bestSq = nil, math.huge

    for i = 1, #postals do
        local p = postals[i]
        local dx, dy = coords.x - p.x, coords.y - p.y
        local sq = dx * dx + dy * dy

        if sq < bestSq then
            bestSq, bestCode = sq, p.code
        end
    end

    if not bestCode then return nil, -1 end
    return bestCode, math.floor(math.sqrt(bestSq) + 0.5)
end

CreateThread(function()
    load()

    if #postals == 0 then
        SendNUIMessage({ action = 'postal', code = nil })
        return
    end

    while true do
        local code, dist = nearest(GetEntityCoords(PlayerPedId()))

        -- Only push on a change; the distance ticks constantly while driving,
        -- so a threshold keeps this from becoming another per-frame NUI spammer.
        if code ~= lastCode or math.abs(dist - lastDist) >= Config.Postal.distanceStep then
            lastCode, lastDist = code, dist
            SendNUIMessage({ action = 'postal', code = code, distance = dist })
        end

        Wait(Config.Postal.updateRate)
    end
end)

-- ---------- /postal ----------

local function toast(message)
    SendNUIMessage({ action = 'notify', title = 'POSTAL', message = message })
end

local function find(code)
    code = tostring(code)
    for i = 1, #postals do
        if postals[i].code == code then return postals[i] end
    end
    return nil
end

-- The route is our own blip rather than SetNewWaypoint, because the game's
-- waypoint has a fixed colour -- a blip we own takes SetBlipColour and
-- SetBlipRouteColour, so the marker and the GPS line follow the config.
local routeBlip = nil
local routeTarget = nil

local function clearRoute()
    if routeBlip then
        RemoveBlip(routeBlip)
        routeBlip = nil
    end
    routeTarget = nil
    -- A waypoint the player dropped by hand isn't ours, but /postal with no
    -- args reads as "clear my route", so take that too.
    if IsWaypointActive() then DeleteWaypoint() end
end

local function routeTo(target)
    clearRoute()
    routeTarget = target

    routeBlip = AddBlipForCoord(target.x, target.y, 0.0)
    SetBlipSprite(routeBlip, Config.Postal.blipSprite)
    SetBlipColour(routeBlip, Config.Postal.blipColour)
    SetBlipScale(routeBlip, 0.9)
    SetBlipRoute(routeBlip, true)
    SetBlipRouteColour(routeBlip, Config.Postal.routeColour)

    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName('Postal ' .. target.code)
    EndTextCommandSetBlipName(routeBlip)
end

-- Arriving clears the route on its own. Postals have no Z, so this is a flat
-- distance -- a rooftop directly above the marker still counts as arrived.
CreateThread(function()
    while true do
        if routeTarget then
            local coords = GetEntityCoords(PlayerPedId())
            local dx, dy = coords.x - routeTarget.x, coords.y - routeTarget.y
            local code = routeTarget.code

            if (dx * dx + dy * dy) <= (Config.Postal.arriveDistance ^ 2) then
                clearRoute()
                toast('Arrived at ' .. code .. '.')
            end

            Wait(250)
        else
            -- Nothing to watch; idle cheaply until a route is set.
            Wait(1000)
        end
    end
end)

-- /postal <code>  route to it
-- /postal         clear the route, or report where you are if there isn't one
RegisterCommand('postal', function(_, args)
    if #postals == 0 then
        toast('No postal data loaded.')
        return
    end

    local code = args[1]

    if not code then
        if routeBlip or IsWaypointActive() then
            clearRoute()
            toast('Route cleared.')
        else
            toast('Nearest postal: ' .. (lastCode or '----')
                .. ' (' .. math.max(lastDist, 0) .. 'm)')
        end
        return
    end

    local target = find(code)
    if not target then
        toast('No postal ' .. code .. '.')
        return
    end

    routeTo(target)

    local coords = GetEntityCoords(PlayerPedId())
    local away = #(vector2(coords.x, coords.y) - vector2(target.x, target.y))
    toast(('Route set to %s -- %.1f km away.'):format(target.code, away / 1000.0))
end, false)

TriggerEvent('chat:addSuggestion', '/postal', 'Set a route to a postal', {
    { name = 'code', help = 'omit to clear the route / read out the nearest' }
})

-- A blip outlives the resource, so a restart would litter the map with routes.
AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() and routeBlip then
        RemoveBlip(routeBlip)
    end
end)

exports('getPostal', function()
    return lastCode, lastDist
end)

exports('routeToPostal', function(code)
    local target = find(code)
    if not target then return false end
    routeTo(target)
    return true
end)

exports('clearPostalRoute', clearRoute)
