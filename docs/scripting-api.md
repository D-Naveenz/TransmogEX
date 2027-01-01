# TransmogEX REDscript modules

The package stages these directories under `red4ext/plugins/TransmogEX/Scripts/`. The TransmogEX DLL registers that directory with RED4ext at startup. Declare TransmogEX as a required dependency before importing its public modules from another mod.

| Import | Contract |
| --- | --- |
| `TransmogEX.Compatibility.IsEquipmentExAvailable` | `IsEquipmentExAvailable(game: GameInstance) -> Bool` checks that the required Equipment-EX dependency has a live outfit system for the supplied session. Call at `Session/Ready` or later. |
| `TransmogEX.Player.{ReadNudityPermission, NudityPermission}` | `ReadNudityPermission(game: GameInstance) -> NudityPermission` reads the game's effective permission. Results are `Allowed`, `Disallowed`, or `Unavailable` when the customization system is absent. |
| `TransmogEX.Player.{GetPlayerPuppet, PlayerPuppetRole}` | `GetPlayerPuppet(game: GameInstance, role: PlayerPuppetRole) -> wref<gamePuppet>` resolves `Controllable`, `Inventory`, `PhotoMode`, or `Customization`. Check `IsDefined` before use. Resolve previews after their corresponding initialization and release references when they close. |
| `TransmogEX.Diagnostics.{Info, Trace}` | `Info(source: String, message: String) -> Void` writes to Codeware's TransmogEX mod log under `r6/logs/mods/`. `Trace(source: String, message: String) -> Void` includes up to 12 REDscript stack frames. Use a stable source name for your mod or feature. |

The player and compatibility functions are read-only. Features decide when to read or cache engine state. The underwear feature owns its hooks, policy, and counters in `TransmogEX.Features.Underwear`.

Wardrobe controls and session callbacks live in `TransmogEX.Features.Wardrobe`. Import the documented `TransmogEX.Wardrobe`, `TransmogEX.Presets`, and `TransmogEX.Interactions` interfaces for integrations.

## Reserved outfits

Import `TransmogEX.Presets.{GetApiVersion, RegisterReservedPreset, GetPresetInfo, UpdateOwnedPreset}` and `TransmogEX.Wardrobe.{PresetInfo, PresetPart, PresetResult}`. The current API version is 1. CET consumers can call the matching methods on the `TransmogEX.Wardrobe.WardrobeSystem` scriptable system.

- `RegisterReservedPreset(game, ownerNamespace, presetKey, displayName, credential, initialParts)` registers an outfit after session readiness and returns a `PresetResult`. Use letters, digits, and underscores for the namespace and key. TransmogEX uppercases both and joins them with a dot. The resulting ID can contain up to 32 characters. `TXEX` belongs to TransmogEX. Use a unique namespace and keep a stable, private credential in the owner mod. If the CET adapter is still initializing, registration returns `Unavailable`.
- On migrated saves, use a mod ID of 1–12 ASCII letters or digits and a display name without periods. TransmogEX derives `MODID.DisplayName` and keeps `MODID.PRESETKEY` as an alias. Use one credential for all reservations under a mod ID. An ordinary outfit and a reserved outfit can share a display name. Two new reservations with the same mod ID and display name conflict.
- Each optional `PresetPart` carries an `ItemID` and a `TweakDBID` slot. An empty slot uses Equipment-EX's item mapping. Registration uses these parts on first creation and returns `AlreadyRegistered` on subsequent calls by the same owner. An existing ordinary outfit under the same ID returns `Conflict`.
- Use `PresetInfo.canEditContents` to check whether Wardrobe permits editing an outfit’s items. The built-in `TXEX.NUDE` reservation has both `isLocked` and `canEditContents` set. Its identity is protected and its parts belong to the player. Wardrobe deletion is restricted to ordinary outfits. CET deletion requires a user-managed, unlocked reservation. Registration and owner updates return `Unavailable` until that save's catalog has connected.
- `UpdateOwnedPreset(game, id, credential, parts)` explicitly replaces the saved outfit contents. Make this call in response to an owner action so routine startup preserves the player's edits. It returns `Denied` on an ownership mismatch and `Busy` while the player is editing that outfit. `GetPresetInfo(game, id)` returns a copy of the label, owner namespace, and reservation status.
- While TransmogEX is installed, removing a preset's owner preserves the reservation and player edits. Loading with TransmogEX and its required dependents removed leaves the original Equipment-EX outfit data and internal names in the save.

TransmogEX stores these presets in its own save catalog. Use `WardrobeSystem.ListPresets()` for IDs, `GetPresetParts(id)` for a copy of the saved parts, and `ApplyPreset(id)` to apply an owned preset. `ApplyPreset` reports whether the request was accepted. If items are missing, the available parts are applied, and `IsPresetApplied(id)` remains false for the incomplete appearance.

## Apartment wardrobe choices

Resolve `TransmogEX.Wardrobe.WardrobeSystem.Get(game)` after session readiness. `ListApartmentPresets()` returns IDs in display order, starting with the locked undress preset when it is present. It returns an empty list while Equipment-EX is blocked or Wardrobe is unavailable. Use `GetPresetInfo(id)` for labels.

Call `EquipApartmentPreset(id)` in response to an explicit choice. It rechecks the ID against the current catalog and returns false while a direct wardrobe edit is in progress, if the option is unavailable, or if Equipment-EX declines the change.

## Temporary interaction clothing

