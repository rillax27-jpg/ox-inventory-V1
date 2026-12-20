'use strict';

const $ = (id) => document.getElementById(id);
const IN_GAME = typeof GetParentResourceName === 'function';
const RESOURCE = IN_GAME ? GetParentResourceName() : 'rs-inventory';
const PLACEHOLDER = 'data:image/svg+xml;utf8,' + encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64"><rect x="12" y="12" width="40" height="40" rx="8" fill="none" stroke="#5b636d" stroke-width="3"/><path d="M22 40l8-9 6 6 4-4 6 7" fill="none" stroke="#5b636d" stroke-width="3"/></svg>');

const state = {
    config: { brand: 'RELLAX DEVELOPMENT', hotbarSlots: 5, imagePath: 'images/', givePlayerList: true },
    defs: {},
    metaLabels: {},
    left: { id: 0, type: 'player', label: '', slots: 50, weight: 0, maxWeight: 85000, items: {} },
    right: null,
    card: {},
    weaponSlot: null,
    open: false,
};

async function post(name, data) {
    if (!IN_GAME) return mock(name, data);
    try {
        const res = await fetch(`https://${RESOURCE}/${name}`, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json; charset=UTF-8' },
            body: JSON.stringify(data || {}),
        });
        return await res.json();
    } catch (e) {
        return {};
    }
}

/* ---------------- helpers ---------------- */
const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const round = (n, d) => Math.round(n * 10 ** d) / 10 ** d;
const kg = (g) => ((g || 0) / 1000).toFixed(1);
const money = (n) => '$' + Number(n || 0).toLocaleString('en-US');
function weightText(g) {
    g = g || 0;
    return g >= 1000 ? `${round(g / 1000, 2)}kg` : `${Math.floor(g)}g`;
}
function countText(n) { return Number(n || 0).toLocaleString('en-US'); }
function toMap(list) {
    const map = {};
    (Array.isArray(list) ? list : Object.values(list || {})).forEach((item) => { if (item) map[item.slot] = item; });
    return map;
}
function def(name) { return state.defs[name] || { label: name, type: 'item', image: `${name}.png` }; }
function imageFor(item) {
    const meta = item.metadata || {};
    if (meta.imageurl) return meta.imageurl;
    if (meta.image) return state.config.imagePath + (String(meta.image).includes('.') ? meta.image : `${meta.image}.png`);
    return state.config.imagePath + def(item.name).image;
}
function invOf(side) { return side === 'left' ? state.left : state.right; }
function sideName(side) {
    if (side === 'left') return 'player';
    return state.right && state.right.type === 'newdrop' ? 'newdrop' : 'right';
}
function isShop() { return state.right && state.right.type === 'shop'; }
function amountValue() { return Math.max(0, Math.floor(Number($('amount').value) || 0)); }
function durability(item) {
    const m = item.metadata || {};
    if (m.durability === undefined || m.durability === null) return null;
    let d = Number(m.durability);
    if (d > 100 && m.degrade) {
        d = ((d - Date.now() / 1000) / (m.degrade * 60)) * 100;
    }
    return Math.max(0, Math.min(100, d));
}
function scale() { return Number(getComputedStyle(document.documentElement).getPropertyValue('--scale')) || 1; }

$('avatar').addEventListener('error', () => { $('avatar').removeAttribute('src'); });

document.addEventListener('error', (e) => {
    const img = e.target;
    if (img.tagName === 'IMG' && !img.dataset.fallback && img.id !== 'avatar') {
        img.dataset.fallback = '1';
        img.src = PLACEHOLDER;
    }
}, true);

