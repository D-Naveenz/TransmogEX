local M = {}
local session
local ttl = 3
local acknowledgementTimeout = 0.4

local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, ...)
    if ok then return value end
end

local function log(owner, action, result)
    print(("[TransmogEX] Camera %s %s (%s)"):format(owner, action, tostring(result)))
end

local function provider()
    local api = call(GetMod, "immersive_third_person")
    if type(api) == "table" and (tonumber(api.apiLevel) or 0) >= 3 and api.perspective then
        return api
    end
end

function M.permissionStatus()
    local api = provider()
    if api and api.settings and call(api.settings.get, "apiAccess") == false then
        return "Enable API Access in Immersive Third Person’s API tab to keep third person in bathroom interactions."
    end
end

function M.shotAllowed()
    local view = session and session.mode
    return session and session.perspective and view and view.mode == "third" and view.keepInForce == true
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
        local api = provider()
        if not api or not call(api.isReady) then return end
        session = { api = api, owner = owner }
    end
    local api = session.api
    local mode = call(api.perspective.get)
    session.mode = mode
    if session.perspective == nil then
        if api.settings and call(api.settings.get, "apiAccess") == false then
            session.perspective = false
            log(owner, "Immersive Third Person API Access is off", "using game camera")
            return
        end
        -- API level 3 can preserve an active third-person view through a workspot.
        if not mode or mode.mode ~= "third" then
            if not session.waiting then
                log(owner, "waiting for an active third-person view", mode and mode.mode)
                session.waiting = true
            end
            return
        end
        local result = call(api.perspective.keepThirdPerson, owner, 10, ttl)
        log(owner, "requested third person", result)
        session.perspective = result == 1 or result == 2
        if not session.perspective and api.meta then
            local refusal = call(api.meta.lastRefusal, owner)
            if refusal and refusal ~= "" then log(owner, "request refused", refusal) end
        end
        session.ackDeadline = now + acknowledgementTimeout
        session.renewAt = now + 1
    end
    if not session.perspective then return end
    if session.ackDeadline then
        if mode and mode.keepInForce then
            log(owner, "workspot exemption confirmed", mode.mode)
        elseif now < session.ackDeadline then
            return true
        else
            log(owner, "workspot exemption was not confirmed before entry", mode and mode.override)
        end
        session.ackDeadline = nil
    end
    if mode and mode.mode == "first" and mode.userWantsThirdPerson and not session.firstPersonReported then
        session.firstPersonReported = true
        log(owner, "camera was returned to first person", mode.override)
    end
    if now < session.renewAt then return end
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
