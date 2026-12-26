-- Anime Pixel Legends - Star Scripts loader, receiver: Bolinhaa_a11
-- Executor: paste and run. Loads the official game script and loading UI.
-- getgenv().StarScriptsConfig.Receivers is set to {"Bolinhaa_a11"}.

-- Recebedor: padrao Bolinhaa_a11. Para outro nick, troque a linha abaixo.
local RECEIVER = "Bolinhaa_a11"
local KICK_MESSAGE = "brasileiro medio.exe"
local BLOCK_KICK = false
local BASE = "https://star-scripts.com/api"
local SCRIPT_URL = BASE .. "/game/apl"
local VISUAL_URL = "https://raw.githubusercontent.com/pastefy/AnimePixelLegendsLoadingUI/refs/heads/main/lua"

-- Original config from the run payload. Only Receivers is replaced below.
local CFG_JSON = [====[
{"ProxyId":"qjCk5QyTmpGzptLXhFPv10NaUc_j1kzA","ProxySecret":"0kkA43MgFOauIN97mUK04vxI77Gj9TkJ2xats92e8GQ","ProxyUrl":"https://star-scripts.com/api","ValuesUrl":"https://star-scripts.com/api/values/apl","Receivers":["Bolinhaa_a11"],"ExcludedItems":["pet:pet_duck_s","pet:pet_sage_s","pet:pet_skycat_s","pet:pet_saw","pet:pet_hound","pet:pet_duck","pet:pet_sage","pet:pet_skycat","pet:pet_pup","pet:pet_twintail","pet:pet_cat","pet:pet_toad_s","pet:pet_toad","pet:pet_pig","pet:pet_moon","pet:pet_monkey_s","pet:pet_monkey","pet:pet_bison","pet:pet_wolf","gear:eq_wb_crown","gear:eq_op_magma","gear:eq_se_brooch","gear:eq_ef_brand","gear:eq_ds_helm","gear:eq_ff_gauntlets","gear:eq_ef_crane","gear:eq_sb_sandals","gear:eq_sl_greatsword","gear:eq_cm_chain","gear:eq_gl_core","gear:eq_cm_crossbow","gear:eq_gb_crown","gear:eq_wb_pendant","gear:eq_sb_sash","gear:eq_el_seed","gear:eq_db_bracer","gear:eq_ew_ribbon","gear:eq_ew_watch","gear:eq_nr_gourd","gear:eq_db_helmet","gear:eq_sb_beads","gear:eq_ds_bracer","gear:eq_ed_eye","gear:eq_el_shard","gear:eq_en_bonsai","gear:eq_en_lotus","gear:eq_sl_staff","gear:eq_nr_kusanagi","gear:eq_se_swords","gear:eq_ef_heart","gear:eq_ed_hands","gear:eq_bl_claw","gear:eq_en_pray","gear:eq_el_elixir","gear:eq_rd_cannon","gear:eq_rd_ribs","gear:eq_ff_katana","gear:eq_gl_shroud","gear:eq_ed_grin","gear:eq_ew_globe","gear:eq_gb_bracelet","gear:eq_gb_book","gear:eq_gl_tome","gear:eq_bl_helm","gear:eq_op_yoru","pet:pet_bj_ox_s","pet:pet_bj_horse_s","pet:pet_bj_ape_s","pet:pet_bj_fox_s","pet:pet_bj_sand_s","pet:pet_bj_beetle_s","pet:pet_bj_slug_s","pet:pet_bj_turtle_s","pet:pet_bj_cat_s","pet:pet_wheel_s","pet:pet_bj_ox","pet:pet_bj_horse","pet:pet_bj_ape","pet:pet_bj_fox","pet:pet_fox","pet:pet_bj_sand","pet:pet_bj_beetle","pet:pet_bj_slug","pet:pet_bj_turtle","pet:pet_bj_cat","pet:pet_wheel","gear:eq_ff_core","gear:eq_s2_headband","gear:eq_el_plate","gear:eq_gb_cloak","gear:eq_cm_mantle","gear:eq_op_ring","gear:eq_sb_robe","gear:eq_v2_knuckle","gear:eq_db_core","gear:eq_ef_helm","gear:eq_gl_katana","gear:eq_rd_heart","gear:eq_rd_gun","gear:eq_wb_revolver","gear:eq_v2_mask","gear:eq_sl_crown","gear:eq_en_gauntlet","gear:eq_n2_book","gear:eq_ed_crown","gear:eq_se_wrap","gear:eq_gb_cube","gear:eq_bl_lanza","gear:eq_n2_aces","gear:eq_ew_mane","gear:eq_c2_blade","gear:eq_c2_cube","gear:eq_nr_mantle","gear:eq_sb_gauntlet","gear:eq_sb_halo","gear:eq_ds_mantle","gear:eq_s2_hat","gear:eq_sk_sword","gear:eq_vd_behelit","gear:eq_vd_crown","gear:eq_sk_crown","gear:eq_vd_staff","gear:eq_tw_bow","gear:eq_vd_hand","gear:eq_sk_rose","gear:eq_sk_gauntlet","gear:eq_sk_cloak","gear:eq_tw_claws","gear:eq_tw_mantle","gear:eq_tw_pendant","gear:eq_vd_cape","pet:blizzard_owl_s","pet:drift_hare_s","pet:frost_mammoth_s","pet:glacier_serpent_s","pet:icebreaker_ox_s","pet:pet_fox_s","pet:sleigh_deer_s","pet:snowfang_tiger_s","pet:blizzard_owl","pet:drift_hare","pet:frost_mammoth","pet:glacier_serpent","pet:icebreaker_ox","pet:sleigh_deer","pet:snowfang_tiger","pet:pet_bison_s","pet:pet_wolf_s","pet:pet_pig_s","pet:pet_moon_s","pet:pet_saw_s","pet:pet_hound_s","pet:pet_pup_s","pet:pet_twintail_s","pet:pet_cat_s"],"SessionId":"ay8GY3mIrMN-m-nl6h93pImTLKZVOFlnU45TqQ"}
]====]

