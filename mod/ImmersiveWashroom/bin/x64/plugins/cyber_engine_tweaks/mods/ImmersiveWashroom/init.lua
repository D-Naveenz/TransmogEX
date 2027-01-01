local camera = require("bathroom_camera")
local M = { version = 1 }
local clock = 0
local seatHandle, seatWatch, seatRevealAt, showerHandle

-- Resolve the framework at call time so CET may load either mod first.
local function clothingApi()
    local framework = GetMod("TransmogEX")
    local api = framework and framework.InteractionClothing
    if api and api.version == 1 then return api end
end

local function devicesForSession()
    local systems = Game.GetScriptableSystemsContainer()
    return IsDefined(systems) and systems:Get(CName.new("TransmogEX.Locations.ApartmentDevices")) or nil
end

function M.watchToilet()
    if not IsDefined(seatWatch) then return end
    seatWatch:CheckSeatPosition()
    if not seatWatch:HasPendingSeat() then
        local clothing = clothingApi()
        if clothing and seatHandle and seatHandle > 0 then clothing.finish(seatHandle, seatWatch:CompletedSeat()) end
        seatHandle, seatWatch, seatRevealAt = nil, nil, nil
    end
end

function M.frame()
    M.watchToilet()
    local devices = devicesForSession()
    if not IsDefined(devices) then return end
    devices:TickBathroomFade()
    local shower = devices:GetStandaloneShower()
    if IsDefined(shower) and shower:CanLeave() then devices:TickBathroomShot() end
end

-- The mod-owned scene supplies the exact fixture and completion result.
-- Clothing is still owned by the TransmogEX interaction API and optional.
local function updateStandaloneShower(devices, player, clothing, beforeClothing)
    if not IsDefined(devices) then return false end
    local shower = devices:GetStandaloneShower()
    if not IsDefined(shower) then return false end
    if devices:CanStartShower() or shower:Active() then shower:Tick(player) end
    if not shower:Active() then
        if showerHandle and showerHandle > 0 then
            local completed = shower:Completed()
            if clothing.finish(showerHandle, completed) and completed then devices:HoldBathroomForClothing(true) end
        end
        showerHandle = nil
        return false
    end
    beforeClothing()
    camera.coordinate(true, clock)
    if shower:NeedsClothing() then
        local identity = Game.NameToString(shower:Apartment()) .. ".Shower"
        showerHandle = clothing.begin(player, clothing.Shower, identity)
        if clothing.changedClothing(showerHandle) then devices:HoldBathroomForClothing(false) end
        shower:ConfirmClothing()
    end
    return true
end

local function updateApartmentDevices(devices, player, debugPrompts, clothing)
    if devices:TakeRedressRequest() then clothing.redress() end
    devices:SetRedressAvailable(clothing.canRedress())
    devices:EnsureNearby(player, debugPrompts == true)
    if not devices:HasPendingSeat() then
        M.watchToilet()
        return false
    end
    seatWatch = devices
    camera.coordinate(true, clock)
    M.watchToilet()
    if devices:SeatNeedsClothing() and not seatHandle then
        local identity = Game.NameToString(devices:CurrentSeatApartment()) .. ".Toilet"
        seatHandle = clothing.begin(player, clothing.Toilet, identity)
        if clothing.changedClothing(seatHandle) then devices:HoldBathroomForClothing(false) end
        devices:ConfirmSeatClothing()
    end
    if devices:SeatNeedsExitClothing() then
        if seatHandle and seatHandle > 0 and clothing.finish(seatHandle, true) then devices:HoldBathroomForClothing(true) end
        seatHandle = nil
        devices:ConfirmSeatExitClothing()
    end
    if devices:ConfirmSeat() then
        seatRevealAt = seatRevealAt or clock + 1.30
        if clock >= seatRevealAt or devices:BathroomViewReady() then
            devices:RevealBathroom()
        end
    end
    return true
end

-- The framework calls this in its normal update before compatibility adapters.
-- Returning false as the second result lets stock providers keep their path.
function M.update(elapsed, player, debugPrompts, beforeClothing)
    local clothing = clothingApi()
    local devices = devicesForSession()
    if not clothing or not IsDefined(devices) then return false, false end
    clock = clock + elapsed
    if updateApartmentDevices(devices, player, debugPrompts, clothing)
        or updateStandaloneShower(devices, player, clothing, beforeClothing) then
        return true, true
    end
    camera.coordinate(false)
    return true, false
end

function M.reset()
    camera.reset()
    local clothing = clothingApi()
    if clothing then
        if seatHandle and seatHandle > 0 then clothing.finish(seatHandle) end
        if showerHandle and showerHandle > 0 then clothing.finish(showerHandle) end
    end
    seatHandle, seatWatch, seatRevealAt, showerHandle = nil, nil, nil, nil
    local devices = devicesForSession()
    if IsDefined(devices) then devices:Reset() end
end

return M
