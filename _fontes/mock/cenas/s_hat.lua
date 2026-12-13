-- o chapéu na foto do mapa, nos dois modelos do TAB
loadstring(PYREAD("../_fontes/mock/base.lua"))()
local P = Praetor
local SB = P.Scoreboard
for _, st in ipairs({ "open", "window" }) do
	for _, ev in ipairs({ "christmas", "newyear", "junina", "halloween" }) do
		P.Settings.scoreboard_style, P.Settings.event_force = st, ev
		SB.Open() Settle(2) Shot("tmph") Settle(1) Shot("hat_" .. st .. "_" .. ev) SB.Close() Settle(1)
	end
end
