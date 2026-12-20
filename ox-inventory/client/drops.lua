-- Items on the ground: a bag prop you can open with the inventory key
local drops = {}   -- [id] = { coords, model, point, object }

local function spawnProp(drop)
    if not Config.DropProps or drop.object then return end
    local model = drop.model or Config.DropModel
    if type(model) == 'string' then model = joaat(model) end
    if not IsModelInCdimage(model) then return end
    lib.requestModel(model, 5000)
    local object = CreateObject(model, drop.coords.x, drop.coords.y, drop.coords.z, false, false, false)
    PlaceObjectOnGroundProperly(object)
    FreezeEntityPosition(object, true)
    SetEntityCollision(object, false, true)
    SetModelAsNoLongerNeeded(model)
    drop.object = object
end

local function removeProp(drop)
    if drop.object and DoesEntityExist(drop.object) then DeleteEntity(drop.object) end
    drop.object = nil
end

local function addDrop(id, data)
    if drops[id] then return end
    local coords = vector3(data.coords.x, data.coords.y, data.coords.z)
    local drop = { coords = coords, model = data.model, instance = data.instance }
    drop.point = lib.points.new({
        coords = coords,
        distance = 40,
        onEnter = function() spawnProp(drop) end,
        onExit = function() removeProp(drop) end,
        nearby = function(self)
            if not Config.DropProps and self.currentDistance < 15 then
                DrawMarker(2, coords.x, coords.y, coords.z + 0.3, 0, 0, 0, 0, 180.0, 0, 0.2, 0.2, 0.15, 63, 210, 242, 160, false, true, 2, false, nil, nil, false)
            end
        end,
    })
    drops[id] = drop
end

RegisterNetEvent('rs-inventory:client:addDrop', addDrop)

RegisterNetEvent('rs-inventory:client:removeDrop', function(id)
    local drop = drops[id]
    if not drop then return end
    removeProp(drop)
    if drop.point then drop.point:remove() end
    drops[id] = nil
end)

-- Closest drop (for opening the inventory near it)
function RS.closestDrop()
    local coords = GetEntityCoords(cache.ped)
    local best, bestDist
    for id, drop in pairs(drops) do
        local d = #(coords - drop.coords)
        if d <= Config.Distance.drop and (not bestDist or d < bestDist) then best, bestDist = id, d end
    end
    return best
end

CreateThread(function()
    local list = lib.callback.await('rs-inventory:getDrops', false) or {}
    for id, data in pairs(list) do addDrop(id, data) end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for _, drop in pairs(drops) do removeProp(drop) end
end)
