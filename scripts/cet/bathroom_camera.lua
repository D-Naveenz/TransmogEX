local M = {}
local owner

function M.update(devices, player, toilet)
    if IsDefined(owner) and owner ~= devices then
        owner:SetBathroomShot(nil, false)
        owner:TickBathroomShot(true)
        owner = nil
    end
    if IsDefined(devices) and (IsDefined(player) or IsDefined(owner)) then
        devices:SetBathroomShot(player, toilet == true)
        owner = devices
    end
end

function M.frame()
    if IsDefined(owner) and not owner:TickBathroomShot(false) then owner = nil end
end

function M.reset()
    M.update(nil, nil, false)
end

return M
