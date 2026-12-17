local M = {}

local outfitClass = "EquipmentEx.OutfitSystem"
local stateClass = "EquipmentEx.OutfitState"
local setClass = "EquipmentEx.OutfitSet"
local partClass = "EquipmentEx.OutfitPart"
local bridgeClass = "TransmogEX.Wardrobe.WardrobeSystem"

local result = {
    Unavailable = 0, Created = 1, AlreadyRegistered = 2, Updated = 3,
    InvalidInput = 4, Conflict = 5, Denied = 6, Busy = 7
}

local installed = false
local guardsVerified
local guardProbeID
local authorizedID
local editID
local saveSignatures
local unpackArguments = table.unpack or unpack

function M.name(value)
    return value and Game.NameToString(value) or ""
end

function M.intern(value)
    CName.add(value)
    return CName.new(value)
end

function M.bridge()
    return Game.GetScriptableSystemsContainer():Get(CName.new(bridgeClass))
end

function M.liveSystem()
    return Game.GetScriptableSystemsContainer():Get(CName.new(outfitClass))
end

function M.system()
    if installed and guardsVerified then return M.liveSystem() end
end

function M.info(id)
    local bridge = M.bridge()
    return IsDefined(bridge) and bridge:GetPresetInfo(id) or nil
end

local function reserved(id)
    if guardProbeID and id == guardProbeID then return true end
    local info = M.info(id)
    return info and info.isReserved
end

local function writable(id)
    return (authorizedID ~= nil and authorizedID == id) or not reserved(id)
end

local function write(id, callback)
    local previous = authorizedID
    authorizedID = id
    local ok, value = pcall(callback)
    authorizedID = previous
    if not ok then
        print("[TransmogEX] Outfit write failed: " .. tostring(value))
        return false
    end
    return value == true
end

local function verifyGuards()
    if guardsVerified ~= nil then return guardsVerified end
    guardProbeID = CName.new("TXEX.__WRITE_PROBE")
    local ordinaryID = M.intern("TXEX.__ORDINARY_PROBE")
    local verified = true
    for _, signature in ipairs(saveSignatures) do
        -- Each check uses fresh state detached from the loaded save.
        for _, id in ipairs({ guardProbeID, ordinaryID }) do
            local expected = id == ordinaryID
            local ok, result, exists = pcall(function()
                local state = NewObject(stateClass)
                local save = state[signature.fullName]
                local saved
                if signature.arity == 3 then
                    saved = save(state, id, false, 0.0)
                else
                    saved = save(state, id, {}, false, 0.0)
                end
                return saved, IsDefined(state:GetOutfit(id))
            end)
            if not ok or result ~= expected or exists ~= expected then
                print(("[TransmogEX] Guard probe %s (%s): expected return and presence %s; got %s / %s")
                    :format(signature.fullName, expected and "ordinary" or "reserved",
                        tostring(expected), tostring(result), tostring(exists)))
                verified = false
            end
        end
    end
    guardProbeID = nil
    guardsVerified = verified
    return guardsVerified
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

