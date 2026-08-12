-- Server-owned HUD state: priority, AOP and peacetime.
--
-- The server is the only writer. Clients never set these themselves, they just
-- render whatever the last broadcast said, so a client can't fake a priority
-- claim or clear peacetime by resource-injecting.

-- Priority is a small state machine rather than a boolean, because a server
-- needs to say "nobody may claim yet" (cooldown) and "claimed but paused"
-- (hold) as well as "free" and "running".
--   none | active | hold | cooldown
local state = {
    mode = 'none',
    priorityHolder = nil,   -- display name, for the HUD
    prioritySrc = nil,      -- server id, so we know who may end it
    cooldownEnds = 0,       -- os.time() seconds
    aop = Config.AOPDefault or '',
    peacetime = false
}

local function isAdmin(src)
    -- Console (src 0) is always allowed.
    if src == 0 then return true end
    return IsPlayerAceAllowed(src, Config.AdminAce)
end

local function cooldownLeft()
    if state.mode ~= 'cooldown' then return 0 end
    return math.max(0, state.cooldownEnds - os.time())
end

local function payload()
    return {
        -- Kept for anything that just wants "is a priority running".
        priority = state.mode == 'active',
        priorityMode = state.mode,
        priorityHolder = state.priorityHolder,
        -- Seconds, not a timestamp: the client counts down from this with its
        -- own clock, so a mismatched system time can't skew the display.
        cooldown = cooldownLeft(),
        aop = state.aop,
        peacetime = state.peacetime
    }
end

local function broadcast()
    TriggerClientEvent('lwk_hud:state', -1, payload())
end

local function notify(src, title, message)
    if src == 0 then
        print('[lwk_hud] ' .. message)
    else
        TriggerClientEvent('lwk_hud:notify', src, title, message)
    end
end

local function announce(title, message)
    TriggerClientEvent('lwk_hud:notify', -1, title, message)
    print('[lwk_hud] ' .. message)
end

local function denied(src)
    notify(src, 'DENIED', 'You do not have permission to do that.')
end

-- New joiners need the current state; the periodic broadcast below is not
-- enough on its own because it only fires when something changes.
RegisterNetEvent('lwk_hud:requestState', function()
    TriggerClientEvent('lwk_hud:state', source, payload())
end)

-- ---------- priority ----------

local function clockOf(seconds)
    return ('%d:%02d'):format(math.floor(seconds / 60), seconds % 60)
end

local function startCooldown(seconds)
    state.mode = 'cooldown'
    state.priorityHolder = nil
    state.prioritySrc = nil
    state.cooldownEnds = os.time() + seconds
    broadcast()
end

local function claimPriority(src)
    if state.mode == 'active' then
        notify(src, 'PRIORITY',
            'Already held by ' .. (state.priorityHolder or 'someone') .. '.')
        return
    end

    if state.mode == 'hold' then
        notify(src, 'PRIORITY', 'Priority is on hold.')
        return
    end

    if state.mode == 'cooldown' then
        notify(src, 'PRIORITY', 'Cooldown: ' .. clockOf(cooldownLeft()) .. ' remaining.')
        return
    end

    if src == 0 then
        notify(src, 'PRIORITY', 'Priority must be claimed by a player, not the console.')
        return
    end

    state.mode = 'active'
    state.prioritySrc = src
    state.priorityHolder = GetPlayerName(src)
    broadcast()
    announce('PRIORITY', 'Claimed by ' .. state.priorityHolder .. '.')
end

local function endPriority(src)
    if state.mode ~= 'active' and state.mode ~= 'hold' then
        notify(src, 'PRIORITY', 'There is no active priority.')
        return
    end

    -- The holder can always end their own; anyone else needs admin.
    if src ~= state.prioritySrc and not isAdmin(src) then
        denied(src)
        return
    end

    local forced = src ~= state.prioritySrc
    local holder = state.priorityHolder or 'unknown'

    state.mode = 'none'
    state.priorityHolder = nil
    state.prioritySrc = nil

    if Config.AutoCooldownOnEnd and Config.PriorityCooldownSeconds > 0 then
        startCooldown(Config.PriorityCooldownSeconds)
    else
        broadcast()
    end

    if forced then
        announce('PRIORITY', holder .. "'s priority was force-ended by an admin.")
    else
        announce('PRIORITY', 'Ended by ' .. holder .. '.')
    end
end

-- Admins only past this point: hold, cooldown and reset are server management,
-- not something the person who claimed gets to decide.

local function holdPriority(src)
    if not isAdmin(src) then return denied(src) end

    if state.mode == 'hold' then
        state.mode = state.priorityHolder and 'active' or 'none'
        broadcast()
        announce('PRIORITY', 'Taken off hold.')
        return
    end

    state.mode = 'hold'
    broadcast()
    announce('PRIORITY', 'Priority is now ON HOLD.')
end

