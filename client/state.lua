-- Mirrors the server's priority / AOP / peacetime state into the NUI.

local state = { priorityMode = 'none', aop = '', peacetime = false }
local cooldown = 0

-- One entry per priority zone -- a single-priority server sends a list of one,
-- so the HUD draws its rows the same way either side of Config.Priority.dual.
local priorities = {}

local function push()
    SendNUIMessage({
        action = 'state',
        priorities = priorities,
        priority = state.priority,
        priorityMode = state.priorityMode,
        priorityHolder = state.priorityHolder,
        cooldown = cooldown,
        aop = state.aop,
        peacetime = state.peacetime
    })
end

RegisterNetEvent('lwk_hud:state', function(data)
    state = data or state
    cooldown = tonumber(state.cooldown) or 0
    priorities = state.priorities or {}
    push()
end)

-- Toasts in the top-right corner of the HUD. Swap this handler out if you'd
-- rather these went through a notification resource.
RegisterNetEvent('lwk_hud:notify', function(title, message)
    SendNUIMessage({
        action = 'notify',
        title = title or 'HUD',
        message = message
    })
end)

-- The commands themselves live on the server; the autocomplete has to be
-- registered client-side, so it sits here.
--
-- Under dual priority every command names a zone, so the hint has to say which
-- words are on offer -- and it reads them from the same config the server
-- builds its zones from, so a server that renames them doesn't end up
-- advertising ones that don't exist.
local zoneHint = nil

if Config.Priority and Config.Priority.dual then
    local names = {}
    for _, zone in ipairs(Config.Priority.zones or {}) do
        names[#names + 1] = tostring(zone.id or ''):lower()
    end
    if #names > 1 then zoneHint = table.concat(names, ' | ') end
end

if zoneHint then
    TriggerEvent('chat:addSuggestion', '/priority', 'Start a priority call', {
        { name = zoneHint, help = 'which priority' },
        { name = 'end | cooldown [mins] | onhold | reset', help = 'omit to start one' }
    })
    TriggerEvent('chat:addSuggestion', '/pr', 'Start a priority call', {
        { name = zoneHint, help = 'which priority' },
        { name = 'end | cd [mins] | hold | r', help = 'omit to start one' }
    })
else
    TriggerEvent('chat:addSuggestion', '/priority', 'Start a priority call', {
        { name = 'end | cooldown [mins] | onhold | reset', help = 'omit to start one' }
    })
    TriggerEvent('chat:addSuggestion', '/pr', 'Start a priority call', {
        { name = 'end | cd [mins] | hold | r', help = 'omit to start one' }
    })
end
TriggerEvent('chat:addSuggestion', '/aop', 'Set the area of patrol (admin)', {
    { name = 'area', help = '"none" clears it' }
})
TriggerEvent('chat:addSuggestion', '/peacetime', 'Toggle PeaceTime (admin)')
TriggerEvent('chat:addSuggestion', '/pt', 'Toggle PeaceTime (admin)')

exports('isPeacetime', function() return state.peacetime end)
exports('isPriorityActive', function() return state.priorityMode == 'active' end)
exports('getPriorityMode', function() return state.priorityMode, cooldown end)
exports('getAop', function() return state.aop end)
exports('getPriorities', function() return priorities end)

-- The countdown runs on the client so the server isn't broadcasting to everyone
-- once a second just to move a clock. The server's next broadcast re-syncs it.
CreateThread(function()
    while true do
        local moved = false

        for _, zone in ipairs(priorities) do
            local left = tonumber(zone.cooldown) or 0
            if left > 0 then
                zone.cooldown = left - 1
                moved = true
            end
        end

        if cooldown > 0 then
            cooldown = cooldown - 1
            moved = true
        end

        if moved then push() end
        Wait(1000)
    end
end)

-- Ask on start rather than waiting for the next change, so a fresh join or a
-- resource restart doesn't sit on stale defaults.
CreateThread(function()
    Wait(500)
    TriggerServerEvent('lwk_hud:requestState')
end)
