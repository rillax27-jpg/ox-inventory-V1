# RS Inventory (phase 1)

Inventory system made from zero by RELLAX DEVELOPMENT.
It works in place of ox_inventory on Qbox: same exports, same events, same data files and same database tables, so every Qbox script keeps working.

## What it has
- Custom UI: player card (name, job, cash, bank, ID, photo), pockets, ground, hotbar 1 - 5
- Weight system with a live weight bar for every inventory
- Drag & drop anywhere, AMOUNT box, drag to USE, drag to GIVE
- Shortcuts: right click menu, ALT + click use, CTRL + click fast move, SHIFT + drag half, CTRL + SHIFT + click half
- Item info: weight, durability, ammo, ammo type, serial number, owner, attachments
- Drop to ground (bag on the floor), stashes, police lockers, trunks and gloveboxes
- Shops (data/shops.lua and RegisterShop), weapon license, police evidence lockers
- Using items: progress bar, animation, prop, hunger / thirst (same `client` options as ox_inventory)
- Qbox usable items (`exports.qbx_core:CreateUseableItem`)
- Cash = money item (both ways)
- Weapons (basic): equip / put away, EQUIPPED tag, ammo saved in the weapon, reload with R from ammo items, durability
- Item popups (+1 / -1)
- Admin: /giveitem, /removeitem, /clearinv, /viewinv, /saveinv
- Every action is checked on the server (distance, weight, owner, groups, money)

## Install on your Qbox server
rs-inventory must have the folder name **ox_inventory** (Qbox reads `@ox_inventory/data/items.lua`).

1. Stop the server in txAdmin.
2. Run `rs-inventory-install.ps1` (in the server folder). It:
   - moves the real ox_inventory to `backups\ox_inventory_original_<date>`
   - copies rs-inventory to `resources\[ox]\ox_inventory`
3. Start the server.

To go back to ox_inventory: stop the server, run `rs-inventory-uninstall.ps1`, start the server.
Items are kept both ways (same tables: `players.inventory`, `ox_inventory`, `player_vehicles.trunk/glovebox`).

## Config
- `config.lua`: brand text, color, slots, weight, keys, distances, blur...
- It also reads your `ox.cfg` (`inventory:slots`, `inventory:weight`, `inventory:keys`, `inventory:accounts`...).
- `data/*.lua`: same format as ox_inventory (`items.lua`, `weapons.lua`, `shops.lua`, `stashes.lua`, `vehicles.lua`, `animations.lua`, `licenses.lua`, `evidence.lua`).

## Not yet (phase 2 / 3)
- Weapon attachments from the inventory, throwables details, weapon mismatch checks
- Crafting, containers (bags inside the inventory), random loot

## Selling
The files in `data/` and `web/images/` on this server come from your server (ox_inventory).
Before selling, replace them with your own data and images.
