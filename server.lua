local ESX = exports['es_extended']:getSharedObject()

-- ====== LOCALE IN MAIN (SERVER) ======
local L = {
    title = 'Moritz Mofa-Rental',
    minutes = '%s Minuten',
    price = 'Preis: %s Euro',
    not_enough_money = 'Du hast nicht genug Geld.',
    already_renting = 'Du hast bereits ein Mofa gemietet.',
    spawn_failed = 'Bike konnte nicht gespawnt werden.',
    rented_ok = 'Bike gemietet. Viel Spass!',
    return_bike = 'Fahrrad zurueckgeben',
    not_your_bike = 'Das ist nicht dein Rental-Mofa.',
    refunded = 'Bike zurueckgegeben. Rueckerstattung: %s Euro.',
    no_refund = 'Bike zurueckgegeben. Keine Rueckerstattung mehr uebrig.'
}

local function t(key, ...)
    local entry = L[key] or key
    if select('#', ...) > 0 then
        return string.format(entry, ...)
    end
    return entry
end
-- =====================================

local RentalsByIdentifier = {} -- identifier -> rental data

local function clamp(n, a, b)
    if n < a then return a end
    if n > b then return b end
    return n
end

local function getPriceForDuration(minutes)
    local steps = math.floor(minutes / 15)
    local price = steps * (Config.PricePer15 or 300)
    if Config.MaxPrice then
        price = clamp(price, 0, Config.MaxPrice)
    end
    return price
end

local function removePayment(source, amount)
    amount = math.floor(amount)
    if amount <= 0 then return true end

    local xPlayer = ESX.GetPlayerFromId(source)
    if not xPlayer then return false end

    local mode = Config.Payment.mode

    if mode == 'item' then
        local itemName = Config.Payment.itemName or 'money'
        local count = exports.ox_inventory:Search(source, 'count', itemName) or 0
        if count < amount then
            return false
        end
        exports.ox_inventory:RemoveItem(source, itemName, amount)
        return true
    elseif mode == 'bank' then
        local bank = xPlayer.getAccount('bank')
        if not bank or (bank.money or 0) < amount then
            return false
        end
        xPlayer.removeAccountMoney('bank', amount)
        return true
    else
        local cash = xPlayer.getMoney()
        if cash < amount then
            return false
        end
        xPlayer.removeMoney(amount)
        return true
    end
end

local function addPayment(source, amount)
    amount = math.floor(amount)
    if amount <= 0 then return end

    local xPlayer = ESX.GetPlayerFromId(source)
    if not xPlayer then return end

    local mode = Config.Payment.mode

    if mode == 'item' then
        local itemName = Config.Payment.itemName or 'money'
        exports.ox_inventory:AddItem(source, itemName, amount)
    elseif mode == 'bank' then
        xPlayer.addAccountMoney('bank', amount)
    else
        xPlayer.addMoney(amount)
    end
end

local function isAdmin(source)
    local xPlayer = ESX.GetPlayerFromId(source)
    if not xPlayer then return false end
    local group = xPlayer.getGroup()
    return Config.AdminGroups and Config.AdminGroups[group] == true
end

