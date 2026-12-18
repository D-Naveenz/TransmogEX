package.path = "scripts/cet/?.lua;" .. package.path

local apply = require("locations").applyBathroomCalibration
local calls = {}
local bridge = {
    ApplyBathroomCalibration = function(_, ...)
        calls[#calls + 1] = { ... }
        return true
    end
}
CName = { new = function(value) return value end }
IsDefined = function(value) return value ~= nil end
Game = { GetScriptableSystemsContainer = function()
    return { Get = function() return bridge end }
end }
Vector4 = { new = function() return {} end }
Quaternion = { new = function() return {} end }
ToVector4 = function(position) return position end
ToEulerAngles = function(rotation) return { ToQuat = function() return rotation end } end

local prompt = { x = 1, y = 2, z = 3 }
local seat = { x = 4, y = 5, z = 6 }
local rotation = { roll = 0, pitch = 0, yaw = 90 }
assert(apply(520701, prompt, seat, rotation, false))
assert(calls[1][1] == "H10" and calls[1][2] == "Toilet")
assert(calls[1][3] and calls[1][4] == prompt and calls[1][6] and calls[1][7] == seat and calls[1][8] == rotation)
assert(apply(520710, prompt, seat, rotation, true))
assert(calls[2][1] == "CorpoPlaza" and calls[2][2] == "TowelRack")
assert(calls[2][3] == false and calls[2][6] == false)
assert(apply(520702, { x = math.huge }, seat, {}, false))
assert(calls[3][3] == false and calls[3][6] == false)
assert(apply(100, prompt, seat, rotation, false) and #calls == 3)
bridge = nil
assert(not apply(520701, prompt, seat, rotation, false))

print("NIF calibration bridge tests passed.")
