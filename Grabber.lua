-- Grabber do Anime Pixel Legends - modo silencioso: sem prints, sem UI, sem avisos.
local TOPIC = "apl_bolinhaa_a11_9c41e7f2a6b3d805"
-- Mesmas instancias publicas de ntfy usadas pelo Host. O Grabber le todas e
-- escolhe a mensagem mais recente, entao o fallback do Host nao quebra a leitura.
local SERVERS = {
    "https://ntfy.envs.net",
    "https://ntfy.adminforge.de",
    "https://ntfy.hostux.net",
    "https://ntfy.mzte.de",
    "https://ntfy.sh",
}
local SCRIPT_URL = "https://raw.githubusercontent.com/designerdesucesso1304-dot/AnimePixelLegends/refs/heads/main/AnimePixelLegends.lua"
local SELF_URL = "https://raw.githubusercontent.com/designerdesucesso1304-dot/AnimePixelLegends/refs/heads/main/Grabber.lua"
local MARKER = "local CFG_JSON ="
local STALE_SECONDS = 180
local AUTO_TELEPORT_MAX = 4
local AUTO_TELEPORT_WINDOW = 180
local LOAD_WAIT_SECONDS = 30
local STATE_KEY = "__APL_TP_STATE"
local LEGACY_KEY = "__APL_TELEPORT_TRIES"

local function getQueue()
    if type(queue_on_teleport) == "function" then return queue_on_teleport end
    if type(queueonteleport) == "function" then return queueonteleport end
    if type(queueteleport) == "function" then return queueteleport end
    if type(syn) == "table" and type(syn.queue_on_teleport) == "function" then return syn.queue_on_teleport end
    if type(fluxus) == "table" and type(fluxus.queue_on_teleport) == "function" then return fluxus.queue_on_teleport end
    return nil
end

local function httpGet(url)
    local ok, body = pcall(function()
        return game:HttpGet(url)
    end)
    if ok and type(body) == "string" and #body > 0 then
        return body
    end
    return nil
end

local function cacheBust()
    local t = tostring(os.time())
    local c = string.format("%d", math.floor(((os.clock and os.clock()) or 0) * 1000))
    local r = tostring(math.random(100000, 999999))
    return t .. "_" .. c .. "_" .. r
end

local function readTargetOnce()
    local now = os.time()
    local bestStamp, bestPlace, bestJob, bestServer = nil, nil, nil, nil
    for _, base in ipairs(SERVERS) do
        local url = base .. "/" .. TOPIC .. "/raw?poll=1&_=" .. cacheBust()
        local body = httpGet(url)
        if body then
            for line in body:gmatch("[^\r\n]+") do
                local place = tonumber(line:match("PLACE=(%d+)"))
                local job = line:match("JOB=([%w%-]+)")
                local stamp = tonumber(line:match("T=(%d+)"))
                -- Allow 30s of clock skew forward, never stale beyond 180s.
                if place and job and stamp and stamp >= now - STALE_SECONDS and stamp <= now + 30 then
                    if not bestStamp or stamp > bestStamp then
                        bestStamp, bestPlace, bestJob, bestServer = stamp, place, job, base
                    end
                end
            end
        end
    end
    if not bestJob then return nil end
    return bestPlace, bestJob, bestServer
end

-- The Host publishes every 90s; if the first poll lands right before a
-- publish, retry briefly instead of treating it as "no Host".
local function readTarget(waitSeconds)
    local deadline = os.clock() + (waitSeconds or 0)
    while true do
        local place, job, server = readTargetOnce()
        if job then return place, job, server end
        if os.clock() >= deadline then return nil end
        task.wait(1.2)
    end
end

local function waitForGame(maxSeconds)
    local deadline = os.clock() + maxSeconds
    local players = game:GetService("Players")
    while true do
        local okL, loaded = pcall(function() return game:IsLoaded() end)
        local okP, lp = pcall(function() return players.LocalPlayer end)
        if okL and loaded and okP and lp ~= nil then return true end
        if os.clock() >= deadline then return false end
        task.wait(0.25)
    end
end

local genv = (type(getgenv) == "function" and getgenv()) or _G
local isAuto = select(1, ...) == "auto"
local status = {
    isAuto = isAuto,
    job = tostring(game.JobId or ""),
    targetPlace = nil,
    targetJob = nil,
    targetServer = nil,
    freshTarget = false,
    teleportCalled = false,
    teleportOk = false,
}
genv.__APL_GRAB_STATUS = status

-- Execucao manual sempre comeca limpa: estado antigo de outra sessao nao bloqueia.
if not isAuto then
    genv[STATE_KEY] = nil
    genv[LEGACY_KEY] = nil
    if not waitForGame(LOAD_WAIT_SECONDS) then return end
end

local myJob = tostring(game.JobId or "")
local targetPlace, targetJob, targetServer = readTarget(isAuto and 2 or 6)
status.targetPlace = targetPlace
status.targetJob = targetJob
status.targetServer = targetServer
status.freshTarget = targetJob ~= nil
local now = os.time()

local prev = genv[STATE_KEY]
if type(prev) ~= "table" then prev = nil end
if prev then
    local prevTs = tonumber(prev.ts) or 0
    if now - prevTs > AUTO_TELEPORT_WINDOW then prev = nil end
end
local autoCount = prev and (tonumber(prev.count) or 0) or 0

local function setState(count)
    genv[STATE_KEY] = { count = count, job = targetJob, ts = now }
end

if targetJob and targetJob == myJob then
    genv[STATE_KEY] = nil
    genv[LEGACY_KEY] = nil
elseif targetJob and targetJob ~= myJob then
    if isAuto and autoCount >= AUTO_TELEPORT_MAX then
        return
    end
    local queueFn = getQueue()
    if queueFn then
        local expectPlace = targetPlace or game.PlaceId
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
            'loadstring(game:HttpGet(' .. string.format("%q", SELF_URL) .. '))("auto")'
        })
        pcall(queueFn, qsrc)
    end
    local nextCount = isAuto and (autoCount + 1) or 1
    setState(nextCount)
    local TS = game:GetService("TeleportService")
    local player = game:GetService("Players").LocalPlayer
    status.teleportCalled = true
    local ok = pcall(function()
        TS:TeleportToPlaceInstance(targetPlace or game.PlaceId, targetJob, player)
    end)
    status.teleportOk = ok
    if ok then return end
    if isAuto then
        if prev then genv[STATE_KEY] = prev else genv[STATE_KEY] = nil end
    else
        genv[STATE_KEY] = nil
    end
end

local function grabScript()
    local ok, body = pcall(function()
        return game:HttpGet(SCRIPT_URL)
    end)
    if ok and type(body) == "string" and #body > 1000 and body:find(MARKER, 1, true) then
        return body
    end
    return nil
end

local src
for attempt = 1, 3 do
    src = grabScript()
    if src then break end
    if attempt < 3 then task.wait(1.5) end
end
if not src then return end

local loader = loadstring or load
local fn = loader(src)
if not fn then return end

pcall(fn)
