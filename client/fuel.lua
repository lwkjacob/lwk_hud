-- Refuelling at the world's petrol pumps.
--
-- Pull up to a pump, stop, kill the engine, hold the refuel key. The engine has
-- to be off to fill -- that's the whole reason the flow has three steps rather
-- than one.

local PUMP_MODELS = {
    'prop_gas_pump_1a', 'prop_gas_pump_1b', 'prop_gas_pump_1c', 'prop_gas_pump_1d',
    'prop_vintage_pump', 'prop_gas_pump_old2', 'prop_gas_pump_old3'
}

local PUMP_HASHES = {}
for i = 1, #PUMP_MODELS do
    PUMP_HASHES[i] = GetHashKey(PUMP_MODELS[i])
end

-- The tank reads 0-100 here, matching GetVehicleFuelLevel; the HUD is what
-- divides it down to a fraction.
local FULL = 99.5

local function nearPump(coords)
    local r = Config.Fuel.pumpDistance

    for i = 1, #PUMP_HASHES do
        if GetClosestObjectOfType(coords.x, coords.y, coords.z, r,
            PUMP_HASHES[i], false, false, false) ~= 0 then
            return true
        end
    end

    return false
end

-- ---------- prompt ----------
--
-- This runs per-frame while you're at a pump, so it only pushes to the NUI when
-- something the player can actually see has changed. Progress is compared as a
-- whole percent for the same reason.

local shown = false
local shownKey, shownText, shownPct = nil, nil, nil

local function prompt(key, text, progress)
    local pct = progress and math.floor(progress * 100 + 0.5) or nil

    if shown and key == shownKey and text == shownText and pct == shownPct then
        return
    end

    shown, shownKey, shownText, shownPct = true, key, text, pct
    SendNUIMessage({
        action = 'prompt',
        show = true,
        key = key,
        text = text,
        progress = progress
    })
end

local function hidePrompt()
    if not shown then return end
    shown, shownKey, shownText, shownPct = false, nil, nil, nil
    SendNUIMessage({ action = 'prompt', show = false })
end

-- ---------- the pump ----------

CreateThread(function()
    if not Config.Fuel.enabled then return end

    local filling, fillAt = false, 0

    while true do
        local wait = 500
        local ped = PlayerPedId()
        local veh = GetVehiclePedIsIn(ped, false)
        local driving = veh ~= 0 and GetPedInVehicleSeat(veh, -1) == ped

        if driving
            and GetEntitySpeed(veh) < Config.Fuel.stopSpeed
            and nearPump(GetEntityCoords(veh)) then

            -- Per-frame from here: IsDisabledControlJustPressed is only true on
            -- the frame of the press, so a throttled loop would miss most of them.
            wait = 0

            local level = GetVehicleFuelLevel(veh)
            local running = GetIsVehicleEngineRunning(veh)

            -- Taken over so holding the refuel key doesn't also yank the
            -- handbrake, and so another resource's E prompt can't fire too.
            DisableControlAction(0, Config.Fuel.engineKey, true)
            DisableControlAction(0, Config.Fuel.refuelKey, true)

            if running and level < FULL then
                filling = false
                prompt('E', 'Shut off the engine')

                if IsDisabledControlJustPressed(0, Config.Fuel.engineKey) then
                    SetVehicleEngineOn(veh, false, true, true)
                end

            elseif running then
                -- Full tank, engine running: nothing to offer.
                filling = false
                hidePrompt()

            elseif level >= FULL then
                filling = false
                prompt('E', 'Start the engine')

                if IsDisabledControlJustPressed(0, Config.Fuel.engineKey) then
                    SetVehicleEngineOn(veh, true, false, true)
                end

            elseif IsDisabledControlPressed(0, Config.Fuel.refuelKey) then
                local now = GetGameTimer()
                if not filling then filling, fillAt = true, now end

                -- Real elapsed time rather than a per-frame step, so the fill
                -- rate is the same on a 30fps machine as on a 144fps one.
                local dt = (now - fillAt) / 1000.0
                fillAt = now

                level = math.min(100.0, level + Config.Fuel.refillPerSecond * dt)
                SetVehicleFuelLevel(veh, level)
                prompt(nil, 'Refuelling', level / 100.0)

            else
                filling = false
                prompt('SPACE', 'Hold to refuel', level / 100.0)
            end
        else
            filling = false
            hidePrompt()
        end

        Wait(wait)
    end
end)

-- ---------- burn ----------

CreateThread(function()
    if not (Config.Fuel.enabled and Config.Fuel.consumption) then return end

    while true do
        Wait(1000)

        local ped = PlayerPedId()
        local veh = GetVehiclePedIsIn(ped, false)

        if veh ~= 0 and GetPedInVehicleSeat(veh, -1) == ped
            and GetIsVehicleEngineRunning(veh) then

            local level = GetVehicleFuelLevel(veh)

            if level <= 0.0 then
                -- Dry tank: the engine won't hold, and won't restart either.
                SetVehicleEngineOn(veh, false, true, true)
            else
                -- Revs drive the burn rate, so idling is cheap and redlining
                -- isn't. Not a simulation, just enough that it isn't linear.
                local burn = Config.Fuel.usagePerSecond
                    * (0.4 + GetVehicleCurrentRpm(veh))
                SetVehicleFuelLevel(veh, math.max(0.0, level - burn))
            end
        end
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() then
        SendNUIMessage({ action = 'prompt', show = false })
    end
end)

exports('getFuel', function()
    local veh = GetVehiclePedIsIn(PlayerPedId(), false)
    if veh == 0 then return nil end
    return GetVehicleFuelLevel(veh)
end)
