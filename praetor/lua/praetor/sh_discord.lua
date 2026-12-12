-- Praetor: the Discord channels. Each one is a subject with its own webhook link
-- (setting webhook_url_<id>); without a link of its own it uses the main one
-- (webhook_url), and the same link can be used in as many of them as wanted.
-- `cats` are the log categories that go there, each with its own switch
-- (setting webhook_<category>).
local P = Praetor

P.DiscordChannels = {
	{ id = "status", icon = "bars" },
	{ id = "punish", icon = "hammer", cats = { "punish", "automod" } },
	{ id = "report", icon = "flag", cats = { "report" } },
	{ id = "cmd", icon = "terminal", cats = { "cmd" } },
	{ id = "staff", icon = "crown", cats = { "rank", "settings" } },
	{ id = "security", icon = "shield", cats = { "security" } },
	{ id = "cheats", icon = "target", cats = { "cheat" } },
	{ id = "chat", icon = "bubble", cats = { "chat" } },
	{ id = "conn", icon = "door", cats = { "conn" } },
	{ id = "game", icon = "skull", cats = { "kill", "rp", "money", "player", "round" } },
	{ id = "weekly", icon = "calendar" },
}

P.DiscordByCat = {}
for _, ch in ipairs(P.DiscordChannels) do
	P.Defaults["webhook_url_" .. ch.id] = ""
	for _, cat in ipairs(ch.cats or {}) do P.DiscordByCat[cat] = ch.id end
end
