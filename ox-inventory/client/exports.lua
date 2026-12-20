-- Client exports: same names as ox_inventory.
local E = Utils.export

E('Items', function(name) return Items(name) end)

E('openInventory', function(invType, data)
    if invType == 'player' and data == nil then return RS.openInventory() end
    RS.openInventory(invType, data)
end)

E('closeInventory', function() RS.closeInventory() end)

-- Search the closest player (police / robbing). The server checks if it is allowed.
E('openNearbyInventory', function()
    local player = lib.getClosestPlayer(GetEntityCoords(cache.ped), Config.Distance.player, false)
    if not player then return RS.notify('Nobody is near you', 'error') end
    RS.openInventory('player', GetPlayerServerId(player))
end)

E('Search', function(search, items, metadata)
    if search == 1 then search = 'slots' elseif search == 2 then search = 'count' end
    local function one(name)
        local def = Items(name)
        if search == 'count' then return def and RS.count(name, metadata) or 0 end
        local list = {}
        if def then
            for _, item in pairs(RS.items) do
                if item.name == def.name and Utils.matches(item.metadata, metadata) then list[#list + 1] = item end
            end
            table.sort(list, function(a, b) return a.slot < b.slot end)
        end
        return list
    end
    if type(items) == 'table' then
        local result = {}
        for _, name in pairs(items) do result[name] = one(name) end
        return result
    end
    return one(items)
end)

E('GetItemCount', function(name, metadata)
    if type(name) == 'table' then
        local lowest
        for k, v in pairs(name) do
            local n = RS.count(type(k) == 'number' and v or k, metadata)
            lowest = lowest and math.min(lowest, n) or n
        end
        return lowest or 0
    end
    return RS.count(name, metadata)
end)

E('GetPlayerItems', function()
    local list = {}
    for _, item in pairs(RS.items) do list[#list + 1] = item end
    table.sort(list, function(a, b) return a.slot < b.slot end)
    return list
end)

E('GetPlayerWeight', function() return RS.weight end)
E('GetPlayerMaxWeight', function() return RS.maxWeight end)

E('GetSlotWithItem', function(name, metadata)
    local def = Items(name)
    if not def then return nil end
    for s = 1, RS.slots do
        local item = RS.items[s]
        if item and item.name == def.name and Utils.matches(item.metadata, metadata) then return item end
    end
end)

E('GetSlotIdWithItem', function(name, metadata)
    local def = Items(name)
    if not def then return nil end
    for s = 1, RS.slots do
        local item = RS.items[s]
        if item and item.name == def.name and Utils.matches(item.metadata, metadata) then return s end
    end
end)

E('getCurrentWeapon', function() return RS.currentWeapon end)

E('useItem', function(data, cb) RS.useItem(data, cb) end)
E('useSlot', function(slot) RS.useSlot(tonumber(slot)) end)

-- Extra lines in the item info, e.g. displayMetadata({ firstname = 'First name' })
E('displayMetadata', function(metadata, value)
    if type(metadata) == 'table' then
        for k, v in pairs(metadata) do RS.metaLabels[k] = v end
    elseif type(metadata) == 'string' and value then
        RS.metaLabels[metadata] = value
    end
    SendNUIMessage({ action = 'metaLabels', labels = RS.metaLabels })
end)

-- ox_inventory has these too
E('setStashTarget', function() end)
E('weaponWheel', function() end)
E('giveItemToTarget', function(serverId, slot, count)
    lib.callback.await('rs-inventory:give', false, serverId, slot, count)
end)
