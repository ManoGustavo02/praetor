-- TAB com foto do mapa, busca escrita e os eventos, nos dois modelos. EVS = eventos
loadstring(PYREAD("../_fontes/mock/base.lua"))()
local P = Praetor
local SB = P.Scoreboard
local pic = Material("thumb_teste.png")
P.MapThumb = function() return pic end
FrameTime = function() return 0.05 end
for _, st in ipairs({ "open", "window" }) do
	for _, ev in ipairs(EVS or { "halloween", "newyear", "christmas", "junina" }) do
		P.Settings.scoreboard_style, P.Settings.event_force = st, ev
		SB.Open() SB.query = "" Settle(1) Shot("tmph") Shot("tmph")
		Settle(2) Shot("hat_" .. st .. "_" .. ev) SB.Close() Settle(1)
	end
end