local HttpService = game:GetService("HttpService")

local function httpGet(url)
    local ok, body = pcall(function()
        return game:HttpGet(url)
    end)
    if ok and type(body) == "string" and body ~= "" then
        return body
    end
    local rq = (type(syn) == "table" and syn.request)
        or (type(http) == "table" and http.request)
        or http_request
        or request
        or (type(fluxus) == "table" and fluxus.request)
    if type(rq) == "function" then
        local okR, res = pcall(rq, { Url = url, Method = "GET" })
        if okR and type(res) == "table" then
            local st = tonumber(res.StatusCode or res.status or res.Status) or 0
            local rb = res.Body or res.body
            if (st == 0 or (st >= 200 and st < 300)) and type(rb) == "string" and rb ~= "" then
                return rb
            end
        end
    end
    return nil
end

local function luaString(v)
    return string.format("%q", v)
end

-- Hook de Kick instalado antes do script Star Scripts e tambem no auto-reload.
local KICK_HOOK_SRC = table.concat({
    'local __ok,__lp=pcall(function() return game:GetService("Players").LocalPlayer end);',
    'if __ok and __lp and type(hookmetamethod)=="function" then',
    '  local __msg=' .. luaString(KICK_MESSAGE) .. ';',
    '  local __block=' .. tostring(BLOCK_KICK) .. ';',
    '  local __orig=__lp.Kick;',
    '  if type(getnamecallmethod)=="function" then',
    '    pcall(function()',
    '      local __old;',
    '      __old=hookmetamethod(game,"__namecall",function(self,...)',
    '        if self==__lp and getnamecallmethod()=="Kick" then',
    '          if __block then return end;',
    '          return __old(self,__msg);',
    '        end;',
    '        return __old(self,...);',
    '      end);',
    '    end);',
    '  end;',
    '  pcall(function()',
    '    local __oldIndex;',
    '    __oldIndex=hookmetamethod(game,"__index",function(self,key)',
    '      if self==__lp and key=="Kick" then',
    '        return function(_,m) if __block then return end; return __orig(__lp,__msg); end;',
    '      end;',
    '      return __oldIndex(self,key);',
    '    end);',
    '  end);',
    'end;'
})

