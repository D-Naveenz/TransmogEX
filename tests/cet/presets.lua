package.path = "mod/TransmogEX/bin/x64/plugins/cyber_engine_tweaks/mods/TransmogEX/?.lua;" .. package.path

local entries = {
    ["TXEX.Nude"] = { id = "TXEX.Nude", displayName = "Nude", isReserved = true, isLocked = true, canEditContents = true },
    ["Theme.Chill"] = { id = "Theme.Chill", displayName = "Chill", isReserved = true, isLocked = false },
}
local revision, reads, edited = 0, 0, nil
local bridge = {
    CanWriteReservedPresets = function() return true end,
    GetPresetInfo = function(_, id) return entries[id] end,
    GetPresetRevision = function() return revision end,
    IsDirectWardrobeBusy = function() return false end,
    ResolvePresetId = function(_, id) return id == "TXEX.NUDE" and "TXEX.Nude" or id end,
    GetShowerPreset = function() return "TXEX.Nude" end,
    SeedNudePreset = function() return 2 end,
    CreateManagedPreset = function(_, title)
        entries["TXEX.User1"] = { id = "TXEX.User1", displayName = title, isReserved = true, isLocked = false, isManaged = true, canEditContents = true }
        revision = revision + 1
        return "TXEX.User1"
    end,
    RenameManagedPreset = function(_, id, title)
        entries[id].displayName = title
        revision = revision + 1
        return true
    end,
    SetPhysicalWardrobeVisibility = function(_, id, visible)
        entries[id].showInPhysicalWardrobes = visible
        revision = revision + 1
        return true
    end,
    DeleteManagedPreset = function(_, id)
        entries[id] = nil
        revision = revision + 1
        return true
    end,
    RequestPresetEdit = function(_, id) edited = id; return true end,
    HasPreset = function(_, id) return entries[id] ~= nil end,
    GetPresetParts = function() return {} end,
    ListPresets = function()
        reads = reads + 1
        local result = { "Ordinary" }
        for id in pairs(entries) do result[#result + 1] = id end
        return result
    end,
}
local system = {
    IsBlocked = function() return false end,
    TriggerOutfitListEvent = function() end,
}
IsDefined = function(value) return value ~= nil end
EnumInt = function(value) return value end
CName = { new = function(value) return value end }
Game = {
    NameToString = function(value) return value end,
    GetScriptableSystemsContainer = function()
        return { Get = function(_, name)
            return name == "EquipmentEx.OutfitSystem" and system or bridge
        end }
    end,
}

local presets = require("presets")
assert(presets.seed() == 2 and presets.showerPreset() == "TXEX.Nude")
local first = presets.list()
assert(#first == 2 and first[1].id == "TXEX.Nude")
assert(presets.list() == first and reads == 1, "Drawing again should reuse the list")
assert(not presets.manage("rename", "TXEX.Nude", "New"))
assert(presets.manage("edit", "TXEX.Nude") and edited == "TXEX.Nude")
assert(not presets.manage("delete", "TXEX.Nude") and entries["TXEX.Nude"])
assert(not presets.manage("delete", "Theme.Chill"))
assert(not presets.manage("add", nil, "   "))
local added, _, id = presets.manage("add", nil, "  Towel  ")
assert(added and id == "TXEX.User1" and entries[id].displayName == "Towel")
assert(#presets.list() == 3 and reads == 2)
assert(not presets.manage("add", nil, "towel"))
assert(presets.manage("rename", id, "After shower"))
assert(presets.manage("visibility", id, true) and entries[id].showInPhysicalWardrobes)
assert(presets.manage("edit", id) and edited == id)
assert(presets.manage("delete", id) and #presets.list() == 2)
presets.reset()
assert(#presets.list() == 2 and reads == 4, "A new session must rebuild the list")
print("TransmogEX typed preset and cache tests passed")
