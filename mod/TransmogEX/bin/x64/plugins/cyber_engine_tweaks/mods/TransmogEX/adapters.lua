local clothing = require("clothing")
local presets = require("presets")
local locations = require("locations")
local camera = require("bathroom_camera")
local M = {}
local optionalProviders = false

local bridgeClass = "TransmogEX.Wardrobe.WardrobeSystem"
local showerIcon, cloneRecord
local clock = 0
local choiceExpiry = 0
local showerWorkspotActor, showerWorkspotFixture
local choiceBoard, choiceKey, choiceHandle, choiceProxy
local playerSession, immersiveSession, pendingImmersive, refreshPlayer
local storyFixture, showcaseActor, showcaseSeen
local seatHandle, seatWatch, seatRevealAt
local showerFade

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
    if not optionalProviders then return false end
    local mod = GetMod("ELM_ImmersiveWay")
    return type(mod) == "table" and type(mod.IsRunning) == "function" and mod.IsRunning()
end

local function onDeviceWorkspot(_, device, actor, _, component, entry)
    local player = Game.GetPlayer()
    if IsDefined(actor) and IsDefined(player) and actorKey(actor) == actorKey(player) then
        local system = IsDefined(device) and locations.system() or nil
        local fixture = IsDefined(system) and system:FindApartmentShowerDevice(device:GetEntityID()) or nil
        local namedShower = presets.name(component) == "showerWorkspot" or presets.name(entry) == "showerWorkspot"
        if IsDefined(fixture) or namedShower then
            choiceExpiry = clock + 5
            showerWorkspotActor = actorKey(actor)
            showerWorkspotFixture = IsDefined(fixture) and fixture or nil
        end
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
    local fixture = kind and locations.nearest(kind == clothing.Shower and 2 or 3, device:GetWorldPosition(), 2, 1)
    pendingImmersive = { actor = actor:GetEntityID(), workspot = device:GetEntityID(),
        kind = kind, fixture = locations.identity(fixture), earliest = clock + 0.25, deadline = clock + 2 }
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
            if pending.kind and showcaseActor ~= actorKey(actor) then
                local handle = clothing.begin(actor, pending.kind, pending.fixture or "ImmersiveWay", 30)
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
            clothing.finish(immersiveSession.handle, IsDefined(actor))
            immersiveSession = nil
        end
    end
end

local function apartmentShowerAt(player)
    return locations.nearest(2, player:GetWorldPosition(), 2.6, 1.25, "Shower")
end

local function onChoice(value)
    local attempted = FromVariant(value)
    if not attempted or not attempted.isSuccess or immersiveRunning() then return end
    for _, part in ipairs(attempted.choice.captionParts.parts) do
        if part:IsA("gameinteractionsChoiceCaptionIconPart") and IsDefined(part.iconRecord)
            and part.iconRecord:GetID() == showerIcon then
            local player, devices = Game.GetPlayer(), locations.devices()
            local nearby = IsDefined(player) and apartmentShowerAt(player)
            if not playerSession then choiceExpiry = clock + 8 end
            if not nearby or not IsDefined(devices) then return end
            if showerFade and playerSession then
                showerFade.phase, showerFade.untilTime = "leaving", clock + 3.0
                devices:CoverBathroom()
            elseif not showerFade then
                showerFade = { phase = "requested", untilTime = clock + 2.2 }
                devices:CoverBathroom()
            end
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
    if not IsDefined(storyFixture) then storyFixture = locations.get("H10", "StoryShower") end
    if not IsDefined(storyFixture) then return false end
    local pos = player:GetWorldPosition()
    local anchor = storyFixture.position
    if math.abs(pos.z - anchor.z) > 1 or math.abs(pos.x - anchor.x) > 2
        or math.abs(pos.y - anchor.y) > 2 then return false end
    local ok, spot = pcall(function() return workspots:GetWorkspotInstance(player:GetEntityID()) end)
    if ok and IsDefined(spot) then
        if presets.name(spot.animName) == "q101_07c__01__shower"
            or presets.name(spot.idleAnim) == "q101_07c__01__shower" then return true end
    end
    return quests:GetFactStr("q101_v_room_stanley_start") > 0
        and quests:GetFactStr("q101_enable_activities_flat") == 0
        and math.abs(pos.x - anchor.x) < 0.45 and math.abs(pos.y - anchor.y) < 0.45
        and Game.GetSceneSystem():GetScriptInterface():IsEntityInScene(player:GetEntityID())
end

