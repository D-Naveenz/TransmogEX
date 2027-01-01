local M = {}

local outfitClass = "EquipmentEx.OutfitSystem"
local partClass = "EquipmentEx.OutfitPart"
local bridgeClass = "TransmogEX.Wardrobe.WardrobeSystem"
local entries, revision
local resultUnavailable = 0

function M.name(value)
    return value and Game.NameToString(value) or ""
end

function M.bridge()
    return Game.GetScriptableSystemsContainer():Get(CName.new(bridgeClass))
end

function M.system()
    return Game.GetScriptableSystemsContainer():Get(CName.new(outfitClass))
end

function M.info(id)
    local bridge = M.bridge()
    return IsDefined(bridge) and bridge:GetPresetInfo(id) or nil
end

local function reserved(id)
    local info = M.info(id)
    return info and info.isReserved
end

function M.copyParts(parts)
    local copies = {}
    for _, part in ipairs(parts or {}) do
        local copy = NewObject(partClass)
        copy:SetItemID(part:GetItemID())
        copy:SetSlotID(part:GetSlotID())
        copies[#copies + 1] = copy
    end
    return copies
end

function M.seed()
    local bridge = M.bridge()
    if not IsDefined(bridge) then return resultUnavailable end
    return tonumber(EnumInt(bridge:SeedNudePreset()))
end

function M.nudeAvailable()
    local system = M.system()
    local bridge = M.bridge()
    if not IsDefined(system) or not IsDefined(bridge) then return false end
    local name = bridge:ResolvePresetId(CName.new("TXEX.NUDE"))
    return reserved(name) and bridge:HasPreset(name)
end

function M.showerPreset()
    local system, bridge = M.system(), M.bridge()
    if not IsDefined(system) or not IsDefined(bridge) then return end
    local id = bridge:GetShowerPreset()
    if reserved(id) and bridge:HasPreset(id) then
        return id, bridge:GetPresetParts(id)
    end
    if M.nudeAvailable() then
        id = bridge:ResolvePresetId(CName.new("TXEX.NUDE"))
        return id, bridge:GetPresetParts(id)
    end
end

function M.list()
    local bridge, system = M.bridge(), M.system()
    if not IsDefined(bridge) or not IsDefined(system) then return {} end
    local version = bridge:GetPresetRevision()
    if entries and revision == version then return entries end
    local updated = {}
    for _, id in ipairs(bridge:ListPresets()) do
        local info = bridge:GetPresetInfo(id)
        if info and info.isReserved then updated[#updated + 1] = info end
    end
    table.sort(updated, function(a, b)
        if a.isLocked ~= b.isLocked then return a.isLocked end
        local left, right = a.displayName:lower(), b.displayName:lower()
        if left == right then return M.name(a.id) < M.name(b.id) end
        return left < right
    end)
    entries, revision = updated, version
    return entries
end

function M.reset()
    entries, revision = nil, nil
end

function M.canQueueEdit(info)
    return info and info.canEditContents and (info.isManaged or info.isLocked)
end

local function cleanTitle(title)
    local cleaned = title:match("^%s*(.-)%s*$")
    if cleaned == "" or #cleaned > 80 or cleaned:find("%c") or cleaned:find("##", 1, true) then return nil end
    return cleaned
end

function M.manage(action, id, value)
    local system, bridge = M.system(), M.bridge()
    if not IsDefined(system) or not IsDefined(bridge) or not bridge:CanWriteReservedPresets()
        or bridge:IsDirectWardrobeBusy() or system:IsBlocked() then
        return false, "The preset catalog is busy or unavailable."
    end
    local options = type(value) == "table" and value or nil
    local wardrobeTitle
    if options then
        local title = options.wardrobeTitle:match("^%s*(.-)%s*$")
        wardrobeTitle = title == "" and "" or cleanTitle(title)
        if wardrobeTitle == nil then return false, "Enter a short wardrobe title without control characters or ##." end
        value = options.name
    end
    if action == "add" or action == "rename" or action == "copy" then
        value = cleanTitle(value)
        if not value then return false, "Enter a short name without control characters or ##." end
        for _, entry in ipairs(M.list()) do
            if entry.isManaged and (action ~= "rename" or entry.id ~= id)
                and entry.displayName:lower() == value:lower() then
                return false, "A preset with that name already exists."
            end
        end
    end
    if action == "add" then
        if options then
            id = bridge:CreateManagedPresetWithWardrobeOptions(value, options.visible, wardrobeTitle)
        else
            id = bridge:CreateManagedPreset(value)
        end
        if M.name(id) == "" then return false, "Could not capture V's appearance." end
    elseif action == "copy" and options then
        id = bridge:CopyManagedPreset(id, value, options.visible, wardrobeTitle)
        if M.name(id) == "" then return false, "Could not copy the preset." end
    else
        local info = id and M.info(id)
        if action == "edit" and M.canQueueEdit(info) and bridge:HasPreset(id) then
            if bridge:RequestPresetEdit(id) then return true, "Open a physical wardrobe to edit this preset." end
            return false, "Could not queue this preset for editing."
        end
        if not info or not info.isManaged or info.isLocked or not bridge:HasPreset(id) then
            return false, "This preset is unavailable or locked."
        end
        local success
        if action == "rename" then
            success = bridge:RenameManagedPreset(id, value)
        elseif action == "delete" then
            success = bridge:DeleteManagedPreset(id)
        elseif action == "visibility" then
            success = bridge:SetPhysicalWardrobeVisibility(id, value)
        elseif action == "wardrobeOptions" and options then
            success = bridge:SetPhysicalWardrobeOptions(id, options.visible, wardrobeTitle)
        end
        if not success then return false, "Could not update the preset." end
    end
    system:TriggerOutfitListEvent()
    return true, nil, id
end

-- Resolve overloads by reflected names rather than hardcoding compiler-mangled signatures.
function M.override(class, name, count, callback, expected)
    local reflected = Reflection.GetClass(CName.new(class))
    if not IsDefined(reflected) then error("Missing class " .. class) end
    local matches = {}
    for _, method in ipairs(reflected:GetFunctions()) do
        if M.name(method:GetName()) == name then
            local arity = #method:GetParameters()
            if not count or arity == count then
                matches[#matches + 1] = { fullName = M.name(method:GetFullName()), arity = arity }
            end
        end
    end
    if #matches ~= (expected or 1) then error("Unexpected signature count for " .. class .. "." .. name) end
    for _, match in ipairs(matches) do
        if Override(class, match.fullName, callback) == false then error("CET refused " .. class .. "." .. match.fullName) end
    end
    return matches
end

return M
