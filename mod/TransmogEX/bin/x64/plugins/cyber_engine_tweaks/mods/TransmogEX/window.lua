local presets = require("presets")
local clothing = require("clothing")
local M = {}

local state = {}
local gameGroup, gameSetting = "/gameplay/misc", "CensorNudity"
local accent = { 0.12, 0.33, 0.37, 1.0 }

function M.reset()
    state = {}
end

function M.close()
    state.form = nil
end

local function icon(name, text)
    local glyph = IconGlyphs and IconGlyphs[name]
    return glyph and glyph .. " " .. text or text
end

local function censorVariable()
    local system = Game.GetSettingsSystem()
    if IsDefined(system) and system:HasVar(gameGroup, gameSetting) then
        return system:GetVar(gameGroup, gameSetting)
    end
end

function M.readCensorship()
    local ok, value = pcall(function()
        local variable = censorVariable()
        if IsDefined(variable) then return variable:GetValue() end
    end)
    if ok then return value end
end

function M.changeCensorship(value)
    local variable = censorVariable()
    if not IsDefined(variable) then return false end
    variable:SetValue(value)
    if M.readCensorship() ~= value then return false end
    Game.GetSystemRequestsHandler():RequestSaveUserSettings()
    return true
end

local function underwearStatus(censor, snapshot)
    if censor == nil then
        ImGui.TextWrapped("Censorship setting unavailable.")
    elseif snapshot == 0 then
        ImGui.TextWrapped("Load a game to see the current status.")
    elseif (snapshot == 2) == censor then
        local operation = censor and "deactivate" or "activate"
        ImGui.TextColored(1.0, 0.82, 0.31, 1.0,
            icon("Alert", "Underwear Removal will " .. operation .. " on next game load"))
    elseif snapshot == 2 then
        ImGui.TextColored(0.49, 0.88, 0.64, 1.0, icon("CheckCircle", "In effect"))
    else
        ImGui.TextColored(0.95, 0.46, 0.46, 1.0, icon("CloseCircle", "Inactive"))
    end
end

local function checkbox(ctx, key, label)
    local value, edited = ImGui.Checkbox(label, ctx.settings[key])
    if edited then
        ctx.settings[key] = value
        ctx.save()
    end
end

local function button(label, enabled)
    if not enabled then ImGui.BeginDisabled() end
    local clicked = ImGui.Button(label)
    if not enabled then ImGui.EndDisabled() end
    return enabled and clicked
end

local function toggleRow(label, selected)
    if selected then ImGui.PushStyleColor(ImGuiCol.Button, table.unpack(accent)) end
    local clicked = ImGui.Button(label, -1, 0)
    if selected then ImGui.PopStyleColor(1) end
    return clicked
end

local function drawShowerSelector(ctx, entries)
    local selected = ctx.ready and presets.showerPreset()
    local title = selected and presets.info(selected)
    if not title then ImGui.BeginDisabled() end
    if ImGui.BeginCombo("Outfit", title and title.displayName or "Nude") then
        for _, entry in ipairs(entries) do
            local label = entry.displayName:gsub("##", "# #")
            if ImGui.Selectable(label .. "##shower" .. presets.name(entry.id)) then
                ctx.queue("shower", entry.id)
            end
        end
        ImGui.EndCombo()
    end
    if not title then ImGui.EndDisabled() end
end

local function drawFeatures(ctx, entries, censor)
    if ctx.equipmentStatus ~= "Equipment-EX" then ImGui.TextWrapped(ctx.equipmentStatus) end
    if ImGui.CollapsingHeader(icon("EyeOff", "Underwear Removal"), ImGuiTreeNodeFlags.DefaultOpen) then
        underwearStatus(censor, ctx.snapshot)
    end
    if ImGui.CollapsingHeader(icon("Hanger", "Wardrobe Management Addons")) then
        ImGui.TextWrapped("Create reserved outfits and edit them with Equipment-EX.")
        if ImGui.Button("Open Presets") then state.selectPresets = true end
    end
    if not ImGui.CollapsingHeader(icon("SwapHorizontal", "Dynamic Transmogrification"), ImGuiTreeNodeFlags.DefaultOpen) then return end
    if not ctx.adapters then ImGui.TextWrapped("Interaction hooks unavailable.") end
    checkbox(ctx, "shower", "In shower")
    ImGui.TextWrapped("Wear a TransmogEX preset during supported showers.")
    drawShowerSelector(ctx, entries)
    checkbox(ctx, "keepShower", "Do not switch back after shower")
    ImGui.Separator()
    checkbox(ctx, "toilet", "In toilet")
    ImGui.TextWrapped("Choose which clothing to hide while V is seated.")
    if ImGui.BeginChild("ToiletParts", 0, 132, true) then
        for _, group in ipairs(clothing.groups) do
            local hidden = ctx.settings.toiletSlots[group.key]
            if hidden ~= nil then
                local label = icon(hidden and "EyeOff" or "Eye", group.label)
                ImGui.PushID(group.key)
                if toggleRow(label, hidden) then
                    ctx.settings.toiletSlots[group.key] = not hidden
                    ctx.save()
                end
                ImGui.PopID()
            end
        end
    end
    ImGui.EndChild()
    checkbox(ctx, "keepToilet", "Do not switch back after toilet")
