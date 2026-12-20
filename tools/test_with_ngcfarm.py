"""NgcFarm_Switcher inside the real NgcFarm window: NgcFarm's own test harness (tools/test_main_window.lua,
mocked WoW API, Lua 5.1) loads NgcFarm's UI and Modules, then Switcher registers, its page is built with
the real NgcFarm look (NgcFarmAPI.UI) and the module menu shortcut opens its page.
NgcFarm checkout: $NGCFARM or ../NgcFarm. Skipped when it is not there.
Run: python3 -m unittest tools/test_with_ngcfarm.py"""
import os
import pathlib
import unittest

ROOT = pathlib.Path(__file__).resolve().parent.parent
NGCFARM = pathlib.Path(os.environ.get('NGCFARM', ROOT.parent / 'NgcFarm'))
HARNESS = NGCFARM / 'tools' / 'test_main_window.lua'
RUNNER = 'local failed = 0\nfor _, name in ipairs(order) do'

TEST = r'''
test('Switcher: page in the NgcFarm window', function()
    for _, name in ipairs({'MapOverlay.lua', 'Modules.lua', 'UI.lua'}) do
        assert(loadchunk(read(name), '@' .. name))('NgcFarm', ns)
    end
    local M = getmetatable(UIParent)
    for _, k in ipairs({'EnableKeyboard', 'SetPropagateKeyboardInput', 'EnableMouseWheel', 'SetTexCoord', 'SetMaxLetters',
        'SetWordWrap', 'SetDisabledTexture', 'SetAlpha', 'SetDrawLayer', 'SetHeight', 'SetJustifyH', 'SetFrameStrata',
        'SetClampedToScreen', 'HighlightText', 'SetFocus'}) do M[k] = M[k] or function() end end
    function M:GetHighlightTexture() return CreateFrame() end
    function M:IsVisible() return self.shown ~= false end
    UnitName = UnitName or function() return 'Ada' end
    HasAction = function() return false end
    GetActionInfo = function() return nil end
    PlaceAction, PickupAction, ClearCursor = function() end, function() end, function() end
    GetCursorInfo = function() return nil end
    local keys = {W = 'MOVEFORWARD'}
    GetNumBindings = function() return 1 end
    GetBinding = function() return 'MOVEFORWARD', 'H', 'W' end
    GetBindingAction = function(k) return keys[k] or '' end
    SetBinding = function(k, a) keys[k] = a end
    SaveBindings = function() end
    GetCurrentBindingSet = function() return 1 end
    local sns = {}
    for _, name in ipairs({'Core.lua', 'Categories.lua', 'UI.lua'}) do
        local f = assert(io.open(SW_ROOT .. '/' .. name, 'rb')); local text = f:read('*a'); f:close()
        assert(loadchunk(text, '@' .. name))('NgcFarm_Switcher', sns)
    end
    local S = sns.S
    S._events.scripts.OnEvent(S._events, 'ADDON_LOADED', 'NgcFarm_Switcher')
    assert(type(NgcFarmSwitcherDB) == 'table', 'own SavedVariables')
    ns.UI:Toggle()
    local panel = ns.UI.panel
    local button
    for _, b in ipairs(panel.moduleButtons) do if b.moduleID == 'switcher' then button = b end end
    assert(button and button:GetText():find('Switcher', 1, true) and button:GetText():find('NgcFarm_Switcher\\Media\\switcher', 1, true), 'Modules entry with icon')
    button.scripts.OnClick(button)
    local page = panel.modulePages.switcher
    assert(panel.tab == 'module:switcher' and page and not page.error, page and page.error and page.error:GetText())
    assert(page.logo and page.save and page.apply and page.undo and #page.cats == #S.CATEGORIES, 'page built')
    page.nameBox:SetText('Laptop'); page.new.scripts.OnClick(page.new)
    assert(S.Profile('Laptop'), 'profile made from the page')
    page.save.scripts.OnClick(page.save)
    assert(S.Saved('Laptop'), 'saved: ' .. tostring(page.msg:GetText()) .. ' key ' .. tostring(S.CharKey()))
    keys.W = nil; keys.S = 'MOVEFORWARD'
    page.preview.scripts.OnClick(page.preview)
    assert(S.UI.preview.total == 2, 'preview: W and S ' .. tostring(S.UI.preview.total))
    local sc = ns.Modules.Shortcut and ns.Modules.Shortcut('switcher')
    if sc then
        assert(sc.label == 'Switcher' and sc.action == 'Open device profiles' and sc.state == 'ready', 'shortcut')
        panel.tabs.history.scripts.OnClick()
        assert(ns.Modules.OpenShortcut('switcher') == true and panel.tab == 'module:switcher', 'opens the page')
    end
end)
'''


@unittest.skipUnless(HARNESS.exists(), 'NgcFarm checkout not found')
class WithNgcFarmTest(unittest.TestCase):
    def test_page_in_ngcfarm(self):
        from lupa.lua51 import LuaRuntime
        text = HARNESS.read_text(encoding='utf-8')
        self.assertIn(RUNNER, text)
        text = text.replace(RUNNER, TEST + "\norder = {'Switcher: page in the NgcFarm window'}\n" + RUNNER)
        lua = LuaRuntime(unpack_returned_tuples=True)
        lua.globals().ROOT = str(NGCFARM).replace('\\', '/')
        lua.globals().SW_ROOT = str(ROOT).replace('\\', '/')
        lua.globals().NO_EXIT = True
        lua.execute(text)
        self.assertEqual(lua.globals().TEST_FAILURES, 0)


if __name__ == '__main__':
    unittest.main()
