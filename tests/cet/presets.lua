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
    GetOutfitParts = function(_, name) return contents[name] end,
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
    ResolvePresetId = function(self, name) return self.aliases and self.aliases[name] or name end,
    HasMigratedPresetCatalog = function(self) return self.aliases ~= nil end,
    HasUnsupportedPresetCatalog = function(self) return self.unsupportedCatalog == true end,
    IsPresetUninstallPrepared = function(self) return self.uninstallPrepared == true end,
    UsesTypedPresetRows = function(self) return self.typedPresetRows == true end,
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
    MatchesOwner = function(_, name, credential) return reservations[name].credential == credential end,
    RecordPreset = function(_, name, label, owner, credential)
        reservations[name] = {
            isReserved = true, displayName = label, ownerNamespace = owner, credential = credential
        }
    end,
    IsReplacementHandled = function(_, name) return reservations[name].handled end,
    MarkReplacementHandled = function(_, name) reservations[name].handled = true end,
    CreateWardrobeEditControls = function(_, manager, screen)
        if manager.listMissing or not screen then return nil end
        local controls = {
            attached = true,
            IsReady = function(self) return self.attached and not manager.actionRowMissing end,
            SetState = function(self, hasSelection, editing, draft)
                assert(type(hasSelection) == "boolean" and type(editing) == "boolean")
                assert(editing == (draft ~= nil))
                if editing and manager.failDuringEdit then error("test action row failure") end
                if self.save and not editing and not screen.typing then screen:RequestSetFocus(nil) end
                self.hasSelection, self.draft = hasSelection, draft
                self.edit = hasSelection and not editing
                self.save = editing
            end,
            Owns = function(_, row) return row.manager == manager end,
            UsesStockDraftRow = function(self) return self.save and self.stockDraftRow == true end,
            IsStockDraftActionRow = function(self, row) return self:UsesStockDraftRow() and row.kind == 2 end,
            DrawRow = function(self, row)
                row.draft = self.draft
                if row.kind ~= 2 then return end
                manager.actionRowMissing = false
                if self.save and not self.stockDraftRow and not self.mounted then
                    self.mountAttempts = (self.mountAttempts or 0) + 1
                    self.stockDraftRow = manager.failMount == true
                    self.mounted = not self.stockDraftRow
                end
                row.splitVisible = self.save and self.mounted == true
                row.stockLabel = self.edit and "Edit Outfit" or "Save Outfit"
            end,
            ApplyRowState = function(self, row)
                row.locked = row.kind ~= 2
                row.checked = row.kind == 0 and row.id == self.draft
            end,
            TakeAction = function(self)
                local command = self.pendingAction or 0
                self.pendingAction = nil
                return command
            end,
            PrepareSplitRow = function() return false end,
            Detach = function(self)
                self.attached = false
                self.pendingAction = nil
                screen.preRelease = nil
            end
        }
        assert(not screen.preRelease, "duplicate wardrobe pre-release listener")
        screen.preRelease = function(key)
            if not key:IsAction("TXEX_EditOutfit") or manager.m_enabled == false or manager.popup
                or screen.typing or not (controls.save or controls.edit and controls:IsReady()) then return end
            controls.pendingAction = controls.pendingAction or (controls.save and 2 or 1)
            key:Consume()
        end
        manager.controls = controls
        return controls
    end,
    CaptureSelectedOutfit = function(_, system, id)
        if system.failCapture or not system:IsEquipped(id) then return nil end
        return { id = id, parts = contents[id] }
    end,
    IsWardrobeSearchFocused = function(_, screen) return screen.typing == true end,
    IsSameWardrobeScreen = function(_, left, right) return left == right end,
    IsWardrobeHostedBy = function(_, screen, host) return screen.host == host end,
    HasWardrobePopup = function(_, manager) return manager.popup == true end,
    GetWardrobeCloseLabel = function() return "Close" end,
    DecorateOutfitRow = function(self, row)
        if self.typedPresetRows then return end
        if row.failDecoration then error("test decoration failure") end
        local info = reservations[row.label]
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
presets.override = function(class, method, _, handler)
    wardrobeHooks[method == "OnBack" and class or method] = handler
