math.randomseed(4)
loadstring(PYREAD("../_fontes/mock/base.lua"))()
local P = Praetor
P.Settings.event_force = "christmas"
P.Settings.scoreboard_links = "Discord | https://discord.gg/teste\nSite | https://exemplo.com"
GLOBALS.pr_peak, GLOBALS.pr_unique, GLOBALS.pr_up, GLOBALS.pr_rate = 21, 47, 9000, 64.2
local SB = P.Scoreboard
for _, p in ipairs(PLAYERS) do
	local h = {}
	for i = 1, 30 do h[i] = math.max(5, p:Ping() + math.sin(i + p.id) * 14 + (i % 11 == 0 and 60 or 0)) end
	SB.Pings[p.id] = h
	p.nw.pr_join = 300
end
SB.Feed = { { kind = "lead", name = "xXx_DarkRP_Killer_2013_xXx", t = NOW - 8 }, { kind = "join", name = "Jogador 5", t = NOW - 70 }, { kind = "leave", name = "Fulano da Silva Sauro Pereira Neto", t = NOW - 190 } }
SB.Open() Settle() Shot("tab_lista")
SB.selected = PLAYERS[2] SB.page = "profile" SB.Open() Settle() Shot("tab_perfil")
SB.page = "actions" P.ActionPage = "punish" SB.Open() Settle() Shot("tab_acoes")
CVARS.praetor_tab_view.v = "cards" SB.Open() Settle() Shot("tab_cartoes")
CVARS.praetor_tab_view.v = "compact" SB.sort = { id = "kd" } P.Settings.scoreboard_notice = "Evento de fim de ano: dinheiro em dobro até domingo!" SB.Open() Settle() Shot("tab_compacto")