local function materialize(bridge, system, parts)
    local converted, occupied, items = {}, {}, {}
    for _, part in ipairs(parts or {}) do
        if not IsDefined(part) or not bridge:IsValidPresetItem(part.item) then
            return nil
        end
        local slot = part.slot
        if not bridge:IsValidSlot(slot) then slot = system:GetItemSlot(part.item) end
        if not bridge:IsValidSlot(slot) or not system:IsEquippable(part.item, slot) then return nil end
        local slotKey, itemKey = tostring(slot), tostring(part.item)
        if occupied[slotKey] or items[itemKey] then return nil end
        occupied[slotKey], items[itemKey] = true, true
        local copy = NewObject(partClass)
        copy:SetItemID(part.item)
        copy:SetSlotID(slot)
        converted[#converted + 1] = copy
    end
    return converted
end

local function replaceRegularOutfit(bridge, system, id)
    if bridge:IsReplacementHandled(id) then return false end
    local info = bridge:GetPresetInfo(id)
    if not info.isReserved or not system:HasOutfit(id) then return false end
    local exact, folded
    local matches = 0
    local label = info.displayName
    for _, candidate in ipairs(system:GetOutfits()) do
        if candidate ~= id and not reserved(candidate) then
            local name = M.name(candidate)
            if name == label then
                exact = candidate
                break
            elseif name:lower() == label:lower() then
                folded = candidate
                matches = matches + 1
            end
        end
    end
    local target = exact or (matches == 1 and folded or nil)
    if target then
        if not system:DeleteOutfit(target) then
            print("[TransmogEX] Could not replace regular outfit for " .. M.name(id))
            return false
        end
    elseif matches > 1 then
        print("[TransmogEX] Multiple regular outfits match " .. M.name(id) .. " by case")
    end
    bridge:MarkReplacementHandled(id)
    return target ~= nil
end

local function register(bridge, owner, key, title, credential, parts, internal)
    local system = installed and M.liveSystem() or nil
    if not IsDefined(system) or not bridge:IsReady() or bridge:HasUnsupportedPresetCatalog()
        or bridge:IsPresetUninstallPrepared()
        or not verifyGuards() then return result.Unavailable end
    if not owner:match("^[%w_]+$") or not key:match("^[%w_]+$")
        or #owner + #key + 1 > 32 or not title:match("%S") or credential == "" then
        return result.InvalidInput
    end
    owner, key = owner:upper(), key:upper()
    if owner == "TXEX" and not internal then return result.Denied end
    local legacyId = M.intern(owner .. "." .. key)
    local id = bridge:ResolvePresetId(legacyId)
    local migrated = bridge:HasMigratedPresetCatalog()
    if migrated then
        local name = bridge:DeriveReservedPresetName(owner, title)
        if name == "" then return result.InvalidInput end
        if not reserved(id) then
            if not bridge:CanRegisterPresetOwner(owner, credential) then return result.Denied end
            if system:HasOutfit(legacyId) then return result.Conflict end
            id = M.intern(name)
            if reserved(id) or system:HasOutfit(id) then return result.Conflict end
        end
    end
    if system:HasOutfit(id) then
        if not reserved(id) then return result.Conflict end
        if not bridge:MatchesOwner(id, credential) then return result.Denied end
        if not migrated and replaceRegularOutfit(bridge, system, id) then system:TriggerOutfitListEvent() end
        return result.AlreadyRegistered
    end
    if reserved(id) and not bridge:MatchesOwner(id, credential) then return result.Denied end
    local initial = materialize(bridge, system, parts)
    if not initial then return result.InvalidInput end
    if not write(id, function() return system:AddOutfit(id, initial, false) end) then
        return result.Conflict
    end
    bridge:RecordPreset(id, title, owner, credential)
    if migrated then
        bridge:RecordPresetAlias(id, legacyId)
    else
        replaceRegularOutfit(bridge, system, id)
    end
    system:TriggerOutfitListEvent()
    return result.Created
end

function M.seed()
    local bridge = M.bridge()
    if IsDefined(bridge) then
        return register(bridge, "TXEX", "NUDE", "Nude", "TransmogEX", {}, true)
    end
    return result.Unavailable
end

function M.nudeAvailable()
    local system = M.system()
    local bridge = M.bridge()
    if not IsDefined(system) or not IsDefined(bridge) then return false end
    local name = bridge:ResolvePresetId(CName.new("TXEX.NUDE"))
    return reserved(name) and system:HasOutfit(name)
end

function M.nudeParts()
    if M.nudeAvailable() then return M.system():GetOutfitParts(M.bridge():ResolvePresetId(CName.new("TXEX.NUDE"))) end
end

function M.setEdit(id)
    editID = id
end

function M.saveEdit(system, id)
    if system:IsBlocked() or editID ~= id or not system:HasOutfit(id) then return false end
    return write(id, function() return system:SaveOutfit(id, true) end)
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

function M.installGuards()
    saveSignatures = M.override(stateClass, "SaveOutfit", nil, function(self, name, ...)
        local arguments = { ... }
        local wrapped = table.remove(arguments)
        if writable(name) then return wrapped(name, unpackArguments(arguments)) end
        return false
    end, 2)
    M.override(outfitClass, "SaveOutfit", 2, function(self, name, overwrite, wrapped)
        return writable(name) and wrapped(name, overwrite) or false
    end)
    M.override(outfitClass, "AddOutfit", 3, function(self, name, parts, overwrite, wrapped)
        return writable(name) and wrapped(name, parts, overwrite) or false
    end)
    M.override(stateClass, "CopyOutfit", 3, function(self, name, from, timestamp, wrapped)
        if not reserved(name) then return wrapped(name, from, timestamp) end
        return false
    end)
    M.override(stateClass, "DeleteOutfit", 1, function(self, id, wrapped)
        return not reserved(id) and wrapped(id) or false
    end)
    M.override(stateClass, "DeleteAllOutfits", 0, function(self, wrapped)
        local names, protected = {}, false
        for _, outfit in ipairs(self:GetOutfits()) do
            local id = outfit:GetName()
            if reserved(id) then protected = true else names[#names + 1] = id end
        end
        if not protected then return wrapped() end
        for _, id in ipairs(names) do self:DeleteOutfit(id) end
        return #names > 0
    end)
    M.override(setClass, "SetName", 1, function(self, name, wrapped)
        if not reserved(self:GetName()) and not reserved(name) then wrapped(name) end
    end)
    M.override(setClass, "SetParts", 1, function(self, parts, wrapped)
        if writable(self:GetName()) then wrapped(parts) end
    end)
    M.override(setClass, "GetParts", 0, function(self, wrapped)
        local parts = wrapped()
        return reserved(self:GetName()) and M.copyParts(parts) or parts
    end)

    M.override(bridgeClass, "Register", 5, function(bridge, owner, key, title, credential, parts)
        return Enum.new("TransmogEX.Wardrobe.PresetResult",
            register(bridge, owner, key, title, credential, parts, false))
    end)
    local function updateOwned(bridge, id, credential, requested)
        local system = M.system()
        if not IsDefined(system) or not bridge:IsReady() or bridge:HasUnsupportedPresetCatalog()
            or bridge:IsPresetUninstallPrepared()
            or not verifyGuards() then return result.Unavailable end
        id = bridge:ResolvePresetId(id)
        if not reserved(id) or id == bridge:ResolvePresetId(CName.new("TXEX.NUDE"))
            or not bridge:MatchesOwner(id, credential) then return result.Denied end
        if editID == id then return result.Busy end
        if not system:HasOutfit(id) then return result.Conflict end
        local parts = materialize(bridge, system, requested)
        if not parts then return result.InvalidInput end
        if not write(id, function() return system:AddOutfit(id, parts, true) end) then
            return result.Conflict
        end
        system:TriggerOutfitListEvent()
        return result.Updated
    end
    M.override(bridgeClass, "UpdateOwned", 3, function(...)
        return Enum.new("TransmogEX.Wardrobe.PresetResult", updateOwned(...))
    end)
    return true
end

function M.enable()
    installed = true
end

return M
