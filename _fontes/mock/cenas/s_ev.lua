loadstring(PYREAD("../_fontes/mock/base.lua"))()
local P = Praetor
for _, ev in ipairs({ "christmas", "newyear", "carnival", "easter", "halloween", "junina" }) do
	P.Settings.event_force = ev
	P.Scoreboard.Open() Settle(6) Shot("tmp") Settle(60) Shot("evt_" .. ev)
	P.Scoreboard.Close()
	Settle(3)
	P.ChatBox.Open(false) Settle(6) Shot("tmp") Settle(60) Shot("evc_" .. ev)
	P.ChatBox.Close()
	Settle(2)
end
