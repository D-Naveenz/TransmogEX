package.path = "mod/TransmogEX/bin/x64/plugins/cyber_engine_tweaks/mods/TransmogEX/?.lua;" .. package.path

local configuration = require("settings")
local window = require("window")
local settings = configuration.defaults()
assert(settings.hideInventoryWardrobe == false)
configuration.merge(settings, { hideInventoryWardrobe = "invalid" })
assert(settings.hideInventoryWardrobe == false)
configuration.merge(settings, { hideInventoryWardrobe = true })
assert(settings.hideInventoryWardrobe == true)

local target = require("clothing").groups[1]
local hidden = settings.toiletSlots[target.key]
local click
local saves, pushes, pops = 0, 0, 0
ImGui = setmetatable({
    Begin = function() return true end,
    BeginChild = function() return true end,
    BeginTabBar = function() return true end,
    BeginTabItem = function(label) return label == "Features" end,
    CollapsingHeader = function(label) return label == "Dynamic Transmogrification" end,
    Checkbox = function(_, value) return value, false end,
    Button = function(label)
        if label == click then
            click = nil
            return true
        end
        return false
    end,
    PushStyleColor = function() pushes = pushes + 1 end,
    PopStyleColor = function(count) pops = pops + count end
}, { __index = function() return function() end end })
ImGuiCol = { WindowBg = 1, Button = 2, Tab = 3, Header = 4 }
ImGuiCond = { FirstUseEver = 1 }
ImGuiTreeNodeFlags = { DefaultOpen = 1 }
IconGlyphs = { Eye = "eye", EyeOff = "eye-off" }
IsDefined = function(value) return value ~= nil end
Game = { GetSettingsSystem = function() end }

local ctx = {
    equipmentStatus = "Equipment-EX", adapters = true, settings = settings,
    save = function() saves = saves + 1 end
}
window.draw(ctx)
assert(settings.toiletSlots[target.key] == hidden and saves == 0)
click = (hidden and "eye-off" or "eye") .. " " .. target.label
window.draw(ctx)
assert(settings.toiletSlots[target.key] ~= hidden and saves == 1 and click == nil)
window.close()
window.draw(ctx)
assert(settings.toiletSlots[target.key] ~= hidden and saves == 1)
assert(pushes == pops and pushes > 0)

print("CET window tests passed.")
