-- Server exports: same names and arguments as ox_inventory.
local E = Utils.export

E('Items', function(name) return Items(name) end)

E('AddItem', function(inv, item, count, metadata, slot, cb)
    return Inventory.AddItem(inv, item, count, metadata, slot, cb)
end)

E('RemoveItem', function(inv, item, count, metadata, slot, ignoreTotal)
    return Inventory.RemoveItem(inv, item, count, metadata, slot, ignoreTotal)
end)

E('CanCarryItem', Inventory.CanCarryItem)
E('CanCarryWeight', Inventory.CanCarryWeight)
E('GetItemCount', Inventory.GetItemCount)
E('GetItem', Inventory.GetItem)
E('Search', Inventory.Search)
E('GetSlot', Inventory.GetSlot)
E('GetSlotWithItem', Inventory.GetSlotWithItem)
E('GetSlotsWithItem', Inventory.GetSlotsWithItem)
E('GetSlotIdWithItem', Inventory.GetSlotIdWithItem)
E('GetSlotIdsWithItem', Inventory.GetSlotIdsWithItem)
E('GetEmptySlot', Inventory.GetEmptySlot)
E('SetMetadata', Inventory.SetMetadata)
E('ClearInventory', Inventory.ClearInventory)
E('SetMaxWeight', Inventory.SetMaxWeight)
E('SetSlotCount', Inventory.SetSlotCount)

-- Qbox calls this when cash changes: no "+/- money" popup for accounts
E('SetItem', function(inv, item, count, metadata)
    local name = Utils.itemName(item)
    local account = false
    for _, a in ipairs(Config.Accounts) do
        if a == name then account = true end
    end
    Inventory.quiet = account
    local ok, result = pcall(Inventory.SetItem, inv, item, count, metadata)
    Inventory.quiet = false
    if not ok then error(result) end
    return result
end)

E('GetInventory', function(inv, owner)
    if owner and type(inv) ~= 'table' then inv = { id = inv, owner = owner } end
    local found = Inventory.get(inv)
    if not found then return false end
    local summary = RS.summary(found)
    summary.items = found.items
    return summary
end)

E('GetInventoryItems', function(inv, owner)
    if owner and type(inv) ~= 'table' then inv = { id = inv, owner = owner } end
    local found = Inventory.get(inv)
    return found and found.items or false
end)

E('RegisterStash', RS.registerStash)
E('RegisterShop', RS.registerShop)

E('CustomDrop', function(prefix, items, coords, slots, maxWeight, instance, model)
    return RS.createDrop(prefix, items, coords, slots, maxWeight, instance, model)
end)

E('CreateDropFromPlayer', function(playerId)
    local inv = Inventory.list[tonumber(playerId)]
    local coords = inv and RS.coords(inv.id)
    if not inv or not coords then return end
    local items = {}
    for _, item in pairs(inv.items) do items[#items + 1] = { item.name, item.count, item.metadata } end
    if #items == 0 then return end
    Inventory.ClearInventory(inv)
    return RS.createDrop('drop', items, vector3(coords.x, coords.y, coords.z - 0.95))
end)

E('registerHook', RS.registerHook)
E('removeHooks', RS.removeHooks)

E('GetCurrentWeapon', function(src) return RS.GetCurrentWeapon(tonumber(src)) end)

E('forceOpenInventory', function(playerId, invType, data)
    playerId = tonumber(playerId)
    if not playerId then return end
    local payload = RS.openFor(playerId, invType, data, true)
    if payload then TriggerClientEvent('rs-inventory:client:forceOpen', playerId, payload) end
end)

E('closeInventory', function(playerId)
    if tonumber(playerId) then RS.closeFor(tonumber(playerId)) end
end)

---------------------------------------------------------------- jail: take items and give them back
RS.registerStash('rs_confiscated', 'Confiscated', 250, 100000000)

E('ConfiscateInventory', function(playerId)
    local inv = Inventory.list[tonumber(playerId)]
    if not inv or not inv.owner then return false end
    local stash = RS.loadStash('rs_confiscated', inv.owner)
    for _, item in pairs(inv.items) do
        Inventory.AddItem(stash, item.name, item.count, item.metadata)
    end
    Inventory.quiet = true
    Inventory.ClearInventory(inv)
    Inventory.quiet = false
    Inventory.save(stash)
    return true
end)

E('ReturnInventory', function(playerId)
    local inv = Inventory.list[tonumber(playerId)]
    if not inv or not inv.owner then return false end
    local stash = RS.loadStash('rs_confiscated', inv.owner)
    for s, item in pairs(stash.items) do
        if Inventory.AddItem(inv, item.name, item.count, item.metadata) then stash.items[s] = nil end
    end
    Inventory.recalc(stash)
    stash.changed = true
    Inventory.save(stash)
    return true
end)

-- ox_inventory also has these; kept simple
E('GetContainerFromSlot', function() return nil end)
E('UpdateVehicle', function() end)
