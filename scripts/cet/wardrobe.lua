local presets = require("presets")
local M = {}
local managerClass = "EquipmentEx.OutfitManagerController"
local screenClass = "EquipmentEx.WardrobeScreenController"
local popupClass = "EquipmentEx.OutfitSavePopup"
local rowClass = "EquipmentEx.OutfitListEntryController"
local selected, draft, pendingRestore, view
local editAction = "TXEX_EditOutfit"
local equipRow, unequipRow, saveRow = 0, 1, 2
local editCommand, saveCommand, cancelCommand = 1, 2, 3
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

local function isScreen(screen)
    return view and (view.screen == screen or presets.bridge():IsSameWardrobeScreen(view.screen, screen))
end

local function controlsReady()
    return view and IsDefined(view.controls) and view.controls:IsReady()
end

local function syncHints()
    if not view or not IsDefined(view.hints) then return end
    local editLabel = draft and "Save" or (selected and controlsReady() and "Edit" or nil)
    if editLabel ~= view.editHint then
        view.editHint = editLabel
        if editLabel then
            view.hints:AddButtonHint(action(editAction), editLabel)
        else
            view.hints:RemoveButtonHint(action(editAction))
        end
    end
    if draft and not view.cancelHint then
        view.cancelHint = true
        view.hints:RemoveButtonHint(action("click"))
        view.hints:RemoveButtonHint(action("drop_item"))
        view.hints:AddButtonHint(action("back"), "Cancel Editing")
    elseif not draft and view.cancelHint then
        view.cancelHint = nil
        if view.stockSaveHint then
            view.stockSaveHint = nil
            view.hints:RemoveButtonHint(action("click"))
        end
        view.hints:AddButtonHint(action("back"), view.closeLabel)
    end
end

local function syncControls(refreshSelection)
    if not view then return end
    if IsDefined(view.controls) then
        if draft then
            view.controls:SetState(true, true, draft.id)
        else
            view.controls:SetState(selected ~= nil, false)
        end
        view.manager:RefreshList(refreshSelection == true)
    end
    syncHints()
end

local function reconcileSelection()
    if not draft and selected and
        (not view.system:HasOutfit(selected) or not view.system:IsEquipped(selected)) then
        selected = nil
        syncControls()
    end
end

local function inputAvailable()
    return view and IsDefined(view.screen) and view.manager.m_enabled ~= false
        and not presets.bridge():HasWardrobePopup(view.manager)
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

local function cancel()
    if not draft then return true end
    if IsDefined(draft.system) and restore(draft.system, draft.snapshot) then
        clearDraft()
        return true
    end
    return false
end

local function capture(system)
    local ok, snapshot = pcall(function() return presets.bridge():CaptureSelectedOutfit(system, selected) end)
    if not ok or not IsDefined(snapshot) then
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
    if not controlsReady() then return false end
    local snapshot = capture(system)
    if not IsDefined(snapshot) then return false end
    draft = { system = system, id = selected, snapshot = snapshot }
    presets.setEdit(selected)
    local ok, failure = pcall(syncControls)
    if not ok then
        reportOnce("Could not begin outfit edit", failure)
        clearDraft()
        syncControls()
        return false
    end
    return true
end

local function save()
    if not draft or not presets.saveEdit(draft.system, draft.id) then return false end
    clearDraft()
    syncControls(true)
    return true
end

function M.update()
    if pendingRestore and (not IsDefined(pendingRestore.system)
        or restore(pendingRestore.system, pendingRestore.snapshot)) then
        pendingRestore = nil
    end
    if not view or not IsDefined(view.controls) then return end
    if view.controls:PrepareSplitRow() then
        view.manager:RefreshList(false)
    end
    local buttonCommand = view.controls:TakeAction()
    local command = view.pendingAction or buttonCommand
    view.pendingAction = nil
    if command == 0 or not inputAvailable() then return end
    if command == editCommand then
        reconcileSelection()
        enter(view.manager)
    elseif command == saveCommand then
        save()
    elseif command == cancelCommand and draft and cancel() then
        syncControls(true)
    end
end