end

function M.commandResult(action, ok, message, id)
    state.message = message
    if not ok then return end
    if action == "add" or action == "copy" then state.selected = id end
    if action == "delete" then state.selected = nil end
    state.form = nil
end

local function drawPresetForm(ctx, selected)
    if state.form == "delete" then
        ImGui.TextWrapped("Delete " .. selected.displayName .. "?")
    elseif state.form ~= "wardrobeOptions" then
        state.title = ImGui.InputText("Preset name", state.title or "", 81)
    end
    local options = state.form == "add" or state.form == "copy" or state.form == "wardrobeOptions"
    if options then
        local visible, edited = ImGui.Checkbox("Display in physical wardrobes", state.wardrobeVisible)
        if edited then state.wardrobeVisible = visible end
        if not state.wardrobeVisible then ImGui.BeginDisabled() end
        state.wardrobeTitle = ImGui.InputText("Wardrobe prompt title", state.wardrobeTitle, 81)
        if not state.wardrobeVisible then ImGui.EndDisabled() end
    end
    if button(state.form == "delete" and "Confirm deletion" or "Save preset", ctx.canManage) then
        local value = options and {
            name = state.title, visible = state.wardrobeVisible, wardrobeTitle = state.wardrobeTitle
        } or state.title
        ctx.queue(state.form, selected and selected.id, value)
    end
    ImGui.SameLine()
    if ImGui.Button("Cancel") then state.form = nil end
end

local function drawPresets(ctx, entries)
    local selected
    for _, entry in ipairs(entries) do
        if entry.id == state.selected then selected = entry end
    end
    if not ctx.ready then ImGui.TextWrapped("Load a game to manage presets.") end
    local mutable = ctx.canManage and selected and selected.isManaged and not selected.isLocked
    if button(icon("Plus", "Add"), ctx.canManage) then
        state.form, state.title, state.message = "add", "", nil
        state.wardrobeVisible, state.wardrobeTitle = false, ""
    end
    ImGui.SameLine()
    if button(icon("Pencil", "Edit"), ctx.canManage and presets.canQueueEdit(selected)) then
        ctx.queue("edit", selected.id)
    end
    ImGui.SameLine()
    if button("Rename", mutable) then
        state.form, state.title, state.message = "rename", selected.displayName, nil
    end
    ImGui.SameLine()
    if button("Copy", mutable) then
        state.form, state.title, state.message = "copy", "", nil
        state.wardrobeVisible = selected.showInPhysicalWardrobes or false
        state.wardrobeTitle = selected.wardrobeTitle or ""
    end
    ImGui.SameLine()
    if button(icon("Delete", "Delete"), mutable) then state.form, state.message = "delete", nil end
    if ImGui.BeginChild("PresetList", 0, 180, true) then
        for _, entry in ipairs(entries) do
            local key = presets.name(entry.id)
            local text = entry.displayName:gsub("##", "# #")
            local label = entry.isLocked and entry.canEditContents and text .. " (Built-in)" or text
            if entry.isLocked and not entry.canEditContents then label = icon("Lock", text) end
            if toggleRow(label .. "##preset" .. key, entry.id == state.selected) then
                state.selected, state.form, state.message = entry.id, nil, nil
            end
        end
    end
    ImGui.EndChild()
    if state.form == "add" or state.form and selected then drawPresetForm(ctx, selected) end
    if ctx.pendingEdit then
        ImGui.TextWrapped("Queued for the next physical wardrobe: " .. ctx.pendingEdit.displayName)
        if ImGui.Button("Cancel queued edit") then ctx.queue("cancelEdit") end
    elseif state.message then
        ImGui.TextWrapped(state.message)
    end
    if button("Wardrobe prompt settings", mutable) then
        state.form, state.message = "wardrobeOptions", nil
        state.wardrobeVisible = selected.showInPhysicalWardrobes or false
        state.wardrobeTitle = selected.wardrobeTitle or ""
    end
