local M = {}
local session
local ttl = 3

local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, ...)
    if ok then return value end
end

local function log(owner, action, result)
    print(("[TransmogEX] Camera %s %s (%s)"):format(owner, action, tostring(result)))
end

function M.reset()
    if not session then return end
    local previous = session
    session = nil
    if previous.framing then call(previous.api.camera.release, previous.owner) end
    if previous.perspective then
        log(previous.owner, "released", call(previous.api.perspective.release, previous.owner))
    end
end

function M.update(owner, now)
    if session and session.owner ~= owner then M.reset() end
    if not owner then return end
    if not session then
        local api = call(GetMod, "immersive_third_person")
        if type(api) ~= "table" or (tonumber(api.apiLevel) or 0) < 3 or not api.perspective
            or not call(api.isReady) then return end
        session = { api = api, owner = owner, renewAt = now + 1 }
        local mode = call(api.perspective.get)
        -- API level 3 can preserve an active third-person view through a workspot.
        if not mode or mode.mode ~= "third" then
            log(owner, "left first-person view in control", mode and mode.mode)
            return
        end
        local result = call(api.perspective.keepThirdPerson, owner, 10, ttl)
        log(owner, "requested third person", result)
        session.perspective = result == 1 or result == 2
    end
    local api = session.api
    if not session.perspective or now < session.renewAt then return end
    session.renewAt = now + 1
    local result = call(api.perspective.renew, owner, ttl)
    if result ~= 1 and result ~= 2 then
        log(owner, "lost third-person lease", result)
        call(api.perspective.release, owner)
        if session.framing then call(api.camera.release, owner) end
        session.perspective, session.framing = false, false
        return
    end
    if not api.camera then return end
    if session.framing then
        local framing = call(api.camera.renew, owner, ttl)
        if framing ~= 1 and framing ~= 2 then
            call(api.camera.release, owner)
            session.framing = false
        end
    elseif not session.framingRequested then
        local view = call(api.camera.get)
        local distance = view and view.thirdPerson and view.base and view.base.distance
        if type(distance) == "number" then
            local framing = call(api.camera.requestFraming, owner, 10, { distance = distance + 0.25, blend = 0.35 }, ttl)
            session.framingRequested = true
            session.framing = framing == 1 or framing == 2
            log(owner, "requested framing", framing)
        end
    end
end

return M
