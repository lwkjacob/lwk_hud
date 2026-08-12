-- client/settings.lua owns this table. Falling back here keeps the HUD running
-- on config defaults if that file hasn't loaded yet, instead of erroring out of
-- the update loop on every tick.
HudSettings = HudSettings or {
    unit = Config.SpeedUnit,
    alarmVolume = Config.Seatbelt.alarmVolume,
    clickVolume = Config.Seatbelt.clickVolume
}

local hudVisible = false
local seatbeltOn = false
local alarmOn = false

-- Our own indicator state. Declared up here because the HUD payload reads it
-- (see indicatorState) as well as the key handlers further down.
local indLeft, indRight = false, false
local lastSpeedMph = 0.0
local forcedHidden = false

local MPS_TO_MPH = 2.236936
local MPS_TO_KMH = 3.6
local MPS_TO_KNOTS = 1.943844

-- 14 is the game's own Boat class, which is jetskis and the submersibles as
-- well as the hulls you'd expect. Class rather than IsThisModelABoat because
-- the class is what the game itself sorts these by.
local function isBoat(veh)
    return GetVehicleClass(veh) == 14
end

-- 15 is Helicopters, 16 Planes. Only the latter has gear to raise, which is
-- why the lamp is asked for by class rather than shown on anything that flies.
local CLASS_PLANE = 16

local function isAircraft(veh)
    local class = GetVehicleClass(veh)
    return class == 15 or class == CLASS_PLANE
end

local M_TO_FEET = 3.28084

-- GetLandingGearState: 0 deployed, 1 retracting, 2 retracted, 3 deploying,
-- 4 broken. The lamp is lit when the wheels are down and blinks while they're
-- on the move, the way a real gear-unsafe light does.
local GEAR_DOWN = { [0] = true }
local GEAR_MOVING = { [1] = true, [3] = true }

local function sendUi(action, data)
    data = data or {}
    data.action = action
    SendNUIMessage(data)
end

local function setVisible(state)
    if forcedHidden then state = false end
    if hudVisible == state then return end
    hudVisible = state
    sendUi('visible', { value = state })
end

-- Called when the settings panel closes: the panel force-shows the HUD as a
-- preview, so the real visibility has to be pushed back down afterwards.
function HudRefreshVisible()
    sendUi('visible', { value = hudVisible })
end

local function setAlarm(state)
    if alarmOn == state then return end
    alarmOn = state
    sendUi('alarm', { value = state, volume = HudSettings.alarmVolume })
end

-- Whatever we set with SetVehicleIndicatorLights doesn't reliably read back out
-- of GetVehicleIndicatorLights, so the HUD trusts our own state first. The
-- native is still the fallback, which keeps the arrows working for indicators
-- switched on by the game or another resource.
local function indicatorState(veh)
    if indLeft and indRight then return 'hazard' end
    if indLeft then return 'left' end
    if indRight then return 'right' end

    -- Bitmask: 1 = left, 2 = right, 3 = hazards.
    local bits = GetVehicleIndicatorLights(veh)
    if bits == 3 then return 'hazard' end
    if bits == 1 then return 'left' end
    if bits == 2 then return 'right' end
    return 'none'
end

-- The game gives us which indicators are *enabled*, never the on/off phase of
-- the flash. Deriving the phase from the game clock keeps our arrows locked to
-- a fixed cadence instead of drifting the way a free-running CSS animation
-- does; tune Config.IndicatorBlinkMs / OffsetMs until it matches your build.
local function indicatorPhase()
    local period = Config.IndicatorBlinkMs
    local t = (GetGameTimer() + Config.IndicatorBlinkOffsetMs) % period
    return t < (period * 0.5)
end

local function lightState(veh)
    local _, lights, highbeams = GetVehicleLightsState(veh)
    if highbeams == 1 then return 'high' end
    if lights == 1 then return 'low' end
    return 'off'
end

-- Which panels are ajar, packed into one number: 1 front-left, 2 front-right,
-- 4 rear-left, 8 rear-right, 16 bonnet, 32 boot. A bitmask keeps this to a
-- single payload field instead of six, which matters at this update rate.
-- Indices are the game's own door ordering; a door the vehicle doesn't have
-- (or has lost) reads 0, so this quietly does the right thing on a bike.
local DOOR_BITS = { 1, 2, 4, 8, 16, 32 }

