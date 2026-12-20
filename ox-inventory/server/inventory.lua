-- The heart of rs-inventory: inventories, slots, weight, add / remove / search.
Inventory = {}
local Inventories = {}
Inventory.list = Inventories

---------------------------------------------------------------- weight
function Inventory.slotWeight(def, count, metadata)
    local unit = (type(metadata) == 'table' and tonumber(metadata.weight)) or def.weight or 0
    local weight = unit * count
    if def.weapon and type(metadata) == 'table' then
        if def.ammoname and tonumber(metadata.ammo) then
            local ammo = Items(def.ammoname)
            if ammo then weight = weight + ammo.weight * metadata.ammo end
        end
        if type(metadata.components) == 'table' then
            for _, name in pairs(metadata.components) do
                local component = Items(name)
                if component then weight = weight + component.weight end
            end
        end
    end
    return weight
end

function Inventory.makeSlot(def, slot, count, metadata)
    metadata = metadata or {}
    return {
        name = def.name,
        label = metadata.label or def.label,
        slot = slot,
        count = count,
        metadata = metadata,
        weight = Inventory.slotWeight(def, count, metadata),
        stack = def.stack,
        close = def.close,
        description = def.description,
    }
end

function Inventory.recalc(inv)
    local total = 0
    for _, item in pairs(inv.items) do total = total + item.weight end
    inv.weight = total
end

---------------------------------------------------------------- create / find / remove
-- data = { id, type, label, slots, maxWeight, items (from database), owner, groups, coords, dbId, player, temporary }
function Inventory.create(data)
    local inv = {
        id = data.id,
        type = data.type,
        label = data.label or tostring(data.id),
        slots = tonumber(data.slots) or 50,
        maxWeight = tonumber(data.maxWeight) or 100000,
        weight = 0,
        items = {},
        owner = data.owner,
        groups = data.groups,
        coords = data.coords,
        dbId = data.dbId,
        player = data.player,
        temporary = data.temporary,
        stashName = data.stashName,
        changed = false,
        viewers = {},
    }
    for _, entry in pairs(data.items or {}) do
        local def = type(entry) == 'table' and Items(entry.name)
        local slot = def and tonumber(entry.slot)
        local count = def and Utils.count(entry.count)
        if def and slot and slot >= 1 and slot <= inv.slots and count and not inv.items[slot] then
            local metadata = type(entry.metadata) == 'table' and entry.metadata or {}
            inv.items[slot] = Inventory.makeSlot(def, slot, count, metadata)
        elseif type(entry) == 'table' and entry.name and not def then
            print(('^3[rs-inventory] %s: item "%s" does not exist in data/items.lua (removed)^0'):format(inv.id, tostring(entry.name)))
        end
    end
    Inventory.recalc(inv)
    Inventories[inv.id] = inv
    return inv
end

-- Accepts a player source, an inventory id, a table with .id (+ .owner for stashes) or an inventory.
function Inventory.get(id)
    if id == nil then return nil end
    if type(id) == 'table' then
        if id.items and id.slots and Inventories[id.id] == id then return id end
        local key = id.id
        if key == nil then return nil end
        if id.owner and RS.stashes and RS.stashes[key] then
            return RS.loadStash(key, id.owner)
        end
        return Inventory.get(key)
    end
    local number = tonumber(id)
    if number and Inventories[number] then return Inventories[number] end
    if Inventories[id] then return Inventories[id] end
    -- registered stash that is not loaded yet (shared stash only)
    if type(id) == 'string' and RS.stashes and RS.stashes[id] and not RS.stashes[id].owner then
        return RS.loadStash(id)
    end
    return nil
end

function Inventory.save(inv, await)
    if not inv or not inv.changed or inv.temporary then return end
    inv.changed = false
    if inv.type == 'player' and inv.owner then
        DB.savePlayer(inv.owner, inv.items, await)
    elseif inv.type == 'stash' and inv.stashName then
        DB.saveStash(inv.owner, inv.stashName, inv.items, await)
    elseif (inv.type == 'trunk' or inv.type == 'glovebox') and inv.dbId then
        DB.saveVehicle(inv.dbId, inv.type, inv.items, await)
    end
