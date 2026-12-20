-- rs-inventory client: state, open / close, keys, UI messages
RS = {
    ready = false,
    items = {},          -- [slot] = item (player inventory)
    slots = Config.PlayerSlots,
    weight = 0,
    maxWeight = Config.PlayerWeight,
    isOpen = false,
    right = nil,         -- inventory on the right side
    counts = {},         -- [name] = total count (player)
    weaponSlot = nil,
    lastClose = 0,
    metaLabels = {},
}
local RESOURCE = GetCurrentResourceName()

local function toMap(list)
    local map = {}
    for _, item in pairs(list or {}) do map[item.slot] = item end
    return map
end

function RS.notify(text, kind)
    if text then lib.notify({ description = text, type = kind or 'inform' }) end
end

---------------------------------------------------------------- item counts (ox_target, npwd... listen to these)
local function recount(names)
    local counts = {}
    for _, item in pairs(RS.items) do counts[item.name] = (counts[item.name] or 0) + item.count end
    for name in pairs(names) do
        local old, new = RS.counts[name] or 0, counts[name] or 0
        if old ~= new then
            TriggerEvent('ox_inventory:itemCount', name, new)
            local def = Items(name)
            local client = def and def.client
            if client then
                if new > old and type(client.add) == 'function' then pcall(client.add, new) end
                if new < old and type(client.remove) == 'function' then pcall(client.remove, new) end
            end
        end
    end
    RS.counts = counts
end

function RS.count(name, metadata)
    local def = Items(name)
    if not def then return 0 end
    local total = 0
    for _, item in pairs(RS.items) do
        if item.name == def.name and Utils.matches(item.metadata, metadata) then total = total + item.count end
    end
    return total
end

---------------------------------------------------------------- data for the UI
local function nuiItems()
    local defs = {}
    for name, def in pairs(ItemList) do
        local buttons
        if type(def.buttons) == 'table' then
            buttons = {}
            for i, b in ipairs(def.buttons) do buttons[i] = { label = b.label, group = b.group } end
        end
        defs[name] = {
            label = def.label, description = def.description, weight = def.weight, stack = def.stack,
            type = def.type, image = def.image, ammoname = def.ammoname, usable = def.usable,
            close = def.close, buttons = buttons, degrade = def.degrade,
        }
    end
    return defs
end

local function playerData()
    if GetResourceState('qbx_core') ~= 'started' then return {} end
    local ok, pd = pcall(function() return exports.qbx_core:GetPlayerData() end)
    return ok and pd or {}
end

function RS.card()
    local pd = playerData()
    local ci, job, money = pd.charinfo or {}, pd.job or {}, pd.money or {}
    return {
        name = ('%s %s'):format(ci.firstname or '', ci.lastname or ''),
        job = job.label,
        grade = type(job.grade) == 'table' and job.grade.name or nil,
        cash = money.cash or RS.count('money'),
        bank = money.bank or 0,
        id = GetPlayerServerId(PlayerId()),
        avatar = RS.avatar,
    }
end

-- Photo of the character for the player card (GTA headshot, shown with nui-img)
local avatarTime, headshot = 0, nil
local function updateAvatar()
    if RS.avatar and GetGameTimer() - avatarTime < 60000 then return end
    avatarTime = GetGameTimer()
    CreateThread(function()
        local handle = RegisterPedheadshot(cache.ped)
        local timeout = GetGameTimer() + 4000
        while (not IsPedheadshotReady(handle) or not IsPedheadshotValid(handle)) and GetGameTimer() < timeout do
            Wait(50)
        end
        if not IsPedheadshotReady(handle) or not IsPedheadshotValid(handle) then
            UnregisterPedheadshot(handle)
            return
        end
        if headshot then UnregisterPedheadshot(headshot) end
        headshot = handle
        local txd = GetPedheadshotTxdString(handle)
        RS.avatar = ('https://nui-img/%s/%s'):format(txd, txd)
        SendNUIMessage({ action = 'avatar', avatar = RS.avatar })
    end)
end

AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() and headshot then UnregisterPedheadshot(headshot) end
end)

