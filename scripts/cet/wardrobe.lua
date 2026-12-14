local presets = require("presets")
local M = {}
local managerClass = "EquipmentEx.OutfitManagerController"
local screenClass = "EquipmentEx.WardrobeScreenController"
local popupClass = "EquipmentEx.OutfitSavePopup"
local rowClass = "EquipmentEx.OutfitListEntryController"
local saveID, cancelID = "TXEX.UI_SAVE", "TXEX.UI_CANCEL"
local selected, draft, pendingRestore, view
local editAction = "TXEX_EditOutfit"
local reported = {}

local function action(name)
    return CName.new(name)
end

local function reportOnce(operation, failure)
    if not reported[operation] then
        reported[operation] = true
        print("[TransmogEX] " .. operation .. ": " .. tostring(failure))
    end
end

local function isCurrent(manager)
    if not view then return false end
    if view.manager == manager then return true end
    local bridge = presets.bridge()
    return IsDefined(bridge) and bridge:IsSameWardrobeController(view.manager, manager)
end

local function syncEditHint()
    if not view or not IsDefined(view.hints) then return end
    view.hints:RemoveButtonHint(action(editAction))
    if selected and not draft and IsDefined(view.system) and view.system:HasOutfit(selected) then
        view.hints:AddButtonHint(action(editAction), "Edit")
    end
end

local function restore(system, snapshot)
    if system:IsBlocked() then return false end
    if not snapshot.active then
        system:Deactivate()
        return true
    end
    system:UnequipAll()
    for _, part in ipairs(snapshot.parts) do
        system:EquipItem(part.item, part.slot)
    end
    system:SetLastUsedOutfit(snapshot.lastUsed)
    system:TriggerActivationEvent(snapshot.lastUsed)
    return true
end

local function clearDraft()
    draft = nil
    presets.setEdit()
end

local function cancel(refresh)
    if not draft then return true end
    local manager = draft.manager
    if IsDefined(draft.system) and restore(draft.system, draft.snapshot) then
        clearDraft()
        if refresh and IsDefined(manager) then manager:PopulateList() end
        return true
    end
    return false
end

local function populateDraft()
    return presets.bridge():ShowWardrobeEditRows(view.list, draft.save, draft.cancel)
end

local function populateOrRevert()
    local ok, failure = pcall(populateDraft)
    if ok and failure then return true end
    print("[TransmogEX] Could not show outfit edit controls: " .. tostring(failure))
    local manager = draft.manager
    if not cancel(false) then
        pendingRestore = { system = draft.system, snapshot = draft.snapshot }
        clearDraft()
    end
    manager:PopulateList()
    return false
end

local function enter(manager)
    if not isCurrent(manager) then return false end
    local system = view.system
    if not IsDefined(system) or not selected or draft or pendingRestore
        or manager.m_enabled == false or not system:HasOutfit(selected)
        or not manager:AccessOutfitSystem() then return false end
    if not IsDefined(view.list) then
        print("[TransmogEX] Outfit list controls are unavailable for editing")
        return false
    end
    local save = NewObject("EquipmentEx.OutfitListEntryData")
    local cancelRow = NewObject("EquipmentEx.OutfitListEntryData")
    if not IsDefined(save) or not IsDefined(cancelRow) then return false end
    local ok, snapshot = pcall(function() return presets.bridge():CaptureActiveOutfit(system) end)
    if not ok then
        reportOnce("Could not capture pre-edit outfit", snapshot)
        return false
    end
    if not IsDefined(snapshot) or not system:LoadOutfit(selected) then return false end
    draft = { manager = manager, system = system, id = selected, snapshot = snapshot, save = save, cancel = cancelRow }
    presets.setEdit(selected)
    if not populateOrRevert() then return false end
    syncEditHint()
    return true
end

function M.update()
    if pendingRestore and (not IsDefined(pendingRestore.system)
        or restore(pendingRestore.system, pendingRestore.snapshot)) then
        pendingRestore = nil
    end
end

local function close()
    if not cancel(false) then
        pendingRestore = { system = draft.system, snapshot = draft.snapshot }
        clearDraft()
    end
    selected = nil
    syncEditHint()
    view = nil
end

function M.reset()
    close()
    M.update()
    pendingRestore = nil
end