/* ---------------- slots ---------------- */
function slotHTML(item, side, slot) {
    if (!item) return '';
    const d = def(item.name);
    const shop = side === 'right' && isShop();
    let count = `${countText(item.count)}x`;
    if (shop) count = item.stock !== undefined && item.stock !== null ? `${countText(item.stock)}x` : '';
    let corner = item.weight > 0 ? weightText(item.weight) : '';
    if (shop && item.price !== undefined) {
        corner = item.currency && item.currency !== 'money' ? `${countText(item.price)} ${def(item.currency).label}` : money(item.price);
    }
    let html = `<span class="count">${count}</span><span class="w${shop ? ' price' : ''}">${esc(corner)}</span>`
        + `<img src="${esc(imageFor(item))}" alt="">`
        + `<span class="label">${esc(item.label || d.label)}</span>`;
    const dura = durability(item);
    if (dura !== null && !shop) {
        html += `<span class="dura ${dura < 25 ? 'low' : dura < 60 ? 'mid' : ''}"><i style="width:${dura}%"></i></span>`;
    }
    if (side === 'left' && state.weaponSlot === slot) html += '<span class="equip-tag">EQUIPPED</span>';
    return html;
}

function slotEl(side, slot, item, key) {
    const cls = ['slot'];
    if (item) cls.push('has');
    if (side === 'left' && item && state.weaponSlot === slot) cls.push('equipped');
    return `<div class="${cls.join(' ')}" data-side="${side}" data-slot="${slot}">${slotHTML(item, side, slot)}${key ? `<span class="key">${key}</span>` : ''}</div>`;
}

function updateWeight(side, inv) {
    const max = inv.maxWeight || 0;
    const pct = max > 0 ? inv.weight / max : 0;
    $(`${side}-weight`).textContent = kg(inv.weight);
    $(`${side}-max`).textContent = kg(max);
    const n = 12;
    let on = Math.min(n, Math.ceil(pct * n - 1e-9));
    if (inv.weight > 0 && on < 1) on = 1;
    const bar = $(`${side}-bar`);
    bar.innerHTML = Array.from({ length: n }, (_, i) => `<i class="${i < on ? 'on' : ''}"></i>`).join('');
    bar.classList.toggle('danger', pct >= 0.9);
}

function renderLeft() {
    const inv = state.left;
    const hs = state.config.hotbarSlots;
    let html = '';
    for (let s = hs + 1; s <= inv.slots; s++) html += slotEl('left', s, inv.items[s]);
    $('left-grid').innerHTML = html;
    let hb = '';
    for (let s = 1; s <= hs; s++) hb += slotEl('left', s, inv.items[s], s);
    $('hotbar-grid').innerHTML = hb;
    updateWeight('left', inv);
}

const ICONS = {
    ground: '<svg viewBox="0 0 24 24"><path d="M12 21s-7-6.2-7-11.5a7 7 0 0 1 14 0C19 14.8 12 21 12 21z"/><circle cx="12" cy="9.5" r="2.5"/></svg>',
    stash: '<svg viewBox="0 0 24 24"><path d="M3 9l9-5 9 5v11H3V9z"/><path d="M7 20v-7h10v7M7 16h10"/></svg>',
    trunk: '<svg viewBox="0 0 24 24"><path d="M5 16V11l2-5h10l2 5v5"/><path d="M3 16h18v3H3z"/><circle cx="7.5" cy="13.5" r="1"/><circle cx="16.5" cy="13.5" r="1"/></svg>',
    glovebox: '<svg viewBox="0 0 24 24"><rect x="3" y="7" width="18" height="12" rx="2"/><path d="M3 11h18M10 15h4"/></svg>',
    shop: '<svg viewBox="0 0 24 24"><path d="M4 5h2l2 11h10l2-8H7"/><circle cx="9.5" cy="19.5" r="1.3"/><circle cx="16.5" cy="19.5" r="1.3"/></svg>',
    player: '<svg viewBox="0 0 24 24"><circle cx="12" cy="8" r="4"/><path d="M4 21a8 8 0 0 1 16 0"/></svg>',
};

