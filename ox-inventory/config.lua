Config = {}

local function convarBool(name, default)
    local value = GetConvar(name, default and 'true' or 'false')
    return value == 'true' or value == '1'
end

local function convarJson(name, default)
    local ok, value = pcall(json.decode, GetConvar(name, default))
    return ok and value or json.decode(default)
end

---------------------------------------------------------------- look
-- Text on the top right and in the player card
Config.Brand = 'RELLAX DEVELOPMENT'

-- Main color of the inventory (any CSS color)
Config.Accent = '#3fd2f2'

-- Blur the game behind the inventory
Config.ScreenBlur = convarBool('inventory:screenblur', true)

-- Show "+1 Water" / "-1 Water" when items are added or removed
Config.ItemNotify = convarBool('inventory:itemnotify', true)

-- Where item pictures are. Leave nil to use the images folder of this resource.
Config.ImagePath = nil

---------------------------------------------------------------- player inventory
-- (same convars as ox_inventory, so your ox.cfg still works)
Config.PlayerSlots = GetConvarInt('inventory:slots', 50)
Config.PlayerWeight = GetConvarInt('inventory:weight', 85000) -- grams

-- Slots 1 to 5 are the hotbar (keys 1 - 5)
Config.HotbarSlots = 5

-- Items that are the same as a framework account (money = cash)
Config.Accounts = convarJson('inventory:accounts', '["money"]')

-- Jobs that count as police (shared.police in data files)
Config.Police = convarJson('inventory:police', '["police"]')

---------------------------------------------------------------- keys
local keys = convarJson('inventory:keys', '["TAB", "K", "F1"]')
Config.Keys = {
    inventory = keys[1] or 'TAB',
    hotbar = keys[3] or 'F1',
}

-- Keys that still work while the inventory is open (249 = push to talk)
Config.EnableKeys = convarJson('inventory:enablekeys', '[249]')

---------------------------------------------------------------- giving
-- true = choose a player from a list, false = give to the closest player
Config.GivePlayerList = convarBool('inventory:giveplayerlist', true)

---------------------------------------------------------------- drops (items on the ground)
Config.DropProps = convarBool('inventory:dropprops', true)
Config.DropModel = GetConvar('inventory:dropmodel', 'prop_med_bag_01b')
Config.DropSlots = 30
Config.DropWeight = 500000

---------------------------------------------------------------- distances (meters)
Config.Distance = {
    drop = 2.5,
    stash = 3.0,
    vehicle = 4.0,
    player = 3.0,
    shop = 4.0,
    give = 3.0,
}

---------------------------------------------------------------- shops & stashes from data/*.lua
-- true = ox_target, false = press E near the place
Config.UseTarget = convarBool('inventory:target', true)

---------------------------------------------------------------- server
-- Save changed inventories every X minutes (they also save when a player leaves)
Config.SaveInterval = 5

-- Trim spaces from vehicle plates
Config.TrimPlate = convarBool('inventory:trimplate', true)

-- Database tables. 'ox_inventory' keeps the stashes you had with ox_inventory.
Config.StashTable = 'ox_inventory'

-- Who can use /giveitem, /removeitem, /clearinv, /viewinv
Config.AdminGroup = 'group.admin'
