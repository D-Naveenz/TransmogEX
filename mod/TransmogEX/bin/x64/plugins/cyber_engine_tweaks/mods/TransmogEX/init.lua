local presets = require("presets")
local clothing = require("clothing")
local adapters = require("adapters")
local window = require("window")

local configuration = require("settings")
local settings = configuration.defaults()
local overlayOpen = false
local sessionReady = false
local seeded = false
local equipmentStatus = "Waiting for a game session"
local tick = 0
local nextSeed = 0
local lastFailure
local adaptersReady = false
local confirmUninstall = false
local pendingUninstall = false
local uninstallFailed = false
local command, censorFailed

local function readSettings()
    local file = io.open("settings.json", "r")
    if not file then return end
    local ok, saved = pcall(json.decode, file:read("*a"))
    file:close()
    if ok then configuration.merge(settings, saved) end
end

local function saveSettings()
    local file = io.open("settings.json", "w")
    if not file then return end
    file:write(json.encode(settings))
    file:close()
    local bridge = presets.bridge()
    if IsDefined(bridge) then bridge:SetHideInventoryWardrobe(settings.hideInventoryWardrobe) end
end

local function reset()
    sessionReady, seeded = false, false
    confirmUninstall, pendingUninstall, uninstallFailed = false, false, false
    nextSeed = 0
    equipmentStatus = "Waiting for a game session"
    command = nil
    window.reset()
    presets.reset()
    adapters.reset()
end

local function report(ok, failure)
    if not ok and tostring(failure) ~= lastFailure then
        lastFailure = tostring(failure)
        print("[TransmogEX] " .. lastFailure)
    end
    return ok
end

registerForEvent("onInit", function()
    readSettings()
    clothing.configure(settings)
    adaptersReady = report(pcall(adapters.install))
    ObserveBefore("TransmogEX.Wardrobe.WardrobeSystem", "SessionEnding", function()
        report(pcall(reset))
    end)
    ObserveBefore("PlayerPuppet", "OnDetach", function()
        report(pcall(reset))
    end)
end)

local function canManage(bridge)
    return sessionReady and not pendingUninstall and not confirmUninstall
        and not clothing.hasActiveChange() and IsDefined(bridge)
        and bridge:CanWriteReservedPresets() and not bridge:IsDirectWardrobeBusy()
        and IsDefined(presets.system())
end

local function runCommand(bridge)
    local request = command
    command = nil
    if request.action == "censor" then
        local ok, result = pcall(window.changeCensorship, request.value)
        censorFailed = not report(ok, result) or not result
        return
    end
    if request.action == "cancelEdit" then
        if sessionReady and IsDefined(bridge) then bridge:TakePendingPresetEdit() end
        window.commandResult("edit", true)
        return
    end
    if request.action == "shower" then
        if sessionReady and IsDefined(bridge) then bridge:SetShowerPreset(request.id) end
        return
    end
    if not canManage(bridge) then
        window.commandResult(request.action, false, "The preset catalog is busy or unavailable.")
        return
    end
    local ok, message, id = presets.manage(request.action, request.id, request.value)
    window.commandResult(request.action, ok, message, id)
end

local function update(elapsed)
    local player, bridge = Game.GetPlayer(), presets.bridge()
    if command and command.action == "censor" then runCommand(bridge) end
    if not IsDefined(player) or not IsDefined(bridge) or not bridge:IsReady() then
        if sessionReady then reset() end
        return
    end
    if not sessionReady then bridge:SetHideInventoryWardrobe(settings.hideInventoryWardrobe) end
    sessionReady = true
    if pendingUninstall then
        pendingUninstall = false
        local ok, prepared = pcall(function()
            return not bridge:IsDirectWardrobeBusy() and not clothing.hasActiveChange() and bridge:PreparePresetUninstall()
        end)
        uninstallFailed = not report(ok, prepared) or not prepared
        if prepared then report(pcall(adapters.reset)) end
    end
    if bridge:IsPresetUninstallPrepared() then
        equipmentStatus = "Equipment-EX · Uninstall preparation active"
        return
    end
    if not seeded and nextSeed <= 0 then
        local registered = presets.seed()
        nextSeed = 1
        seeded = registered ~= 0
        if registered == 1 or registered == 2 then
            equipmentStatus = "Equipment-EX"
        elseif registered == 5 then
            equipmentStatus = "Equipment-EX · TXEX.NUDE already in use"
        else
            equipmentStatus = "Shower preset integration unavailable"
        end
    end
    nextSeed = nextSeed - elapsed
    if adaptersReady and not report(pcall(adapters.update, elapsed, player, bridge, settings.debugPrompts)) then
        report(pcall(adapters.reset))
    end
    if command then runCommand(bridge) end