end
ObserveAfter = function(_, method, handler) wardrobeHooks[method] = handler end
ObserveBefore = ObserveAfter
FromVariant = function(value) return value end
ToVariant = function() error("CET cannot box this controller handle") end
EnumInt = FromVariant
local wardrobe = require("wardrobe")
wardrobe.install()
assert(not wardrobeHooks.OnGlobalRelease, "shortcut must use only the pre-release listener")
local manager = { RefreshList = function() end }
system.IsActive = function() return false end
local shown = {}
local hints = {
    AddButtonHint = function(_, name, title) shown[name] = title end,
    RemoveButtonHint = function(_, name) shown[name] = nil end
}
wardrobeHooks.Setup(manager, system, nil, nil)
wardrobeHooks.ShowButtonHints(manager, nil, function() end)
wardrobeHooks.Setup(manager, system, nil, hints)
wardrobeHooks.ShowButtonHints(manager, nil, function() end)
assert(shown.TXEX_EditOutfit == nil)
wardrobeHooks.OnUninitialize()

local row = {}
local function draw(name)
    row.label = name
    row.color = "MainColors.Red"
    wardrobeHooks.OnDataChanged(row)
end
draw("TXEX.NUDE")
assert(row.label == "Nude" and row.color == "MainColors.Yellow")
draw("EXAMPLE.RETRY")
assert(row.label == "Corpo" and row.color == "MainColors.Yellow")
draw("Regular")
assert(row.label == "Regular" and row.color == "MainColors.Red")
row.failDecoration = true
draw("Regular")
assert(row.label == "Regular" and row.color == "MainColors.Red")

local function event(name)
    return { IsAction = function(_, action) return action == name end, Consume = function(self) self.consumed = true end }
end
local active, lastUsed, look = false, "", {}
local loads, saves, restores = 0, 0, 0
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
    saves = saves + 1
    return hook(outfitClass, "SaveOutfit", 2)(self, name, overwrite, function(id, canOverwrite)
        if contents[id] and not canOverwrite then return false end
        contents[id] = look
        return true
    end)
end
bridge.RestoreActiveOutfit = function(_, system, snapshot)
    if system:IsBlocked() then return false end
    if not active or look ~= snapshot.parts then
        restores = restores + 1
        active, lastUsed, look = true, snapshot.id, snapshot.parts
    end
    return true
end
manager.AccessOutfitSystem = function() return true end
local host = {}
local screen = { host = host, RequestSetFocus = function(self, focus)
    self.focus = focus
    self.typing = focus == "search"
end }
local function clickRow(kind, id, wrapped, input)
    wardrobeHooks.OnOutfitListEntryClick(manager, { entry = { Name = id, Action = kind },
        action = event(input or "click") }, wrapped or function()
            if kind == 0 then
                system:LoadOutfit(id)
            elseif kind == 1 then
                active, lastUsed = false, ""
            end
        end)
end
local function clickControl(command)
    screen:RequestSetFocus(command == 3 and "close button" or "save button")
    manager.controls.pendingAction = command
    wardrobe.update()
end
local function assertNoScratch()
    for id in pairs(contents) do assert(not id:find("^TXEX%.__EDIT_CAPTURE_")) end
end
local function shortcut()
    local key = event("TXEX_EditOutfit")
    if screen.preRelease then screen.preRelease(key) end
    return key.consumed == true
end

local popupOpened = 0
local function openPopup() popupOpened = popupOpened + 1 end
manager.listMissing = true
wardrobeHooks.Setup(manager, system, screen, hints)
clickRow(0, "REGULAR")
assert(not shortcut())
clickRow(2, "", openPopup)
assert(popupOpened == 1)

