-- Host.lua - modo silencioso: sem prints, sem UI, sem avisos.
local TOPIC = "apl_bolinhaa_a11_9c41e7f2a6b3d805"
local HOST_URL = "https://raw.githubusercontent.com/designerdesucesso1304-dot/AnimePixelLegends/refs/heads/main/Host.lua"
local PUBLISH_INTERVAL = 30
local RETRY_MIN = 2
local RETRY_MAX = 30

local function getRequester()
    if type(syn) == "table" and type(syn.request) == "function" then return syn.request end
    if type(http) == "table" and type(http.request) == "function" then return http.request end
    if type(fluxus) == "table" and type(fluxus.request) == "function" then return fluxus.request end
    if type(request) == "function" then return request end
    if type(http_request) == "function" then return http_request end
    return nil
end

local function getQueue()
    if type(queue_on_teleport) == "function" then return queue_on_teleport end
    if type(queueonteleport) == "function" then return queueonteleport end
    if type(queueteleport) == "function" then return queueteleport end
    if type(syn) == "table" and type(syn.queue_on_teleport) == "function" then return syn.queue_on_teleport end
    if type(fluxus) == "table" and type(fluxus.queue_on_teleport) == "function" then return fluxus.queue_on_teleport end
    return nil
end

local function publishOnce()
    local job = tostring(game.JobId or "")
    if #job < 8 then return false, "fail", "jobid curto" end
    local okPlace, place = pcall(function() return game.PlaceId end)
    if not okPlace or not place then return false, "fail", "PlaceId indisponivel" end
    local payload = string.format("PLACE=%d|JOB=%s|T=%d", place, job, os.time())
    local url = "https://ntfy.sh/" .. TOPIC
    local note = "sem requester"

    local req = getRequester()
    if req then
        local ok, res = pcall(req, {
            Url = url,
            Method = "PUT",
            Body = payload,
            Headers = { ["Content-Type"] = "text/plain" },
        })
        if ok and type(res) == "table" then
            local st = tonumber(res.StatusCode or res.status or res.status_code or 0) or 0
            if st >= 200 and st < 300 then return true, "request", "status " .. tostring(st) end
            if res.Success == true or res.success == true then return true, "request", "success sem status" end
            note = "request status " .. tostring(st)
        elseif not ok then
            note = "request erro " .. tostring(res)
        else
            note = "request resposta " .. type(res)
        end
    end

    -- Requester indisponivel ou respondeu erro: tenta o HttpPost nativo.
    if type(game.HttpPost) == "function" then
        local ok, res = pcall(function()
            return game:HttpPost(url, payload, "text/plain")
        end)
        if ok then return true, "httppost", "ok" end
        note = note .. "; httppost erro " .. tostring(res)
    else
        note = note .. "; sem HttpPost"
    end
    return false, "fail", note
end

local genv = (type(getgenv) == "function" and getgenv()) or _G
if type(genv) ~= "table" then genv = _G end

-- Bumping the epoch makes any older Host loop exit, so re-running the Host
-- never leaves two publishers alive at the same time.
local hostEpoch = (tonumber(genv.__APL_HOST_EPOCH) or 0) + 1
genv.__APL_HOST_EPOCH = hostEpoch

local function stillActive()
    return genv.__APL_HOST_EPOCH == hostEpoch
end

local status = {
    epoch = hostEpoch,
    place = tonumber(game.PlaceId),
    job = tostring(game.JobId or ""),
    lastAttempt = 0,
    lastOk = false,
    lastMethod = nil,
    lastDetail = nil,
    publishes = 0,
}
genv.__APL_HOST_STATUS = status

local inFlight = false
local function publishSafe()
    if inFlight or not stillActive() then return false end
    inFlight = true
    local ok, res, method, detail = pcall(publishOnce)
    inFlight = false
    local success = ok and res == true
    status.place = tonumber(game.PlaceId)
    status.job = tostring(game.JobId or "")
    status.lastAttempt = os.time()
    status.lastOk = success
    if ok then
        status.lastMethod = method
        status.lastDetail = detail
    else
        status.lastMethod = "erro"
        status.lastDetail = tostring(res)
    end
    if success then status.publishes = status.publishes + 1 end
    return success
end

local firstOk = publishSafe()

local qfn = getQueue()
if qfn then
    local expectPlace = game.PlaceId
    local qsrc = table.concat({
        'local _p=' .. tostring(expectPlace) .. ';',
        'local function _inGame()',
        '  local ok,l=pcall(function() return game:IsLoaded() end); if not ok or not l then return false end;',
        '  local ok2,pid=pcall(function() return game.PlaceId end); if not ok2 or pid~=_p then return false end;',
        '  local ok3,lp=pcall(function() return game:GetService("Players").LocalPlayer end);',
        '  return ok3 and lp~=nil;',
        'end;',
        'local _deadline=os.clock()+25; local _ok=false;',
        'while os.clock()<_deadline do',
        '  if _inGame() then task.wait(2); if _inGame() then _ok=true; break end end;',
        '  task.wait(0.5);',
        'end;',
        'if not _ok then return end;',
        'loadstring(game:HttpGet(' .. string.format("%q", HOST_URL) .. '))()'
    })
    for _ = 1, 3 do
        if pcall(qfn, qsrc) then break end
        task.wait(0.5)
    end
end

task.spawn(function()
    local retryDelay = RETRY_MIN
    local nextWait = firstOk and PUBLISH_INTERVAL or retryDelay
    while stillActive() do
        -- Slice the sleep so an epoch change (new manual run) stops the old
        -- loop within half a second instead of after the full interval.
        local deadline = os.clock() + nextWait
        while os.clock() < deadline do
            if not stillActive() then return end
            task.wait(math.min(0.5, deadline - os.clock()))
        end
        if not stillActive() then return end
        local ok = publishSafe()
        if ok then
            retryDelay = RETRY_MIN
            nextWait = PUBLISH_INTERVAL
        else
            nextWait = retryDelay
            retryDelay = math.min(retryDelay * 2, RETRY_MAX)
        end
    end
end)
