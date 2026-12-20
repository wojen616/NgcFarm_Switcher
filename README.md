# NgcFarm Switcher

An [NgcFarm](https://github.com/wojen616/NgcFarm) module (NgcFarm window → **Modules → Switcher**, the
module menu, or `/switcher`) that keeps **separate settings per device**, for example *Laptop*,
*Steam Deck* and *Steam Machine*, so logging in on one computer does not leave you with the bars,
keys and layout made on another.

Each installation of the game (its own `WTF` folder) is assigned one profile **by you**. At login,
once the game has your character's data from the server, that installation puts its own profile back.

## Set up, once per device

1. Log in on the device with the character, arrange bars, keys and layout the way you want them there.
2. Switcher page: type the device's name (e.g. `Steam Deck`), **New**.
3. **Use on this device**: this installation now uses that profile (kept in
   `WTF\Account\<account>\SavedVariables\NgcFarm_Switcher.lua`, read only by this installation;
   the computer's name is never guessed).
4. **Save current**: stores this character's current settings in the profile. Do it for every
   character you play on this device (a profile holds each character separately).
5. Leave **Apply at login** on. **Ask first** (on) shows what would change at login, with *Apply*,
   *Not now* and *Show details*; off applies directly.

Do the same on the other device with its own profile name. After changing your layout on a device,
**Save current** again.

## Categories

Each category can be switched off per profile (**Use**). The page shows for each one whether this
client supports it, whether applying it may need `/reload`, and what Apply would change.

| Category | Support in WoW Forever | Where the game keeps it | Reload |
|---|---|---|---|
| Action bars | Supported: spells, items, macros, equipment sets, pets, mounts, empty buttons. | Server, per character, always (no setting keeps them local). | No |
| Keybinds | Supported: every key (game actions, action buttons, addon `CLICK` keys, spells/items/macros on keys). | Server when `synchronizeBindings` is 1, else this installation. | No |
| Edit Mode layout | Partial: selects the active layout by name. | Server (account/character layouts) unless settings sync is off. | No |
| Interface settings | Supported: a fixed list of CVars (UI scale, camera, mouse, auto loot, soft target, casting, chat, nameplates...). Off by default. | Per setting, as the game reports it (`C_CVar.GetCVarInfo`). | Sometimes |
| EllesmereUI profile | Supported when EllesmereUI is loaded (its public functions). Off by default. | This installation only. | Sometimes (EllesmereUI says when) |

### Limits

- **Never in combat**: a change waits for the fight to end (the page and chat say so); a run that a
  fight interrupts goes on afterwards.
- **Action bars**: spells this character does not know and items not in your bags cannot be placed
  (listed after applying). A macro missing on this device is made from the profile (Undo deletes it
  again); an existing macro is never changed. Flyouts and other special buttons are left as they are.
- **Keybinds** go into the set the character uses now (account-wide or *Character Specific
  Keybindings*). Switcher never switches the set: going back to account keys would erase character keys.
- **Edit Mode**: what a layout *contains* is not written (`C_EditMode.SaveLayouts` from an addon can
  taint Edit Mode). A layout missing on this device: `/switcher layout` shows its export string;
  Edit Mode → Import, same name. If you ever see *action blocked* messages after a layout switch,
  switch the Edit Mode category off.
- **Interface settings**: settings the client marks secure, read-only or locked are never written.
  Graphics and sound live in each installation's `Config.wtf` anyway and are not touched.
- **Other addons**: only EllesmereUI, through its own profile functions. Other addons keep their
  SavedVariables per installation already.
- Nothing is done on `/reload` (the server sends nothing new then), only at login.

## Safety

- **Preview changes** lists everything Apply would change; nothing is changed by it.
- Before every apply, the current state of the categories it changes is copied for the character:
  **Undo last apply** puts it back.
- After applying, every category is read again; what did not take is listed (page and chat).
- Only the categories switched on, and only out of combat. No game file is touched;
  `synchronizeBindings` and `Config.wtf` are never changed. No helper program.

## Server sync

The bottom line of the page shows this installation's `synchronizeBindings`, `synchronizeMacros`,
`synchronizeSettings` and `synchronizeConfig` (read only). With keybind sync on, the server copy is
loaded at login, Switcher puts this device's keys back, and the game sends them to the server again.
To keep keybinds only on one device, type there in chat:

```
/console synchronizeBindings 0
```

(`/console synchronizeBindings 1` undoes it; the same for macros and settings.) Action bars stay on
the server whatever you set: that is why Switcher restores them at login.

## Commands

`/switcher` (or `/ngcsw`) opens the page · `save [profile]` · `apply [profile]` · `undo` ·
`use <profile>` · `auto on|off` · `list` · `layout` (Edit Mode export string) ·
`diag` (the last login in order: when each signal came from the server, what was decided; sync
settings; key set; support per category).

## Login order

PLAYER_ENTERING_WORLD (login, not reload) → SPELLS_CHANGED → UPDATE_BINDINGS / BINDINGS_LOADED →
EDIT_MODE_LAYOUTS_UPDATED → 3 s without new action bar / binding data → apply (or ask). Signals that
never come stop being waited for after 8 s; after 30 s it goes on anyway. `/switcher diag` shows the
real order and times of the last login.

## Tests

`python3 -m unittest tools/test_switcher.py` (Lua 5.1 through `lupa`, mocked WoW API).