function renderRight() {
    const inv = state.right;
    if (!inv) return;
    const t = inv.type;
    let icon = ICONS.ground, title = 'GROUND', sub = 'Items on the floor around you';
    if (t === 'stash') { icon = ICONS.stash; title = inv.label || 'STASH'; sub = 'Storage'; }
    else if (t === 'trunk') { icon = ICONS.trunk; title = 'TRUNK'; sub = `Vehicle ${inv.label || ''}`; }
    else if (t === 'glovebox') { icon = ICONS.glovebox; title = 'GLOVEBOX'; sub = `Vehicle ${inv.label || ''}`; }
    else if (t === 'shop') { icon = ICONS.shop; title = inv.label || 'SHOP'; sub = 'Drag an item to your pockets to buy it'; }
    else if (t === 'player') { icon = ICONS.player; title = inv.label || 'PLAYER'; sub = 'Searching this player'; }
    $('right-icon').innerHTML = icon;
    $('right-title').textContent = String(title).toUpperCase();
    $('right-sub').textContent = sub;
    $('right-weight-box').hidden = t === 'shop';
    let html = '';
    for (let s = 1; s <= (inv.slots || 0); s++) html += slotEl('right', s, inv.items[s]);
    $('right-grid').innerHTML = html;
    if (t !== 'shop') updateWeight('right', inv);
}

function moneyCount() {
    let total = 0;
    Object.values(state.left.items).forEach((item) => { if (item && item.name === 'money') total += item.count; });
    return total;
}

function renderCard() {
    const c = state.card || {};
    $('card-name').textContent = (c.name || '').trim() || 'PLAYER';
    $('card-job').textContent = [c.job, c.grade].filter(Boolean).join(' · ');
    $('card-cash').textContent = money(c.cash);
    $('card-bank').textContent = money(c.bank);
    $('card-id').textContent = c.id ?? '';
    if (c.avatar) $('avatar').src = c.avatar;
    $('brand').textContent = state.config.brand || '';
}

/* ---------------- hud hotbar ---------------- */
let hudTimer = null;
function showHud(pressed) {
    const hs = state.config.hotbarSlots;
    let html = '';
    for (let s = 1; s <= hs; s++) {
        const item = state.left.items[s];
        const cls = ['slot'];
        if (item) cls.push('has');
        if (s === pressed) cls.push('pressed');
        if (item && state.weaponSlot === s) cls.push('equipped');
        html += `<div class="${cls.join(' ')}">${slotHTML(item, 'hud', s)}<span class="key">${s}</span></div>`;
    }
    const hud = $('hud-hotbar');
    hud.innerHTML = html;
    hud.classList.add('show');
    clearTimeout(hudTimer);
    hudTimer = setTimeout(() => hud.classList.remove('show'), 2600);
}

/* ---------------- notifications ---------------- */
function notify(item) {
    const box = $('notifications');
    const el = document.createElement('div');
    el.className = 'toast';
    const plus = item.action === 'remove' ? '-' : '+';
    el.innerHTML = `<img src="${esc(imageFor(item))}" alt=""><b class="${item.action === 'remove' ? 'remove' : 'add'}">${plus}${countText(item.count)}</b><span>${esc(item.label || def(item.name).label)}</span>`;
    box.appendChild(el);
    while (box.children.length > 4) box.firstChild.remove();
    setTimeout(() => { el.classList.add('out'); setTimeout(() => el.remove(), 300); }, 3200);
}

/* ---------------- tooltip ---------------- */
let tipTimer = null;
function hideTip() { clearTimeout(tipTimer); $('tooltip').hidden = true; }