local function close()
    if not cancel() then
        pendingRestore = { system = draft.system, snapshot = draft.snapshot }
        clearDraft()
    end
    selected = nil
    syncHints()
    if view and IsDefined(view.controls) then view.controls:Detach() end
    view = nil
end

function M.reset()
    close()
    M.update()
    pendingRestore = nil
end

function M.isClosed()
    return view == nil and draft == nil and pendingRestore == nil
end

function M.install()
    ObserveAfter(managerClass, "Setup", function(self, system, screen, hints)
        close()
        local ok, controls = pcall(function()
            return presets.bridge():CreateWardrobeEditControls(self, screen)
        end)
        if not ok or not IsDefined(controls) then
            reportOnce("Could not attach wardrobe edit controls", ok and "outfit list is unavailable" or controls)
        end
        view = {
            manager = self,
            screen = screen,
            system = IsDefined(system) and system or (self.m_outfitSystem or presets.liveSystem()),
            hints = IsDefined(hints) and hints or self.m_buttonHints,
            closeLabel = presets.bridge():GetWardrobeCloseLabel(),
            controls = ok and controls or nil
        }
        if IsDefined(view.system) and view.system:IsActive() then
            local equipped = view.system:GetLastUsedOutfit()
            if view.system:HasOutfit(equipped) and view.system:IsEquipped(equipped) then selected = equipped end
        end
        syncControls()
    end)

    local function drawRow(self)
        if view and IsDefined(view.controls) and view.controls:Owns(self) then
            local drawn, failure = pcall(function()
                local bridge = presets.bridge()
                if IsDefined(bridge) and bridge:UsesTypedPresetRows() then
                    if not view.typedInput then
                        view.manager:TXEX_BindPresetControls(view.controls)
                        view.typedInput = true
                    end
                    self:TXEX_DrawPresetControls(view.controls)
                else
                    view.controls:DrawRow(self)
                    if draft then view.controls:ApplyRowState(self) end
                end
            end)
            if not drawn then reportOnce("Could not draw wardrobe actions", failure) end
            syncHints()
        end
        local ok, failure = pcall(function()
            local bridge = presets.bridge()
            if IsDefined(bridge) then bridge:DecorateOutfitRow(self) end
        end)
        if not ok then reportOnce("Could not style wardrobe row", failure) end
    end

    ObserveAfter(rowClass, "OnDataChanged", drawRow)
    ObserveAfter(rowClass, "OnRefresh", drawRow)
    for _, method in ipairs({ "OnHoverOver", "OnHoverOut", "OnRelease" }) do
        presets.override(rowClass, method, 1, function(self, event, wrapped)
            if draft and IsDefined(view.controls) and view.controls:Owns(self) then
                local isStockAction
                if view.typedInput then
                    isStockAction = self:TXEX_IsStockDraftActionRow(view.controls)
                else
                    isStockAction = view.controls:IsStockDraftActionRow(self)
                end
                if not isStockAction then return end
            end
            return wrapped(event)
        end)
    end
    for _, method in ipairs({ "OnOutfitUpdated", "OnOutfitPartUpdated", "OnOutfitListUpdated", "OnDeleteOutfitPopupClosed" }) do
        ObserveAfter(managerClass, method, function(self)
            if isCurrent(self) then reconcileSelection() end
        end)
    end
    ObserveAfter(managerClass, "OnOutfitSaved", function(self, id)
        if isCurrent(self) and not draft and view.system:HasOutfit(id) and view.system:IsEquipped(id) then
            selected = id
            syncControls()
        end
    end)
    presets.override(managerClass, "ShowButtonHints", 1, function(self, entry, wrapped)
        if not isCurrent(self) then return wrapped(entry) end
        if draft and IsDefined(entry) then
            if tonumber(EnumInt(entry.Action)) == saveRow and view.controls:UsesStockDraftRow() then
                wrapped(entry)
                if IsDefined(view.hints) then
                    view.hints:AddButtonHint(action("click"), "Save Outfit")
                    view.stockSaveHint = true
                end
            end
            return
        end
        view.stockSaveHint = nil
        wrapped(entry)
        if not IsDefined(view.hints) then return end
        if IsDefined(entry) then
            local info = presets.info(entry.Name)
            if info and info.isReserved then view.hints:RemoveButtonHint(action("drop_item")) end
            if tonumber(EnumInt(entry.Action)) == saveRow and selected and controlsReady() then
                view.hints:AddButtonHint(action("click"), "Edit Outfit")
            end
        end
    end)

    presets.override(managerClass, "OnOutfitListEntryClick", 1, function(self, evt, wrapped)
        if not isCurrent(self) or not IsDefined(view.system) or self.m_enabled == false then return wrapped(evt) end
        local system = view.system
        local id = evt.entry.Name
        local kind = tonumber(EnumInt(evt.entry.Action))
        local click = evt.action:IsAction(action("click"))
        if draft then
            if view.typedInput then return wrapped(evt) end
            if click and kind == saveRow and view.controls:UsesStockDraftRow() and inputAvailable() then
                view.pendingAction = view.pendingAction or saveCommand
            end
            return
        end
        if click and kind == saveRow then
            reconcileSelection()
            if view.typedInput then return wrapped(evt) end
            if selected then
                if controlsReady() then
                    if inputAvailable() then view.pendingAction = editCommand end
                    return
                end
                reportOnce("Wardrobe edit controls", "the Save Outfit row has not mounted")
            end
        end
        local info = presets.info(id)
        if evt.action:IsAction(action("drop_item")) and info and info.isReserved then return end
        local canSelect = click and not system:IsBlocked()
        if canSelect then
            view.pendingAction = nil
            if view.typedInput then view.controls:DiscardAction() end
        end
        local result = wrapped(evt)
        if canSelect then
            if kind == equipRow and system:HasOutfit(id) and system:IsEquipped(id) then
                selected = id
            elseif kind == unequipRow and not system:IsActive() then
                selected = nil
            end
            syncControls()
        end
        return result
    end)

    for _, hostClass in ipairs({ "gameuiInventoryGameController", "WardrobeUIGameController" }) do
        presets.override(hostClass, "OnBack", 1, function(self, data, wrapped)
            if draft and inputAvailable() and presets.bridge():IsWardrobeHostedBy(view.screen, self) then
                if presets.bridge():IsWardrobeSearchFocused(view.screen) then
                    view.screen:RequestSetFocus(nil)
                else
                    -- Back takes precedence over an action that has not run yet.
                    view.pendingAction = cancelCommand
                end
                return true
            end
            return wrapped(data)
        end)
    end
    presets.override(screenClass, "OnInventoryItemClick", 1, function(self, event, wrapped)
        if not draft or not isScreen(self) or not event.actionName:IsAction(action("drop_item")) then return wrapped(event) end
    end)
    presets.override(screenClass, "OnInventoryItemHold", 1, function(self, event, wrapped)
        if not draft or not isScreen(self) or not event.actionName:IsAction(action("upgrade_perk")) then return wrapped(event) end
    end)
    presets.override(screenClass, "ShowItemButtonHints", 1, function(self, item, wrapped)
        wrapped(item)
        if draft and isScreen(self) and IsDefined(view.hints) then
            view.hints:RemoveButtonHint(action("drop_item"))
            view.hints:RemoveButtonHint(action("upgrade_perk"))
        end
    end)
    ObserveBefore(screenClass, "OnUninitialize", function(self)
        if isScreen(self) then close() end
    end)

    local function invalidPresetName(name)
        local bridge = presets.bridge()
        return IsDefined(bridge) and bridge:HasMigratedPresetCatalog() and name:find(".", 1, true) ~= nil
    end

    presets.override(popupClass, "UpdateOverwriteWarning", 0, function(self, wrapped)
        wrapped()
        if invalidPresetName(self.m_input:GetText()) then
            self.m_warning:SetText("Outfit names cannot contain a period.")
            self.m_warning:SetOpacity(1.0)
        else
            self.m_warning:SetText("This outfit already exists. Select it and use Edit.")
        end
    end)
    presets.override(popupClass, "OnConfirm", 0, function(self, wrapped)
        local name = self.m_input:GetText()
        if invalidPresetName(name) or self.m_outfitSystem:HasOutfit(presets.intern(name)) then
            self:UpdateOverwriteWarning()
            return
        end
        return wrapped()
    end)
end

return M
