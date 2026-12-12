-- Praetor: pieces of the chat box that the player clicks.
--   UI.FrameMenu(frame, items, x, y)  a right click menu that lives inside a window
--   P.ArgValues(text)                 ready values for the argument being typed (times, ranks...)
--   P.ArgHead(text)                   the usage of the command, with the current argument marked
--
-- Why not a DermaMenu: the chat keeps the keyboard in its text box, and every time it takes
-- it back the whole window goes to the front, over a menu that is a window of its own. The
-- menu was seen through the chat but never got the mouse.
local P = Praetor
local UI = P.UI
local C = UI.C
local S = P.S

-- ------------------------------------------------------------------ menu
-- items: { label, icon, fn, danger, sub items } ; { text, kind = "title" } ; false = line

local open

function UI.CloseFrameMenu()
	if IsValid(open) then
		local m = open
		m:SetMouseInputEnabled(false)
		m:AlphaTo(0, 0.08, 0, function() if IsValid(m) then m:Remove() end end)
	end
	open = nil
end
function UI.FrameMenuOpen() return IsValid(open) end

function UI.FrameMenu(frame, items, x, y)
	if IsValid(open) then open:Remove() end
	local ROW, PAD = S(27), S(5)
	local m = vgui.Create("DPanel", frame)
	open = m
	m:SetZPos(30000)
	m:MoveToFront()
	m:SetKeyboardInputEnabled(false)
	m.Paint = function(_, w, h)
		UI.Round(S(3), S(3), w - S(3), h - S(3), S(10), Color(C.ink.r, C.ink.g, C.ink.b, 200))
		UI.Round(0, 0, w - S(3), h - S(3), S(10), C.panel, C.lineL)
	end
	local sc = UI.Scroll(m, C.panel)
	sc:SetKeyboardInputEnabled(false)

	local function page(list, back)
		sc:Clear()
		surface.SetFont("Praetor.SmallB")
		local tw, tall = S(120), 0
		local function row(label, icon, fn, danger, sub, title)
			local b = vgui.Create("DButton", sc)
			b:SetText("")
			b:Dock(TOP)
			b:SetTall(title and S(24) or ROW)
			b:SetKeyboardInputEnabled(false)
			b.hov = 0
			tall = tall + b:GetTall()
			surface.SetFont("Praetor.SmallB")
			tw = math.max(tw, surface.GetTextSize(label) + (title and 0 or S(30)) + (sub and S(18) or 0))
			if title and not fn then
				b:SetMouseInputEnabled(false)
				b.Paint = function(_, w, h) UI.Text(UI.Fit(label, "Praetor.Tiny", w - S(16)), "Praetor.Tiny", S(9), h / 2, C.dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER) end
				return
			end
			b.OnCursorEntered = function() UI.Sound("hover") end
			b.Paint = function(s, w, h)
				s.hov = UI.Lerp(s.hov, s:IsHovered() and 1 or 0, 18)
				local tint = danger and C.crimson or C.bronze
				if s.hov > 0.02 then
					UI.Round(0, 1, w, h - 2, S(7), Color(tint.r, tint.g, tint.b, 70 * s.hov))
					UI.Round(S(3), S(7), S(3), h - S(14), S(1), Color(tint.r, tint.g, tint.b, 255 * s.hov))
				end
				local nudge = math.Round(s.hov * S(3))
				if icon then UI.Icon(icon, S(9) + nudge, (h - 16) / 2, 16) end
				UI.Text(UI.Fit(label, "Praetor.SmallB", w - S(34) - (sub and S(18) or 0)), "Praetor.SmallB", S(31) + nudge, h / 2, danger and C.crimsonL or P.LerpColor(s.hov, C.text, C.ivory), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
				if sub then
					local cx, cy, r = w - S(11), h / 2, S(4)
					draw.NoTexture()
					surface.SetDrawColor(s.hov > 0.5 and C.ivory or C.muted)
					surface.DrawPoly({ { x = cx - r * 0.6, y = cy - r }, { x = cx + r * 0.7, y = cy }, { x = cx - r * 0.6, y = cy + r } })
				end
			end
			b.DoClick = function()
				UI.Sound("click")
				if sub then page(sub, { list = list, back = back, label = label }) return end
				UI.CloseFrameMenu()
				if fn then fn() end
			end
		end
		if back then row(back.label, "undo", nil, false, nil) end
		if back then
			local kids = sc:GetCanvas():GetChildren()
			kids[#kids].DoClick = function() UI.Sound("click") page(back.list, back.back) end
		end
		for _, it in ipairs(list) do
			if it == false then
				local l = vgui.Create("DPanel", sc)
				l:Dock(TOP)
				l:SetTall(S(7))
				l:SetMouseInputEnabled(false)
				l.Paint = function(_, w, h) UI.Rect(S(6), math.floor(h / 2), w - S(12), 1, C.line) end
				tall = tall + S(7)
			elseif it.kind == "title" then row(it[1], nil, nil, false, nil, true)
			else row(it[1], it[2], it[3], it[4], it[5]) end
		end
		local fw, fh = frame:GetSize()
		local w = math.min(S(280), tw + S(26)) + S(3)
		local h = math.min(tall + PAD * 2 + S(3), fh - S(16))
		local px = math.Clamp(m.ox or x, S(8), math.max(S(8), fw - w - S(10)))
		local py = math.Clamp(m.oy or y, S(8), math.max(S(8), fh - h - S(10)))
		m.ox, m.oy = m.ox or x, m.oy or y
		m:SetPos(px, py)
		m:SetSize(w, h)
		sc:SetPos(PAD, PAD)
		sc:SetSize(w - PAD * 2 - S(3), h - PAD * 2 - S(3))
		m:SetAlpha(90)
		m:AlphaTo(255, 0.1)
	end
	page(items)
	return m
end

-- a click anywhere else closes it
hook.Add("VGUIMousePressed", "Praetor.FrameMenu", function(pnl)
	if not IsValid(open) then return end
	local p, n = pnl, 0
	while IsValid(p) and n < 20 do
		if p == open then return end
		p, n = p:GetParent(), n + 1
	end
	UI.CloseFrameMenu()
end)

-- ------------------------------------------------------------------ pictures from the web
-- Small ones (Discord avatars) are downloaded once, kept in data/praetor_web and drawn as
-- a normal material. Only from the addresses Discord uses.

local web = {}
local function webMat(url)
	if not isstring(url) or not url:match("^https://cdn%.discordapp%.com/[%w/_%.%?=]+$") then return nil end
	local e = web[url]
	if e then return e.mat end
	e = {}
	web[url] = e
	local path = "praetor_web/" .. util.CRC(url) .. ".png"
	local function load()
		local m = Material("../data/" .. path, "smooth mips")
		if m and not m:IsError() then e.mat = m end
	end
	file.CreateDir("praetor_web")
	if file.Exists(path, "DATA") and os.time() - file.Time(path, "DATA") < 7 * 86400 then load() return e.mat end
	http.Fetch(url, function(body, _, _, code)
		if code ~= 200 or #body > 300000 or body:sub(2, 4) ~= "PNG" then return end
		file.Write(path, body)
		load()
	end)
end
UI.WebMat = webMat

local circles = {}
local function circle(x, y, r)
	local k = math.Round(x) .. ":" .. math.Round(y) .. ":" .. r
	local p = circles[k]
	if p then return p end
	if table.Count(circles) > 200 then circles = {} end
	p = {}
	for i = 0, 23 do
		local an = math.rad(i * 15)
		local c, s = math.cos(an), math.sin(an)
		p[#p + 1] = { x = x + c * r, y = y + s * r, u = 0.5 + c * 0.5, v = 0.5 + s * 0.5 }
	end
	circles[k] = p
	return p
end

function UI.WebAvatar(url, x, y, size, alpha, name)
	local r = size / 2
	UI.Round(x - 1, y - 1, size + 2, size + 2, r + 1, Color(110, 125, 255, alpha))
	local m = webMat(url)
	if m then
		surface.SetMaterial(m)
		surface.SetDrawColor(255, 255, 255, alpha)
		surface.DrawPoly(circle(x + r, y + r, r))
	else
		UI.Round(x, y, size, size, r, Color(88, 101, 242, alpha))
		UI.Icon("discord", x + (size - 16) / 2, y + (size - 16) / 2, 16, Color(255, 255, 255, alpha))
	end
end

-- ------------------------------------------------------------------ the command being typed

-- the command of "!jail bob 10" and which argument is being typed; nil when there is none
local function current(text)
	local pre = text:sub(1, 1)
	if pre ~= "!" and pre ~= "/" and pre ~= P.Setting("prefix_silent") then return nil end
	local body = text:sub(2)
	local words, i = {}, 1
	-- names with spaces come in quotes
	while i <= #body do
		local a, b = body:find("^%s+", i)
		if a then i = b + 1 end
		if i > #body then break end
		local q1, q2, inner = body:find('^"([^"]*)"?', i)
		if q1 then words[#words + 1] = inner i = q2 + 1
		else
			local w1, w2 = body:find("^%S+", i)
			words[#words + 1] = body:sub(w1, w2)
			i = w2 + 1
		end
	end
	if #words == 0 then return nil end
	local name = words[1]:lower()
	local def = P.ServerCmds[name]
	if not def then
		for _, c in pairs(P.ServerCmds) do
			for _, al in ipairs(c.al or {}) do if al == name then def = c end end
		end
	end
	if not def or not P.CanRunId(def.id) then return nil end
	local fresh = body:sub(-1) == " "
	local idx = fresh and #words or #words - 1
	return def, idx, fresh and "" or words[#words]
end
P.TypedCommand = current

local TIMES = { { "5m", 5 }, { "10m", 10 }, { "30m", 30 }, { "1h", 60 }, { "6h", 360 }, { "1d", 1440 }, { "7d", 10080 }, { "30d", 43200 }, { "0", 0 } }

function P.ArgValues(text)
	local def, idx, cur = current(text)
	if not def or idx < 1 then return nil end
	local a = def.args and def.args[idx]
	if not a then return nil end
	local all = {}
	if a.t == "duration" then
		for _, t in ipairs(TIMES) do all[#all + 1] = { val = t[1], note = t[2] == 0 and P.L("ui_perm") or P.FormatDuration(t[2]), icon = "clock" } end
	elseif a.t == "choice" then
		for _, o in ipairs(a.opt or {}) do all[#all + 1] = { val = o, note = P.L("ch_" .. o, nil, ""), icon = "check" } end
	elseif a.t == "bool" then
		all = { { val = "1", note = P.L("yes"), icon = "check" }, { val = "0", note = P.L("no"), icon = "cross" } }
	elseif a.t == "rank" then
		for _, r in ipairs(P.SortedRanks()) do
			if P.CanManageRank(LocalPlayer(), r.name) then all[#all + 1] = { val = r.name, rank = r, icon = r.icon or "badge" } end
		end
	end
	local out, low = {}, cur:lower()
	for _, v in ipairs(all) do
		if v.val:lower():sub(1, #low) == low and v.val:lower() ~= low then out[#out + 1] = v end
		if #out >= 7 then break end
	end
	return #out > 0 and out or nil
end

-- pieces { text, state } of the usage line: state 1 = being typed now, 0 = others
function P.ArgHead(text)
	local def, idx = current(text)
	if not def or idx < 1 or not def.args or #def.args == 0 then return nil end
	local out = { { text:sub(1, 1) .. def.id, 0 } }
	for i, a in ipairs(def.args) do
		local h = P.L("arg_" .. (a.h or a.t), nil, a.h or a.t)
		-- a text at the end takes every word that is left
		local now = i == idx or (i == #def.args and a.t == "text" and idx > i)
		out[#out + 1] = { a.o and "[" .. h .. "]" or "<" .. h .. ">", now and 1 or 0 }
	end
	return out
end
