loadstring(PYREAD("../_fontes/mock/base.lua"))()
local P = Praetor
local CB, UI = P.ChatBox, P.UI
for i = 1, 9 do P.ChatPlayerLine(PLAYERS[i % 3 + 1], "mensagem " .. i .. (i == 7 and " com um texto bem mais comprido para ver como a barra de ações fica em cima dele na linha" or ""), false, false) end
CB.Open(false) Settle()
local e = CB.frame.entry
local function sh(n) for i = 1, 5 do Settle(2) Shot("tmp") end Shot(n) end
local function typ(t, n) e:SetText(t) e:OnTextChanged() sh(n) end
local L = CB.frame.lines
typ("!kick ful", "g1") typ("!jail ana ", "g2") typ("!ja", "g3")
typ("!setrank ana ", "g4")
typ("", "tmp")
local X, Y = 560, 800
gui.MousePos = function() return X, Y end
L.CursorPos = function(s) return s:ScreenToLocal(X, Y) end
L.IsHovered = function() return true end
Y = 775 X = 600 sh("g5")
L:OnMousePressed(MOUSE_RIGHT) sh("g6")
L.IsHovered = function() return false end
P.UI.CloseFrameMenu() Settle(4)
P.Handlers.chat_discord({ n = "Bia", m = "oi gente, entro em 5 minutos", f = "https://cdn.discordapp.com/embed/avatars/2.png" })
P.Handlers.chat_discord({ n = "leo do discord", m = "" , p = "https://media.tenor.com/a/b.gif" })
L.lastCopy = 1 for _, l in ipairs(CB.lines) do if l.text == "mensagem 9" then l.copied = RealTime() + 3 end end
sh("g7")
