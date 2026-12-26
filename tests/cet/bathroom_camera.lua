package.path = "mod/TransmogEX/bin/x64/plugins/cyber_engine_tweaks/mods/TransmogEX/?.lua;" .. package.path
IsDefined = function(value) return value ~= nil end

local camera = require("bathroom_camera")
local function devices(state)
    return {
        SetBathroomShot = function(_, player, toilet)
            state.player, state.toilet = player, toilet
        end,
        TickBathroomShot = function(_, immediate)
            if immediate then state.immediate = state.immediate + 1 end
            state.ticks = (state.ticks or 0) + 1
            return state.player ~= nil
        end
    }
end

local first, second, player = { immediate = 0 }, { immediate = 0 }, {}
camera.update(devices(first), player, true)
camera.frame()
assert(first.player == player and first.toilet and first.ticks == 1)
camera.update(devices(first), player, true)
camera.frame()
camera.update(devices(first), player, true)
camera.frame()
assert(first.player == player and first.ticks == 3 and first.immediate == 0)

camera.update(devices(first), nil)
camera.frame()
camera.frame()
assert(first.player == nil and first.ticks == 4 and first.immediate == 0)

camera.update(devices(first), player, false)
camera.reset()
assert(first.player == nil and first.immediate == 1)
camera.update(devices(second), player, true)
assert(second.player == player and second.toilet)
camera.reset()
assert(second.player == nil and second.immediate == 1)
