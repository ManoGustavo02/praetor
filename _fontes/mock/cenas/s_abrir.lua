-- menu volta para a última página; TAB segurado + busca não fecha; busca com texto
loadstring(PYREAD("../_fontes/mock/base.lua"))()
local P = Praetor
local SB = P.Scoreboard
P.OpenMenu("settings", { section = "overhead" }) Settle(1) P.CloseMenu() Settle(1)
P.OpenMenu() Settle(1) print("T menu voltou em:", P.Menu.current, P.SettingsPage) P.CloseMenu() Settle(1)
P.OpenMenu("logs") Settle(1) P.CloseMenu() P.OpenMenu() print("T depois de logs:", P.Menu.current) P.CloseMenu()
local pic = Material("thumb_teste.png") P.MapThumb = function() return pic end
local down = true
input.IsKeyDown = function(k) return k == KEY_TAB and down end
local function find(p, cls) for _, c in ipairs(p:GetChildren()) do if c.phX == 3 then return c end local r = find(c) if r then return r end end end
for _, st in ipairs({ "open", "window" }) do
	P.Settings.scoreboard_style = st
	down = true SB.Open() Settle(1)
	local f = SB.frame
	local e = find(f)
	e:OnMousePressed(MOUSE_LEFT)
	e:OnKeyCodeTyped(KEY_TAB) SB.Open() f:OnKeyCodePressed(KEY_TAB) SB.Release() Settle(2)
	e:OnKeyCodeTyped(KEY_TAB) SB.Open()
	print("T " .. st .. " segurando TAB, continua aberto:", IsValid(SB.frame) and SB.frame == f)
	down = false Settle(1) SB.Release()
	e:SetText("jogador 1") e:OnChange() Settle(2) Shot("tmpx") Shot("busca_" .. st)
	print("T " .. st .. " soltou, continua aberto:", IsValid(SB.frame) and SB.frame == f)
	e:OnKeyCodeTyped(KEY_TAB) print("T " .. st .. " TAB de novo fecha:", SB.frame == nil)
	Settle(1)
end
