-- Shops: data/shops.lua + RegisterShop from other scripts
RS.shops = {}

-- data = { name = label, inventory = { {name, price, count?, metadata?, currency?, license?, grade?} }, locations?, groups? }
function RS.registerShop(shopType, data)
    if type(shopType) ~= 'string' or type(data) ~= 'table' then return end
    local items = {}
    for _, entry in ipairs(data.inventory or data.items or {}) do
        local def = Items(entry.name)
        if def then
            items[#items + 1] = {
                name = def.name,
                price = tonumber(entry.price) or 0,
                count = tonumber(entry.count),
                metadata = entry.metadata,
                currency = entry.currency,
                license = entry.license,
                grade = entry.grade,
            }
        else
            print(('^3[rs-inventory] shop %s: item "%s" does not exist^0'):format(shopType, tostring(entry.name)))
        end
    end
    local locations = {}
    for i, loc in pairs(data.locations or {}) do
        local t = type(loc)
        if t == 'vector3' or t == 'vector4' or (t == 'table' and loc.x) then
            locations[i] = vector3(loc.x, loc.y, loc.z)
        end
    end
    RS.shops[shopType] = {
        type = shopType,
        label = data.name or data.label or shopType,
        items = items,
        locations = locations,
        groups = data.groups or data.jobs,
    }
end

for shopType, data in pairs(Data.Shops) do RS.registerShop(shopType, data) end

-- One shop inventory per shop and place (so stock is per place)
function RS.openShop(src, data)
    local shopType = type(data) == 'table' and data.type or data
    local id = type(data) == 'table' and tonumber(data.id) or nil
    local shop = RS.shops[shopType]
    if not shop then return nil, 'This shop does not exist' end
    if not RS.hasGroup(src, shop.groups) then return nil, 'You can not use this shop' end

    if next(shop.locations) then
        local coords = RS.coords(src)
        local near = false
        for i, loc in pairs(shop.locations) do
            if (not id or i == id) and coords and #(coords - loc) <= Config.Distance.shop + 3.0 then near = true end
        end
        if not near then return nil, 'You are too far' end
    end

    local key = ('shop:%s:%s'):format(shopType, id or 0)
    local inv = Inventory.list[key]
    if not inv then
        inv = {
            id = key,
            type = 'shop',
            label = shop.label,
            slots = #shop.items,
            maxWeight = 0,
            weight = 0,
            items = {},
            viewers = {},
            temporary = true,
            shopType = shopType,
        }
        for i, entry in ipairs(shop.items) do
            local def = Items(entry.name)
            local slot = Inventory.makeSlot(def, i, entry.count or 1, Utils.copy(entry.metadata) or {})
            slot.price = entry.price
            slot.currency = entry.currency or 'money'
            slot.stock = entry.count
            slot.license = entry.license
            slot.grade = entry.grade
            inv.items[i] = slot
        end
        Inventory.list[key] = inv
    end
    return inv
end

-- Buy `count` of shop slot into player slot
function RS.buy(src, shopInv, shopSlot, toSlot, count)
    local entry = shopInv.items[shopSlot]
    local inv = Inventory.list[src]
    if not entry or not inv then return false, 'Nothing to buy' end
    count = Utils.count(count) or 1
    if entry.stock then
        if entry.stock < 1 then return false, 'Out of stock' end
        count = math.min(count, entry.stock)
    end

    if entry.license then
        local player = RS.getPlayer(src)
        local licences = player and player.PlayerData.metadata.licences or {}
        if not licences[entry.license] then return false, ('You need a %s license'):format(entry.license) end
    end
    if entry.grade then
        -- your grade in one of the shop groups must be high enough
        local shop = RS.shops[shopInv.shopType]
        local needed = shop and shop.groups
        if type(needed) == 'string' then needed = { needed } end
        local groups, ok = RS.groups(src), false
        for k, v in pairs(needed or {}) do
            local name = type(k) == 'number' and v or k
            if groups[name] and groups[name] >= entry.grade then ok = true end
        end
        if not ok then return false, 'Your grade is too low' end
    end

    local price = entry.price * count
    local currency = entry.currency or 'money'
    local currencyDef = Items(currency)
    if price > 0 and (not currencyDef or Inventory.GetItemCount(inv, currency) < price) then
        return false, 'You do not have enough money'
    end

    local metadata = Utils.copy(entry.metadata)
    if not Inventory.CanCarryItem(inv, entry.name, count, metadata) then return false, 'You can not carry this' end

    local allowed = RS.triggerHook('buyItem', {
        source = src, shopType = shopInv.shopType, shopId = shopInv.id, toInventory = inv.id,
        toSlot = toSlot, itemName = entry.name, metadata = metadata, count = count, price = entry.price,
        totalPrice = price, currency = currency,
    })
    if allowed == false then return false, 'You can not buy this' end

    if price > 0 then Inventory.RemoveItem(inv, currency, price) end
    local ok = Inventory.AddItem(inv, entry.name, count, metadata, toSlot)
    if not ok then
        if price > 0 then Inventory.AddItem(inv, currency, price) end
        return false, 'You can not carry this'
    end

    if entry.stock then
        entry.stock = entry.stock - count
        entry.count = math.max(entry.stock, 0)
        Inventory.changed(shopInv, { shopSlot })
    end
    return true
end
