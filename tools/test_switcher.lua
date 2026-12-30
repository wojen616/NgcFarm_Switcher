-- Tests for NgcFarm_Switcher with a mocked WoW API (action bars, macros, cursor, bindings, Edit Mode,
-- CVars, EllesmereUI, combat, events, timers) and a mocked NgcFarm module API.
-- Run: python3 -m unittest tools/test_switcher.py   (Lua 5.1 through lupa, from the repository root)
local noop = function() end
local F = {}
local FM = {__index = function(_, k) return F[k] or (type(k) == 'string' and k:match('^%u') and noop) or nil end}
function F:SetScript(k, v) self.scripts[k] = v end
function F:GetScript(k) return self.scripts[k] end
function F:HookScript(k, v)
    local old = self.scripts[k]
    self.scripts[k] = function(...) if old then old(...) end v(...) end
end
function F:RegisterEvent(e) self.events[e] = true end
function F:SetText(t) self.text = t end
function F:GetText() return self.text or '' end
function F:SetChecked(v) self.checked = v end
function F:GetChecked() return self.checked end
function F:SetEnabled(v) self.enabledFlag = v end
function F:IsVisible() return self.visible ~= false end
function F:IsShown() return self.shown end
function F:Show() self.shown = true end
function F:Hide() self.shown = false end
function F:HasFocus() return false end
function F:CreateTexture() return CreateFrame('Texture', nil, self) end
function F:CreateFontString() return CreateFrame('FontString', nil, self) end
function F:Click() local s = self.scripts.OnClick; if s then s(self) end end
local ALL = {}
function CreateFrame(kind, name, parent)
    local f = setmetatable({kind = kind, parent = parent, scripts = {}, events = {}, shown = true}, FM)
    if name then _G[name] = f end
    ALL[#ALL + 1] = f
    return f
end
UIParent = CreateFrame('Frame', 'UIParent')
GameTooltip = CreateFrame('GameTooltip', 'GameTooltip')
UISpecialFrames = {}
local chat = {}
DEFAULT_CHAT_FRAME = {AddMessage = function(_, m) chat[#chat + 1] = m end}
local function chatHas(p) for _, m in ipairs(chat) do if m:find(p, 1, true) then return true end end return false end
local clock = 100
function GetTime() return clock end
function time() return 1797000000 + math.floor(clock) end
function date(fmt, t) return os.date(fmt, t) end
local timers = {}
C_Timer = {After = function(d, fn) timers[#timers + 1] = {at = clock + d, fn = fn} end}
local function flush(n, step)
    for _ = 1, n or 400 do
        if #timers == 0 then return end
        clock = clock + (step or .1)
        local due = {}
        for i = #timers, 1, -1 do if timers[i].at <= clock then due[#due + 1] = table.remove(timers, i) end end
        for i = #due, 1, -1 do due[i].fn() end
    end
end
local function advance(sec) local target = clock + sec; while clock < target do flush(1, .1); if #timers == 0 then clock = clock + .1 end end end
function UnitName() return 'Ada' end
function UnitFullName() return 'Ada', 'Tester' end
function GetNormalizedRealmName() return '' end
function GetRealmName() return '' end
local combat = false
function InCombatLockdown() return combat end
SlashCmdList = {}
function ReloadUI() end

-- spells, items, bags --------------------------------------------------------------------
local SPELLS = {[133] = 'Fireball', [116] = 'Frostbolt', [118] = 'Polymorph', [999] = 'Unknown Spell'}
local KNOWN = {[133] = true, [116] = true, [118] = true}
local ITEMS = {[6948] = 'Hearthstone', [159] = 'Refreshing Spring Water', [2589] = 'Linen Cloth'}
local BAGS = {[6948] = 1, [159] = 20}
C_Spell = {GetSpellName = function(id) return SPELLS[id] end, GetSpellSubtext = function() return nil end}
C_Item = {GetItemNameByID = function(id) return ITEMS[id] end}

-- macros: {name, icon, body}; 1..120 account, 121..150 character
local MACROS = {}
Constants = {MacroConsts = {MAX_ACCOUNT_MACROS = 120, MAX_CHARACTER_MACROS = 30}}
local function macroList()
    local idx = {}
    for i in pairs(MACROS) do idx[#idx + 1] = i end
    table.sort(idx)
    return idx
end
function GetMacroIndexByName(name) for i, m in pairs(MACROS) do if m.name == name then return i end end return 0 end
function GetMacroInfo(i) local m = MACROS[i]; if m then return m.name, m.icon, m.body end end
function GetNumMacros()
    local a, c = 0, 0
    for i in pairs(MACROS) do if i > 120 then c = c + 1 else a = a + 1 end end
    return a, c
end
local made = 0
function CreateMacro(name, icon, body, perChar)
    local i = perChar and 121 or 1
    while MACROS[i] do i = i + 1 end
    MACROS[i] = {name = name, icon = icon, body = body}
    made = made + 1
    return i
end
function DeleteMacro(i) MACROS[i] = nil end

-- action slots + cursor ---------------------------------------------------------------------
local SLOTS = {}
local cursor
function HasAction(slot) if slot < 1 or slot > 180 then error('invalid slot') end return SLOTS[slot] ~= nil end
function GetActionInfo(slot)
    local a = SLOTS[slot]
    if not a then return nil end
    if a.t == 'macro' then return 'macro', GetMacroIndexByName(a.name), '' end
    return a.t, a.id, ''
end
function GetActionText(slot) local a = SLOTS[slot]; if a and a.t == 'macro' then return a.name end end
function GetCursorInfo() if cursor then return cursor.t, cursor.id end end
function ClearCursor() cursor = nil end
C_Spell.PickupSpell = function(id)
    if type(id) == 'string' then for k, v in pairs(SPELLS) do if v == id then id = k end end end
    if KNOWN[id] then cursor = {t = 'spell', id = id} end
end
C_Item.PickupItem = function(id) if BAGS[id] then cursor = {t = 'item', id = id} end end
function PickupMacro(i) local m = MACROS[i]; if m then cursor = {t = 'macro', name = m.name} end end
function PickupAction(slot) local a = SLOTS[slot]; SLOTS[slot] = nil; cursor = a end
function PlaceAction(slot)
    if combat then error('blocked in combat') end
    local old = SLOTS[slot]
    SLOTS[slot] = cursor
    cursor = old
end
C_ActionBar = {}

-- bindings ----------------------------------------------------------------------------------
local COMMANDS = {'MOVEFORWARD', 'ACTIONBUTTON1', 'ACTIONBUTTON2', 'MULTIACTIONBAR1BUTTON1', 'TOGGLEAUTORUN'}
local KEYS = {}
local bindingSet, savedSets = 1, {}
function GetNumBindings() return #COMMANDS end
function GetBinding(i)
    local cmd = COMMANDS[i]
    local keys = {}
    for k, a in pairs(KEYS) do if a == cmd then keys[#keys + 1] = k end end
    table.sort(keys)
    return cmd, 'HEADER', keys[1], keys[2]
end
function GetBindingAction(key) return KEYS[key] or '' end
function SetBinding(key, cmd)
    if combat then error('SetBinding in combat') end
    KEYS[key] = cmd
end
function SaveBindings(set) savedSets[#savedSets + 1] = set end
function GetCurrentBindingSet() return bindingSet end

-- Edit Mode ---------------------------------------------------------------------------------
local EM = {layouts = {{layoutName = 'Laptop', layoutType = 1, systems = {}}, {layoutName = 'Deck', layoutType = 1, systems = {}}}, active = 3}
EditModePresetLayoutManager = {GetCopyOfPresetLayouts = function()
    return {{layoutName = 'Modern', layoutType = 0, systems = {}}, {layoutName = 'Classic', layoutType = 0, systems = {}}}
end}
C_EditMode = {
    GetLayouts = function() return {layouts = EM.layouts, activeLayout = EM.active} end,
    SetActiveLayout = function(i) if combat then error('combat') end EM.active = i end,
    ConvertLayoutInfoToString = function(l) return 'EXPORT:' .. l.layoutName end,
}

-- CVars -------------------------------------------------------------------------------------
local CV = {useUiScale = '1', uiScale = '0.8', autoLootDefault = '1', chatBubbles = '1', nameplateShowEnemies = '1',
    synchronizeBindings = '0', synchronizeMacros = '1', synchronizeSettings = '0', synchronizeConfig = '0', softTargetEnemy = '1'}
local SERVER_ACC = {autoLootDefault = true}
local SECURE = {softTargetEnemy = true}
local cvarSets = 0
C_CVar = {
    GetCVar = function(n) return CV[n] end,
    GetCVarInfo = function(n)
        if CV[n] == nil then return nil end
        return CV[n], '0', SERVER_ACC[n] or false, false, false, SECURE[n] or false, false
    end,
    SetCVar = function(n, v)
        if SECURE[n] then error('secure cvar') end
        CV[n] = tostring(v); cvarSets = cvarSets + 1; return true
    end,
}

-- EllesmereUI -------------------------------------------------------------------------------
local euiActive, euiRefresh = 'Laptop', 0
EllesmereUI = {
    GetActiveProfileName = function() return euiActive end,
    GetProfileList = function() return {'Laptop', 'Deck'}, {Laptop = {}, Deck = {font = 'x'}} end,
    SwitchProfile = function(name) euiActive = name end,
    RefreshAllAddons = function() euiRefresh = euiRefresh + 1 end,
    ProfileChangesFont = function(p) return p and p.font ~= nil end,
}

-- NgcFarm module API ------------------------------------------------------------------------
local registered = {}
local page = CreateFrame('Frame', 'TestPage')
local built = false
NgcFarmAPI = {
    RegisterModule = function(info) registered[info.id] = info end,
    Open = function(id)
        local m = registered[id]
        if not m then return false end
        if not built then built = true; m.Build(page) end
        if m.OnShow then m.OnShow(page) end
        return true
    end,
}

-- load the addon ---------------------------------------------------------------------------
local ns = {}
for _, file in ipairs({'Core.lua', 'Categories.lua', 'UI.lua'}) do
    local chunk = assert(loadfile(file))
    chunk('NgcFarm_Switcher', ns)
end
local S = ns.S
local events = S._events
local function fire(e, ...) events.scripts.OnEvent(events, e, ...) end
fire('ADDON_LOADED', 'NgcFarm_Switcher')
fire('PLAYER_LOGIN')

-- test runner --------------------------------------------------------------------------------
local passed, total, failed = 0, 0, {}
local function test(name, fn)
    total = total + 1
    local ok, err = pcall(fn)
    if ok then passed = passed + 1 else failed[#failed + 1] = name .. ': ' .. tostring(err) end
end
local function eq(a, b, what) if a ~= b then error((what or '') .. ' expected ' .. tostring(b) .. ', got ' .. tostring(a), 2) end end
local function ok(v, what) if not v then error(what or 'expected true', 2) end end

local function setupLaptop()
    for k in pairs(SLOTS) do SLOTS[k] = nil end
    for k in pairs(MACROS) do MACROS[k] = nil end
    for k in pairs(KEYS) do KEYS[k] = nil end
    MACROS[1] = {name = 'Decurse', icon = 'icon1', body = '/cast Remove Curse'}
    SLOTS[1] = {t = 'spell', id = 133}
    SLOTS[2] = {t = 'spell', id = 116}
    SLOTS[3] = {t = 'item', id = 6948}
    SLOTS[4] = {t = 'macro', name = 'Decurse'}
    SLOTS[13] = {t = 'spell', id = 118}
    KEYS['1'] = 'ACTIONBUTTON1'; KEYS['2'] = 'ACTIONBUTTON2'; KEYS['W'] = 'MOVEFORWARD'; KEYS['Q'] = 'MULTIACTIONBAR1BUTTON1'
    KEYS['R'] = 'CLICK NgcFarmBuffButton:LeftButton'
    EM.active = 3
    CV.uiScale = '0.8'; CV.autoLootDefault = '1'
    euiActive = 'Laptop'
end

-- 1 ----------------------------------------------------------------------------------------
test('module registered + slash', function()
    ok(registered.switcher, 'registered')
    eq(registered.switcher.name, 'Switcher')
    ok(SlashCmdList.NGCFARMSWITCHER, 'slash')
    eq(SLASH_NGCFARMSWITCHER1, '/switcher')
    eq(#S.CATEGORIES, 5, 'categories')
end)

test('char key First-Surname', function() eq(S.CharKey(), 'Ada-Tester') end)

test('profiles: create, validate, duplicate, rename, delete, assign', function()
    local okc, n = S.CreateProfile('  Laptop ')
    ok(okc, n); eq(n, 'Laptop')
    local dup, why = S.CreateProfile('laptop')
    ok(not dup and why:find('already'), 'duplicate refused')
    ok(not S.CreateProfile(''), 'empty refused')
    ok(not S.CreateProfile(('x'):rep(40)), 'long refused')
    ok(not S.CreateProfile('a|b'), 'pipe refused')
    ok(S.CreateProfile('Steam Dek'))
    ok(S.RenameProfile('Steam Dek', 'Steam Deck'))
    ok(S.Profile('Steam Deck') and not S.Profile('Steam Dek'))
    ok(S.CreateProfile('Temp'))
    ok(S.Assign('Temp')); eq(S.Device(), 'Temp')
    ok(S.DeleteProfile('Temp')); eq(S.Device(), nil, 'assignment cleared with the profile')
    eq(#S.Profiles(), 2)
    ok(S.CategoryOn('Laptop', 'actions') and not S.CategoryOn('Laptop', 'cvars'), 'defaults: cvars off')
    ok(not S.Assign('Nope'))
end)

test('support of every category', function()
    for _, c in ipairs(S.CATEGORIES) do
        local s = S.Supported(c)
        ok(s ~= 'none', c.id .. ' supported in the mock')
    end
    eq(S.Supported(S.CATEGORY.editmode), 'partial')
end)

-- 2 save / preview --------------------------------------------------------------------------
test('save captures all supported categories', function()
    setupLaptop()
    local okS, got, missing = S.Save('Laptop')
    ok(okS, tostring(got))
    eq(#got, 5, 'categories saved'); eq(#missing, 0)
    local snap = S.Saved('Laptop').data
    eq(snap.actions.slots[1].t, 'spell'); eq(snap.actions.slots[4].name, 'Decurse'); eq(snap.actions.slots[4].body, '/cast Remove Curse')
    eq(snap.bindings.keys['R'], 'CLICK NgcFarmBuffButton:LeftButton', 'CLICK binding found by key scan')
    eq(snap.bindings.keys['Q'], 'MULTIACTIONBAR1BUTTON1')
    eq(snap.bindings.set, 1)
    eq(snap.editmode.name, 'Laptop'); eq(snap.editmode.export, 'EXPORT:Laptop')
    eq(snap.cvars.values.uiScale, '0.8'); eq(snap.cvars.values.softTargetEnemy, nil, 'secure CVar not saved')
    eq(snap.cvars.from.autoLootDefault, 'server, account')
    eq(snap.eui.profile, 'Laptop')
    local pv = S.Preview('Laptop')
    eq(pv.total, 0, 'nothing to change right after save')
end)

-- "logging in on the Deck" changed the server-side bars, keys, layout...
local function deckChanges()
    SLOTS[1] = {t = 'spell', id = 116}
    SLOTS[2] = nil
    SLOTS[3] = {t = 'item', id = 159}
    SLOTS[4] = nil
    SLOTS[25] = {t = 'spell', id = 133}
    SLOTS[13] = nil
    KEYS['Q'] = nil; KEYS['E'] = 'MULTIACTIONBAR1BUTTON1'; KEYS['R'] = nil
    EM.active = 4
    CV.uiScale = '1.1'
    euiActive = 'Deck'
end

test('preview lists the changes per category; switched-off category left out', function()
    deckChanges()
    S.SetCategory('Laptop', 'cvars', false)
    S.SetCategory('Laptop', 'eui', true)
    local pv = S.Preview('Laptop')
    local rows = {}
    for _, r in ipairs(pv.rows) do rows[r.cat.id] = r end
    eq(rows.actions.state, 'change'); eq(rows.actions.count, 6, 'slots 1,2,3,4,13,25')
    eq(rows.bindings.count, 3, 'Q, E, R')
    eq(rows.editmode.count, 1)
    eq(rows.cvars.state, 'off')
    eq(rows.eui.count, 1, 'eui ' .. tostring(rows.eui.state) .. ' ' .. tostring(rows.eui.why))
    eq(pv.total, 11)
    ok(rows.actions.lines[1]:find('Slot 1'), rows.actions.lines[1])
end)

-- 3 apply / verify / undo ----------------------------------------------------------------------
test('apply restores the selected categories and checks them', function()
    S.SetCategory('Laptop', 'cvars', true)
    savedSets = {}
    local result
    local okA, why = S.Apply('Laptop', {done = function(r) result = r end})
    ok(okA, why)
    flush()
    ok(result, 'finished')
    eq(result.failed, 0, table.concat(result.lines, ' | '))
    eq(SLOTS[1].id, 133); eq(SLOTS[2].id, 116); eq(SLOTS[3].id, 6948); eq(SLOTS[4].name, 'Decurse'); eq(SLOTS[13].id, 118)
    eq(SLOTS[25], nil, 'slot emptied')
    eq(KEYS['Q'], 'MULTIACTIONBAR1BUTTON1'); eq(KEYS['E'], nil); eq(KEYS['R'], 'CLICK NgcFarmBuffButton:LeftButton')
    eq(savedSets[1], 1, 'SaveBindings into the current (account) set')
    eq(EM.active, 3)
    eq(CV.uiScale, '0.8')
    eq(euiActive, 'Laptop'); ok(euiRefresh > 0, 'EUI refreshed')
    eq(cursor, nil, 'cursor left empty')
    local last = S.Char().last
    eq(last.profile, 'Laptop'); ok(last.ok)
    ok(S.CanUndo(), 'backup kept')
    eq(S.Preview('Laptop').total, 0)
end)

test('undo puts back the state from before the apply', function()
    local result
    ok(S.Undo(function(r) result = r end))
    flush()
    ok(result and result.undo, 'undo result')
    eq(SLOTS[1].id, 116); eq(SLOTS[25].id, 133); eq(SLOTS[3].id, 159)
    eq(KEYS['E'], 'MULTIACTIONBAR1BUTTON1'); eq(EM.active, 4); eq(CV.uiScale, '1.1'); eq(euiActive, 'Deck')
    ok(not S.CanUndo(), 'backup used up')
    ok(not S.Undo(), 'nothing more to undo')
end)

test('reload flag from EllesmereUI font change', function()
    euiActive = 'Laptop'
    local _ = S.Save('Steam Deck')
    euiActive = 'Laptop'
    -- profile Steam Deck has eui Laptop; make it want Deck (font -> reload)
    S.Saved('Steam Deck').data.eui.profile = 'Deck'
    local result
    ok(S.Apply('Steam Deck', {ids = {'eui'}, done = function(r) result = r end}))
    flush()
    ok(result and result.reload, 'reload needed')
    eq(euiActive, 'Deck')
    S.Undo(); flush()
    eq(euiActive, 'Laptop')
end)

test('missing macro is made from the profile; undo deletes it; unknown spell reported', function()
    setupLaptop()
    ok(S.Save('Laptop'))
    local snap = S.Saved('Laptop').data.actions
    snap.slots[5] = {t = 'spell', id = 999, name = 'Unknown Spell'}
    for k in pairs(MACROS) do MACROS[k] = nil end              -- this device has no macros
    SLOTS[4] = nil
    local result
    ok(S.Apply('Laptop', {ids = {'actions'}, done = function(r) result = r end}))
    flush()
    eq(SLOTS[4].name, 'Decurse', 'macro placed')
    ok(GetMacroIndexByName('Decurse') > 0, 'macro made')
    eq(result.failed, 1)
    ok(table.concat(result.lines, '|'):find('Unknown Spell not placed %(spell not known'), table.concat(result.lines, '|'))
    ok(table.concat(result.lines, '|'):find('was missing on this device'), 'note about the made macro')
    ok(S.Undo()); flush()
    eq(GetMacroIndexByName('Decurse'), 0, 'macro deleted again')
    eq(SLOTS[4], nil)
    snap.slots[5] = nil
end)

test('item not in bags is skipped and reported', function()
    setupLaptop(); ok(S.Save('Laptop'))
    BAGS[6948] = nil
    SLOTS[3] = nil
    local result
    ok(S.Apply('Laptop', {ids = {'actions'}, done = function(r) result = r end}))
    flush()
    eq(SLOTS[3], nil)
    ok(table.concat(result.lines, '|'):find('item not in your bags'), table.concat(result.lines, '|'))
    BAGS[6948] = 1
    S.Char().backup = nil
end)

test('unsupported slot type left as it is', function()
    setupLaptop(); ok(S.Save('Laptop'))
    S.Saved('Laptop').data.actions.slots[7] = {t = 'flyout', id = 3, unsupported = true}
    local pv = S.Preview('Laptop', {actions = true})
    ok(pv.rows[1].lines[1]:find('cannot be placed'), pv.rows[1].lines[1])
    local result
    ok(S.Apply('Laptop', {ids = {'actions'}, done = function(r) result = r end}))
    flush()
    eq(SLOTS[7], nil, 'nothing placed')
    eq(result.failed, 0)
    ok(table.concat(result.lines, '|'):find('left as it is'))
    S.Saved('Laptop').data.actions.slots[7] = nil
    S.Char().backup = nil
end)

test('nothing to change -> refused', function()
    setupLaptop(); ok(S.Save('Laptop'))
    local okA, why = S.Apply('Laptop')
    ok(not okA and why:find('Nothing to change'), why)
end)

test('secure CVar is never written', function()
    setupLaptop(); ok(S.Save('Laptop'))
    S.Saved('Laptop').data.cvars.values.softTargetEnemy = '0'
    local before = CV.softTargetEnemy
    S.Apply('Laptop', {ids = {'cvars'}})
    flush()
    eq(CV.softTargetEnemy, before)
    S.Saved('Laptop').data.cvars.values.softTargetEnemy = nil
    S.Char().backup = nil
end)

test('character keybind set: written into it, mismatch shown', function()
    setupLaptop(); ok(S.Save('Laptop'))
    bindingSet = 2
    KEYS['Q'] = nil
    savedSets = {}
    local pv = S.Preview('Laptop', {bindings = true})
    ok(pv.rows[2].lines[1]:find('Character set'), pv.rows[2].lines[1])
    S.Apply('Laptop', {ids = {'bindings'}}); flush()
    eq(savedSets[1], 2)
    eq(KEYS['Q'], 'MULTIACTIONBAR1BUTTON1')
    bindingSet = 1
    S.Char().backup = nil
end)

test('Edit Mode layout missing on this device', function()
    setupLaptop(); ok(S.Save('Laptop'))
    S.Saved('Laptop').data.editmode = {name = 'Handheld', type = 1, export = 'EXPORT:Handheld'}
    local pv = S.Preview('Laptop', {editmode = true})
    ok(pv.rows[3].lines[1]:find('not on this device'), pv.rows[3].lines[1])
    local result
    S.Apply('Laptop', {ids = {'editmode'}, done = function(r) result = r end}); flush()
    eq(EM.active, 3)
    eq(result.failed, 1)
    ok(result.lines[1]:find('Import'), result.lines[1])
    S.Char().backup = nil
    setupLaptop(); ok(S.Save('Laptop'))
end)

-- 4 combat -----------------------------------------------------------------------------------
test('in combat: apply waits for the fight to end', function()
    setupLaptop(); ok(S.Save('Laptop'))
    deckChanges()
    combat = true
    local result
    local okA, why = S.Apply('Laptop', {done = function(r) result = r end})
    ok(okA); eq(why, 'deferred')
    flush()
    eq(SLOTS[1].id, 116, 'nothing changed in combat')
    ok(chatHas('when the fight ends'))
    combat = false
    fire('PLAYER_REGEN_ENABLED')
    flush()
    ok(result and result.ok, result and table.concat(result.lines, '|') or 'no result')
    eq(SLOTS[1].id, 133)
    S.Char().backup = nil
end)

test('combat starting in the middle pauses the run and it goes on after', function()
    setupLaptop(); ok(S.Save('Laptop'))
    for s = 30, 60 do SLOTS[s] = {t = 'spell', id = 133} end     -- 31 slots to empty: several chunks
    local result
    ok(S.Apply('Laptop', {ids = {'actions'}, done = function(r) result = r end}))
    combat = true
    flush()
    ok(S.run and S.run.paused, 'paused')
    ok(SLOTS[60] ~= nil, 'not finished in combat')
    combat = false
    fire('PLAYER_REGEN_ENABLED')
    flush()
    ok(result and result.ok, 'finished after combat')
    eq(SLOTS[60], nil)
    S.Char().backup = nil
end)

-- 5 login ------------------------------------------------------------------------------------
local function resetLogin()
    S.login = {seen = {}, count = {}, start = clock, trace = {}}
    timers = {}
end
test('login: waits for spells and quiet, then asks (ask first on)', function()
    setupLaptop(); ok(S.Save('Laptop'))
    S.Assign('Laptop'); S.SetAuto(true); S.SetConfirm(true)
    deckChanges()
    resetLogin()
    fire('PLAYER_ENTERING_WORLD', true, false)
    advance(2)
    ok(not S.login.decided, 'waits for SPELLS_CHANGED')
    fire('SPELLS_CHANGED'); fire('UPDATE_BINDINGS'); fire('EDIT_MODE_LAYOUTS_UPDATED'); fire('ACTIONBAR_SLOT_CHANGED', 0)
    advance(1)
    ok(not S.login.decided, 'waits for quiet')
    advance(4)
    ok(S.login.decided, 'decided')
    ok(NgcFarmSwitcherAsk and NgcFarmSwitcherAsk:IsShown(), 'question shown')
    ok(NgcFarmSwitcherAsk.body.text:find('Action bars: 6 changes'), NgcFarmSwitcherAsk.body.text)
    eq(SLOTS[1].id, 116, 'nothing applied before the answer')
    local tr = S.DB().trace
    ok(#tr.events >= 4, 'trace kept'); ok(tr.decision:find('Asked'), tr.decision)
    NgcFarmSwitcherAsk.apply:Click()
    flush()
    eq(SLOTS[1].id, 133, 'applied after Apply')
    ok(S.Char().last.auto)
    S.Char().backup = nil
end)

test('login: ask first off applies directly; bindings signal not needed after 8 s', function()
    setupLaptop(); ok(S.Save('Laptop'))
    S.SetConfirm(false)
    deckChanges()
    resetLogin()
    fire('PLAYER_ENTERING_WORLD', true, false)
    fire('SPELLS_CHANGED')
    advance(5)
    ok(not S.login.decided, 'still waiting for bindings / Edit Mode')
    advance(6)
    flush()
    ok(S.login.decided)
    eq(SLOTS[1].id, 133)
    ok(chatHas('"Laptop" applied'))
    S.SetConfirm(true)
    S.Char().backup = nil
end)

test('login: nothing on /reload, nothing without a profile, nothing when auto is off', function()
    setupLaptop(); ok(S.Save('Laptop')); deckChanges()
    resetLogin()
    fire('PLAYER_ENTERING_WORLD', false, true)
    advance(40)
    eq(SLOTS[1].id, 116); ok(S.login.decision:find('reloaded'))
    S.Assign(nil)
    resetLogin(); fire('PLAYER_ENTERING_WORLD', true, false); fire('SPELLS_CHANGED'); advance(40)
    ok(S.login.decision:find('No profile'), S.login.decision); eq(SLOTS[1].id, 116)
    S.Assign('Laptop'); S.SetAuto(false)
    resetLogin(); fire('PLAYER_ENTERING_WORLD', true, false); fire('SPELLS_CHANGED'); advance(40)
    ok(S.login.decision:find('off'), S.login.decision); eq(SLOTS[1].id, 116)
    S.SetAuto(true)
end)

test('login: matches already -> nothing asked', function()
    setupLaptop(); ok(S.Save('Laptop'))
    NgcFarmSwitcherAsk:Hide()
    resetLogin(); fire('PLAYER_ENTERING_WORLD', true, false); fire('SPELLS_CHANGED'); advance(40)
    ok(S.login.decision:find('Matches'), S.login.decision)
    ok(not NgcFarmSwitcherAsk:IsShown())
end)

-- 6 sync state / UI --------------------------------------------------------------------------
test('server sync is read, never written', function()
    local st = S.SyncState()
    eq(st[1].cvar, 'synchronizeBindings'); eq(st[1].value, '0'); eq(st[2].value, '1')
    local device = S.Device()
    S.Assign(nil)
    local _, lines = S.UI.SyncTip()
    S.Assign(device)
    ok(lines[2]:find('No profile', 1, true), lines[2])
    ok(lines[4].more and lines[4][1]:find('synchronizeBindings 0', 1, true))
    ok(lines[5].more and lines[5][1]:find('synchronizeBindings 1', 1, true))
    local text = S.UI.SyncText()
    ok(text:find('Keybinds'), text)
    eq(CV.synchronizeBindings, '0')
end)

test('UI: page builds, buttons work', function()
    setupLaptop()
    ok(NgcFarmAPI.Open('switcher'))
    local P = S.UI.page
    ok(P and P.save and P.apply and P.undo and #P.cats == 5, 'page built')
    S.UI.selected = 'Laptop'
    P.save:Click()
    ok(P.msg.text:find('Saved to "Laptop"'), P.msg.text)
    deckChanges()
    P.preview:Click()
    ok(S.UI.lines[1]:find('Action bars'), S.UI.lines[1])
    eq(SLOTS[1].id, 116, 'preview changes nothing')
    P.apply:Click()
    flush()
    eq(SLOTS[1].id, 133)
    ok(P.msg.text:find('applied'), P.msg.text)
    P.undo:Click(); flush()
    eq(SLOTS[1].id, 116)
    P.nameBox:SetText('Steam Machine'); P.new:Click()
    ok(S.Profile('Steam Machine'))
    eq(S.UI.selected, 'Steam Machine')
    P.assign:Click(); eq(S.Device(), 'Steam Machine')
    P.delete:Click(); ok(S.Profile('Steam Machine'), 'first click only arms')
    P.delete:Click(); ok(not S.Profile('Steam Machine'), 'deleted'); eq(S.Device(), nil)
    S.Assign('Laptop')
    ok(P.device.text:find('Laptop'))
end)

test('slash: list, diag, layout, apply, use', function()
    setupLaptop(); ok(S.Save('Laptop'))
    chat = {}
    SlashCmdList.NGCFARMSWITCHER('list'); ok(chatHas('Laptop (this device)'))
    SlashCmdList.NGCFARMSWITCHER('diag'); ok(chatHas('Last login')); ok(chatHas('Keybind set'))
    S.UI.selected = 'Laptop'
    SlashCmdList.NGCFARMSWITCHER('layout'); ok(NgcFarmSwitcherLayout and NgcFarmSwitcherLayout.box.text == 'EXPORT:Laptop')
    SlashCmdList.NGCFARMSWITCHER('use Nope'); ok(chatHas('No profile "Nope"'))
    deckChanges()
    SlashCmdList.NGCFARMSWITCHER('apply Laptop'); flush()
    eq(SLOTS[1].id, 133)
end)

test('saved data survives a reload (cleaned DB keeps everything)', function()
    local db = NgcFarmSwitcherDB
    NgcFarmSwitcherDB = S.Copy(db)
    local again = S.DB()
    ok(again.profiles.Laptop and again.device == 'Laptop' and again.order[1] == 'Laptop')
    NgcFarmSwitcherDB.device = 'Gone'
    NgcFarmSwitcherDB.order = {'Gone', 'Laptop'}
    local copy = S.Copy(NgcFarmSwitcherDB)
    NgcFarmSwitcherDB = copy
    local d = S.DB()
    eq(d.device, nil, 'unknown device profile dropped'); eq(#d.order, 2)
end)

return passed, total, table.concat(failed, '\n')
