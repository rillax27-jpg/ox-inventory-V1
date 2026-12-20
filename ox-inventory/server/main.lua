-- rs-inventory server: shared helpers
RS = RS or {}
RS.resource = GetCurrentResourceName()
RS.open = {}           -- [source] = id of the inventory open on the right side
RS.hooks = {}          -- [event] = { {id, cb, options, resource} }

local hookId = 0

function RS.qbx()
    return GetResourceState('qbx_core') == 'started' and exports.qbx_core or nil
end

function RS.getPlayer(src)
    local qbx = RS.qbx()
    return qbx and qbx:GetPlayer(src) or nil
end

function RS.notify(src, text, kind)
    if not src or not text then return end
    TriggerClientEvent('ox_lib:notify', src, { description = text, type = kind or 'inform' })
end

function RS.coords(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return nil end
    return GetEntityCoords(ped)
end

-- Groups of a player: { police = 3, ballas = 0 }
function RS.groups(src)
    local qbx = RS.qbx()
    if not qbx then return {} end
    local ok, groups = pcall(function() return qbx:GetGroups(src) end)
    return ok and groups or {}
end

-- needed: nil, 'police', { 'police', 'ems' } or { police = 2, ems = 0 }
function RS.hasGroup(src, needed)
    if not needed then return true end
    local groups = RS.groups(src)
    if type(needed) == 'string' then return groups[needed] ~= nil end
    if type(needed) ~= 'table' then return true end
    for k, v in pairs(needed) do
        if type(k) == 'number' then
            if groups[v] ~= nil then return true end
        elseif groups[k] ~= nil and groups[k] >= (tonumber(v) or 0) then
            return true
        end
    end
    return false
end

---------------------------------------------------------------- hooks (same as ox_inventory registerHook)
function RS.registerHook(event, cb, options)
    if type(event) ~= 'string' or not cb then return end
    hookId = hookId + 1
    RS.hooks[event] = RS.hooks[event] or {}
    table.insert(RS.hooks[event], { id = hookId, cb = cb, options = options or {}, resource = GetInvokingResource() })
    return hookId
end

function RS.removeHooks(id)
    local resource = GetInvokingResource()
    for _, list in pairs(RS.hooks) do
        for i = #list, 1, -1 do
            if (id and list[i].id == id) or (not id and list[i].resource == resource) then
                table.remove(list, i)
            end
        end
    end
end

local function passesFilter(hook, payload)
    local o = hook.options
    if o.itemFilter then
        local name = payload.item and payload.item.name or (payload.fromSlot and payload.fromSlot.name)
        if not name or not o.itemFilter[name] then return false end
    end
    if o.typeFilter then
        local t = payload.inventoryType or payload.fromType or payload.toType
        if not (o.typeFilter[payload.fromType or ''] or o.typeFilter[payload.toType or ''] or o.typeFilter[t or '']) then return false end
    end
    if o.inventoryFilter then
        local ids = { payload.inventoryId, payload.fromInventory, payload.toInventory }
        local found = false
        for _, pattern in ipairs(o.inventoryFilter) do
            for _, id in pairs(ids) do
                if id and tostring(id):match(pattern) then found = true end
            end
        end
        if not found then return false end
    end
    return true
end

-- Returns false if a hook said no, else the last value a hook returned (or true).
function RS.triggerHook(event, payload)
    local list = RS.hooks[event]
    if not list then return true end
    local result = true
    for _, hook in ipairs(list) do
        if passesFilter(hook, payload) then
            local ok, value = pcall(hook.cb, payload)
            if not ok then
                print(('^1[rs-inventory] hook %s from %s failed: %s^0'):format(event, hook.resource or '?', value))
            elseif value == false then
                return false
            elseif value ~= nil then
                result = value
            end
        end
    end
    return result
end

---------------------------------------------------------------- send things to clients
-- Inventory as a list (sparse tables do not travel well)
function RS.itemList(inv)
    local list = {}
    for _, item in pairs(inv.items) do list[#list + 1] = item end
    return list
end

function RS.summary(inv)
    if not inv then return nil end
    return {
        id = inv.id,
        type = inv.type,
        label = inv.label,
        slots = inv.slots,
        weight = inv.weight,
        maxWeight = inv.maxWeight,
        items = RS.itemList(inv),
        owner = inv.owner,
    }
end

AddEventHandler('onResourceStop', function(resource)
    if resource ~= RS.resource then return end
    -- other resources cached our functions as ox_inventory exports: make them ask again next time
    if RS.resource ~= 'ox_inventory' then
        TriggerEvent('onServerResourceStop', 'ox_inventory')
    end
end)
