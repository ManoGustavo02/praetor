-- segundo modelo do TAB (sem janela): lista, card aberto, vistas, segurando o TAB e com o cadeado
loadstring(PYREAD("../_fontes/mock/base.lua"))()
local P = Praetor
local SB = P.Scoreboard
local function sh(n) for i = 1, 5 do Settle(2) Shot("tmp") end Shot(n) end
P.Settings.scoreboard_style = "open"
P.Settings.event_force = "off"
if SCENE_EV then P.Settings.event_force = SCENE_EV end
SB.Open() sh("o1")
local function rows(p, out) out = out or {} for _, c in ipairs(p:GetChildren()) do if c.ply and c.DoClick then out[#out + 1] = c end rows(c, out) end return out end
local function click(i) local r = rows(SB.frame)[i] if r then r:DoClick() end end
click(3) sh("o2")
SB.Keep(true) SB.page = "actions" click(4) sh("o3")
SB.page = "profile"
click(4) sh("o4")
RunConsoleCommand("praetor_tab_view", "cards") GetConVar("praetor_tab_view"):SetString("cards") SB.dirty = true sh("o5") click(2) sh("o6")
GetConVar("praetor_tab_view"):SetString("compact") SB.dirty = true sh("o7")
GetConVar("praetor_tab_view"):SetString("list")
SB.Close()
P.Settings.scoreboard_style = "window" SB.Open() sh("w1")
