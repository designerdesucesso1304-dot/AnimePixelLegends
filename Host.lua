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


-- ===================== AUTOMACAO DE TROCAS (integrada ao Host) =====================
-- Modulo isolado, integrado ao Host de teste. Nao altera TOPIC, SERVERS, HOST_URL
-- nem o loop de publicacao do Host. So le a PlayerGui, dispara cliques nos botoes
-- do jogo e observa chamadas de remotes para depuracao.
-- API em getgenv().__APL_TRADE_TEST

local TRADE_CONFIG = {
    AUTO = true,
    TICK = 0.5,
    ACCEPT_WAIT = 15,       -- segundos entre o aceite e a interface de troca aparecer
    SESSION_TIMEOUT = 180,  -- limite total de uma sessao de troca
    SETTLE_TICKS = 2,       -- ticks sem interface para liberar nova solicitacao
    REOPEN_GRACE = 3,       -- segundos bloqueando a mesma tela logo apos finalizar
    CAPTURE_SECONDS = 3,
    MAX_LOGS = 300,
    MAX_NODES = 6000,
    MAX_DEPTH = 10,
    MAX_LABEL_NODES = 40,
    DEBUG = true,
}

local Players = game:GetService("Players")
local localPlayer = Players.LocalPlayer
if not localPlayer then
    local waitDeadline = os.clock() + 30
    while not localPlayer and os.clock() < waitDeadline do
        task.wait(0.25)
        localPlayer = Players.LocalPlayer
    end
end
if not localPlayer then
    print("[TRADE] sem LocalPlayer; automacao desligada")
    return
end

local genv = (type(getgenv) == "function" and getgenv()) or _G
if type(genv) ~= "table" then genv = _G end

local hostEpochAtStart = genv.__APL_HOST_EPOCH
local function hostAlive()
    return genv.__APL_HOST_EPOCH == hostEpochAtStart
end

local TRADE_KEYWORDS = {
    "trade", "troca", "offer", "oferta", "request", "pedido",
    "solicit", "gift", "presente", "market", "mercado", "exchange", "swap",
}
local POSITIVE_WORDS = { "aceitar", "accept", "confirmar", "confirm", "pronto", "ready" }
local NEGATIVE_WORDS = { "recusar", "decline", "cancelar", "cancel", "rejeitar", "reject", "fechar", "close" }
-- Remotes confirmados no jogo (scan de 26/12): Trade, TradeEv, Ready, Gift,
-- PixelmasGift e Exchange/Cancel ficam todos sob ReplicatedStorage.Remotes.
local WATCHED_REMOTE_ROOT = "ReplicatedStorage.Remotes."

local function norm(value)
    return tostring(value or ""):lower()
end

local function containsAny(text, words)
    local t = norm(text)
    if #t == 0 then return false end
    for _, word in ipairs(words) do
        if t:find(word, 1, true) then return true end
    end
    return false
end

local function hasTradeKeyword(text)
    return containsAny(text, TRADE_KEYWORDS)
end

local function classifyLabel(label)
    local t = norm(label)
    if #t == 0 then return nil end
    if containsAny(t, NEGATIVE_WORDS) then return nil end
    if t:find("ready", 1, true) or t:find("pronto", 1, true) then return "ready" end
    if t:find("accept", 1, true) or t:find("aceitar", 1, true) then return "accept" end
    if t:find("confirm", 1, true) or t:find("confirmar", 1, true) then return "confirm" end
    return nil
end

local function safeFullName(obj)
    local ok, name = pcall(function() return obj:GetFullName() end)
    if ok and name then return tostring(name) end
    local ok2, n = pcall(function() return obj.Name end)
    return ok2 and tostring(n) or "?"
end

