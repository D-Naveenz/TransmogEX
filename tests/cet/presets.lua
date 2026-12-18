package.path = "scripts/cet/?.lua;" .. package.path
IsDefined = function(value) return value ~= nil end
local probe = "TXEX.__WRITE_PROBE"
local pool = {}
local nameIdentity = { __eq = function(a, b) return a.identity == b.identity end }
CName = {
    new = function(value)
        if value == "" then error("Wardrobe state and commands must not depend on an empty CET CName") end
        if value == probe then return setmetatable({ identity = value }, nameIdentity) end
        return value
    end,
    add = function(value) pool[value] = true end
}
Enum = { new = function(_, value) return value end }

local classes = {
    ["EquipmentEx.OutfitSystem"] = { SaveOutfit = { 2 }, AddOutfit = { 3 } },
    ["EquipmentEx.OutfitState"] = {
        SaveOutfit = { 3, 4 }, CopyOutfit = { 3 }, DeleteOutfit = { 1 }, DeleteAllOutfits = { 0 }
    },
    ["EquipmentEx.OutfitSet"] = { SetName = { 1 }, SetParts = { 1 }, GetParts = { 0 } },
    ["TransmogEX.Wardrobe.WardrobeSystem"] = { Register = { 5 }, UpdateOwned = { 3 } }
}
local hooks = {}
local function hook(class, name, arity)
    return assert(hooks[(class .. "." .. name .. ";" .. arity)])
end

Reflection = {
    GetClass = function(class)
        if not classes[class] then return nil end
        return { GetFunctions = function()
            local methods = {}
            for name, arities in pairs(classes[class]) do
                for _, arity in ipairs(arities) do
                    methods[#methods + 1] = {
                        GetName = function() return name end,
                        GetFullName = function() return name .. ";" .. arity end,
                        GetParameters = function()
                            local args = {}
                            for index = 1, arity do args[index] = index end
                            return args
                        end
                    }
                end
            end
            return methods
        end }
    end
}
Override = function(class, name, func) hooks[class .. "." .. name] = func end

local contents = { NORMAL = {}, NUDE = { "legacy" }, ["NUDE(P)"] = { "keep" },
    ["Uniform"] = {}, ["UNIFORM"] = {} }