local function cooldownPriority(src, args)
    if not isAdmin(src) then return denied(src) end

    -- /priority cd 10  -> ten minutes; bare command uses the config default.
    local minutes = tonumber(args[2])
    local seconds = minutes and math.floor(minutes * 60) or Config.PriorityCooldownSeconds

    if seconds <= 0 then
        notify(src, 'PRIORITY', 'Cooldown length must be more than zero.')
        return
    end

    startCooldown(seconds)
    announce('PRIORITY', 'Cooldown started: ' .. clockOf(seconds) .. '.')
end

local function resetPriority(src)
    if not isAdmin(src) then return denied(src) end

    state.mode = 'none'
    state.priorityHolder = nil
    state.prioritySrc = nil
    state.cooldownEnds = 0
    broadcast()
    announce('PRIORITY', 'Timer reset -- priority is available.')
end

-- One entry point for every spelling. Bare /priority (or /pr) starts a call;
-- everything else is a subcommand with the short aliases folded in.
local function priorityCommand(src, args)
    local sub = (args[1] or ''):lower()

    if sub == '' then
        claimPriority(src)
    elseif sub == 'cooldown' or sub == 'cd' then
        cooldownPriority(src, args)
    elseif sub == 'onhold' or sub == 'hold' then
        holdPriority(src)
    elseif sub == 'reset' or sub == 'r' then
        resetPriority(src)
    elseif sub == 'end' or sub == 'e' then
        endPriority(src)
    elseif sub == 'claim' or sub == 'start' then
        claimPriority(src)
    else
        notify(src, 'PRIORITY',
            'Usage: /priority [cooldown|cd [mins] | onhold|hold | reset|r | end]')
    end
end

RegisterCommand('priority', priorityCommand, false)
RegisterCommand('pr', priorityCommand, false)

-- Kept from the first version so anyone with them bound doesn't lose them.
RegisterCommand('prioclaim', function(src) claimPriority(src) end, false)
RegisterCommand('prioend', function(src) endPriority(src) end, false)

-- If the holder drops or crashes the priority would hang forever.
AddEventHandler('playerDropped', function()
    local src = source
    if (state.mode == 'active' or state.mode == 'hold')
        and state.prioritySrc == src then
        state.mode = 'none'
        state.priorityHolder = nil
        state.prioritySrc = nil
        broadcast()
        announce('PRIORITY', 'Ended: the holder disconnected.')
    end
end)

-- Cooldown expiry. One tick a second is plenty and costs nothing.
CreateThread(function()
    while true do
        if state.mode == 'cooldown' and cooldownLeft() <= 0 then
            state.mode = 'none'
            state.cooldownEnds = 0
            broadcast()
            announce('PRIORITY', 'Cooldown over -- priority is available.')
        end
        Wait(1000)
    end
end)

-- ---------- AOP ----------

local function setAop(src, args)
    if not isAdmin(src) then return denied(src) end

    local name = table.concat(args, ' '):gsub('^%s+', ''):gsub('%s+$', '')

    if name == '' then
        notify(src, 'AOP', 'Usage: /aop <area>   (or /aop none to clear)')
        return
    end

    if name:lower() == 'none' or name:lower() == 'clear' then
        state.aop = ''
        broadcast()
        announce('AOP', 'Area of play cleared.')
        return
    end

    if #name > Config.AOPMaxLength then
        name = name:sub(1, Config.AOPMaxLength)
    end

    state.aop = name
    broadcast()
    announce('AOP', 'Area of play is now ' .. name .. '.')
end

RegisterCommand('aop', function(src, args) setAop(src, args) end, false)

-- ---------- peacetime ----------

local function setPeacetime(src, args)
    if not isAdmin(src) then return denied(src) end

    local want = not state.peacetime
    local arg = (args[1] or ''):lower()
    if arg == 'on' or arg == 'true' or arg == '1' then
        want = true
    elseif arg == 'off' or arg == 'false' or arg == '0' then
        want = false
    end

    if want == state.peacetime then
        notify(src, 'PEACETIME',
            'Peacetime is already ' .. (want and 'active' or 'inactive') .. '.')
        return
    end

    state.peacetime = want
    broadcast()
    announce('PEACETIME', want and 'Peacetime is now ACTIVE.'
                                or 'Peacetime is now INACTIVE.')
end

RegisterCommand('peacetime', function(src, args) setPeacetime(src, args) end, false)
RegisterCommand('pt', function(src, args) setPeacetime(src, args) end, false)

-- ---------- exports ----------

exports('getState', function() return payload() end)
exports('isPeacetime', function() return state.peacetime end)
exports('isPriorityActive', function() return state.mode == 'active' end)
exports('getPriorityMode', function() return state.mode, cooldownLeft() end)

exports('setPeacetime', function(on)
    state.peacetime = not not on
    broadcast()
end)

exports('setAop', function(name)
    state.aop = tostring(name or '')
    broadcast()
end)
