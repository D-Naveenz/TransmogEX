local M = {}
local owner
local perspective, retryAt
local leaseOwner = "TransmogEX.InteractionCamera"

function M.coordinate(enabled, now)
    if not enabled then
        if perspective then pcall(perspective.release, leaseOwner) end
        perspective, retryAt = nil, nil
        return
    end
    if retryAt and now < retryAt then return end
    retryAt = now + 0.75
    local api = GetMod("immersive_third_person")
    local provider = type(api) == "table" and api.perspective
    if type(provider) ~= "table" or type(provider.keepThirdPerson) ~= "function"
        or type(provider.release) ~= "function" then return end
    local ok, status = pcall(provider.keepThirdPerson, leaseOwner, 40, 2.0)
    if ok and type(status) == "number" and status > 0 then perspective = provider end
end

function M.update(devices, player, toilet)
    if not IsDefined(owner) and IsDefined(devices) and IsDefined(player) then
        -- ApartmentDevices is a session singleton. CET can return a fresh wrapper on each lookup.
        owner = devices
    end
    if IsDefined(owner) then
        owner:SetBathroomShot(player, toilet == true)
    end
end

function M.frame()
    if IsDefined(owner) and not owner:TickBathroomShot(false) then owner = nil end
end

function M.reset()
    if IsDefined(owner) then
        owner:SetBathroomShot(nil, false)
        owner:TickBathroomShot(true)
    end
    owner = nil
    M.coordinate(false)
end

return M