---------------------------------------------------------------- setup from the server
local function setup(data)
    if not data then return end
    local names = {}
    for _, item in pairs(RS.items) do names[item.name] = true end
    RS.items = toMap(data.items)
    for _, item in pairs(RS.items) do names[item.name] = true end
    RS.slots, RS.weight, RS.maxWeight = data.slots, data.weight, data.maxWeight
    RS.ready = true
    recount(names)
    SendNUIMessage({ action = 'setup', items = data.items, slots = data.slots, weight = data.weight, maxWeight = data.maxWeight })
end

RegisterNetEvent('rs-inventory:client:setup', setup)

CreateThread(function()
    -- resource restart while playing
    Wait(1000)
    if not RS.ready and LocalPlayer.state.isLoggedIn ~= false then
        setup(lib.callback.await('rs-inventory:getSetup', false))
    end
end)

RegisterNetEvent('rs-inventory:client:update', function(side, invId, payload)
    if side == 'player' then
        local names, changes = {}, {}
        for _, u in ipairs(payload.updates) do
            local old = RS.items[u.slot]
            if old then names[old.name] = true end
            RS.items[u.slot] = u.item or nil
            if u.item then names[u.item.name] = true end
            changes[u.slot] = u.item or false
        end
        RS.weight, RS.maxWeight, RS.slots = payload.weight, payload.maxWeight, payload.slots
        recount(names)
        TriggerEvent('ox_inventory:updateInventory', changes)
    elseif RS.right and RS.right.id == invId then
        for _, u in ipairs(payload.updates) do RS.right.items[u.slot] = u.item or nil end
        RS.right.weight = payload.weight
    else
        return
    end
    SendNUIMessage({ action = 'update', side = side, updates = payload.updates, weight = payload.weight, maxWeight = payload.maxWeight, slots = payload.slots })
end)

RegisterNetEvent('rs-inventory:client:notify', function(data)
    SendNUIMessage({ action = 'notify', item = data })
end)

-- qb scripts use this to show an item popup
RegisterNetEvent('inventory:client:ItemBox', function(itemData, kind, amount)
    if type(itemData) ~= 'table' or not itemData.name then return end
    local def = Items(itemData.name)
    SendNUIMessage({ action = 'notify', item = {
        name = def and def.name or itemData.name,
        label = def and def.label or itemData.label or itemData.name,
        count = tonumber(amount) or 1,
        action = (kind == 'remove' and 'remove') or 'add',
    } })
end)

---------------------------------------------------------------- open / close
local function canOpen()
    if not RS.ready or IsPauseMenuActive() then return false end
    local state = LocalPlayer.state
    if state.invBusy or state.isDead or state.isCuffed or state.handcuffed then return false end
    if IsPedDeadOrDying(cache.ped, true) or IsPedCuffed(cache.ped) then return false end
    return true
end

function RS.nearbyTrunk()
    local coords = GetEntityCoords(cache.ped)
    local vehicle = lib.getClosestVehicle(coords, 5.0, false)
    if not vehicle then return nil end
    local model = GetEntityModel(vehicle)
    local storage = Data.Vehicles.Storage and Data.Vehicles.Storage[model]
    if storage == 0 or storage == 1 then return nil end
    local boneName = storage == 3 and 'bonnet' or 'boot'
    local bone = GetEntityBoneIndexByName(vehicle, boneName)
    local pos
    if bone ~= -1 then
        pos = GetWorldPositionOfEntityBone(vehicle, bone)
    else
        local min, max = GetModelDimensions(model)
        pos = GetOffsetFromEntityInWorldCoords(vehicle, 0.0, storage == 3 and max.y or min.y, 0.0)
    end
    if #(coords - pos) > 2.2 then return nil end
    if GetVehicleDoorLockStatus(vehicle) >= 2 then return 'locked' end
    return vehicle, storage == 3 and 4 or 5
end

function RS.showInventory(payload)
    payload.right.items = payload.right.items or {}
    RS.right = payload.right
    RS.right.items = toMap(payload.right.items)
    RS.weaponSlot = payload.weaponSlot or RS.weaponSlot
    RS.isOpen = true
    LocalPlayer.state:set('invOpen', true, false)
    SetNuiFocus(true, true)
    SetNuiFocusKeepInput(true)
    if Config.ScreenBlur then TriggerScreenblurFadeIn(250) end
    updateAvatar()
    SendNUIMessage({
        action = 'open',
        left = payload.left,
        right = payload.right,
        card = RS.card(),
        weaponSlot = RS.weaponSlot,
    })
    CreateThread(function()
        while RS.isOpen do
            DisableAllControlActions(0)
            for _, key in ipairs(Config.EnableKeys) do EnableControlAction(0, key, true) end
            Wait(0)
        end
    end)
