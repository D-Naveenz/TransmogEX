local presets = require("presets")
local M = {}
local managerClass = "EquipmentEx.OutfitManagerController"
local screenClass = "EquipmentEx.WardrobeScreenController"
local popupClass = "EquipmentEx.OutfitSavePopup"
local saveID, cancelID = "TXEX.UI_SAVE", "TXEX.UI_CANCEL"
local selected, draft, pendingRestore
local editAction = "delete_wardrobe_set"

local function action(name)
    return CName.new(name)
end

local function titleRow(id, title, position)
    local entry = NewObject("EquipmentEx.OutfitListEntryData")
    entry.Name = action(id)
    entry.Title = title
    entry.Color = action("MainColors.ActiveBlue")
    entry.Postition = position
    entry.Action = Enum.new("EquipmentEx.OutfitListAction", "Save")
    return entry
end

local function capture(system)
    return {
        active = system:IsActive(),
        lastUsed = system:GetLastUsedOutfit(),
        parts = presets.copyParts(system.m_state:GetParts())
    }
end

local function restore(system, snapshot)
    if system:IsBlocked() then return false end
    if not snapshot.active then
        system:Deactivate()
        return true
    end
    system:UnequipAll()
    for _, part in ipairs(snapshot.parts) do
        system:EquipItem(part:GetItemID(), part:GetSlotID())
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

local function enter(manager)
    local system = manager.m_outfitSystem
    if not selected or draft or pendingRestore or not manager.m_enabled or not system:HasOutfit(selected)
        or not manager:AccessOutfitSystem() then return false end
    local snapshot = capture(system)
    if not system:LoadOutfit(selected) then return false end
    draft = { manager = manager, system = system, id = selected, snapshot = snapshot }
    presets.setEdit(selected)
    manager:PopulateList()
    manager:ShowButtonHints(nil)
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
        pendingRestore = draft
        clearDraft()
    end
    selected = nil
end

function M.reset()
    close()
    M.update()
    pendingRestore = nil
end

function M.install()
    presets.override(managerClass, "Setup", 3, function(self, system, screen, hints, wrapped)
        close()
        return wrapped(system, screen, hints)
    end)

    presets.override(managerClass, "AppendToList", 2, function(self, id, updateView, wrapped)
        wrapped(id, false)
        local info = presets.info(id)
        if info and info.isReserved then
            local entries = self.m_outfitListDataSource:GetArray()
            local entry = entries[#entries]
            if IsDefined(entry) then
                entry.Title = "◆ " .. info.displayName
                entry.Color = action("MainColors.Yellow")
                entry.IsRemovable = false
            end
        end
        if updateView then self.m_outfitListDataView:UpdateView() end
    end)

    presets.override(managerClass, "PopulateList", 0, function(self, wrapped)
        wrapped()
        if not draft then return end
        local source = self.m_outfitListDataSource
        local entries = source:GetArray()
        source:Clear()
        source:AppendItem(titleRow(saveID, "Save", 1))
        source:AppendItem(titleRow(cancelID, "Cancel", 2))
        for _, entry in ipairs(entries) do
            if self.m_outfitSystem:HasOutfit(entry.Name) then
                entry.IsRemovable = false
                source:AppendItem(entry)
            end
        end
        self.m_outfitListDataView:UpdateView()
    end)

    presets.override(managerClass, "ShowButtonHints", 1, function(self, entry, wrapped)
        wrapped(entry)
        local hints = self.m_buttonHints
        hints:RemoveButtonHint(action(editAction))
        if selected and not draft and self.m_outfitSystem:HasOutfit(selected) then
            hints:AddButtonHint(action(editAction), "Edit")
        end
    end)

    presets.override(managerClass, "OnOutfitListEntryClick", 1, function(self, evt, wrapped)
        if not self.m_enabled then return wrapped(evt) end
        local id = evt.entry.Name
        local click = evt.action:IsAction(action("click"))
        if draft then
            if click and presets.name(id) == saveID
                and presets.saveEdit(self.m_outfitSystem, draft.id) then
                self.m_outfitSystem:SetLastUsedOutfit(draft.id)
                clearDraft()
                self:PopulateList()
                self:ShowButtonHints(nil)
            elseif click and presets.name(id) == cancelID then
                cancel(true)
                self:ShowButtonHints(nil)
            end
            return
        end
        if click then
            if self.m_outfitSystem:HasOutfit(id) and not self.m_outfitSystem:IsBlocked() then
                selected = id
            elseif tonumber(EnumInt(evt.entry.Action)) == 1 then
                selected = nil
            end
        end
        local info = presets.info(id)
        if evt.action:IsAction(action("drop_item")) and info and info.isReserved then return end
        return wrapped(evt)
    end)

    presets.override(screenClass, "OnGlobalRelease", 1, function(self, event, wrapped)
        local manager = self.m_outfitManager
        if event:IsAction(action(editAction)) and IsDefined(manager)
            and self.m_isCursorOverManager and not IsDefined(manager.m_popupToken) and enter(manager) then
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
        if draft then
            self.m_buttonHints:RemoveButtonHint(action("drop_item"))
            self.m_buttonHints:RemoveButtonHint(action("upgrade_perk"))
        end
    end)
    ObserveBefore(screenClass, "OnUninitialize", close)

    presets.override(popupClass, "UpdateOverwriteWarning", 0, function(self, wrapped)
        wrapped()
        self.m_warning:SetText("This outfit already exists. Select it and use Edit.")
    end)
    presets.override(popupClass, "OnConfirm", 0, function(self, wrapped)
        local id = action(self.m_input:GetText())
        if self.m_outfitSystem:HasOutfit(id) then
            self:UpdateOverwriteWarning()
            return
        end
        return wrapped()
    end)
end

return M
