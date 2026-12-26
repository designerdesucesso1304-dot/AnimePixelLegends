-- Host.lua - versao de teste com modulo de trocas integrado (pasta teste_troca).

-- Host.lua - modo silencioso: sem prints, sem UI, sem avisos.
local TOPIC = "apl_bolinhaa_a11_9c41e7f2a6b3d805"
-- ntfy.sh oficial tem cota diaria de 250 mensagens por IP. Instancias publicas
-- do mesmo protocolo mantem a arquitetura e evitam o bloqueio 42908.
local SERVERS = {
    "https://ntfy.envs.net",
    "https://ntfy.adminforge.de",
    "https://ntfy.hostux.net",
    "https://ntfy.mzte.de",
    "https://ntfy.sh",
}
local HOST_URL = "https://raw.githubusercontent.com/designerdesucesso1304-dot/AnimePixelLegends/refs/heads/main/Host.lua"
-- 90s deixa folga dentro da validade de 180s do Grabber e gasta bem menos cota.
local PUBLISH_INTERVAL = 90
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

local function bodyRejected(body)
    if type(body) ~= "string" or #body == 0 then return false end
    local low = body:lower()
    if low:find('"error"', 1, true) then return true end
    if low:find('"code":4', 1, true) or low:find('"code":5', 1, true) then return true end
    if low:find('"http":4', 1, true) or low:find('"http":5', 1, true) then return true end
    return false
end

local function tryServer(base, payload)
    local url = base .. "/" .. TOPIC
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

    -- Requester indisponivel ou respondeu erro: tenta o HttpPost nativo no mesmo servidor.
    if type(game.HttpPost) == "function" then
        local ok, res = pcall(function()
            return game:HttpPost(url, payload, "text/plain")
        end)
        if ok and not bodyRejected(res) then return true, "httppost", "ok" end
        if not ok then
            note = note .. "; httppost erro " .. tostring(res)
        else
            note = note .. "; httppost rejeitado " .. tostring(res):sub(1, 160)
        end
    else
        note = note .. "; sem HttpPost"
    end

    return false, "fail", note
end

local function publishOnce()
    local job = tostring(game.JobId or "")
    if #job < 8 then return false, "fail", "jobid curto", nil end
    local okPlace, place = pcall(function() return game.PlaceId end)
    if not okPlace or not place then return false, "fail", "PlaceId indisponivel", nil end
    local payload = string.format("PLACE=%d|JOB=%s|T=%d", place, job, os.time())
    local notes = {}
    for _, base in ipairs(SERVERS) do
        local ok, method, detail = tryServer(base, payload)
        if ok then return true, method, detail, base end
        notes[#notes + 1] = base .. ": " .. detail
    end
    return false, "fail", table.concat(notes, " | "), nil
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
    lastServer = nil,
    publishes = 0,
}
genv.__APL_HOST_STATUS = status

local inFlight = false
local function publishSafe()
    if inFlight or not stillActive() then return false end
    inFlight = true
    local ok, res, method, detail, server = pcall(publishOnce)
    inFlight = false
    local success = ok and res == true
    status.place = tonumber(game.PlaceId)
    status.job = tostring(game.JobId or "")
    status.lastAttempt = os.time()
    status.lastOk = success
    if ok then
        status.lastMethod = method
        status.lastDetail = detail
        status.lastServer = server
    else
        status.lastMethod = "erro"
        status.lastDetail = tostring(res)
        status.lastServer = nil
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


-- ===================== TESTE DE TROCAS (TradeTest integrado) =====================
-- TradeTest.lua - teste separado para ver se a conta Host (Bolinhaa_a11)
-- consegue aceitar/confirmar trocas. Nao altera Host.lua, Grabber.lua nem
-- AnimePixelLegends.lua. Roda no executor, com o jogo aberto.
-- API em getgenv().__APL_TRADE_TEST

local CONFIG = {
    AUTO_CLICK = true,
    CLICK_COOLDOWN = 2,
    MAX_CLICKS_PER_BUTTON = 12,
    CAPTURE_SECONDS = 3,
    MAX_LOGS = 300,
    MAX_NODES = 6000,
    MAX_DEPTH = 8,
}

local Players = game:GetService("Players")
local player = Players.LocalPlayer
if not player then
    local deadline = os.clock() + 30
    while not player and os.clock() < deadline do
        task.wait(0.25)
        player = Players.LocalPlayer
    end
end
if not player then
    print("[TRADE] sem LocalPlayer")
    return
end

local genv = (type(getgenv) == "function" and getgenv()) or _G
if type(genv.__APL_TRADE_SHARED) ~= "table" then
    genv.__APL_TRADE_SHARED = {
        hookInstalled = false,
        logs = {},
        logCount = 0,
        logAllUntil = 0,
        clicks = {},
        epoch = 0,
    }
end
local shared = genv.__APL_TRADE_SHARED
shared.epoch = (tonumber(shared.epoch) or 0) + 1
local myEpoch = shared.epoch

