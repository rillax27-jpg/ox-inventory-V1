-- Loads the data files (same format as ox_inventory/data, so you can copy yours).
local RESOURCE = GetCurrentResourceName()

local police = {}
for _, job in ipairs(Config.Police) do police[job] = 0 end

local function loadData(file)
    local chunk = LoadResourceFile(RESOURCE, ('data/%s.lua'):format(file))
    if not chunk then return nil end
    local env = setmetatable({ shared = { police = police } }, { __index = _ENV })
    local fn, err = load(chunk, ('@@%s/data/%s.lua'):format(RESOURCE, file), 't', env)
    if not fn then
        print(('^1[rs-inventory] data/%s.lua has an error: %s^0'):format(file, err))
        return nil
    end
    local ok, result = pcall(fn)
    if not ok then
        print(('^1[rs-inventory] data/%s.lua has an error: %s^0'):format(file, result))
        return nil
    end
    return result
end

ItemList = {}

local function register(name, data, kind)
    if type(name) ~= 'string' or type(data) ~= 'table' then return end
    local key = Utils.itemName(name)
    data.name = key
    data.label = data.label or key
    data.weight = tonumber(data.weight) or 0
    data.close = data.close ~= false
    data.client = data.client or nil
    data.server = data.server or nil

    if kind == 'weapon' then
        data.weapon = true
        data.type = 'weapon'
        data.hash = joaat(key)
        data.stack = data.throwable == true
    elseif kind == 'ammo' then
        data.ammo = true
        data.type = 'ammo'
        data.stack = data.stack ~= false
    elseif kind == 'component' then
        data.component = true
        data.type = 'component'
        data.stack = data.stack ~= false
    else
        data.type = 'item'
        data.stack = data.stack ~= false
    end

    local client, server = data.client or {}, data.server or {}
    data.usable = kind == 'weapon'
        or data.consume ~= nil
        or client.status ~= nil or client.usetime ~= nil or client.export ~= nil
        or server.export ~= nil
    data.image = client.image or (key .. '.png')

    ItemList[key] = data
end

for name, data in pairs(loadData('items') or {}) do register(name, data, 'item') end

local weapons = loadData('weapons') or {}
for name, data in pairs(weapons.Weapons or {}) do register(name, data, 'weapon') end
for name, data in pairs(weapons.Ammo or {}) do register(name, data, 'ammo') end
for name, data in pairs(weapons.Components or {}) do register(name, data, 'component') end

-- Items(name) -> item data, Items() -> every item (same as ox_inventory)
function Items(name)
    if name == nil then return ItemList end
    return ItemList[Utils.itemName(name)]
end

Data = {
    Shops = loadData('shops') or {},
    Stashes = loadData('stashes') or {},
    Vehicles = loadData('vehicles') or {},
    Animations = loadData('animations') or { anim = {}, prop = {} },
    Licenses = loadData('licenses') or {},
    Evidence = loadData('evidence') or {},
}

local count = 0
for _ in pairs(ItemList) do count = count + 1 end
print(('[rs-inventory] %d items loaded'):format(count))