Import `TransmogEX.Interactions.{GetApiVersion, Begin, End, Complete}` and `TransmogEX.Wardrobe.InteractionKind`. The current API version is 1. The CET equivalents are `BeginInteraction`, `EndInteraction`, and `CompleteInteraction`.

Call `Begin(actor, kind, source)` with the live actor, `Shower` or `Toilet`, and a stable source name. A positive handle identifies the clothing change. Zero means TransmogEX declined the request or the adapter is unavailable. Keep the same handle through pose changes. Use `Complete(game, handle)` after a normal exit to honor the player's restore preference, and `End(game, handle)` to restore the original appearance. Repeating an end call or passing a stale handle leaves the current interaction alone. Session exit and actor disappearance release the active change.

Consumers that need to time a fade from CET can read `GetMod("TransmogEX").InteractionClothing` after session readiness and check `version == 1`. Call `begin(actor, kind, source)` with the exposed `Shower` or `Toilet` constant and a stable string. `changedClothing(handle)` reports whether entry changed an attachment. `finish(handle, completed)` ends the same lease and returns true if it restored the prior clothing. Pass true on normal exit to honor the player's retention preference. `canRedress()` and `redress()` query and consume the retained outfit. Treat a zero handle as a declined request.

## Apartment locations

Import `TransmogEX.Locations.{LocationInfo, LocationSystem}`. From redscript, call `LocationSystem.Get(game)`. From CET, resolve `TransmogEX.Locations.LocationSystem` through `Game.GetScriptableSystemsContainer()`. Check that the system is available and that `GetApiVersion()` returns 1.

- `GetApartmentLocation(n"Glen", n"Wardrobe")` returns a snapshot of a built-in fixture. Apartment keys are `H10`, `Northside`, `Japantown`, `Glen`, and `CorpoPlaza`. Standard fixture keys are `Wardrobe`, `Shower`, `Toilet`, and `TowelRack`. `H10.StoryShower` is the separate story workspot. Unknown keys return null.
- `GetLocation(owner, group, key)` and `ListLocations(owner, group)` use case-sensitive CNames. Use `TXEX` for built-in entries. Each result has a position, a quaternion orientation, and an optional local vanilla node reference.
- The existing position, orientation, and node identify the fixture. Each snapshot also has `prompt` and `animation` anchors with `position`, `orientation`, and `source`. Source values are `Unspecified` for existing custom registrations, `Engine` for stock triggers, and `Registry` for TransmogEX anchors. A registry anchor reports the effective calibrated transform when present.
- `RegisterLocation(info, credential)` accepts a caller-owned namespace, group, key, kind, finite position, and unit quaternion. Kind values are 1 for wardrobes, 2 for showers, 3 for toilets, and 4 for towel racks. Registration returns 0 for invalid input, 1 for added, 2 for already registered, 3 for a conflicting record, and 4 for a denied namespace or credential. Use the same nonempty credential for later entries under that namespace.
- Custom entries are process-local. Registration makes a location available for lookup and lets a prompt definition refer to it by owner, group, and key.

### Apartment presence

After session readiness, call `LocationSystem.Get(game).GetCurrentApartment()` for the current supported apartment key. It returns `n""` before a usable observation or outside a supported interior. Use `HasApartmentPresenceSample()` to distinguish those states. `SupportsApartmentPresence(apartment)` covers H10, Northside, Japantown, Glen, and CorpoPlaza. `AllowsApartmentWork(apartment)` allows work for uncovered apartments or while observation is unavailable. Use it to gate apartment-scoped features.

When a save restores the player inside an apartment before the stock district fires, the initial snapshot uses that apartment's stock trigger footprint and floor span. The normal district signal takes over when the player crosses the threshold.

To subscribe, import `TransmogEX.Locations.ApartmentPresenceChanged` and wrap `PlayerPuppet.OnTransmogEXApartmentPresenceChanged(event)`. Read `event.previous` and `event.current` after calling the wrapped method. Delivery runs on the controllable player after the snapshot is updated. Existing subscribers receive changes only. Read the current snapshot when attaching late. During teardown, the snapshot is cleared even if the player is already unavailable for notification.

## Declarative world prompt choices

Use TweakXL YAML under `r6/tweaks/` to append an action to a TransmogEX toilet or towel rack or define an independent world prompt. Give each row a unique TweakDBID. A named action is delivered as a `TransmogEX.Locations.PromptActionSelected` player event. The provider handles it by wrapping `PlayerPuppet.OnTransmogEXPromptActionSelected` and matching the action or definition ID. [TweakXL YAML format](https://github.com/psiberx/cp2077-tweak-xl/wiki/YAML-Tweaks)

```yaml
TransmogEX.PromptV1.rows:
  - !append-once t"ExampleMod.CheckRack"
ExampleMod.CheckRack.group: n"H10"
ExampleMod.CheckRack.location: n"TowelRack"
ExampleMod.CheckRack.action: n"ExampleMod.CheckRack"
ExampleMod.CheckRack.label: '"Check supplies"'
ExampleMod.CheckRack.icon: t"ChoiceCaptionParts.UseIcon"
ExampleMod.CheckRack.important: false
```

The default owner is `TXEX`. Set `.owner` to your namespace to refer to a registered location. For a standalone fixture, specify `.owner` and `.position` as a Vector3 such as `{ x: -1381.05, y: 1275.73, z: 124.05 }`. An optional `.node` CName uses its live asset transform when available. Rows attached to the same location follow TweakXL array order and display after the device's own actions. The icon and yellow priority are optional. The HUD dims a row after selection for the current session.
