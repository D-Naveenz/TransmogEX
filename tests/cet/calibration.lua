package.path = "mod/TransmogEX/bin/x64/plugins/cyber_engine_tweaks/mods/TransmogEX/?.lua;" .. package.path

local locations = require("locations")
local apply = locations.applyBathroomCalibration
local calls = {}
local bridge = {
    ApplyBathroomCalibration = function(_, ...)
        calls[#calls + 1] = { ... }
        return true
    end,
    GetApartmentLocation = function(_, apartment, key)
        assert(apartment == "H10" and key == "Toilet")
        return { animation = {
            position = { x = -1379.708984, y = 1277.796997, z = 123.171997 },
            orientation = { k = math.sin(math.rad(86.943001 / 2)), r = math.cos(math.rad(86.943001 / 2)) }
        } }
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
assert(apply(520701, prompt, seat, rotation, false, 2))
assert(calls[1][1] == "H10" and calls[1][2] == "Toilet")
assert(calls[1][3] and calls[1][4] == prompt and calls[1][6] and calls[1][7] == seat and calls[1][8] == rotation)
assert(apply(520710, prompt, seat, rotation, true))
assert(calls[2][1] == "CorpoPlaza" and calls[2][2] == "TowelRack")
assert(calls[2][3] == false and calls[2][6] == false)
assert(apply(520702, { x = math.huge }, seat, {}, false))
assert(calls[3][3] == false and calls[3][6] == false)
assert(apply(100, prompt, seat, rotation, false) and #calls == 3)
local oldPosition = { x = -1379.32155, y = 1277.80169, z = 123.2249 }
local oldRotation = { roll = 0, pitch = 0, yaw = 87.99993 }
assert(apply(520701, prompt, oldPosition, oldRotation, false))
local migrated, heading = calls[4][7], calls[4][8]
assert(math.abs(migrated.x - (-1379.6090415)) < 0.0001)
assert(math.abs(migrated.y - 1277.8003877) < 0.0001)
assert(math.abs(migrated.z - 123.271997) < 0.0001)
assert(math.abs(heading.yaw - 89.943001) < 0.0001)
bridge = nil
assert(not apply(520701, prompt, seat, rotation, false))

local story = { kind = 2, key = "StoryShower", position = { x = 0.1, y = 0, z = 0 } }
local shower = { kind = 2, key = "Shower", position = { x = 0.5, y = 0, z = 0 } }
bridge = { ListLocations = function(_, _, apartment)
    return apartment == "H10" and { story, shower } or {}
end }
Game.NameToString = function(name) return name end
local position = { x = 0, y = 0, z = 0 }
assert(locations.nearest(2, position, 2, 1) == story)
assert(locations.nearest(2, position, 2, 1, "Shower") == shower,
    "the closer story anchor must not intercept a regular shower lookup")

print("NIF calibration bridge tests passed.")