local reservations = {}
local bridgeClass = "TransmogEX.Wardrobe.WardrobeSystem"
local outfitClass = "EquipmentEx.OutfitSystem"
local stateClass = "EquipmentEx.OutfitState"
NewObject = function(class)
    assert(class == stateClass)
    local saved = {}
    local state = { GetOutfit = function(_, id) return saved[type(id) == "table" and id.identity or id] end }
    for _, arity in ipairs({ 3, 4 }) do
        state["SaveOutfit;" .. arity] = function(self, id, ...)
            local args = { ... }
            if type(id) == "table" then id = CName.new(id.identity) end
            args[#args + 1] = function(name)
                saved[type(name) == "table" and name.identity or name] = {}
                return true
            end
            return hook(stateClass, "SaveOutfit", arity)(self, id, table.unpack(args))
        end
    end
    return state
end
local system = {
    HasOutfit = function(_, name) return contents[name] ~= nil end,
    GetOutfitParts = function(_, name) return contents[name] end,
    GetOutfits = function()
        local names = {}
        for name in pairs(contents) do names[#names + 1] = name end
        return names
    end,
    AddOutfit = function(self, id, parts, overwrite)
        return hook(outfitClass, "AddOutfit", 3)(self, id, parts, overwrite, function(name, items, canOverwrite)
            if contents[name] and not canOverwrite then return false end
            contents[name] = items
            return true
        end)
    end,
    TriggerOutfitListEvent = function() end
}
system.IsBlocked = function() return false end
system.TXEX_CurrentAppearance = function() return { "current" } end
system.DeleteOutfit = function(self, name)
    return hook(stateClass, "DeleteOutfit", 1)(self, name, function(id)
        contents[id] = nil
        return true
    end)
end
local bridge = {
    CanWriteReservedPresets = function(self)
        return not (self.catalogDisconnected or self.unsupportedCatalog or self.uninstallPrepared)
    end,
    GetPresetInfo = function(_, name) return reservations[name] end,
    ResolvePresetId = function(self, name) return self.aliases and self.aliases[name] or name end,
    HasMigratedPresetCatalog = function(self) return self.aliases ~= nil end,
    IsSavingDirectDraft = function(self, id) return self.directDraftId == id end,
    IsEditingDirectDraft = function(self, id) return self.editingDirectDraftId == id end,
    IsDirectWardrobeBusy = function() return false end,
    DeriveReservedPresetName = function(_, owner, title)
        if #owner > 12 or not owner:match("^[A-Z0-9]+$") or title:find(".", 1, true) then return "" end
        return owner .. "." .. title
    end,
    CanRegisterPresetOwner = function(_, owner, credential)
        for _, entry in pairs(reservations) do
            if entry.ownerNamespace == owner and entry.credential ~= credential then return false end
        end
        return true
    end,
    RecordPresetAlias = function(self, name, alias) self.aliases[alias] = name end,
    LockBuiltInPreset = function(_, name) reservations[name].isLocked = true end,
    MatchesOwner = function(_, name, credential) return reservations[name].credential == credential end,
    RecordPreset = function(_, name, label, owner, credential)
        reservations[name] = {
            id = name, isReserved = true, isLocked = false, displayName = label, ownerNamespace = owner, credential = credential
        }
    end,
}
bridge.NextManagedPresetId = function() return "TXEX.User1" end
bridge.RecordManagedPreset = function(self, id, title)
    self:RecordPreset(id, title, "TXEX", "TransmogEX")
    reservations[id].isManaged = true
end
bridge.RenameManagedPreset = function(_, id, title) reservations[id].displayName = title; return true end
bridge.SetPhysicalWardrobeVisibility = function(_, id, visible)
    reservations[id].showInPhysicalWardrobes = visible
    return true
end
bridge.ForgetManagedPreset = function(_, id) reservations[id] = nil end
local systems = { [outfitClass] = system, [bridgeClass] = bridge }
Game = {
    NameToString = function(value)
        if type(value) == "table" then return pool[value.identity] and value.identity or "" end
        return value
    end,
    GetScriptableSystemsContainer = function()
        return { Get = function(_, class) return systems[class] end }
    end
}

local presets = require("presets")
assert(presets.installGuards())
presets.enable()
bridge.catalogDisconnected = true
assert(presets.seed() == 0 and contents["TXEX.NUDE"] == nil and contents.NUDE[1] == "legacy")
bridge.catalogDisconnected = false
assert(presets.seed() == 1 and presets.seed() == 2)
assert(reservations["TXEX.NUDE"].displayName == "Nude")
assert(contents.NUDE[1] == "legacy" and contents["NUDE(P)"][1] == "keep")
contents["TXEX.NUDE"][1] = "saved accessory"
contents.NUDE = { "created later" }
assert(presets.seed() == 2 and contents.NUDE[1] == "created later")
assert(#contents["TXEX.NUDE"] == 0 and reservations["TXEX.NUDE"].isLocked)
assert(pool["TXEX.NUDE"] and not pool[probe])
assert(Game.NameToString(CName.new(probe)) == "")

local register = hook(bridgeClass, "Register", 5)
local update = hook(bridgeClass, "UpdateOwned", 3)
assert(register(bridge, "TXEX", "NUDE", "Other", "TransmogEX", {}) == 6)
assert(register(bridge, "example", "uniform", "Nude", "owner", {}) == 1)
assert(contents.NUDE[1] == "created later" and #contents["TXEX.NUDE"] == 0)
assert(register(bridge, "example", "exact", "Uniform", "owner", {}) == 1)
assert(contents.Uniform and contents.UNIFORM)
assert(register(bridge, "example", "new", "Uniform", "other", {}) == 6)
assert(register(bridge, "example_mod", "new", "Uniform", "owner", {}) == 4)
contents.MAID, contents.maid = {}, {}
assert(register(bridge, "example", "ambiguous", "Maid", "owner", {}) == 1)
assert(contents.MAID and contents.maid)
assert(register(bridge, "example", "uniform", "Changed", "owner", {}) == 2)
assert(reservations["EXAMPLE.UNIFORM"].displayName == "Nude")
assert(register(bridge, "example", "uniform", "Changed", "other", {}) == 6)
assert(update(bridge, "EXAMPLE.UNIFORM", "other", {}) == 6)
assert(update(bridge, "EXAMPLE.UNIFORM", "owner", {}) == 3)
assert(not system:AddOutfit("EXAMPLE.UNIFORM", {}, true))
bridge.directDraftId = "EXAMPLE.UNIFORM"
assert(system:AddOutfit("EXAMPLE.UNIFORM", {}, true))
assert(not system:AddOutfit("TXEX.NUDE", {}, true))
bridge.directDraftId = nil
local never = function() error("guard passed an unauthorized operation through") end
assert(not hook(stateClass, "SaveOutfit", 4)({}, "EXAMPLE.UNIFORM", {}, true, 1, never))
assert(not hook(stateClass, "CopyOutfit", 3)({}, "EXAMPLE.UNIFORM", "NORMAL", 1, never))
assert(not hook(stateClass, "DeleteOutfit", 1)({}, "EXAMPLE.UNIFORM", never))
local state = {
    GetOutfits = function()
        local outfits = {}
        for name in pairs(contents) do outfits[#outfits + 1] = { GetName = function() return name end } end
        return outfits
    end,
    DeleteOutfit = function(self, id)
        return hook(stateClass, "DeleteOutfit", 1)(self, id, function(name)
            contents[name] = nil
            return true
        end)
    end
}
assert(hook(stateClass, "DeleteAllOutfits", 0)(state, never))
assert(contents.NORMAL == nil and contents["EXAMPLE.UNIFORM"] and contents["TXEX.NUDE"])

bridge.aliases = { ["TXEX.NUDE"] = "TXEX.Nude" }
contents["TXEX.Nude"], contents["TXEX.NUDE"] = contents["TXEX.NUDE"], nil
reservations["TXEX.Nude"] = reservations["TXEX.NUDE"]
assert(presets.nudeAvailable() and presets.nudeParts() == contents["TXEX.Nude"])
assert(presets.seed() == 2 and contents["TXEX.NUDE"] == nil)
local created, _, managed = presets.manage("add", nil, "Towel")
assert(created and contents[managed][1] == "current" and reservations[managed].isManaged)
assert(not presets.manage("rename", "TXEX.Nude", "Locked"))
assert(presets.manage("rename", managed, "After shower") and reservations[managed].displayName == "After shower")
assert(presets.manage("visibility", managed, true) and reservations[managed].showInPhysicalWardrobes)
assert(not system:DeleteOutfit(managed) and presets.manage("delete", managed))
assert(not contents[managed] and not reservations[managed])

contents["Rain Outfit"] = { "ordinary outfit" }
assert(register(bridge, "WEATHER1", "RAIN", "Rain Outfit", "credential", {}) == 1)
assert(contents["WEATHER1.Rain Outfit"] and contents["Rain Outfit"][1] == "ordinary outfit")
assert(contents["WEATHER1.RAIN"] == nil and bridge.aliases["WEATHER1.RAIN"] == "WEATHER1.Rain Outfit")
assert(register(bridge, "WEATHER1", "RAIN", "Rain Outfit", "credential", {}) == 2)
assert(register(bridge, "WEATHER1", "SNOW", "Snow Outfit", "other", {}) == 6)
assert(register(bridge, "WEATHER1", "ANOTHER", "Rain Outfit", "credential", {}) == 5)
assert(register(bridge, "WEATHER1", "SNOW", "Snow.Outfit", "credential", {}) == 4)
assert(register(bridge, "WEATHER_MOD", "SNOW", "Snow Outfit", "credential", {}) == 4)
assert(update(bridge, "WEATHER1.RAIN", "credential", {}) == 3)
bridge.catalogDisconnected = true
assert(register(bridge, "WEATHER1", "SNOW", "Snow Outfit", "credential", {}) == 0)
assert(update(bridge, "WEATHER1.RAIN", "credential", {}) == 0)
assert(contents["WEATHER1.Snow Outfit"] == nil)
bridge.catalogDisconnected = false
bridge.unsupportedCatalog = true
assert(register(bridge, "WEATHER1", "SNOW", "Snow Outfit", "credential", {}) == 0)
assert(update(bridge, "WEATHER1.RAIN", "credential", {}) == 0)
bridge.unsupportedCatalog = false
bridge.uninstallPrepared = true
assert(presets.seed() == 0)
assert(update(bridge, "WEATHER1.RAIN", "credential", {}) == 0)
bridge.uninstallPrepared = false

print("TransmogEX preset tests passed")
