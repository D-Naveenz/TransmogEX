# TransmogEX REDscript modules

The package stages these directories under `r6/scripts/TransmogEX/`. Declare TransmogEX as a required dependency before importing its public modules from another mod.

| Import | Contract |
| --- | --- |
| `TransmogEX.Compatibility.IsEquipmentExAvailable` | `IsEquipmentExAvailable(game: GameInstance) -> Bool` checks for the Equipment-EX outfit type and its live session system. Call at `Session/Ready` or later. Returns `false` when either is missing and reevaluates on each call. An integration that calls Equipment-EX methods still needs its own compile-time compatibility for those methods. |
| `TransmogEX.Player.{ReadNudityPermission, NudityPermission}` | `ReadNudityPermission(game: GameInstance) -> NudityPermission` reads the game's effective permission. Results are `Allowed`, `Disallowed`, or `Unavailable` when the customization system is absent. |
| `TransmogEX.Player.{GetPlayerPuppet, PlayerPuppetRole}` | `GetPlayerPuppet(game: GameInstance, role: PlayerPuppetRole) -> wref<gamePuppet>` resolves `Controllable`, `Inventory`, `PhotoMode`, or `Customization`. Check `IsDefined` before use. Resolve previews after their corresponding initialization and release references when they close. |
| `TransmogEX.Diagnostics.{Info, Trace}` | `Info(source: String, message: String) -> Void` writes to the TransmogEX RED4ext log with the supplied source. `Trace(source: String, message: String) -> Void` includes up to 12 REDscript stack frames. Use a stable source name for your mod or feature. |

The player and compatibility functions are read-only. Features decide when to read or cache engine state. The compatibility and diagnostics modules own their respective native bridges. The underwear feature owns its hooks, policy, and counters in `TransmogEX.Features.Underwear`.

## Reserved outfits

Import `TransmogEX.Presets.{GetApiVersion, RegisterReservedPreset, GetPresetInfo, UpdateOwnedPreset}` and `TransmogEX.Wardrobe.{PresetInfo, PresetPart, PresetResult}`. The current API version is 1. CET consumers can call the matching methods on the `TransmogEX.Wardrobe.WardrobeSystem` scriptable system.

- `RegisterReservedPreset(game, ownerNamespace, presetKey, displayName, credential, initialParts)` registers an outfit after session readiness and returns a `PresetResult`. Use letters, digits, and underscores for the namespace and key. TransmogEX uppercases both and joins them with a dot. The resulting ID can contain up to 32 characters. `TXEX` belongs to TransmogEX. Use a unique namespace and keep a stable, private credential in the owner mod. If the CET adapter is still initializing, registration returns `Unavailable`.
- Each optional `PresetPart` carries an `ItemID` and a `TweakDBID` slot. An empty slot uses Equipment-EX's item mapping. Registration uses these parts on first creation and returns `AlreadyRegistered` on subsequent calls by the same owner. Duplicate display names are allowed. An existing ordinary outfit under the same ID returns `Conflict`.
- After a successful registration, TransmogEX replaces one ordinary outfit with the same display label. It prefers an exact match, otherwise it requires a unique case-insensitive match. Replacement discards the ordinary outfit's contents and retains the reserved outfit and its edits under its internal ID. This migration is recorded once per managed preset. A failed delete is retried on registration, and matches with another reserved outfit are skipped.
- `UpdateOwnedPreset(game, id, credential, parts)` explicitly replaces the saved outfit contents. Make this call in response to an owner action so routine startup preserves the player's edits. It returns `Denied` on an ownership mismatch and `Busy` while the player is editing that outfit. `GetPresetInfo(game, id)` returns a copy of the label, owner namespace, and reservation status.
- While TransmogEX is installed, removing a preset's owner preserves the reservation and player edits. Loading with TransmogEX and its required dependents removed leaves the original Equipment-EX outfit data and internal names in the save.

## Temporary interaction clothing

Import `TransmogEX.Interactions.{GetApiVersion, Begin, End}` and `TransmogEX.Wardrobe.InteractionKind`. The current API version is 1. The CET equivalents on the scriptable system are `BeginInteraction` and `EndInteraction`.

Call `Begin(actor, kind, source)` with the live gameplay actor, `Shower` or `Toilet`, and your mod's stable source name after the interaction actor is ready. The positive handle represents the active clothing change. Zero means TransmogEX declined the request or the adapter is unavailable. Keep the same handle through pose changes and call `End(game, handle)` on exit or cancellation. Repeating an end call or passing a stale handle leaves the current interaction alone. TransmogEX releases its active change on session exit and actor disappearance.
