# Cyber Engine Tweaks adapters

Place TransmogEX Lua sources here when a feature needs CET. The entry point will be `init.lua` under `bin/x64/plugins/cyber_engine_tweaks/mods/TransmogEX/` in the game. Use `onInit` before accessing `Game`, reflected types, or other CET mods. [CET scripting lifecycle](https://wiki.redmodding.org/cyber-engine-tweaks/upgrade-guide)

The wardrobe adapter resolves Equipment-EX methods through Codeware reflection. The interaction adapters normalize scene signals and hand the selected actor to the clothing service. The clothing service owns temporary attachments and their restoration. Preset ownership is saved by the redscript wardrobe system. CET settings live in TransmogEX's own `settings.json`.

The overlay has **Features**, **Presets**, and **Settings** tabs. Preset names, physical wardrobe visibility, and the selected shower outfit belong to the current save. Bathroom enable switches, toilet clothing groups, and the two restore preferences belong to CET settings. The registry is shared with redscript through the [location API](../redscript/README.md#apartment-locations).