end

local function drawSettings(ctx, censor)
    checkbox(ctx, "hideInventoryWardrobe", "Hide wardrobe in the inventory window")
    checkbox(ctx, "debugPrompts", "Show prompt trigger markers")
    ImGui.Separator()
    ImGui.Text("Nudity censorship")
    if button(censor and "Turn censorship off" or "Turn censorship on", censor ~= nil) then
        ctx.queue("censor", nil, not censor)
    end
    if censor == nil then
        ImGui.TextWrapped("Game setting unavailable.")
    else
        ImGui.Text("Censorship is " .. (censor and "on" or "off"))
        underwearStatus(censor, ctx.snapshot)
    end
    if ctx.censorFailed then ImGui.TextWrapped("The game did not accept the setting. Try from the main menu.") end
    ImGui.Separator()
    ImGui.Text("Uninstall")
    ImGui.TextWrapped("Back up the preset catalog, then make a new manual save before removing TransmogEX.")
    ctx.uninstall()
    ImGui.Separator()
    ImGui.Text("About")
    ImGui.TextWrapped("TransmogEX extends Equipment-EX with wardrobe tools and scene outfit changes.")
end

local function drawTabs(ctx)
    if not ImGui.BeginTabBar("TransmogEXTabs") then return end
    local entries = ctx.ready and presets.list() or {}
    local censor = M.readCensorship()
    if ImGui.BeginTabItem(icon("ViewList", "Features")) then
        drawFeatures(ctx, entries, censor)
        ImGui.EndTabItem()
    end
    local presetTab = icon("Hanger", "Presets")
    local force = state.selectPresets and ImGuiTabItemFlags.SetSelected
    state.selectPresets = nil
    if (force and ImGui.BeginTabItem(presetTab, force)) or (not force and ImGui.BeginTabItem(presetTab)) then
        drawPresets(ctx, entries)
        ImGui.EndTabItem()
    end
    if ImGui.BeginTabItem(icon("Cog", "Settings")) then
        drawSettings(ctx, censor)
        ImGui.EndTabItem()
    end
    ImGui.EndTabBar()
end

local surface = { 0.08, 0.13, 0.15, 1.0 }
local panel = { 0.10, 0.20, 0.23, 1.0 }
local hover = { 0.16, 0.42, 0.46, 1.0 }
local active = { 0.18, 0.49, 0.53, 1.0 }
local colors = {
    Text = { 0.88, 0.94, 0.95, 1.0 },
    TextDisabled = { 0.48, 0.60, 0.62, 1.0 },
    WindowBg = { 0.055, 0.085, 0.10, 0.98 },
    ChildBg = surface, PopupBg = surface,
    Border = { 0.23, 0.35, 0.38, 1.0 },
    TitleBg = panel, TitleBgActive = accent, TitleBgCollapsed = panel,
    FrameBg = panel, FrameBgHovered = accent, FrameBgActive = hover,
    Header = accent, HeaderHovered = hover, HeaderActive = active,
    Button = panel, ButtonHovered = hover, ButtonActive = active,
    Tab = panel, TabHovered = hover, TabActive = accent, TabSelected = accent,
    TabUnfocused = surface, TabUnfocusedActive = panel, TabDimmed = surface, TabDimmedSelected = panel,
    CheckMark = { 0.45, 0.89, 0.89, 1.0 },
    ScrollbarBg = surface, ScrollbarGrab = accent, ScrollbarGrabHovered = hover, ScrollbarGrabActive = active,
    Separator = panel, SeparatorHovered = hover, SeparatorActive = active,
    ResizeGrip = panel, ResizeGripHovered = hover, ResizeGripActive = active,
    TextSelectedBg = accent, NavHighlight = active, NavCursor = active
}

function M.draw(ctx)
    local count = 0
    for name, color in pairs(colors) do
        local key = ImGuiCol[name]
        if key ~= nil then
            ImGui.PushStyleColor(key, table.unpack(color))
            count = count + 1
        end
    end
    ImGui.SetNextWindowSize(520, 530, ImGuiCond.FirstUseEver)
    if ImGui.Begin("TransmogEX") then drawTabs(ctx) end
    ImGui.End()
    ImGui.PopStyleColor(count)
end

return M
