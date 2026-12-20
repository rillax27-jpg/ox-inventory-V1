-- Admin commands (same as ox_inventory)
lib.addCommand('giveitem', {
    help = 'Give an item to a player',
    restricted = Config.AdminGroup,
    params = {
        { name = 'target', type = 'playerId', help = 'Player id' },
        { name = 'item', type = 'string', help = 'Item name' },
        { name = 'count', type = 'number', help = 'Amount', optional = true },
        { name = 'type', type = 'string', help = 'Metadata type', optional = true },
    },
}, function(source, args)
    local item = Items(args.item)
    if not item then return RS.notify(source, ('Item "%s" does not exist'):format(args.item), 'error') end
    local ok, reason = Inventory.AddItem(args.target, item.name, args.count or 1, args.type and { type = args.type } or nil)
    if source > 0 then
        RS.notify(source, ok and ('Gave %dx %s'):format(args.count or 1, item.label) or ('Failed: %s'):format(reason), ok and 'success' or 'error')
    end
end)

lib.addCommand('removeitem', {
    help = 'Remove an item from a player',
    restricted = Config.AdminGroup,
    params = {
        { name = 'target', type = 'playerId', help = 'Player id' },
        { name = 'item', type = 'string', help = 'Item name' },
        { name = 'count', type = 'number', help = 'Amount', optional = true },
    },
}, function(source, args)
    local ok = Inventory.RemoveItem(args.target, args.item, args.count or 1, nil, nil, true)
    if source > 0 then RS.notify(source, ok and 'Removed' or 'The player does not have it', ok and 'success' or 'error') end
end)

lib.addCommand('clearinv', {
    help = 'Remove every item of a player',
    restricted = Config.AdminGroup,
    params = { { name = 'target', type = 'playerId', help = 'Player id' } },
}, function(source, args)
    Inventory.ClearInventory(args.target)
    if source > 0 then RS.notify(source, 'Inventory cleared', 'success') end
end)

lib.addCommand('viewinv', {
    help = 'Open the inventory of a player',
    restricted = Config.AdminGroup,
    params = { { name = 'target', type = 'playerId', help = 'Player id' } },
}, function(source, args)
    if source <= 0 then return end
    local payload, reason = RS.openFor(source, 'player', args.target, true)
    if payload then
        TriggerClientEvent('rs-inventory:client:forceOpen', source, payload)
    else
        RS.notify(source, reason or 'Can not open', 'error')
    end
end)

lib.addCommand('saveinv', {
    help = 'Save every inventory now',
    restricted = Config.AdminGroup,
}, function(source)
    for _, inv in pairs(Inventory.list) do
        if inv.type == 'player' then inv.changed = true end
    end
    Inventory.saveAll(false)
    if source > 0 then RS.notify(source, 'Inventories saved', 'success') end
end)
