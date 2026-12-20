-- Shops and stashes from data/shops.lua and data/stashes.lua: blips, ox_target zones or press E
local useTarget = Config.UseTarget and GetResourceState('ox_target') ~= 'missing'

local function myGroups()
    if GetResourceState('qbx_core') ~= 'started' then return {} end
    local ok, groups = pcall(function() return exports.qbx_core:GetGroups() end)
    if ok and type(groups) == 'table' then return groups end
    local pd = exports.qbx_core:GetPlayerData() or {}
    local g = {}
    if pd.job then g[pd.job.name] = pd.job.grade and pd.job.grade.level or 0 end
    if pd.gang then g[pd.gang.name] = pd.gang.grade and pd.gang.grade.level or 0 end
    return g
end

local function hasGroup(needed)
    if not needed then return true end
    local groups = myGroups()
    if type(needed) == 'string' then return groups[needed] ~= nil end
    for k, v in pairs(needed) do
        if type(k) == 'number' then
            if groups[v] ~= nil then return true end
        elseif groups[k] ~= nil and groups[k] >= (tonumber(v) or 0) then
            return true
        end
    end
    return false
end

local zones, points, blips = {}, {}, {}

local function addPlace(coords, target, label, icon, groups, open)
    if useTarget and target and target.loc then
        local height = (target.maxZ and target.minZ) and (target.maxZ - target.minZ) or 2.0
        zones[#zones + 1] = exports.ox_target:addBoxZone({
            coords = target.loc,
            size = vec3(target.width or 1.0, target.length or 1.0, height),
            rotation = target.heading or 0.0,
            debug = false,
            options = { {
                name = 'rsinv_' .. #zones,
                icon = icon,
                label = target.label or label,
                distance = target.distance or 2.0,
                canInteract = function() return hasGroup(groups) end,
                onSelect = open,
            } },
        })
    elseif coords then
        points[#points + 1] = lib.points.new({
            coords = coords,
            distance = 1.6,
            onEnter = function()
                if hasGroup(groups) then lib.showTextUI(('[E] %s'):format(label)) end
            end,
            onExit = function() lib.hideTextUI() end,
            nearby = function()
                if IsControlJustReleased(0, 38) and hasGroup(groups) then
                    lib.hideTextUI()
                    open()
                end
            end,
        })
    end
end

CreateThread(function()
    for shopType, shop in pairs(Data.Shops) do
        local label = shop.name or shopType
        for i, loc in pairs(shop.locations or {}) do
            local target = shop.targets and shop.targets[i]
            addPlace(loc, target, label, 'fas fa-shopping-basket', shop.groups, function()
                RS.openInventory('shop', { type = shopType, id = i })
            end)
            if shop.blip then
                local blip = AddBlipForCoord(loc.x, loc.y, loc.z)
                SetBlipSprite(blip, shop.blip.id or 52)
                SetBlipColour(blip, shop.blip.colour or 0)
                SetBlipScale(blip, shop.blip.scale or 0.8)
                SetBlipAsShortRange(blip, true)
                BeginTextCommandSetBlipName('STRING')
                AddTextComponentSubstringPlayerName(label)
                EndTextCommandSetBlipName(blip)
                blips[#blips + 1] = blip
            end
        end
    end

    for _, stash in ipairs(Data.Stashes) do
        addPlace(stash.coords, stash.target, stash.label or stash.name, 'fas fa-warehouse', stash.groups, function()
            RS.openInventory('stash', stash.name)
        end)
    end

    -- Police evidence lockers: choose a locker number
    local police = {}
    for _, job in ipairs(Config.Police) do police[job] = 0 end
    for _, evidence in ipairs(Data.Evidence) do
        addPlace(evidence.coords, evidence.target, 'Open evidence locker', 'fas fa-box-archive', police, function()
            local input = lib.inputDialog('Evidence locker', {
                { type = 'number', label = 'Locker number', min = 1, max = 99999, required = true },
            })
            local number = input and tonumber(input[1])
            if number then RS.openInventory('stash', ('evidence-%d'):format(math.floor(number))) end
        end)
    end

    -- Licenses you can buy (weapon license at Ammu-Nation)
    for i, license in ipairs(Data.Licenses) do
        local label = ('Buy %s license ($%s)'):format(license.name, license.price or 0)
        addPlace(license.coords, license.target, label, 'fas fa-id-card', nil, function()
            local ok, message = lib.callback.await('rs-inventory:buyLicense', false, i)
            RS.notify(message, ok and 'success' or 'error')
        end)
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for _, blip in ipairs(blips) do RemoveBlip(blip) end
    for _, point in ipairs(points) do point:remove() end
    if useTarget then
        for _, id in ipairs(zones) do pcall(function() exports.ox_target:removeZone(id) end) end
    end
end)
