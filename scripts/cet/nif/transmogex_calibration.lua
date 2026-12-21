local Workspot = require("modules/classes/interactions/workspot")
local Calibration = setmetatable({}, { __index = Workspot })

function Calibration:new(mod, project)
    local entry = Workspot.new(self, mod, project)
    entry.modulePath = "interactions/transmogex_calibration"
    entry.interactionType = "TransmogEX calibration"
    entry.worldIcon = nil
    entry.editorIcon = IconGlyphs.MapMarker
    entry.needsUpdate = true
    entry.seatCalibrationVersion = 2
    return entry
end

function Calibration:load(data)
    Workspot.load(self, data)
    self.seatCalibrationVersion = data.seatCalibrationVersion
    self.dirty = true
end

-- NIF owns only the editor marker and preview. TransmogEX owns gameplay.
function Calibration:start() end
function Calibration:stop() end

function Calibration:save()
    self.dirty = true
    local data = Workspot.save(self)
    data.seatCalibrationVersion = self.seatCalibrationVersion
    return data
end

function Calibration:sessionStart()
    Workspot.sessionStart(self)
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
    if not clear and self.seatCalibrationVersion ~= 2 and type(mod.migrateBathroomSeat) == "function" then
        local position, rotation = mod.migrateBathroomSeat(self.choiceUniqueID, self.workspotPosition, self.workspotRotation)
        if not position or not rotation then return false end
        self.workspotPosition, self.workspotRotation = position, rotation
        self.seatCalibrationVersion = 2
        self:updatePreview()
    end
    return mod.applyBathroomCalibration(self.choiceUniqueID, self.worldIconPosition,
        self.workspotPosition, self.workspotRotation, clear, self.seatCalibrationVersion)
end

function Calibration:onUpdate()
    if self.dirty and self:publish(false) then self.dirty = false end
end

return Calibration
