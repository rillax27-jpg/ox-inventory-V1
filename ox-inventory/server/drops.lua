-- Drops: items on the ground
RS.drops = {}
local dropCount = 0

-- items: { {'water', 2}, {'burger', 1, {metadata}} } or { {name=, count=, metadata=} }
function RS.createDrop(prefix, items, coords, slots, maxWeight, instance, model)
    local t = type(coords)
    if t == 'vector4' or (t == 'table' and coords.x) then coords = vector3(coords.x, coords.y, coords.z) end
    if type(coords) ~= 'vector3' then return nil end
    dropCount = dropCount + 1
    local id = ('%s-%d'):format(prefix or 'drop', dropCount)
    local inv = Inventory.create({
        id = id,
        type = 'drop',
        label = 'Ground',
        slots = tonumber(slots) or Config.DropSlots,
        maxWeight = tonumber(maxWeight) or Config.DropWeight,
        items = {},
        coords = coords,
        temporary = true,
    })
    for _, entry in ipairs(items or {}) do
        local name = entry.name or entry[1]
        local count = entry.count or entry[2] or 1
        local metadata = entry.metadata or entry[3]
        Inventory.AddItem(inv, name, count, metadata)
    end
    RS.drops[id] = { coords = coords, model = model, instance = instance }
    TriggerClientEvent('rs-inventory:client:addDrop', -1, id, RS.drops[id])
    return id
end

function RS.removeDropIfEmpty(inv)
    if not inv or inv.type ~= 'drop' or next(inv.items) ~= nil then return end
    for viewer in pairs(inv.viewers) do
        TriggerClientEvent('rs-inventory:client:closeRight', viewer, inv.id)
        RS.open[viewer] = nil
    end
    Inventory.list[inv.id] = nil
    RS.drops[inv.id] = nil
    TriggerClientEvent('rs-inventory:client:removeDrop', -1, inv.id)
end

lib.callback.register('rs-inventory:getDrops', function()
    return RS.drops
end)
