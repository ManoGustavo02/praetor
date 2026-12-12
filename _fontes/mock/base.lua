-- Dados de exemplo para as cenas: cargos, jogadores e as traduções que ainda não estão no sh_lang.
local P = Praetor
P.Synced = true
CVARS.praetor_lang = CVARS.praetor_lang or CreateClientConVar("praetor_lang", "pt")
P.Settings = P.Settings or {}
P.Settings.lang = LANG_FORCE or "pt"
P.Owners = { ["76561198000001001"] = true }
local function rank(n, d, im, inh, ic, c, g) return { name = n, display = d, immunity = im, inherit = inh, icon = ic, group = g, perms = {}, style = { text = d, c1 = c, fx = "none" } } end
P.Ranks = {
	user = rank("user", "Jogador", 0, nil, "leaf", { r = 190, g = 190, b = 205 }),
	vip = rank("vip", "VIP", 10, "user", "gem", { r = 255, g = 206, b = 84 }, "vip"),
	moderator = rank("moderator", "Moderador", 40, "vip", "shield", { r = 90, g = 190, b = 255 }, "staff"),
	admin = rank("admin", "Administrador", 70, "moderator", "hammer", { r = 255, g = 110, b = 120 }, "staff"),
	superadmin = rank("superadmin", "Superadmin", 100, "admin", "crown", { r = 190, g = 130, b = 255 }, "staff"),
}
P.RankGroups = { staff = { id = "staff", name = "Staff", col = { r = 142, g = 98, b = 255 }, icon = "shield", order = 1, staff = true }, vip = { id = "vip", name = "VIP", col = { r = 255, g = 206, b = 84 }, icon = "gem", order = 2 } }
P.ServerCmds = {}
for id, c in pairs(P.Commands or {}) do
	local args = {}
	for i, a in ipairs(c.args or {}) do
		args[i] = { t = a.type, h = a.hint, o = a.optional and 1 or nil, s = a.single and 1 or nil, opt = a.options, min = a.min, max = a.max, d = (not istable(a.default)) and a.default or nil }
	end
	P.ServerCmds[id] = { id = id, cat = c.cat, perm = c.perm, al = c.aliases or {}, aliases = c.aliases or {}, args = args, pre = c.preset and 1 or nil, own = c.owner_only and 1 or nil }
end
NewPlayer({ nick = "Mano Gustavo", rank = "superadmin", k = 14, d = 3, ping = 18, hp = 86, ar = 40, nw = { pr_duty = true, pr_cc = "br" } })
NewPlayer({ nick = "Fulano da Silva Sauro Pereira Neto", rank = "admin", k = 22, d = 9, ping = 64, speaking = true, nw = { pr_cc = "br" }, friend = "friend" })
NewPlayer({ nick = "𝓒𝓪𝓻𝓵𝓸𝓼", rank = "moderator", k = 8, d = 11, ping = 141, nw = { pr_cc = "pt" } })
NewPlayer({ nick = "xXx_DarkRP_Killer_2013_xXx", rank = "vip", k = 31, d = 12, ping = 92, nw = { pr_cc = "us" } })
NewPlayer({ nick = "Илья Муромец", k = 2, d = 18, ping = 233, muted = true, nw = { pr_cc = "ru" } })
NewPlayer({ nick = "ana", k = 5, d = 5, ping = 33, alive = false, nw = { pr_cc = "ar" } })
NewPlayer({ nick = "Bot01", bot = true, k = 0, d = 2, ping = 0 })
for i = 1, EXTRA or 5 do NewPlayer({ nick = "Jogador " .. i, k = i, d = 10 - i % 10, ping = 20 + i * 9, nw = { pr_cc = ({ "br", "br", "us", "pt", "de" })[i % 5 + 1] } }) end
hook.Run("Praetor.Synced")
