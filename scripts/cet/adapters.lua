local clothing = require("clothing")
local presets = require("presets")
local M = {}

local bridgeClass = "TransmogEX.Wardrobe.WardrobeSystem"
local showerIcon, cloneRecord
local clock = 0
local choiceExpiry = 0
local choiceBoard, choiceKey, choiceHandle, choiceProxy
local playerSession, immersiveSession, pendingImmersive, refreshPlayer

local showerEntries = {
    elm_shower_stand1 = { elm_shower_stand1 = true },
    elm_generic__stand_ground__meditate__01 = { elm_generic__stand_ground__meditate__01 = true },
    elm_q114__panam__sit_ground__driller__01 = { elm_q114__panam__sit_ground__driller__01 = true },
    elm_custom = { shower1 = true, shower2 = true, showerhorny2 = true },
    elm_polaris = { POLARIS_STANDIN_22 = true, POLARIS_STANDING_29 = true, POLARIS_STANDING_55 = true }
}

local function actorKey(actor)
    return tostring(actor:GetEntityID().hash)
end

local function isClone(actor)
    local player = Game.GetPlayer()
    return IsDefined(actor) and IsDefined(player) and actorKey(actor) ~= actorKey(player)
        and actor:IsA("ScriptedPuppet") and tostring(actor:GetRecordID()) == cloneRecord
end

local function immersiveRunning()
    local mod = GetMod("ELM_ImmersiveWay")
    return type(mod) == "table" and type(mod.IsRunning) == "function" and mod.IsRunning()
end

local function onDeviceWorkspot(_, device, actor, _, component, entry)
    local player = Game.GetPlayer()
    if IsDefined(actor) and IsDefined(player) and actorKey(actor) == actorKey(player)
        and (presets.name(component) == "showerWorkspot" or presets.name(entry) == "showerWorkspot") then
        choiceExpiry = clock + 5
        return
    end
    if not immersiveRunning() or not isClone(actor) or not IsDefined(device) then return end
    local componentName, entryName = presets.name(component), presets.name(entry)
    local kind
    if componentName == "elm_toilet1" then
        kind = clothing.Toilet
    elseif showerEntries[componentName] and showerEntries[componentName][entryName] then
        kind = clothing.Shower
    end
    pendingImmersive = { actor = actor:GetEntityID(), workspot = device:GetEntityID(),
        kind = kind, earliest = clock + 0.25, deadline = clock + 2 }
end

local function updateImmersive(workspots)
    if immersiveSession and (not immersiveRunning()
        or not IsDefined(Game.FindEntityByID(immersiveSession.actor))) then
        clothing.finish(immersiveSession.handle)
        immersiveSession = nil
    end
    if pendingImmersive and clock >= pendingImmersive.earliest then
        local pending = pendingImmersive
        local actor = Game.FindEntityByID(pending.actor)
        if immersiveRunning() and isClone(actor) and IsDefined(Game.FindEntityByID(pending.workspot))
            and workspots:IsActorInWorkspot(actor) then
            pendingImmersive = nil
            if pending.kind then
                local handle = clothing.begin(actor, pending.kind, "ImmersiveWay", 30)
                if immersiveSession and immersiveSession.handle == handle then clothing.reapply(handle) end
                immersiveSession = handle > 0 and { handle = handle, actor = pending.actor } or nil
            elseif immersiveSession then
                clothing.finish(immersiveSession.handle)
                immersiveSession = nil
            end
        elseif clock >= pending.deadline then
            pendingImmersive = nil
        end
    end
    if immersiveSession and not pendingImmersive then
        local actor = Game.FindEntityByID(immersiveSession.actor)
        if not IsDefined(actor) or not workspots:IsActorInWorkspot(actor) then
            clothing.finish(immersiveSession.handle)
            immersiveSession = nil
        end
    end
end

local function onChoice(value)
    local attempted = FromVariant(value)
    if not attempted or not attempted.isSuccess or playerSession or immersiveRunning() then return end
    for _, part in ipairs(attempted.choice.captionParts.parts) do
        if part:IsA("gameinteractionsChoiceCaptionIconPart") and IsDefined(part.iconRecord)
            and part.iconRecord:GetID() == showerIcon then
            choiceExpiry = clock + 8
            return
        end
    end
end

local function bindChoice()
    if choiceHandle then return end
    local definitions = GetAllBlackboardDefs().UIInteractions
    choiceKey = definitions.LastAttemptedChoice
    choiceBoard = Game.GetBlackboardSystem():Get(definitions)
    if IsDefined(choiceBoard) then
        choiceProxy = NewProxy({ OnChoice = { args = { "Variant" }, callback = onChoice } })
        choiceHandle = choiceBoard:RegisterListenerVariant(choiceKey, choiceProxy:Target(), choiceProxy:Function("OnChoice"))
    end
end

