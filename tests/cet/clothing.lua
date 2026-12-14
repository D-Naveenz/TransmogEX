package.path = "scripts/cet/?.lua;" .. package.path
for _, module in ipairs({ "init", "adapters", "clothing", "presets", "wardrobe" }) do
    assert(loadfile("scripts/cet/" .. module .. ".lua"))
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
package.loaded.presets = {
    bridge = function() return { CanChangeAppearance = function() return allowed end } end,
    liveSystem = function() return system end,
    nudeAvailable = function() return preset ~= nil end,
    nudeParts = function() return preset end
}

local clothing = require("clothing")
local configuration = clothing.defaults()
clothing.configure(configuration)
local legs, chest, feet, glasses = "AttachmentSlots.Legs", "AttachmentSlots.Chest",
    "AttachmentSlots.Feet", "OutfitSlots.Glasses"
system = {
    GetOutfitSlots = function() return { glasses } end,
    IsBaseSlot = function() return false end,
    GetItemSlot = function() return glasses end,
    IsManagedSlot = function() return true end
}

items, owned = { [legs] = "pants", [chest] = "shirt", [feet] = "shoes" },
    { pants = true, shirt = true, shoes = true }
local toilet = clothing.begin(actor, clothing.Toilet, "toilet", 25)
assert(toilet > 0 and items[legs] == nil and items[chest] == "shirt" and items[feet] == "shoes")
assert(clothing.begin(actor, clothing.Toilet, "toilet", 25) == toilet)
assert(clothing.begin(actor, clothing.Shower, "fallback", 10) == 0)
clothing.finish(toilet + 1)
assert(items[legs] == nil, "stale handles must leave the current interaction alone")
items[legs] = "new pants"
clothing.finish(toilet)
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
clothing.finish(shower)
assert(items[legs] == "pants" and items[chest] == "shirt" and items[feet] == "shoes")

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
shower = clothing.begin(actor, clothing.Shower, "replacement", 30)
actors[entity] = nil
clothing.check()
assert(not clothing.isActive(shower))
print("TransmogEX clothing tests passed")
