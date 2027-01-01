package.path = "mod/TransmogEX/bin/x64/plugins/cyber_engine_tweaks/mods/TransmogEX/?.lua;" .. package.path
for _, module in ipairs({ "init", "adapters", "clothing", "presets", "locations", "window" }) do
    assert(loadfile("mod/TransmogEX/bin/x64/plugins/cyber_engine_tweaks/mods/TransmogEX/" .. module .. ".lua"))
end

local allowed = true
local preset
local system
local entity = { hash = 1 }
local actor = {
    GetEntityID = function() return entity end,
    IsA = function(_, name) return name == "gamePuppet" end
}
local actors = { [entity] = actor }
local items, owned
local tx = {
    GetItemInSlot = function(_, _, slot)
        local item = items[slot]
        if item then return { GetItemID = function() return item end } end
    end,
    RemoveItemFromSlot = function(_, _, slot) items[slot] = nil end,
    AddItemToSlot = function(_, _, slot, item) items[slot] = item end,
    HasItem = function(_, _, item) return owned[item] end,
    CreatePreviewItemID = function(_, item) return "preview:" .. item end,
    GivePreviewItemByItemID = function(_, _, item) owned["preview:" .. item] = true end,
    RemoveItem = function(_, _, item) owned[item] = nil end
}

IsDefined = function(value) return value ~= nil and value ~= false end
TweakDBID = { new = function(name) return name end }
ItemID = { GetTDBID = function(item) return (item:gsub("^preview:", "")) end }
Game = {
    FindEntityByID = function(id) return actors[id] end,
    GetTransactionSystem = function() return tx end
}
local bridge = { CanChangeAppearance = function() return allowed end }
package.loaded.presets = {
    bridge = function() return bridge end,
    system = function() return system end,
    showerPreset = function() if preset then return "TXEX.NUDE", preset end end,
    copyParts = function(parts) return parts end
}

local clothing = require("clothing")
local configuration = clothing.defaults()
clothing.configure(configuration)
local legs, chest, feet, glasses = "AttachmentSlots.Legs", "AttachmentSlots.Chest",
    "AttachmentSlots.Feet", "OutfitSlots.Glasses"
system = {
    IsBlocked = function() return false end,
    GetOutfitSlots = function() return { glasses } end,
    IsBaseSlot = function() return false end,
    GetItemSlot = function() return glasses end,
    IsManagedSlot = function() return true end
}
Game.GetPlayer = function() return actors[entity] end
system.IsActive = function() return true end
bridge.GetAppliedPreset = function() return "Previous" end
bridge.ReadAppearance = function() return {} end
local keptPreset
bridge.ApplyAppearance = function(_, _, name) keptPreset = name; return true end

items, owned = { [legs] = "pants", [chest] = "shirt", [feet] = "shoes" },
    { pants = true, shirt = true, shoes = true }
local toilet = clothing.begin(actor, clothing.Toilet, "toilet", 25)
assert(toilet > 0 and items[legs] == nil and items[chest] == "shirt" and items[feet] == "shoes")
assert(clothing.changedClothing(toilet))
assert(clothing.begin(actor, clothing.Toilet, "toilet", 25) == toilet)
assert(clothing.begin(actor, clothing.Shower, "fallback", 10) == 0)
assert(not clothing.finish(toilet + 1))
assert(items[legs] == nil, "stale handles must leave the current interaction alone")
items[legs] = "new pants"
assert(not clothing.finish(toilet))
assert(items[legs] == "new pants", "later slot changes must survive restoration")

items[legs] = "pants"
assert(clothing.begin(actor, clothing.Shower, "preset-unavailable", 20) == 0)
assert(items[legs] == "pants" and items[chest] == "shirt" and items[feet] == "shoes")
preset = {}
local shower = clothing.begin(actor, clothing.Shower, "empty-preset", 20)
assert(items[legs] == nil and items[chest] == nil and items[feet] == nil)
items[chest] = "shirt"
clothing.reapply(shower)
assert(items[chest] == nil, "the original attachment can reappear during a pose change")
assert(clothing.changedClothing(shower) and clothing.finish(shower))
assert(items[legs] == "pants" and items[chest] == "shirt" and items[feet] == "shoes")
shower = clothing.begin(actor, clothing.Shower, "completed", 20)
assert(not clothing.finish(shower, true), "keeping the outfit does not need the redress hold")
assert(keptPreset == "TXEX.NUDE", "normal exit can retain a named preset")
assert(clothing.canRedress() and clothing.redress(), "the towel rack restores a retained outfit")
assert(keptPreset == "Previous" and not clothing.canRedress(), "redressing consumes the pending outfit")

preset = { { GetItemID = function() return "glasses" end, GetSlotID = function() return glasses end } }
shower = clothing.begin(actor, clothing.Shower, "preset", 50)
assert(shower > 0 and items[glasses] == "preview:glasses" and items[chest] == nil)
assert(clothing.begin(actor, clothing.Toilet, "other-mod", 50) == 0)
allowed = false
clothing.check()
assert(not clothing.isActive(shower) and items[glasses] == nil and items[chest] == "shirt")
assert(not owned["preview:glasses"] and clothing.begin(actor, clothing.Shower, "preset", 50) == 0)

allowed = true
preset = {}
items = {}
local unchanged = clothing.begin(actor, clothing.Shower, "already-undressed", 20)
assert(unchanged > 0 and not clothing.changedClothing(unchanged) and not clothing.finish(unchanged))
items = { [chest] = "shirt" }
shower = clothing.begin(actor, clothing.Shower, "replacement", 30)
actors[entity] = nil
clothing.check()
assert(not clothing.isActive(shower))
print("TransmogEX clothing tests passed")
