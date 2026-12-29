package.path = "mod/TransmogEX/bin/x64/plugins/cyber_engine_tweaks/mods/TransmogEX/?.lua;" .. package.path
IsDefined = function(value) return value ~= nil end

local requests, releases = 0, 0
local provider = {
    keepThirdPerson = function(owner, priority, duration)
        assert(owner == "TransmogEX.InteractionCamera" and priority == 40 and duration == 2)
        requests = requests + 1
        return 1
    end,
    release = function(owner)
        assert(owner == "TransmogEX.InteractionCamera")
        releases = releases + 1
    end
}
GetMod = function(name)
    assert(name == "immersive_third_person")
    return { perspective = provider }
end

local camera = require("bathroom_camera")
camera.coordinate(true, 0)
camera.coordinate(true, 0.1)
camera.coordinate(true, 0.8)
assert(requests == 2)
camera.reset()
camera.reset()
assert(releases == 1)

local holding, fades, shots = false, 0, 0
local shower = { CanLeave = function() return holding end }
local device = {
    GetStandaloneShower = function() return shower end,
    TickBathroomFade = function() fades = fades + 1 end,
    TickBathroomShot = function() shots = shots + 1 end
}
package.loaded.locations = { devices = function() return device end }
local adapters = require("adapters")
adapters.frameCamera()
assert(fades == 1 and shots == 0)
holding = true
adapters.frameCamera()
adapters.frameCamera()
assert(fades == 3 and shots == 2)
holding = false
adapters.frameCamera()
assert(fades == 4 and shots == 2)
local requested, confirmed = 0, false
local clothingHolds = {}
local player = {}
Game = { GetWorkspotSystem = function() return {} end, NameToString = function(value) return value end }
device.TakeRedressRequest = function() return false end
device.SetRedressAvailable = function() end
device.EnsureNearby = function() end
device.HasPendingSeat = function() return false end
device.HoldBathroomForClothing = function(_, redressing)
    clothingHolds[#clothingHolds + 1] = redressing
end
shower.Tick = function(_, actor) assert(actor == player) end
shower.Active = function() return true end
shower.Apartment = function() return "Glen" end
shower.NeedsClothing = function(_, ...)
    assert(select("#", ...) == 0)
    return not confirmed
end
shower.ConfirmClothing = function() confirmed = true end
local clothing = require("clothing")
clothing.check = function() end
clothing.canRedress = function() return false end
clothing.changedClothing = function(handle) return handle == 1 end
clothing.begin = function(actor, kind, identity, priority)
    assert(actor == player and kind == clothing.Shower and identity == "Glen.Shower" and priority == 40)
    requested = requested + 1
    return 1
end
adapters.update(0.1, player)
adapters.update(0.1, player)
assert(confirmed and requested == 1 and #clothingHolds == 1 and clothingHolds[1] == false)
print("Bathroom camera lease and shower frame checks passed.")
