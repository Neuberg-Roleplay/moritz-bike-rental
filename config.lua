Config = {}

Config.BikeModel = 'mosquito'

-- MUSS 8 Zeichen ergeben (Prefix + Zufall wird auf 8 aufgefuellt)
Config.PlatePrefix = 'NBIKE'

Config.Durations = { 15, 30, 45 }

Config.PricePer15 = 300
Config.MaxPrice = 900

-- mode:
-- 'item' -> ox_inventory item (default money)
-- 'bank' -> ESX Bank Account
-- 'cash' -> ESX Cash
Config.Payment = {
    mode = 'item',
    itemName = 'money'
}

Config.Marker = {
    enabled = true,
    type = 38,
    drawDistance = 25.0,
    size = vec3(1.2, 1.2, 1.0),
    bobUpAndDown = false,
    faceCamera = true,
    rotate = false
}

Config.RentalPoints = {
    {
        label = 'Mofa Verleih',
        marker = vec3(-1034.62, -2733.39, 21.17),
        bikeSpawn = vec3(-1031.90, -2731.90, 20.18),
        heading = 240.0
    },
    {
        label = 'Mofa Verleih',
        marker = vec3(128.0186, -880.8735, 31.4799),
        bikeSpawn = vec3(132.4634, -889.1273, 30.2201),
        heading = 161.2031
    }

}

Config.TargetReturn = {
    icon = 'fa-solid fa-rotate-left',
    distance = 2.0
}

Config.ClearOnStart = true

Config.AdminGroups = {
    -- ['superadmin'] = true,
    -- ['admin'] = true
}
