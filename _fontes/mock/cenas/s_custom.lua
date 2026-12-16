-- comandos personalizados: lista, área de trabalho, regras, gatilho, bloco, prontos e o teste
loadstring(PYREAD("../_fontes/mock/base.lua"))()
local P = Praetor
local function sh(n) for i = 1, 3 do Settle(2) Shot("tmpc") end Shot(n) end
P.OpenMenu("custom") Settle(2)
local d = { id = "kit", help = "Dá um kit de armas", def = "vip", icon = "gun", col = { r = 52, g = 172, b = 98 }, trigger = { k = "cmd" }, args = { { type = "player", hint = "jogador", optional = true } }, enabled = true, actions = {
 { t = "if", cond = { k = "alive" }, body = { { t = "give", class = "weapon_ar2" }, { t = "give", class = "weapon_shotgun" }, { t = "armor", n = 100 }, { t = "effect", fx = "magic" } }, els = { { t = "msg_caller", text = "{target} está morto.", c = { r = 255, g = 130, b = 144 } } } },
 { t = "repeat", n = 3, body = { { t = "sound", path = "buttons/bell1.wav" }, { t = "wait", n = 1 } } },
 { t = "announce", text = "{caller} deu um kit para {1}" } },
 layout = { x = 0, y = 0, loose = { { x = 560, y = 30, actions = { { t = "var_set", var = "n", text = "{rand:1-6}" }, { t = "msg_all", text = "{caller} tirou {n}" } } }, { x = 600, y = 240, actions = { { t = "targets", who = "near", n = 300, body = { { t = "flash", c = { r = 255, g = 255, b = 255 }, n = 1 } } } } } } } }
local list = { d, { id = "cura", def = "user", icon = "heart", col = { r = 255, g = 84, b = 104 }, trigger = { k = "cmd" }, actions = { { t = "heal", n = 50 } } },
 { id = "bemvindo", def = "user", icon = "door", trigger = { k = "join" }, actions = { { t = "center", text = "Oi" } } },
 { id = "aviso", def = "user", icon = "megaphone", trigger = { k = "timer", n = 10 }, enabled = false, actions = { { t = "msg_all", text = "x" } } } }
P.Handlers.custom_list({ list = list })
Settle(2)
local function find(p, fn) for _, c in ipairs(p:GetChildren()) do if fn(c) then return c end local r = find(c, fn) if r then return r end end end
local cards = {}
local function all(p) for _, c in ipairs(p:GetChildren()) do if c.DoClick and c.GetTall and c:GetTall() == math.floor(P.S(62)) then cards[#cards + 1] = c end all(c) end end
all(P.Menu.tab)
for _, c in ipairs(cards) do local x, y = c:GetPos() end
table.sort(cards, function(a, b) local _, ya = a:GetPos() local _, yb = b:GetPos() return ya < yb end)
cards[#cards]:DoClick()
sh("cu1")
P.Handlers.custom_trace({ steps = { { p = "1", r = true, x = "1/1" }, { p = "1.b1", r = true }, { p = "1.b2", r = true }, { p = "1.b3", r = true }, { p = "1.b4", r = true }, { p = "2", r = true }, { p = "2.b1", r = false, x = "erro" }, { p = "3", r = true } } })
NOW = NOW + 0.6 sh("cu2")
-- regras
local tabs = {}
local function all2(p) for _, c in ipairs(p:GetChildren()) do if c.DoClick and c.GetWide and c:GetWide() == math.floor(P.S(150)) then tabs[#tabs + 1] = c end all2(c) end end
all2(P.Menu.tab)
table.sort(tabs, function(a, b) local xa = a:GetPos() local xb = b:GetPos() return xa < xb end)
tabs[2]:DoClick() sh("cu3")
tabs[1]:DoClick() Settle(2)
