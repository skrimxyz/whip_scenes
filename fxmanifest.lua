fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'whip_scenes'
description 'RP scenes: a short text placed where the player looks, seen in the world by everyone near it'
version '2.6.7'

dependency 'whip_core'      -- a whip_core restart restarts this resource too
dependency 'oxmysql'
whip_requires '1.0'

ui_page 'html/panel/index.html'

shared_scripts {
    '@whip_core/lib/satellite.lua',
    'config.lua',
    'shared/settings.lua',
    'shared/surface.lua',
    'shared/color.lua',
    'shared/fonts.lua',
    'shared/sizes.lua',
    'shared/backgrounds.lua',
}
server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua',
    'server/admin.lua',
}
client_scripts {
    '@whip_core/client/world_quad.lua',
    'client/draw.lua',
    'client/place.lua',
    'client/admin.lua',
}
files {
    'html/*.css',
    'html/fonts/*.woff2',
    'html/panel/*.html',
    'html/panel/*.css',
    'html/panel/*.js',
    'html/scene/*.html',
}