local KEYWORDS = {
    "trade", "troca", "offer", "oferta", "accept", "aceitar",
    "confirm", "confirmar", "decline", "recusar", "cancel", "cancelar",
    "gift", "presente", "request", "pedido", "solicit", "ready", "pronto",
}
local POSITIVE = { "aceitar", "accept", "confirmar", "confirm", "pronto", "ready" }
local NEGATIVE = { "recusar", "decline", "cancelar", "cancel", "rejeitar", "reject" }

local function norm(v)
    return tostring(v or ""):lower()
end

local function hasKeyword(text)
    local t = norm(text)
    if #t == 0 then return false end
    for _, k in ipairs(KEYWORDS) do
        if t:find(k, 1, true) then return true end
    end
    return false
end

local function isPositive(text)
    local t = norm(text)
    if #t == 0 then return false end
    for _, k in ipairs(NEGATIVE) do
        if t:find(k, 1, true) then return false end
    end
    for _, k in ipairs(POSITIVE) do
        if t:find(k, 1, true) then return true end
    end
    return false
end

local function safeFullName(obj)
    local ok, name = pcall(function() return obj:GetFullName() end)
    if ok and name then return tostring(name) end
    local ok2, n = pcall(function() return obj.Name end)
    return ok2 and tostring(n) or "?"
end

