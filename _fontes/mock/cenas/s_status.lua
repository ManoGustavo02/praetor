-- status em cima da cabeça: cada caso num jogador
loadstring(PYREAD("../_fontes/mock/base.lua"))()
local P = Praetor
OBS_MODE_NONE = 0
local fn = HOOKS.PostDrawTranslucentRenderables["Praetor.Overhead"]
local POS = { { 330, 470 }, { 960, 470 }, { 1590, 470 }, { 330, 1000 }, { 960, 1000 }, { 1590, 1000 } }
local LIST = {}
for i = 1, 6 do LIST[i] = PLAYERS[i + 1] end LIST[5].alive = true LIST[5].Alive = function() return true end
local n = 0
cam.Start3D2D = function() n = n + 1 local p = POS[n] if p then PY:state(p[1], p[2], 0, 0, SCRW, SCRH, 1, "OH", SCRW, SCRH) end end
cam.End3D2D = function() end
cam.PushModelMatrix = function() end cam.PopModelMatrix = function() end
player.GetAll = function() return LIST end
FrameTime = function() return 1 / 30 end
local now = 100 RealTime = function() return now end
CurTime = function() return 5000 end
P.IsDarkRP = function() return true end
P.Settings.overhead_newbie = true
local nw = {
	{ pr_st = 1, pr_st_t = 5000 - 192 },
	{ pr_st = 8, pr_st_t = 5000 - 14, pr_duty = true },
	{ pr_lag = true, pr_lag_t = 5000 - 9 },
	{ pr_jailed = true, pr_jailend = 5000 + 251, pr_muted = true },
	{ pr_st = 2, pr_st_t = 5000 - 75, pr_frozen = true, pr_insit = true, pr_time = 1200 },
	{ pr_wantedend = 5000 + 112 },
}
local rp = { [6] = { wanted = true, wantedReason = "Assaltou o banco e fugiu de carro" }, [5] = {} }
LIST[5].rpv = { Arrested = true } LIST[5].nw.pr_arrestend = 5000 + 95
for i, p in ipairs(LIST) do
	for k, v in pairs(nw[i]) do p.nw[k] = v end
	p.IsSpeaking = function() return false end
	p.getDarkRPVar = function(s, k) return (rp[i] or s.rpv or {})[k] end
	if i ~= 5 then p.nw.pr_time = 99999 end
end
LIST[5].getDarkRPVar = function(s, k) return k == "Arrested" or nil end
HOOKS.HUDPaint.OHTEST = function() n = 0 P.UI.Rect(-2000, -2000, 5000, 5000, Color(70, 84, 96)) fn(false, false) end
for i = 1, 30 do now = now + 1 / 30 PY:new() n = 0 fn(false, false) end
Shot("st1", "OHTEST")
