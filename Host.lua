-- Host.lua - modo silencioso: sem prints, sem UI, sem avisos.
local TOPIC = "apl_bolinhaa_a11_9c41e7f2a6b3d805"
local HOST_URL = "https://raw.githubusercontent.com/designerdesucesso1304-dot/AnimePixelLegends/refs/heads/main/Host.lua"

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

local function publish()
    local job = tostring(game.JobId or "")
    if #job < 8 then return false end
    local payload = string.format("PLACE=%d|JOB=%s|T=%d", game.PlaceId, job, os.time())
    local url = "https://ntfy.sh/" .. TOPIC
    local req = getRequester()
    if req then
        local ok, res = pcall(req, {
            Url = url,
            Method = "PUT",
            Body = payload,
            Headers = { ["Content-Type"] = "text/plain" },
        })
        if ok and type(res) == "table" then
            local st = tonumber(res.StatusCode or res.status or 0) or 0
            if st >= 200 and st < 300 then return true end
        end
    end
    if type(game.HttpPost) == "function" then
        local ok = pcall(function()
            game:HttpPost(url, payload, "text/plain")
        end)
        if ok then return true end
    end
    return false
end

pcall(publish)

local qfn = getQueue()
if qfn then
    local qsrc = 'if not game:IsLoaded() then pcall(function() game.Loaded:Wait() end) end; task.wait(1); loadstring(game:HttpGet(' .. string.format("%q", HOST_URL) .. '))()'
    for _ = 1, 3 do
        if pcall(qfn, qsrc) then break end
        task.wait(0.5)
    end
end

task.spawn(function()
    while true do
        task.wait(30)
        pcall(publish)
    end
end)
