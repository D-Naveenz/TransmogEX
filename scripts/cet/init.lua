local presets = require("presets")
local wardrobe = require("wardrobe")
local clothing = require("clothing")
local adapters = require("adapters")

local settings = clothing.defaults()
local overlayOpen = false
local sessionReady = false
local seeded = false
local equipmentStatus = "Waiting for a game session"
local tick = 0
local nextSeed = 0
local lastFailure
local adaptersReady = false
local wardrobeReady = false
local confirmUninstall = false
local pendingUninstall = false
local uninstallFailed = false

local function readSettings()
    local file = io.open("settings.json", "r")
    if not file then return end
    local ok, saved = pcall(json.decode, file:read("*a"))
    file:close()
    if not ok or type(saved) ~= "table" then return end
    for key, value in pairs(settings) do
        if type(value) == "table" and type(saved[key]) == "table" then
            for slot in pairs(value) do
                if type(saved[key][slot]) == "boolean" then value[slot] = saved[key][slot] end
            end
        elseif type(saved[key]) == "boolean" then
            settings[key] = saved[key]
        end
    end
end

local function saveSettings()
    local file = io.open("settings.json", "w")
    if not file then return end
    file:write(json.encode(settings))
    file:close()
end

local function reset()
    sessionReady, seeded = false, false
    confirmUninstall, pendingUninstall, uninstallFailed = false, false, false
    nextSeed = 0
    equipmentStatus = "Waiting for a game session"
    if wardrobeReady then wardrobe.reset() end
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
    local ok, installed = pcall(presets.installGuards)
    if report(ok, installed) and installed then
        presets.enable()
        local marker = io.open("wardrobe-ui-disabled.txt", "r")
        if marker then
            marker:close()
            print("[TransmogEX] Wardrobe UI hooks disabled for the stock Equipment-EX comparison")
        else
            wardrobeReady = report(pcall(wardrobe.install))
        end
    end
    ObserveBefore("TransmogEX.Wardrobe.WardrobeSystem", "SessionEnding", function()
        report(pcall(reset))
    end)
    ObserveBefore("PlayerPuppet", "OnDetach", function()
        report(pcall(reset))
    end)
end)

local function update(elapsed)
    local player, bridge = Game.GetPlayer(), presets.bridge()
    if not IsDefined(player) or not IsDefined(bridge) or not bridge:IsReady() then
        if sessionReady then reset() end
        return
    end
    sessionReady = true
    if pendingUninstall then
        pendingUninstall = false
        local ok, prepared = pcall(function()
            return wardrobe.isClosed() and not clothing.hasActiveChange() and bridge:PreparePresetUninstall()
        end)
        uninstallFailed = not report(ok, prepared) or not prepared
    end
    if bridge:IsPresetUninstallPrepared() then
        equipmentStatus = "Equipment-EX · Uninstall preparation active"
        if wardrobeReady then wardrobe.update() end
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
    if wardrobeReady then wardrobe.update() end
    if adaptersReady and not report(pcall(adapters.update, elapsed, player, bridge)) then
        report(pcall(adapters.reset))
    end
end

registerForEvent("onUpdate", function(dt)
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
end)
registerForEvent("onShutdown", function() report(pcall(reset)) end)

local function drawSlots(mode, values)
    local changed = false
    for _, group in ipairs(clothing.groups) do
        if values[group.key] ~= nil then
            local checked, edited = ImGui.Checkbox(group.label .. "##" .. mode .. group.key, values[group.key])
            if edited then
                values[group.key] = checked
                changed = true
            end
        end
    end
    return changed
end

local function drawUninstall()
    if not sessionReady then return end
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
    if not wardrobeReady or not bridge:HasMigratedPresetCatalog() then return end
    if not wardrobe.isClosed() then
        confirmUninstall = false
        ImGui.TextWrapped("Close Wardrobe before preparing for uninstall.")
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
    if ImGui.Begin("TransmogEX") then
        local mode = sessionReady and presets.nudeAvailable()
        ImGui.Text(equipmentStatus)
        ImGui.Separator()
        if not adaptersReady then ImGui.Text("Interaction hooks unavailable") end
        local shower, showerChanged = ImGui.Checkbox("Showering", settings.shower)
        settings.shower = shower
        ImGui.SameLine()
        ImGui.Text(mode and "Preset: Nude" or "Preset unavailable")
        ImGui.Separator()
        local toilet, toiletChanged = ImGui.Checkbox("Toilet", settings.toilet)
        settings.toilet = toilet
        local toiletSlotsChanged = toilet and drawSlots("toilet", settings.toiletSlots)
        if showerChanged or toiletChanged or toiletSlotsChanged then saveSettings() end
        ImGui.Separator()
        drawUninstall()
    end
    ImGui.End()
end)
