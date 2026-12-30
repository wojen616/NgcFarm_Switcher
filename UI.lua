local _, ns = ...
-- The Switcher page in the NgcFarm window (Modules -> Switcher / the module menu), NgcFarm look
-- (NgcFarmAPI.UI): profiles, which one this device uses, categories with what each supports,
-- Save / Preview / Apply / Undo, the result, and the server sync of this installation.
-- Also the question at login (own frame, not a Blizzard popup), the layout string window and the
-- slash commands. Nothing is applied without a click, except the login apply you turned on.
local S = ns.S
local UI = {}
S.UI = UI

local API = _G.NgcFarmAPI
local MEDIA = 'Interface\\AddOns\\NgcFarm_Switcher\\Media\\'
S.ICON, S.LOGO = MEDIA .. 'switcher', MEDIA .. 'switcher_logo'
local WHITE = 'Interface\\Buttons\\WHITE8X8'
local GOLD_HEX, GREEN_HEX, DIM_HEX, RED_HEX, ORANGE_HEX = 'd9a16b', '8bd5ab', '8f8f94', 'ff6b6b', 'ffb35c'
local DEFAULT_THEME = {bg = {.055, .055, .06, .97}, card = {.11, .11, .12, 1}, line = {.2, .2, .22, 1},
    control = {.13, .13, .14, 1}, controlEdge = {.27, .27, .29, 1}, text = {.92, .92, .92}, dim = {.58, .58, .6},
    accent = {.85, .63, .42}}
local PROW, PROWS = 24, 10                         -- profile list
local LROW, LROWS = 17, 8                          -- preview / result lines
local CROW = 26                                    -- category rows
local RX = 272                                     -- right column

local function try(obj, method, ...)
    local f = obj and obj[method]
    if type(f) == 'function' then return f(obj, ...) end
end
local function kit() return API and API.UI or {} end
local function theme() return kit().THEME or DEFAULT_THEME end
local function gold() return kit().GOLD or theme().accent or DEFAULT_THEME.accent end
local function place(w, ...) try(w, 'ClearAllPoints'); w:SetPoint(...) end
local function skin(f, bg, edge)
    if kit().skin then return kit().skin(f, bg, edge) end
    try(f, 'SetBackdrop', {bgFile = WHITE, edgeFile = WHITE, edgeSize = 1})
    try(f, 'SetBackdropColor', bg[1], bg[2], bg[3], bg[4] or 1)
    try(f, 'SetBackdropBorderColor', edge[1], edge[2], edge[3], edge[4] or 1)
end
local function label(parent, text, x, y, width, size)
    if kit().label then return kit().label(parent, text, x, y, width, size) end
    local f = parent:CreateFontString(nil, 'OVERLAY', 'GameFontNormal')
    f:SetPoint('TOPLEFT', x, y); try(f, 'SetWidth', width); try(f, 'SetJustifyH', 'LEFT')
    try(f, 'SetFont', STANDARD_TEXT_FONT or 'Fonts\\FRIZQT__.TTF', size or 14)
    f:SetText(text); return f
end
local function dim(fs) local T = theme(); try(fs, 'SetTextColor', T.dim[1], T.dim[2], T.dim[3]); return fs end
local function button(parent, text, x, y, w, fn)
    if kit().button then return kit().button(parent, text, x, y, w, fn) end
    local b = CreateFrame('Button', nil, parent, 'UIPanelButtonTemplate')
    b:SetPoint('TOPLEFT', x, y); b:SetSize(w, 25); b:SetText(text); b:SetScript('OnClick', fn)
    return b
end
local function toggle(parent, x, y)
    if kit().toggle then return kit().toggle(parent, x, y - 2) end
    local c = CreateFrame('CheckButton', nil, parent, 'UICheckButtonTemplate'); c:SetPoint('TOPLEFT', x, y); return c
end
local function edit(parent, x, y, w)
    local e
    if kit().edit then e = kit().edit(parent, x, y, w) else
        e = CreateFrame('EditBox', nil, parent, 'InputBoxTemplate'); e:SetSize(w, 23); e:SetPoint('TOPLEFT', x, y)
        try(e, 'SetAutoFocus', false)
    end
    try(e, 'SetMaxLetters', S.NAME_MAX)
    return e
end
local function setEnabled(b, on)
    if type(b.SetEnabled) == 'function' then b:SetEnabled(on and true or false)
    elseif on then try(b, 'Enable') else try(b, 'Disable') end
    try(b, 'SetAlpha', on and 1 or .4)
end
local function tip(owner, title, lines)
    if not GameTooltip then return end
    if kit().tooltip then return kit().tooltip(owner, title, lines or {}) end
    GameTooltip:SetOwner(owner, 'ANCHOR_RIGHT'); GameTooltip:SetText(title)
    for _, l in ipairs(lines or {}) do GameTooltip:AddLine(type(l) == 'table' and l[1] or l, 1, 1, 1, true) end
    GameTooltip:Show()
end
local function hideTip() if GameTooltip then GameTooltip:Hide() end end
local function hover(f, title, lines)
    f:SetScript('OnEnter', function(self)
        local t, l = title, lines
        if type(t) == 'function' then t, l = t(self) elseif type(l) == 'function' then l = l(self) end
        if t then tip(self, t, l) end
    end)
    f:SetScript('OnLeave', hideTip)
end
local function hex(h, text) return ('|cff%s%s|r'):format(h, text) end
local function when(t)
    if type(t) ~= 'number' or t <= 0 then return '—' end
    return date and date('%Y-%m-%d %H:%M', t) or tostring(t)
