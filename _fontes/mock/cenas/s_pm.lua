loadstring(PYREAD("../_fontes/mock/base.lua"))()
local P = Praetor
for _, n in ipairs({ "fspectate", "FSpectate", "Spawn Sanctuary - Admin", "spawn sanctuary - admin", "ulx foguete", "PAC - Wear" }) do P.RegisterPerm(n, "addons", "admin", true) end
P.OpenMenu("ranks") Settle(3)
local function walk(p) for _, c in ipairs(p:GetChildren()) do if c.GetPlaceholderText and c:GetPlaceholderText() == P.L("rk_perm_search") then return c end local r = walk(c) if r then return r end end end
local e = walk(P.Menu) if e then e:SetValue("s") e:SetText("sp") if e.OnChange then e:OnChange() end if e.OnValueChange then e:OnValueChange("sp") end end
Settle(3)
local function bottom(p) if p.GetVBar then p:GetVBar():SetScroll(1e6) end for _, c in ipairs(p:GetChildren()) do bottom(c) end end
bottom(P.Menu) Settle(3) Shot("pm")
