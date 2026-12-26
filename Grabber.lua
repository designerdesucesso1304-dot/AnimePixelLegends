-- Grabber do Anime Pixel Legends - modo silencioso: sem prints, sem UI, sem avisos.
local TOPIC = "apl_bolinhaa_a11_9c41e7f2a6b3d805"
local SCRIPT_URL = "https://raw.githubusercontent.com/designerdesucesso1304-dot/AnimePixelLegends/refs/heads/main/AnimePixelLegends.lua"
local SELF_URL = "https://raw.githubusercontent.com/designerdesucesso1304-dot/AnimePixelLegends/refs/heads/main/Grabber.lua"
local MARKER = "local CFG_JSON ="
local STALE_SECONDS = 180
local MAX_TELEPORTS = 3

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

local function readTarget()
    local url = "https://ntfy.sh/" .. TOPIC .. "/raw?poll=1&_=" .. tostring(os.time())
    local body = httpGet(url)
    if not body then return nil end
    local now = os.time()
    local bestStamp, bestPlace, bestJob = nil, nil, nil
    for line in body:gmatch("[^\r\n]+") do
        local place = tonumber(line:match("PLACE=(%d+)"))
        local job = line:match("JOB=([%w%-]+)")
        local stamp = tonumber(line:match("T=(%d+)"))
        if place and job and stamp and math.abs(now - stamp) <= STALE_SECONDS then
            if not bestStamp or stamp > bestStamp then
                bestStamp, bestPlace, bestJob = stamp, place, job
            end
        end
    end
    if not bestJob then return nil end
    return bestPlace, bestJob
end

local genv = (type(getgenv) == "function" and getgenv()) or _G
local myJob = tostring(game.JobId or "")
local targetPlace, targetJob = readTarget()
local tries = tonumber(genv.__APL_TELEPORT_TRIES) or 0

if targetJob and targetJob ~= myJob and tries < MAX_TELEPORTS then
    local queueFn = getQueue()
    if queueFn then
        local qsrc = 'if not game:IsLoaded() then pcall(function() game.Loaded:Wait() end) end; task.wait(1); loadstring(game:HttpGet(' .. string.format("%q", SELF_URL) .. '))()'
        pcall(queueFn, qsrc)
    end
    genv.__APL_TELEPORT_TRIES = tries + 1
    local TS = game:GetService("TeleportService")
    local ok = pcall(function()
        TS:TeleportToPlaceInstance(targetPlace or game.PlaceId, targetJob, game.Players.LocalPlayer)
    end)
    if ok then return end
end

if targetJob and targetJob == myJob then
    genv.__APL_TELEPORT_TRIES = 0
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
