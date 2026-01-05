fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'moritz_bike_rental'
author 'Moritz und Zen'
description 'Moritz Bike-Rental (ESX + ox_lib + ox_target + ox_inventory)'
version '1.0.3'

shared_scripts {
    '@ox_lib/init.lua',
    'config.lua'
}

client_scripts {
    'client.lua'
}

server_scripts {
    'server.lua'
}

dependencies {
    'ox_lib',
    'ox_target',
    'ox_inventory',
    'es_extended'
}