function tooltipHTML(item, side) {
    const d = def(item.name);
    const m = item.metadata || {};
    const rows = [];
    const row = (k, v) => rows.push(`<div class="tt-row"><span>${esc(k)}</span><b>${esc(v)}</b></div>`);
    const shop = side === 'right' && isShop();
    if (shop && item.price !== undefined) {
        row('Price', item.currency && item.currency !== 'money' ? `${countText(item.price)} ${def(item.currency).label}` : money(item.price));
        if (item.stock !== undefined && item.stock !== null) row('In stock', countText(item.stock));
    }
    row('Weight', weightText(item.weight));
    if (!shop && item.count > 1) row('Count', countText(item.count));
    const dura = durability(item);
    if (dura !== null) row('Durability', `${Math.round(dura)}%`);
    if (d.type === 'weapon' && m.ammo !== undefined) row('Ammo', m.ammo);
    if (d.ammoname) row('Ammo type', def(d.ammoname).label);
    if (m.serial) row('Serial number', m.serial);
    if (m.registered) row('Registered to', m.registered);
    if (Array.isArray(m.components) && m.components.length) row('Attachments', m.components.map((c) => def(c).label).join(', '));
    Object.entries(state.metaLabels).forEach(([key, label]) => {
        if (m[key] !== undefined && m[key] !== null && typeof m[key] !== 'object') row(label, m[key]);
    });
    if (m.type && !state.metaLabels.type) row('Type', m.type);
    const desc = m.description || d.description;
    return `<div class="tt-head"><div class="tt-img"><img src="${esc(imageFor(item))}" alt=""></div>`
        + `<div><div class="tt-name">${esc(item.label || d.label)}</div><span class="tt-type">${esc(d.type || 'item')}</span></div></div>`
        + (desc ? `<div class="tt-desc">${esc(desc)}</div>` : '')
        + rows.join('');
}

function placeFloating(el, x, y) {
    const s = scale();
    el.hidden = false;
    const w = el.offsetWidth * s, h = el.offsetHeight * s;
    let left = x + 18, top = y + 10;
    if (left + w > innerWidth - 10) left = x - w - 18;
    if (top + h > innerHeight - 10) top = innerHeight - h - 10;
    el.style.left = `${Math.max(10, left) / s}px`;
    el.style.top = `${Math.max(10, top) / s}px`;
}

document.addEventListener('mouseover', (e) => {
    if (drag || !$('context').hidden) return;
    const el = e.target.closest('.app .slot.has');
    if (!el) return;
    const item = (invOf(el.dataset.side) || { items: {} }).items[+el.dataset.slot];
    if (!item) return;
    clearTimeout(tipTimer);
    const x = e.clientX, y = e.clientY;
    tipTimer = setTimeout(() => {
        const tip = $('tooltip');
        tip.innerHTML = tooltipHTML(item, el.dataset.side);
        placeFloating(tip, x, y);
    }, 160);
});
document.addEventListener('mouseout', (e) => {
    const el = e.target.closest('.app .slot.has');
    if (el && !el.contains(e.relatedTarget)) hideTip();
});

/* ---------------- actions ---------------- */
async function swap(fromSide, fromSlot, toSide, toSlot, count) {
    const res = await post('swap', { from: sideName(fromSide), fromSlot, to: sideName(toSide), toSlot, count });
    if (res && res.right) {
        state.right = { ...res.right, items: toMap(res.right.items) };
        renderRight();
    }
}

function useSlot(slot) { post('use', { slot }); }

async function buy(shopSlot, toSlot, count) {
    await post('buy', { shopSlot, toSlot, count });
}

async function give(slot, count) {
    const res = await post('give', { slot, count });
    if (res && res.players && res.players.length) {
        $('player-list').innerHTML = res.players.map((p) => `<button type="button" data-id="${p.id}"><b>${esc(p.name)}</b><span>ID ${p.id}</span></button>`).join('');
        $('player-list').onclick = (e) => {
            const b = e.target.closest('button');
            if (!b) return;
            $('players').hidden = true;
            post('giveTo', { target: +b.dataset.id, slot, count });
        };
        $('players').hidden = false;
    }
}

// First slot in `inv` for this item: same stack, else empty (pockets before hotbar)
function findSlotFor(inv, item, side) {
    const d = def(item.name);
    const hs = side === 'left' ? state.config.hotbarSlots : 0;
    const order = [];
    for (let s = hs + 1; s <= inv.slots; s++) order.push(s);
    for (let s = 1; s <= hs; s++) order.push(s);
    if (d.stack !== false) {
        for (const s of order) {
            const other = inv.items[s];
            if (other && other.name === item.name && JSON.stringify(other.metadata || {}) === JSON.stringify(item.metadata || {})) return s;
        }
    }
    for (const s of order) if (!inv.items[s]) return s;
    return null;
}

