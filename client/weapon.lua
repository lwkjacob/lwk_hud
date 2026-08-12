-- Weapon pod: which gun you're holding and what's left in it.
--
-- Bottom right, a black disc with the weapon glyph and clip/reserve underneath.
-- No rings -- health, armour and the rest already live on the pods under the
-- minimap, so this one is just the weapon.

local UNARMED = GetHashKey('WEAPON_UNARMED')

-- GetWeapontypeGroup hands back a signed 32-bit int, so every group hash above
-- 2^31 -- SMG, sniper, heavy, melee and unarmed -- arrives negative and misses
-- a table keyed by the documented unsigned value. Wrapping it back is what
-- keeps those four off the pistol fallback.
local function unsigned(hash)
    if hash < 0 then return hash + 0x100000000 end
    return hash
end

-- GetWeapontypeGroup hashes -> the glyph the NUI draws. Anything not listed
-- falls back to the pistol, which is the least wrong default.
local GROUP_KIND = {
    [416676503]  = 'pistol',
    [3337201093] = 'smg',
    [970310034]  = 'rifle',
    [1159398588] = 'rifle',      -- MG
    [860033945]  = 'shotgun',
    [3082541095] = 'sniper',
    [2725924767] = 'heavy',
    [1548507267] = 'thrown',
    [3566412244] = 'melee',
    [690389602]  = 'pistol',     -- stun gun
    [1595662460] = 'thrown',     -- petrol can / fire extinguisher
    [2685387236] = 'melee'       -- unarmed, never actually shown
}

-- Groups with nothing to count: the glyph shows, the numbers don't.
local NO_AMMO = { melee = true }

-- Thrown weapons carry a single count rather than a clip and a reserve.
local SINGLE_COUNT = { thrown = true }

local shown = false
local lastKind, lastClip, lastReserve = nil, nil, nil

local function hide()
    if not shown then return end
    shown = false
    lastKind, lastClip, lastReserve = nil, nil, nil
    SendNUIMessage({ action = 'weapon', show = false })
end

local function push(kind, clip, reserve, showAmmo)
    if shown and kind == lastKind and clip == lastClip and reserve == lastReserve then
        return
    end

    shown = true
    lastKind, lastClip, lastReserve = kind, clip, reserve

    SendNUIMessage({
        action = 'weapon',
        show = true,
        kind = kind,
        clip = clip,
        reserve = reserve,
        showAmmo = showAmmo
    })
end

CreateThread(function()
    if not Config.Weapon.enabled then return end

    while true do
        local ped = PlayerPedId()
        local weapon = GetSelectedPedWeapon(ped)

        local paused = Config.HideWhenPaused and IsPauseMenuActive()

        -- Same signed/unsigned trap as the group hash: both sides get wrapped
        -- so the comparison can't miss on the sign alone.
        if paused or weapon == 0 or unsigned(weapon) == unsigned(UNARMED)
            or not HasPedGotWeapon(ped, weapon, false) then
            hide()
        else
            local kind = GROUP_KIND[unsigned(GetWeapontypeGroup(weapon))] or 'pistol'

            if NO_AMMO[kind] then
                push(kind, nil, nil, false)
            else
                -- GetAmmoInPedWeapon is the total the ped carries, clip
                -- included, so the reserve is what's left after the clip.
                local total = GetAmmoInPedWeapon(ped, weapon)
                local _, clip = GetAmmoInClip(ped, weapon)
                clip = clip or 0

                if SINGLE_COUNT[kind] then
                    push(kind, total, nil, true)
                else
                    push(kind, clip, math.max(0, total - clip), true)
                end
            end
        end

        Wait(Config.Weapon.updateRate)
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() then
        SendNUIMessage({ action = 'weapon', show = false })
    end
end)

exports('getWeaponAmmo', function()
    return lastClip, lastReserve
end)
