package.path = "scripts/cet/?.lua;" .. package.path
IsDefined = function(value) return value ~= nil end
CName = { new = function(value) return value end }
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

local contents = { NORMAL = {} }
local reservations = {}
local bridgeClass = "TransmogEX.Wardrobe.WardrobeSystem"
local outfitClass = "EquipmentEx.OutfitSystem"
local stateClass = "EquipmentEx.OutfitState"
NewObject = function(class)
    assert(class == stateClass)
    local state = {}
    function state:SaveOutfit(...)
        local args = { ... }
        local arity = #args
        args[#args + 1] = function() return true end
        return hook(stateClass, "SaveOutfit", arity)(self, table.unpack(args))
    end
    return state
end
local system = {
    HasOutfit = function(_, name) return contents[name] ~= nil end,
    AddOutfit = function(self, id, parts, overwrite)
        return hook(outfitClass, "AddOutfit", 3)(self, id, parts, overwrite, function(name, items, canOverwrite)
            if contents[name] and not canOverwrite then return false end
            contents[name] = items
            return true
        end)
    end,
    TriggerOutfitListEvent = function() end
}
local bridge = {
    IsReady = function() return true end,
    GetPresetInfo = function(_, name) return reservations[name] end,
    MatchesOwner = function(_, name, credential) return reservations[name].credential == credential end,
    RecordPreset = function(_, name, label, owner, credential)
        reservations[name] = {
            isReserved = true, displayName = label, ownerNamespace = owner, credential = credential
        }
    end
}
local systems = { [outfitClass] = system, [bridgeClass] = bridge }
Game = {
    NameToString = function(value) return value end,
    GetScriptableSystemsContainer = function()
        return { Get = function(_, class) return systems[class] end }
    end
}

local presets = require("presets")
assert(presets.installGuards())
presets.enable()
assert(presets.seed() == 1 and presets.seed() == 2)
assert(reservations["TXEX.NUDE"].displayName == "Nude")

local register = hook(bridgeClass, "Register", 5)
local update = hook(bridgeClass, "UpdateOwned", 3)
assert(register(bridge, "TXEX", "NUDE", "Other", "TransmogEX", {}) == 6)
assert(register(bridge, "example", "uniform", "Nude", "owner", {}) == 1)
assert(register(bridge, "example", "uniform", "Changed", "owner", {}) == 2)
assert(reservations["EXAMPLE.UNIFORM"].displayName == "Nude")
assert(register(bridge, "example", "uniform", "Changed", "other", {}) == 6)
assert(update(bridge, "EXAMPLE.UNIFORM", "other", {}) == 6)
assert(update(bridge, "EXAMPLE.UNIFORM", "owner", {}) == 3)
assert(not system:AddOutfit("EXAMPLE.UNIFORM", {}, true))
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
print("TransmogEX preset tests passed")