function quickMove(side, slot, half) {
    const from = invOf(side);
    const item = from.items[slot];
    if (!item || !state.right) return;
    let count = half ? Math.max(1, Math.floor(item.count / 2)) : (amountValue() > 0 ? Math.min(amountValue(), item.count) : item.count);
    if (side === 'left') {
        if (isShop()) return;
        if (state.right.type === 'newdrop') return swap('left', slot, 'right', 1, count);
        const to = findSlotFor(state.right, item, 'right');
        if (to) swap('left', slot, 'right', to, count);
    } else {
        const to = findSlotFor(state.left, item, 'left');
        if (!to) return;
        if (isShop()) return buy(slot, to, amountValue() > 0 ? amountValue() : 1);
        swap('right', slot, 'left', to, count);
    }
}

/* ---------------- drag & drop ---------------- */
let drag = null;

function targetAt(x, y) {
    const el = document.elementFromPoint(x, y);
    if (!el) return null;
    const zone = el.closest('.zone');
    if (zone) return { zone: zone.id === 'zone-use' ? 'use' : 'give', el: zone };
    const slot = el.closest('.app .slot');
    if (slot) return { side: slot.dataset.side, slot: +slot.dataset.slot, el: slot };
    return null;
}

function clearTargets() {
    document.querySelectorAll('.target').forEach((el) => el.classList.remove('target'));
}

function startDrag() {
    const d = drag;
    d.started = true;
    let count = d.item.count;
    if (d.shift) count = Math.max(1, Math.floor(d.item.count / 2));
    else if (amountValue() > 0) count = Math.min(amountValue(), d.item.count);
    d.count = count;
    hideTip();
    const ghost = $('ghost');
    ghost.innerHTML = `<img src="${esc(imageFor(d.item))}" alt=""><b>${countText(count)}x</b>`;
    ghost.hidden = false;
    d.el.classList.add('dragging');
    $('app').classList.add('dragging-on');
}

document.addEventListener('pointerdown', (e) => {
    if (!$('context').hidden && !e.target.closest('#context')) hideContext();
    if (e.button !== 0) return;
    const el = e.target.closest('.app .slot.has');
    if (!el) return;
    const side = el.dataset.side, slot = +el.dataset.slot;
    const inv = invOf(side);
    const item = inv && inv.items[slot];
    if (!item) return;
    e.preventDefault();
    if (e.altKey) { if (side === 'left') useSlot(slot); return; }
    if (e.ctrlKey) { quickMove(side, slot, e.shiftKey); return; }
    drag = { side, slot, item, startX: e.clientX, startY: e.clientY, started: false, shift: e.shiftKey, el };
});

document.addEventListener('pointermove', (e) => {
    if (!drag) return;
    if (!drag.started) {
        if (Math.hypot(e.clientX - drag.startX, e.clientY - drag.startY) < 5) return;
        startDrag();
    }
    const ghost = $('ghost'), s = scale();
    ghost.style.left = `${e.clientX / s}px`;
    ghost.style.top = `${e.clientY / s}px`;
    clearTargets();
    const t = targetAt(e.clientX, e.clientY);
    if (t) t.el.classList.add('target');
});

function endDrag() {
    $('ghost').hidden = true;
    clearTargets();
    document.querySelectorAll('.slot.dragging').forEach((el) => el.classList.remove('dragging'));
    $('app').classList.remove('dragging-on');
}

document.addEventListener('pointerup', (e) => {
    if (!drag) return;
    const d = drag;
    drag = null;
    if (!d.started) return;
    endDrag();
    const t = targetAt(e.clientX, e.clientY);
    if (!t) return;
    if (t.zone === 'use') { if (d.side === 'left') useSlot(d.slot); return; }
    if (t.zone === 'give') { if (d.side === 'left') give(d.slot, d.count); return; }
    if (t.side === d.side && t.slot === d.slot) return;
    if (isShop()) {
        if (d.side === 'right' && t.side === 'left') buy(d.slot, t.slot, d.count);
        return;
    }
    swap(d.side, d.slot, t.side, t.slot, d.count);
});

