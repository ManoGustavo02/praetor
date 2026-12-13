-- tag em cima da cabeça: digitando e balão de fala, quadro a quadro
loadstring(PYREAD("../_fontes/mock/base.lua"))()
OBS_MODE_NONE = 0
local P = Praetor

local fn = HOOKS.PostDrawTranslucentRenderables["Praetor.Overhead"]
local POS = { { 420, 420 }, { 1380, 420 }, { 420, 900 }, { 1380, 900 } }
local LIST = { PLAYERS[2], PLAYERS[3], PLAYERS[4], PLAYERS[5] }
local n = 0
cam.Start3D2D = function(...) n = n + 1 local p = POS[n] if p then PY:state(p[1], p[2], 0, 0, SCRW, SCRH, 1, "OH", SCRW, SCRH) end end
cam.End3D2D = function() end
player.GetAll = function() return LIST end
local FT = 1 / 30
FrameTime = function() return FT end
HOOKS.HUDPaint.OHTEST = function() n = 0 P.UI.Rect(-2000, -2000, 5000, 5000, Color(70, 84, 96)) fn(false, false) end
local t0 = 100
local now = t0
RealTime = function() return now end
local function go(s, name) local e = now + s while now < e do now = now + FT PY:new() n = 0 fn(false, false) end Shot(name, "OHTEST") end
P.Settings.overhead_health = true
local p1 = LIST[1]

for _, p in ipairs(LIST) do p.IsSpeaking = function() return false end end
local typing = {}
for _, p in ipairs(LIST) do local old = p.GetNW2Bool p.GetNW2Bool = function(s, k, d) if k == "pr_typing" then return typing[s] or false end return old(s, k, d) end end
typing[LIST[1]], typing[LIST[2]] = true, true
go(1, "h1")
typing[LIST[1]] = nil
P.HeadSay(LIST[1], "Alguém me ajuda? Fiquei preso dentro da parede do spawn")
P.HeadSay(LIST[3], "oi")
P.HeadSay(LIST[4], "Esse aqui é um texto bem comprido só para ver o que acontece quando a pessoa escreve demais no chat, porque o balão não pode virar uma parede de texto em cima da cabeça de ninguém, então ele corta no fim da terceira linha e pronto, acabou")
go(0.5, "h2") go(1, "h3") go(1.5, "h4") go(1.65, "h5")