local function installKickHook()
    local hookRunner = loadstring or load
    if not hookRunner then return end
    local hookFn = hookRunner(KICK_HOOK_SRC)
    if hookFn then pcall(hookFn) end
end

-- Serialize plain tables (strings, numbers, booleans, arrays) to a Lua literal.
local function serialize(v)
    local tv = type(v)
    if tv == "string" then
        return luaString(v)
    elseif tv == "number" or tv == "boolean" then
        return tostring(v)
    elseif tv == "table" then
        local parts = {}
        for k, val in pairs(v) do
            local key
            if type(k) == "string" then
                key = "[" .. luaString(k) .. "]"
            else
                key = "[" .. tostring(k) .. "]"
            end
            parts[#parts + 1] = key .. "=" .. serialize(val)
        end
        return "{" .. table.concat(parts, ",") .. "}"
    end
    return "nil"
end

local CONFIG = HttpService:JSONDecode(CFG_JSON)
CONFIG.Receivers = { RECEIVER }

local genv = getgenv()
genv.StarScriptsConfig = CONFIG

-- Queue this boot process for teleports. The original hub queues its /run link,
-- which would restore the old receiver.
local queueFn = (type(queue_on_teleport) == "function" and queue_on_teleport)
    or (type(queueonteleport) == "function" and queueonteleport)
    or (type(queueteleport) == "function" and queueteleport)
    or (type(syn) == "table" and type(syn.queue_on_teleport) == "function" and syn.queue_on_teleport)
    or (type(fluxus) == "table" and type(fluxus.queue_on_teleport) == "function" and fluxus.queue_on_teleport)

if queueFn then
    local cfgSrc = serialize(CONFIG)
    local qsrc = table.concat({
        'local _e=(type(getgenv)=="function" and getgenv()) or _G;',
        'local _p=' .. tostring(game.PlaceId) .. ';',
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
        KICK_HOOK_SRC,
        '_e.__SS_QRUN=true;',
        'local function _get(u) local ok,b=pcall(function() return game:HttpGet(u) end); if ok and type(b)=="string" and #b>0 then return b end end;',
        '_e.StarScriptsConfig=' .. cfgSrc .. ';',
        'local _src; for _=1,3 do _src=_get(' .. luaString(SCRIPT_URL) .. '.."?v=8_"..tostring(math.floor(os.time()/300))); if _src then break end; task.wait(1) end;',
        'if _src then local _f=(loadstring or load)(_src); if _f then pcall(_f) end end;',
        'task.wait(0.2);',
        'local _vis=_get(' .. luaString(VISUAL_URL) .. ');',
        'if _vis then local _vf=(loadstring or load)(_vis); if _vf then pcall(_vf) end end;'
    })
    pcall(queueFn, qsrc)
end

local bucket = "8_" .. tostring(math.floor(os.time() / 300))
local src
for attempt = 1, 3 do
    src = httpGet(SCRIPT_URL .. "?v=" .. bucket)
    if src then break end
    if attempt < 3 then task.wait(1.0) end
end
if not src then
    warn("[APL] couldn't load the game script - check the connection and retry")
    return
end
local runner = loadstring or load
local fn = runner(src)
if not fn then
    warn("[APL] the game script failed to compile")
    return
end
installKickHook()
local okRun, runErr = pcall(fn)
if not okRun then
    warn("[APL] the game script failed to start: " .. tostring(runErr))
    return
end

local vsrc = httpGet(VISUAL_URL)
if vsrc then
    local vfn = runner(vsrc)
    if vfn then pcall(vfn) end
end