/* ---------------- context menu ---------------- */
function hideContext() { $('context').hidden = true; }

document.addEventListener('contextmenu', (e) => {
    e.preventDefault();
    const el = e.target.closest('.app .slot.has');
    if (!el) return hideContext();
    hideTip();
    const side = el.dataset.side, slot = +el.dataset.slot;
    const item = invOf(side).items[slot];
    if (!item) return;
    const d = def(item.name);
    const options = [];
    if (side === 'left') {
        if (d.usable || d.type === 'weapon') options.push(['Use', () => useSlot(slot)]);
        options.push(['Give', () => give(slot, amountValue() > 0 ? Math.min(amountValue(), item.count) : item.count)]);
        if (state.right && !isShop() && (state.right.type === 'newdrop' || state.right.type === 'drop')) {
            options.push(['Drop', () => quickMove('left', slot, false)]);
        }
        if (item.count > 1) {
            options.push(['Split in half', () => {
                const to = (() => { for (let s = state.config.hotbarSlots + 1; s <= state.left.slots; s++) if (!state.left.items[s]) return s; return null; })();
                if (to) swap('left', slot, 'left', to, Math.floor(item.count / 2));
            }]);
        }
    } else {
        options.push([isShop() ? 'Buy' : 'Take', () => quickMove('right', slot, false)]);
    }
    if (item.metadata && item.metadata.serial) {
        options.push(['Copy serial number', () => {
            const t = document.createElement('textarea');
            t.value = item.metadata.serial;
            document.body.appendChild(t);
            t.select();
            document.execCommand('copy');
            t.remove();
        }]);
    }
    let html = options.map((o, i) => `<button type="button" data-i="${i}">${esc(o[0])}</button>`).join('');
    if (side === 'left' && Array.isArray(d.buttons) && d.buttons.length) {
        html += '<hr>';
        let group = null;
        d.buttons.forEach((b, i) => {
            if (b.group && b.group !== group) { group = b.group; html += `<div class="group">${esc(group)}</div>`; }
            html += `<button type="button" data-b="${i + 1}">${esc(b.label)}</button>`;
        });
    }
    const menu = $('context');
    menu.innerHTML = html;
    menu.onclick = (ev) => {
        const b = ev.target.closest('button');
        if (!b) return;
        hideContext();
        if (b.dataset.i !== undefined) options[+b.dataset.i][1]();
        else post('button', { slot, index: +b.dataset.b });
    };
    placeFloating(menu, e.clientX, e.clientY);
});

/* ---------------- open / close / buttons ---------------- */
function openUI(data) {
    state.left = { ...data.left, items: toMap(data.left.items) };
    state.right = { ...data.right, items: toMap(data.right.items) };
    state.card = data.card || state.card;
    if (data.weaponSlot !== undefined) state.weaponSlot = data.weaponSlot || null;
    state.open = true;
    $('amount').value = 0;
    renderCard();
    renderLeft();
    renderRight();
    $('app').hidden = false;
    $('hud-hotbar').classList.remove('show');
}

function closeUI() {
    state.open = false;
    drag = null;
    endDrag();
    hideTip();
    hideContext();
    $('help').hidden = true;
    $('players').hidden = true;
    $('app').hidden = true;
}

function requestClose() {
    if (!state.open) return;
    closeUI();
    post('close');
}

$('close-btn').addEventListener('click', requestClose);
$('help-btn').addEventListener('click', () => { $('help').hidden = false; });
document.querySelectorAll('[data-close]').forEach((b) => b.addEventListener('click', () => { $(b.dataset.close).hidden = true; }));
$('amount').addEventListener('input', () => {
    const v = amountValue();
    if (String(v) !== $('amount').value && $('amount').value !== '') $('amount').value = v;
});

