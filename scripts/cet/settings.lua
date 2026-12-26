local clothing = require("clothing")
local M = {}

function M.defaults()
    local defaults = clothing.defaults()
    defaults.hideInventoryWardrobe = false
    defaults.debugPrompts = false
    return defaults
end

function M.merge(settings, saved)
    if type(saved) ~= "table" then return end
    for key, value in pairs(settings) do
        if type(value) == "table" and type(saved[key]) == "table" then
            for slot in pairs(value) do
                if type(saved[key][slot]) == "boolean" then value[slot] = saved[key][slot] end
            end
        elseif type(saved[key]) == "boolean" then
            settings[key] = saved[key]
        end
    end
end

return M
