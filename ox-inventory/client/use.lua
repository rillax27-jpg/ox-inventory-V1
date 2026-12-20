-- Using items: progress, animation, prop, status (hunger / thirst), then the server removes it.
local using = false

local function animData(anim)
    if type(anim) == 'string' then anim = Data.Animations.anim and Data.Animations.anim[anim] end
    if type(anim) ~= 'table' then return nil end
    return { dict = anim.dict, clip = anim.clip, flag = anim.flag or 49, scenario = anim.scenario }
end

local function propData(prop)
    if type(prop) == 'string' then prop = Data.Animations.prop and Data.Animations.prop[prop] end
    if type(prop) ~= 'table' or not prop.model then return nil end
    return { model = prop.model, pos = prop.pos, rot = prop.rot, bone = prop.bone }
end

-- Qbox: hunger / thirst / stress are statebags (values like 200000 mean +20)
function RS.setPlayerStatus(values)
    for name, value in pairs(values or {}) do
        value = tonumber(value) or 0
        if value > 100 or value < -100 then value = value * 0.0001 end
        local current = tonumber(LocalPlayer.state[name]) or 0
        LocalPlayer.state:set(name, math.max(0, math.min(100, current + value)), true)
    end
end

-- Standard use (also the export useItem(data, cb) for item exports)
function RS.useItem(data, cb)
    if using then return end
    local slot = type(data) == 'table' and (data.slot or (data.metadata and data.slot)) or tonumber(data)
    local item = slot and RS.items[slot]
    if not item then return end
    local def = Items(item.name)
    if not def then return end

    local result, reason = lib.callback.await('rs-inventory:useItem', false, slot)
    if not result then return RS.notify(reason, 'error') end
    if result.handled then return end

    local client = def.client or {}
    using = true
    local ok = true
    if client.usetime then
        ok = lib.progressCircle({
            duration = client.usetime,
            label = client.label or ('Using %s'):format(def.label),
            position = 'bottom',
            useWhileDead = false,
            allowRagdoll = false,
            allowCuffed = false,
            canCancel = client.cancel ~= false,
            disable = client.disable or { move = false, car = false, combat = true },
            anim = animData(client.anim),
            prop = propData(client.prop),
        })
    end
    if ok then
        local done = lib.callback.await('rs-inventory:useItemDone', false, result.token)
        if done then
            if client.status then RS.setPlayerStatus(client.status) end
            if client.notification then RS.notify(client.notification, 'success') end
            if cb then pcall(cb, item) end
        end
    end
    using = false
end

-- Hotbar keys, ALT + click, drag to USE, context menu
function RS.useSlot(slot)
    if using or LocalPlayer.state.invBusy then return end
    local item = RS.items[slot]
    if not item then return end
    local def = Items(item.name)
    if not def then return end

    if def.weapon then return RS.useWeapon(item) end

    if def.client and def.client.export then
        local resource, fn = def.client.export:match('^([^%.]+)%.(.+)$')
        if resource then
            local data = {}
            for k, v in pairs(def) do data[k] = v end
            data.slot, data.metadata, data.count = item.slot, item.metadata, item.count
            local ok, err = pcall(function() return exports[resource][fn](nil, data, item) end)
            if not ok then print(('^1[rs-inventory] item export %s failed: %s^0'):format(def.client.export, err)) end
            return
        end
    end

    RS.useItem(item)
end
