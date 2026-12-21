local addonName, ns = ...
-- NgcFarm_Switcher: an NgcFarm module (NgcFarm window -> Modules -> Switcher, or the module menu)
-- that keeps a separate set of game settings per DEVICE ("Laptop", "Steam Deck"...), so logging in
-- on one computer does not leave you with the layout made on another.
--  * Profiles are named by you. Each installation of the game (its own WTF folder) is assigned one
--    profile by you; the choice is kept in this module's SavedVariables (NgcFarmSwitcherDB, the file
--    WTF\Account\<account>\SavedVariables\NgcFarm_Switcher.lua), which only that installation reads.
--    The computer's name is never guessed.
--  * A profile holds, per character, what Save took from the game: action bars, key bindings, the
--    active Edit Mode layout, a short list of interface settings (CVars) and, when EllesmereUI is
--    installed, its active profile. Each category can be left out.
--  * At login (not after /reload), once the game has the character's data from the server, the
--    profile assigned to this device is applied: after asking (default) or directly. Never in combat:
--    then it waits until the fight ends. Before applying, the current state of the categories it
--    changes is copied (Undo puts it back).
--  * Only addon API that Blizzard allows out of combat is used. No game file is touched, and
--    synchronizeBindings / Config.wtf are never changed.
local S = {VERSION = '1.0.1'}
ns.S = S
_G.NgcFarmSwitcher = S

S.SETTLE = 3                 -- seconds without new data from the server before applying at login
S.WAIT_MAX = 30              -- seconds after entering the world: apply even if a signal never came
S.WAIT_SOFT = 8              -- seconds: stop waiting for bindings / Edit Mode signals
S.CHUNK = 12                 -- action slots changed per frame
S.NAME_MAX = 32

local function trim(s) return type(s) == 'string' and (s:gsub('^%s+', ''):gsub('%s+$', '')) or '' end
local function now() return GetTime and GetTime() or 0 end
local function stamp() return time and time() or 0 end
local function readable(v) return not (type(issecretvalue) == 'function' and issecretvalue(v)) end
S.Trim, S.Now, S.Stamp, S.Readable = trim, now, stamp, readable
local function say(msg)
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage('|cffd9a06bSwitcher|r: ' .. msg) end
end
S.Say = say
local function later(delay, fn)
    if C_Timer and C_Timer.After then C_Timer.After(delay, fn) else fn() end
end
S.Later = later
function S.InCombat() return type(InCombatLockdown) == 'function' and InCombatLockdown() and true or false end
function S.Copy(v)
    if type(v) ~= 'table' then return v end
    local t = {}
    for k, x in pairs(v) do t[k] = S.Copy(x) end
    return t
end

