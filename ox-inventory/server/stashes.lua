-- Stashes: data/stashes.lua + RegisterStash from other scripts
RS.stashes = {}

function RS.registerStash(name, label, slots, maxWeight, owner, groups, coords)
    if type(name) ~= 'string' or name == '' then return end
    local t = type(coords)
    if t == 'vector4' or (t == 'table' and coords.x) then coords = vector3(coords.x, coords.y, coords.z) end
    if type(coords) ~= 'vector3' then coords = nil end
    RS.stashes[name] = {
        name = name,
        label = label or name,
        slots = tonumber(slots) or 50,
        maxWeight = tonumber(maxWeight) or 100000,
        owner = owner,
        groups = groups,
        coords = coords,
    }
    -- already loaded: update size
    for _, inv in pairs(Inventory.list) do
        if inv.type == 'stash' and inv.stashName == name then
            inv.label = label or name
            inv.slots = tonumber(slots) or inv.slots
            inv.maxWeight = tonumber(maxWeight) or inv.maxWeight
        end
    end
end

for _, s in ipairs(Data.Stashes) do
    RS.registerStash(s.name, s.label, s.slots, s.weight, s.owner, s.groups, s.coords)
end

function RS.stashId(name, owner)
    if owner and owner ~= '' then return ('%s:%s'):format(name, owner) end
    return name
end

-- owner: citizenid or nil (shared stash)
function RS.loadStash(name, owner)
    local def = RS.stashes[name]
    if not def then return nil end
    if owner == true or owner == '' then owner = nil end
    local id = RS.stashId(name, owner)
    local inv = Inventory.list[id]
    if inv then return inv end
    inv = Inventory.create({
        id = id,
        type = 'stash',
        label = def.label,
        slots = def.slots,
        maxWeight = def.maxWeight,
        owner = owner,
        items = DB.loadStash(owner or '', name),
        groups = def.groups,
        coords = def.coords,
        stashName = name,
    })
    inv.changed = false
    return inv
end

-- For the player: checks groups, distance and owner. Returns inventory or nil, reason
function RS.openStash(src, data, force)
    local name, owner = data, nil
    if type(data) == 'table' then
        name = data.id or data.name
        owner = data.owner
    end
    if RS.prepareEvidence then RS.prepareEvidence(src, name) end
    local def = RS.stashes[name]
    if not def then return nil, 'This stash does not exist' end

    if not force then
        if not RS.hasGroup(src, def.groups) then return nil, 'You can not open this' end
        if def.coords then
            local coords = RS.coords(src)
            if not coords or #(coords - def.coords) > Config.Distance.stash + 2.0 then
                return nil, 'You are too far'
            end
        end
    end

    local inv = Inventory.list[src]
    if def.owner == true then
        -- personal stash: your own (a forced open may choose another owner)
        owner = (force and owner) or (inv and inv.owner)
    elseif type(def.owner) == 'string' then
        owner = def.owner
    else
        owner = force and owner or nil
    end
    return RS.loadStash(name, owner)
end