end

function RS.openInventory(invType, data)
    if RS.isOpen then
        if invType == nil then return RS.closeInventory() end
        RS.closeInventory()
    elseif invType == nil and GetGameTimer() - RS.lastClose < 300 then
        -- the same key press closed it (UI and key mapping both saw TAB)
        return
    end
    if not canOpen() then return end

    local trunk
    if invType == nil then
        if cache.vehicle then
            invType, data = 'glovebox', { netId = NetworkGetNetworkIdFromEntity(cache.vehicle), class = GetVehicleClass(cache.vehicle) }
        else
            local vehicle, door = RS.nearbyTrunk()
            if vehicle == 'locked' then
                RS.notify('The vehicle is locked', 'error')
            elseif vehicle then
                invType, data = 'trunk', { netId = NetworkGetNetworkIdFromEntity(vehicle), class = GetVehicleClass(vehicle) }
                trunk = { vehicle = vehicle, door = door }
            else
                local drop = RS.closestDrop and RS.closestDrop()
                if drop then invType, data = 'drop', drop end
            end
        end
    end

    local payload, reason = lib.callback.await('rs-inventory:open', false, invType, data)
    if not payload then
        RS.notify(reason, 'error')
        return
    end
    RS.showInventory(payload)
    if trunk then
        SetVehicleDoorOpen(trunk.vehicle, trunk.door, false, false)
        RS.trunk = trunk
    end
end

function RS.closeInventory(fromServer)
    if not RS.isOpen then return end
    RS.isOpen = false
    RS.lastClose = GetGameTimer()
    LocalPlayer.state:set('invOpen', false, false)
    SetNuiFocus(false, false)
    SetNuiFocusKeepInput(false)
    if Config.ScreenBlur then TriggerScreenblurFadeOut(250) end
    SendNUIMessage({ action = 'close' })
    if not fromServer then TriggerServerEvent('rs-inventory:close') end
    if RS.trunk then
        if DoesEntityExist(RS.trunk.vehicle) then SetVehicleDoorShut(RS.trunk.vehicle, RS.trunk.door, false) end
        RS.trunk = nil
    end
    RS.right = nil
end

RegisterNetEvent('rs-inventory:client:forceClose', function()
    RS.closeInventory(true)
end)

RegisterNetEvent('rs-inventory:client:forceOpen', function(payload)
    if RS.isOpen then RS.closeInventory(true) end
    RS.showInventory(payload)
end)

-- The right inventory is gone (drop picked up by someone): show the ground again
RegisterNetEvent('rs-inventory:client:closeRight', function(id)
    if not RS.isOpen or not RS.right or RS.right.id ~= id then return end
    RS.right = { id = 'newdrop', type = 'newdrop', label = 'Ground', slots = Config.DropSlots, weight = 0, maxWeight = Config.DropWeight, items = {} }
    SendNUIMessage({ action = 'right', right = { id = 'newdrop', type = 'newdrop', label = 'Ground', slots = Config.DropSlots, weight = 0, maxWeight = Config.DropWeight, items = {} } })
end)

-- Card values change while open
RegisterNetEvent('QBCore:Client:OnMoneyChange', function()
    if RS.isOpen then SendNUIMessage({ action = 'card', card = RS.card() }) end
end)

---------------------------------------------------------------- keys
lib.addKeybind({
    name = 'rsinventory',
    description = 'Open the inventory',
    defaultKey = Config.Keys.inventory,
    onPressed = function()
        if RS.isOpen then return RS.closeInventory() end
        RS.openInventory()
    end,
})

lib.addKeybind({
    name = 'rsinventory_hotbar',
    description = 'Show the hotbar',
    defaultKey = Config.Keys.hotbar,
    onPressed = function()
        if not RS.isOpen then SendNUIMessage({ action = 'hotbar' }) end
    end,
})

for i = 1, Config.HotbarSlots do
    lib.addKeybind({
        name = ('rsinventory_slot%d'):format(i),
        description = ('Use hotbar slot %d'):format(i),
        defaultKey = tostring(i),
        onPressed = function()
            if RS.isOpen or LocalPlayer.state.invHotkeys == false or IsNuiFocused() then return end
            SendNUIMessage({ action = 'hotbar', slot = i })
            RS.useSlot(i)
        end,
    })