local function doorState(veh)
    local bits = 0

    for i = 0, 5 do
        if GetVehicleDoorAngleRatio(veh, i) > Config.DoorAjarRatio then
            bits = bits + DOOR_BITS[i + 1]
        end
    end

    return bits
end

local function ejectPlayer(ped, veh)
    SetEntityCoords(ped,
        GetOffsetFromEntityInWorldCoords(veh, 0.0, 1.5, 0.5))
    SetEntityVelocity(ped, GetEntityVelocity(veh))
    Wait(1)
    SetPedToRagdoll(ped, 4000, 3000, 0, false, false, false)
    ApplyDamageToPed(ped, 22, false)
end

-- ---------- indicators ----------
--
-- The game only tracks indicator state on the vehicle, and it is wiped whenever
-- you get out or switch cars, so ours is held here and pushed onto whatever
-- vehicle is being driven.

local indVeh, indAppliedL, indAppliedR = 0, nil, nil
local indAppliedAt = 0

local function applyIndicators(veh)
    local unchanged = veh == indVeh
        and indAppliedL == indLeft
        and indAppliedR == indRight

    -- Re-apply on a vehicle change even if the state itself hasn't moved, and
    -- refresh once a second regardless: the game drops the lamps on its own
    -- after things like a respawn or a network migration.
    if unchanged and (GetGameTimer() - indAppliedAt) < 1000 then return end

    indVeh, indAppliedL, indAppliedR = veh, indLeft, indRight
    indAppliedAt = GetGameTimer()
    SetVehicleIndicatorLights(veh, 1, indLeft)   -- 1 = left lamp
    SetVehicleIndicatorLights(veh, 0, indRight)  -- 0 = right lamp
end

-- Indicator state latches on the vehicle the same way the handbrake does, so
-- leaving the car has to switch the lamps off rather than just forget them.
-- Guarded on indVeh so the on-foot tick isn't poking a stale entity every 200ms.
local function clearIndicators()
    if indVeh ~= 0 then
        if DoesEntityExist(indVeh) then
            SetVehicleIndicatorLights(indVeh, 0, false)
            SetVehicleIndicatorLights(indVeh, 1, false)
        end
        indVeh, indAppliedL, indAppliedR = 0, nil, nil
    end
    indLeft, indRight = false, false
end

local function inDriverSeat()
    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, false)
    if veh == 0 or GetPedInVehicleSeat(veh, -1) ~= ped then return nil end
    return veh
end

-- Turning one side on cancels the other, the way a real stalk does.
local function setIndicator(side)
    if not Config.Indicators.enabled then return end
    if not inDriverSeat() then return end

    if side == 'left' then
        indLeft, indRight = not indLeft, false
    elseif side == 'right' then
        indRight, indLeft = not indRight, false
    else
        local on = not (indLeft and indRight)
        indLeft, indRight = on, on
    end
end

RegisterCommand('lwk_indleft', function() setIndicator('left') end, false)
RegisterCommand('lwk_indright', function() setIndicator('right') end, false)
RegisterCommand('lwk_hazards', function() setIndicator('hazard') end, false)

RegisterKeyMapping('lwk_indleft', 'Indicator: left',
    'keyboard', Config.Indicators.leftKey)
RegisterKeyMapping('lwk_indright', 'Indicator: right',
    'keyboard', Config.Indicators.rightKey)
RegisterKeyMapping('lwk_hazards', 'Hazard lights',
    'keyboard', Config.Indicators.hazardKey)

-- ---------- anchor ----------
--
-- Same shape as the indicators: our state is the truth, and it gets pushed back
-- onto the boat regularly because the game drops it on its own.

local anchored = false
local anchorVeh, anchorApplied, anchorAppliedAt = 0, nil, 0

local function applyAnchor(veh)
    local unchanged = veh == anchorVeh and anchorApplied == anchored
    if unchanged and (GetGameTimer() - anchorAppliedAt) < 1000 then return end

    anchorVeh, anchorApplied, anchorAppliedAt = veh, anchored, GetGameTimer()

    -- SetBoatAnchor on its own is released the moment a player is at the helm,
    -- which is exactly when we want it, so this has to be set alongside it or
    -- the boat just carries on. Frozen-when-anchored is what actually pins the
    -- hull; without it the anchor only stops it drifting.
    SetBoatRemainsAnchoredWhilePlayerIsDriver(veh, anchored)
    SetBoatFrozenWhenAnchored(veh, anchored)
    SetBoatAnchor(veh, anchored)
