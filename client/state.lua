-- Mirrors the server's priority / AOP / peacetime state into the NUI.

local state = { priorityMode = 'none', aop = '', peacetime = false }
local cooldown = 0

local function push()
    SendNUIMessage({
        action = 'state',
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
TriggerEvent('chat:addSuggestion', '/priority', 'Start a priority call', {
    { name = 'end | cooldown [mins] | onhold | reset', help = 'omit to start one' }
})
TriggerEvent('chat:addSuggestion', '/pr', 'Start a priority call', {
    { name = 'end | cd [mins] | hold | r', help = 'omit to start one' }
})
TriggerEvent('chat:addSuggestion', '/aop', 'Set the area of patrol (admin)', {
    { name = 'area', help = '"none" clears it' }
})
TriggerEvent('chat:addSuggestion', '/peacetime', 'Toggle PeaceTime (admin)')
TriggerEvent('chat:addSuggestion', '/pt', 'Toggle PeaceTime (admin)')

exports('isPeacetime', function() return state.peacetime end)
exports('isPriorityActive', function() return state.priorityMode == 'active' end)
exports('getPriorityMode', function() return state.priorityMode, cooldown end)
exports('getAop', function() return state.aop end)

-- The countdown runs on the client so the server isn't broadcasting to everyone
-- once a second just to move a clock. The server's next broadcast re-syncs it.
CreateThread(function()
    while true do
        if cooldown > 0 then
            cooldown = cooldown - 1
            push()
        end
        Wait(1000)
    end
end)

-- Ask on start rather than waiting for the next change, so a fresh join or a
-- resource restart doesn't sit on stale defaults.
CreateThread(function()
    Wait(500)
    TriggerServerEvent('lwk_hud:requestState')
end)
