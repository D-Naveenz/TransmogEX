package.path = "scripts/cet/?.lua;" .. package.path
local camera = require("bathroom_camera")
local currentApi
function GetMod(mod)
    assert(mod == "immersive_third_person")
    return currentApi
end

local calls = {}
local mode, grant, renewed = "third", 2, 2
local access, inForce = true, false
local function record(action, result)
    return function(owner, ...)
        assert(owner == "TransmogEX.Toilet" or owner == "TransmogEX.Shower")
        calls[#calls + 1] = { action, owner, ... }
        return result()
    end
end

camera.update("TransmogEX.Toilet", 0)
camera.reset()
assert(#calls == 0)

currentApi = {
    apiLevel = 3,
    isReady = function() return true end,
    settings = { get = function(key) assert(key == "apiAccess"); return access end },
    perspective = {
        get = function() return { mode = mode, keepInForce = inForce } end,
        keepThirdPerson = record("keep", function() return grant end),
        renew = record("renew perspective", function() return renewed end),
        release = record("release perspective", function() return 0 end),
    },
    camera = {
        get = function() return { thirdPerson = true, base = { distance = 1.5 } } end,
        requestFraming = record("frame", function() return 2 end),
        renew = record("renew camera", function() return 2 end),
        release = record("release camera", function() return 0 end),
    },
}

assert(camera.update("TransmogEX.Toilet", 0) == true)
assert(not camera.shotAllowed())
assert(camera.update("TransmogEX.Toilet", 0.15) == true)
inForce = true
assert(camera.update("TransmogEX.Toilet", 0.2) ~= true)
assert(camera.shotAllowed())
camera.update("TransmogEX.Toilet", 1)
camera.update("TransmogEX.Toilet", 2)
assert(calls[1][1] == "keep" and calls[1][4] == 3)
assert(calls[3][1] == "frame" and calls[3][4].distance == 1.75)
assert(calls[5][1] == "renew camera")
camera.update("TransmogEX.Shower", 2.1)
assert(calls[6][1] == "release camera" and calls[7][1] == "release perspective")
assert(calls[8][1] == "keep" and calls[8][2] == "TransmogEX.Shower")

renewed = -5
camera.update("TransmogEX.Shower", 3.2)
assert(calls[10][1] == "release perspective")
camera.update("TransmogEX.Shower", 4.5)
camera.reset()
assert(#calls == 10)

grant = -6
camera.update("TransmogEX.Toilet", 5)
camera.update("TransmogEX.Toilet", 10)
camera.reset()
assert(#calls == 11)

mode = "first"
camera.update("TransmogEX.Shower", 11)
camera.update("TransmogEX.Shower", 11.5)
assert(#calls == 11)
mode, grant, renewed = "third", 2, 2
camera.update("TransmogEX.Shower", 12)
assert(calls[12][1] == "keep" and calls[12][2] == "TransmogEX.Shower")
camera.reset()
assert(calls[13][1] == "release perspective")

access = false
assert(camera.permissionStatus())
assert(camera.update("TransmogEX.Toilet", 13) ~= true)
camera.reset()
assert(#calls == 13)
assert(not camera.shotAllowed())

access, inForce = true, false
assert(not camera.permissionStatus())
assert(camera.update("TransmogEX.Toilet", 14) == true)
assert(camera.update("TransmogEX.Toilet", 14.5) ~= true)
camera.reset()
assert(calls[14][1] == "keep" and calls[15][1] == "release perspective")
