-- HUD do DarkRP: normal, nomes e números enormes, vida baixa
loadstring(PYREAD("../_fontes/mock/base.lua"))()
local P = Praetor
P.IsDarkRP = function() return true end
DarkRP = { formatMoney = function(v) return "$" .. string.Comma(v) end }
local me = LocalPlayer()
local rp = { job = "Civil Protection", money = 1024607, salary = 65, HasGunlicense = true, agenda = "", Energy = nil }
me.getDarkRPVar = function(_, k) return rp[k] end
me.getAgendaTable = function() return { Title = "Police agenda" } end
me.Health = function() return rp.hp or 100 end me.Armor = function() return rp.ar or 0 end
me.GetMaxHealth = function() return 100 end
team.GetColor = function() return Color(25, 25, 170) end
local w = { n = "Glock", c = 17, m = 17, r = 60 }
local wep = { ok = true, Clip1 = function() return w.c end, GetMaxClip1 = function() return w.m end, GetPrimaryAmmoType = function() return 1 end, GetSecondaryAmmoType = function() return w.alt and 2 or -1 end, GetPrintName = function() return w.n end, GetClass = function() return "x" end, IsValid = function() return true end }
me.GetActiveWeapon = function() return wep end
me.GetAmmoCount = function(_, t) return t == 2 and w.alt or w.r end
local old = IsValid IsValid = function(o) return o == wep or old(o) end
FrameTime = function() return 0.05 end
local t = 100 RealTime = function() t = t + 0.05 return t end
local function go(n) for i = 1, 20 do PY:new() HOOKS.HUDPaint["Praetor.HUD"]() end Shot(n, "Praetor.HUD") end
go("hud1")
w.n, w.c, w.m, w.r, w.alt = "M4A1 Carbine ACOG Silenciada", 30, 30, 240, 3 rp.Energy = 70 rp.ar = 55 rp.agenda = "Patrulhar a praça do centro, ficar de olho no banco e levar os presos para a delegacia antes do toque de recolher.//Reunião às 20h" go("hud2")
w.n, w.c, w.m, w.r, w.alt = "Fuzil de Assalto Automático Personalizado do Comandante Supremo da Polícia", 99999, 100000, 1234567, 12345 rp.money, rp.salary, rp.hp, rp.ar, rp.job = 123456789012345, 987654, 1500000, 250000, "Chefe Supremo da Polícia Civil do Distrito Norte" rp.agenda = string.rep("linha comprida de agenda para ver o corte no fim da caixa ", 12) go("hud3")
w.n, w.c, w.m, w.r, w.alt = "Glock", 3, 17, 0, nil rp.money, rp.salary, rp.hp, rp.ar, rp.job, rp.Energy = -500, 45, 18, 0, "Cidadão", nil rp.agenda = "" go("hud4")
