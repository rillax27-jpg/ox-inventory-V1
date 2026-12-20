-- Qbox: load / save player inventories, keep cash = money item.
local function charName(pd)
    local c = pd.charinfo or {}
    return ('%s %s'):format(c.firstname or '', c.lastname or ''):gsub('^%s+', ''):gsub('%s+$', '')
end

local function accountKey(account)
    return account == 'money' and 'cash' or account
end

-- Change the money item without telling Qbox (Qbox already has this amount).
local syncing = {}

function RS.setupPlayer(pd)
    local src = pd and pd.source
    if not src or not pd.citizenid then return end

    local old = Inventory.list[src]
    if old then
        if old.owner == pd.citizenid then return end
        RS.unloadPlayer(src)
    end

    local name = charName(pd)
    local inv = Inventory.create({
        id = src,
        type = 'player',
        label = name,
        slots = Config.PlayerSlots,
        maxWeight = Config.PlayerWeight,
        owner = pd.citizenid,
        items = DB.loadPlayer(pd.citizenid),
        player = { source = src, citizenid = pd.citizenid, name = name },
    })
    inv.changed = false

    syncing[src] = true
    for _, account in ipairs(Config.Accounts) do
        local amount = pd.money and pd.money[accountKey(account)]
        if amount and Items(account) then Inventory.SetItem(inv, account, amount) end
    end
    syncing[src] = nil

    TriggerClientEvent('rs-inventory:client:setup', src, {
        items = RS.itemList(inv),
        slots = inv.slots,
        weight = inv.weight,
        maxWeight = inv.maxWeight,
    })
    TriggerEvent('ox_inventory:playerLoaded', src)
end

function RS.unloadPlayer(src)
    local inv = Inventory.list[src]
    if not inv or inv.type ~= 'player' then return end
    RS.closeFor(src)
    inv.changed = true
    Inventory.remove(src)
    RS.currentWeapon[src] = nil
end

-- After any change to a player inventory: cash, PlayerData.items
local pendingItems = {}

function RS.syncPlayer(inv)
    local src = inv.id
    if syncing[src] then return end
    local player = RS.getPlayer(src)
    if not player then return end

    for _, account in ipairs(Config.Accounts) do
        if Items(account) then
            local key = accountKey(account)
            local amount = Inventory.GetItemCount(inv, account)
            local ok, current = pcall(player.Functions.GetMoney, key)
            if ok and current ~= nil and current ~= amount then
                player.Functions.SetMoney(key, amount, ('Sync %s with inventory'):format(key))
            end
        end
    end

    -- PlayerData.items for old scripts (not every change, max 2 per second)
    if not pendingItems[src] then
        pendingItems[src] = true
        SetTimeout(500, function()
            pendingItems[src] = nil
            local current = Inventory.list[src]
            local p = RS.getPlayer(src)
            if current and p then
                pcall(p.Functions.SetPlayerData, 'items', RS.itemList(current))
            end
        end)
    end
end

---------------------------------------------------------------- Qbox events
AddStateBagChangeHandler('loadInventory', nil, function(bagName, _, value)
    if not value then return end
    local src = GetPlayerFromStateBagName(bagName)
    if not src or src == 0 then return end
    CreateThread(function()
        local player = RS.getPlayer(src)
        if player then RS.setupPlayer(player.PlayerData) end
    end)
end)

AddEventHandler('qbx_core:server:playerLoggedOut', function(src)
    RS.unloadPlayer(src)
end)

AddEventHandler('playerDropped', function()
    RS.unloadPlayer(source)
end)

-- Players already in the server when this resource starts
CreateThread(function()
    local tries = 0
    while not RS.qbx() and tries < 100 do
        Wait(100)
        tries = tries + 1
    end
    local qbx = RS.qbx()
    if not qbx then
        print('^1[rs-inventory] qbx_core is not started: players will not get an inventory^0')
        return
    end
    Wait(500)
    for _, pd in ipairs(qbx:GetPlayersData() or {}) do RS.setupPlayer(pd) end
end)

-- The client asks when it starts (resource restart)
lib.callback.register('rs-inventory:getSetup', function(src)
    local inv = Inventory.list[src]
    if not inv then
        local player = RS.getPlayer(src)
        if player then RS.setupPlayer(player.PlayerData) end
        inv = Inventory.list[src]
    end
    if not inv then return nil end
    return { items = RS.itemList(inv), slots = inv.slots, weight = inv.weight, maxWeight = inv.maxWeight }
end)

---------------------------------------------------------------- save
CreateThread(function()
    while true do
        Wait(Config.SaveInterval * 60000)
        Inventory.saveAll(false)
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= RS.resource then return end
    for _, inv in pairs(Inventory.list) do
        if inv.type == 'player' then inv.changed = true end
    end
    Inventory.saveAll(true)
end)

AddEventHandler('txAdmin:events:serverShuttingDown', function()
    Inventory.saveAll(true)
end)
