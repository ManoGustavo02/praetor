loadstring(PYREAD("../_fontes/mock/base.lua"))()
local P = Praetor
local ids = {}
for id in pairs(P.Tabs) do ids[#ids + 1] = id end
table.sort(ids)
local LONGN, LONGR = "Fulano da Silva Sauro Pereira Neto", "Matou três jogadores no spawn sem motivo nenhum e ainda xingou todo mundo no chat de voz"
local rows = {}
for i = 1, 14 do rows[i] = { id = i, name = i % 2 == 0 and LONGN or "ana", sid = "7656119800000" .. (1000 + i), rank = ({ "user", "admin", "vip", "superadmin" })[i % 4 + 1], playtime = i * 99999, last = 1765000000, reason = LONGR, admin = LONGN, created = 1765000000, expires = i % 3 == 0 and 0 or 1999999999, lifted = 0, t = 1765000000, cat = "punish", k = "l_ban", a = { A = { n = LONGN, s = "1" }, T = { n = LONGN, s = "2" }, V = LONGR, V2 = "1d" } } end
local FEED = { users = { "user_search", { rows = rows } }, bans = { "bans_list", { rows = rows, page = 0 } }, logs = { "logs_query", { rows = rows, page = 0 } } }
for _, id in ipairs(ids) do
	P.OpenMenu(id) Settle(3)
	if FEED[id] and P.Handlers[FEED[id][1]] then P.Handlers[FEED[id][1]](FEED[id][2]) end
	Settle(3) Shot("m_" .. id)
	if id == "settings" then
		for _, sec in ipairs({ "client", "general", "protection", "chat", "loading", "events", "scoreboard", "darkrpui", "overhead", "moderation", "duty", "chips", "logs", "pvotes", "staffsec", "webhook", "spawning", "propprotect", "banscreen", "anticrash", "import" }) do
			P.OpenMenu("settings", { section = sec }) Settle(3) Shot("set_" .. sec)
		end
	end
	if id == "wiki" then for _, a in ipairs(P.Wiki) do P.OpenMenu("wiki", { article = a.id }) Settle(3) Shot("wk_" .. a.id) end end
end
P.CloseMenu()
