-- Server-owned HUD state: priority, AOP and peacetime.
--
-- The server is the only writer. Clients never set these themselves, they just
-- render whatever the last broadcast said, so a client can't fake a priority
-- claim or clear peacetime by resource-injecting.

local state = {
    aop = Config.AOPDefault or '',
    peacetime = false
}

-- ---------- priority zones ----------
--
-- Priority is a small state machine rather than a boolean, because a server
-- needs to say "nobody may claim yet" (cooldown) and "claimed but paused"
-- (hold) as well as "free" and "running".
--   none | active | hold | cooldown
--
-- There is always a *list* of those machines, even on a server running the
-- single statewide priority -- that one is just a list of one. Keeping the
-- shape the same in both modes means the commands, the broadcast and the HUD
-- have one code path rather than a split for dual mode.

local ZONES = {}        -- ordered; the HUD draws its rows in this order
local ZONE_BY_KEY = {}  -- id and every alias, lower case -> zone

local function addZone(def)
    local id = tostring(def.id or ''):lower()
    if id == '' or ZONE_BY_KEY[id] then return false end

    local zone = {
        id = id,
        label = def.label or id:upper(),
        cooldownSeconds = tonumber(def.cooldownSeconds)
            or Config.PriorityCooldownSeconds,

        mode = 'none',
        holder = nil,       -- display name, for the HUD
        src = nil,          -- server id, so we know who may end it
        cooldownEnds = 0    -- os.time() seconds
    }

    ZONES[#ZONES + 1] = zone
    ZONE_BY_KEY[id] = zone

    for _, alias in ipairs(def.aliases or {}) do
        local key = tostring(alias):lower()
        -- First claim on an alias wins, so a typo in one zone's list can't
        -- quietly steal a word another zone already answers to.
        if key ~= '' and not ZONE_BY_KEY[key] then ZONE_BY_KEY[key] = zone end
    end

    return true
end

local function buildZones()
    local cfg = Config.Priority

    if cfg and cfg.dual then
        for _, def in ipairs(cfg.zones or {}) do
            if type(def) == 'table' then addZone(def) end
        end

        if #ZONES >= 2 then return end

        -- Dual asked for but not actually configured. Falling back to the
        -- single priority keeps the server running with commands that work,
        -- which beats booting with two rows that share one state or none.
        print('[lwk_hud] Config.Priority.dual is on but fewer than two valid ' ..
              'zones are defined -- falling back to a single priority')
        ZONES, ZONE_BY_KEY = {}, {}
    end

    addZone({ id = 'main', label = 'PRIORITY' })
end

buildZones()

local function isDual()
    return #ZONES > 1
end

-- Toast title, and the word the console line is filed under. On a single
-- priority server this is what it always was; on a dual one the zone is in
-- the title, so the message body doesn't have to carry it.
local function title(zone)
    if not isDual() then return 'PRIORITY' end
    return zone.label .. ' PRIORITY'
end

local function isAdmin(src)
    -- Console (src 0) is always allowed.
    if src == 0 then return true end
    return IsPlayerAceAllowed(src, Config.AdminAce)
end

local function cooldownLeft(zone)
    if zone.mode ~= 'cooldown' then return 0 end
    return math.max(0, zone.cooldownEnds - os.time())
end

local function payload()
    local list = {}
    local anyActive = false

    for i, zone in ipairs(ZONES) do
        list[i] = {
            id = zone.id,
            label = zone.label,
            mode = zone.mode,
            holder = zone.holder,
            -- Seconds, not a timestamp: the client counts down from this with
            -- its own clock, so a mismatched system time can't skew it.
            cooldown = cooldownLeft(zone)
        }
        if zone.mode == 'active' then anyActive = true end
    end

    local first = ZONES[1]

    return {
        -- What the HUD draws: one row per entry, in this order.
        priorities = list,

        -- The flat fields every earlier version sent, kept for anything
        -- already reading them. On a single-priority server they are exactly
        -- what they always were; on a dual one they describe the first zone,
        -- with `priority` meaning "some priority is running".
        priority = anyActive,
        priorityMode = first.mode,
        priorityHolder = first.holder,
        cooldown = cooldownLeft(first),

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

-- The console line carries the title too: on a dual server "Claimed by Jim."
-- on its own doesn't say which priority it was.
local function announce(heading, message)
    TriggerClientEvent('lwk_hud:notify', -1, heading, message)
    print(('[lwk_hud] %s: %s'):format(heading, message))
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

local function startCooldown(zone, seconds)
    zone.mode = 'cooldown'
    zone.holder = nil
    zone.src = nil
    zone.cooldownEnds = os.time() + seconds
    broadcast()
end

local function claimPriority(src, zone)
    if zone.mode == 'active' then
        notify(src, title(zone),
            'Already held by ' .. (zone.holder or 'someone') .. '.')
        return
    end

    if zone.mode == 'hold' then
        notify(src, title(zone), 'Priority is on hold.')
        return
    end

    if zone.mode == 'cooldown' then
        notify(src, title(zone),
            'Cooldown: ' .. clockOf(cooldownLeft(zone)) .. ' remaining.')
        return
    end

    if src == 0 then
        notify(src, title(zone),
            'Priority must be claimed by a player, not the console.')
        return
    end

    -- Splitting the priority in two is about spreading the roleplay around, so
    -- by default one person doesn't get to sit on both of them.
    if isDual() and Config.Priority.onePerPlayer then
        for _, other in ipairs(ZONES) do
            if other.src == src and (other.mode == 'active' or other.mode == 'hold') then
                notify(src, title(zone),
                    'You already hold the ' .. other.label .. ' priority.')
                return
            end
        end
    end

    zone.mode = 'active'
    zone.src = src
    zone.holder = GetPlayerName(src)
    broadcast()
    announce(title(zone), 'Claimed by ' .. zone.holder .. '.')
end

local function endPriority(src, zone)
    if zone.mode ~= 'active' and zone.mode ~= 'hold' then
        notify(src, title(zone), 'There is no active priority.')
        return
    end

    -- The holder can always end their own; anyone else needs admin.
    if src ~= zone.src and not isAdmin(src) then
        denied(src)
        return
    end

    local forced = src ~= zone.src
    local holder = zone.holder or 'unknown'

    zone.mode = 'none'
    zone.holder = nil
    zone.src = nil

    if Config.AutoCooldownOnEnd and zone.cooldownSeconds > 0 then
        startCooldown(zone, zone.cooldownSeconds)
    else
        broadcast()
    end

    if forced then
        announce(title(zone), holder .. "'s priority was force-ended by an admin.")
    else
        announce(title(zone), 'Ended by ' .. holder .. '.')
    end
end

-- Admins only past this point: hold, cooldown and reset are server management,
-- not something the person who claimed gets to decide.

local function holdPriority(src, zone)
    if not isAdmin(src) then return denied(src) end

    if zone.mode == 'hold' then
        zone.mode = zone.holder and 'active' or 'none'
        broadcast()
        announce(title(zone), 'Taken off hold.')
        return
    end

    zone.mode = 'hold'
    broadcast()
    announce(title(zone), 'Priority is now ON HOLD.')
end

local function cooldownPriority(src, zone, minutes)
    if not isAdmin(src) then return denied(src) end

    -- /priority cd 10  -> ten minutes; bare command uses the zone's default.
    local seconds = minutes and math.floor(minutes * 60) or zone.cooldownSeconds

    if seconds <= 0 then
        notify(src, title(zone), 'Cooldown length must be more than zero.')
        return
    end

    startCooldown(zone, seconds)
    announce(title(zone), 'Cooldown started: ' .. clockOf(seconds) .. '.')
end

local function resetPriority(src, zone)
    if not isAdmin(src) then return denied(src) end

    zone.mode = 'none'
    zone.holder = nil
    zone.src = nil
    zone.cooldownEnds = 0
    broadcast()
    announce(title(zone), 'Timer reset -- priority is available.')
end

-- ---------- argument parsing ----------

-- Pulls the zone out of wherever it appears, so `/pr end city` and
-- `/pr city end` both work -- people type it both ways and neither is wrong.
-- Returns the zones the command applies to (always a list) and the arguments
-- with the zone token taken out, so the caller parses what's left exactly as
-- it would on a single-priority server.
--
-- A single-priority server has nothing to name, so it always gets its one
-- zone. On a dual one, naming nothing returns nil and the caller decides
-- whether to work it out or ask.
local function takeZone(args)
    if not isDual() then return ZONES, args end

    local rest, found, all = {}, nil, false

    for _, arg in ipairs(args) do
        local word = tostring(arg):lower()

        if not found and not all and (word == 'all' or word == 'both') then
            all = true
        elseif not found and not all and ZONE_BY_KEY[word] then
            found = ZONE_BY_KEY[word]
        else
            rest[#rest + 1] = arg
        end
    end

    if all then return ZONES, rest end
    if found then return { found }, rest end
    return nil, rest
end

local function zoneList()
    local names = {}
    for i, zone in ipairs(ZONES) do names[i] = zone.label:lower() end
    return table.concat(names, ' | ')
end

-- What a player is holding right now, so `/pr end` on its own can work out
-- which one they mean when there is only one it could be.
local function heldBy(src)
    local held = nil

    for _, zone in ipairs(ZONES) do
        if zone.src == src and (zone.mode == 'active' or zone.mode == 'hold') then
            if held then return nil end   -- holds both; genuinely ambiguous
            held = zone
        end
    end

    return held
end

-- One entry point for every spelling. Bare /priority (or /pr) starts a call;
-- everything else is a subcommand with the short aliases folded in.
local function priorityCommand(src, args)
    local zones, rest = takeZone(args or {})
    local sub = (rest[1] or ''):lower()

    -- Ending is the one case worth guessing at: if the caller holds exactly
    -- one priority there is nothing ambiguous about "end mine".
    if not zones and (sub == 'end' or sub == 'e') then
        local held = heldBy(src)
        if held then zones = { held } end
    end

    if not zones then
        notify(src, 'PRIORITY', 'Which one? ' .. zoneList() ..
            (sub == '' and '' or ' | all'))
        return
    end

    -- Claiming both at once is never what anyone means, so `all` is only
    -- honoured for the admin subcommands that genuinely sweep.
    if sub == '' or sub == 'claim' or sub == 'start' then
        if #zones > 1 then
            notify(src, 'PRIORITY', 'Claim one at a time: ' .. zoneList() .. '.')
            return
        end
        claimPriority(src, zones[1])
        return
    end

    if sub == 'cooldown' or sub == 'cd' then
        local minutes = tonumber(rest[2])
        for _, zone in ipairs(zones) do cooldownPriority(src, zone, minutes) end
    elseif sub == 'onhold' or sub == 'hold' then
        for _, zone in ipairs(zones) do holdPriority(src, zone) end
    elseif sub == 'reset' or sub == 'r' then
        for _, zone in ipairs(zones) do resetPriority(src, zone) end
    elseif sub == 'end' or sub == 'e' then
        for _, zone in ipairs(zones) do endPriority(src, zone) end
    else
        notify(src, 'PRIORITY',
            'Usage: /priority ' .. (isDual() and '[' .. zoneList() .. '] ' or '') ..
            '[cooldown|cd [mins] | onhold|hold | reset|r | end]')
    end
end

RegisterCommand('priority', priorityCommand, false)
RegisterCommand('pr', priorityCommand, false)

-- Kept from the first version so anyone with them bound doesn't lose them.
-- They take arguments now only because dual mode needs somewhere to put the
-- zone; on a single-priority server they behave exactly as they always did.
RegisterCommand('prioclaim', function(src, args)
    priorityCommand(src, { 'claim', table.unpack(args or {}) })
end, false)

RegisterCommand('prioend', function(src, args)
    priorityCommand(src, { 'end', table.unpack(args or {}) })
end, false)

-- If the holder drops or crashes their priority would hang forever. They may
-- be holding more than one, so this sweeps rather than stopping at the first.
AddEventHandler('playerDropped', function()
    local src = source

    for _, zone in ipairs(ZONES) do
        if zone.src == src and (zone.mode == 'active' or zone.mode == 'hold') then
            zone.mode = 'none'
            zone.holder = nil
            zone.src = nil
            broadcast()
            announce(title(zone), 'Ended: the holder disconnected.')
        end
    end
end)

-- Cooldown expiry. One tick a second is plenty and costs nothing.
CreateThread(function()
    while true do
        for _, zone in ipairs(ZONES) do
            if zone.mode == 'cooldown' and cooldownLeft(zone) <= 0 then
                zone.mode = 'none'
                zone.cooldownEnds = 0
                broadcast()
                announce(title(zone), 'Cooldown over -- priority is available.')
            end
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
-- Both take an optional zone id or alias. Without one they answer for the
-- whole server the way they always have -- "is anything running?" -- so a
-- resource written before dual priority keeps working once it's switched on.
exports('isPriorityActive', function(id)
    if id then
        local zone = ZONE_BY_KEY[tostring(id):lower()]
        return zone ~= nil and zone.mode == 'active'
    end

    for _, zone in ipairs(ZONES) do
        if zone.mode == 'active' then return true end
    end

    return false
end)

exports('getPriorityMode', function(id)
    local zone = id and ZONE_BY_KEY[tostring(id):lower()] or ZONES[1]
    if not zone then return 'none', 0 end
    return zone.mode, cooldownLeft(zone)
end)

-- Every zone at once: id, label, mode, holder and cooldown seconds, in the
-- order the HUD draws them. The single-priority server returns a list of one.
exports('getPriorities', function() return payload().priorities end)

exports('setPeacetime', function(on)
    state.peacetime = not not on
    broadcast()
end)

exports('setAop', function(name)
    state.aop = tostring(name or '')
    broadcast()
end)