-- Listeners (page, dialog): what = 'profiles', 'settings', 'state', 'result'.
local listeners = {}
function S.OnChange(fn) listeners[#listeners + 1] = fn end
function S.Notify(what)
    for _, fn in ipairs(listeners) do
        local ok, err = pcall(fn, what)
        if not ok then say('|cffff5555' .. tostring(err) .. '|r') end
    end
end

---------------------------------------------------------------------------------------------
-- Who is logged in: "First-Surname" on WoW Forever (no realms), "Name-Realm" elsewhere; the same
-- key as NgcFarm_Mailer and NgcFarm_Restocker.
---------------------------------------------------------------------------------------------
local function realm()
    local r = GetNormalizedRealmName and GetNormalizedRealmName()
    if type(r) ~= 'string' or r == '' then r = GetRealmName and GetRealmName() end
    return ((type(r) == 'string' and r or ''):gsub('%s+', ''))
end
function S.CharKey()
    local name = UnitName and UnitName('player')
    if type(name) ~= 'string' or name == '' or name == UNKNOWNOBJECT then return nil end
    local first, second = name, nil
    if name:find(' ') then first, second = name:match('^(%S+)%s+(.+)$') end
    local function take(s) if not second and type(s) == 'string' and trim(s) ~= '' then second = trim(s) end end
    if UnitFullName then local _, s = UnitFullName('player'); take(s) end
    if UnitName then local _, s = UnitName('player'); take(s) end
    local r = realm()
    if second then second = second:gsub('%s+', '') end
    if second == '' or (second and second:lower() == r:lower()) then second = nil end
    return second and (first .. '-' .. second) or (first .. '-' .. r)
end

---------------------------------------------------------------------------------------------
-- Saved data: NgcFarmSwitcherDB (this installation only)
--   device = profile name assigned to this installation (nil: none)
--   auto = apply at login (on), confirm = ask first (on)
--   profiles[name] = {created, categories = {id = true/false}, chars[charKey] = {savedAt, data = {id = snapshot}}}
--   order = {names}
--   chars[charKey] = {last = {profile, at, auto, ok, changed, failed, reload, lines}, backup = {...}, check = {...}}
--   trace = the last login: {at, events = {{e, t}...}, decision}
---------------------------------------------------------------------------------------------
local cleaned = setmetatable({}, {__mode = 'k'})
function S.DB()
    if type(NgcFarmSwitcherDB) ~= 'table' then NgcFarmSwitcherDB = {} end
    local db = NgcFarmSwitcherDB
    if cleaned[db] then return db end
    if type(db.profiles) ~= 'table' then db.profiles = {} end
    if type(db.chars) ~= 'table' then db.chars = {} end
    db.auto = db.auto ~= false
    db.confirm = db.confirm ~= false
    local order, seen = {}, {}
    for _, name in ipairs(type(db.order) == 'table' and db.order or {}) do
        if type(name) == 'string' and type(db.profiles[name]) == 'table' and not seen[name] then order[#order + 1] = name; seen[name] = true end
    end
    for name, p in pairs(db.profiles) do
        if type(name) ~= 'string' or type(p) ~= 'table' then db.profiles[name] = nil
        else
            if type(p.chars) ~= 'table' then p.chars = {} end
            if type(p.categories) ~= 'table' then p.categories = {} end
            if not seen[name] then order[#order + 1] = name; seen[name] = true end
        end
    end
    db.order = order
    if db.device ~= nil and not db.profiles[db.device] then db.device = nil end
    db.version = 1
    cleaned[db] = true
    return db
end
function S.Char(key)
    key = key or S.CharKey()
    if not key then return {} end
    local db = S.DB()
    if type(db.chars[key]) ~= 'table' then db.chars[key] = {} end
    return db.chars[key]
end

function S.Profiles() return S.DB().order end
function S.Profile(name) return type(name) == 'string' and S.DB().profiles[name] or nil end
function S.Device() return S.DB().device end
function S.AutoOn() return S.DB().auto end
function S.ConfirmOn() return S.DB().confirm end
function S.SetAuto(v) S.DB().auto = v and true or false; S.Notify('settings') end
function S.SetConfirm(v) S.DB().confirm = v and true or false; S.Notify('settings') end

function S.ValidName(name)
    name = trim(name)
    if name == '' then return nil, 'Type a name for the profile.' end
    if #name > S.NAME_MAX then return nil, ('A name has at most %d characters.'):format(S.NAME_MAX) end
    if name:find('[|%c]') then return nil, 'A name cannot contain | or control characters.' end
    return name
end
function S.CreateProfile(name)
    local n, why = S.ValidName(name)
    if not n then return false, why end
    local db = S.DB()
    for _, other in ipairs(db.order) do
        if other:lower() == n:lower() then return false, ('"%s" already exists.'):format(other) end
    end
    local cats = {}
    for _, c in ipairs(S.CATEGORIES or {}) do cats[c.id] = c.default ~= false end
    db.profiles[n] = {created = stamp(), categories = cats, chars = {}}
    db.order[#db.order + 1] = n
    S.Notify('profiles')
    return true, n
end
function S.RenameProfile(old, new)
    local db = S.DB()
    local p = db.profiles[old]
    if not p then return false, 'No such profile.' end
    local n, why = S.ValidName(new)
    if not n then return false, why end
    for _, other in ipairs(db.order) do
        if other ~= old and other:lower() == n:lower() then return false, ('"%s" already exists.'):format(other) end
    end
    db.profiles[old], db.profiles[n] = nil, p
    for i, other in ipairs(db.order) do if other == old then db.order[i] = n end end
    if db.device == old then db.device = n end
    for _, c in pairs(db.chars) do
        if type(c) == 'table' and type(c.last) == 'table' and c.last.profile == old then c.last.profile = n end
    end
    S.Notify('profiles')
    return true, n
end
function S.DeleteProfile(name)
    local db = S.DB()
    if not db.profiles[name] then return false, 'No such profile.' end
    db.profiles[name] = nil
    for i = #db.order, 1, -1 do if db.order[i] == name then table.remove(db.order, i) end end
    if db.device == name then db.device = nil end
    S.Notify('profiles')
    return true
end
-- The profile this installation uses (nil = none: nothing is applied at login).
function S.Assign(name)
    local db = S.DB()
    if name ~= nil and not db.profiles[name] then return false, 'No such profile.' end
    db.device = name
    S.Notify('profiles')
    return true
end

function S.CategoryOn(profile, id)
    local p = type(profile) == 'table' and profile or S.Profile(profile)
    if not p then return false end
    local v = p.categories[id]
    if v == nil then
        local c = S.CATEGORY and S.CATEGORY[id]
        return c ~= nil and c.default ~= false
    end
    return v and true or false
end
function S.SetCategory(name, id, on)
    local p = S.Profile(name)
    if not p then return false end
    p.categories[id] = on and true or false
    S.Notify('settings')
    return true
end
-- What Save stored for this character (nil = never saved here).
function S.Saved(name, key)
    local p = S.Profile(name)
    local c = p and p.chars[key or S.CharKey() or '']
    return type(c) == 'table' and c or nil
end

---------------------------------------------------------------------------------------------
-- Categories (Categories.lua fills S.CATEGORIES): each
--   {id, name, default, reload = 'no' | 'maybe' | 'yes', server = 'one line',
--    Support() -> 'ok' | 'partial' | 'none', 'why'    (what this client and these addons allow)
--    Limits() -> {lines}                               (shown in the tooltip, honest about gaps)
--    Capture() -> snapshot | nil, 'why'
--    Diff(saved, current) -> {lines}, count            (what Apply would change)
--    Apply(saved, run) -> work for the runner (see Run)
--    Verify(saved, current) -> failed lines            (after applying: what still differs)}
---------------------------------------------------------------------------------------------
S.CATEGORIES, S.CATEGORY = {}, {}
function S.AddCategory(c)
    S.CATEGORIES[#S.CATEGORIES + 1] = c
    S.CATEGORY[c.id] = c
end
function S.Supported(c)
    local ok, state, why = pcall(c.Support)
    if not ok then return 'none', tostring(state) end
    return state or 'none', why
end

-- Save the current settings of the profile's categories for this character (all supported ones,
-- also those switched off: switching one on later then has data to use).
function S.Save(name)
    local p = S.Profile(name)
    if not p then return false, 'Choose a profile first.' end
    local key = S.CharKey()
    if not key then return false, 'Your character is not loaded yet.' end
    local data, got, missing = {}, {}, {}
    for _, c in ipairs(S.CATEGORIES) do
        if S.Supported(c) ~= 'none' then
            local ok, snap, why = pcall(c.Capture)
            if ok and snap ~= nil then data[c.id] = snap; got[#got + 1] = c.name
            else missing[#missing + 1] = ('%s: %s'):format(c.name, tostring(ok and why or snap or 'not available')) end
        end
    end
    p.chars[key] = {savedAt = stamp(), data = data}
    S.Notify('profiles')
    return true, got, missing
end

-- What applying `name` would change now: {rows = {{cat, state, count, lines, why}}, total, categories = {ids}}.
-- state: 'change', 'same', 'off' (left out), 'none' (not supported here), 'nodata' (not saved here).
function S.Preview(name, only)
    local out = {rows = {}, total = 0, ids = {}}
    local saved = S.Saved(name)
    local p = S.Profile(name)
    if not p then out.error = 'Choose a profile first.'; return out end
    if not saved then out.error = 'This profile has nothing saved for this character yet: use Save current first.' end
    for _, c in ipairs(S.CATEGORIES) do
        local row = {cat = c, count = 0, lines = {}}
        local support, why = S.Supported(c)
        local snap = saved and saved.data and saved.data[c.id]
        if support == 'none' then row.state, row.why = 'none', why
        elseif only and not only[c.id] then row.state = 'off'
        elseif not only and not S.CategoryOn(p, c.id) then row.state = 'off'
        elseif snap == nil then row.state, row.why = 'nodata', 'Not saved for this character.'
        else
            local okCur, cur, curWhy = pcall(c.Capture)
            if not okCur or cur == nil then row.state, row.why = 'none', tostring(okCur and curWhy or cur)
            else
                local okDiff, lines, count = pcall(c.Diff, snap, cur)
                if not okDiff then row.state, row.why = 'none', tostring(lines)
                else
                    row.lines, row.count = lines or {}, count or #(lines or {})
                    row.state = row.count > 0 and 'change' or 'same'
                    if row.count > 0 then out.total = out.total + row.count; out.ids[#out.ids + 1] = c.id end
                end
            end
        end
        out.rows[#out.rows + 1] = row
    end
    return out
end

---------------------------------------------------------------------------------------------
-- Applying: one run at a time. Each category's Apply returns a list of steps (functions); the
-- runner calls S.CHUNK steps per frame, and stops while you are in combat (it goes on when the
-- fight ends). Then every category is checked again (Verify) and the result kept.
---------------------------------------------------------------------------------------------
S.run = nil
S.pending = nil
local function finish(run)
    S.run = nil
    local result = {profile = run.profile, at = stamp(), auto = run.auto, undo = run.undo, changed = run.changed,
        failed = 0, lines = {}, reload = false, ids = run.ids}
    local cur = {}
    for _, id in ipairs(run.ids) do
        local c = S.CATEGORY[id]
        local ok, snap = pcall(c.Capture)
        cur[id] = ok and snap or nil
        local okV, bad = pcall(c.Verify, run.data[id], cur[id], run)
        bad = okV and bad or {okV and 'could not be checked' or tostring(bad)}
        for _, l in ipairs(bad) do result.lines[#result.lines + 1] = c.name .. ': ' .. l end
        result.failed = result.failed + #bad
        if run.reload[id] then result.reload = true end
    end
    for _, l in ipairs(run.notes) do result.lines[#result.lines + 1] = l end
    result.ok = result.failed == 0
    local ch = S.Char(run.char)
    ch.last = result
    if run.undo then ch.backup = nil end
    if run.done then pcall(run.done, result) end
    S.Notify('result')
    S.Notify('state')
    return result
end
local step
step = function()
    local run = S.run
    if not run then return end
    if S.InCombat() then
        if not run.paused then run.paused = true; say('Combat: applying waits until the fight ends.'); S.Notify('state') end
        return                                   -- PLAYER_REGEN_ENABLED calls step again
    end
    run.paused = nil
    local n = 0
    while run.i <= #run.steps and n < S.CHUNK do
        local fn = run.steps[run.i]
        run.i = run.i + 1
        local ok, err = pcall(fn)
        if not ok then run.notes[#run.notes + 1] = 'Error: ' .. tostring(err) end
        n = n + 1
    end
    if run.i > #run.steps then
        if ClearCursor then pcall(ClearCursor) end
        -- give the client a moment to show the last changes before checking them
        later(.5, function() if S.run == run then finish(run) end end)
    else
        later(0, step)
    end
end
S.Step = step

-- data: {id = snapshot}; ids: categories to apply (in S.CATEGORIES order).
local function start(opts)
    local run = {profile = opts.profile, auto = opts.auto, undo = opts.undo, data = opts.data, ids = {}, steps = {},
        i = 1, notes = {}, reload = {}, changed = 0, char = S.CharKey(), done = opts.done, created = {}}
    for _, c in ipairs(S.CATEGORIES) do
        local snap = opts.data[c.id]
        if snap ~= nil and opts.only[c.id] then
            run.ids[#run.ids + 1] = c.id
            local ok, steps, info = pcall(c.Apply, snap, run)
            if not ok then run.notes[#run.notes + 1] = c.name .. ': ' .. tostring(steps)
            else
                for _, s in ipairs(steps or {}) do run.steps[#run.steps + 1] = s end
                run.changed = run.changed + (type(info) == 'table' and info.count or #(steps or {}))
            end
        end
    end
    S.run = run
    S.Notify('state')
    step()
    return run
end

-- Apply the profile `name` to this character. opts: auto, ids (subset; default: the profile's
-- categories that would change), done(result). Returns true or false, 'why'.
function S.Apply(name, opts)
    opts = opts or {}
    if S.run then return false, 'Already applying: wait a moment.' end
    local p, saved = S.Profile(name), S.Saved(name)
    if not p then return false, 'Choose a profile first.' end
    if not saved then return false, 'Nothing saved in this profile for this character: use Save current first.' end
    local only = {}
    if opts.ids then for _, id in ipairs(opts.ids) do only[id] = true end
    else
        local pv = S.Preview(name)
        for _, id in ipairs(pv.ids) do only[id] = true end
    end
    if not next(only) then return false, 'Nothing to change: this character already matches the profile.' end
    if S.InCombat() then
        S.pending = {name = name, opts = opts}
        say(('In combat: "%s" is applied when the fight ends.'):format(name))
        S.Notify('state')
        return true, 'deferred'
    end
    -- copy what is about to change (Undo)
    local backup = {profile = name, at = stamp(), data = {}, ids = {}}
    for _, c in ipairs(S.CATEGORIES) do
        if only[c.id] then
            local ok, snap = pcall(c.Capture)
            if ok and snap ~= nil then backup.data[c.id] = snap; backup.ids[#backup.ids + 1] = c.id end
        end
    end
    local key = S.CharKey()
    local run = start({profile = name, auto = opts.auto, data = saved.data, only = only, done = opts.done})
    backup.created = run.created                 -- macros made by this run (Undo deletes them)
    S.Char(key).backup = backup
    return true
end

function S.CanUndo()
    local b = S.Char().backup
    return type(b) == 'table' and type(b.data) == 'table' and next(b.data) ~= nil, b
end
function S.Undo(done)
    if S.run then return false, 'Already applying: wait a moment.' end
    local ok, b = S.CanUndo()
    if not ok then return false, 'Nothing to undo.' end
    if S.InCombat() then return false, 'Not in combat: try again after the fight.' end
    local only = {}
    for _, id in ipairs(b.ids or {}) do only[id] = true end
    -- macros the undone apply created: deleted first (when still exactly as it made them), so the
    -- restored bars do not keep them
    local notes = {}
    for _, m in ipairs(b.created or {}) do
        local idx = GetMacroIndexByName and GetMacroIndexByName(m.name)
        if idx and idx > 0 then
            local _, _, body = GetMacroInfo(idx)
            if body == m.body and DeleteMacro then
                pcall(DeleteMacro, idx)
                notes[#notes + 1] = ('Macro "%s" made by that apply was deleted.'):format(m.name)
            end
        end
    end
    local run = start({profile = b.profile, undo = true, data = b.data, only = only, done = done})
    for _, l in ipairs(notes) do run.notes[#run.notes + 1] = l end
    return true
end

---------------------------------------------------------------------------------------------
-- Login: wait until the game has the character's data from the server, then apply.
-- Signals: PLAYER_ENTERING_WORLD (initial login), SPELLS_CHANGED (spells known: needed to place
-- them), UPDATE_BINDINGS / BINDINGS_LOADED (bindings loaded), EDIT_MODE_LAYOUTS_UPDATED (layouts
-- from the server), ACTIONBAR_SLOT_CHANGED (bars arriving). Then S.SETTLE seconds of quiet.
-- Every signal is written to the trace (/switcher diag) so the order can be checked in the client.
---------------------------------------------------------------------------------------------
S.login = {seen = {}, count = {}}
local function traceEvent(e)
    local L = S.login
    L.count[e] = (L.count[e] or 0) + 1
    if not L.seen[e] then
        L.seen[e] = now()
        if L.trace and #L.trace < 40 then L.trace[#L.trace + 1] = {e = e, t = L.start and (now() - L.start) or 0} end
    end
    L.lastData = now()
end
function S.LoginState()
    local L = S.login
    local t = now()
    local since = L.world and (t - L.world) or 0
    local need = {}
    if not L.world then need[#need + 1] = 'entering the world' end
    if not L.seen.SPELLS_CHANGED then need[#need + 1] = 'spells' end
    if not (L.seen.UPDATE_BINDINGS or L.seen.BINDINGS_LOADED) and since < S.WAIT_SOFT then need[#need + 1] = 'bindings' end
    local em = S.CATEGORY.editmode
    if em and S.Supported(em) ~= 'none' and not L.seen.EDIT_MODE_LAYOUTS_UPDATED and since < S.WAIT_SOFT then need[#need + 1] = 'Edit Mode layouts' end
    if L.lastData and t - L.lastData < S.SETTLE then need[#need + 1] = 'quiet' end
    if L.world and since >= S.WAIT_MAX then return true, {} end
    return #need == 0, need
end

local function decide()
    local L = S.login
    if L.decided then return end
    local ready = S.LoginState()
    if not ready then later(.5, decide); return end
    L.decided = now()
    local function note(text)
        L.decision = text
        if S.DB().trace then S.DB().trace.decision = text end
        S.Notify('state')
    end
    local db = S.DB()
    local name = db.device
    if not name then return note('No profile assigned to this device.') end
    if not db.auto then return note('Automatic apply is off.') end
    if not S.Saved(name) then return note(('"%s" has nothing saved for this character.'):format(name)) end
    local pv = S.Preview(name)
    S.Char().check = {profile = name, at = stamp(), total = pv.total}
    if pv.total == 0 then return note(('Matches "%s": nothing to change.'):format(name)) end
    if db.confirm and S.UI and S.UI.AskApply then
        note(('Asked before applying "%s" (%d changes).'):format(name, pv.total))
        S.UI.AskApply(name, pv)
    else
        note(('Applied "%s" at login (%d changes).'):format(name, pv.total))
        S.Apply(name, {auto = true, done = function(r) if S.UI and S.UI.Report then S.UI.Report(r) end end})
    end
end
S.Decide = decide

local events = CreateFrame('Frame')
for _, e in ipairs({'ADDON_LOADED', 'PLAYER_LOGIN', 'PLAYER_ENTERING_WORLD', 'SPELLS_CHANGED', 'UPDATE_BINDINGS', 'BINDINGS_LOADED',
        'EDIT_MODE_LAYOUTS_UPDATED', 'ACTIONBAR_SLOT_CHANGED', 'UPDATE_MACROS', 'PLAYER_REGEN_ENABLED', 'PLAYER_REGEN_DISABLED'}) do
    pcall(events.RegisterEvent, events, e)
end
events:SetScript('OnEvent', function(_, event, a1, a2)
    local L = S.login
    if event == 'ADDON_LOADED' then
        if a1 == addonName then
            S.DB()
            L.start = now()
            L.trace = {}
            traceEvent('ADDON_LOADED')
        end
        return
    elseif event == 'PLAYER_LOGIN' then
        traceEvent(event)
    elseif event == 'PLAYER_ENTERING_WORLD' then
        traceEvent(event)
        if L.world then return end                       -- a loading screen later on
        L.world = now()
        L.initial = a1 and true or false
        L.reload = a2 and true or false
        local db = S.DB()
        db.trace = {at = stamp(), initial = L.initial, reload = L.reload, events = L.trace, char = S.CharKey()}
        if L.reload and not L.initial then
            L.decided = now()
            L.decision = 'UI reloaded: nothing applied (the server sends nothing new on /reload).'
            db.trace.decision = L.decision
        else
            later(1, decide)
        end
        S.Notify('state')
    elseif event == 'PLAYER_REGEN_ENABLED' then
        if S.run and S.run.paused then later(.2, step) end
        if S.pending and not S.run then
            local p = S.pending
            S.pending = nil
            later(.5, function()
                local ok, why = S.Apply(p.name, p.opts)
                if not ok and why then say(why) end
            end)
        end
        S.Notify('state')
    elseif event == 'PLAYER_REGEN_DISABLED' then
        S.Notify('state')
    else
        traceEvent(event)
        if event == 'UPDATE_BINDINGS' or event == 'EDIT_MODE_LAYOUTS_UPDATED' or event == 'UPDATE_MACROS' then S.Notify('state') end
    end
end)
S._events = events