end

function Inventory.remove(id, await)
    local inv = Inventories[id]
    if not inv then return end
    Inventory.save(inv, await)
    Inventories[id] = nil
end

function Inventory.saveAll(await)
    for _, inv in pairs(Inventories) do Inventory.save(inv, await) end
end

---------------------------------------------------------------- tell everyone who sees this inventory
-- Set by actions.lua / player.lua
Inventory.onChange = nil

function Inventory.changed(inv, slots)
    inv.changed = true
    if Inventory.onChange then Inventory.onChange(inv, slots) end
end

---------------------------------------------------------------- metadata for new items
local letters = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'
local function serial()
    local l = ''
    for _ = 1, 3 do
        local i = math.random(1, #letters)
        l = l .. letters:sub(i, i)
    end
    return ('%06d%s%06d'):format(math.random(0, 999999), l, math.random(0, 999999))
end
Inventory.serial = serial

function Inventory.prepareMetadata(inv, def, metadata)
    if type(metadata) == 'string' then metadata = { type = metadata } end
    metadata = type(metadata) == 'table' and Utils.copy(metadata) or {}
    if def.weapon then
        if not def.throwable then
            if metadata.durability == nil then metadata.durability = 100 end
            if def.ammoname and metadata.ammo == nil then metadata.ammo = 0 end
            if metadata.components == nil then metadata.components = {} end
            if metadata.serial == nil then metadata.serial = serial() end
            if metadata.registered == nil and inv.type == 'player' and inv.player then
                metadata.registered = inv.player.name
            end
        end
    elseif def.degrade and metadata.durability == nil then
        metadata.degrade = def.degrade
        metadata.durability = os.time() + def.degrade * 60
    end
    return metadata
end

---------------------------------------------------------------- where does an item go?
local function sameStack(item, name, metadata)
    return item.name == name and Utils.equal(item.metadata or {}, metadata or {})
end

-- Returns { slot, ... } (one slot for stackable items, `count` slots for unique items)
local function findSlots(inv, def, count, metadata, preferSlot)
    if def.stack then
        local target
        if preferSlot then
            local item = inv.items[preferSlot]
            if item == nil or sameStack(item, def.name, metadata) then target = preferSlot end
        end
        if not target then
            for s = 1, inv.slots do
                local item = inv.items[s]
                if item and sameStack(item, def.name, metadata) then target = s break end
            end
        end
        if not target then
            for s = 1, inv.slots do
                if not inv.items[s] then target = s break end
            end
        end
        return target and { target } or nil
    end

    local slots, used = {}, {}
    if preferSlot and not inv.items[preferSlot] then
        slots[1] = preferSlot
        used[preferSlot] = true
    end
    for s = 1, inv.slots do
        if #slots >= count then break end
        if not inv.items[s] and not used[s] then
            slots[#slots + 1] = s
            used[s] = true
        end
    end
    return #slots >= count and slots or nil
end

---------------------------------------------------------------- add
function Inventory.CanCarryItem(invId, name, count, metadata)
    local inv = Inventory.get(invId)
    local def = Items(name)
    count = Utils.count(count or 1)
    if not inv or not def or not count then return false end
    local meta = Inventory.prepareMetadata(inv, def, metadata)
    if not findSlots(inv, def, count, meta) then return false end
    return inv.weight + Inventory.slotWeight(def, count, meta) <= inv.maxWeight
end

function Inventory.CanCarryWeight(invId, weight)
    local inv = Inventory.get(invId)
    if not inv then return false end
    return inv.weight + (tonumber(weight) or 0) <= inv.maxWeight
end

-- Like ox_inventory: everything or nothing. Returns success, slot data / reason.
function Inventory.AddItem(invId, name, count, metadata, slot, cb)
    local function fail(reason)
        if cb then cb(false, reason) end
        return false, reason
    end
    local inv = Inventory.get(invId)
    if not inv then return fail('invalid_inventory') end
    local def = Items(name)
    if not def then return fail('invalid_item') end
    count = Utils.count(count or 1)
    if not count then return fail('invalid_count') end
    slot = tonumber(slot)
    if slot and (slot < 1 or slot > inv.slots or slot % 1 ~= 0) then slot = nil end

    local base = Inventory.prepareMetadata(inv, def, metadata)
    local created = RS.triggerHook('createItem', { inventoryId = inv.id, item = def, count = count, metadata = base })
    if type(created) == 'table' then base = created end

    local slots = findSlots(inv, def, count, base, slot)
    if not slots then return fail('inventory_full') end

    local metas, added = {}, 0
    for i in ipairs(slots) do
        local meta = (def.stack or i == 1) and base or Inventory.prepareMetadata(inv, def, metadata)
        metas[i] = meta
        added = added + Inventory.slotWeight(def, def.stack and count or 1, meta)
    end
    if inv.weight + added > inv.maxWeight then return fail('inventory_full') end

    for i, s in ipairs(slots) do
        local existing = inv.items[s]
        if existing then
            existing.count = existing.count + count
            existing.weight = Inventory.slotWeight(def, existing.count, existing.metadata)
        else
            inv.items[s] = Inventory.makeSlot(def, s, def.stack and count or 1, metas[i])
        end
    end
    Inventory.recalc(inv)
    Inventory.changed(inv, slots)
    if Inventory.onItemNotify then Inventory.onItemNotify(inv, def, count, 'add') end

    local result = inv.items[slots[1]]
    if cb then cb(true, result) end
    return true, result
end

---------------------------------------------------------------- remove
local function matchingSlots(inv, def, metadata, strict)
    local list = {}
    for s = 1, inv.slots do
        local item = inv.items[s]
        if item and item.name == def.name then
            local ok
            if strict and type(metadata) == 'table' then
                ok = Utils.equal(item.metadata or {}, metadata)
            else
                ok = Utils.matches(item.metadata, metadata)
            end
            if ok then list[#list + 1] = s end
        end
    end
    return list
end
Inventory.matchingSlots = matchingSlots

function Inventory.RemoveItem(invId, name, count, metadata, slot, ignoreTotal)
    local inv = Inventory.get(invId)
    if not inv then return false, 'invalid_inventory' end
    local def = Items(name)
    if not def then return false, 'invalid_item' end
    count = Utils.count(count or 1)
    if not count then return false, 'invalid_count' end

    local slots
    slot = tonumber(slot)
    if slot then
        local item = inv.items[slot]
        if not item or item.name ~= def.name or not Utils.matches(item.metadata, metadata) then
            return false, 'not_enough_items'
        end
        slots = { slot }
    else
        slots = matchingSlots(inv, def, metadata)
    end

    local total = 0
    for _, s in ipairs(slots) do total = total + inv.items[s].count end
    if total == 0 or (total < count and not ignoreTotal) then return false, 'not_enough_items' end

    local left, changed = count, {}
    for _, s in ipairs(slots) do
        if left <= 0 then break end
        local item = inv.items[s]
        local take = math.min(item.count, left)
        item.count = item.count - take
        left = left - take
        if item.count <= 0 then
            inv.items[s] = nil
        else
            item.weight = Inventory.slotWeight(def, item.count, item.metadata)
        end
        changed[#changed + 1] = s
    end
    Inventory.recalc(inv)
    Inventory.changed(inv, changed)
    if Inventory.onItemNotify then Inventory.onItemNotify(inv, def, count - left, 'remove') end
    return true
end

---------------------------------------------------------------- read
function Inventory.GetItemCount(invId, name, metadata, strict)
    local inv = Inventory.get(invId)
    if not inv then return 0 end
    if type(name) == 'table' then
        -- several items: the smallest count (so "count >= x" means you have all of them)
        local lowest
        for k, v in pairs(name) do
            local n = Inventory.GetItemCount(inv, type(k) == 'number' and v or k, metadata, strict)
            lowest = lowest and math.min(lowest, n) or n
        end
        return lowest or 0
    end
    local def = Items(name)
    if not def then return 0 end
    local total = 0
    for _, s in ipairs(matchingSlots(inv, def, metadata, strict)) do total = total + inv.items[s].count end
    return total
end

function Inventory.GetItem(invId, name, metadata, returnsCount)
    local inv = Inventory.get(invId)
    local def = Items(name)
    if not inv or not def then return returnsCount and 0 or nil end
    local count = Inventory.GetItemCount(inv, name, metadata)
    if returnsCount then return count end
    local item = {}
    for k, v in pairs(def) do
        if type(v) ~= 'function' then item[k] = v end
    end
    item.count = count
    return item
end

function Inventory.Search(invId, search, items, metadata)
    local inv = Inventory.get(invId)
    if not inv then return false end
    if search == 1 then search = 'slots' elseif search == 2 then search = 'count' end
    local function one(name)
        local def = Items(name)
        if search == 'count' then
            if not def then return 0 end
            local total = 0
            for _, s in ipairs(matchingSlots(inv, def, metadata)) do total = total + inv.items[s].count end
            return total
        end
        local list = {}
        if def then
            for _, s in ipairs(matchingSlots(inv, def, metadata)) do list[#list + 1] = inv.items[s] end
        end
        return list
    end
    if type(items) == 'table' then
        local result = {}
        for _, name in pairs(items) do result[name] = one(name) end
        return result
    end
    return one(items)
end

function Inventory.GetSlot(invId, slot)
    local inv = Inventory.get(invId)
    return inv and inv.items[tonumber(slot)] or nil
end

function Inventory.GetSlotsWithItem(invId, name, metadata, strict)
    local inv = Inventory.get(invId)
    local def = Items(name)
    if not inv or not def then return {} end
    local list = {}
    for _, s in ipairs(matchingSlots(inv, def, metadata, strict)) do list[#list + 1] = inv.items[s] end
    return list
end

function Inventory.GetSlotWithItem(invId, name, metadata, strict)
    return Inventory.GetSlotsWithItem(invId, name, metadata, strict)[1]
end

function Inventory.GetSlotIdsWithItem(invId, name, metadata, strict)
    local list = {}
    for _, item in ipairs(Inventory.GetSlotsWithItem(invId, name, metadata, strict)) do list[#list + 1] = item.slot end
    return list
end

function Inventory.GetSlotIdWithItem(invId, name, metadata, strict)
    return Inventory.GetSlotIdsWithItem(invId, name, metadata, strict)[1]
end

function Inventory.GetEmptySlot(invId)
    local inv = Inventory.get(invId)
    if not inv then return nil end
    for s = 1, inv.slots do
        if not inv.items[s] then return s end
    end
end

---------------------------------------------------------------- change
function Inventory.SetItem(invId, name, count, metadata)
    local inv = Inventory.get(invId)
    local def = Items(name)
    count = math.floor(tonumber(count) or 0)
    if not inv or not def or count < 0 then return false end
    local current = Inventory.GetItemCount(inv, name, metadata)
    if current == count then return true end
    if count > current then
        return Inventory.AddItem(inv, name, count - current, metadata)
    end
    return Inventory.RemoveItem(inv, name, current - count, metadata)
end

function Inventory.SetMetadata(invId, slot, metadata)
    local inv = Inventory.get(invId)
    slot = tonumber(slot)
    local item = inv and slot and inv.items[slot]
    if not item then return false end
    local def = Items(item.name)
    item.metadata = type(metadata) == 'table' and Utils.copy(metadata) or {}
    item.label = item.metadata.label or def.label
    item.weight = Inventory.slotWeight(def, item.count, item.metadata)
    Inventory.recalc(inv)
    Inventory.changed(inv, { slot })
    return true
end

function Inventory.ClearInventory(invId, keep)
    local inv = Inventory.get(invId)
    if not inv then return false end
    local keepSet = {}
    if type(keep) == 'string' then keepSet[keep] = true end
    if type(keep) == 'table' then
        for _, name in pairs(keep) do keepSet[name] = true end
    end
    local changed = {}
    for s, item in pairs(inv.items) do
        if not keepSet[item.name] then
            inv.items[s] = nil
            changed[#changed + 1] = s
        end
    end
    Inventory.recalc(inv)
    if #changed > 0 then Inventory.changed(inv, changed) end
    return true
end

function Inventory.SetMaxWeight(invId, weight)
    local inv = Inventory.get(invId)
    if not inv or not tonumber(weight) then return false end
    inv.maxWeight = tonumber(weight)
    Inventory.changed(inv, {})
    return true
end

function Inventory.SetSlotCount(invId, slots)
    local inv = Inventory.get(invId)
    if not inv or not tonumber(slots) then return false end
    inv.slots = math.floor(tonumber(slots))
    Inventory.changed(inv, {})
    return true
end

---------------------------------------------------------------- move inside / between inventories
-- Used by the UI. Returns true or false, reason.
function Inventory.Move(from, fromSlot, to, toSlot, count)
    local item = from.items[fromSlot]
    if not item then return false, 'no_item' end
    if toSlot < 1 or toSlot > to.slots then return false, 'bad_slot' end
    if from == to and fromSlot == toSlot then return false, 'same_slot' end
    count = math.min(Utils.count(count) or item.count, item.count)
    local def = Items(item.name)
    if not def then return false, 'invalid_item' end
    local same = from == to
    local target = to.items[toSlot]
    local action

    if target == nil then
        action = 'move'
        local weight = Inventory.slotWeight(def, count, item.metadata)
        if not same and to.weight + weight > to.maxWeight then return false, 'too_heavy' end
    elseif def.stack and sameStack(target, item.name, item.metadata) then
        action = 'stack'
        local weight = Inventory.slotWeight(def, count, item.metadata)
        if not same and to.weight + weight > to.maxWeight then return false, 'too_heavy' end
    else
        action = 'swap'
        if count ~= item.count then return false, 'swap_needs_all' end
        if not same then
            if to.weight - target.weight + item.weight > to.maxWeight then return false, 'too_heavy' end
            if from.weight - item.weight + target.weight > from.maxWeight then return false, 'too_heavy' end
        end
    end

    local allowed = RS.triggerHook('swapItems', {
        source = from.type == 'player' and from.id or (to.type == 'player' and to.id) or nil,
        action = action,
        fromInventory = from.id,
        toInventory = to.id,
        fromType = from.type,
        toType = to.type,
        fromSlot = item,
        toSlot = target or toSlot,
        count = count,
    })
    if allowed == false then return false, 'not_allowed' end

    if action == 'move' then
        if count == item.count then
            from.items[fromSlot] = nil
            item.slot = toSlot
            to.items[toSlot] = item
        else
            item.count = item.count - count
            item.weight = Inventory.slotWeight(def, item.count, item.metadata)
            to.items[toSlot] = Inventory.makeSlot(def, toSlot, count, Utils.copy(item.metadata))
        end
    elseif action == 'stack' then
        target.count = target.count + count
        target.weight = Inventory.slotWeight(def, target.count, target.metadata)
        item.count = item.count - count
        if item.count <= 0 then
            from.items[fromSlot] = nil
        else
            item.weight = Inventory.slotWeight(def, item.count, item.metadata)
        end
    else
        from.items[fromSlot] = target
        target.slot = fromSlot
        to.items[toSlot] = item
        item.slot = toSlot
    end

    Inventory.recalc(from)
    if same then
        Inventory.changed(from, { fromSlot, toSlot })
    else
        Inventory.recalc(to)
        Inventory.changed(from, { fromSlot })
        Inventory.changed(to, { toSlot })
    end
    return true, action
end