AddEventHandler('onResourceStart', function(res)
    if res ~= GetCurrentResourceName() then return end

    print(('[moritz_bike_rental] server.lua gestartet. ResourceName=%s'):format(GetCurrentResourceName()))

    if not Config.ClearOnStart then return end

    local modelHash = joaat(Config.BikeModel or 'bmx')
    local prefix = (Config.PlatePrefix or 'NBIKE'):upper()

    CreateThread(function()
        Wait(1500)
        local vehicles = GetAllVehicles()
        local deleted = 0

        for _, veh in ipairs(vehicles) do
            if DoesEntityExist(veh) then
                if GetEntityModel(veh) == modelHash then
                    local plate = (GetVehicleNumberPlateText(veh) or ''):upper()
                    if plate:sub(1, #prefix) == prefix then
                        DeleteEntity(veh)
                        deleted += 1
                    end
                end
            end
        end

        print(('[moritz_bike_rental] ClearOnStart: %s Bikes geloescht.'):format(deleted))
        RentalsByIdentifier = {}
    end)
end)

-- ESX CALLBACK: Start Rental
ESX.RegisterServerCallback('moritz_bike_rental:startRental', function(source, cb, durationMinutes)
    local xPlayer = ESX.GetPlayerFromId(source)
    if not xPlayer then
        cb({ ok = false, msg = t('spawn_failed') })
        return
    end

    local identifier = xPlayer.identifier
    if RentalsByIdentifier[identifier] then
        cb({ ok = false, msg = t('already_renting') })
        return
    end

    durationMinutes = tonumber(durationMinutes) or 15

    local allowed = false
    for _, d in ipairs(Config.Durations or { 15, 30, 45 }) do
        if d == durationMinutes then
            allowed = true
            break
        end
    end

    if not allowed then
        cb({ ok = false, msg = t('spawn_failed') })
        return
    end

    local price = getPriceForDuration(durationMinutes)
    local paid = removePayment(source, price)
    if not paid then
        cb({ ok = false, msg = t('not_enough_money') })
        return
    end

    RentalsByIdentifier[identifier] = {
        identifier = identifier,
        ownerSource = source,
        duration = durationMinutes,
        price = price,
        startedAt = os.time(),
        plate = nil,
        netId = nil,
        model = Config.BikeModel or 'bmx'
    }

    cb({ ok = true, price = price, msg = t('rented_ok') })
end)

RegisterNetEvent('moritz_bike_rental:serverRegisterBike', function(plate, netId)
    local src = source
    local xPlayer = ESX.GetPlayerFromId(src)
    if not xPlayer then return end

    local identifier = xPlayer.identifier
    local rental = RentalsByIdentifier[identifier]
    if not rental then return end

    rental.plate = tostring(plate or ''):upper()
    rental.netId = tonumber(netId)
end)

-- ESX CALLBACK: Return Bike
ESX.RegisterServerCallback('moritz_bike_rental:returnBike', function(source, cb, plate)
    plate = tostring(plate or ''):upper()

    local xPlayer = ESX.GetPlayerFromId(source)
    if not xPlayer then
        cb({ ok = false, msg = t('spawn_failed') })
        return
    end

    local identifier = xPlayer.identifier
    local rental = RentalsByIdentifier[identifier]
    local admin = isAdmin(source)

    if not rental and admin then
        for _, r in pairs(RentalsByIdentifier) do
            if r.plate and r.plate:upper() == plate then
                rental = r
                break
            end
        end
    end

    if not rental or not rental.plate or rental.plate:upper() ~= plate then
        cb({ ok = false, msg = t('not_your_bike') })
        return
    end

    local now = os.time()
    local elapsedSeconds = now - (rental.startedAt or now)
    local elapsedMinutes = math.floor(elapsedSeconds / 60)

    local duration = tonumber(rental.duration) or 15
    local remaining = duration - elapsedMinutes
    if remaining < 0 then remaining = 0 end

    local perMinute = 0
    if duration > 0 then
        perMinute = (tonumber(rental.price) or 0) / duration
    end

    local refund = math.floor(remaining * perMinute)
    if refund < 0 then refund = 0 end

    local refundTarget = rental.ownerSource or source
    if GetPlayerPing(refundTarget) <= 0 then
        refundTarget = source
    end

    if refund > 0 then
        addPayment(refundTarget, refund)
    end

    RentalsByIdentifier[rental.identifier] = nil

    if refund > 0 then
        cb({ ok = true, refund = refund, msg = t('refunded', refund) })
    else
        cb({ ok = true, refund = 0, msg = t('no_refund') })
    end
end)

AddEventHandler('playerDropped', function()
    local src = source
    local xPlayer = ESX.GetPlayerFromId(src)
    if not xPlayer then return end
    RentalsByIdentifier[xPlayer.identifier] = nil
end)
