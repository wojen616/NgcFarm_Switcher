# Changelog

## 1.0.2 — Tooltips (2026-12-30)
- Server sync shows the current login behavior. Hold Shift for sync commands and how to undo them.

## 1.0.1 (2026-12-21)
- Clearer texts: messages name the *Save current* button; the Edit Mode import path is written the same
  everywhere (*Edit Mode: Layout menu -> Import*); a skipped apply says where to apply it; shorter TOC
  note. No behaviour changes.

## 1.0.0 (2026-12-20)
- First version: NgcFarm module **Switcher** (Modules list, module menu, `/switcher`).
- Named device profiles; each installation is assigned one by you (own SavedVariables, never guessed).
- Categories, each switchable per profile: action bars (spells, items, macros, sets, pets, mounts,
  empty buttons), keybinds (current set, never switched), Edit Mode active layout (by name, export
  string kept), interface settings (fixed CVar list, never secure ones), EllesmereUI profile.
- Support, reload and where-kept shown per category; Preview; backup before every apply; Undo;
  result checked after applying.
- At login (not on /reload): waits for spells, bindings, Edit Mode layouts and 3 s of quiet; asks
  first (default) or applies directly; never in combat (waits for the fight to end).
- Read-only server sync line (synchronizeBindings/Macros/Settings/Config) with how to turn keybind
  sync off; `/switcher diag` shows the last login's order.