end
UI.When = when

---------------------------------------------------------------------------------------------
-- State shown on the page
---------------------------------------------------------------------------------------------
UI.selected = nil                                   -- profile shown on the right
UI.preview = nil                                    -- last S.Preview (for UI.selected)
UI.lines = {}                                       -- lines in the bottom list
UI.linesTitle = ''
UI.deleteArmed = nil

local function selected()
    local name = UI.selected
    if name and S.Profile(name) then return name end
    name = S.Device() or S.Profiles()[1]
    UI.selected = name
    return name
end
UI.Selected = selected

local function message(text, kind)
    local page = UI.page
    local color = kind == 'bad' and RED_HEX or kind == 'good' and GREEN_HEX or kind == 'warn' and ORANGE_HEX or DIM_HEX
    if page then page.msg:SetText(text and hex(color, text) or '') end
end
UI.Message = message

local function setLines(title, lines)
    UI.linesTitle, UI.lines = title or '', lines or {}
    if UI.page then UI.page.list.offset = 0 end
end
UI.SetLines = setLines

local function previewLines(pv)
    local out = {}
    if pv.error then out[#out + 1] = hex(ORANGE_HEX, pv.error) end
    for _, row in ipairs(pv.rows) do
        if row.state == 'change' then
            out[#out + 1] = hex(GOLD_HEX, ('%s: %d change%s'):format(row.cat.name, row.count, row.count == 1 and '' or 's'))
            for _, l in ipairs(row.lines) do out[#out + 1] = '   ' .. l end
        elseif row.state == 'same' and #row.lines > 0 then
            out[#out + 1] = hex(GREEN_HEX, row.cat.name .. ': nothing to change')
            for _, l in ipairs(row.lines) do out[#out + 1] = '   ' .. hex(DIM_HEX, l) end
        end
    end
    if pv.total == 0 and not pv.error then out[#out + 1] = hex(GREEN_HEX, 'This character already matches the profile.') end
    return out
end
UI.PreviewLines = previewLines

function UI.RefreshPreview()
    local name = selected()
    UI.preview = name and S.Preview(name) or nil
    return UI.preview
end

---------------------------------------------------------------------------------------------
-- Actions
---------------------------------------------------------------------------------------------
function UI.Report(r)
    if not r then return end
    local what = r.undo and 'Undo' or ('"%s"'):format(r.profile or '?')
    local text
    if r.ok then text = ('%s applied: %d change%s.'):format(what, r.changed or 0, r.changed == 1 and '' or 's')
    else text = ('%s applied with %d problem%s (see the list).'):format(what, r.failed, r.failed == 1 and '' or 's') end
    if r.reload then text = text .. ' Reload the UI to finish (/reload).' end
    S.Say(text)
    message(text, r.ok and (r.reload and 'warn' or 'good') or 'bad')
    local lines = {}
    for _, l in ipairs(r.lines or {}) do lines[#lines + 1] = l end
    if not lines[1] then lines[1] = hex(GREEN_HEX, 'Every change was checked: all in place.') end
    setLines(r.undo and 'Undo result' or 'Apply result', lines)
    UI.RefreshPreview()
    UI.Paint()
end

local function doSave()
    local name = selected()
    if not name then message('Make a profile first.', 'bad'); return end
    local ok, got, missing = S.Save(name)
    if not ok then message(got, 'bad'); return end
    local text = ('Saved to "%s" for this character: %s.'):format(name, table.concat(got, ', '))
    message(text, 'good')
    local lines = {}
    for _, l in ipairs(missing or {}) do lines[#lines + 1] = hex(ORANGE_HEX, 'Not saved: ' .. l) end
    setLines('Save', lines)
    UI.RefreshPreview()
    UI.Paint()
end
local function doPreview()
    local name = selected()
    if not name then message('Make a profile first.', 'bad'); return end
    local pv = UI.RefreshPreview()
    setLines(('Preview: applying "%s" would change'):format(name), previewLines(pv))
    message(pv.error or (pv.total > 0 and ('%d change%s; nothing changed yet.'):format(pv.total, pv.total == 1 and '' or 's') or 'Nothing to change.'),
        pv.error and 'warn' or nil)
    UI.Paint()
end
local function doApply()
    local name = selected()
    if not name then message('Make a profile first.', 'bad'); return end
    local pv = UI.RefreshPreview()
    setLines(('Applying "%s"'):format(name), previewLines(pv))
    local ok, why = S.Apply(name, {done = UI.Report})
    if not ok then message(why, 'bad')
    elseif why == 'deferred' then message('In combat: it is applied when the fight ends.', 'warn')
    else message('Applying... (a copy of the current settings is kept: Undo)') end
    UI.Paint()
end
local function doUndo()
    local ok, why = S.Undo(UI.Report)
    if not ok then message(why, 'bad') else message('Undoing...') end
    UI.Paint()
end
UI.DoSave, UI.DoPreview, UI.DoApply, UI.DoUndo = doSave, doPreview, doApply, doUndo

local function newName()
    local page = UI.page
    return page and page.nameBox and S.Trim(page.nameBox:GetText()) or ''
end
local function doNew()
    local ok, res = S.CreateProfile(newName())
    if not ok then message(res, 'bad'); return end
    UI.selected = res
    UI.page.nameBox:SetText('')
    message(('Profile "%s" made. Save puts the current settings of this character in it.'):format(res), 'good')
    UI.RefreshPreview(); setLines('', {})
    UI.Paint()
end
local function doRename()
    local name = selected()
    if not name then return end
    local ok, res = S.RenameProfile(name, newName())
    if not ok then message(res, 'bad'); return end
    UI.selected = res
    UI.page.nameBox:SetText('')
    message(('Renamed to "%s".'):format(res), 'good')
    UI.Paint()
end
local function doDelete()
    local name = selected()
    if not name then return end
    if UI.deleteArmed ~= name then
        UI.deleteArmed = name
        message(('Click Delete again to delete "%s" (all characters\' saved settings in it).'):format(name), 'warn')
        UI.Paint()
        return
    end
    UI.deleteArmed = nil
    S.DeleteProfile(name)
    UI.selected = nil
    message(('Deleted "%s".'):format(name), 'good')
    UI.RefreshPreview(); setLines('', {})
    UI.Paint()
end
local function doAssign()
    local name = selected()
    if not name then return end
    if S.Device() == name then
        S.Assign(nil)
        message('This device uses no profile now: nothing is applied at login.', 'warn')
    else
        S.Assign(name)
        message(('This device uses "%s" now.'):format(name) .. (S.AutoOn() and ' It is applied at your next login.' or ''), 'good')
    end
    UI.Paint()
end

---------------------------------------------------------------------------------------------
-- The page
---------------------------------------------------------------------------------------------
local SUPPORT_TEXT = {ok = hex(GREEN_HEX, 'Supported'), partial = hex(ORANGE_HEX, 'Partial'), none = hex(RED_HEX, 'Not available')}
local RELOAD_TEXT = {no = hex(DIM_HEX, 'No'), maybe = hex(ORANGE_HEX, 'Sometimes'), yes = hex(RED_HEX, 'Yes')}
local STATE_TEXT = {same = hex(GREEN_HEX, 'Same'), off = hex(DIM_HEX, 'Left out'), none = hex(DIM_HEX, '—'),
    nodata = hex(ORANGE_HEX, 'Not saved')}

local function categoryTip(c)
    local support, why = S.Supported(c)
    local lines = {}
    if why then lines[#lines + 1] = {why, warn = support ~= 'ok'} end
    for _, l in ipairs(c.Limits()) do lines[#lines + 1] = l end
    lines[#lines + 1] = 'Where the game keeps it: ' .. c.server
    return c.name, lines
end
UI.CategoryTip = categoryTip

local function syncText()
    local parts, any = {}, false
    for _, s in ipairs(S.SyncState()) do
        local v = s.value
        local t = v == nil and hex(DIM_HEX, '?') or (tostring(v) == '0' and hex(GREEN_HEX, 'off') or hex(ORANGE_HEX, 'on'))
        if v ~= nil and tostring(v) ~= '0' then any = true end
        parts[#parts + 1] = s.label .. ' ' .. t
    end
    return 'Server sync here: ' .. table.concat(parts, ' · '), any
end
local function syncTip()
    local name = S.Device()
    local lines = {'Switcher reads these server settings without changing them.'}
    if not name then lines[2] = 'No profile assigned to this device.'
    elseif not S.AutoOn() then lines[2] = 'Automatic apply is off.'
    elseif not S.Saved(name) then lines[2] = 'No settings saved for this character in ' .. name .. '.'
    else
        lines[2] = ('At login: %s (%s). Only enabled categories with changes apply.'):format(name,
            S.ConfirmOn() and 'asks first' or 'automatic')
    end
    lines[3] = {'The server stores action bars. Synced keybinds load at login before the profile applies.', more = true}
    lines[4] = {'Disable keybind sync on this device: /console synchronizeBindings 0', more = true}
    lines[5] = {'Enable it again: /console synchronizeBindings 1', more = true}
    lines[6] = {'For macros or settings, use synchronizeMacros or synchronizeSettings with 0 or 1.', note = true, more = true}
    return 'Server sync', lines
end
UI.SyncText, UI.SyncTip = syncText, syncTip

local function newProfileRow(list, i)
    local g = gold()
    local r = CreateFrame('Button', nil, list)
    r:SetSize(232, PROW)
    place(r, 'TOPLEFT', 0, -(i - 1) * PROW)
    local bg = r:CreateTexture(nil, 'BACKGROUND'); try(bg, 'SetAllPoints')
    try(bg, 'SetColorTexture', 1, 1, 1, i % 2 == 0 and .03 or 0)
    r.sel = r:CreateTexture(nil, 'BORDER'); try(r.sel, 'SetAllPoints')
    try(r.sel, 'SetColorTexture', g[1], g[2], g[3], .18); r.sel:Hide()
    try(r, 'SetHighlightTexture', WHITE)
    local hl = try(r, 'GetHighlightTexture'); if hl then try(hl, 'SetVertexColor', 1, 1, 1, .06) end
    r.name = label(r, '', 8, -5, 140, 13); try(r.name, 'SetWordWrap', false)
    r.badge = label(r, '', 148, -6, 80, 11); try(r.badge, 'SetJustifyH', 'RIGHT'); try(r.badge, 'SetWordWrap', false)
    r:SetScript('OnClick', function()
        if not r.profile then return end
        UI.selected = r.profile; UI.deleteArmed = nil
        UI.RefreshPreview(); setLines('', {}); message('')
        UI.Paint()
    end)
    hover(r, function()
        if not r.profile then return nil end
        local saved = S.Saved(r.profile)
        local lines = {saved and ('Saved for this character: ' .. when(saved.savedAt)) or 'Nothing saved for this character yet.'}
        if S.Device() == r.profile then lines[#lines + 1] = 'Used by this device.' end
        return r.profile, lines
    end)
    r:Hide()
    return r
end

local function newCategoryRow(page, c, i)
    local y = -206 - (i - 1) * CROW
    local r = {cat = c}
    r.name = label(page, c.name, RX + 4, y - 4, 170, 13)
    r.use = toggle(page, RX + 186, y)
    r.use:SetScript('OnClick', function(self)
        try(self, 'Paint')
        local name = selected()
        if name then S.SetCategory(name, c.id, self:GetChecked()) end
        UI.RefreshPreview()
        UI.Paint()
    end)
    hover(r.use, function()
        return 'Use ' .. c.name, {'On: Apply and the login apply change it.', 'Off: this profile leaves it as it is on this device.'}
    end)
    r.support = label(page, '', RX + 246, y - 5, 110, 12)
    r.reload = label(page, '', RX + 372, y - 5, 80, 12)
    r.changes = label(page, '', RX + 462, y - 5, 252, 12); try(r.changes, 'SetWordWrap', false)
    local hit = CreateFrame('Frame', nil, page); hit:SetSize(176, CROW); place(hit, 'TOPLEFT', RX, y + 2); try(hit, 'EnableMouse', true)
    hover(hit, function() return categoryTip(c) end)
    local hit2 = CreateFrame('Frame', nil, page); hit2:SetSize(200, CROW); place(hit2, 'TOPLEFT', RX + 246, y + 2); try(hit2, 'EnableMouse', true)
    hover(hit2, function() return categoryTip(c) end)
    local hit3 = CreateFrame('Frame', nil, page); hit3:SetSize(252, CROW); place(hit3, 'TOPLEFT', RX + 462, y + 2); try(hit3, 'EnableMouse', true)
    hover(hit3, function()
        local row = r.row
        if not row then return nil end
        if row.state == 'change' then return c.name, row.lines end
        if row.why then return c.name, {row.why} end
        return nil
    end)
    return r
end

local function makeLines(page, x, y, w)
    local L = CreateFrame('Frame', nil, page)
    place(L, 'TOPLEFT', x, y)
    L:SetSize(w, LROW * LROWS)
    L.offset, L.rows = 0, {}
    for i = 1, LROWS do
        local fs = label(L, '', 6, -(i - 1) * LROW, w - 16, 12); try(fs, 'SetWordWrap', false)
        L.rows[i] = fs
    end
    local g = gold()
    L.track = L:CreateTexture(nil, 'BACKGROUND'); place(L.track, 'TOPRIGHT', 0, 0); L.track:SetSize(3, LROW * LROWS)
    try(L.track, 'SetColorTexture', 1, 1, 1, .06)
    L.thumb = L:CreateTexture(nil, 'ARTWORK'); L.thumb:SetWidth(3)
    try(L.thumb, 'SetColorTexture', g[1], g[2], g[3], .8)
    try(L, 'EnableMouseWheel', true)
    L:SetScript('OnMouseWheel', function(self, delta) self.offset = self.offset - (delta or 0) * 3; UI.PaintLines() end)
    return L
end
function UI.PaintLines()
    local page = UI.page
    if not page then return end
    local L, lines = page.list, UI.lines
    L.offset = math.max(0, math.min(L.offset, #lines - LROWS))
    for i = 1, LROWS do L.rows[i]:SetText(lines[L.offset + i] or '') end
    page.listTitle:SetText(UI.linesTitle ~= '' and hex(GOLD_HEX, UI.linesTitle:upper()) or '')
    if #lines > LROWS then
        local h = LROW * LROWS
        local th = math.max(14, h * LROWS / #lines)
        L.thumb:SetHeight(th)
        place(L.thumb, 'TOPRIGHT', 0, -(h - th) * L.offset / (#lines - LROWS))
        L.thumb:Show(); L.track:Show()
    else
        L.thumb:Hide(); L.track:Hide()
    end
end

function UI.Build(page)
    UI.page = page
    local g, T = gold(), theme()
    page.logo = page:CreateTexture(nil, 'ARTWORK')
    page.logo:SetSize(40, 40); place(page.logo, 'TOPLEFT', 20, -10)
    try(page.logo, 'SetTexture', S.LOGO)
    local title = label(page, 'SWITCHER', 70, -16, 400, 15); try(title, 'SetTextColor', g[1], g[2], g[3])
    dim(label(page, 'Separate bars, keys and layout for each device: save them in a profile, this device puts its own back at login.', 70, -36, 760, 12))
    page.device = label(page, '', 700, -18, 296, 13); try(page.device, 'SetJustifyH', 'RIGHT')

    -- left: profiles
    local ph = label(page, 'PROFILES', 22, -72, 200, 11); try(ph, 'SetTextColor', g[1], g[2], g[3])
    page.profiles = CreateFrame('Frame', nil, page)
    place(page.profiles, 'TOPLEFT', 16, -90); page.profiles:SetSize(236, PROW * PROWS)
    page.profiles.rows = {}
    for i = 1, PROWS do page.profiles.rows[i] = newProfileRow(page.profiles, i) end
    page.profiles.empty = dim(label(page.profiles, 'No profiles yet. Type a name below (e.g. Laptop, Steam Deck) and click New.', 8, -8, 220, 12))
    local by = -90 - PROW * PROWS - 10
    page.nameBox = edit(page, 18, by, 156)
    page.nameHint = dim(label(page.nameBox, 'Profile name', 8, -5, 140, 12))
    page.nameBox:SetScript('OnTextChanged', function(self) if self:GetText() == '' then page.nameHint:Show() else page.nameHint:Hide() end end)
    page.nameBox:SetScript('OnEnterPressed', function(self) doNew(); try(self, 'ClearFocus') end)
    page.nameBox:SetScript('OnEscapePressed', function(self) self:SetText(''); try(self, 'ClearFocus') end)
    hover(page.nameBox, 'Profile name', {'For example Laptop, Steam Deck, Steam Machine.', 'New makes it; Rename gives the selected profile this name.'})
    page.new = button(page, 'New', 180, by, 70, doNew)
    hover(page.new, 'New profile', {'Makes an empty profile with this name.', 'Then Save puts this character\'s current settings in it.'})
    page.rename = button(page, 'Rename', 18, by - 32, 112, doRename)
    hover(page.rename, 'Rename', {'Gives the selected profile the name typed above.'})
    page.delete = button(page, 'Delete', 138, by - 32, 112, doDelete)
    hover(page.delete, 'Delete', {'Deletes the selected profile (click twice).', 'Your game settings stay as they are.'})

    -- right: the selected profile
    page.pname = label(page, '', RX, -70, 420, 15); try(page.pname, 'SetTextColor', g[1], g[2], g[3]); try(page.pname, 'SetWordWrap', false)
    page.assign = button(page, 'Use on this device', 776, -66, 220, doAssign)
    hover(page.assign, function()
        local name = selected()
        if name and S.Device() == name then return 'Stop using here', {'This device then uses no profile: nothing is applied at login.'} end
        return 'Use on this device', {'This installation of the game applies this profile at login.',
            'Kept in this module\'s saved settings, only on this installation. The computer\'s name is not detected.'}
    end)
    page.saved = label(page, '', RX, -96, 720, 12); try(page.saved, 'SetWordWrap', false)
    page.last = label(page, '', RX, -114, 720, 12); try(page.last, 'SetWordWrap', false)
    page.lastHit = CreateFrame('Frame', nil, page); page.lastHit:SetSize(720, 16); place(page.lastHit, 'TOPLEFT', RX, -112)
    try(page.lastHit, 'EnableMouse', true)
    hover(page.lastHit, function()
        local last = S.Char().last
        if not last then return 'Last apply', {'Nothing applied on this character on this device yet.'} end
        local lines = {}
        for i, l in ipairs(last.lines or {}) do if i > 12 then break end lines[#lines + 1] = l end
        if not lines[1] then lines[1] = 'Every change was checked: all in place.' end
        return 'Last apply', lines
    end)

    -- device settings
    page.toggles = {}
    local spots = {{key = 'auto', text = 'Apply at login', x = RX, w = 120, get = S.AutoOn, set = S.SetAuto,
            tip = {'On: when you log in, this device\'s profile is applied once the game has your character\'s data.',
                'Not after /reload. In combat it waits for the fight to end.'}},
        {key = 'confirm', text = 'Ask first', x = RX + 200, w = 80, get = S.ConfirmOn, set = S.SetConfirm,
            tip = {'On: at login you see what would change and choose Apply or Not now.', 'Off: it is applied directly (Undo can put it back).'}}}
    for _, s in ipairs(spots) do
        label(page, s.text, s.x, -146, s.w, 13)
        local t = toggle(page, s.x + s.w + 4, -142)
        t.get = s.get
        t:SetScript('OnClick', function(self) try(self, 'Paint'); s.set(self:GetChecked()); UI.Paint() end)
        hover(t, s.text, s.tip)
        page.toggles[s.key] = t
    end
    page.state = label(page, '', RX + 330, -146, 394, 12); try(page.state, 'SetWordWrap', false); try(page.state, 'SetJustifyH', 'RIGHT')

    -- categories
    local hy = -186
    local function head(text, x, w)
        local l = label(page, text, x, hy, w, 11); try(l, 'SetTextColor', g[1], g[2], g[3]); return l
    end
    head('CATEGORY', RX + 4, 160); head('USE', RX + 190, 40); head('SUPPORT', RX + 246, 100); head('RELOAD', RX + 372, 80)
    head('WHAT APPLY CHANGES', RX + 462, 240)
    page.cats = {}
    for i, c in ipairs(S.CATEGORIES) do page.cats[i] = newCategoryRow(page, c, i) end

    -- buttons
    local y2 = -206 - CROW * #S.CATEGORIES - 12
    page.save = button(page, 'Save current', RX, y2, 150, doSave)
    hover(page.save, function()
        local name = selected()
        return 'Save current', {('Stores this character\'s current settings in "%s" (all supported categories).'):format(name or '?'),
            'Replaces what this profile held for this character.'}
    end)
    page.preview = button(page, 'Preview changes', RX + 158, y2, 150, doPreview)
    hover(page.preview, 'Preview changes', {'Lists what Apply would change. Changes nothing.'})
    page.apply = button(page, 'Apply profile', RX + 316, y2, 150, doApply)
    hover(page.apply, function()
        local pv = UI.preview
        local lines = {}
        for _, row in ipairs(pv and pv.rows or {}) do
            if row.state == 'change' then lines[#lines + 1] = ('%s: %d change%s'):format(row.cat.name, row.count, row.count == 1 and '' or 's') end
        end
        if not lines[1] then lines[1] = 'Nothing to change.' end
        lines[#lines + 1] = 'Only the categories switched on. A copy of the current settings is kept first (Undo).'
        return 'Apply profile', lines
    end)
    page.undo = button(page, 'Undo last apply', RX + 474, y2, 150, doUndo)
    hover(page.undo, function()
        local ok, b = S.CanUndo()
        if not ok then return 'Undo last apply', {'Nothing to undo on this character.'} end
        return 'Undo last apply', {('Puts back what this character had before "%s" was applied (%s).'):format(b.profile or '?', when(b.at)),
            'Macros that apply made are deleted again.'}
    end)
    page.reload = button(page, 'Reload UI', RX + 632, y2, 92, function() if ReloadUI then ReloadUI() end end)
    hover(page.reload, 'Reload UI', {'The last apply needs it to finish.'})
    page.msg = label(page, '', RX, y2 - 34, 724, 12); try(page.msg, 'SetWordWrap', false)

    -- the list (preview / result) under both columns
    local ly = y2 - 62
    local line = page:CreateTexture(nil, 'ARTWORK'); line:SetSize(980, 1); place(line, 'TOPLEFT', 16, ly + 8)
    try(line, 'SetColorTexture', T.line[1], T.line[2], T.line[3], 1)
    page.listTitle = label(page, '', 22, ly - 2, 900, 11)
    page.list = makeLines(page, 16, ly - 20, 980)

    -- server sync (read only)
    local sy = ly - 20 - LROW * LROWS - 10
    page.sync = label(page, '', 22, sy, 760, 12); try(page.sync, 'SetWordWrap', false)
    page.syncHit = CreateFrame('Frame', nil, page); page.syncHit:SetSize(760, 16); place(page.syncHit, 'TOPLEFT', 22, sy + 2)
    try(page.syncHit, 'EnableMouse', true)
    hover(page.syncHit, syncTip)
    dim(label(page, '/switcher  ·  /switcher diag  ·  /switcher layout', 700, sy, 296, 11)):SetJustifyH('RIGHT')

    if page.HookScript then page:HookScript('OnShow', function() UI.RefreshPreview(); UI.Paint() end) end
    UI.RefreshPreview()
    UI.Paint()
end

function UI.Paint()
    local page = UI.page
    if not page or try(page, 'IsVisible') == false then return end
    local name = selected()
    local device = S.Device()
    page.device:SetText('This device: ' .. (device and hex(GREEN_HEX, device) or hex(ORANGE_HEX, 'no profile')))

    -- profiles
    local list = S.Profiles()
    for i, r in ipairs(page.profiles.rows) do
        local p = list[i]
        r.profile = p
        if p then
            r.name:SetText(p)
            local badge = ''
            if p == device then badge = hex(GREEN_HEX, 'this device')
            elseif not S.Saved(p) then badge = hex(DIM_HEX, 'not saved') end
            r.badge:SetText(badge)
            if p == name then r.sel:Show() else r.sel:Hide() end
            r:Show()
        else r:Hide() end
    end
    if list[1] then page.profiles.empty:Hide() else page.profiles.empty:Show() end
    setEnabled(page.rename, name ~= nil)
    setEnabled(page.delete, name ~= nil)
    try(page.delete, 'SetText', (name and UI.deleteArmed == name) and 'Delete: sure?' or 'Delete')

    -- the selected profile
    local saved = name and S.Saved(name)
    page.pname:SetText(name and ('PROFILE  ' .. name) or 'NO PROFILE')
    setEnabled(page.assign, name ~= nil)
    try(page.assign, 'SetText', (name and device == name) and 'Stop using here' or 'Use on this device')
    local who = S.CharKey() or '?'
    if not name then page.saved:SetText(hex(DIM_HEX, 'Make a profile on the left, then Save puts this character\'s settings in it.'))
    elseif saved then page.saved:SetText(('Saved for %s: %s'):format(who, when(saved.savedAt)))
    else page.saved:SetText(hex(ORANGE_HEX, ('Nothing saved for %s yet: click Save current.'):format(who))) end
    local last = S.Char().last
    if last then
        local how = last.undo and 'undo' or (last.auto and 'at login' or 'by hand')
        local res = last.ok and hex(GREEN_HEX, 'all in place') or hex(RED_HEX, ('%d problem%s'):format(last.failed or 0, last.failed == 1 and '' or 's'))
        page.last:SetText(('Last applied here: "%s" %s (%s) · %d change%s · %s%s'):format(last.profile or '?', when(last.at), how,
            last.changed or 0, last.changed == 1 and '' or 's', res, last.reload and hex(ORANGE_HEX, ' · reload needed') or ''))
    else
        page.last:SetText(hex(DIM_HEX, 'Last applied here: never.'))
    end
    for _, t in pairs(page.toggles) do t:SetChecked(t.get()); try(t, 'Paint') end
    setEnabled(page.toggles.confirm, S.AutoOn())

    local stateText
    if S.run then stateText = hex(ORANGE_HEX, S.run.paused and 'Waiting for the fight to end...' or 'Applying...')
    elseif S.pending then stateText = hex(ORANGE_HEX, ('"%s" waits for the fight to end.'):format(S.pending.name))
    elseif S.InCombat() then stateText = hex(ORANGE_HEX, 'In combat: applying waits.')
    else stateText = hex(DIM_HEX, S.login.decision or '') end
    page.state:SetText(stateText)

    -- categories
    local pv = UI.preview
    local rows = {}
    for _, row in ipairs(pv and pv.rows or {}) do rows[row.cat.id] = row end
    for _, r in ipairs(page.cats) do
        local c = r.cat
        local support = S.Supported(c)
        r.support:SetText(SUPPORT_TEXT[support] or support)
        r.reload:SetText(RELOAD_TEXT[c.reload] or c.reload)
        r.use:SetChecked(name and S.CategoryOn(name, c.id) or false); try(r.use, 'Paint')
        setEnabled(r.use, name ~= nil and support ~= 'none')
        local row = rows[c.id]
        r.row = row
        local text
        if support == 'none' then text = hex(DIM_HEX, '—')
        elseif not row then text = ''
        elseif row.state == 'change' then
            text = hex(GOLD_HEX, ('%d change%s'):format(row.count, row.count == 1 and '' or 's'))
            if row.lines[1] then text = text .. hex(DIM_HEX, ' · ' .. row.lines[1]) end
        else text = STATE_TEXT[row.state] or '' end
        r.changes:SetText(text)
    end

    -- buttons
    local idle = not S.run
    setEnabled(page.save, name ~= nil and idle)
    setEnabled(page.preview, name ~= nil and saved ~= nil)
    setEnabled(page.apply, name ~= nil and saved ~= nil and idle and pv ~= nil and pv.total > 0)
    setEnabled(page.undo, idle and (S.CanUndo()))
    if last and last.reload then page.reload:Show() else page.reload:Hide() end
    local sync = syncText()
    page.sync:SetText(sync)
    UI.PaintLines()
end
UI.Refresh = function() UI.RefreshPreview(); UI.Paint() end

S.OnChange(function(what)
    if what == 'state' or what == 'settings' or what == 'profiles' or what == 'result' then UI.Paint() end
end)

---------------------------------------------------------------------------------------------
-- At login: what would change, Apply / Not now / Open (own frame).
---------------------------------------------------------------------------------------------
local ask
local function makeAsk()
    local g, T = gold(), theme()
    local f = CreateFrame('Frame', 'NgcFarmSwitcherAsk', UIParent, 'BackdropTemplate')
    f:SetSize(440, 236); place(f, 'CENTER', UIParent, 'CENTER', 0, 120)
    try(f, 'SetFrameStrata', 'DIALOG'); try(f, 'SetClampedToScreen', true)
    skin(f, T.bg, {g[1], g[2], g[3], .8})
    f.logo = f:CreateTexture(nil, 'ARTWORK'); f.logo:SetSize(28, 28); place(f.logo, 'TOPLEFT', 12, -10)
    try(f.logo, 'SetTexture', S.ICON)
    f.title = label(f, '', 48, -16, 380, 14); try(f.title, 'SetTextColor', g[1], g[2], g[3]); try(f.title, 'SetWordWrap', false)
    f.body = label(f, '', 16, -48, 408, 12)
    f.apply = button(f, 'Apply', 16, -196, 130, function()
        f:Hide()
        local ok, why = S.Apply(f.profile, {auto = true, done = UI.Report})
        if not ok then S.Say(why) end
    end)
    f.later = button(f, 'Not now', 154, -196, 130, function()
        f:Hide()
        S.Say(('"%s" not applied. Apply it on the Switcher page.'):format(f.profile or '?'))
    end)
    f.open = button(f, 'Show details', 292, -196, 132, function()
        f:Hide()
        UI.selected = f.profile
        if API and API.Open and API.Open('switcher') then doPreview() end
    end)
    if type(UISpecialFrames) == 'table' then table.insert(UISpecialFrames, 'NgcFarmSwitcherAsk') end
    f:Hide()
    return f
end
function UI.AskApply(name, pv)
    ask = ask or makeAsk()
    ask.profile = name
    ask.title:SetText(('Apply "%s" on this device?'):format(name))
    local lines = {}
    for _, row in ipairs(pv.rows) do
        if row.state == 'change' then lines[#lines + 1] = ('%s: %d change%s'):format(row.cat.name, row.count, row.count == 1 and '' or 's') end
    end
    lines[#lines + 1] = ''
    lines[#lines + 1] = hex(DIM_HEX, 'Only these categories change. A copy of the current settings is kept: Undo on the Switcher page puts it back.')
    ask.body:SetText(table.concat(lines, '\n'))
    ask:Show()
end

---------------------------------------------------------------------------------------------
-- The Edit Mode layout string (for Edit Mode -> Import on a device that lacks the layout).
---------------------------------------------------------------------------------------------
local copy
function UI.ShowLayout()
    local name = selected()
    local saved = name and S.Saved(name)
    local snap = saved and saved.data and saved.data.editmode
    if not (snap and snap.export) then
        S.Say(snap and ('Layout "%s" is a preset: nothing to import.'):format(tostring(snap.name))
            or 'This profile has no Edit Mode layout saved for this character.')
        return
    end
    if not copy then
        local g, T = gold(), theme()
        copy = CreateFrame('Frame', 'NgcFarmSwitcherLayout', UIParent, 'BackdropTemplate')
        copy:SetSize(460, 150); place(copy, 'CENTER', UIParent, 'CENTER', 0, 60)
        try(copy, 'SetFrameStrata', 'DIALOG')
        skin(copy, T.bg, {g[1], g[2], g[3], .8})
        copy.title = label(copy, '', 14, -12, 430, 13); try(copy.title, 'SetTextColor', g[1], g[2], g[3])
        dim(label(copy, 'Ctrl+C copies it. In Edit Mode: Layout menu -> Import, paste it, keep the same name.', 14, -32, 430, 11))
        copy.box = CreateFrame('EditBox', nil, copy, 'BackdropTemplate')
        copy.box:SetSize(430, 26); place(copy.box, 'TOPLEFT', 14, -58)
        skin(copy.box, {.08, .08, .09, 1}, T.controlEdge)
        try(copy.box, 'SetFontObject', 'ChatFontNormal'); try(copy.box, 'SetAutoFocus', false); try(copy.box, 'SetTextInsets', 6, 6, 0, 0)
        copy.box:SetScript('OnEscapePressed', function() copy:Hide() end)
        button(copy, 'Close', 314, -108, 130, function() copy:Hide() end)
        if type(UISpecialFrames) == 'table' then table.insert(UISpecialFrames, 'NgcFarmSwitcherLayout') end
    end
    copy.title:SetText(('Edit Mode layout "%s"'):format(tostring(snap.name)))
    copy.box:SetText(snap.export)
    copy:Show()
    try(copy.box, 'SetFocus'); try(copy.box, 'HighlightText')
end

---------------------------------------------------------------------------------------------
-- /switcher diag: what happened at the last login, in order (to check it in the client).
---------------------------------------------------------------------------------------------
function UI.Diag()
    local tr = S.DB().trace
    S.Say(('Switcher %s · this device: %s · apply at login %s, ask first %s'):format(S.VERSION, S.Device() or 'no profile',
        S.AutoOn() and 'on' or 'off', S.ConfirmOn() and 'on' or 'off'))
    if tr then
        S.Say(('Last login %s (%s, %s):'):format(when(tr.at), tostring(tr.char or '?'), tr.reload and 'UI reload' or 'login'))
        for _, e in ipairs(tr.events or {}) do S.Say(('  +%.1f s  %s'):format(e.t or 0, e.e)) end
        local c = S.login.count
        if c.ACTIONBAR_SLOT_CHANGED then S.Say(('  ACTIONBAR_SLOT_CHANGED x%d, UPDATE_BINDINGS x%d, EDIT_MODE_LAYOUTS_UPDATED x%d'):format(
            c.ACTIONBAR_SLOT_CHANGED or 0, c.UPDATE_BINDINGS or 0, c.EDIT_MODE_LAYOUTS_UPDATED or 0)) end
        S.Say('  Decision: ' .. tostring(tr.decision or S.login.decision or 'still waiting'))
    end
    local ready, need = S.LoginState()
    if not S.login.decided then S.Say('Waiting for: ' .. (ready and 'nothing' or table.concat(need, ', '))) end
    S.Say(syncText())
    S.Say('Keybind set of this character: ' .. S.Bindings.SetName(S.Bindings.Set()))
    for _, c in ipairs(S.CATEGORIES) do
        local support, why = S.Supported(c)
        S.Say(('  %s: %s%s'):format(c.name, support, why and (' (' .. why .. ')') or ''))
    end
end

---------------------------------------------------------------------------------------------
-- Module registration and chat commands
---------------------------------------------------------------------------------------------
if API and API.RegisterModule then
    API.RegisterModule({id = 'switcher', name = 'Switcher', icon = S.ICON,
        description = 'Separate bars, keys and layout per device: this device puts its own back at login.',
        Build = UI.Build, OnShow = UI.Refresh,
        shortcut = {label = 'Switcher', action = 'Open device profiles', Open = function() return API.Open('switcher') end,
            Hint = function()
                local d = S.Device()
                return d and ('This device: ' .. d .. '.') or 'No profile on this device yet.'
            end}})
end

-- Only new keys in SlashCmdList: never assign the global SlashCmdList itself (that taints it and
-- gets Blizzard's own slash commands blocked).
SLASH_NGCFARMSWITCHER1, SLASH_NGCFARMSWITCHER2 = '/switcher', '/ngcsw'
function UI.Slash(msg)
    msg = S.Trim(msg)
    local cmd, rest = msg:match('^(%S+)%s*(.*)$')
    cmd = cmd and cmd:lower()
    local function profileArg()
        local name = rest ~= '' and rest or selected()
        if rest ~= '' and not S.Profile(name) then S.Say(('No profile "%s".'):format(rest)); return nil end
        return name
    end
    if cmd == 'diag' then UI.Diag()
    elseif cmd == 'layout' then UI.ShowLayout()
    elseif cmd == 'save' then
        local name = profileArg()
        if name then
            local ok, got = S.Save(name)
            S.Say(ok and ('Saved to "%s": %s.'):format(name, table.concat(got, ', ')) or got)
        end
    elseif cmd == 'apply' then
        local name = profileArg() or S.Device()
        if name then local ok, why = S.Apply(name, {done = UI.Report}); if not ok then S.Say(why) end end
    elseif cmd == 'undo' then
        local ok, why = S.Undo(UI.Report); if not ok then S.Say(why) end
    elseif cmd == 'use' then
        local name = profileArg()
        if name then S.Assign(name); S.Say(('This device uses "%s".'):format(name)) end
    elseif cmd == 'auto' then
        local v = rest:lower()
        if v == 'on' or v == 'off' then S.SetAuto(v == 'on') end
        S.Say('Apply at login: ' .. (S.AutoOn() and 'on' or 'off') .. '.')
    elseif cmd == 'list' then
        for _, name in ipairs(S.Profiles()) do
            local saved = S.Saved(name)
            S.Say(('%s%s · %s'):format(name, name == S.Device() and ' (this device)' or '', saved and ('saved ' .. when(saved.savedAt)) or 'not saved for this character'))
        end
        if not S.Profiles()[1] then S.Say('No profiles yet.') end
    else
        if API and API.Open and API.Open('switcher') then return end
        S.Say('Needs NgcFarm: the Switcher page lives in the NgcFarm window. Commands: save, apply, undo, use <profile>, auto on|off, list, diag, layout.')
    end
    UI.Paint()
end
if SlashCmdList then SlashCmdList.NGCFARMSWITCHER = UI.Slash end
