fx_version 'cerulean'
game 'gta5'

author 'lwk'
description 'LWK HUD - black & white vehicle HUD'
version '1.0.0'

-- GPL-3, forced by the cx-hud minimap assets in stream/ and the OCRP postal
-- map in data/. Full text in LICENSE.


lua54 'yes'

shared_scripts {
    'config.lua'
}

client_scripts {
    'client/minimap.lua',
    'client/settings.lua',
    'client/vehicle.lua',
    'client/player.lua',
    'client/weapon.lua',
    'client/speedlimit.lua',
    'client/state.lua',
    'client/postal.lua',
    'client/fuel.lua'
}

server_scripts {
    'server/state.lua'
}

ui_page 'nui/index.html'

files {
    'nui/index.html',
    'nui/style.css',
    'nui/app.js',
    'nui/audio/*.ogg',
    'stream/squaremap.ytd',
    'data/postals.json',
    'data/street_limits.json'
}
