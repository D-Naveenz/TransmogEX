package.path = "scripts/cet/?.lua;" .. package.path
IsDefined = function(value) return value ~= nil end

local camera = require("bathroom_camera")
local function devices()
    return {
        SetBathroomShot = function(self, player, toilet)
            self.player, self.toilet = player, toilet
        end,
        TickBathroomShot = function(self, immediate)
            self.immediate = immediate
            self.ticks = (self.ticks or 0) + 1
            return self.player ~= nil
        end
    }
end

local first, second, player = devices(), devices(), {}
camera.update(first, player, true)
camera.frame()
assert(first.player == player and first.toilet and first.ticks == 1)
camera.update(first, nil)
camera.frame()
camera.frame()
assert(first.player == nil and first.ticks == 2)

camera.update(first, player, false)
camera.update(second, player, true)
assert(first.player == nil and first.immediate and second.player == player)
camera.reset()
assert(second.player == nil and second.immediate)
