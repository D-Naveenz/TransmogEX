local M = {}
local apartments = { "H10", "Northside", "Japantown", "Glen", "CorpoPlaza" }
local cache

function M.system()
    local systems = Game.GetScriptableSystemsContainer()
    return IsDefined(systems) and systems:Get(CName.new("TransmogEX.Locations.LocationSystem")) or nil
end

function M.devices()
    local systems = Game.GetScriptableSystemsContainer()
    return IsDefined(systems) and systems:Get(CName.new("TransmogEX.Locations.ApartmentDevices")) or nil
end

function M.reset()
    cache = nil
end

function M.get(apartment, key)
    local system = M.system()
    if IsDefined(system) then return system:GetApartmentLocation(CName.new(apartment), CName.new(key)) end
end

function M.nearest(kind, position, radius, height)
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
        if fixture.kind == kind and math.abs(fixture.position.z - position.z) <= height then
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

return M
