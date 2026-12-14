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
    CreateWardrobeEditControls = function(_, manager)
        if manager.headerMissing then return nil end
        local controls = {
            attached = true,
            IsAttached = function(self) return self.attached end,
            SetState = function(self, selected, editing)
                if editing and manager.failDuringEdit then error("test header failure") end
                self.edit = selected and not editing
                self.save = editing
                self.cancel = editing
                return self.attached
            end,
            TakeAction = function(self)
                local command = self.pendingAction
                self.pendingAction = nil
                return command
            end,
            Detach = function(self)
                self.attached = false
                self.pendingAction = nil
            end
        }
        manager.controls = controls
        return controls
    end,
    CaptureActiveOutfit = function(_, system, id)
        if not system:IsActive() then return { active = false } end
        assert(not system:HasOutfit(id))
        system:SaveOutfit(id, false)
        if system.failCapture then return nil end
        local parts = contents[id]
        assert(system:DeleteOutfit(id))
        return { active = true, lastUsed = system:GetLastUsedOutfit(), parts = parts }
    end,
    IsWardrobeSearchFocused = function(_, screen) return screen.typing == true end,
    DecorateOutfitRow = function(_, row)
        if row.failDecoration then error("test decoration failure") end
        local info = reservations[row.label]
        row.icon = info ~= nil
        if info then
            row.label = info.displayName
            row.color = "MainColors.Yellow"
        end
    end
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
local wardrobe = require("wardrobe")
wardrobe.install()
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
local active, lastUsed, look, loads = false, "", {}, 0
contents.REGULAR = { "saved regular" }
system.IsBlocked = function(self) return self.blocked == true end
system.IsActive = function() return active end
system.GetLastUsedOutfit = function() return lastUsed end
system.IsEquipped = function(_, name) return active and lastUsed == name end
system.LoadOutfit = function(_, name)
    loads = loads + 1
    active, lastUsed, look = true, name, contents[name]
    return true
end
system.SaveOutfit = function(self, name, overwrite)
    return hook(outfitClass, "SaveOutfit", 2)(self, name, overwrite, function(id, canOverwrite)
        if contents[id] and not canOverwrite then return false end
        contents[id] = look
        return true
    end)
end
bridge.RestoreActiveOutfit = function(_, system, snapshot)
    if system:IsBlocked() then return false end
    active, lastUsed, look = snapshot.active, snapshot.lastUsed or "", snapshot.parts or {}
    return true
end
manager.AccessOutfitSystem = function() return true end
manager.PopulateList = function() end
local function selectOutfit(id, wrapped)
    wardrobeHooks.OnOutfitListEntryClick(manager, { entry = { Name = id }, action = event("click") }, wrapped or function() end)
end
local function clickControl(command)
    manager.controls.pendingAction = "TXEX_" .. command
    wardrobe.update()
end
local function assertNoScratch()
    for id in pairs(contents) do assert(not id:find("^TXEX%.__EDIT_CAPTURE_")) end
end
local screen = { m_isCursorOverManager = false }
local edit = event("TXEX_EditOutfit")
manager.headerMissing = true
wardrobeHooks.Setup(manager, system, screen, hints)
selectOutfit("REGULAR")
wardrobeHooks.OnGlobalRelease(screen, edit, function() end)
assert(not edit.consumed and loads == 0)
manager.headerMissing = false
wardrobeHooks.Setup(manager, system, screen, hints)
selectOutfit("REGULAR")
assert(shown.TXEX_EditOutfit == "Edit" and manager.controls.edit)
wardrobeHooks.ShowButtonHints(manager, nil)
assert(shown.TXEX_EditOutfit == "Edit")
shown.drop_item = "Delete Outfit"
wardrobeHooks.ShowButtonHints(manager, { Name = "TXEX.NUDE" })
assert(shown.drop_item == nil)
active, lastUsed, look = true, "", { "unnamed accessory" }
system.failCapture = true
clickControl("Edit")
assert(loads == 0 and look[1] == "unnamed accessory")
assertNoScratch()
system.failCapture = false
manager.failDuringEdit = true
clickControl("Edit")
assert(loads == 1 and look[1] == "unnamed accessory" and manager.controls.edit)
assertNoScratch()
manager.failDuringEdit = false
manager.controls.pendingAction = "TXEX_Edit"
assert(loads == 1 and not manager.controls.save)
wardrobe.update()
assert(manager.controls.save and manager.controls.cancel and shown.TXEX_EditOutfit == "Save")
wardrobeHooks.ShowButtonHints(manager, nil)
wardrobeHooks.ShowItemButtonHints(screen, nil, function() end)
assert(shown.TXEX_EditOutfit == "Save")
selectOutfit("TXEX.NUDE", never)
look = { "discarded draft" }
clickControl("Cancel")
assert(look[1] == "unnamed accessory" and lastUsed == "" and contents.REGULAR[1] == "saved regular")
assert(manager.controls.edit and not manager.controls.save and shown.TXEX_EditOutfit == "Edit")
clickControl("Edit")
look = { "new regular" }
clickControl("Save")
assert(contents.REGULAR[1] == "new regular" and manager.controls.edit and shown.TXEX_EditOutfit == "Edit")
system:LoadOutfit("TXEX.NUDE")
wardrobeHooks.Setup(manager, system, screen, hints)
assert(shown.TXEX_EditOutfit == "Edit")
screen.typing = true
wardrobeHooks.OnGlobalRelease(screen, edit, function() end)
assert(not edit.consumed)
screen.typing = false
assert(wardrobeHooks.OnGlobalRelease(screen, edit, function() end))
assert(edit.consumed and shown.TXEX_EditOutfit == "Save" and manager.controls.cancel)
look = { "reserved update" }
local save = event("TXEX_EditOutfit")
system.blocked = true
wardrobeHooks.OnGlobalRelease(screen, save, function() end)
assert(not save.consumed and shown.TXEX_EditOutfit == "Save")
assert(contents["TXEX.NUDE"][1] == "saved accessory")
system.blocked = false
assert(wardrobeHooks.OnGlobalRelease(screen, save, function() end))
assert(save.consumed and contents["TXEX.NUDE"][1] == "reserved update")
assert(manager.controls.edit and not manager.controls.save and shown.TXEX_EditOutfit == "Edit")
clickControl("Edit")
look = { "unsaved on exit" }
manager.controls.pendingAction = "TXEX_Save"
wardrobeHooks.OnUninitialize()
wardrobe.update()
assert(look[1] == "reserved update" and shown.TXEX_EditOutfit == nil and not manager.controls.attached)
assert(contents["TXEX.NUDE"][1] == "reserved update")
assertNoScratch()
print("TransmogEX preset tests passed")