function M.install()
    ObserveAfter(managerClass, "Setup", function(self, system, screen, hints)
        close()
        local ok, list = pcall(function() return presets.bridge():GetWardrobeList(self) end)
        if not ok then reportOnce("Could not resolve wardrobe list", list) end
        view = {
            manager = self,
            system = IsDefined(system) and system or (self.m_outfitSystem or presets.liveSystem()),
            hints = IsDefined(hints) and hints or self.m_buttonHints,
            list = ok and list or nil
        }
        if IsDefined(view.system) and view.system:IsActive() then
            local equipped = view.system:GetLastUsedOutfit()
            if view.system:HasOutfit(equipped) and view.system:IsEquipped(equipped) then selected = equipped end
        end
        syncEditHint()
    end)

    ObserveAfter(rowClass, "UpdateView", function(self)
        local ok, failure = pcall(function()
            local bridge = presets.bridge()
            if IsDefined(bridge) then bridge:DecorateOutfitRow(self) end
        end)
        if not ok then reportOnce("Could not style wardrobe row", failure) end
    end)

    presets.override(managerClass, "PopulateList", 0, function(self, wrapped)
        wrapped()
        if draft and isCurrent(self) then populateOrRevert() end
    end)

    ObserveAfter(managerClass, "ShowButtonHints", function(self, entry)
        if not isCurrent(self) or not IsDefined(view.hints) then return end
        if IsDefined(entry) then
            local info = presets.info(entry.Name)
            if info and info.isReserved then view.hints:RemoveButtonHint(action("drop_item")) end
        end
        syncEditHint()
    end)

    presets.override(managerClass, "OnOutfitListEntryClick", 1, function(self, evt, wrapped)
        if not isCurrent(self) or not IsDefined(view.system) or self.m_enabled == false then return wrapped(evt) end
        local system = view.system
        local id = evt.entry.Name
        local click = evt.action:IsAction(action("click"))
        if draft then
            if click and id == action(saveID)
                and presets.saveEdit(system, draft.id) then
                system:SetLastUsedOutfit(draft.id)
                clearDraft()
                self:PopulateList()
                syncEditHint()
            elseif click and id == action(cancelID) then
                cancel(true)
                syncEditHint()
            end
            return
        end
        if click then
            if system:HasOutfit(id) and not system:IsBlocked() then
                selected = id
            elseif tonumber(EnumInt(evt.entry.Action)) == 1 then
                selected = nil
            end
        end
        local info = presets.info(id)
        if evt.action:IsAction(action("drop_item")) and info and info.isReserved then return end
        local result = wrapped(evt)
        if click then syncEditHint() end
        return result
    end)

    presets.override(screenClass, "OnGlobalRelease", 1, function(self, event, wrapped)
        local manager = view and view.manager
        if event:IsAction(action(editAction)) and IsDefined(manager)
            and not IsDefined(manager.m_popupToken)
            and not presets.bridge():IsWardrobeSearchFocused(self) and enter(manager) then
            event:Consume()
            return true
        end
        return wrapped(event)
    end)
    presets.override(screenClass, "OnInventoryItemClick", 1, function(self, event, wrapped)
        if not draft or not event.actionName:IsAction(action("drop_item")) then return wrapped(event) end
    end)
    presets.override(screenClass, "OnInventoryItemHold", 1, function(self, event, wrapped)
        if not draft or not event.actionName:IsAction(action("upgrade_perk")) then return wrapped(event) end
    end)
    presets.override(screenClass, "ShowItemButtonHints", 1, function(self, item, wrapped)
        wrapped(item)
        if draft and view and IsDefined(view.hints) then
            view.hints:RemoveButtonHint(action("drop_item"))
            view.hints:RemoveButtonHint(action("upgrade_perk"))
        end
    end)
    ObserveBefore(screenClass, "OnUninitialize", close)

    presets.override(popupClass, "UpdateOverwriteWarning", 0, function(self, wrapped)
        wrapped()
        self.m_warning:SetText("This outfit already exists. Select it and use Edit.")
    end)
    presets.override(popupClass, "OnConfirm", 0, function(self, wrapped)
        local id = presets.intern(self.m_input:GetText())
        if self.m_outfitSystem:HasOutfit(id) then
            self:UpdateOverwriteWarning()
            return
        end
        return wrapped()
    end)
end

return M