end

-- The anchor lets go when you leave the helm. Leaving it set would strand a
-- boat you no longer control with no way to raise it, since the only control
-- for it is on this HUD.
local function clearAnchor()
    if anchorVeh ~= 0 then
        if DoesEntityExist(anchorVeh) then
            SetBoatRemainsAnchoredWhilePlayerIsDriver(anchorVeh, false)
            SetBoatFrozenWhenAnchored(anchorVeh, false)
            SetBoatAnchor(anchorVeh, false)
        end
        anchorVeh, anchorApplied, anchorAppliedAt = 0, nil, 0
    end
    anchored = false
end

local function toggleAnchor()
    if not Config.Boat.enabled then return end

    local veh = inDriverSeat()
    if not veh or not isBoat(veh) then return end

    -- Dropping an anchor at speed would snap the boat to a halt, so it's
    -- refused rather than silently ignored. Raising it is always allowed.
    if not anchored
        and GetEntitySpeed(veh) * MPS_TO_MPH > Config.Boat.anchorSpeedMph then
        sendUi('notify', {
            title = 'ANCHOR',
            message = 'Too fast to drop anchor.'
        })
        return
    end

    anchored = not anchored
    applyAnchor(veh)
end

RegisterCommand('lwk_anchor', toggleAnchor, false)
RegisterKeyMapping('lwk_anchor', 'Boat: drop / raise anchor',
    'keyboard', Config.Boat.anchorKey)

-- Per-frame work. HideHudComponentThisFrame, DisableControlAction and
-- IsControlJustPressed only hold for the frame they run on, so they cannot live
-- in the throttled update loop below -- at 50ms they would apply on roughly one
-- frame in three, which is what used to swallow key presses.
CreateThread(function()
    while true do
        local ped = PlayerPedId()
        local veh = GetVehiclePedIsIn(ped, false)

        if veh ~= 0 and GetPedInVehicleSeat(veh, -1) == ped then
            if Config.HideDefaultVehicleHud then
                HideHudComponentThisFrame(6)  -- vehicle name
                HideHudComponentThisFrame(7)  -- area name
                HideHudComponentThisFrame(8)  -- vehicle class
                HideHudComponentThisFrame(9)  -- street name
            end

            if Config.Seatbelt.enabled and seatbeltOn then
                DisableControlAction(0, 75, true)  -- block exiting while belted
            end

            -- A boat has no indicator lamps to push, and a car has no anchor.
            if isBoat(veh) then
                applyAnchor(veh)

                -- Throttle would fight the anchor and shudder the hull against
                -- it, so at anchor it simply doesn't answer.
                if anchored then
                    DisableControlAction(0, 71, true)   -- accelerate
                    DisableControlAction(0, 72, true)   -- brake / reverse
                end
            else
                applyIndicators(veh)
            end

            Wait(0)
        else
            clearIndicators()
            clearAnchor()
            Wait(200)
        end
    end
end)

-- The belt is a key mapping rather than a polled control: IsControlJustPressed
-- is only true on the frame of the press, so polling it from the throttled loop
-- swallowed most presses. This also lets players rebind it in FiveM's settings.
local function toggleSeatbelt()
    if not Config.Seatbelt.enabled then return end

    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, false)
    if veh == 0 or GetPedInVehicleSeat(veh, -1) ~= ped then return end
    if Config.Boat.enabled and isBoat(veh) then return end

    seatbeltOn = not seatbeltOn
    sendUi('sound', {
        name = 'seatbeltclick',
        volume = HudSettings.clickVolume
    })
end

RegisterCommand('lwk_seatbelt', toggleSeatbelt, false)
RegisterKeyMapping('lwk_seatbelt', 'Toggle seatbelt',
    'keyboard', Config.Seatbelt.key)