manager.listMissing = false
manager.actionRowMissing = true
wardrobeHooks.Setup(manager, system, screen, hints)
clickRow(2, "", openPopup)
assert(popupOpened == 2 and not shortcut())
wardrobeHooks.OnDataChanged({ manager = {}, kind = 2 })
assert(not shortcut())
wardrobeHooks.OnRefresh({ manager = manager, kind = 2 })
assert(shown.TXEX_EditOutfit == "Edit" and manager.controls.edit and not manager.controls.save)
wardrobeHooks.ShowButtonHints(manager, { Name = "TXEX.NUDE", Action = 0 }, function()
    shown.drop_item = "Delete Outfit"
end)
assert(shown.drop_item == nil and manager.controls.edit and not manager.controls.save)
wardrobeHooks.ShowButtonHints(manager, { Name = "EXAMPLE.UNIFORM", Action = 0 }, function()
    shown.click = "Equip"
end)
assert(shown.click == "Equip" and manager.controls.edit and not manager.controls.save)
wardrobeHooks.ShowButtonHints(manager, { Name = "", Action = 2 }, function() shown.click = nil end)
assert(shown.click == "Edit Outfit")

local beforeCapture = loads
system.failCapture = true
clickRow(2, "", never)
wardrobe.update()
assert(loads == beforeCapture and manager.controls.edit)
assertNoScratch()
system.failCapture = false
manager.failDuringEdit = true
clickRow(2, "", never)
wardrobe.update()
assert(loads == beforeCapture and look[1] == "saved regular" and manager.controls.edit)
assertNoScratch()
manager.failDuringEdit = false

clickRow(2, "", never)
assert(not manager.controls.save)
wardrobe.update()
assert(manager.controls.save and shown.TXEX_EditOutfit == "Save" and shown.back == "Cancel Editing")
assert(shown.click == nil and shown.drop_item == nil)
wardrobeHooks.ShowButtonHints(manager, { Name = "TXEX.NUDE", Action = 0 }, never)
for _, method in ipairs({ "OnHoverOver", "OnHoverOut", "OnRelease" }) do
    wardrobeHooks[method]({ manager = manager }, event("click"), never)
end
local recycled = { manager = manager, id = "REGULAR", kind = 0 }
look, lastUsed = { "discarded draft" }, ""
wardrobeHooks.OnOutfitPartUpdated(manager)
wardrobeHooks.OnDataChanged(recycled)
assert(recycled.locked and recycled.checked and recycled.draft == "REGULAR")
for _, candidate in ipairs({ { 0, "TXEX.NUDE" }, { 1, "" }, { 2, "" } }) do
    recycled.kind, recycled.id = candidate[1], candidate[2]
    wardrobeHooks.OnRefresh(recycled)
    assert(not recycled.checked and recycled.locked == (candidate[1] ~= 2))
    clickRow(candidate[1], candidate[2], never)
    clickRow(candidate[1], candidate[2], never, "drop_item")
end
wardrobeHooks.ShowItemButtonHints(screen, nil, function() end)
assert(shown.TXEX_EditOutfit == "Save" and shown.back == "Cancel Editing")

local back = wardrobeHooks.gameuiInventoryGameController
local function ordinaryBack() return "stock" end
assert(back({}, nil, ordinaryBack) == "stock")
manager.popup = true
assert(back(host, nil, ordinaryBack) == "stock" and not shortcut())
manager.popup = false
screen.typing = true
assert(not shortcut())
assert(back(host, nil, never) and not screen.typing)
wardrobe.update()
assert(manager.controls.save)
system.blocked = true
assert(back(host, nil, never))
wardrobe.update()
assert(manager.controls.save and look[1] == "discarded draft")
system.blocked = false
assert(back(host, nil, never))
wardrobe.update()
assert(look[1] == "saved regular" and contents.REGULAR[1] == "saved regular")
assert(manager.controls.edit and shown.TXEX_EditOutfit == "Edit" and shown.back == "Close")
assert(back(host, nil, ordinaryBack) == "stock")

assert(shortcut())
wardrobe.update()
look = { "new regular" }
clickControl(2)
assert(contents.REGULAR[1] == "new regular" and manager.controls.edit and screen.focus == nil)
lastUsed = ""
wardrobeHooks.OnOutfitPartUpdated(manager)
assert(not manager.controls.edit and not manager.controls.save and shown.TXEX_EditOutfit == nil)
clickRow(2, "", openPopup)
assert(popupOpened == 3)
clickRow(0, "REGULAR")
clickRow(1, "")
assert(not manager.controls.edit and shown.TXEX_EditOutfit == nil)

