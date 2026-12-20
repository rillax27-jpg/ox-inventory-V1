-- Police evidence lockers and licenses (data/evidence.lua, data/licenses.lua)

---------------------------------------------------------------- evidence
local policeGroups = {}
for _, job in ipairs(Config.Police) do policeGroups[job] = 0 end
local evidenceGrade = GetConvarInt('inventory:evidencegrade', 2)

function RS.isPolice(src)
    return RS.hasGroup(src, policeGroups)
end

-- 'evidence-12' stashes are made the first time a police officer opens them
function RS.prepareEvidence(src, name)
    if type(name) ~= 'string' then return end
    local number = name:match('^evidence%-(%d+)$')
    if not number or RS.stashes[name] then return end
    if not RS.isPolice(src) then return end
    RS.registerStash(name, ('Evidence locker %s'):format(number), 100, 1000000, nil, policeGroups, nil)
end

-- Taking items out of evidence needs a high enough police grade
function RS.canTakeEvidence(src, inv)
    if inv.type ~= 'stash' or not inv.stashName or not inv.stashName:match('^evidence%-') then return true end
    local groups = RS.groups(src)
    for job in pairs(policeGroups) do
        if groups[job] and groups[job] >= evidenceGrade then return true end
    end
    return false
end

---------------------------------------------------------------- licenses
lib.callback.register('rs-inventory:buyLicense', function(src, index)
    local license = Data.Licenses[tonumber(index) or 0]
    if not license then return false end
    local coords = RS.coords(src)
    local at = license.coords
    if not coords or not at or #(coords - vector3(at.x, at.y, at.z)) > 6.0 then return false, 'You are too far' end

    local player = RS.getPlayer(src)
    local inv = Inventory.list[src]
    if not player or not inv then return false end
    local licences = player.PlayerData.metadata.licences or {}
    if licences[license.name] then return false, 'You already have this license' end
    local price = tonumber(license.price) or 0
    if Inventory.GetItemCount(inv, 'money') < price then return false, 'You do not have enough money' end

    if price > 0 then Inventory.RemoveItem(inv, 'money', price) end
    licences[license.name] = true
    player.Functions.SetMetaData('licences', licences)
    return true, ('You bought a %s license'):format(license.name)
end)
