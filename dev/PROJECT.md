# Collared — project workspace

WoW roleplay addon with two builds from one source tree:

| Build | Target | toc | Clients |
|---|---|---|---|
| 1.12 | Vanilla 1.12 API (Turtle WoW, Octowow, etc.) | `Collared.toc` | Turtle, Octowow |
| Forever | WoW Forever (modern client, LUA 5) | `Collared_Mainline.toc` | WoW Forever |

Both tocs load the same `.lua` files. When adding a file, **add it to both tocs**
(see the 2026-12-18 bug: Weights files were added to `Collared.toc` only, which
crashed the WoWF Options UI). Compatibility shims live in `Compat112.lua`
(1.12 client) and `CompatModern.lua` (Forever).

## Layout

```
(root)       the addon itself: .toc, .lua, media/, Bindings.xml, README.md
dev/         everything else; the game and the release zip ignore it
dev/refs/    third-party reference sources, read-only, not part of the build
  totalRP3/              Total RP 3 3.5.5
  totalRP3_Data/         TRP3 data pack
  totalRP3_Extended/     TRP3_Extended 2.3.7
  totalRP3_Extended_ImpExport/
  totalRP3_Extended_Tools/
  TurtleRP-main/         TurtleRP (master branch snapshot)
  TurtleRP-2.0.3/        TurtleRP 2.0.3 release
dev/docs/    audits and notes
```

TurtleRP is reference-only for now — Collared has no code references to it yet.
It may matter later for RP context on Turtle WoW (e.g., species/gender conventions).

## TRP3 integration

Collared reads TRP3 character data (names, pronouns, descriptors) and can post
to TRP3. Files that touch TRP3: Bonds, Collar, Compat112, CompatModern, Control,
InspectWindow, MainWindow, OfferWindows, Options, TestMode, Tokens, UI.
Key globals used: `TRP3_API`, `TRP3_DB`, `TRP3_Extended`, `TRP3_ITEM_USED`, `TRP3Name`.

When working on TRP3 interop, consult `dev/refs/totalRP3/` and `dev/refs/totalRP3_Extended/`
for the real API surface (registration, `TRP3_API.account`, character objects,
Extended's extra fields) rather than guessing.

## Workflow notes

- The repo root is the addon folder; keep anything the game doesn't load in `dev/`. `dev/refs/` is read-only reference material.
- Test in game: clone the repo as `Interface/AddOns/Collared`, then `/reload`.
- Version string: `ns.VERSION` in `Core.lua`.
