local presets = require("presets")
local M = {}
local managerClass = "EquipmentEx.OutfitManagerController"
local screenClass = "EquipmentEx.WardrobeScreenController"
local popupClass = "EquipmentEx.OutfitSavePopup"
local rowClass = "EquipmentEx.OutfitListEntryController"
local selected, draft, pendingRestore, view
local pendingCapture
local nextCapture = 0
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

local function syncEditControls()
    if not view then return false end
    local hasSelection = selected ~= nil and IsDefined(view.system) and view.system:HasOutfit(selected)
    local controlsReady = false
    if IsDefined(view.controls) then
        local ok, ready = pcall(function() return view.controls:SetState(hasSelection, draft ~= nil) end)
        if not ok then reportOnce("Could not update wardrobe edit controls", ready) end
        controlsReady = ok and ready == true
    end
    if IsDefined(view.hints) then
        if controlsReady and (draft or hasSelection) then
            view.hints:AddButtonHint(action(editAction), draft and "Save" or "Edit")
        else
            view.hints:RemoveButtonHint(action(editAction))
        end
    end
    return controlsReady
end

local function restore(system, snapshot)
    local ok, restored = pcall(function() return presets.bridge():RestoreActiveOutfit(system, snapshot) end)
    if not ok then reportOnce("Could not restore pre-edit outfit", restored) end
    return ok and restored == true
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

local function cleanCapture()
    if not pendingCapture then return end
    local system, id = pendingCapture.system, pendingCapture.id
    if not IsDefined(system) or not system:HasOutfit(id) or system:DeleteOutfit(id) then
        pendingCapture = nil
    end
end

local function capture(system)
    cleanCapture()
    if pendingCapture then return nil end
    local id
    repeat
        nextCapture = nextCapture + 1
        id = presets.intern("TXEX.__EDIT_CAPTURE_" .. nextCapture)
    until not system:HasOutfit(id)
    pendingCapture = { system = system, id = id }
    local ok, snapshot = pcall(function() return presets.bridge():CaptureActiveOutfit(system, id) end)
    cleanCapture()
    if not ok or not IsDefined(snapshot) or pendingCapture then
        reportOnce("Could not capture pre-edit outfit", snapshot)
        return nil
    end
    return snapshot
end

local function enter(manager)
    if not isCurrent(manager) then return false end
    local system = view.system
    if not IsDefined(system) or not selected or draft or pendingRestore
        or manager.m_enabled == false or not system:HasOutfit(selected)
        or not manager:AccessOutfitSystem() then return false end
    if not IsDefined(view.controls) or not view.controls:IsAttached() then
        reportOnce("Wardrobe edit controls", "header is unavailable")
        return false
    end
    local snapshot = capture(system)
    if not IsDefined(snapshot) then return false end
    draft = { manager = manager, system = system, id = selected, snapshot = snapshot }
    presets.setEdit(selected)
    local ok, ready = pcall(function()
        if not system:LoadOutfit(selected) then return false end
        return syncEditControls()
    end)
    if not ok or not ready then
        reportOnce("Could not begin outfit edit", ready)
        if not cancel(false) then
            pendingRestore = { system = system, snapshot = snapshot }
            clearDraft()
        end
        syncEditControls()
        return false
    end
    return true
end

local function save()
    if not draft or not presets.saveEdit(draft.system, draft.id) then return false end
    clearDraft()
    view.manager:PopulateList()
    syncEditControls()
    return true
end

function M.update()
    cleanCapture()
    if pendingRestore and (not IsDefined(pendingRestore.system)
        or restore(pendingRestore.system, pendingRestore.snapshot)) then
        pendingRestore = nil
    end
    if not view or not IsDefined(view.controls) then return end
    local command = view.controls:TakeAction()
    if command == action("TXEX_Edit") then
        enter(view.manager)
    elseif command == action("TXEX_Save") then
        save()
    elseif command == action("TXEX_Cancel") and draft then
        cancel(true)
        syncEditControls()
    end
end

local function close()
    if not cancel(false) then
        pendingRestore = { system = draft.system, snapshot = draft.snapshot }
        clearDraft()
    end
    selected = nil
    syncEditControls()
    if view and IsDefined(view.controls) then view.controls:Detach() end
    view = nil
end

function M.reset()
    close()
    M.update()
    pendingRestore = nil
    pendingCapture = nil
end

function M.install()
    ObserveAfter(managerClass, "Setup", function(self, system, screen, hints)
        close()
        local ok, controls = pcall(function()
            return presets.bridge():CreateWardrobeEditControls(self)
        end)
        if not ok then reportOnce("Could not attach wardrobe edit controls", controls) end
        view = {
            manager = self,
            system = IsDefined(system) and system or (self.m_outfitSystem or presets.liveSystem()),
            hints = IsDefined(hints) and hints or self.m_buttonHints,
            controls = ok and controls or nil
        }
        if IsDefined(view.system) and view.system:IsActive() then
            local equipped = view.system:GetLastUsedOutfit()
            if view.system:HasOutfit(equipped) and view.system:IsEquipped(equipped) then selected = equipped end
        end
        syncEditControls()
    end)

    ObserveAfter(rowClass, "UpdateView", function(self)
        local ok, failure = pcall(function()
            local bridge = presets.bridge()
            if IsDefined(bridge) then bridge:DecorateOutfitRow(self) end
        end)
        if not ok then reportOnce("Could not style wardrobe row", failure) end
    end)

    ObserveAfter(managerClass, "ShowButtonHints", function(self, entry)
        if not isCurrent(self) or not IsDefined(view.hints) then return end
        if IsDefined(entry) then
            local info = presets.info(entry.Name)
            if info and info.isReserved then view.hints:RemoveButtonHint(action("drop_item")) end
        end
        syncEditControls()
    end)

    presets.override(managerClass, "OnOutfitListEntryClick", 1, function(self, evt, wrapped)
        if not isCurrent(self) or not IsDefined(view.system) or self.m_enabled == false then return wrapped(evt) end
        local system = view.system
        local id = evt.entry.Name
        local click = evt.action:IsAction(action("click"))
        if draft then return end
        if click then
            if IsDefined(view.controls) then view.controls:TakeAction() end
            if system:HasOutfit(id) and not system:IsBlocked() then
                selected = id
            elseif tonumber(EnumInt(evt.entry.Action)) == 1 then
                selected = nil
            end
        end
        local info = presets.info(id)
        if evt.action:IsAction(action("drop_item")) and info and info.isReserved then return end
        local result = wrapped(evt)
        if click then syncEditControls() end
        return result
    end)

    presets.override(screenClass, "OnGlobalRelease", 1, function(self, event, wrapped)
        local manager = view and view.manager
        if event:IsAction(action(editAction)) and IsDefined(manager)
            and not IsDefined(manager.m_popupToken)
            and not presets.bridge():IsWardrobeSearchFocused(self) then
            if IsDefined(view.controls) then view.controls:TakeAction() end
            local handled
            if draft then
                handled = save()
            else
                handled = enter(manager)
            end
            if handled then
                event:Consume()
                return true
            end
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
