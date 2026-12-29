local M = {}
local apartments = { "H10", "Northside", "Japantown", "Glen", "CorpoPlaza" }
local oldSeats = {
    [520701] = { x = -1379.42155, y = 1277.80169, z = 123.1249, yaw = 84.99993 },
    [520707] = { x = -1528.5735, y = -974.6248, z = 91.15, yaw = -180.0 }
}
local cache
local seatDefaults = {}

function M.system()
    local systems = Game.GetScriptableSystemsContainer()
    return IsDefined(systems) and systems:Get(CName.new("TransmogEX.Locations.LocationSystem")) or nil
end

function M.promptHost()
    local systems = Game.GetScriptableSystemsContainer()
    return IsDefined(systems) and systems:Get(CName.new("TransmogEX.Locations.LocationPromptHost")) or nil
end

function M.reset()
    cache = nil
    seatDefaults = {}
end

function M.get(apartment, key)
    local system = M.system()
    if IsDefined(system) then return system:GetApartmentLocation(CName.new(apartment), CName.new(key)) end
end

function M.nearest(kind, position, radius, height, key)
    if not cache then
        local system = M.system()
        if not IsDefined(system) then return end
        cache = {}
        for _, apartment in ipairs(apartments) do
            for _, fixture in ipairs(system:ListLocations(CName.new("TXEX"), CName.new(apartment))) do
                cache[#cache + 1] = fixture
            end
        end
    end
    local closest, limit = nil, radius * radius
    for _, fixture in ipairs(cache) do
        if fixture.kind == kind and (not key or Game.NameToString(fixture.key) == key)
            and math.abs(fixture.position.z - position.z) <= height then
            local dx, dy = fixture.position.x - position.x, fixture.position.y - position.y
            local distance = dx * dx + dy * dy
            if distance < limit then closest, limit = fixture, distance end
        end
    end
    return closest
end

function M.identity(fixture)
    return fixture and Game.NameToString(fixture.group) .. "." .. Game.NameToString(fixture.key) or nil
end

local function finite(value)
    return type(value) == "number" and value == value and math.abs(value) < math.huge
end

local function validPosition(position)
    return type(position) == "table" and finite(position.x) and finite(position.y) and finite(position.z)
end

local function validRotation(rotation)
    return type(rotation) == "table" and finite(rotation.roll) and finite(rotation.pitch) and finite(rotation.yaw)
end

function M.migrateBathroomSeat(entry, position, rotation)
    local legacy = oldSeats[entry]
    if not legacy or not validPosition(position) or not validRotation(rotation) then return position, rotation end
    local current = seatDefaults[entry]
    if not current then
        local fixture = M.get(apartments[(entry - 520701) / 2 + 1], "Toilet")
        if not IsDefined(fixture) then return end
        local anchor = fixture.animation
        current = {
            x = anchor.position.x, y = anchor.position.y, z = anchor.position.z,
            yaw = math.deg(2 * (math.atan2 or math.atan)(anchor.orientation.k, anchor.orientation.r))
        }
        seatDefaults[entry] = current
    end
    local turn = current.yaw - legacy.yaw
    local radians = math.rad(turn)
    local cosine, sine = math.cos(radians), math.sin(radians)
    local dx, dy = position.x - legacy.x, position.y - legacy.y
    return {
        x = current.x + dx * cosine - dy * sine,
        y = current.y + dx * sine + dy * cosine,
        z = current.z + position.z - legacy.z,
        w = 1
    }, {
        roll = rotation.roll, pitch = rotation.pitch, yaw = (rotation.yaw + turn + 180) % 360 - 180
    }
end

function M.applyBathroomCalibration(entry, prompt, animation, rotation, clear, seatVersion)
    local slot = type(entry) == "number" and entry - 520701 or -1
    if slot < 0 or slot >= #apartments * 2 or slot % 1 ~= 0 then return true end
    local system = M.system()
    if not IsDefined(system) then return false end
    local apartment = CName.new(apartments[math.floor(slot / 2) + 1])
    local key = CName.new(slot % 2 == 0 and "Toilet" or "TowelRack")
    local hasPrompt = not clear and validPosition(prompt)
    local hasAnimation = not clear and validPosition(animation) and validRotation(rotation)
    if hasAnimation and seatVersion ~= 2 then
        animation, rotation = M.migrateBathroomSeat(entry, animation, rotation)
        if not animation then return false end
    end
    local promptPosition = hasPrompt and ToVector4(prompt) or Vector4.new()
    local animationPosition = hasAnimation and ToVector4(animation) or Vector4.new()
    local orientation = hasAnimation and ToEulerAngles(rotation):ToQuat() or Quaternion.new(0, 0, 0, 1)
    system:ApplyBathroomCalibration(apartment, key, hasPrompt, promptPosition, Quaternion.new(0, 0, 0, 1),
        hasAnimation, animationPosition, orientation)
    return true
end

return M
