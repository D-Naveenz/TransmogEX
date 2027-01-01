local presets = require("presets")
local M = { Shower = 1, Toilet = 2 }

local groups = {
    { key = "head", label = "Headwear and face", base = { "Head", "Eyes" },
        extra = { "Head", "Balaclava", "Mask", "Glasses", "Eyes", "EyeLeft", "EyeRight", "Wreath", "EarLeft", "EarRight" } },
    { key = "upper", label = "Upper clothing", base = { "Chest", "Torso" },
        extra = { "TorsoUnder", "TorsoInner", "TorsoMiddle", "TorsoOuter", "TorsoAux", "Back",
            "BodyUnder", "BodyInner", "BodyMiddle", "BodyOuter" } },
    { key = "accessories", label = "Jewelry and accessories", base = {},
        extra = { "Neckwear", "NecklaceTight", "NecklaceShort", "NecklaceLong", "Waist",
            "ShoulderLeft", "ShoulderRight", "ElbowLeft", "ElbowRight", "WristLeft", "WristRight",
            "Hands", "HandLeft", "HandRight", "HandPropLeft", "HandPropRight",
            "FingersLeft", "FingersRight", "FingernailsLeft", "FingernailsRight" } },
    { key = "legs", label = "Legwear", toilet = true, base = { "Legs" },
        extra = { "LegsInner", "LegsMiddle", "LegsOuter" } },
    { key = "lowerAccessories", label = "Leg accessories", toilet = false, base = {},
        extra = { "ThighLeft", "ThighRight", "KneeLeft", "KneeRight", "AnkleLeft", "AnkleRight" } },
    { key = "feet", label = "Footwear", toilet = false, base = { "Feet" },
        extra = { "Feet", "ToesLeft", "ToesRight", "ToenailsLeft", "ToenailsRight" } },
    { key = "underwearTop", label = "Upper underwear", base = { "UnderwearTop" }, extra = {} },
    { key = "underwearBottom", label = "Lower underwear", toilet = false, base = { "UnderwearBottom" }, extra = {} }
}

local active, pending
local nextHandle = 0
local settings

M.groups = groups

function M.defaults()
    local defaults = { shower = true, toilet = true, keepShower = true, keepToilet = false, toiletSlots = {} }
    for _, group in ipairs(groups) do
        defaults.toiletSlots[group.key] = group.toilet == true
    end
    return defaults
end

function M.configure(configuration)
    settings = configuration
end

function M.enabled(kind)
    return settings and ((kind == M.Shower and settings.shower and presets.showerPreset() ~= nil)
        or (kind == M.Toilet and settings.toilet))
end

function M.allowed()
    local bridge = presets.bridge()
    return IsDefined(bridge) and bridge:CanChangeAppearance()
end

local function entityKey(actor)
    return tostring(actor:GetEntityID().hash)
end

local function itemIn(tx, actor, slot)
    local item = tx:GetItemInSlot(actor, slot)
    if IsDefined(item) then return item:GetItemID() end
end

local function sameItem(a, b)
    return a == b or (a and b and tostring(a) == tostring(b))
end