end

registerForEvent("onUpdate", function(dt)
    if sessionReady then
        adapters.frame()
    end
    tick = tick + dt
    if tick < 0.10 then return end
    local elapsed = tick
    tick = 0
    report(pcall(update, elapsed))
end)

registerForEvent("onOverlayOpen", function() overlayOpen = true end)
registerForEvent("onOverlayClose", function()
    overlayOpen = false
    confirmUninstall = false
    window.close()
end)
registerForEvent("onShutdown", function() report(pcall(reset)) end)

local function drawUninstall()
    if not sessionReady then
        ImGui.TextWrapped("Load the save you want to prepare.")
        return
    end
    local bridge = presets.bridge()
    if not IsDefined(bridge) then return end
    if bridge:IsPresetUninstallPrepared() then
        if bridge:IsPreparedManualSaveConfirmed() then
            ImGui.TextWrapped("Ready to remove. Keep the confirmed manual save.")
        else
            ImGui.TextWrapped("Outfits prepared. Make a new manual save.")
        end
        return
    end
    if not bridge:HasMigratedPresetCatalog() then return end
    if bridge:IsDirectWardrobeBusy() or clothing.hasActiveChange() then
        confirmUninstall = false
        ImGui.TextWrapped("Close Wardrobe and finish the current interaction before preparing for uninstall.")
        return
    end
    if pendingUninstall then
        ImGui.Text("Preparing preset catalog")
        return
    end
    if not confirmUninstall then
        if ImGui.Button("Prepare for Uninstall") then
            uninstallFailed = false
            confirmUninstall = true
        end
    else
        ImGui.TextWrapped("Back up this catalog and remove reserved outfits from this session?")
        if ImGui.Button("Confirm##prepareUninstall") then
            confirmUninstall = false
            pendingUninstall = true
        end
        ImGui.SameLine()
        if ImGui.Button("Cancel##prepareUninstall") then confirmUninstall = false end
    end
    if uninstallFailed then ImGui.TextWrapped("Preparation failed. See the TransmogEX log.") end
end

registerForEvent("onDraw", function()
    if not overlayOpen then return end
    local bridge = presets.bridge()
    window.draw({
        ready = sessionReady, settings = settings, save = saveSettings, adapters = adaptersReady,
        equipmentStatus = equipmentStatus, canManage = not command and canManage(bridge),
        snapshot = IsDefined(bridge) and bridge:UnderwearSnapshot() or 0,
        pendingEdit = sessionReady and bridge:HasPendingPresetEdit() and presets.info(bridge:GetPendingPresetEdit()),
        censorFailed = censorFailed, uninstall = drawUninstall,
        queue = function(action, id, value)
            if not command then command = { action = action, id = id, value = value } end
        end
    })
end)

local locations = require("locations")
return {
    -- Versioned gameplay bridge for consumers that already run a CET adapter.
    -- TransmogEX retains all settings, slot policy, and the single lease owner.
    InteractionClothing = {
        version = 1,
        Shower = clothing.Shower,
        Toilet = clothing.Toilet,
        begin = function(actor, kind, source) return clothing.begin(actor, kind, source, 40) end,
        finish = clothing.finish,
        changedClothing = clothing.changedClothing,
        canRedress = clothing.canRedress,
        redress = clothing.redress
    },
    applyBathroomCalibration = locations.applyBathroomCalibration,
    migrateBathroomSeat = locations.migrateBathroomSeat
}
