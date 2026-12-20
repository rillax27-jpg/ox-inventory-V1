-- Weapons (basic): equip / holster, ammo saved in the item, reload from ammo items.
RS.currentWeapon = {}   -- [source] = { slot, serial, name }

function RS.GetCurrentWeapon(src)
    local cw = RS.currentWeapon[src]
    local inv = Inventory.list[src]
    local item = cw and inv and inv.items[cw.slot]
    if item and item.name == cw.name then return item end
    return nil
end

lib.callback.register('rs-inventory:equipWeapon', function(src, slot)
    local inv = Inventory.list[src]
    slot = tonumber(slot)
    local item = inv and slot and inv.items[slot]
    if not item then return false end
    local def = Items(item.name)
    if not def or not def.weapon then return false end
    if tonumber(item.metadata.durability) and item.metadata.durability <= 0 then
        return false, 'This weapon is broken'
    end
    RS.currentWeapon[src] = { slot = slot, serial = item.metadata.serial, name = item.name }
    return item
end)

RegisterNetEvent('rs-inventory:holster', function()
    RS.currentWeapon[source] = nil
end)

-- The client tells how much ammo is left (only going down is accepted)
RegisterNetEvent('rs-inventory:weaponAmmo', function(ammo)
    local src = source
    local cw = RS.currentWeapon[src]
    local inv = Inventory.list[src]
    local item = cw and inv and inv.items[cw.slot]
    if not item or item.name ~= cw.name then return end
    local def = Items(item.name)
    ammo = math.floor(tonumber(ammo) or -1)
    if ammo < 0 then return end

    if def.throwable then
        local used = item.count - ammo
        if used > 0 then Inventory.RemoveItem(inv, item.name, used, nil, cw.slot) end
        return
    end

    local current = tonumber(item.metadata.ammo)
    if not current or ammo >= current then return end
    local metadata = Utils.copy(item.metadata)
    metadata.ammo = ammo
    if def.durability and tonumber(metadata.durability) then
        metadata.durability = math.max(0, Utils.round(metadata.durability - def.durability * (current - ammo), 2))
    end
    Inventory.SetMetadata(inv, cw.slot, metadata)
end)

-- Move ammo items into the weapon. Returns the new ammo count.
lib.callback.register('rs-inventory:reload', function(src, need)
    local cw = RS.currentWeapon[src]
    local inv = Inventory.list[src]
    local item = cw and inv and inv.items[cw.slot]
    if not item or item.name ~= cw.name then return false end
    local def = Items(item.name)
    if not def.ammoname then return false end
    need = math.min(Utils.count(need) or 0, 250)
    if need < 1 then return false end
    local have = Inventory.GetItemCount(inv, def.ammoname)
    if have < 1 then return false, 'You have no ammo for this weapon' end
    local take = math.min(have, need)
    Inventory.RemoveItem(inv, def.ammoname, take)
    item = inv.items[cw.slot]
    local metadata = Utils.copy(item.metadata)
    metadata.ammo = (tonumber(metadata.ammo) or 0) + take
    Inventory.SetMetadata(inv, cw.slot, metadata)
    return metadata.ammo
end)

-- After a change in a player inventory: is the equipped weapon still there?
function RS.checkWeapon(inv)
    local cw = RS.currentWeapon[inv.id]
    if not cw then return end
    local item = inv.items[cw.slot]
    if item and item.name == cw.name and item.metadata.serial == cw.serial then return end
    if cw.serial then
        for s, other in pairs(inv.items) do
            if other.name == cw.name and other.metadata.serial == cw.serial then
                cw.slot = s
                TriggerClientEvent('rs-inventory:client:weaponSlot', inv.id, s)
                return
            end
        end
    end
    RS.currentWeapon[inv.id] = nil
    TriggerClientEvent('rs-inventory:client:disarm', inv.id)
end

AddEventHandler('playerDropped', function()
    RS.currentWeapon[source] = nil
end)
