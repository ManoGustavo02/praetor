loadstring(PYREAD("../_fontes/mock/base.lua"))()
local P = Praetor
P.OpenMenu("custom") Settle(2)
P.Handlers = P.Handlers or {}
local d = { id = "kit", help = "Dá um kit de armas", def = "vip", icon = "gun", args = { { type = "player", hint = "jogador" } }, actions = {
 { t = "msg_target", text = "Você ganhou um kit, {target}!" },
 { t = "if", cond = { k = "alive" }, body = { { t = "give", class = "weapon_ar2" }, { t = "give", class = "weapon_shotgun" }, { t = "armor", n = 100 } }, els = { { t = "msg_caller", text = "{target} está morto" } } },
 { t = "repeat", n = 3, body = { { t = "sound", path = "buttons/bell1.wav" }, { t = "wait", n = 1 } } },
 { t = "announce", text = "{caller} deu um kit para {1}" } } }
local fake = { list = { d, { id = "cura", def = "admin", icon = "heart", actions = { { t = "hp", n = 100 } } }, { id = "evento", def = "superadmin", icon = "megaphone", actions = { { t = "announce", text = "x" } } } } }
P.Handlers.custom_list(fake)

Settle(2)
local function btns(p, out) for _, c in ipairs(p:GetChildren()) do if c.DoClick and c.GetTall and c:GetTall() > 40 * P.S(1) and c:GetTall() < 60 * P.S(1) then out[#out+1] = c end btns(c, out) end return out end
local b = btns(P.Menu.tab, {}) if b[2] then b[2]:DoClick() end
for i = 1, 3 do Settle(2) Shot("tmpc") end Shot("cu_now")