end

-- GTA weapon keys 1-5 and weapon wheel are replaced by the hotbar
CreateThread(function()
    while true do
        DisableControlAction(0, 37, true)
        for c = 157, 165 do DisableControlAction(0, c, true) end
        Wait(0)
    end
end)

---------------------------------------------------------------- UI callbacks
RegisterNUICallback('ready', function(_, cb)
    cb({
        config = {
            brand = Config.Brand,
            accent = Config.Accent,
            hotbarSlots = Config.HotbarSlots,
            imagePath = Config.ImagePath or ('nui://%s/web/images/'):format(RESOURCE),
            givePlayerList = Config.GivePlayerList,
        },
        items = nuiItems(),
        metaLabels = RS.metaLabels,
    })
    if RS.ready then
        SendNUIMessage({ action = 'setup', items = (function()
            local list = {}
            for _, item in pairs(RS.items) do list[#list + 1] = item end
            return list
        end)(), slots = RS.slots, weight = RS.weight, maxWeight = RS.maxWeight })
    end
end)

RegisterNUICallback('close', function(_, cb)
    RS.closeInventory()
    cb(1)
end)

RegisterNUICallback('swap', function(data, cb)
    local ok, result = lib.callback.await('rs-inventory:swap', false, data)
    if ok and type(result) == 'table' then
        result.items = result.items or {}
        RS.right = Utils.copy(result)
        RS.right.items = toMap(result.items)
        cb({ ok = true, right = result })
        return
    end
    if not ok and type(result) == 'string' then RS.notify(result, 'error') end
    cb({ ok = ok == true })
end)

RegisterNUICallback('buy', function(data, cb)
    local ok, reason = lib.callback.await('rs-inventory:buy', false, data.shopSlot, data.toSlot, data.count)
    if not ok then RS.notify(reason, 'error') end
    cb({ ok = ok == true })
end)

RegisterNUICallback('use', function(data, cb)
    cb(1)
    local item = RS.items[tonumber(data.slot)]
    if item and RS.isOpen then
        local def = Items(item.name)
        if def and def.close ~= false then RS.closeInventory() end
    end
    RS.useSlot(tonumber(data.slot))
end)

local function nearbyPlayers()
    local ids, me = {}, GetEntityCoords(cache.ped)
    for _, pid in ipairs(GetActivePlayers()) do
        if pid ~= cache.playerId then
            local ped = GetPlayerPed(pid)
            if #(GetEntityCoords(ped) - me) <= Config.Distance.give then ids[#ids + 1] = GetPlayerServerId(pid) end
        end
    end
    return ids
end

RegisterNUICallback('give', function(data, cb)
    local ids = nearbyPlayers()
    if #ids == 0 then
        RS.notify('Nobody is near you', 'error')
        return cb({ players = {} })
    end
    if Config.GivePlayerList and #ids > 1 then
        return cb({ players = lib.callback.await('rs-inventory:names', false, ids) or {} })
    end
    local ok, reason = lib.callback.await('rs-inventory:give', false, ids[1], data.slot, data.count)
    if not ok then RS.notify(reason, 'error') end
    cb({ done = true })
end)

RegisterNUICallback('giveTo', function(data, cb)
    local ok, reason = lib.callback.await('rs-inventory:give', false, data.target, data.slot, data.count)
    if not ok then RS.notify(reason, 'error') end
    cb({ ok = ok == true })
end)

RegisterNUICallback('button', function(data, cb)
    cb(1)
    local item = RS.items[tonumber(data.slot)]
    local def = item and Items(item.name)
    local button = def and def.buttons and def.buttons[tonumber(data.index)]
    if button and type(button.action) == 'function' then
        local ok, err = pcall(button.action, item.slot)
        if not ok then print(('^1[rs-inventory] button failed: %s^0'):format(err)) end
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= RESOURCE then return end
    if RS.isOpen then
        SetNuiFocus(false, false)
        SetNuiFocusKeepInput(false)
        TriggerScreenblurFadeOut(0)
    end
    LocalPlayer.state:set('invOpen', false, false)
    if RESOURCE ~= 'ox_inventory' then TriggerEvent('onClientResourceStop', 'ox_inventory') end
end)
