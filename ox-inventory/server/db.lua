-- Database: same tables as ox_inventory, so switching keeps every item.
DB = {}

local STASH = Config.StashTable

local function decode(raw)
    if type(raw) ~= 'string' or raw == '' then return {} end
    local ok, data = pcall(json.decode, raw)
    if not ok or type(data) ~= 'table' then return {} end
    return data
end

-- { {name, count, slot, metadata}, ... } (empty metadata not saved)
function DB.encode(items)
    local list = {}
    for _, item in pairs(items) do
        list[#list + 1] = {
            name = item.name,
            count = item.count,
            slot = item.slot,
            metadata = not Utils.isEmpty(item.metadata) and item.metadata or nil,
        }
    end
    table.sort(list, function(a, b) return a.slot < b.slot end)
    return json.encode(list)
end

CreateThread(function()
    MySQL.query.await(([[CREATE TABLE IF NOT EXISTS `%s` (
        `owner` varchar(60) DEFAULT NULL,
        `name` varchar(100) NOT NULL,
        `data` longtext DEFAULT NULL,
        `lastupdated` timestamp NULL DEFAULT current_timestamp() ON UPDATE current_timestamp(),
        UNIQUE KEY `owner` (`owner`, `name`)
    )]]):format(STASH))

    -- trunk / glovebox columns for owned vehicles
    for _, column in ipairs({ 'trunk', 'glovebox' }) do
        local found = MySQL.scalar.await([[SELECT COUNT(*) FROM information_schema.COLUMNS
            WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'player_vehicles' AND COLUMN_NAME = ?]], { column })
        if found == 0 then
            local tableExists = MySQL.scalar.await([[SELECT COUNT(*) FROM information_schema.TABLES
                WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'player_vehicles']])
            if tableExists > 0 then
                MySQL.query.await(('ALTER TABLE `player_vehicles` ADD COLUMN `%s` LONGTEXT NULL'):format(column))
            end
        end
    end
end)

---------------------------------------------------------------- players
function DB.loadPlayer(citizenid)
    return decode(MySQL.scalar.await('SELECT `inventory` FROM `players` WHERE `citizenid` = ?', { citizenid }))
end

function DB.savePlayer(citizenid, items, await)
    local query = 'UPDATE `players` SET `inventory` = ? WHERE `citizenid` = ?'
    local params = { DB.encode(items), citizenid }
    if await then return MySQL.update.await(query, params) end
    MySQL.update(query, params)
end

---------------------------------------------------------------- stashes
function DB.loadStash(owner, name)
    owner = owner or ''
    local raw = MySQL.scalar.await(('SELECT `data` FROM `%s` WHERE `name` = ? AND `owner` = ?'):format(STASH), { name, owner })
    if raw == nil and owner == '' then
        raw = MySQL.scalar.await(('SELECT `data` FROM `%s` WHERE `name` = ? AND `owner` IS NULL'):format(STASH), { name })
    end
    return decode(raw)
end

function DB.saveStash(owner, name, items, await)
    local query = ('INSERT INTO `%s` (`owner`, `name`, `data`) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE `data` = VALUES(`data`)'):format(STASH)
    local params = { owner or '', name, DB.encode(items) }
    if await then return MySQL.insert.await(query, params) end
    MySQL.insert(query, params)
end

---------------------------------------------------------------- vehicles (column = 'trunk' | 'glovebox')
function DB.loadVehicle(id, column)
    if column ~= 'trunk' and column ~= 'glovebox' then return {} end
    return decode(MySQL.scalar.await(('SELECT `%s` FROM `player_vehicles` WHERE `id` = ?'):format(column), { id }))
end

function DB.saveVehicle(id, column, items, await)
    if column ~= 'trunk' and column ~= 'glovebox' then return end
    local query = ('UPDATE `player_vehicles` SET `%s` = ? WHERE `id` = ?'):format(column)
    local params = { DB.encode(items), id }
    if await then return MySQL.update.await(query, params) end
    MySQL.update(query, params)
end