document.addEventListener('keydown', (e) => {
    if (!state.open) return;
    if (e.key === 'Escape') {
        if (!$('help').hidden) { $('help').hidden = true; return; }
        if (!$('players').hidden) { $('players').hidden = true; return; }
        if (!$('context').hidden) { hideContext(); return; }
        if (drag) { drag = null; endDrag(); return; }
        requestClose();
    } else if (e.key === 'Tab') {
        e.preventDefault();
        requestClose();
    }
});

/* ---------------- messages from the game ---------------- */
function applyUpdates(inv, updates) {
    (updates || []).forEach((u) => {
        if (u.item) inv.items[u.slot] = u.item;
        else delete inv.items[u.slot];
    });
}

window.addEventListener('message', (e) => {
    const d = e.data || {};
    switch (d.action) {
        case 'setup':
            state.left.items = toMap(d.items);
            state.left.slots = d.slots;
            state.left.weight = d.weight;
            state.left.maxWeight = d.maxWeight;
            if (state.open) renderLeft();
            break;
        case 'open': openUI(d); break;
        case 'close': closeUI(); break;
        case 'update': {
            const left = d.side === 'player';
            const inv = left ? state.left : state.right;
            if (!inv) break;
            applyUpdates(inv, d.updates);
            inv.weight = d.weight;
            inv.maxWeight = d.maxWeight;
            if (d.slots) inv.slots = d.slots;
            if (state.open) {
                hideTip();
                if (left) {
                    state.card.cash = moneyCount();
                    renderCard();
                    renderLeft();
                } else {
                    renderRight();
                }
            }
            break;
        }
        case 'right':
            state.right = { ...d.right, items: toMap(d.right.items) };
            if (state.open) renderRight();
            break;
        case 'notify': notify(d.item); break;
        case 'hotbar': showHud(d.slot); break;
        case 'weapon':
            state.weaponSlot = d.slot || null;
            if (state.open) renderLeft();
            break;
        case 'avatar':
            state.card.avatar = d.avatar;
            $('avatar').src = d.avatar;
            break;
        case 'card':
            state.card = { ...state.card, ...d.card };
            renderCard();
            break;
        case 'metaLabels': state.metaLabels = d.labels || {}; break;
    }
});

function applyScale() {
    const s = Math.max(0.5, Math.min(innerWidth / 1920, innerHeight / 1080));
    document.documentElement.style.setProperty('--scale', s.toFixed(3));
}
window.addEventListener('resize', applyScale);
applyScale();

post('ready').then((data) => {
    if (!data) return;
    if (data.config) {
        state.config = { ...state.config, ...data.config };
        if (data.config.accent) document.documentElement.style.setProperty('--accent', data.config.accent);
    }
    if (data.items) state.defs = data.items;
    if (data.metaLabels) state.metaLabels = data.metaLabels;
    renderCard();
});

