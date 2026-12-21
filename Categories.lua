local _, ns = ...
-- The categories a profile can hold. Each says what this client allows (Support), its limits, if
-- applying it may need /reload, and where the game keeps it (server or this installation).
-- WoW Forever (client 1.60, Interface 16001) is checked at run time: a function that is missing
-- marks the category or the entry as not supported instead of pretending it works.
local S = ns.S
local readable, say = S.Readable, S.Say

local function fn(t, k) return type(t) == 'table' and type(t[k]) == 'function' and t[k] or nil end
local function call(f, ...)
    if type(f) ~= 'function' then return false end
    return pcall(f, ...)
end
local function more(lines, n, max)
    if n > max then lines[#lines + 1] = ('... and %d more.'):format(n - max) end
end
local function cursor()
    if type(GetCursorInfo) ~= 'function' then return nil end
    local ok, kind = pcall(GetCursorInfo)
    return ok and kind or nil
end
local function clearCursor() if type(ClearCursor) == 'function' then pcall(ClearCursor) end end

---------------------------------------------------------------------------------------------
-- Action bars: what is on every action slot (spells, items, macros, equipment sets, pets,
-- mounts) and which slots are empty. The game keeps them on the server, per character, with no
-- setting to keep them local: this is what another device changes.
---------------------------------------------------------------------------------------------
local A = {MAX_SLOT = 180}
S.Actions = A
local function hasAction(slot)
    local f = HasAction or fn(C_ActionBar, 'HasAction')
    local ok, v = call(f, slot)
    return ok and readable(v) and v and true or false
end
local function actionText(slot)
    local f = fn(C_ActionBar, 'GetActionText') or GetActionText
    local ok, v = call(f, slot)
    return ok and readable(v) and type(v) == 'string' and v ~= '' and v or nil
end
local function spellName(id)
    local name
    if fn(C_Spell, 'GetSpellName') then local ok, v = pcall(C_Spell.GetSpellName, id); if ok then name = v end end
    if not name and type(GetSpellInfo) == 'function' then local ok, v = pcall(GetSpellInfo, id); if ok then name = v end end
    if name and fn(C_Spell, 'GetSpellSubtext') then
        local ok, sub = pcall(C_Spell.GetSpellSubtext, id)
        if ok and type(sub) == 'string' and sub ~= '' then name = name .. ' (' .. sub .. ')' end
    end
    return readable(name) and name or nil
end
local function itemName(id)
    local f = fn(C_Item, 'GetItemNameByID') or fn(C_Item, 'GetItemInfo') or GetItemInfo
    local ok, v = call(f, id)
    return ok and readable(v) and v or nil
end
local function accountMacros()
    local c = type(Constants) == 'table' and type(Constants.MacroConsts) == 'table' and Constants.MacroConsts or {}
    return c.MAX_ACCOUNT_MACROS or MAX_ACCOUNT_MACROS or 120, c.MAX_CHARACTER_MACROS or MAX_CHARACTER_MACROS or 30
end
local function macroIndex(name)
    if type(GetMacroIndexByName) ~= 'function' or not name then return nil end
    local ok, idx = pcall(GetMacroIndexByName, name)
    return ok and type(idx) == 'number' and idx > 0 and idx or nil
end
local function macroInfo(idx)
    if type(GetMacroInfo) ~= 'function' or not idx then return nil end
    local ok, name, icon, body = pcall(GetMacroInfo, idx)
    if ok and readable(name) and name then return name, icon, body end
end

-- One slot as saved: {t = 'spell', id, name} | {t = 'item', id, name} | {t = 'macro', name, icon, body, char}
-- | {t = 'equipmentset', name} | {t = 'summonpet', id} | {t = 'summonmount', id} | {t = other, unsupported = true}
function A.Entry(slot)
    if not hasAction(slot) then return nil end
    local ok, t, id, sub = call(GetActionInfo, slot)
    if not ok or not readable(t) or not readable(id) then return {t = '?', unsupported = true} end
    if t == 'spell' then return {t = 'spell', id = id, name = spellName(id)}
    elseif t == 'item' then return {t = 'item', id = id, name = itemName(id)}
    elseif t == 'macro' then
        local idx = macroIndex(actionText(slot))
        if not idx and type(id) == 'number' and macroInfo(id) then idx = id end
        local name, icon, body = macroInfo(idx)
        if not name then return {t = 'macro', name = actionText(slot) or '?', unknown = true} end
        return {t = 'macro', name = name, icon = icon, body = body, char = idx > (accountMacros()) or nil}
    elseif t == 'equipmentset' then return {t = 'equipmentset', name = id}
    elseif t == 'summonpet' then return {t = 'summonpet', id = id}
    elseif t == 'summonmount' then return {t = 'summonmount', id = id}
    end
    return {t = tostring(t), id = readable(id) and id or nil, sub = sub, unsupported = true}
end
function A.Same(a, b)
    if a == nil or b == nil then return a == b end
    if a.t ~= b.t then return false end
    if a.t == 'macro' or a.t == 'equipmentset' then return a.name == b.name end
    return a.id == b.id
end
local KIND = {spell = 'Spell', item = 'Item', macro = 'Macro', equipmentset = 'Equipment set', summonpet = 'Pet', summonmount = 'Mount'}
function A.Text(e)
    if e == nil then return 'empty' end
    if e.t == 'spell' then return e.name or ('spell ' .. tostring(e.id)) end
    if e.t == 'item' then return e.name or ('item ' .. tostring(e.id)) end
    if e.t == 'macro' then return 'Macro "' .. tostring(e.name) .. '"' end
    if e.t == 'equipmentset' then return 'Set "' .. tostring(e.name) .. '"' end
    if KIND[e.t] then return KIND[e.t] .. ' ' .. tostring(e.id) end
    return tostring(e.t)
end
function A.SlotText(slot)
    return ('Slot %d (bar %d · %d)'):format(slot, math.floor((slot - 1) / 12) + 1, (slot - 1) % 12 + 1)
end

-- Puts the saved entry on the cursor; true, or false and why.
local function pickup(e, run)
    clearCursor()
    if e.t == 'spell' then
        local f = fn(C_Spell, 'PickupSpell') or PickupSpell
        if not f then return false, 'this client cannot pick up spells' end
        pcall(f, e.id)
        if not cursor() and e.name then pcall(f, (e.name:gsub(' %(.*%)$', ''))) end   -- another rank of it
        return cursor() ~= nil, 'spell not known by this character'
    elseif e.t == 'item' then
        local f = fn(C_Item, 'PickupItem') or PickupItem
        if not f then return false, 'this client cannot pick up items' end
        pcall(f, e.id)
        return cursor() ~= nil, 'item not in your bags'
    elseif e.t == 'macro' then
        local idx = macroIndex(e.name)
        if not idx then
            if e.unknown or type(e.body) ~= 'string' or type(CreateMacro) ~= 'function' then return false, 'macro not found' end
            local maxA, maxC = accountMacros()
            local okN, nA, nC = call(GetNumMacros)
            if okN and ((e.char and (nC or 0) >= maxC) or (not e.char and (nA or 0) >= maxA)) then return false, 'macro missing and no free macro slot' end
            local ok, made = pcall(CreateMacro, e.name, e.icon or 'INV_MISC_QUESTIONMARK', e.body, e.char and true or nil)
            idx = ok and type(made) == 'number' and made > 0 and made or macroIndex(e.name)
            if not idx then return false, 'macro missing and could not be made' end
            if run and run.created then run.created[#run.created + 1] = {name = e.name, body = e.body} end
            if run and run.notes then run.notes[#run.notes + 1] = ('Macro "%s" was missing on this device and was made from the profile.'):format(e.name) end
        end
        if type(PickupMacro) ~= 'function' then return false, 'this client cannot pick up macros' end
        pcall(PickupMacro, idx)
        return cursor() ~= nil, 'macro could not be picked up'
    elseif e.t == 'equipmentset' then
        local id = fn(C_EquipmentSet, 'GetEquipmentSetID') and select(2, pcall(C_EquipmentSet.GetEquipmentSetID, e.name))
        if type(id) ~= 'number' or not fn(C_EquipmentSet, 'PickupEquipmentSet') then return false, 'equipment set not found' end
        pcall(C_EquipmentSet.PickupEquipmentSet, id)
        return cursor() ~= nil, 'equipment set not found'
    elseif e.t == 'summonpet' then
        if not fn(C_PetJournal, 'PickupPet') then return false, 'this client has no pet journal' end
        pcall(C_PetJournal.PickupPet, e.id)
        return cursor() ~= nil, 'pet not found'
    elseif e.t == 'summonmount' then
        local J = C_MountJournal
        if not (fn(J, 'GetNumDisplayedMounts') and fn(J, 'GetDisplayedMountID') and fn(J, 'Pickup')) then return false, 'this client has no mount journal' end
        local okN, n = pcall(J.GetNumDisplayedMounts)
        for i = 1, okN and n or 0 do
            local ok, id = pcall(J.GetDisplayedMountID, i)
            if ok and id == e.id then pcall(J.Pickup, i); break end
        end
        return cursor() ~= nil, 'mount not shown in the mount journal (filters?)'
    end
    return false, 'this kind of button cannot be placed by an addon'
end
local function place(slot)
    if type(PlaceAction) == 'function' then pcall(PlaceAction, slot)
    elseif fn(C_ActionBar, 'PutActionInSlot') then pcall(C_ActionBar.PutActionInSlot, slot) end
    clearCursor()                                          -- what was on the slot before
end
local function empty(slot)
    if not hasAction(slot) then return end
    if type(PickupAction) == 'function' then pcall(PickupAction, slot) end
    clearCursor()
end

S.AddCategory({
    id = 'actions', name = 'Action bars', default = true, reload = 'no',
    server = 'Kept by the server for each character; the game has no setting to keep them local.',
    Support = function()
        if type(GetActionInfo) ~= 'function' or not (PlaceAction or fn(C_ActionBar, 'PutActionInSlot')) or type(PickupAction) ~= 'function' then
            return 'none', 'This client does not let addons place actions.'
        end
        return 'ok'
    end,
    Limits = function() return {
        'Spells, items, macros, equipment sets, pets and mounts, and which buttons are empty.',
        'Spells this character does not know and items not in your bags are skipped (shown after applying).',
        'A macro missing on this device is made from the profile (Undo deletes it again).',
        'Flyouts and other special buttons are left as they are.',
        'Only out of combat. No /reload needed.',
    } end,
    Capture = function()
        local slots = {}
        for slot = 1, A.MAX_SLOT do slots[slot] = A.Entry(slot) end
        return {slots = slots}
    end,
    Diff = function(saved, cur)
        local lines, n = {}, 0
        for slot = 1, A.MAX_SLOT do
            local want, have = saved.slots[slot], cur.slots[slot]
            if not A.Same(want, have) then
                n = n + 1
                if n <= 40 then
                    local text = ('%s: %s → %s'):format(A.SlotText(slot), A.Text(have), A.Text(want))
                    if want and want.unsupported then text = text .. ' (cannot be placed: left as it is)' end
                    lines[#lines + 1] = text
                end
            elseif want and want.t == 'macro' and have and want.body and have.body and want.body ~= have.body then
                if #lines < 40 then lines[#lines + 1] = ('%s: macro "%s" differs on this device (the macro itself is not changed).'):format(A.SlotText(slot), want.name) end
            end
        end
        more(lines, n, 40)
        return lines, n
    end,
    Apply = function(saved, run)
        local steps, n = {}, 0
        run.why = run.why or {}
        for slot = 1, A.MAX_SLOT do
            local want = saved.slots[slot]
            if not A.Same(want, A.Entry(slot)) then
                if want and want.unsupported then
                    run.notes[#run.notes + 1] = ('%s: %s cannot be placed by an addon: left as it is.'):format(A.SlotText(slot), A.Text(want))
                else
                    n = n + 1
                    steps[#steps + 1] = function()
                        if want == nil then empty(slot); return end
                        local ok, why = pickup(want, run)
                        if ok then place(slot) else clearCursor(); run.why[slot] = why end
                    end
                end
            end
        end
        return steps, {count = n}
    end,
    Verify = function(saved, cur, run)
        local lines, n = {}, 0
        for slot = 1, A.MAX_SLOT do
            local want = saved.slots[slot]
            if not (want and want.unsupported) and not A.Same(want, cur and cur.slots[slot]) then
                n = n + 1
                if n <= 20 then
                    local why = run and run.why and run.why[slot]
                    lines[#lines + 1] = ('%s: %s not placed%s.'):format(A.SlotText(slot), A.Text(want), why and (' (' .. why .. ')') or '')
                end
            end
        end
        more(lines, n, 20)
        return lines
    end,
})

---------------------------------------------------------------------------------------------
-- Key bindings: every key and what it does, in the set this character uses now (account-wide or
-- character-specific: Options -> Keybindings -> Character Specific Keybindings). Saved with
-- SaveBindings into that same set; the set itself is never switched.
---------------------------------------------------------------------------------------------
local B = {}
S.Bindings = B
local MODS = {'', 'SHIFT-', 'CTRL-', 'ALT-', 'CTRL-SHIFT-', 'ALT-SHIFT-', 'ALT-CTRL-', 'ALT-CTRL-SHIFT-'}
local BASE = {}
do
    for c in ('ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789'):gmatch('.') do BASE[#BASE + 1] = c end
    for i = 1, 12 do BASE[#BASE + 1] = 'F' .. i end
    for i = 0, 9 do BASE[#BASE + 1] = 'NUMPAD' .. i end
    for i = 1, 15 do BASE[#BASE + 1] = 'BUTTON' .. i end
    for _, k in ipairs({'NUMPADPLUS', 'NUMPADMINUS', 'NUMPADMULTIPLY', 'NUMPADDIVIDE', 'NUMPADDECIMAL', 'ENTER', 'NUMPADENTER',
            'MOUSEWHEELUP', 'MOUSEWHEELDOWN', '`', '-', '=', '[', ']', '\\', ';', "'", ',', '.', '/', 'SPACE', 'TAB', 'ESCAPE',
            'BACKSPACE', 'INSERT', 'DELETE', 'HOME', 'END', 'PAGEUP', 'PAGEDOWN', 'UP', 'DOWN', 'LEFT', 'RIGHT', 'PRINTSCREEN',
            'NUMLOCK', 'CAPSLOCK', 'PAD1', 'PAD2', 'PAD3', 'PAD4', 'PAD5', 'PAD6', 'PADDUP', 'PADDDOWN', 'PADDLEFT', 'PADDRIGHT',
            'PADLSHOULDER', 'PADRSHOULDER', 'PADLTRIGGER', 'PADRTRIGGER', 'PADLSTICK', 'PADRSTICK', 'PADFORWARD', 'PADBACK',
            'PADPADDLE1', 'PADPADDLE2', 'PADPADDLE3', 'PADPADDLE4'}) do BASE[#BASE + 1] = k end
end
B.MODS, B.BASE = MODS, BASE
local SET_NAME = {[1] = 'Account', [2] = 'Character'}
function B.Set()
    local ok, v = call(GetCurrentBindingSet)
    return ok and tonumber(v) or nil
end
function B.SetName(v) return SET_NAME[v] or 'Unknown' end
local function action(key)
    local ok, v = call(GetBindingAction, key)
    return ok and readable(v) and type(v) == 'string' and v ~= '' and v ~= 'NONE' and v or nil
end
function B.Capture()
    local keys = {}
    local okN, n = call(GetNumBindings)
    for i = 1, okN and tonumber(n) or 0 do
        local res = {pcall(GetBinding, i)}
        if res[1] then
            for j = 4, #res do
                local k = res[j]
                if type(k) == 'string' and k ~= '' and readable(k) then keys[k] = action(k) end
            end
        end
    end
    for _, m in ipairs(MODS) do
        for _, b in ipairs(BASE) do
            local k = m .. b
            if keys[k] == nil then keys[k] = action(k) end
        end
    end
    return {set = B.Set(), keys = keys}
end
function B.Changes(saved, cur)
    local out = {}
    for k, a in pairs(saved.keys) do if cur.keys[k] ~= a then out[#out + 1] = {key = k, from = cur.keys[k], to = a} end end
    for k, a in pairs(cur.keys) do if saved.keys[k] == nil then out[#out + 1] = {key = k, from = a} end end
    table.sort(out, function(x, y) return x.key < y.key end)
    return out
end

S.AddCategory({
    id = 'bindings', name = 'Keybinds', default = true, reload = 'no',
    server = 'On the server when synchronizeBindings is 1 (the server copy is loaded at login); local when it is 0.',
    Support = function()
        for _, f in ipairs({'GetBinding', 'GetNumBindings', 'GetBindingAction', 'SetBinding', 'SaveBindings', 'GetCurrentBindingSet'}) do
            if type(_G[f]) ~= 'function' then return 'none', 'This client has no ' .. f .. '.' end
        end
        return 'ok'
    end,
    Limits = function() return {
        'Every key: game actions, action buttons, addon keys (CLICK...), spells, items and macros bound to keys.',
        ('Written into the set this character uses now: %s. The set is never switched (switching to account keys would erase character keys).'):format(B.SetName(B.Set())),
        'With synchronizeBindings 1 the game also sends them to the server.',
        'Only out of combat. No /reload needed.',
    } end,
    Capture = B.Capture,
    Diff = function(saved, cur)
        local lines = {}
        if saved.set and cur.set and saved.set ~= cur.set then
            lines[#lines + 1] = ('Saved from the %s set; this character uses the %s set: the keys go into the %s set.'):format(B.SetName(saved.set), B.SetName(cur.set), B.SetName(cur.set))
        end
        local ch = B.Changes(saved, cur)
        for i, c in ipairs(ch) do
            if i > 40 then break end
            lines[#lines + 1] = ('%s: %s → %s'):format(c.key, c.from or 'unbound', c.to or 'unbound')
        end
        more(lines, #ch, 40)
        return lines, #ch
    end,
    Apply = function(saved, run)
        local steps = {}
        local ch = B.Changes(saved, B.Capture())
        for _, c in ipairs(ch) do
            steps[#steps + 1] = function()
                if c.to then SetBinding(c.key, c.to) else SetBinding(c.key, nil) end
            end
        end
        if #ch > 0 then
            steps[#steps + 1] = function()
                local set = B.Set()
                if set == 1 or set == 2 then SaveBindings(set) end
            end
        end
        return steps, {count = #ch}
    end,
    Verify = function(saved, cur)
        local lines = {}
        local ch = B.Changes(saved, cur or {keys = {}})
        for i, c in ipairs(ch) do
            if i > 20 then break end
            lines[#lines + 1] = ('%s is %s, not %s.'):format(c.key, c.from or 'unbound', c.to or 'unbound')
        end
        more(lines, #ch, 20)
        return lines
    end,
})

---------------------------------------------------------------------------------------------
-- Edit Mode: which layout is active. The layouts themselves (account-wide and character ones)
-- are made in Edit Mode; Switcher only selects one by name. Writing a layout's content from an
-- addon (C_EditMode.SaveLayouts) can taint the Edit Mode frames, so it is not done: the profile
-- keeps the layout's export string for Edit Mode -> Import instead.
---------------------------------------------------------------------------------------------
local E = {}
S.EditMode = E
-- {layouts = {{name, type}...}, active = index}: the indexes the client uses (presets first).
function E.Layouts()
    local frame = EditModeManagerFrame
    if type(frame) == 'table' and type(frame.layoutInfo) == 'table' and type(frame.layoutInfo.layouts) == 'table' then
        return frame.layoutInfo.layouts, frame.layoutInfo.activeLayout
    end
    if not fn(C_EditMode, 'GetLayouts') then return nil end
    local ok, info = pcall(C_EditMode.GetLayouts)
    if not ok or type(info) ~= 'table' then return nil end
    local list = {}
    local M = EditModePresetLayoutManager
    if type(M) == 'table' and type(M.GetCopyOfPresetLayouts) == 'function' then
        local okP, presets = pcall(M.GetCopyOfPresetLayouts, M)
        if okP and type(presets) == 'table' then for _, l in ipairs(presets) do list[#list + 1] = l end end
    end
    for _, l in ipairs(info.layouts or {}) do list[#list + 1] = l end
    return list, info.activeLayout
end
function E.Find(name, kind)
    local list = E.Layouts()
    for i, l in ipairs(list or {}) do
        if l.layoutName == name and (kind == nil or l.layoutType == kind) then return i end
    end
    for i, l in ipairs(list or {}) do if l.layoutName == name then return i end end
end
local PRESET = 0
S.AddCategory({
    id = 'editmode', name = 'Edit Mode layout', default = true, reload = 'no',
    server = 'Layouts and the active one are kept by the server (account and character) unless synchronizeSettings is 0.',
    Support = function()
        if not (fn(C_EditMode, 'GetLayouts') and fn(C_EditMode, 'SetActiveLayout')) then return 'none', 'This client has no Edit Mode API.' end
        return 'partial', 'Selects the layout by name; does not change what a layout contains.'
    end,
    Limits = function() return {
        'Selects the active Edit Mode layout by its name (account or character layout, or a preset).',
        'What a layout contains is not written by Switcher (that can break Edit Mode for addons).',
        'Layout missing on this device? In Edit Mode: Layout menu -> Import, with the string from /switcher layout.',
        'Only out of combat and not while Edit Mode is open. No /reload needed.',
    } end,
    Capture = function()
        local list, active = E.Layouts()
        local l = list and active and list[active]
        if type(l) ~= 'table' then return nil, 'Edit Mode layouts are not loaded yet.' end
        local snap = {name = l.layoutName, type = l.layoutType}
        if l.layoutType ~= PRESET and fn(C_EditMode, 'ConvertLayoutInfoToString') then
            local ok, s = pcall(C_EditMode.ConvertLayoutInfoToString, l)
            if ok and type(s) == 'string' then snap.export = s end
        end
        return snap
    end,
    Diff = function(saved, cur)
        if saved.name == cur.name and (saved.type == nil or saved.type == cur.type) then return {}, 0 end
        local line = ('Active layout: %s → %s'):format(tostring(cur.name), tostring(saved.name))
        if not E.Find(saved.name, saved.type) then line = line .. ' (not on this device: import it first, /switcher layout)' end
        return {line}, 1
    end,
    Apply = function(saved, run)
        return {function()
            if type(EditModeManagerFrame) == 'table' and type(EditModeManagerFrame.IsShown) == 'function' and EditModeManagerFrame:IsShown() then
                run.notes[#run.notes + 1] = 'Edit Mode is open: the layout was not switched. Close it and apply again.'
                return
            end
            local i = E.Find(saved.name, saved.type)
            if i then C_EditMode.SetActiveLayout(i) end
        end}, {count = 1}
    end,
    Verify = function(saved, cur)
        if cur and cur.name == saved.name then return {} end
        if not E.Find(saved.name, saved.type) then
            return {('Layout "%s" is not on this device: Edit Mode, Layout menu -> Import (string: /switcher layout).'):format(tostring(saved.name))}
        end
        return {('Layout "%s" is not active.'):format(tostring(saved.name))}
    end,
})

---------------------------------------------------------------------------------------------
-- Interface settings: a short list of CVars that differ between a laptop and a handheld. Only
-- public ones: a CVar the client marks secure, read-only or locked is never written. Where the
-- game keeps each (server account / server character / this installation) comes from
-- C_CVar.GetCVarInfo and is shown in the preview.
---------------------------------------------------------------------------------------------
local C = {LIST = {
    {'useUiScale', 'Use UI scale'}, {'uiScale', 'UI scale'}, {'cameraDistanceMaxZoomFactor', 'Max camera distance'},
    {'mouseSpeed', 'Mouse speed'}, {'cameraYawMoveSpeed', 'Camera turn speed'}, {'cameraPitchMoveSpeed', 'Camera pitch speed'},
    {'autoLootDefault', 'Auto loot'}, {'softTargetEnemy', 'Soft target: enemies'}, {'softTargetInteract', 'Soft target: interact'},
    {'ActionButtonUseKeyDown', 'Cast on key down'}, {'autoSelfCast', 'Auto self cast'}, {'lockActionBars', 'Lock action bars'},
    {'countdownForCooldowns', 'Cooldown numbers'}, {'enableFloatingCombatText', 'Floating combat text'},
    {'chatBubbles', 'Chat bubbles'}, {'chatStyle', 'Chat style'}, {'whisperMode', 'New whispers'},
    {'showTargetOfTarget', 'Target of target'}, {'statusText', 'Status text'}, {'statusTextDisplay', 'Status text display'},
    {'nameplateShowEnemies', 'Enemy nameplates'}, {'nameplateShowFriends', 'Friendly nameplates'},
    {'nameplateMaxDistance', 'Nameplate distance'}, {'AutoPushSpellToActionBar', 'New spells on bars'},
}}
S.CVars = C
C.LABEL = {}
for _, e in ipairs(C.LIST) do C.LABEL[e[1]] = e[2] end
function C.Info(name)
    if not fn(C_CVar, 'GetCVarInfo') then return nil end
    local ok, v, def, srvAcc, srvChar, locked, secure, ro = pcall(C_CVar.GetCVarInfo, name)
    if not ok or v == nil or not readable(v) then return nil end
    return {value = v, account = srvAcc and true or false, character = srvChar and true or false,
        writable = not (locked or secure or ro)}
end
local function where(i)
    if not i then return '' end
    if i.character then return 'server, character' elseif i.account then return 'server, account' end
    return 'this device'
end
C.Where = where
local function sameValue(a, b)
    if a == b then return true end
    local x, y = tonumber(a), tonumber(b)
    return x ~= nil and y ~= nil and math.abs(x - y) < 1e-4
end
S.AddCategory({
    id = 'cvars', name = 'Interface settings', default = false, reload = 'maybe',
    server = 'Per setting: the game reports whether the server keeps it (account or character) or this installation.',
    Support = function()
        if not (fn(C_CVar, 'GetCVarInfo') and fn(C_CVar, 'SetCVar')) then return 'none', 'This client has no C_CVar.' end
        return 'ok'
    end,
    Limits = function() return {
        'A fixed list: UI scale, camera, mouse, auto loot, soft target, casting, chat, nameplates and a few more.',
        'Settings the client marks secure or read-only are never written; graphics and sound are not touched.',
        'Most take effect at once; a few look right only after /reload.',
        'Only out of combat.',
    } end,
    Capture = function()
        local values, from = {}, {}
        for _, e in ipairs(C.LIST) do
            local i = C.Info(e[1])
            if i and i.writable then values[e[1]] = i.value; from[e[1]] = where(i) end
        end
        return {values = values, from = from}
    end,
    Diff = function(saved, cur)
        local lines, n = {}, 0
        for _, e in ipairs(C.LIST) do
            local want, have = saved.values[e[1]], cur.values[e[1]]
            if want ~= nil and not sameValue(want, have) then
                n = n + 1
                lines[#lines + 1] = ('%s: %s → %s%s'):format(e[2], tostring(have or '?'), tostring(want),
                    cur.from[e[1]] and (' (' .. cur.from[e[1]] .. ')') or ' (not in this client)')
            end
        end
        return lines, n
    end,
    Apply = function(saved, run)
        local steps = {}
        for _, e in ipairs(C.LIST) do
            local name, want = e[1], saved.values[e[1]]
            local i = C.Info(name)
            if want ~= nil and i and i.writable and not sameValue(want, i.value) then
                steps[#steps + 1] = function() C_CVar.SetCVar(name, want) end
            end
        end
        return steps, {count = #steps}
    end,
    Verify = function(saved, cur)
        local lines = {}
        for _, e in ipairs(C.LIST) do
            local want, have = saved.values[e[1]], cur and cur.values[e[1]]
            if want ~= nil and not sameValue(want, have) then
                lines[#lines + 1] = ('%s is %s, not %s%s.'):format(e[2], tostring(have or '?'), tostring(want), have == nil and ' (not in this client or protected)' or '')
            end
        end
        return lines
    end,
})

---------------------------------------------------------------------------------------------
-- EllesmereUI: its active profile (bars, frames, layout of its modules), through its public
-- functions (EllesmereUI.GetActiveProfileName / GetProfileList / SwitchProfile / RefreshAllAddons).
-- Its data stays in its own SavedVariables; Switcher only chooses which of its profiles is active.
---------------------------------------------------------------------------------------------
local U = {}
S.EUI = U
function U.Api()
    local E = _G.EllesmereUI
    if fn(E, 'SwitchProfile') and fn(E, 'GetActiveProfileName') and fn(E, 'GetProfileList') then return E end
end
function U.Exists(name)
    local E = U.Api()
    if not E then return false end
    local ok, _, profiles = pcall(E.GetProfileList)
    return ok and type(profiles) == 'table' and profiles[name] ~= nil, ok and profiles
end
S.AddCategory({
    id = 'eui', name = 'EllesmereUI profile', default = false, reload = 'maybe',
    server = 'Kept only on this installation (EllesmereUI SavedVariables); the server never changes it.',
    Support = function()
        if not U.Api() then return 'none', 'EllesmereUI is not loaded.' end
        return 'ok'
    end,
    Limits = function() return {
        'Selects which EllesmereUI profile is active (its bars, frames and their places).',
        'The profiles themselves are made in EllesmereUI; Switcher does not change their content.',
        'EllesmereUI asks for /reload when the new profile changes fonts, skins or style.',
    } end,
    Capture = function()
        local E = U.Api()
        local ok, name = pcall(E.GetActiveProfileName)
        if not ok or type(name) ~= 'string' then return nil, 'EllesmereUI did not report its profile.' end
        return {profile = name}
    end,
    Diff = function(saved, cur)
        if saved.profile == cur.profile then return {}, 0 end
        local line = ('EllesmereUI profile: %s → %s'):format(cur.profile, saved.profile)
        if not U.Exists(saved.profile) then line = line .. ' (missing in EllesmereUI here)' end
        return {line}, 1
    end,
    Apply = function(saved, run)
        return {function()
            local E = U.Api()
            local exists, profiles = U.Exists(saved.profile)
            if not (E and exists) then
                run.notes[#run.notes + 1] = ('EllesmereUI has no profile "%s" here: not switched.'):format(saved.profile)
                return
            end
            local reload = false
            for _, f in ipairs({'ProfileChangesFont', 'ProfileChangesWindowSkins', 'ProfileChangesStyle'}) do
                if fn(E, f) then
                    local ok, v = pcall(E[f], profiles[saved.profile])
                    if ok and v then reload = true end
                end
            end
            E.SwitchProfile(saved.profile)
            if fn(E, 'RefreshAllAddons') then pcall(E.RefreshAllAddons, true) end
            if reload then run.reload.eui = true end
        end}, {count = 1}
    end,
    Verify = function(saved, cur)
        if cur and cur.profile == saved.profile then return {} end
        return {('EllesmereUI profile is %s, not %s.'):format(cur and cur.profile or '?', saved.profile)}
    end,
})

---------------------------------------------------------------------------------------------
-- Server sync of this installation (read only: Switcher never changes these).
---------------------------------------------------------------------------------------------
S.SYNC = {
    {'synchronizeBindings', 'Keybinds'}, {'synchronizeMacros', 'Macros'},
    {'synchronizeSettings', 'Settings'}, {'synchronizeConfig', 'Config'},
}
function S.SyncState()
    local out = {}
    for _, e in ipairs(S.SYNC) do
        local v
        if fn(C_CVar, 'GetCVar') then local ok, x = pcall(C_CVar.GetCVar, e[1]); if ok and readable(x) then v = x end end
        if v == nil and type(GetCVar) == 'function' then local ok, x = pcall(GetCVar, e[1]); if ok and readable(x) then v = x end end
        out[#out + 1] = {cvar = e[1], label = e[2], value = v}
    end
    return out
end
