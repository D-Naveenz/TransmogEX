local M = {}
local owner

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
end

return M
