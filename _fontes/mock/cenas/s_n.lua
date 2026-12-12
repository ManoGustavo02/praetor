loadstring(PYREAD("../_fontes/mock/base.lua"))()
local P = Praetor
local function sh(n) for i = 1, 4 do Settle(2) Shot("tmp") end Shot(n) end
P.Settings.event_force = "off" P.Settings.scoreboard_events = false
P.OpenMenu("discord") Settle() sh("n1")
for _, c in ipairs(P.Menu:GetChildren()) do end
P.OpenMenu("settings", { section = "cheats" }) sh("n2")
P.OpenMenu("settings", { section = "anticrash" }) sh("n3")
P.OpenMenu("security") sh("n4")
P.OpenMenu("players") sh("n5")
P.CloseMenu()
local SB = P.Scoreboard
SB.selected = PLAYERS[2] SB.page = "actions"
for i, g in ipairs({ "move", "state", "life", "fun", "punish", "manage", "info" }) do P.ActionPage = g SB.Open() sh("a" .. i) SB.Close() Settle(1) end
SB.selected = PLAYERS[1] P.ActionPage = "state" SB.Open() sh("a8") SB.Close()
local f = vgui.Create("DPanel") f:SetSize(1300, 1000) f:SetPos(20, 20)
P.MySit = { t0 = RealTime() - 130, m = { { sid = PLAYERS[1]:SteamID64(), n = PLAYERS[1]:Nick(), st = true }, { sid = PLAYERS[2]:SteamID64(), n = PLAYERS[2]:Nick() }, { sid = PLAYERS[4]:SteamID64(), n = PLAYERS[4]:Nick() } } }
f.Paint = function(_, w, h) P.UI.Rect(0, 0, 1180, 360, Color(20, 15, 35)) P.SitRoom.Plaque(1180, 360) end
local g = vgui.Create("DPanel") g:SetSize(940, 500) g:SetPos(20, 400) g.Paint = function(_, w, h) P.UI.Rect(0, 0, 940, 500, Color(20, 15, 35)) P.SitRoom.Board(940, 500) end
sh("room")
