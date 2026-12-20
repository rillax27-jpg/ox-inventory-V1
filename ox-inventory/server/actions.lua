-- Everything the player does in the UI. The server checks every action.

---------------------------------------------------------------- send changes
Inventory.onChange = function(inv, slots)
    local updates = {}
    for _, s in ipairs(slots or {}) do
        updates[#updates + 1] = { slot = s, item = inv.items[s] or false }
    end
    local payload = { updates = updates, weight = inv.weight, maxWeight = inv.maxWeight, slots = inv.slots }
    if inv.type == 'player' then
        TriggerClientEvent('rs-inventory:client:update', inv.id, 'player', inv.id, payload)
        RS.syncPlayer(inv)
        if RS.checkWeapon then RS.checkWeapon(inv) end
    end
    for viewer in pairs(inv.viewers or {}) do
        if viewer ~= inv.id then
            TriggerClientEvent('rs-inventory:client:update', viewer, 'right', inv.id, payload)
        end
    end
end

Inventory.quiet = false
Inventory.onItemNotify = function(inv, def, count, action)
    if Inventory.quiet or inv.type ~= 'player' or not Config.ItemNotify or count <= 0 then return end
    TriggerClientEvent('rs-inventory:client:notify', inv.id, { name = def.name, label = def.label, count = count, action = action })
end

local GROUND = function()
    return { id = 'newdrop', type = 'newdrop', label = 'Ground', slots = Config.DropSlots, weight = 0, maxWeight = Config.DropWeight, items = {} }
end

---------------------------------------------------------------- open / close
local function closeRight(src)
    local id = RS.open[src]
    if not id then return end
    RS.open[src] = nil
    local inv = Inventory.list[id]
    if not inv then return end
    inv.viewers[src] = nil
    if next(inv.viewers) == nil then
        if inv.type == 'stash' or inv.type == 'trunk' or inv.type == 'glovebox' then Inventory.save(inv) end
        RS.removeDropIfEmpty(inv)
    end
    TriggerEvent('ox_inventory:closedInventory', src, id)
end

function RS.closeFor(src)
    closeRight(src)
    TriggerClientEvent('rs-inventory:client:forceClose', src)
end

function RS.openOtherPlayer(src, target, force)
    target = tonumber(target)
    if not target or target == src then return nil, 'No player here' end
    local inv = Inventory.list[target]
    if not inv then return nil, 'No player here' end
    if not force and not IsPlayerAceAllowed(src, 'command') then
        local a, b = RS.coords(src), RS.coords(target)
        if not a or not b or #(a - b) > Config.Distance.player + 1.0 then return nil, 'You are too far' end
        local player = RS.getPlayer(target)
        local meta = player and player.PlayerData.metadata or {}
        local state = Player(target).state
        if not (meta.isdead or meta.inlaststand or meta.ishandcuffed or state.isDead or state.handsUp or state.isCuffed or state.handcuffed) then
            return nil, 'You can not search this player'
        end
    end
    return inv
end

-- Is the player still close to this inventory?
local function stillNear(src, inv)
    if inv.type == 'player' then
        if inv.id == src then return true end
        if IsPlayerAceAllowed(src, 'command') then return true end
        local a, b = RS.coords(src), RS.coords(inv.id)
        return a and b and #(a - b) <= Config.Distance.player + 2.0
    end
    local coords = RS.coords(src)
    if not coords then return false end
    if inv.type == 'drop' then
        return #(coords - inv.coords) <= Config.Distance.drop + 2.0
    elseif inv.type == 'stash' then
        return not inv.coords or #(coords - inv.coords) <= Config.Distance.stash + 3.0
    elseif inv.type == 'trunk' then
        return inv.entity and DoesEntityExist(inv.entity) and #(coords - GetEntityCoords(inv.entity)) <= Config.Distance.vehicle + 3.0
    elseif inv.type == 'glovebox' then
        return inv.entity and GetVehiclePedIsIn(GetPlayerPed(src), false) == inv.entity
    end
    return true
end

-- Returns the right inventory for an open request, or nil + reason
function RS.findRight(src, invType, data, force)
    if invType == 'stash' then
        return RS.openStash(src, data, force)
    elseif invType == 'drop' then
        local inv = Inventory.list[type(data) == 'table' and data.id or data]
        if not inv or inv.type ~= 'drop' then return nil, 'Nothing here' end
        if not force and not stillNear(src, inv) then return nil, 'You are too far' end
        return inv
    elseif invType == 'trunk' or invType == 'glovebox' then
        return RS.openVehicle(src, invType, type(data) == 'table' and data.netId or data, type(data) == 'table' and data.class)
    elseif invType == 'shop' then
        return RS.openShop(src, data)
    elseif invType == 'player' then
        return RS.openOtherPlayer(src, type(data) == 'table' and data.id or data, force)
    end
    return nil, 'Unknown inventory'
end

-- Open for `src`. Returns the payload for the client or nil, reason
function RS.openFor(src, invType, data, force)
    local inv = Inventory.list[src]
    if not inv then return nil, 'Your inventory is not loaded yet' end
    closeRight(src)
    local right
    if invType then
        local reason
        right, reason = RS.findRight(src, invType, data, force)
        if not right then return nil, reason end
        local allowed = RS.triggerHook('openInventory', { source = src, inventoryId = right.id, inventoryType = right.type })
        if allowed == false then return nil end
        right.viewers[src] = true
        RS.open[src] = right.id
        TriggerEvent('ox_inventory:openedInventory', src, right.id)
    end
    return {
        left = RS.summary(inv),
        right = right and RS.summary(right) or GROUND(),
        weaponSlot = RS.currentWeapon[src] and RS.currentWeapon[src].slot or nil,
    }
end

lib.callback.register('rs-inventory:open', function(src, invType, data)
    return RS.openFor(src, invType, data, false)
end)

RegisterNetEvent('rs-inventory:close', function()
    closeRight(source)
end)

---------------------------------------------------------------- move
local function sideInv(src, side)
    if side == 'player' then return Inventory.list[src] end
    if side == 'right' then
        local id = RS.open[src]
        return id and Inventory.list[id] or nil
    end
end

local lastAction = {}
local function tooFast(src)
    local now = GetGameTimer()
    if lastAction[src] and now - lastAction[src] < 50 then return true end
    lastAction[src] = now
    return false
end

lib.callback.register('rs-inventory:swap', function(src, data)
    if type(data) ~= 'table' or tooFast(src) then return false end
    local fromSlot, toSlot = tonumber(data.fromSlot), tonumber(data.toSlot)
    if not fromSlot or not toSlot then return false end
    local from = sideInv(src, data.from)
    if not from or from.type == 'shop' then return false end

    local to, newDrop
    if data.to == 'newdrop' then
        if RS.open[src] then return false end
        if not from.items[fromSlot] then return false end
        local coords = RS.coords(src)
        if not coords then return false end
        local id = RS.createDrop('drop', {}, vector3(coords.x, coords.y, coords.z - 0.95), nil, nil, GetPlayerRoutingBucket(src))
        to = Inventory.list[id]
        to.viewers[src] = true
        RS.open[src] = id
        newDrop = true
        if toSlot > to.slots then toSlot = 1 end
    else
        to = sideInv(src, data.to)
    end
    if not to or to.type == 'shop' then return false end

    if not stillNear(src, from) or not stillNear(src, to) then
        RS.closeFor(src)
        return false, 'You are too far'
    end

    if from ~= to and RS.canTakeEvidence and not RS.canTakeEvidence(src, from) then
        if newDrop then RS.removeDropIfEmpty(to) end
        return false, 'Your grade is too low to take evidence'
    end

    local ok, reason = Inventory.Move(from, fromSlot, to, toSlot, data.count)
    if not ok then
        if newDrop then RS.removeDropIfEmpty(to) end
        if reason == 'too_heavy' then return false, 'Too heavy' end
        return false
    end
    RS.removeDropIfEmpty(from)
    return true, newDrop and RS.summary(to) or nil
end)

---------------------------------------------------------------- give
lib.callback.register('rs-inventory:give', function(src, target, slot, count)
    target, slot = tonumber(target), tonumber(slot)
    if not target or target == src or not slot or tooFast(src) then return false end
    local inv, tinv = Inventory.list[src], Inventory.list[target]
    if not inv or not tinv then return false, 'This player is not here' end
    local a, b = RS.coords(src), RS.coords(target)
    if not a or not b or #(a - b) > Config.Distance.give + 1.0 then return false, 'You are too far' end
    local item = inv.items[slot]
    if not item then return false end
    count = math.min(Utils.count(count) or item.count, item.count)
    local metadata = Utils.copy(item.metadata)
    if not Inventory.CanCarryItem(tinv, item.name, count, metadata) then return false, 'This player can not carry it' end
    local name = item.name
    if not Inventory.RemoveItem(inv, name, count, nil, slot) then return false end
    local added = Inventory.AddItem(tinv, name, count, metadata)
    if not added then
        Inventory.AddItem(inv, name, count, metadata, slot)
        return false, 'This player can not carry it'
    end
    return true
end)

-- Character names of players near me (for the give list)
lib.callback.register('rs-inventory:names', function(src, ids)
    local result = {}
    local me = RS.coords(src)
    for _, id in ipairs(type(ids) == 'table' and ids or {}) do
        id = tonumber(id)
        local coords = id and RS.coords(id)
        local inv = id and Inventory.list[id]
        if coords and me and inv and #(coords - me) <= 15.0 then
            result[#result + 1] = { id = id, name = inv.label }
        end
    end
    return result
end)

---------------------------------------------------------------- buy
lib.callback.register('rs-inventory:buy', function(src, shopSlot, toSlot, count)
    if tooFast(src) then return false end
    local shop = sideInv(src, 'right')
    if not shop or shop.type ~= 'shop' then return false end
    local ok, reason = RS.buy(src, shop, tonumber(shopSlot), tonumber(toSlot), count)
    return ok, reason
end)

---------------------------------------------------------------- use
local pendingUse = {}

local function callExport(path, ...)
    if type(path) ~= 'string' then return end
    local resource, fn = path:match('^([^%.]+)%.(.+)$')
    if not resource then return end
    local ok, result = pcall(function(...) return exports[resource][fn](nil, ...) end, ...)
    if not ok then
        print(('^1[rs-inventory] export %s failed: %s^0'):format(path, result))
        return
    end
    return result
end

lib.callback.register('rs-inventory:useItem', function(src, slot)
    local inv = Inventory.list[src]
    slot = tonumber(slot)
    local item = inv and slot and inv.items[slot]
    if not item then return false end
    local def = Items(item.name)
    if not def then return false end
    if def.weapon then return { weapon = true } end

    if def.degrade and tonumber(item.metadata.durability) and item.metadata.durability <= os.time() then
        return false, 'This item is spoiled'
    end

    local allowed = RS.triggerHook('usingItem', { source = src, inventoryId = inv.id, item = item, slot = slot })
    if allowed == false then return false end

    local client = def.client
    if def.server and def.server.export then
        if callExport(def.server.export, 'usingItem', item, RS.summary(inv), slot) == false then return false end
    end

    if def.consume == nil and not client and not (def.server and def.server.export) then
        -- Qbox usable item (exports.qbx_core:CreateUseableItem)
        local qbx = RS.qbx()
        local cb = qbx and qbx:CanUseItem(item.name)
        if cb then
            local ok, err = pcall(cb, src, item)
            if not ok then print(('^1[rs-inventory] usable item %s failed: %s^0'):format(item.name, err)) end
            return { handled = true }
        end
        return false, 'You can not use this'
    end

    local token = math.random(1, 2147483647)
    pendingUse[src] = { slot = slot, name = item.name, token = token, expires = os.time() + 120 }
    return { token = token }
end)

lib.callback.register('rs-inventory:useItemDone', function(src, token)
    local p = pendingUse[src]
    if not p or p.token ~= token or os.time() > p.expires then return false end
    pendingUse[src] = nil
    local inv = Inventory.list[src]
    local item = inv and inv.items[p.slot]
    if not item or item.name ~= p.name then return false end
    local def = Items(item.name)
    local consume = def.consume
    if consume == nil then consume = 1 end

    if consume >= 1 then
        Inventory.RemoveItem(inv, item.name, math.floor(consume), nil, p.slot)
    elseif consume > 0 then
        local metadata = Utils.copy(item.metadata)
        local durability = tonumber(metadata.durability)
        if not durability or durability > 100 then durability = 100 end
        durability = durability - consume * 100
        if durability <= 0 then
            Inventory.RemoveItem(inv, item.name, 1, nil, p.slot)
        else
            metadata.durability = Utils.round(durability, 1)
            Inventory.SetMetadata(inv, p.slot, metadata)
        end
    end

    if def.server and def.server.export then
        callExport(def.server.export, 'usedItem', item, RS.summary(inv), p.slot)
    end
    return true
end)

AddEventHandler('playerDropped', function()
    pendingUse[source] = nil
    lastAction[source] = nil
end)