local function scriptedShower(player, workspots, quests)
    local pos = player:GetWorldPosition()
    if math.abs(pos.z - 123.18) > 1 or math.abs(pos.x + 1383.28) > 2
        or math.abs(pos.y - 1278.58) > 2 then return false end
    local ok, spot = pcall(function() return workspots:GetWorkspotInstance(player:GetEntityID()) end)
    if ok and IsDefined(spot) then
        if presets.name(spot.animName) == "q101_07c__01__shower"
            or presets.name(spot.idleAnim) == "q101_07c__01__shower" then return true end
    end
    return quests:GetFactStr("q101_v_room_stanley_start") > 0
        and quests:GetFactStr("q101_enable_activities_flat") == 0
        and math.abs(pos.x + 1383.28) < 0.45 and math.abs(pos.y - 1278.58) < 0.45
        and Game.GetSceneSystem():GetScriptInterface():IsEntityInScene(player:GetEntityID())
end

local function playerInteraction(player, bridge, workspots)
    if immersiveRunning() then return end
    local quests = Game.GetQuestsSystem()
    local nif = quests:GetFactStr("nif_scene_active")
    local inSpot = workspots:IsActorInWorkspot(player)
    local info = inSpot and workspots:GetExtendedInfo(player)
    if info and IsDefined(info) and info.exiting then return end
    if nif == 5 then return clothing.Shower, "NativeInteractions", 25 end
    if inSpot and (nif == 15 or nif == 2) and bridge:IsAtFlushingEtiquetteToilet(player) then
        return clothing.Toilet, "FlushingEtiquette", 25
    end
    if quests:GetFactStr("v_using_apartment_shower") > 0 then
        return clothing.Shower, "ApartmentShower", 20
    end
    if scriptedShower(player, workspots, quests) then return clothing.Shower, "StoryShower", 20 end
    if inSpot and ((playerSession and playerSession.source == "ShowerChoice") or choiceExpiry > clock) then
        return clothing.Shower, "ShowerChoice", 10
    end
end

local function updatePlayer(player, bridge, workspots)
    bindChoice()
    local kind, source, priority = playerInteraction(player, bridge, workspots)
    local key = actorKey(player)
    if playerSession and (source ~= playerSession.source or key ~= playerSession.actor
        or not clothing.isActive(playerSession.handle)) then
        clothing.finish(playerSession.handle)
        playerSession = nil
    end
    if source and not playerSession then
        local handle = clothing.begin(player, kind, source, priority)
        if handle > 0 then
            choiceExpiry = 0
            playerSession = { handle = handle, source = source, actor = key }
        end
    elseif playerSession and refreshPlayer == key then
        clothing.reapply(playerSession.handle)
    end
    refreshPlayer = nil
end

function M.reset()
    local board, listener = choiceBoard, choiceHandle
    choiceBoard, choiceKey, choiceHandle, choiceProxy = nil, nil, nil, nil
    playerSession, immersiveSession, pendingImmersive, refreshPlayer = nil, nil, nil, nil
    choiceExpiry = 0
    if IsDefined(board) and listener then
        local bridge = presets.bridge()
        local ok, failure = pcall(function()
            if IsDefined(bridge) then bridge:UnsubscribeShowerChoice(board, listener) end
        end)
        if not ok then print("[TransmogEX] Shower listener cleanup failed: " .. tostring(failure)) end
    end
    clothing.finish()
end

function M.update(elapsed, player, bridge)
    clock = clock + elapsed
    local workspots = Game.GetWorkspotSystem()
    clothing.check()
    updateImmersive(workspots)
    updatePlayer(player, bridge, workspots)
end

function M.install()
    showerIcon = TweakDBID.new("ChoiceCaptionParts.ShowerIcon")
    cloneRecord = tostring(TweakDBID.new("Character.TPP_Player_Cutscene_Female"))
    ObserveAfter("WorkspotGameSystem", "PlayInDeviceSimple", onDeviceWorkspot)
    ObserveAfter("PlayerPuppet", "OnWorkspotStartedEvent", function(actor)
        if IsDefined(actor) then refreshPlayer = actorKey(actor) end
    end)
    ObserveAfter("PlayerPuppet", "OnWorkspotFinishedEvent", function(actor)
        if playerSession and playerSession.source == "ShowerChoice" and actorKey(actor) == playerSession.actor then
            clothing.finish(playerSession.handle)
            playerSession = nil
            choiceExpiry = 0
        end
    end)
    local playerClass = Reflection.GetClass(CName.new("PlayerPuppet"))
    if IsDefined(playerClass) and IsDefined(playerClass:GetFunction(CName.new("ELM_IW_EEX_Start"))) then
        Override("PlayerPuppet", "ELM_IW_EEX_Start", function(_, name, wrapped)
            local id = presets.name(name):upper()
            local kind = id == "SHOWER" and clothing.Shower or id == "TOILET" and clothing.Toilet or nil
            if not kind or not clothing.enabled(kind) or not clothing.allowed() then return wrapped(name) end
        end)
    end
    presets.override(bridgeClass, "BeginInteraction", 3, function(_, actor, kind, source)
        local origin = presets.name(source)
        if origin == "" or origin == "None" then return 0 end
        return clothing.begin(actor, tonumber(EnumInt(kind)), origin, 50)
    end)
    presets.override(bridgeClass, "EndInteraction", 1, function(_, handle)
        if handle > 0 then clothing.finish(handle) end
    end)
end

return M