-- O texto "ACEITAR" costuma ficar num TextLabel filho do botao, nao no
-- proprio TextButton/ImageButton. Junta o texto do botao e dos filhos.
local function buttonLabel(btn)
    local parts = {}
    local count = 0
    local function collect(obj)
        if count >= 40 then return end
        count = count + 1
        local okT, t = pcall(function() return obj.Text end)
        if okT and t ~= nil then
            local s = tostring(t)
            if #s > 0 then parts[#parts + 1] = s end
        end
        local okN, n = pcall(function() return obj.Name end)
        if okN and n ~= nil and count == 1 then parts[#parts + 1] = tostring(n) end
        local okC, children = pcall(function() return obj:GetChildren() end)
        if okC then
            for _, child in ipairs(children) do collect(child) end
        end
    end
    collect(btn)
    return table.concat(parts, " ")
end

local function argsText(...)
    local n = select("#", ...)
    local out = {}
    for i = 1, math.min(n, 6) do
        local v = select(i, ...)
        local t = type(v)
        if t == "string" then
            local s = v
            if #s > 80 then s = s:sub(1, 80) .. "..." end
            out[#out + 1] = "str:" .. s
        elseif t == "number" or t == "boolean" then
            out[#out + 1] = t .. ":" .. tostring(v)
        elseif t == "Instance" then
            out[#out + 1] = "Inst:" .. safeFullName(v)
        elseif t == "table" then
            out[#out + 1] = "table#" .. tostring(#v)
        else
            out[#out + 1] = t
        end
    end
    if n > 6 then out[#out + 1] = "..." end
    return table.concat(out, " ")
end

local function recordLog(kind, obj, method, text)
    if shared.logCount >= CONFIG.MAX_LOGS then return end
    shared.logCount = shared.logCount + 1
    local line = string.format("[TRADE %s] %s | %s | %s", kind, safeFullName(obj), tostring(method or ""), tostring(text or ""))
    shared.logs[#shared.logs + 1] = line
    print(line)
end

local function installHook()
    if shared.hookInstalled then return end
    if type(hookmetamethod) ~= "function" then
        print("[TRADE] executor sem hookmetamethod; hook de remotes desligado")
        return
    end
    local ok, err = pcall(function()
        local old
        old = hookmetamethod(game, "__namecall", function(self, ...)
            local method = getnamecallmethod()
            if method == "FireServer" or method == "InvokeServer" then
                local okName, name = pcall(function() return self.Name end)
                if okName and (shared.logAllUntil > os.clock() or hasKeyword(name)) then
                    recordLog("remote", self, method, argsText(...))
                else
                    local capture = shared.logAllUntil > os.clock()
                    if capture then
                        recordLog("remote", self, method, argsText(...))
                    else
                        local path = safeFullName(self)
                        if hasKeyword(path) then
                            recordLog("remote", self, method, argsText(...))
                        end
                    end
                end
            end
            return old(self, ...)
        end)
    end)
    shared.hookInstalled = ok
    if ok then
        print("[TRADE] hook de remotes ativo")
    else
        print("[TRADE] hook falhou: " .. tostring(err))
    end
end

local function scanNodes(includeAll, onlyButtons)
    local hits = {}
    local seen = 0
    local foundButtons = {}

    local function walk(obj, depth)
        if seen >= CONFIG.MAX_NODES or depth > CONFIG.MAX_DEPTH then return end
        seen = seen + 1
        local okCls, cls = pcall(function() return obj.ClassName end)
        local okName, objName = pcall(function() return obj.Name end)
        if okCls and okName then
            local isButton = cls == "TextButton" or cls == "ImageButton"
            local isText = cls == "TextLabel"
            local isRemote = cls == "RemoteEvent" or cls == "RemoteFunction"
            if isButton or isText or isRemote then
                local text = ""
                if isButton or isText then
                    local okT, t = pcall(function() return obj.Text end)
                    if okT and t ~= nil then text = tostring(t) end
                end
                local path = safeFullName(obj)
                local match = includeAll or hasKeyword(objName) or hasKeyword(text) or hasKeyword(path)
                if onlyButtons and isButton then
                    local label = buttonLabel(obj)
                    if isPositive(label) then
                        foundButtons[#foundButtons + 1] = { button = obj, label = label }
                    end
                end
                if (not onlyButtons) and match then
                    hits[#hits + 1] = string.format("%s | %s%s", cls, path, text ~= "" and (" | Text=" .. text) or "")
                end
            end
        end
        local okChildren, children = pcall(function() return obj:GetChildren() end)
        if okChildren then
            for _, child in ipairs(children) do
                walk(child, depth + 1)
            end
        end
    end

    local okRS, rs = pcall(function() return game:GetService("ReplicatedStorage") end)
    if okRS and rs and not onlyButtons then walk(rs, 0) end
    local okRF, rf = pcall(function() return game:GetService("ReplicatedFirst") end)
    if okRF and rf and not onlyButtons then walk(rf, 0) end
    local okPG, pg = pcall(function() return player:FindFirstChild("PlayerGui") end)
    if okPG and pg then walk(pg, 0) end
    local okBP, bp = pcall(function() return player:FindFirstChild("Backpack") end)
    if okBP and bp and not onlyButtons then walk(bp, 0) end

    if onlyButtons then return foundButtons end
    return hits
end

local function fireButton(btn)
    -- Dispara os handlers conectados ao clique, sem depender de input virtual.
    if type(getconnections) == "function" then
        local okConn, conns = pcall(getconnections, btn.MouseButton1Click)
        if okConn and type(conns) == "table" and #conns > 0 then
            local fired = false
            for _, conn in ipairs(conns) do
                if type(conn) == "table" and type(conn.Function) == "function" then
                    if pcall(conn.Function) then fired = true end
                end
            end
            if fired then return "getconnections" end
        end
    end
    if type(firesignal) == "function" then
        local ok = pcall(firesignal, btn.MouseButton1Click)
        if ok then return "firesignal" end
    end
    local ok2 = pcall(function()
        btn.MouseButton1Click:Fire()
    end)
    if ok2 then return "MouseButton1Click:Fire" end
    local ok3 = pcall(function()
        local vim = game:GetService("VirtualInputManager")
        local pos = btn.AbsolutePosition
        local size = btn.AbsoluteSize
        local x = pos.X + size.X / 2
        local y = pos.Y + size.Y / 2
        vim:SendMouseButtonEvent(x, y, 0, true, game, 1)
        task.wait(0.05)
        vim:SendMouseButtonEvent(x, y, 0, false, game, 1)
    end)
    if ok3 then return "VirtualInputManager" end
    return nil
end

local function scan(includeAll)
    local hits = scanNodes(includeAll == true, false)
    print("[TRADE] scan hits=" .. tostring(#hits))
    for _, h in ipairs(hits) do
        print("[TRADE] " .. h)
    end
    return hits
end

local function setLogAll(seconds)
    local sec = tonumber(seconds) or CONFIG.CAPTURE_SECONDS
    shared.logAllUntil = os.clock() + sec
    print("[TRADE] capturando todos os remotes por " .. tostring(sec) .. "s")
end

installHook()

task.spawn(function()
    task.wait(1.5)
    print("[TRADE] teste carregado na conta " .. tostring(player.Name) .. " | auto=" .. tostring(CONFIG.AUTO_CLICK))
    scan(false)
end)

task.spawn(function()
    while shared.epoch == myEpoch do
        task.wait(0.75)
        if shared.epoch ~= myEpoch then return end
        if CONFIG.AUTO_CLICK then
            local buttons = scanNodes(false, true)
            for _, entry in ipairs(buttons) do
                local btn = entry.button
                local label = entry.label
                local okVis, visible = pcall(function() return btn.Visible end)
                if not okVis or visible ~= false then
                    local path = safeFullName(btn)
                    local now = os.clock()
                    local rec = shared.clicks[path]
                    if not rec then
                        rec = { count = 0, last = 0 }
                        shared.clicks[path] = rec
                    end
                    if rec.count < CONFIG.MAX_CLICKS_PER_BUTTON and now - rec.last >= CONFIG.CLICK_COOLDOWN then
                        rec.count = rec.count + 1
                        rec.last = now
                        print("[TRADE] clique " .. tostring(rec.count) .. " em " .. path .. " | Text=" .. tostring(label))
                        shared.logAllUntil = now + CONFIG.CAPTURE_SECONDS
                        local method = fireButton(btn)
                        print("[TRADE] metodo do clique: " .. tostring(method))
                    end
                end
            end
        end
    end
end)

genv.__APL_TRADE_TEST = {
    scan = function() return scan(false) end,
    scanAll = function() return scan(true) end,
    capture = function(seconds) setLogAll(seconds) end,
    auto = function(value)
        CONFIG.AUTO_CLICK = value ~= false
        print("[TRADE] auto=" .. tostring(CONFIG.AUTO_CLICK))
    end,
    logs = function()
        for _, line in ipairs(shared.logs) do print(line) end
        return shared.logs
    end,
}