CreateThread(function()
    while true do
        local ped = PlayerPedId()
        local veh = GetVehiclePedIsIn(ped, false)
        local inVehicle = veh ~= 0 and GetPedInVehicleSeat(veh, -1) == ped

        if not inVehicle then
            setAlarm(false)
            if hudVisible then
                setVisible(false)
                seatbeltOn = false
                lastSpeedMph = 0.0
            end
            Wait(250)
            goto continue
        end

        local paused = Config.HideWhenPaused and IsPauseMenuActive()
        setVisible(not paused)

        local boat = Config.Boat.enabled and isBoat(veh)
        local air = Config.Aircraft.enabled and isAircraft(veh)

        -- Nothing to be thrown through on either, so the belt goes away rather
        -- than sitting there unbuckled and chiming -- and an aircraft would set
        -- the crash detector off on every firm landing. Clearing it here also
        -- stops a belt left on in a car from blocking the exit control.
        local beltOn = Config.Seatbelt.enabled and not boat and not air
        if boat or air then seatbeltOn = false end

        local speedMps = GetEntitySpeed(veh)
        local speedMph = speedMps * MPS_TO_MPH
        local kmh = HudSettings.unit == 'kmh'
        local knots = (boat and Config.Boat.knots)
            or (air and Config.Aircraft.knots)

        local display
        if knots then
            display = speedMps * MPS_TO_KNOTS
        else
            display = kmh and speedMps * MPS_TO_KMH or speedMph
        end

        local gearText
        if GetEntitySpeedVector(veh, true).y < -1.0 then
            gearText = 'R'
        elseif speedMph < 1.0 then
            gearText = 'N'
        else
            gearText = tostring(GetVehicleCurrentGear(veh))
        end

        -- Engine health runs to 1000 but can go negative once the engine is
        -- dead, so the thresholds are compared before any clamping.
        local engine = GetVehicleEngineHealth(veh) / 1000.0

        local payload = {
            speed = math.floor(display + 0.5),
            unit = knots and 'KTS' or (kmh and 'KM/H' or 'MPH'),
            rpm = GetVehicleCurrentRpm(veh),
            gear = gearText,
            fuel = GetVehicleFuelLevel(veh) / 100.0,
            engine = engine,
            engineWarn = engine <= Config.Engine.warnAt,
            engineCritical = engine <= Config.Engine.criticalAt,
            doors = doorState(veh),
            indicator = indicatorState(veh),
            blink = indicatorPhase(),
            lights = lightState(veh),
            beltEnabled = beltOn,
            belt = seatbeltOn,
            boat = boat,
            anchored = anchored,
            air = air,
            handbrake = GetVehicleHandbrake(veh)
        }

        -- Only paid for when something is actually flying: the attitude and
        -- gear natives are dead weight on a car at this update rate.
        if air then
            local metres = GetEntityHeightAboveGround(veh)
            payload.alt = math.floor(
                (Config.Aircraft.feet and metres * M_TO_FEET or metres) + 0.5)
            payload.altUnit = Config.Aircraft.feet and 'FT' or 'M'
            payload.pitch = GetEntityPitch(veh)
            payload.roll = GetEntityRoll(veh)

            if GetVehicleClass(veh) == CLASS_PLANE then
                local gear = GetLandingGearState(veh)
                payload.gearHas = true
                payload.gearDown = GEAR_DOWN[gear] or false
                payload.gearMoving = GEAR_MOVING[gear] or false
            end
        end

        sendUi('vehicle', payload)

        if not beltOn then setAlarm(false) end

        if beltOn then
            setAlarm(not seatbeltOn and speedMph >= Config.Seatbelt.alarmSpeedMph)

            if not seatbeltOn
                and lastSpeedMph > Config.Seatbelt.ejectSpeedMph
                and (lastSpeedMph - speedMph) > Config.Seatbelt.ejectDeltaMph then
                ejectPlayer(ped, veh)
            end
        end

        lastSpeedMph = speedMph
        Wait(Config.UpdateRate)

        ::continue::
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() then
        -- Indicator and anchor state both latch on the vehicle, so stopping the
        -- resource without clearing them would leave the car blinking, or the
        -- boat pinned to the spot, for good.
        clearIndicators()
        clearAnchor()

        local veh = GetVehiclePedIsIn(PlayerPedId(), false)
        if veh ~= 0 then
            SetVehicleIndicatorLights(veh, 0, false)
            SetVehicleIndicatorLights(veh, 1, false)
        end

        sendUi('alarm', { value = false })
        sendUi('visible', { value = false })
    end
end)

exports('setVisible', function(state)
    forcedHidden = not state
    if forcedHidden then setVisible(false) end
end)

exports('getSeatbelt', function()
    return seatbeltOn
end)
