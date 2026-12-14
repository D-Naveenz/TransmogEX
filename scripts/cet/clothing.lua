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

local active
local nextHandle = 0
local settings

M.groups = groups

function M.defaults()
    local defaults = { shower = true, toilet = true, showerSlots = {}, toiletSlots = {} }
    for _, group in ipairs(groups) do
        defaults.showerSlots[group.key] = true
        defaults.toiletSlots[group.key] = group.toilet
    end
    return defaults
end

function M.configure(configuration)
    settings = configuration
end

function M.enabled(kind)
    return settings and ((kind == M.Shower and settings.shower) or (kind == M.Toilet and settings.toilet))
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

local function slotPlan(kind, system, parts)
    local slots, seen, wanted = {}, {}, {}
    local function add(slot)
        local key = tostring(slot)
        if not seen[key] then
            seen[key] = true
            slots[#slots + 1] = slot
        end
        return key
    end
    local manual = kind == M.Shower and settings.showerSlots or settings.toiletSlots
    for _, group in ipairs(groups) do
        if parts or manual[group.key] then
            for _, name in ipairs(group.base) do add(TweakDBID.new("AttachmentSlots." .. name)) end
            if IsDefined(system) then
                for _, name in ipairs(group.extra) do add(TweakDBID.new("OutfitSlots." .. name)) end
            end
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
    if not before and not wanted then return end
    if before and wanted and ItemID.GetTDBID(before) == ItemID.GetTDBID(wanted) then return end

    local entry = { slot = slot, before = before }
    session.changes[#session.changes + 1] = entry
    if before then
        tx:RemoveItemFromSlot(actor, slot)
        if itemIn(tx, actor, slot) then return end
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
end

local function restore(session)
    local actor = Game.FindEntityByID(session.entity)
    if not IsDefined(actor) then return end
    local tx = Game.GetTransactionSystem()
    local cleanup = {}
    for index = #session.changes, 1, -1 do
        local entry = session.changes[index]
        local ok, failure = pcall(function()
            local now = itemIn(tx, actor, entry.slot)
            if (not now or sameItem(now, entry.preview)) and not sameItem(now, entry.before) then
                if now then tx:RemoveItemFromSlot(actor, entry.slot) end
                if entry.before and not itemIn(tx, actor, entry.slot) and tx:HasItem(actor, entry.before) then
                    tx:AddItemToSlot(actor, entry.slot, entry.before, true)
                end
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
end

function M.finish(handle)
    if not active or (handle and active.handle ~= handle) then return end
    local previous = active
    active = nil
    restore(previous)
end

function M.begin(actor, kind, source, priority)
    if not M.enabled(kind) or not M.allowed() or not IsDefined(actor)
        or not actor:IsA("gamePuppet") then return 0 end
    local actorID = entityKey(actor)
    if active then
        if active.priority > priority or (active.priority == 50 and active.source ~= source) then return 0 end
        if active.actorID == actorID and active.kind == kind and active.source == source then
            return active.handle
        end
        M.finish()
    end
    local system = presets.liveSystem()
    local parts = kind == M.Shower and presets.nudeParts() or nil
    local slots, wanted = slotPlan(kind, system, parts)
    nextHandle = nextHandle + 1
    active = { handle = nextHandle, entity = actor:GetEntityID(), actorID = actorID,
        kind = kind, source = source, priority = priority, changes = {}, slots = slots }
    local tx = Game.GetTransactionSystem()
    for _, slot in ipairs(slots) do
        local ok, failure = pcall(change, slot, wanted[tostring(slot)], active, actor, tx)
        if not ok then
            print("[TransmogEX] Clothing change failed: " .. tostring(failure))
            M.finish()
            return 0
        end
    end
    return nextHandle
end

function M.isActive(handle)
    return active ~= nil and active.handle == handle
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