local function slotPlan(system, parts)
    local slots, seen, wanted = {}, {}, {}
    local function add(slot)
        local key = tostring(slot)
        if not seen[key] then
            seen[key] = true
            slots[#slots + 1] = slot
        end
        return key
    end
    for _, group in ipairs(groups) do
        if parts or settings.toiletSlots[group.key] then
            for _, name in ipairs(group.base) do add(TweakDBID.new("AttachmentSlots." .. name)) end
            for _, name in ipairs(group.extra) do add(TweakDBID.new("OutfitSlots." .. name)) end
        end
    end
    if parts then
        for _, slot in ipairs(system:GetOutfitSlots()) do add(slot) end
        for _, part in ipairs(parts) do
            local item, slot = part:GetItemID(), part:GetSlotID()
            if not system:IsBaseSlot(slot) then slot = system:GetItemSlot(item) end
            if system:IsManagedSlot(slot) then wanted[add(slot)] = item end
        end
    end
    return slots, wanted
end

local function change(slot, wanted, session, actor, tx)
    local before = itemIn(tx, actor, slot)
    if not before and not wanted then return false end
    if before and wanted and ItemID.GetTDBID(before) == ItemID.GetTDBID(wanted) then return false end

    local entry = { slot = slot, before = before }
    session.changes[#session.changes + 1] = entry
    if before then
        tx:RemoveItemFromSlot(actor, slot)
        if itemIn(tx, actor, slot) then return false end
    end
    if wanted then
        local preview = tx:CreatePreviewItemID(wanted)
        if not tx:HasItem(actor, preview) then
            entry.created = preview
            tx:GivePreviewItemByItemID(actor, wanted)
        end
        entry.preview = preview
        tx:AddItemToSlot(actor, slot, preview, true)
    end
    return not sameItem(before, itemIn(tx, actor, slot))
end

local function restore(session)
    local actor = Game.FindEntityByID(session.entity)
    if not IsDefined(actor) then return end
    local tx = Game.GetTransactionSystem()
    local cleanup = {}
    local redressed = false
    for index = #session.changes, 1, -1 do
        local entry = session.changes[index]
        local ok, failure = pcall(function()
            local now = itemIn(tx, actor, entry.slot)
            if (not now or sameItem(now, entry.preview)) and not sameItem(now, entry.before) then
                if now then tx:RemoveItemFromSlot(actor, entry.slot) end
                if entry.before and not itemIn(tx, actor, entry.slot) and tx:HasItem(actor, entry.before) then
                    tx:AddItemToSlot(actor, entry.slot, entry.before, true)
                end
                if not sameItem(now, itemIn(tx, actor, entry.slot)) then redressed = true end
            end
            if entry.created then cleanup[tostring(entry.created)] = entry.created end
        end)
        if not ok then print("[TransmogEX] Clothing restore failed: " .. tostring(failure)) end
    end
    for _, slot in ipairs(session.slots) do
        local ok, item = pcall(itemIn, tx, actor, slot)
        if ok and item then cleanup[tostring(item)] = nil end
    end
    for _, item in pairs(cleanup) do
        if tx:HasItem(actor, item) then tx:RemoveItem(actor, item, 1) end
    end
    return redressed
end

local function appearanceMatches(system, before, wasActive)
    if system:IsActive() ~= wasActive then return false end
    local current = presets.bridge():ReadAppearance()
    if #current ~= #before then return false end
    local slots = {}
    for _, part in ipairs(before) do slots[tostring(part:GetSlotID())] = part:GetItemID() end
    for _, part in ipairs(current) do
        if not sameItem(slots[tostring(part:GetSlotID())], part:GetItemID()) then return false end
    end
    return true
end

local function retain(session)
    local system, player = presets.system(), Game.GetPlayer()
    if not IsDefined(player) or entityKey(player) ~= session.playerID
        or not IsDefined(system) or system:IsBlocked() or not M.allowed()
        or not appearanceMatches(system, session.before, session.wasActive) then return end
    local parts, name = session.wanted, session.preset
    if session.kind == M.Toilet then
        parts = {}
        local hidden = {}
        for _, slot in ipairs(session.slots) do hidden[tostring(slot)] = true end
        for _, part in ipairs(session.before) do
            if not hidden[tostring(part:GetSlotID())]
                and not hidden[tostring(system:GetItemSlot(part:GetItemID()))] then
                parts[#parts + 1] = part
            end
        end
        if #parts == #session.before then return end
    end
    if not presets.bridge():ApplyAppearance(parts, name or CName.new("")) then
        if session.wasActive then
            presets.bridge():ApplyAppearance(session.before, session.previousName)
        else
            system:Deactivate()
        end
        print("[TransmogEX] Could not keep the interaction outfit.")
        return
    end
    local original = session.priorPending or session
    pending = {
        playerID = session.playerID, before = original.before, wasActive = original.wasActive,
        previousName = original.previousName, retained = presets.bridge():ReadAppearance(),
        retainedActive = system:IsActive()
    }
    print("[TransmogEX] " .. session.source .. " left an outfit to restore at a towel rack.")
    return true
end

function M.canRedress()
    if active or not pending then return false end
    local system, player = presets.system(), Game.GetPlayer()
    return IsDefined(player) and entityKey(player) == pending.playerID
        and IsDefined(system) and not system:IsBlocked()
        and appearanceMatches(system, pending.retained, pending.retainedActive)
end

function M.redress()
    if not M.canRedress() then return false end
    local system = presets.system()
    if pending.wasActive then
        if not presets.bridge():ApplyAppearance(pending.before, pending.previousName) then return false end
    else
        system:Deactivate()
        if system:IsActive() then return false end
    end
    pending = nil
    print("[TransmogEX] Restored the outfit at a towel rack.")
    return true
end

function M.reset()
    M.finish()
    pending = nil
end

-- Return whether the prior outfit was visibly restored. Retaining the device
-- outfit can replace temporary previews internally while the cut is covered.
function M.finish(handle, completed)
    if not active or (handle and active.handle ~= handle) then return false end
    local previous = active
    active = nil
    local redressed = restore(previous)
    if completed and previous.before and retain(previous) then return false end
    return redressed == true
end

function M.begin(actor, kind, source, priority)
    if not M.enabled(kind) or not M.allowed() or not IsDefined(actor)
        or not actor:IsA("gamePuppet") then return 0 end
    local preset, parts
    if kind == M.Shower then preset, parts = presets.showerPreset() end
    local system = presets.system()
    if kind == M.Shower and (not parts or not IsDefined(system)) then return 0 end
    local actorID = entityKey(actor)
    if active then
        if active.priority > priority or (active.priority == 50 and active.source ~= source) then return 0 end
        if active.actorID == actorID and active.kind == kind and active.source == source then
            return active.handle
        end
        M.finish()
    end
    local slots, wanted = slotPlan(system, parts)
    local priorPending = M.canRedress() and pending or nil
    nextHandle = nextHandle + 1
    active = { handle = nextHandle, entity = actor:GetEntityID(), actorID = actorID,
        kind = kind, source = source, priority = priority, changes = {}, slots = slots, changed = false }
    local keep = kind == M.Shower and settings.keepShower or kind == M.Toilet and settings.keepToilet
    if keep and IsDefined(system) and not system:IsBlocked() then
        local player = Game.GetPlayer()
        if IsDefined(player) then
            active.playerID = entityKey(player)
            active.wasActive = system:IsActive()
            active.previousName = presets.bridge():GetAppliedPreset()
            active.before = presets.bridge():ReadAppearance()
            active.priorPending = priorPending
            active.preset, active.wanted = preset, parts and presets.copyParts(parts)
        end
    end
    local tx = Game.GetTransactionSystem()
    for _, slot in ipairs(slots) do
        local ok, changed = pcall(change, slot, wanted[tostring(slot)], active, actor, tx)
        if not ok then
            print("[TransmogEX] Clothing change failed: " .. tostring(changed))
            M.finish()
            return 0
        end
        active.changed = active.changed or changed
    end
    return nextHandle
end

function M.changedClothing(handle)
    return M.isActive(handle) and active.changed
end

function M.isActive(handle)
    return active ~= nil and active.handle == handle
end

function M.hasActiveChange()
    return active ~= nil
end

function M.reapply(handle)
    if not M.isActive(handle) then return end
    local actor = Game.FindEntityByID(active.entity)
    if not IsDefined(actor) then return end
    local tx = Game.GetTransactionSystem()
    for _, entry in ipairs(active.changes) do
        local now = itemIn(tx, actor, entry.slot)
        if sameItem(now, entry.before) then
            if now then tx:RemoveItemFromSlot(actor, entry.slot) end
            if entry.preview and not itemIn(tx, actor, entry.slot) and tx:HasItem(actor, entry.preview) then
                tx:AddItemToSlot(actor, entry.slot, entry.preview, true)
            end
        end
    end
end

function M.check()
    if active and (not IsDefined(Game.FindEntityByID(active.entity))
        or not M.enabled(active.kind) or not M.allowed()) then
        M.finish()
    end
end

return M