local function playerInteraction(player, bridge, workspots)
    if immersiveRunning() or showcaseActor == actorKey(player) then return end
    local quests = Game.GetQuestsSystem()
    local nif = optionalProviders and quests:GetFactStr("nif_scene_active") or 0
    local inSpot = workspots:IsActorInWorkspot(player)
    local info = inSpot and workspots:GetExtendedInfo(player)
    if info and IsDefined(info) and info.exiting then return end
    if nif == 5 then return clothing.Shower, "NativeInteractions", 25 end
    if inSpot and nif == 15 and locations.nearest(3, player:GetWorldPosition(), 0.5, 0.5) then
        return clothing.Toilet, "NativeInteractionsToilet", 25
    end
    if inSpot and (nif == 15 or nif == 2) and bridge:IsAtFlushingEtiquetteToilet(player) then
        return clothing.Toilet, "FlushingEtiquette", 25
    end
    local confirmed = showerWorkspotActor == actorKey(player) and showerWorkspotFixture
    local fixture = confirmed or apartmentShowerAt(player)
    local h10Pose = scriptedShower(player, workspots, quests)
    local storyOnly = quests:GetFactStr("q101_v_room_stanley_start") > 0
        and quests:GetFactStr("q101_enable_activities_flat") == 0
    if fixture and (quests:GetFactStr("v_using_apartment_shower") > 0 and inSpot
        or inSpot and (showerWorkspotActor == actorKey(player) or choiceExpiry > clock)
        or h10Pose and (choiceExpiry > clock or not storyOnly)) then
        return clothing.Shower, "ApartmentShower", 20, fixture
    end
    if h10Pose then return clothing.Shower, "StoryShower", 20 end
    if inSpot and ((playerSession and playerSession.source == "ShowerChoice") or choiceExpiry > clock) then
        return clothing.Shower, "ShowerChoice", 10
    end
end

local function updatePlayer(player, bridge, workspots)
    bindChoice()
    local kind, source, priority, apartment = playerInteraction(player, bridge, workspots)
    local devices = locations.devices()
    local key = actorKey(player)
    local shower = apartment ~= nil
    local fixture = apartment or kind and locations.nearest(kind == clothing.Shower and 2 or 3, player:GetWorldPosition(), 2, 1)
    if IsDefined(devices) then
        if shower and not showerFade then
            showerFade = { phase = "entering", untilTime = clock + 2.2 }
            devices:CoverBathroom()
            print("[TransmogEX] Interaction Camera entry at " .. locations.identity(apartment))
        elseif shower and showerFade.phase == "requested" then
            showerFade.phase, showerFade.untilTime = "entering", clock + 2.2
            print("[TransmogEX] Interaction Camera entry at " .. locations.identity(apartment))
        elseif not shower and showerFade and showerFade.phase ~= "leaving" and showerFade.phase ~= "requested" then
            showerFade.phase, showerFade.untilTime = "leaving", clock + 3.0
            devices:CoverBathroom()
        end
        if showerFade then
            if showerFade.phase == "requested" then
                if clock < showerFade.untilTime then return end
                showerFade = nil
                devices:RevealBathroom()
            elseif showerFade.phase == "entering" then
                if not devices:BathroomCovered() and clock < showerFade.untilTime then return end
                if devices:BathroomViewReady() or clock >= showerFade.untilTime then
                    showerFade.phase = "using"
                    devices:RevealBathroom()
                end
            elseif showerFade.phase == "leaving" then
                if not devices:BathroomCovered() and clock < showerFade.untilTime then return end
                camera.update(devices, nil, false)
                local inWorkspot = workspots:IsActorInWorkspot(player)
                if inWorkspot and clock < showerFade.untilTime then return end
                if playerSession then
                    clothing.finish(playerSession.handle, not inWorkspot and not player:IsDead())
                    playerSession = nil
                end
                choiceExpiry = 0
                showerFade = nil
                devices:RevealBathroom()
            end
        end
    end
    camera.coordinate(shower or showerFade ~= nil, clock)
    camera.update(devices, shower and player or nil, false)
    local identity = locations.identity(fixture) or source
    if playerSession then
        local current = key == playerSession.actor and clothing.isActive(playerSession.handle)
        local ending = current and not source and not immersiveRunning() and not showcaseActor
        local inWorkspot = workspots:IsActorInWorkspot(player)
        if ending and inWorkspot then
            playerSession.endingAt = playerSession.endingAt or clock + 2
            if clock < playerSession.endingAt then return end
        end
        if not current or identity ~= playerSession.identity or kind ~= playerSession.kind then
            clothing.finish(playerSession.handle, ending and not inWorkspot)
            playerSession = nil
        else
            playerSession.source, playerSession.endingAt = source, nil
        end
    end
    if source and not playerSession then
        local handle = clothing.begin(player, kind, identity, priority)
        if handle > 0 then
            choiceExpiry = 0
            playerSession = { handle = handle, source = source, actor = key, identity = identity, kind = kind }
        end
    elseif playerSession and refreshPlayer == key then
        clothing.reapply(playerSession.handle)
    end
    refreshPlayer = nil
end

function M.watchToilet()
    if not IsDefined(seatWatch) then return end
    seatWatch:CheckSeatPosition()
    if not seatWatch:HasPendingSeat() then
        if seatHandle and seatHandle > 0 then clothing.finish(seatHandle, seatWatch:CompletedSeat()) end
        seatHandle, seatWatch, seatRevealAt = nil, nil, nil
    end
end

function M.frameCamera()
    camera.frame()
    local devices = locations.devices()
    if IsDefined(devices) then devices:TickBathroomFade() end