system:LoadOutfit("TXEX.NUDE")
wardrobeHooks.Setup(manager, system, screen, hints)
assert(shortcut())
wardrobe.update()
look = { "reserved update" }
system.blocked = true
assert(shortcut())
wardrobe.update()
assert(shown.TXEX_EditOutfit == "Save" and contents["TXEX.NUDE"][1] == "saved accessory")
system.blocked = false
assert(shortcut())
wardrobe.update()
assert(contents["TXEX.NUDE"][1] == "reserved update" and manager.controls.edit)

clickRow(0, "TXEX.NUDE")
assert(shortcut())
wardrobe.update()
look = { "cancelled with Close" }
clickControl(3)
assert(look[1] == "reserved update" and contents["TXEX.NUDE"][1] == "reserved update")
assert(manager.controls.edit and shown.TXEX_EditOutfit == "Edit" and screen.focus == nil)
local loadsBeforeReopen = loads
assert(shortcut())
wardrobe.update()
assert(loads == loadsBeforeReopen and manager.controls.draft == "TXEX.NUDE")
assert(shown.TXEX_EditOutfit == "Save")
look = { "cancelled with apartment Back" }
assert(wardrobeHooks.WardrobeUIGameController(host, nil, never))
wardrobe.update()
assert(look[1] == "reserved update" and manager.controls.edit)

local loadsBeforeRepeat, savesBeforeRepeat, restoresBeforeRepeat = loads, saves, restores
assert(shortcut())
wardrobe.update()
assert(manager.controls.draft == "TXEX.NUDE")
assert(back(host, nil, never))
wardrobe.update()
assert(manager.controls.edit and shown.TXEX_EditOutfit == "Edit")
assert(shortcut())
wardrobe.update()
assert(manager.controls.draft == "TXEX.NUDE" and shown.TXEX_EditOutfit == "Save")
assert(loads == loadsBeforeRepeat and saves == savesBeforeRepeat and restores == restoresBeforeRepeat)
assert(back(host, nil, never))
wardrobe.update()

assert(shortcut())
wardrobe.update()
look = { "unsaved on exit" }
manager.controls.pendingAction = 2
wardrobeHooks.OnUninitialize({})
assert(manager.controls.attached)
wardrobeHooks.OnUninitialize(screen)
wardrobe.update()
assert(look[1] == "reserved update" and shown.TXEX_EditOutfit == nil and not manager.controls.attached)
assert(shown.back == "Close" and contents["TXEX.NUDE"][1] == "reserved update")
assert(not screen.preRelease and not shortcut())
assertNoScratch()

wardrobeHooks.Setup(manager, system, screen, hints)
clickRow(0, "REGULAR")
local actionRow = { manager = manager, kind = 2 }
wardrobeHooks.OnRefresh(actionRow)
assert(actionRow.stockLabel == "Edit Outfit" and not actionRow.splitVisible)
manager.failMount = true
assert(shortcut())
wardrobe.update()
wardrobeHooks.OnRefresh(actionRow)
assert(manager.controls:UsesStockDraftRow() and manager.controls.mountAttempts == 1)
assert(actionRow.stockLabel == "Save Outfit" and not actionRow.splitVisible)
local forwarded = 0
for _, method in ipairs({ "OnHoverOver", "OnHoverOut", "OnRelease" }) do
    wardrobeHooks[method](actionRow, event("click"), function() forwarded = forwarded + 1 end)
    wardrobeHooks[method]({ manager = manager, kind = 0 }, event("click"), never)
