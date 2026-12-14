# TransmogEX REDscript modules

The package stages these directories under `r6/scripts/TransmogEX/`. Declare TransmogEX as a required dependency before importing its public modules from another mod.

| Import | Contract |
| --- | --- |
| `TransmogEX.Compatibility.IsEquipmentExAvailable` | `IsEquipmentExAvailable(game: GameInstance) -> Bool` checks for the Equipment-EX outfit type and its live session system. Call at `Session/Ready` or later. Returns `false` when either is missing and reevaluates on each call. An integration that calls Equipment-EX methods still needs its own compile-time compatibility for those methods. |
| `TransmogEX.Player.{ReadNudityPermission, NudityPermission}` | `ReadNudityPermission(game: GameInstance) -> NudityPermission` reads the game's effective permission. Results are `Allowed`, `Disallowed`, or `Unavailable` when the customization system is absent. |
| `TransmogEX.Player.{GetPlayerPuppet, PlayerPuppetRole}` | `GetPlayerPuppet(game: GameInstance, role: PlayerPuppetRole) -> wref<gamePuppet>` resolves `Controllable`, `Inventory`, `PhotoMode`, or `Customization`. Check `IsDefined` before use. Resolve previews after their corresponding initialization and release references when they close. |
| `TransmogEX.Diagnostics.{Info, Trace}` | `Info(source: String, message: String) -> Void` writes to the TransmogEX RED4ext log with the supplied source. `Trace(source: String, message: String) -> Void` includes up to 12 REDscript stack frames. Use a stable source name for your mod or feature. |

The player and compatibility functions are read-only. Features decide when to read or cache engine state. The compatibility and diagnostics modules own their respective native bridges. The underwear feature owns its hooks, policy, and counters in `TransmogEX.Features.Underwear`.
