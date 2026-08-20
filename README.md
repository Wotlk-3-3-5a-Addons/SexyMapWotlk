# SexyMap — WotLK 3.3.5a port

A port of **SexyMap** to the **3.3.5a (build 12340)** client used by Warmane, AzerothCore
and other WotLK private realms.

SexyMap reshapes and restyles your minimap: custom shapes, borders and presets, a movable
clock, coordinates, zone text, a HUD map, and — most usefully — it tidies away the ring of
addon buttons cluttering the minimap edge.

---

## What this port is

The upstream package ships a `Wrath` codepath, but that targets **Wrath Classic**
(interface `30405`), not 3.3.5a. Wrath Classic's API is far newer, so the stock addon
throws errors on login and never finishes loading on a 12340 client.

Rather than gutting the addon, this port adds a **compatibility shim** — `Compat.lua` and
`Compat.xml`, loaded first — that polyfills the missing globals and frame methods so both
SexyMap's own code and its bundled retail Ace3 libraries run unmodified.

Every polyfill is **guarded**: it only defines what is genuinely absent, and never
overwrites an implementation another addon already installed.

---

## Installation

1. Download the addon (or grab the `SexyMap.zip` release).
2. Extract so that you end up with:

   ```
   World of Warcraft 3.3.5a\Interface\AddOns\SexyMap\SexyMap.toc
   World of Warcraft 3.3.5a\Interface\AddOns\SexyMap\Compat.lua
   World of Warcraft 3.3.5a\Interface\AddOns\SexyMap\...
   ```

   The folder **must** be named `SexyMap` — not `SexyMap-main`, which is what GitHub's
   "Download ZIP" gives you. Rename it.
3. Restart the game client (or `/reload`).
4. Tick **SexyMap** in the AddOns list.

The `media`, `shapes` and `localization` folders must come along — the shapes and borders
are texture files, and a missing one shows as a blank or green square.

---

## Usage

| Command | What it does |
|---|---|
| `/sexymap` | Open the configuration window |
| `/minimap` | Same thing |

Everything is configured through that window — there are no other slash commands. The
config is also reachable from **Interface → AddOns → SexyMap**.

### What you can change

- **Shapes** — circle, square, diamond, hexagon, octagon, heart, snowflake, route66 and
  the corner/edge variants.
- **Borders & presets** — a large set of ready-made looks, plus per-texture control over
  colour, alpha, size and draw layer.
- **Buttons** — fade minimap buttons out until you hover, drag them onto a custom arc, or
  hide them entirely.
- **Clock**, **Coordinates**, **Zone text** — toggle, reposition and restyle each.
- **HUD map** — a large translucent map overlay.
- **Ping** — shows who pinged the minimap and where.

Settings are stored in `SexyMap2DB`. To wipe them, delete
`WTF\Account\<ACCOUNT>\SavedVariables\SexyMap.lua` while logged out.

---

## What the shim provides

`Compat.lua` polyfills the following, each only when missing:

| Namespace / API | Why it's needed |
|---|---|
| `C_Timer` — `After`, `NewTimer`, `NewTicker` | Used throughout; backed by a single `OnUpdate` driver with `pcall`-wrapped callbacks |
| `C_CVar` | Namespaced wrapper over the old global CVar functions |
| `C_AddOns` | Namespaced wrapper over the old global addon functions |
| `C_Calendar.GetNumPendingInvites` | Read by the button collector |
| `C_EventUtils.IsEventValid` | Used by the Ping module |
| `C_Map` | Coordinates. 3.3.5a returns x,y directly from `GetPlayerMapPosition` and has no `uiMapID`s, so the shim fakes a map id and adapts the call |
| `securecallfunction` | Required by the modern `CallbackHandler-1.0` |
| `Settings` | The bundled AceConfigDialog is the retail 12.0 build and registers a canvas via the retail Settings API; the shim maps that onto 3.3.5a's `InterfaceOptions` panels |
| `Mixin`, `CreateFromMixins`, `BackdropTemplateMixin` | Used pervasively by retail-era code |
| `MinimapCompassTexture` | Retail-only frame the rotate / north-tag code pokes at |
| `SetShown`, `SetSize`, and assorted no-op frame methods | Added to the shared `__index` method tables for Frame, Button and the other widget types |