end
assert(forwarded == 3)
wardrobeHooks.ShowButtonHints(manager, { Name = "", Action = 2 }, function() end)
assert(shown.click == "Save Outfit" and shown.back == "Cancel Editing")
look = { "saved from stock row" }
local savesBeforeStockClick = saves
manager.popup = true
clickRow(2, "", never)
wardrobe.update()
assert(saves == savesBeforeStockClick and manager.controls:UsesStockDraftRow())
manager.popup = false
clickRow(0, "TXEX.NUDE", never)
clickRow(2, "", never, "drop_item")
clickRow(2, "", never)
assert(saves == savesBeforeStockClick)
wardrobe.update()
assert(saves == savesBeforeStockClick + 1 and contents.REGULAR[1] == "saved from stock row")
assert(shown.TXEX_EditOutfit == "Edit" and shown.click == nil)

manager.failMount = false
assert(shortcut())
wardrobe.update()
wardrobeHooks.OnRefresh(actionRow)
assert(manager.controls:UsesStockDraftRow() and manager.controls.mountAttempts == 1 and not actionRow.splitVisible)
look = { "discarded in stock layout" }
assert(back(host, nil, never))
wardrobe.update()
assert(look[1] == "saved from stock row" and shown.TXEX_EditOutfit == "Edit")
assert(shortcut())
wardrobe.update()
look = { "saved from stock shortcut" }
assert(shortcut())
wardrobe.update()
assert(contents.REGULAR[1] == "saved from stock shortcut")
clickRow(1, "")
wardrobeHooks.OnRefresh(actionRow)
assert(actionRow.stockLabel == "Save Outfit" and not actionRow.splitVisible)
clickRow(2, "", openPopup)
assert(popupOpened == 4)

wardrobeHooks.OnUninitialize(screen)
wardrobeHooks.Setup(manager, system, screen, hints)
clickRow(0, "REGULAR")
assert(shortcut())
wardrobe.update()
wardrobeHooks.OnRefresh(actionRow)
assert(not manager.controls:UsesStockDraftRow() and actionRow.splitVisible)
assert(manager.controls.mountAttempts == 1)
wardrobeHooks.OnUninitialize(screen)

bridge.typedPresetRows = true
manager.TXEX_BindPresetControls = function(self, controls) self.typedControls = controls end
wardrobeHooks.Setup(manager, system, screen, hints)
clickRow(0, "REGULAR")
local typedRow = {
    manager = manager,
    TXEX_DrawPresetControls = function(self, controls)
        assert(controls == manager.typedControls)
        self.typedDrawn = true
    end
}
wardrobeHooks.OnRefresh(typedRow)
assert(typedRow.typedDrawn)
clickRow(2, "", function()
    assert(manager.typedControls == manager.controls)
    manager.typedControls.pendingAction = 1
end)
wardrobe.update()
assert(manager.controls.save)
wardrobeHooks.OnUninitialize(screen)
bridge.typedPresetRows = false

bridge.aliases = { ["TXEX.NUDE"] = "TXEX.Nude" }
contents["TXEX.Nude"], contents["TXEX.NUDE"] = contents["TXEX.NUDE"], nil
reservations["TXEX.Nude"] = reservations["TXEX.NUDE"]
assert(presets.nudeAvailable() and presets.nudeParts() == contents["TXEX.Nude"])
assert(presets.seed() == 2 and contents["TXEX.NUDE"] == nil)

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
bridge.unsupportedCatalog = true
assert(register(bridge, "WEATHER1", "SNOW", "Snow Outfit", "credential", {}) == 0)
assert(update(bridge, "WEATHER1.RAIN", "credential", {}) == 0)
bridge.unsupportedCatalog = false
bridge.uninstallPrepared = true
assert(presets.seed() == 0)
assert(update(bridge, "WEATHER1.RAIN", "credential", {}) == 0)
bridge.uninstallPrepared = false

local popup = {
    m_outfitSystem = system,
    m_input = { GetText = function() return "My.Outfit" end },
    m_warning = {
        SetText = function(self, value) self.text = value end,
        SetOpacity = function(self, value) self.opacity = value end
    },
    UpdateOverwriteWarning = function(self) wardrobeHooks.UpdateOverwriteWarning(self, function() end) end
}
wardrobeHooks.OnConfirm(popup, never)
assert(popup.m_warning.opacity == 1.0 and popup.m_warning.text == "Outfit names cannot contain a period.")
print("TransmogEX preset tests passed")
