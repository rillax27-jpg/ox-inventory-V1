Utils = {}

-- Deep copy of a table (functions are kept as they are).
function Utils.copy(value, seen)
    if type(value) ~= 'table' then return value end
    seen = seen or {}
    if seen[value] then return seen[value] end
    local out = {}
    seen[value] = out
    for k, v in pairs(value) do out[Utils.copy(k, seen)] = Utils.copy(v, seen) end
    return out
end

-- Same values everywhere (deep).
function Utils.equal(a, b)
    if a == b then return true end
    if type(a) ~= 'table' or type(b) ~= 'table' then return false end
    for k, v in pairs(a) do
        if not Utils.equal(v, b[k]) then return false end
    end
    for k in pairs(b) do
        if a[k] == nil then return false end
    end
    return true
end

-- Every key of `filter` has the same value in `metadata`.
function Utils.matches(metadata, filter)
    if filter == nil then return true end
    if type(filter) == 'string' then
        return type(metadata) == 'table' and metadata.type == filter
    end
    if type(filter) ~= 'table' then return true end
    metadata = metadata or {}
    for k, v in pairs(filter) do
        if not Utils.equal(metadata[k], v) then return false end
    end
    return true
end

-- Empty metadata is stored as {} and compared as {}.
function Utils.isEmpty(t)
    return type(t) ~= 'table' or next(t) == nil
end

-- Item names: lower case, but weapons are WEAPON_X (like ox_inventory).
function Utils.itemName(name)
    if type(name) ~= 'string' then return nil end
    name = name:lower()
    if name:sub(1, 7) == 'weapon_' then name = name:upper() end
    return name
end

function Utils.round(n, decimals)
    local m = 10 ^ (decimals or 0)
    return math.floor(n * m + 0.5) / m
end

-- 1234 grams -> "1.23kg", 190 -> "190g"
function Utils.weightText(grams)
    grams = grams or 0
    if grams >= 1000 then
        return ('%skg'):format(Utils.round(grams / 1000, 2))
    end
    return ('%dg'):format(math.floor(grams))
end

function Utils.trimPlate(plate)
    if type(plate) ~= 'string' then return plate end
    if Config.TrimPlate then return plate:match('^%s*(.-)%s*$') end
    return plate
end

-- Register an export under our name AND as exports.ox_inventory:name
-- (so every script made for ox_inventory works without changes).
local RESOURCE = GetCurrentResourceName()
function Utils.export(name, fn)
    exports(name, fn)
    if RESOURCE ~= 'ox_inventory' then
        AddEventHandler(('__cfx_export_ox_inventory_%s'):format(name), function(setCB)
            setCB(fn)
        end)
    end
end

-- Positive whole number or nil.
function Utils.count(value)
    value = tonumber(value)
    if not value or value ~= value or value == math.huge then return nil end
    value = math.floor(value)
    if value < 1 then return nil end
    return value
end
