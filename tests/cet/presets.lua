package.path = "scripts/cet/?.lua;" .. package.path
IsDefined = function(value) return value ~= nil end
local probe = "TXEX.__WRITE_PROBE"
local pool = {}
local nameIdentity = { __eq = function(a, b) return a.identity == b.identity end }
CName = {
    new = function(value)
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
local deniedDelete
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
    GetOutfits = function()
        local names = {}
        for name in pairs(contents) do names[#names + 1] = name end
        return names
    end,
    DeleteOutfit = function(_, name)
        if name == deniedDelete or not contents[name] then return false end
        contents[name] = nil
        return true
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
local bridge = {
    IsReady = function() return true end,
    GetPresetInfo = function(_, name) return reservations[name] end,
    MatchesOwner = function(_, name, credential) return reservations[name].credential == credential end,
    RecordPreset = function(_, name, label, owner, credential)
        reservations[name] = {
            isReserved = true, displayName = label, ownerNamespace = owner, credential = credential
        }
    end,
    IsReplacementHandled = function(_, name) return reservations[name].handled end,
    MarkReplacementHandled = function(_, name) reservations[name].handled = true end,
    GetWardrobeList = function(_, object) return object.list end,
    CaptureActiveOutfit = function() return { active = false, parts = {} } end,
    IsWardrobeSearchFocused = function(_, screen) return screen.typing == true end,
    DecorateOutfitRow = function(_, row)
        if row.failDecoration then error("test decoration failure") end
        local info = reservations[row.label]
        row.icon = info ~= nil
        if info then
            row.label = info.displayName
            row.color = "MainColors.Yellow"
        end
    end,
    ShowWardrobeEditRows = function(_, list) return list:render() end
}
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
assert(presets.seed() == 1 and presets.seed() == 2)
assert(reservations["TXEX.NUDE"].displayName == "Nude")
assert(contents.NUDE == nil and contents["NUDE(P)"][1] == "keep")
contents["TXEX.NUDE"][1] = "saved accessory"
contents.NUDE = { "created later" }
assert(presets.seed() == 2 and contents.NUDE[1] == "created later")
assert(contents["TXEX.NUDE"][1] == "saved accessory")
assert(pool["TXEX.NUDE"] and not pool[probe])
assert(Game.NameToString(CName.new(probe)) == "")

local register = hook(bridgeClass, "Register", 5)
local update = hook(bridgeClass, "UpdateOwned", 3)
assert(register(bridge, "TXEX", "NUDE", "Other", "TransmogEX", {}) == 6)
assert(register(bridge, "example", "uniform", "Nude", "owner", {}) == 1)
assert(contents.NUDE == nil and contents["TXEX.NUDE"][1] == "saved accessory")
assert(register(bridge, "example", "exact", "Uniform", "owner", {}) == 1)
assert(contents.Uniform == nil and contents.UNIFORM)
contents.CORPO = {}
deniedDelete = "CORPO"
assert(register(bridge, "example", "retry", "Corpo", "owner", {}) == 1)
assert(contents.CORPO and not reservations["EXAMPLE.RETRY"].handled)
deniedDelete = nil
assert(register(bridge, "example", "retry", "Corpo", "owner", {}) == 2)
assert(contents.CORPO == nil and reservations["EXAMPLE.RETRY"].handled)
contents.MAID, contents.maid = {}, {}
assert(register(bridge, "example", "ambiguous", "Maid", "owner", {}) == 1)
assert(contents.MAID and contents.maid)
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

local wardrobeHooks = {}
presets.override = function(_, method, _, handler) wardrobeHooks[method] = handler end
ObserveAfter = function(_, method, handler) wardrobeHooks[method] = handler end
ObserveBefore = ObserveAfter
FromVariant = function(value) return value end
ToVariant = function() error("CET cannot box this controller handle") end
EnumInt = FromVariant
require("wardrobe").install()
local manager = {}
system.IsActive = function() return false end
local shown = {}
local hints = {
    AddButtonHint = function(_, name, title) shown[name] = title end,
    RemoveButtonHint = function(_, name) shown[name] = nil end
}
wardrobeHooks.Setup(manager, system, nil, nil)
wardrobeHooks.ShowButtonHints(manager, nil)
wardrobeHooks.Setup(manager, system, nil, hints)
wardrobeHooks.ShowButtonHints(manager, nil)
assert(shown.TXEX_EditOutfit == nil)
wardrobeHooks.OnUninitialize()

local row = {}
local function draw(name)
    row.label = name
    row.color = "MainColors.Red"
    wardrobeHooks.UpdateView(row)
end
draw("TXEX.NUDE")
assert(row.label == "Nude" and row.color == "MainColors.Yellow" and row.icon)
draw("EXAMPLE.RETRY")
assert(row.label == "Corpo" and row.color == "MainColors.Yellow" and row.icon)
draw("Regular")
assert(row.label == "Regular" and row.color == "MainColors.Red" and not row.icon)
row.failDecoration = true
draw("Regular")
assert(row.label == "Regular" and not row.icon)

local function event(name)
    return { IsAction = function(_, action) return action == name end, Consume = function(self) self.consumed = true end }
end
local restored = false
contents.REGULAR = {}
system.IsBlocked = function() return false end
system.IsActive = function() return false end
system.GetLastUsedOutfit = function() return "" end
system.LoadOutfit = function() return true end
system.Deactivate = function() restored = true end
manager.AccessOutfitSystem = function() return true end
manager.PopulateList = function() end
local function selectRegular()
    wardrobeHooks.OnOutfitListEntryClick(manager, { entry = { Name = "REGULAR" }, action = event("click") }, function() end)
end
local screen = { m_isCursorOverManager = false }
local edit = event("TXEX_EditOutfit")
NewObject = function(class)
    assert(class == "EquipmentEx.OutfitListEntryData")
    return {}
end
wardrobeHooks.Setup(manager, system, screen, hints)
selectRegular()
assert(shown.TXEX_EditOutfit == "Edit")
wardrobeHooks.ShowButtonHints(manager, nil)
assert(shown.TXEX_EditOutfit == "Edit")
shown.drop_item = "Delete Outfit"
wardrobeHooks.ShowButtonHints(manager, { Name = "TXEX.NUDE" })
assert(shown.drop_item == nil)
wardrobeHooks.OnGlobalRelease(screen, edit, function() end)
assert(not edit.consumed and not restored)
manager.list = { render = function() error("test refresh failure") end }
wardrobeHooks.Setup(manager, system, screen, hints)
selectRegular()
wardrobeHooks.OnGlobalRelease(screen, edit, function() end)
assert(restored and not edit.consumed)
manager.list.render = function() return true end
system.IsActive = function() return true end
system.GetLastUsedOutfit = function() return "REGULAR" end
system.IsEquipped = function(_, name) return name == "REGULAR" end
wardrobeHooks.Setup(manager, system, screen, hints)
assert(shown.TXEX_EditOutfit == "Edit")
screen.typing = true
wardrobeHooks.OnGlobalRelease(screen, edit, function() end)
assert(not edit.consumed)
screen.typing = false
assert(wardrobeHooks.OnGlobalRelease(screen, edit, function() end))
assert(edit.consumed and shown.TXEX_EditOutfit == nil)
wardrobeHooks.OnUninitialize()
assert(shown.TXEX_EditOutfit == nil)
print("TransmogEX preset tests passed")
