local Workspot = require("modules/classes/interactions/workspot")
local Calibration = setmetatable({}, { __index = Workspot })

function Calibration:new(mod, project)
    local entry = Workspot.new(self, mod, project)
    entry.modulePath = "interactions/transmogex_calibration"
    entry.interactionType = "TransmogEX calibration"
    entry.worldIcon = nil
    entry.editorIcon = IconGlyphs.MapMarker
    entry.needsUpdate = true
    return entry
end

function Calibration:load(data)
    Workspot.load(self, data)
    self.dirty = true
end

-- NIF owns only the editor marker and preview. TransmogEX owns gameplay.
function Calibration:start() end
function Calibration:stop() end

function Calibration:draw()
    if self.choiceUniqueID == 520701 or self.choiceUniqueID == 520705 then
        ImGui.TextWrapped("The stock Flush interaction controls the prompt position.")
    end
    Workspot.draw(self)
end

function Calibration:save()
    self.dirty = true
    return Workspot.save(self)
end

function Calibration:sessionStart()
    self.dirty = true
end

function Calibration:sessionEnd()
    self:publish(true)
end

function Calibration:remove()
    self:publish(true)
    Workspot.remove(self)
end

function Calibration:publish(clear)
    local mod = GetMod("TransmogEX")
    if type(mod) ~= "table" or type(mod.applyBathroomCalibration) ~= "function" then return false end
    return mod.applyBathroomCalibration(self.choiceUniqueID, self.worldIconPosition,
        self.workspotPosition, self.workspotRotation, clear)
end

function Calibration:onUpdate()
    if self.dirty and self:publish(false) then self.dirty = false end
end

return Calibration
