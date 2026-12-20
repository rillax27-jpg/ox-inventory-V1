-- Weapons (basic): equip / holster from the inventory, ammo is kept in the item.
RS.currentWeapon = nil   -- item data of the equipped weapon

local function componentHashes(name)
    local def = Items(name)
    local list = def and def.client and def.client.component
    if type(list) == 'number' then return { list } end
    return type(list) == 'table' and list or {}
end

local function holster(silent)
    local weapon = RS.currentWeapon
    if not weapon then return end
    local ped = cache.ped
    local def = Items(weapon.name)
    if def and def.ammoname then
        TriggerServerEvent('rs-inventory:weaponAmmo', GetAmmoInPedWeapon(ped, def.hash))
    end
    RemoveWeaponFromPed(ped, def and def.hash or joaat(weapon.name))
    SetCurrentPedWeapon(ped, `WEAPON_UNARMED`, true)
    RS.currentWeapon = nil
    RS.weaponSlot = nil
    TriggerServerEvent('rs-inventory:holster')
    TriggerEvent('ox_inventory:currentWeapon', nil)
    SendNUIMessage({ action = 'weapon', slot = false })
    if not silent then lib.notify({ description = ('%s put away'):format(def and def.label or weapon.name) }) end
end
RS.holster = holster

function RS.useWeapon(item)
    if RS.currentWeapon then
        local same = RS.currentWeapon.slot == item.slot
        holster(not same)
        if same then return end
    end
    local data, reason = lib.callback.await('rs-inventory:equipWeapon', false, item.slot)
    if not data then return RS.notify(reason, 'error') end

    local def = Items(data.name)
    local ped = cache.ped
    local hash = def.hash
    local ammo = def.throwable and data.count or (tonumber(data.metadata.ammo) or 0)

    GiveWeaponToPed(ped, hash, 0, false, true)
    SetPedAmmo(ped, hash, ammo)
    if def.ammoname == nil and not def.throwable then SetPedInfiniteAmmo(ped, false, hash) end

    for _, component in pairs(data.metadata.components or {}) do
        for _, h in ipairs(componentHashes(component)) do
            if DoesWeaponTakeWeaponComponent(hash, h) then
                GiveWeaponComponentToPed(ped, hash, h)
                break
            end
        end
    end
    if tonumber(data.metadata.tint) then SetPedWeaponTintIndex(ped, hash, data.metadata.tint) end

    SetCurrentPedWeapon(ped, hash, true)
    RS.currentWeapon = data
    RS.weaponSlot = data.slot
    RS.weaponTime = GetGameTimer()
    TriggerEvent('ox_inventory:currentWeapon', data)
    SendNUIMessage({ action = 'weapon', slot = data.slot })
end

RegisterNetEvent('rs-inventory:client:disarm', function()
    if not RS.currentWeapon then return end
    local def = Items(RS.currentWeapon.name)
    RemoveWeaponFromPed(cache.ped, def and def.hash or joaat(RS.currentWeapon.name))
    SetCurrentPedWeapon(cache.ped, `WEAPON_UNARMED`, true)
    RS.currentWeapon = nil
    RS.weaponSlot = nil
    TriggerEvent('ox_inventory:currentWeapon', nil)
    SendNUIMessage({ action = 'weapon', slot = false })
end)

RegisterNetEvent('rs-inventory:client:weaponSlot', function(slot)
    if not RS.currentWeapon then return end
    RS.currentWeapon.slot = slot
    RS.weaponSlot = slot
    SendNUIMessage({ action = 'weapon', slot = slot })
end)

-- Send ammo to the server when it changes (max once a second), reload with R
CreateThread(function()
    local lastAmmo, lastSent = nil, 0
    while true do
        local weapon = RS.currentWeapon
        if weapon then
            local def = Items(weapon.name)
            local ped = cache.ped
            if GetGameTimer() - (RS.weaponTime or 0) > 1500 and GetSelectedPedWeapon(ped) ~= def.hash and not IsPedInAnyVehicle(ped, false) then
                -- the player changed weapon some other way
                holster(true)
            else
                local ammo = GetAmmoInPedWeapon(ped, def.hash)
                if ammo ~= lastAmmo and GetGameTimer() - lastSent > 1000 then
                    lastAmmo, lastSent = ammo, GetGameTimer()
                    if def.ammoname or def.throwable then TriggerServerEvent('rs-inventory:weaponAmmo', ammo) end
                end
                if def.ammoname and IsControlJustPressed(0, 45) and not IsPedReloading(ped) then
                    local clip = GetMaxAmmoInClip(ped, def.hash, true)
                    local _, inClip = GetAmmoInClip(ped, def.hash)
                    local need = (tonumber(clip) or 30) - (tonumber(inClip) or 0)
                    if ammo == 0 or need > 0 then
                        local newAmmo, reason = lib.callback.await('rs-inventory:reload', false, math.max(need, 1))
                        if newAmmo then
                            SetPedAmmo(ped, def.hash, newAmmo)
                            MakePedReload(ped)
                            lastAmmo = newAmmo
                        elseif reason then
                            RS.notify(reason, 'error')
                        end
                    end
                end
            end
            Wait(0)
        else
            lastAmmo = nil
            Wait(250)
        end
    end
end)

-- Holster when dying
AddStateBagChangeHandler('isDead', ('player:%s'):format(cache.serverId), function(_, _, value)
    if value then holster(true) end
end)
