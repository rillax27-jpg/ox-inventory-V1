-- Trunks and gloveboxes. Owned vehicles are saved in player_vehicles.
local function vehicleId(entity, plate)
    local id = Entity(entity).state.vehicleid
    if id then return id end
    if GetResourceState('qbx_vehicles') == 'started' then
        local ok, result = pcall(function() return exports.qbx_vehicles:GetVehicleIdByPlate(plate) end)
        if ok and result then return result end
    end
    return nil
end

-- kind = 'trunk' | 'glovebox', class = vehicle class (from the client)
function RS.openVehicle(src, kind, netId, class)
    if kind ~= 'trunk' and kind ~= 'glovebox' then return nil, 'bad_type' end
    netId = tonumber(netId)
    local entity = netId and NetworkGetEntityFromNetworkId(netId)
    if not entity or entity == 0 or not DoesEntityExist(entity) or GetEntityType(entity) ~= 2 then
        return nil, 'This vehicle is gone'
    end

    local ped = GetPlayerPed(src)
    if kind == 'glovebox' then
        if GetVehiclePedIsIn(ped, false) ~= entity then return nil, 'You must be in the vehicle' end
    else
        if #(GetEntityCoords(ped) - GetEntityCoords(entity)) > Config.Distance.vehicle + 3.0 then
            return nil, 'You are too far'
        end
        if GetVehicleDoorLockStatus(entity) >= 2 then return nil, 'The vehicle is locked' end
    end

    local model = GetEntityModel(entity)
    local storage = Data.Vehicles.Storage and Data.Vehicles.Storage[model]
    if storage == 0 or (storage == 1 and kind == 'trunk') or (storage == 2 and kind == 'glovebox') then
        return nil, 'This vehicle has no storage here'
    end

    local sizes = Data.Vehicles[kind] or {}
    local size = (sizes.models and sizes.models[model]) or sizes[tonumber(class) or -1]
    if not size then return nil, 'This vehicle has no storage here' end

    local plate = Utils.trimPlate(GetVehicleNumberPlateText(entity))
    local id = (kind == 'trunk' and 'trunk' or 'glove') .. plate
    local inv = Inventory.list[id]
    if not inv then
        local dbId = vehicleId(entity, plate)
        inv = Inventory.create({
            id = id,
            type = kind,
            label = plate,
            slots = size[1],
            maxWeight = size[2],
            items = dbId and DB.loadVehicle(dbId, kind) or {},
            dbId = dbId,
            temporary = not dbId,
        })
        inv.changed = false
    end
    inv.netId = netId
    inv.entity = entity
    return inv
end

-- Vehicle deleted: forget its temporary inventories
AddEventHandler('entityRemoved', function(entity)
    if GetEntityType(entity) ~= 2 then return end
    for id, inv in pairs(Inventory.list) do
        if inv.entity == entity and (inv.type == 'trunk' or inv.type == 'glovebox') then
            Inventory.save(inv)
            if next(inv.viewers) == nil then Inventory.list[id] = nil end
        end
    end
end)