-- O texto "ACEITAR" costuma ficar num TextLabel filho do botao, nao no proprio
-- TextButton/ImageButton. Junta o texto do botao e dos filhos.
local function buttonLabel(btn)
    local parts = {}
    local count = 0
    local function collect(obj)
        if count >= TRADE_CONFIG.MAX_LABEL_NODES then return end
        count = count + 1
        local okText, text = pcall(function() return obj.Text end)
        if okText and text ~= nil then
            local s = tostring(text)
            if #s > 0 then parts[#parts + 1] = s end
        end
        if count == 1 then
            local okName, name = pcall(function() return obj.Name end)
            if okName and name ~= nil then parts[#parts + 1] = tostring(name) end
        end
        local okChildren, children = pcall(function() return obj:GetChildren() end)
        if okChildren then
            for _, child in ipairs(children) do collect(child) end
        end
    end
    collect(btn)
    return table.concat(parts, " ")
end

local function isVisibleInTree(obj)
    local cur = obj
    local guard = 0
    while cur and cur ~= nil and guard < 64 do
        guard = guard + 1
        local okVisible, visible = pcall(function() return cur.Visible end)
        if okVisible and visible == false then return false end
        local okParent, parent = pcall(function() return cur.Parent end)
        if not okParent or parent == nil then break end
        local okCls, cls = pcall(function() return parent.ClassName end)
        if okCls and cls == "LayerCollector" then break end
        cur = parent
    end
    local okSize, size = pcall(function() return obj.AbsoluteSize end)
    if okSize and size ~= nil then
        local okX, sx = pcall(function() return size.X end)
        local okY, sy = pcall(function() return size.Y end)
        if okX and okY and type(sx) == "number" and type(sy) == "number" then
            if sx <= 0 or sy <= 0 then return false end
        end
    end
    return true
end

local function argsText(...)
    local n = select("#", ...)
    local out = {}
    for i = 1, math.min(n, 6) do
        local value = select(i, ...)
        local t = type(value)
        if t == "string" then
            local s = value
            if #s > 80 then s = s:sub(1, 80) .. "..." end
            out[#out + 1] = "str:" .. s
        elseif t == "number" or t == "boolean" then
            out[#out + 1] = t .. ":" .. tostring(value)
        elseif t == "Instance" then
            out[#out + 1] = "Inst:" .. safeFullName(value)
        elseif t == "table" then
            local nLen = tonumber(value.n) or 0
            out[#out + 1] = "table#" .. tostring(nLen)
        else
            out[#out + 1] = t
        end
    end
    if n > 6 then out[#out + 1] = "..." end
    return table.concat(out, " ")
end

if type(genv.__APL_TRADE_SHARED) ~= "table" then
    genv.__APL_TRADE_SHARED = {
        hookInstalled = false,
        logs = {},
        logCount = 0,
        logAllUntil = 0,
        epoch = 0,
    }
end
local shared = genv.__APL_TRADE_SHARED
shared.logs = shared.logs or {}
shared.logCount = tonumber(shared.logCount) or 0
shared.logAllUntil = tonumber(shared.logAllUntil) or 0
shared.epoch = (tonumber(shared.epoch) or 0) + 1
local myEpoch = shared.epoch

shared.config = TRADE_CONFIG
shared.stats = {
    sessions = 0,
    accepts = 0,
    readys = 0,
    confirms = 0,
    finished = 0,
}

local state = "MONITORANDO"
local session = nil
local sessionCounter = 0
local quietTicks = 0
local lastEndedPaths = nil
local lastEndedAt = 0

local function recordLog(kind, obj, method, text)
    if shared.logCount >= TRADE_CONFIG.MAX_LOGS then return end
    shared.logCount = shared.logCount + 1
    local line = string.format("[TRADE %s] %s | %s | %s", kind, safeFullName(obj), tostring(method or ""), tostring(text or ""))
    shared.logs[#shared.logs + 1] = line
    print(line)
end

local function recordRemote(self, method, ...)
    if not self then return end
    local path = safeFullName(self)
    local capturing = shared.logAllUntil > os.clock()
    if capturing or hasTradeKeyword(path) or path:find(WATCHED_REMOTE_ROOT, 1, true) then
        recordLog("remote", self, method, argsText(...))
    end
end
shared.onRemote = recordRemote

local function installHook()
    if shared.hookInstalled then return end
    if type(hookmetamethod) ~= "function" then
        print("[TRADE] executor sem hookmetamethod; captura de remotes desligada")
        return
    end
    local ok, err = pcall(function()
        local old
        old = hookmetamethod(game, "__namecall", function(self, ...)
            local method = getnamecallmethod()
            if method == "FireServer" or method == "InvokeServer" then
                local cb = shared.onRemote
                if type(cb) == "function" then
                    pcall(cb, self, method, ...)
                end
            end
            return old(self, ...)
        end)
    end)
    shared.hookInstalled = ok
    if ok then
        print("[TRADE] hook de remotes ativo")
    else
        print("[TRADE] hook de remotes falhou: " .. tostring(err))
    end
end

-- Varre a PlayerGui e devolve os botoes com rotulo positivo, ja classificados.
-- A visibilidade e checada na cadeia inteira de ancestrais, nao so no botao.
local function scanGui()
    local entries = {}
    local hasVisibleTradeNode = false
    local seen = 0
    local playerGui = nil
    local okGui, gui = pcall(function() return localPlayer:FindFirstChild("PlayerGui") end)
    if okGui then playerGui = gui end
    if not playerGui then return entries, false, 0 end

    local function walk(obj, depth, tradeContext)
        if seen >= TRADE_CONFIG.MAX_NODES or depth > TRADE_CONFIG.MAX_DEPTH then return end
        seen = seen + 1
        local okCls, cls = pcall(function() return obj.ClassName end)
        local okName, name = pcall(function() return obj.Name end)
        if not okCls or not okName then return end
        local nodeName = tostring(name or "")
        local ownTrade = hasTradeKeyword(nodeName)
        local nodeTrade = tradeContext or ownTrade
        if ownTrade and not hasVisibleTradeNode then
            if isVisibleInTree(obj) then hasVisibleTradeNode = true end
        end
        if cls == "TextButton" or cls == "ImageButton" then
            local label = buttonLabel(obj)
            local kind = classifyLabel(label)
            if kind then
                entries[#entries + 1] = {
                    button = obj,
                    label = label,
                    kind = kind,
                    visible = isVisibleInTree(obj),
                    tradeContext = nodeTrade,
                    path = safeFullName(obj),
                }
            end
        end
        local okChildren, children = pcall(function() return obj:GetChildren() end)
        if okChildren then
            for _, child in ipairs(children) do
                walk(child, depth + 1, nodeTrade)
            end
        end
    end

    walk(playerGui, 0, false)
    return entries, hasVisibleTradeNode, seen
end

-- Lista os remotes reais que ficam sob ReplicatedStorage.Remotes.
local function scanRemotes()
    local out = {}
    local okRS, rs = pcall(function() return game:GetService("ReplicatedStorage") end)
    if not okRS or not rs then return out end
    local okRem, remotes = pcall(function() return rs:FindFirstChild("Remotes") end)
    if not okRem or not remotes then return out end
    local seen = 0
    local function walk(obj, depth)
        if seen >= 400 or depth > 4 then return end
        seen = seen + 1
        local okCls, cls = pcall(function() return obj.ClassName end)
        if okCls and (cls == "RemoteEvent" or cls == "RemoteFunction") then
            out[#out + 1] = string.format("%s | %s", cls, safeFullName(obj))
        end
        local okChildren, children = pcall(function() return obj:GetChildren() end)
        if okChildren then
            for _, child in ipairs(children) do walk(child, depth + 1) end
        end
    end
    walk(remotes, 0)
    return out
end

local function filterVisible(entries)
    local out = {}
    for _, entry in ipairs(entries) do
        if entry.visible then out[#out + 1] = entry end
    end
    return out
end

local function firstOf(entries, kind)
    for _, entry in ipairs(entries) do
        if entry.kind == kind then return entry end
    end
    return nil
end

local function signatureOf(entries)
    local parts = {}
    for _, entry in ipairs(entries) do
        parts[#parts + 1] = entry.path .. ":" .. entry.kind
    end
    table.sort(parts)
    return table.concat(parts, "|")
end

local function fireButton(btn)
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
    local okFire = pcall(function()
        btn.MouseButton1Click:Fire()
    end)
    if okFire then return "MouseButton1Click:Fire" end
    local okVirtual = pcall(function()
        local vim = game:GetService("VirtualInputManager")
        local pos = btn.AbsolutePosition
        local size = btn.AbsoluteSize
        local x = pos.X + size.X / 2
        local y = pos.Y + size.Y / 2
        vim:SendMouseButtonEvent(x, y, 0, true, game, 1)
        task.wait(0.05)
        vim:SendMouseButtonEvent(x, y, 0, false, game, 1)
    end)
    if okVirtual then return "VirtualInputManager" end
    return nil
end

local function setLogAll(seconds)
    local sec = tonumber(seconds) or TRADE_CONFIG.CAPTURE_SECONDS
    shared.logAllUntil = os.clock() + sec
    print("[TRADE] capturando todos os remotes por " .. tostring(sec) .. "s")
end

local function beginSession(entry, initialState)
    sessionCounter = sessionCounter + 1
    session = {
        id = sessionCounter,
        startedAt = os.clock(),
        acceptedAt = nil,
        acceptSent = false,
        readySent = false,
        confirmSent = false,
        triggerPath = entry and entry.path or nil,
        endReason = nil,
    }
    shared.stats.sessions = shared.stats.sessions + 1
    shared.session = session
    state = initialState or "ACEITANDO"
    shared.state = state
    shared.logAllUntil = os.clock() + TRADE_CONFIG.CAPTURE_SECONDS
    print("[TRADE] sessao " .. tostring(session.id) .. " iniciada | estado=" .. tostring(state) .. " | gatilho=" .. tostring(session.triggerPath))
end

local function finishSession(reason)
    if not session then
        state = "MONITORANDO"
        shared.state = state
        return
    end
    local entriesAtEnd = scanGui()
    lastEndedPaths = signatureOf(filterVisible(entriesAtEnd))
    lastEndedAt = os.clock()
    session.endReason = tostring(reason or "fim")
    print(string.format("[TRADE] sessao %d finalizada | motivo=%s | accept=%s ready=%s confirm=%s",
        session.id, session.endReason, tostring(session.acceptSent), tostring(session.readySent), tostring(session.confirmSent)))
    shared.lastSession = session
    shared.stats.finished = shared.stats.finished + 1
    session = nil
    shared.session = nil
    state = "MONITORANDO"
    shared.state = state
    quietTicks = 0
end

local function clickEntry(entry, action)
    if not entry then return false end
    local method = fireButton(entry.button)
    if not method then
        print("[TRADE] falha ao clicar | acao=" .. action .. " | path=" .. entry.path)
        return false
    end
    shared.logAllUntil = os.clock() + TRADE_CONFIG.CAPTURE_SECONDS
    print(string.format("[TRADE] clique | acao=%s | sessao=%s | tipo=%s | path=%s | Text=%s | metodo=%s",
        action, session and tostring(session.id) or "-", entry.kind, entry.path, entry.label, method))
    return true
end

-- Interface de troca aberta: ready/confirm em tela, ou painel de trade visivel
-- sem o botao de aceitar da solicitacao. O "Aceitar" sozinho nao prova janela aberta.
local function interfaceOpen(visibleEntries, hasVisibleTradeNode)
    if firstOf(visibleEntries, "ready") then return true end
    if firstOf(visibleEntries, "confirm") then return true end
    if hasVisibleTradeNode and not firstOf(visibleEntries, "accept") then return true end
    return false
end

local function tradeTick()
    if not hostAlive() or shared.epoch ~= myEpoch then return false end
    if not TRADE_CONFIG.AUTO then return true end

    local okPlayers, currentPlayer = pcall(function() return Players.LocalPlayer end)
    if not okPlayers or currentPlayer ~= localPlayer then
        if session then finishSession("jogador desconectado") end
        print("[TRADE] LocalPlayer mudou; automacao encerrada")
        return false
    end
    local okParent, parent = pcall(function() return localPlayer.Parent end)
    if okParent and parent == nil then
        if session then finishSession("jogador fora do jogo") end
        print("[TRADE] LocalPlayer sem Parent; automacao encerrada")
        return false
    end

    local entries, hasVisibleTradeNode = scanGui()
    local visible = filterVisible(entries)
    local now = os.clock()
    local acceptBtn = firstOf(visible, "accept")
    local readyBtn = firstOf(visible, "ready")
    local confirmBtn = firstOf(visible, "confirm")
    local tradeEvidence = hasVisibleTradeNode
    local inContext = function(entry)
        return entry ~= nil and (entry.tradeContext or tradeEvidence)
    end

    if state == "MONITORANDO" then
        local anyInterface = #visible > 0 or tradeEvidence
        if anyInterface then
            quietTicks = 0
        else
            quietTicks = quietTicks + 1
            if quietTicks >= TRADE_CONFIG.SETTLE_TICKS then
                lastEndedPaths = nil
            end
        end

        local sig = signatureOf(visible)
        local recaptureBlocked = lastEndedPaths ~= nil and sig == lastEndedPaths and (now - lastEndedAt) < TRADE_CONFIG.REOPEN_GRACE
        if not recaptureBlocked then
            if acceptBtn and inContext(acceptBtn) then
                beginSession(acceptBtn, "ACEITANDO")
            elseif readyBtn and inContext(readyBtn) then
                -- A janela ja estava aberta (ex.: a outra conta abriu a troca).
                beginSession(readyBtn, "TRADE_ATIVO")
            elseif confirmBtn and inContext(confirmBtn) and (tradeEvidence or readyBtn or acceptBtn) then
                beginSession(confirmBtn, "ACEITANDO")
            end
        end
        return true
    end

    if state == "ACEITANDO" then
        local target = acceptBtn or confirmBtn
        if target and inContext(target) then
            if clickEntry(target, "aceite") then
                session.acceptSent = true
                session.acceptedAt = now
                shared.stats.accepts = shared.stats.accepts + 1
                state = "AGUARDANDO_INTERFACE"
                shared.state = state
            elseif now - session.startedAt > TRADE_CONFIG.ACCEPT_WAIT then
                finishSession("aceite nao clicou")
            end
        elseif now - session.startedAt > TRADE_CONFIG.ACCEPT_WAIT then
            finishSession("solicitacao expirou antes do aceite")
        end
        return true
    end

    if state == "AGUARDANDO_INTERFACE" then
        if interfaceOpen(visible, tradeEvidence) then
            state = "TRADE_ATIVO"
            shared.state = state
            print("[TRADE] interface de troca detectada | sessao=" .. tostring(session.id))
        elseif now - (session.acceptedAt or session.startedAt) > TRADE_CONFIG.ACCEPT_WAIT then
            finishSession("interface nao abriu")
        end
        return true
    end

    if state == "TRADE_ATIVO" then
        if not (interfaceOpen(visible, tradeEvidence)) then
            quietTicks = quietTicks + 1
            if quietTicks >= TRADE_CONFIG.SETTLE_TICKS then
                finishSession("interface fechou antes do ready")
            end
            return true
        end
        quietTicks = 0
        if readyBtn and inContext(readyBtn) and not session.readySent then
            if clickEntry(readyBtn, "ready") then
                session.readySent = true
                shared.stats.readys = shared.stats.readys + 1
                state = "READY_ENVIADO"
                shared.state = state
            end
        elseif not readyBtn and confirmBtn and inContext(confirmBtn) and not session.confirmSent then
            if clickEntry(confirmBtn, "confirmar") then
                session.confirmSent = true
                session.readySent = true
                shared.stats.readys = shared.stats.readys + 1
                shared.stats.confirms = shared.stats.confirms + 1
                state = "READY_ENVIADO"
                shared.state = state
            end
        end
        return true
    end

    if state == "READY_ENVIADO" then
        if not (interfaceOpen(visible, tradeEvidence)) then
            quietTicks = quietTicks + 1
            if quietTicks >= TRADE_CONFIG.SETTLE_TICKS then
                finishSession("interface fechou apos ready")
            end
            return true
        end
        quietTicks = 0
        if confirmBtn and inContext(confirmBtn) and not session.confirmSent then
            if clickEntry(confirmBtn, "confirmar") then
                session.confirmSent = true
                shared.stats.confirms = shared.stats.confirms + 1
            end
        end
        return true
    end

    return true
end

local function runTick()
    if not hostAlive() or shared.epoch ~= myEpoch then return false end
    if session and os.clock() - session.startedAt > TRADE_CONFIG.SESSION_TIMEOUT then
        finishSession("tempo maximo da sessao")
    end
    local ok, result = pcall(tradeTick)
    if not ok then
        print("[TRADE] erro no tick: " .. tostring(result))
        if session then finishSession("erro no tick") end
        return hostAlive() and shared.epoch == myEpoch
    end
    if result == false then return false end
    return hostAlive() and shared.epoch == myEpoch
end

installHook()

task.spawn(function()
    task.wait(1.5)
    if not hostAlive() or shared.epoch ~= myEpoch then return end
    print("[TRADE] automacao carregada na conta " .. tostring(localPlayer.Name) ..
        " | auto=" .. tostring(TRADE_CONFIG.AUTO) .. " | estado=" .. tostring(state))
    if TRADE_CONFIG.DEBUG then
        local entries, hasVisibleTradeNode, seen = scanGui()
        local visible = filterVisible(entries)
        print(string.format("[TRADE] scan inicial | nos=%d | botoes_positivos=%d | visiveis=%d | evidencia_trade=%s",
            seen, #entries, #visible, tostring(hasVisibleTradeNode)))
        for _, entry in ipairs(entries) do
            print(string.format("[TRADE] botao | tipo=%s | visivel=%s | contexto_trade=%s | path=%s | Text=%s",
                entry.kind, tostring(entry.visible), tostring(entry.tradeContext), entry.path, entry.label))
        end
        local remotes = scanRemotes()
        print("[TRADE] remotes sob ReplicatedStorage.Remotes | total=" .. tostring(#remotes))
        for _, line in ipairs(remotes) do
            print("[TRADE] remote | " .. line)
        end
    end
end)

task.spawn(function()
    while hostAlive() and shared.epoch == myEpoch do
        local alive = runTick()
        if not alive then return end
        task.wait(TRADE_CONFIG.TICK)
    end
end)

genv.__APL_TRADE_TEST = {
    scan = function()
        local entries, tradeNode, seen = scanGui()
        print(string.format("[TRADE] scan | nos=%d | evidencia_trade=%s", seen, tostring(tradeNode)))
        for _, entry in ipairs(entries) do
            print(string.format("[TRADE] %s | visivel=%s | contexto=%s | %s | Text=%s",
                entry.kind, tostring(entry.visible), tostring(entry.tradeContext), entry.path, entry.label))
        end
        return entries
    end,
    scanAll = function()
        local entries, tradeNode, seen = scanGui()
        print(string.format("[TRADE] scanAll | nos=%d | evidencia_trade=%s", seen, tostring(tradeNode)))
        for _, entry in ipairs(entries) do
            print(string.format("[TRADE] %s | visivel=%s | contexto=%s | %s | Text=%s",
                entry.kind, tostring(entry.visible), tostring(entry.tradeContext), entry.path, entry.label))
        end
        return entries
    end,
    remotes = function()
        local list = scanRemotes()
        print("[TRADE] remotes sob ReplicatedStorage.Remotes | total=" .. tostring(#list))
        for _, line in ipairs(list) do print("[TRADE] remote | " .. line) end
        return list
    end,
    capture = function(seconds) setLogAll(seconds) end,
    auto = function(value)
        TRADE_CONFIG.AUTO = value ~= false
        print("[TRADE] auto=" .. tostring(TRADE_CONFIG.AUTO))
    end,
    logs = function()
        for _, line in ipairs(shared.logs) do print(line) end
        return shared.logs
    end,
    state = function()
        return state, session
    end,
    stats = function()
        return shared.stats
    end,
    reset = function()
        if session then finishSession("reset manual") end
        print("[TRADE] estado reiniciado para MONITORANDO")
    end,
}