/* ---------------- browser test (not used in game) ---------------- */
function mock(name, data) {
    window.lastCall = { name, data };
    if (name === 'ready') {
        return {
            config: { brand: 'RELLAX DEVELOPMENT', hotbarSlots: 5, imagePath: 'images/' },
            items: {
                WEAPON_PISTOL: { label: 'Pistol', type: 'weapon', image: 'WEAPON_PISTOL.png', weight: 1130, stack: false, ammoname: 'ammo-9', usable: true },
                'ammo-9': { label: '9mm', type: 'ammo', image: 'ammo-9.png', weight: 7 },
                water: { label: 'Water', type: 'item', image: 'water.png', weight: 500, usable: true },
                burger: { label: 'Burger', type: 'item', image: 'burger.png', weight: 220, usable: true },
                phone: { label: 'Phone', type: 'item', image: 'phone.png', weight: 190, stack: false },
                id_card: { label: 'Identification Card', type: 'item', image: 'id_card.png', weight: 0 },
                money: { label: 'Money', type: 'item', image: 'money.png', weight: 0 },
                driver_license: { label: 'Drivers License', type: 'item', image: 'driver_license.png', weight: 0 },
            },
        };
    }
    if (name === 'swap') {
        const from = data.from === 'player' ? state.left : state.right;
        const to = data.to === 'player' ? state.left : state.right;
        const item = from.items[data.fromSlot];
        if (!item) return { ok: false };
        const count = Math.min(data.count || item.count, item.count);
        const target = to.items[data.toSlot];
        if (!target) {
            if (count === item.count) { delete from.items[data.fromSlot]; to.items[data.toSlot] = { ...item, slot: data.toSlot }; }
            else { item.count -= count; to.items[data.toSlot] = { ...item, slot: data.toSlot, count }; }
        } else if (target.name === item.name && def(item.name).stack !== false) {
            target.count += count; item.count -= count;
            if (item.count <= 0) delete from.items[data.fromSlot];
        } else {
            from.items[data.fromSlot] = { ...target, slot: data.fromSlot };
            to.items[data.toSlot] = { ...item, slot: data.toSlot };
        }
        renderLeft(); renderRight();
        return { ok: true };
    }
    return { ok: true };
}

if (!IN_GAME && location.hash.startsWith('#test')) {
    document.body.classList.add('preview');
    setTimeout(() => {
        const W = (slot, extra) => ({ name: 'WEAPON_PISTOL', label: 'Pistol', slot, count: 1, weight: 1130, metadata: { durability: 100, ammo: 0, serial: '248545XSM932396', registered: 'Rellax Development', components: [] }, ...extra });
        const items = [
            W(1),
            { name: 'id_card', label: 'Identification Card', slot: 3, count: 1, weight: 0, metadata: {} },
            { name: 'money', label: 'Money', slot: 4, count: 10270, weight: 0, metadata: {} },
            { name: 'driver_license', label: 'Drivers License', slot: 5, count: 1, weight: 0, metadata: {} },
            W(9),
            { name: 'water', label: 'Water', slot: 14, count: 9, weight: 4500, metadata: {} },
            { name: 'burger', label: 'Burger', slot: 19, count: 10, weight: 2200, metadata: {} },
            { name: 'phone', label: 'Phone', slot: 22, count: 1, weight: 190, metadata: {} },
        ];
        const shop = location.hash === '#test-shop';
        openUI({
            left: { id: 1, type: 'player', label: 'Rellax', slots: 50, weight: 9210, maxWeight: 85000, items },
            right: shop
                ? { id: 'shop', type: 'shop', label: 'Shop', slots: 3, weight: 0, maxWeight: 0, items: [
                    { name: 'burger', label: 'Burger', slot: 1, count: 1, weight: 220, price: 10, metadata: {} },
                    { name: 'water', label: 'Water', slot: 2, count: 1, weight: 500, price: 10, metadata: {} },
                    { name: 'phone', label: 'Phone', slot: 3, count: 1, weight: 190, price: 250, stock: 5, metadata: {} },
                ] }
                : { id: 'newdrop', type: 'newdrop', label: 'Ground', slots: 30, weight: 0, maxWeight: 500000, items: [] },
            card: { name: 'Rellax Development', job: 'LSPD', grade: 'Chief', cash: 10270, bank: 5610, id: 1 },
            weaponSlot: 1,
        });
        if (location.hash === '#test-tooltip') {
            const tip = $('tooltip');
            tip.innerHTML = tooltipHTML(state.left.items[1], 'left');
            const el = document.querySelector('[data-side="left"][data-slot="1"]').getBoundingClientRect();
            placeFloating(tip, el.right, el.top - 150);
        }
        if (location.hash === '#test-help') $('help').hidden = false;
        if (location.hash === '#test-hud') { closeUI(); showHud(1); notify({ name: 'water', label: 'Water', count: 2, action: 'add' }); notify({ name: 'money', label: 'Money', count: 30, action: 'remove' }); }
    }, 50);
}
