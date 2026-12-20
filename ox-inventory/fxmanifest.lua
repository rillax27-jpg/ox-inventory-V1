fx_version 'cerulean'
game 'gta5'
lua54 'yes'
use_experimental_fxv2_oal 'yes'

name 'rs-inventory'
author 'RELLAX DEVELOPMENT'
description 'RS Inventory - inventory system made from zero, works in place of ox_inventory (Qbox)'
-- Qbox and ox_fuel check the ox_inventory version (qbx_core needs 2.42.1 or higher)
version '2.48.3'
rs_version '1.0.0'

-- Scripts made for ox_inventory work with this one (same exports, same events)
provide 'ox_inventory'

dependencies {
    '/onesync',
    'oxmysql',
    'ox_lib',
}

shared_scripts {
    '@ox_lib/init.lua',
    'config.lua',
    'shared/utils.lua',
    'shared/data.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua',
    'server/db.lua',
    'server/inventory.lua',
    'server/player.lua',
    'server/stashes.lua',
    'server/drops.lua',
    'server/vehicles.lua',
    'server/shops.lua',
    'server/extra.lua',
    'server/actions.lua',
    'server/weapons.lua',
    'server/exports.lua',
    'server/commands.lua',
}

client_scripts {
    'client/main.lua',
    'client/use.lua',
    'client/weapons.lua',
    'client/drops.lua',
    'client/places.lua',
    'client/exports.lua',
}

ui_page 'web/index.html'

files {
    'web/index.html',
    'web/style.css',
    'web/app.js',
    'web/images/*.png',
    'web/images/*.webp',
    'data/*.lua',
}

escrow_ignore {
    'config.lua',
    'data/*.lua',
}
