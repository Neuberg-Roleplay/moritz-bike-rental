local ESX = exports['es_extended']:getSharedObject()

-- ====== LOCALE IN MAIN (CLIENT) ======
local L = {
    title = 'Neuberg Rides',
    minutes = '%s Minuten',
    price = 'Preis: %s Euro',
    not_enough_money = 'Du hast nicht genug Geld.',
    already_renting = 'Du hast bereits ein Bike gemietet.',
    spawn_failed = 'Bike konnte nicht gespawnt werden.',
    rented_ok = 'Bike gemietet. Viel Spass!',
    return_bike = 'Mofa zurueckgeben',
    not_your_bike = 'Das ist nicht dein Mofa-Bike.',
    press_e = 'Druecke E um ein Bike zu mieten.'
}

local function t(key, ...)
    local entry = L[key] or key
    if select('#', ...) > 0 then
        return string.format(entry, ...)
    end
    return entry
end
-- =====================================

local activeBike = nil
local activePlate = nil
local activeDuration = nil

local function randomAlnum(len)
    local chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789'
    local out = {}
    for i = 1, len do
        local r = math.random(1, #chars)
        out[i] = chars:sub(r, r)
    end
    return table.concat(out)
end

local function makePlate()
    local prefix = (Config.PlatePrefix or 'NBIKE'):upper()
    if #prefix >= 8 then
        return prefix:sub(1, 8)
    end
    local rest = 8 - #prefix
    return prefix .. randomAlnum(rest)
end

local function drawMarkerAt(pos)
    local m = Config.Marker
    DrawMarker(
        m.type,
        pos.x, pos.y, pos.z - 0.98,
        0.0, 0.0, 0.0,
        0.0, 0.0, 0.0,
        m.size.x, m.size.y, m.size.z,
        0, 150, 255, 120,
        m.bobUpAndDown,
        m.faceCamera,
        2,
        m.rotate,
        nil, nil,
        false
    )
end

local function getPrice(duration)
    local steps = math.floor(duration / 15)
    local price = steps * (Config.PricePer15 or 300)
    local maxPrice = Config.MaxPrice or 900
    if price > maxPrice then price = maxPrice end
    if price < 0 then price = 0 end
    return price
end

local function addReturnTarget(entity)
    exports.ox_target:addLocalEntity(entity, {
        {
            name = 'moritz_bike_rental_return',
            icon = Config.TargetReturn.icon or 'fa-solid fa-rotate-left',
            label = t('return_bike'),
            distance = Config.TargetReturn.distance or 2.0,
            canInteract = function(ent)
                if not activeBike or ent ~= activeBike then
                    return false
                end
                return true
            end,
            onSelect = function()
                if not activeBike or not DoesEntityExist(activeBike) or not activePlate then return end

                ESX.TriggerServerCallback('moritz_bike_rental:returnBike', function(result)
                    if result and result.ok then
                        if DoesEntityExist(activeBike) then
                            DeleteEntity(activeBike)
                        end
                        activeBike = nil
                        activePlate = nil
                        activeDuration = nil
                        lib.notify({ title = t('title'), description = result.msg or '', type = 'success' })
                    else
                        lib.notify({ title = t('title'), description = (result and result.msg) or t('not_your_bike'), type = 'error' })
                    end
                end, activePlate)
            end
        }
    })
end

local function spawnBike(point)
    local modelName = Config.BikeModel or 'bmx'
    local model = joaat(modelName)

    lib.requestModel(model)

    local coords = point.bikeSpawn
    local heading = point.heading or 0.0

    local plate = makePlate()

    local veh = CreateVehicle(model, coords.x, coords.y, coords.z, heading, true, false)
    if not DoesEntityExist(veh) then
        return nil, nil
    end

    SetVehicleNumberPlateText(veh, plate)
    SetVehicleOnGroundProperly(veh)
    SetEntityAsMissionEntity(veh, true, true)
    SetVehicleHasBeenOwnedByPlayer(veh, true)

    local netId = NetworkGetNetworkIdFromEntity(veh)
    SetNetworkIdExistsOnAllMachines(netId, true)
    SetNetworkIdCanMigrate(netId, true)

    return veh, plate
end

local function openMenu(pointIndex)
    if activeBike and DoesEntityExist(activeBike) then
        lib.notify({ title = t('title'), description = t('already_renting'), type = 'error' })
        return
    end

    local options = {}
    for _, d in ipairs(Config.Durations or { 15, 30, 45 }) do
        local price = getPrice(d)
        options[#options + 1] = {
            title = t('minutes', d),
            description = t('price', price),
            icon = 'bicycle',
            onSelect = function()
                ESX.TriggerServerCallback('moritz_bike_rental:startRental', function(res)
                    if not res or not res.ok then
                        lib.notify({ title = t('title'), description = (res and res.msg) or t('not_enough_money'), type = 'error' })
                        return
                    end

                    local point = Config.RentalPoints[pointIndex]
                    local veh, plate = spawnBike(point)
                    if not veh then
                        lib.notify({ title = t('title'), description = t('spawn_failed'), type = 'error' })
                        return
                    end

                    activeBike = veh
                    activePlate = plate
                    activeDuration = d

                    TriggerServerEvent('moritz_bike_rental:serverRegisterBike', plate, NetworkGetNetworkIdFromEntity(veh))

                    addReturnTarget(veh)

                    lib.notify({ title = t('title'), description = res.msg or t('rented_ok'), type = 'success' })
                end, d)
            end
        }
    end

    lib.registerContext({
        id = 'moritz_bike_rental_menu',
        title = t('title'),
        options = options
    })
    lib.showContext('moritz_bike_rental_menu')
end

CreateThread(function()
    math.randomseed(GetGameTimer())

    while true do
        local sleep = 1000
        local ped = PlayerPedId()
        local pcoords = GetEntityCoords(ped)

        for i, point in ipairs(Config.RentalPoints or {}) do
            local dist = #(pcoords - point.marker)

            if Config.Marker.enabled and dist < (Config.Marker.drawDistance or 25.0) then
                sleep = 0
                drawMarkerAt(point.marker)

                if dist < 1.6 then
                    lib.showTextUI(t('press_e'), { position = 'left-center' })

                    if IsControlJustReleased(0, 38) then -- E
                        openMenu(i)
                    end
                else
                    lib.hideTextUI()
                end
            end
        end

        Wait(sleep)
    end
end)

CreateThread(function()
    while true do
        Wait(2000)
        if activeBike and (not DoesEntityExist(activeBike) or IsEntityDead(activeBike)) then
            activeBike = nil
            activePlate = nil
            activeDuration = nil
        end
    end
end)
