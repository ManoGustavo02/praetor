loadstring(PYREAD("../_fontes/mock/base.lua"))()
local P = Praetor
local function sh(n) for i = 1, 3 do Settle(2) Shot("tmpd") end Shot(n) end
P.OpenMenu("custom") Settle(2)
P.Handlers.custom_list({ list = {} }) Settle(1)
-- janela do gatilho, de um bloco "se" com comparação, e os prontos
local function btn(p, label) for _, c in ipairs(p:GetChildren()) do if c.label == label then return c end local r = btn(c, label) if r then return r end end end
btn(P.Menu.tab, P.L("cu_templates_b")):DoClick() sh("cu4")
for _, w in ipairs(vgui.GetWorldPanel():GetChildren()) do if w.MakePopup and w ~= P.Menu then w:Remove() end end
Settle(1)
-- arrastar e soltar de verdade, com o mouse de mentira
local MX, MY, DOWN = 0, 0, false
gui.MousePos = function() return MX, MY end gui.MouseX = function() return MX end gui.MouseY = function() return MY end
input.IsMouseDown = function(b) return DOWN and b == MOUSE_LEFT end
local PNm = FindMetaTable and FindMetaTable("Panel")
local ws
local function find(p, fn) for _, c in ipairs(p:GetChildren()) do if fn(c) then return c end local r = find(c, fn) if r then return r end end end
ws = find(P.Menu.tab, function(c) return c.Save and c.Lit end)
ws.CursorPos = function(s) return s:ScreenToLocal(MX, MY) end
local wx0, wy0 = ws:LocalToScreen(0, 0)
local S = P.S
local function at(wx, wy) return wx0 + ws.panX + wx * ws.zoom, wy0 + ws.panY + wy * ws.zoom end
local pals = {}
local function allp(p) for _, c in ipairs(p:GetChildren()) do if c.blockType then pals[#pals + 1] = c end allp(c) end end
allp(P.Menu.tab)
print("T palette blocks:", #pals)
local function fromPalette(i, wx, wy)
	local b = pals[i]
	local bx, by = b:LocalToScreen(10, 10)
	MX, MY, DOWN = bx, by, true
	b:OnMousePressed(MOUSE_LEFT)
	Settle(1)
	MX, MY = at(wx, wy) Settle(1)
	MX, MY = at(wx, wy) Settle(1)
	DOWN = false Settle(1)
end
-- 1) o primeiro bloco encaixa embaixo do início
fromPalette(1, S(20), S(50) + S(20))
local function count() local n = 0 for _ in pairs(ws.stacks) do n = n + 1 end return n end
print("T depois do 1o:", "principal", #ws.stacks[1].list, "pilhas", count())
-- 2) um bloco solto longe
fromPalette(5, S(600), S(300))
print("T solto:", "principal", #ws.stacks[1].list, "pilhas", count())
-- 3) outro encaixa embaixo do primeiro
fromPalette(2, S(20), S(50) + S(40) + S(20))
print("T segundo encaixado:", #ws.stacks[1].list)
-- 4) arrastar o primeiro bloco da principal (leva o de baixo junto) para longe
MX, MY = at(S(60), S(50) + S(20)) DOWN = true
ws:OnMousePressed(MOUSE_LEFT) Settle(1)
MX, MY = at(S(300), S(500)) Settle(1) DOWN = false Settle(1) ws:OnMouseReleased(MOUSE_LEFT)
print("T levou a pilha:", "principal", #ws.stacks[1].list, "pilhas", count())
ws:Save()
local d = ws.stacks[1].list

sh("cu5")
-- 5) clique simples num bloco abre a edição
local s3 = ws.stacks[3] or ws.stacks[2]
MX, MY = at(s3.x + S(60), s3.y + S(20)) DOWN = true
ws:OnMousePressed(MOUSE_LEFT) DOWN = false ws:OnMouseReleased(MOUSE_LEFT) Settle(1)
sh("cu6")