`Compat.xml` additionally registers an **empty virtual `BackdropTemplate`**, so the many
`CreateFrame(..., "BackdropTemplate")` calls in the retail code resolve. 3.3.5a frames
already provide `SetBackdrop` natively, so the template needs no body.

---

## The bundled libraries are deliberately not loaded

This is the part most likely to bite you if you re-sync from upstream, so it's worth
understanding.

SexyMap ships **retail** copies of several shared libraries. `LibStub` always keeps the
**highest version number** it is handed, regardless of which addon supplied it — so if
SexyMap's copies load, they hijack those libraries **for every addon on your client**, and
some of them don't work correctly on 3.3.5a. The visible symptom is mis-rendered minimap
icons for **WeakAuras, Grid and Skada**.

So `embeds.xml` comments these four out:

```
Libs\CallbackHandler-1.0
Libs\LibDataBroker-1.1
Libs\LibSharedMedia-3.0
Libs\LibDBIcon-1.0
```

Other addons on a typical WotLK client — Bartender4, DBM, Grid and friends — load first
and provide **3.3.5a-native** versions of all four. SexyMap then picks those up through
`LibStub` and works fine.

The libraries that **are** still loaded (`LibStub`, AceGUI-3.0, AceConfigRegistry-3.0,
AceConfigDialog-3.0, the SharedMedia widgets and LibDDI-1.0) are only used by SexyMap's
own config UI and don't cause the same collision.

**If you run a very minimal addon set** and nothing else supplies those four libraries,
SexyMap's config may fail to open. In that case uncomment them in `embeds.xml` — but
expect the minimap-icon rendering issue to come back.

---

## Files changed from upstream

| File | Change |
|---|---|
| `Compat.lua` | **New.** The compatibility shim |
| `Compat.xml` | **New.** Registers `BackdropTemplate`, loads `Compat.lua` first |
| `SexyMap.toc` | Interface set to `30300`; loads `Compat.xml` before everything else; trimmed to the Wrath file list |
| `embeds.xml` | Four colliding libraries commented out (see above) |
| `SexyMap_Wrath.lua` | 3.3.5a API adjustments |
| `Borders_Classic.lua` | 3.3.5a API adjustments |
| `Buttons_Classic.lua` | 3.3.5a API adjustments |

The Cata / Mists / TBC / Vanilla `.toc` files and their init stubs are left in place but
unused on this client.

---

## Troubleshooting

**Errors on login, or the addon never loads.**
Confirm `Compat.xml` is the **first** entry in `SexyMap.toc` — the shim has to be in place
before any other file runs.

**Minimap icons look wrong in WeakAuras / Grid / Skada.**
Something re-enabled the bundled libraries. Check that those four entries in `embeds.xml`
are still commented out.

**The config window won't open on a minimal addon set.**
Nothing else is providing the four skipped libraries. Uncomment them in `embeds.xml`,
accepting the trade-off described above.

**Blank, green or missing shapes and borders.**
The `media` and `shapes` folders didn't come along with the extract, or a `.blp` / `.tga`
was lost. Re-extract the whole folder.

**Buttons vanish entirely.**
That's a SexyMap feature, not a bug — check the **Buttons** section of the config for a
fade or hide rule you set earlier.

---

## Playing well with MinimapButtonButton

If you also run [MinimapButtonButton](https://github.com/Flawlessdawdwa/CollectMinimapIcons),
pick **one** of them to manage your minimap buttons. Both reparent the same frames, and
letting them fight produces buttons that flicker between the two layouts.

The simplest split: let MinimapButtonButton own the buttons, and leave SexyMap's **Buttons**
module doing nothing — use SexyMap purely for the map's shape, border and text.

---

## Compatibility

- **Client:** 3.3.5a (build 12340) only. Interface version `30300`.
- **Realms:** Warmane, AzerothCore, TrinityCore and Blizzlike private realms.
- **Dependencies:** none hard. Uses another addon's `CallbackHandler-1.0`,
  `LibDataBroker-1.1`, `LibSharedMedia-3.0` and `LibDBIcon-1.0` when present.

---

## Credits

SexyMap by **Funkeh**, formerly **Antiarc** — https://github.com/funkydude/SexyMap
3.3.5a compatibility shim and port in this repository.

Upstream licensing and authorship are unchanged; this repository only adds the shim and the
load-order / library changes described above.