end

local function updateApartmentDevices(player, debugPrompts)
    local devices = locations.devices()
    if not IsDefined(devices) then return false end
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
        seatHandle = clothing.begin(player, clothing.Toilet, identity, 40)
        devices:ConfirmSeatClothing()
    end
    if devices:SeatNeedsExitClothing() then
        if seatHandle and seatHandle > 0 then clothing.finish(seatHandle, true) end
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

function M.reset()
    camera.reset()
    local board, listener = choiceBoard, choiceHandle
    choiceBoard, choiceKey, choiceHandle, choiceProxy = nil, nil, nil, nil
    playerSession, immersiveSession, pendingImmersive, refreshPlayer = nil, nil, nil, nil
    storyFixture, showcaseActor, showcaseSeen = nil, nil, nil
    seatHandle, seatWatch, seatRevealAt = nil, nil, nil
    showerFade = nil
    locations.reset()
    choiceExpiry = 0
    showerWorkspotActor, showerWorkspotFixture = nil, nil
    if IsDefined(board) and listener then
        local bridge = presets.bridge()
        local ok, failure = pcall(function()
            if IsDefined(bridge) then bridge:UnsubscribeShowerChoice(board, listener) end
        end)
        if not ok then print("[TransmogEX] Shower listener cleanup failed: " .. tostring(failure)) end
    end
    clothing.reset()
    local devices = locations.devices()
    if IsDefined(devices) then devices:Reset() end
end

function M.update(elapsed, player, bridge, debugPrompts)
    clock = clock + elapsed
    local workspots = Game.GetWorkspotSystem()
    if showcaseActor and clock > showcaseSeen + 0.6 then
        local quests = Game.GetQuestsSystem()
        if not immersiveRunning() and not workspots:IsActorInWorkspot(player)
            and quests:GetFactStr("v_using_apartment_shower") == 0 and quests:GetFactStr("nif_scene_active") ~= 5 then
            showcaseActor = nil
        end
    end
    clothing.check()
    if updateApartmentDevices(player, debugPrompts) then return end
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
        if IsDefined(actor) and actorKey(actor) == showerWorkspotActor then
            showerWorkspotActor, showerWorkspotFixture = nil, nil
        end
        if not showerFade and playerSession and playerSession.source == "ShowerChoice" and actorKey(actor) == playerSession.actor then
            clothing.finish(playerSession.handle, true)
            playerSession = nil
            choiceExpiry = 0
        end
    end)
    if optionalProviders then
        local playerClass = Reflection.GetClass(CName.new("PlayerPuppet"))
        if IsDefined(playerClass) and IsDefined(playerClass:GetFunction(CName.new("ELM_IW_EEX_Start"))) then
            Override("PlayerPuppet", "ELM_IW_EEX_Start", function(_, name, wrapped)
                local id = presets.name(name):upper()
                local kind = id == "SHOWER" and clothing.Shower or id == "TOILET" and clothing.Toilet or nil
                if not kind or not clothing.enabled(kind) or not clothing.allowed() then return wrapped(name) end
            end)
        end
        if IsDefined(playerClass) and IsDefined(playerClass:GetFunction(CName.new("ELM_IW_EEX_Stop"))) then
            ObserveBefore("PlayerPuppet", "ELM_IW_EEX_Stop", function(player)
                if not immersiveSession then return end
                local clone = Game.FindEntityByID(immersiveSession.actor)
                clothing.finish(immersiveSession.handle, IsDefined(clone) and IsDefined(player) and not player:IsDead())
                immersiveSession = nil
            end)
        end
        local showcaseClass = "Showerpunk2077.ShowcaseOutfitBridge"
        local showcase = Reflection.GetClass(CName.new(showcaseClass))
        if IsDefined(showcase) then
            local function claim(actor, session)
                if not IsDefined(actor) then return end
                showcaseActor, showcaseSeen = actorKey(actor), clock
                if session then clothing.finish(session.handle) end
            end
            if IsDefined(showcase:GetFunction(CName.new("CapturePlayerOutfit"))) then
                ObserveBefore(showcaseClass, "CapturePlayerOutfit", function() claim(Game.GetPlayer(), playerSession) end)
            end
            if IsDefined(showcase:GetFunction(CName.new("DressClone"))) then
                ObserveBefore(showcaseClass, "DressClone", function(_, _, actor) claim(actor, immersiveSession) end)
            end
        end
    end
    presets.override(bridgeClass, "BeginInteraction", 3, function(_, actor, kind, source)
        local origin = presets.name(source)
        if origin == "" or origin == "None" then return 0 end
        return clothing.begin(actor, tonumber(EnumInt(kind)), origin, 50)
    end)
    presets.override(bridgeClass, "EndInteraction", 1, function(_, handle)
        if handle > 0 then clothing.finish(handle) end
    end)
    presets.override(bridgeClass, "CompleteInteraction", 1, function(_, handle)
        if handle > 0 then clothing.finish(handle, true) end
    end)
end

return M
