-- Praetor: look & feel (1.5.0 "comic"). Dark purple panels, thick outlines, hard
-- offset shadows, round pills, a purple accent and sticker icons. (The colour keys
-- keep their old names - bronze is the accent - so every file keeps working.)
local P = Praetor
local UI = P.UI

UI.C = {
	bg      = Color(13, 10, 22),
	panel   = Color(21, 17, 35),
	panel2  = Color(30, 25, 48),
	panel3  = Color(42, 35, 66),
	hover   = Color(53, 45, 82),
	line    = Color(60, 52, 92),
	lineL   = Color(104, 94, 150),
	bronze  = Color(142, 98, 255),
	bronzeL = Color(188, 160, 255),
	bronzeD = Color(86, 54, 180),
	ivory   = Color(246, 243, 255),
	text    = Color(222, 218, 236),
	muted   = Color(150, 144, 176),
	dim     = Color(108, 102, 134),
	crimson = Color(255, 84, 104),
	crimsonL = Color(255, 130, 144),
	laurel  = Color(84, 220, 138),
	sky     = Color(90, 170, 255),
	amber   = Color(255, 196, 74),
	shadow  = Color(0, 0, 0, 120),
	ink     = Color(8, 6, 16),        -- comic outline / hard shadow
	edge    = Color(236, 232, 250),   -- light outline of windows and big cards
}
local C = UI.C

-- ------------------------------------------------------------------ materials

local mats = {}
function UI.Mat(path)
	local m = mats[path]
	if not m then
		m = Material(path, "noclamp")
		mats[path] = m
	end
	return m
end

local iconMissing = {}
function UI.Icon(name, x, y, size, col)
	if not name then return end
	local path = "praetor/icons/" .. name .. ".png"
	local m = UI.Mat(path)
	if m:IsError() then
		if not iconMissing[name] then iconMissing[name] = true end
		return
	end
	surface.SetDrawColor(col or color_white)
	surface.SetMaterial(m)
	surface.DrawTexturedRect(math.floor(x), math.floor(y), size, size)
end

-- an icon turned by `ang` degrees around its centre (wobbles, spins)
function UI.IconRot(name, x, y, size, ang, col)
	local m = UI.Mat("praetor/icons/" .. name .. ".png")
	if m:IsError() then return end
	surface.SetDrawColor(col or color_white)
	surface.SetMaterial(m)
	surface.DrawTexturedRectRotated(x + size / 2, y + size / 2, size, size, ang or 0)
end

-- pixel icons look best at multiples of 16
function UI.IconSize(want)
	return math.max(16, math.floor(want / 16 + 0.5) * 16)
end

-- (1.0 drew a grain texture here; the new look is flat, so it does nothing now)
function UI.Noise() end

-- ------------------------------------------------------------------ shapes

local function solid(c)
	if c.a == nil then return Color(c.r, c.g, c.b) end
	return c
end

-- outline width of the comic look (2px at 1080p, 3px on big screens)
function UI.BW() return math.max(2, math.floor(P.S(2) + 0.25)) end

-- A filled box with round corners. The game's own draw.RoundedBox has jagged corners in small
-- sizes; here each corner is a quarter of a big smooth circle, made smaller by the video card.
-- tl, tr, bl, br = false leaves that corner square.
local circle = Material("praetor/ui/circle.png", "smooth mips")
function UI.Box(r, x, y, w, h, col, tl, tr, bl, br)
	x, y, w, h = math.floor(x), math.floor(y), math.floor(w), math.floor(h)
	if w <= 0 or h <= 0 then return end
	r = math.floor(math.min(r, w / 2, h / 2))
	surface.SetDrawColor(col.r, col.g, col.b, col.a or 255)
	if r < 1 then surface.DrawRect(x, y, w, h) return end
	if circle:IsError() then draw.RoundedBox(r, x, y, w, h, col) return end
	surface.DrawRect(x + r, y, w - r * 2, h)
	surface.DrawRect(x, y + r, r, h - r * 2)
	surface.DrawRect(x + w - r, y + r, r, h - r * 2)
	surface.SetMaterial(circle)
	if tl == false then surface.DrawRect(x, y, r, r) surface.SetMaterial(circle) else surface.DrawTexturedRectUV(x, y, r, r, 0, 0, 0.5, 0.5) end
	if tr == false then surface.DrawRect(x + w - r, y, r, r) surface.SetMaterial(circle) else surface.DrawTexturedRectUV(x + w - r, y, r, r, 0.5, 0, 1, 0.5) end
	if bl == false then surface.DrawRect(x, y + h - r, r, r) surface.SetMaterial(circle) else surface.DrawTexturedRectUV(x, y + h - r, r, r, 0, 0.5, 0.5, 1) end
	if br == false then surface.DrawRect(x + w - r, y + h - r, r, r) else surface.DrawTexturedRectUV(x + w - r, y + h - r, r, r, 0.5, 0.5, 1, 1) end
end

-- rounded rectangle, optionally with a thick (comic) border
function UI.Round(x, y, w, h, r, fill, border, bw)
	x, y, w, h = math.floor(x), math.floor(y), math.floor(w), math.floor(h)
	if w <= 0 or h <= 0 then return end
	r = math.max(0, math.floor(math.min(r or 0, h / 2, w / 2)))
	fill = solid(fill)
	if not border then
		UI.Box(r, x, y, w, h, fill)
		return
	end
	border = solid(border)
	local t = bw or UI.BW()
	if w <= t * 2 or h <= t * 2 then UI.Box(r, x, y, w, h, border) return end
	if fill.a >= 255 then
		UI.Box(r, x, y, w, h, border)
		UI.Box(math.max(0, r - t), x + t, y + t, w - t * 2, h - t * 2, fill)
	else
		-- see-through fill: the border is a ring of quads so it doesn't show through. The fill
		-- goes one pixel under it: side by side, the corners let the background through
		local u = border.a >= 200 and t - 1 or t
		UI.Box(math.max(0, r - u), x + u, y + u, w - u * 2, h - u * 2, fill)
		UI.Ring(x, y, w, h, r, t, border)
	end
end

-- outline of a rounded box (thickness t) drawn as quads along the edge
local ringPoly = {}
for i = 1, 4 do ringPoly[i] = { x = 0, y = 0 } end
local function quad(ax, ay, bx, by, cx, cy, dx, dy)
	ringPoly[1].x, ringPoly[1].y = ax, ay
	ringPoly[2].x, ringPoly[2].y = bx, by
	ringPoly[3].x, ringPoly[3].y = cx, cy
	ringPoly[4].x, ringPoly[4].y = dx, dy
	surface.DrawPoly(ringPoly)
end
function UI.Ring(x, y, w, h, r, t, col)
	surface.SetDrawColor(col)
	draw.NoTexture()
	r = math.max(r, t)
	local SEG = math.Clamp(math.ceil(r / 2), 6, 24)
	-- straight edges
	surface.DrawRect(x + r, y, w - r * 2, t)
	surface.DrawRect(x + r, y + h - t, w - r * 2, t)
	surface.DrawRect(x, y + r, t, h - r * 2)
	surface.DrawRect(x + w - t, y + r, t, h - r * 2)
	-- corners (centre, start angle): a wide faint pass under the real one softens the edge
	for pass = 1, 2 do
		local ro, ri = pass == 1 and r + 0.5 or r - 0.2, pass == 1 and r - t - 0.5 or r - t + 0.2
		surface.SetDrawColor(col.r, col.g, col.b, (col.a or 255) * (pass == 1 and 0.4 or 0.85))
		for _, c in ipairs({ { x + r, y + r, 180 }, { x + w - r, y + r, 270 }, { x + w - r, y + h - r, 0 }, { x + r, y + h - r, 90 } }) do
			for i = 0, SEG - 1 do
				local a1 = math.rad(c[3] + 90 * i / SEG)
				local a2 = math.rad(c[3] + 90 * (i + 1) / SEG)
				local c1, s1, c2, s2 = math.cos(a1), math.sin(a1), math.cos(a2), math.sin(a2)
				-- clockwise winding: outer a1 -> outer a2 -> inner a2 -> inner a1
				quad(c[1] + c1 * ro, c[2] + s1 * ro, c[1] + c2 * ro, c[2] + s2 * ro, c[1] + c2 * ri, c[2] + s2 * ri, c[1] + c1 * ri, c[2] + s1 * ri)
			end
		end
	end
end

-- hard comic shadow: the same rounded box, offset down-right, in ink
function UI.Shadow(x, y, w, h, r, off, a)
	off = off or P.S(4)
	if off <= 0 then return end
	UI.Box(math.max(0, math.floor(math.min(r or 0, h / 2, w / 2))), math.floor(x + off), math.floor(y + off), math.floor(w), math.floor(h), Color(C.ink.r, C.ink.g, C.ink.b, a or 200))
end

-- the points of a rounded rectangle, clockwise (u, v = the part of a picture, 0 - 1)
local function roundPts(x, y, w, h, r, u1, v1, u2, v2)
	local pts = {}
	r = math.max(0, math.min(r, w / 2, h / 2))
	local n = math.Clamp(math.ceil(r / 2), 3, 24)
	for _, c in ipairs({ { x + r, y + r, 180 }, { x + w - r, y + r, 270 }, { x + w - r, y + h - r, 0 }, { x + r, y + h - r, 90 } }) do
		for i = 0, n do
			local a = math.rad(c[3] + 90 * i / n)
			local px, py = c[1] + math.cos(a) * r, c[2] + math.sin(a) * r
			pts[#pts + 1] = { x = px, y = py, u = u1 and u1 + (u2 - u1) * (px - x) / w, v = v1 and v1 + (v2 - v1) * (py - y) / h }
		end
	end
	return pts
end

-- a picture with round corners that fills the whole box: what doesn't fit its shape is cut
-- from the sides, never stretched
function UI.RoundPic(mat, x, y, w, h, r, a)
	x, y, w, h = math.floor(x), math.floor(y), math.floor(w), math.floor(h)
	local mw, mh = math.max(1, mat:Width()), math.max(1, mat:Height())
	local u, v = 0, 0
	if mw / mh > w / h then u = (1 - (w / h) / (mw / mh)) / 2 else v = (1 - (mw / mh) / (w / h)) / 2 end
	surface.SetMaterial(mat)
	surface.SetDrawColor(255, 255, 255, a or 255)
	surface.DrawPoly(roundPts(x, y, w, h, r, u, v, 1 - u, 1 - v))
end

-- a comic card: hard shadow + fill + thick border
-- A see-through card would show its own shadow through it, so the shadow and the border are
-- only drawn outside the inner shape, and the fill only inside it. The inner shape is a
-- polygon: the corners of draw.RoundedBox are squares with a picture, and the stencil took
-- the whole square (a piece of the shadow was missing in each corner).
function UI.Comic(x, y, w, h, r, fill, border, off, a)
	if not (fill and fill.a and fill.a < 250 and border) then
		UI.Shadow(x, y, w, h, r, off, a)
		UI.Round(x, y, w, h, r, fill, border)
		return
	end
	x, y, w, h = math.floor(x), math.floor(y), math.floor(w), math.floor(h)
	local t = UI.BW()
	if w <= t * 2 or h <= t * 2 then return end
	r = math.max(0, math.floor(math.min(r or 0, h / 2, w / 2)))
	render.ClearStencil()
	render.SetStencilEnable(true)
	render.SetStencilWriteMask(255)
	render.SetStencilTestMask(255)
	render.SetStencilReferenceValue(1)
	render.SetStencilFailOperation(STENCIL_KEEP)
	render.SetStencilZFailOperation(STENCIL_KEEP)
	render.SetStencilPassOperation(STENCIL_REPLACE)
	render.SetStencilCompareFunction(STENCIL_ALWAYS)
	draw.NoTexture()
	surface.SetDrawColor(0, 0, 0, 1)
	surface.DrawPoly(roundPts(x + t, y + t, w - t * 2, h - t * 2, math.max(0, r - t)))
	render.SetStencilPassOperation(STENCIL_KEEP)
	render.SetStencilCompareFunction(STENCIL_NOTEQUAL)
	UI.Shadow(x, y, w, h, r, off, a)
	UI.Box(r, x, y, w, h, solid(border))
	render.SetStencilCompareFunction(STENCIL_EQUAL)
	surface.SetDrawColor(fill)
	surface.DrawRect(x + t, y + t, w - t * 2, h - t * 2)
	render.SetStencilEnable(false)
end

-- 1.0 used cut corners; everything that called it now gets soft rounded corners
function UI.Notch(x, y, w, h, cut, fill, border)
	UI.Round(x, y, w, h, math.max(cut or 0, P.S(8)), fill, border)
end

function UI.Rect(x, y, w, h, col)
	surface.SetDrawColor(col)
	surface.DrawRect(x, y, w, h)
end

function UI.Outline(x, y, w, h, col, t)
	surface.SetDrawColor(col)
	surface.DrawOutlinedRect(x, y, w, h, t or 1)
end

-- a card / window background (comic: hard shadow + thick border)
-- (the shadow stays inside w x h, so a card painted over a whole panel isn't clipped)
function UI.Tablet(x, y, w, h, fill, trim)
	local off = P.S(4)
	UI.Comic(x, y, w - off, h - off, P.S(12), fill or C.panel, trim or C.line, off)
end

-- the whole screen blurred and dark, for screens without a window. The panel has to be at 0, 0
local blurMat, gradUp, gradDown = Material("pp/blurscreen"), Material("vgui/gradient-u"), Material("vgui/gradient-d")
function UI.Backdrop(w, h, amount)
	surface.SetDrawColor(255, 255, 255)
	surface.SetMaterial(blurMat)
	for i = 1, 3 do
		blurMat:SetFloat("$blur", amount * i / 3)
		blurMat:Recompute()
		render.UpdateScreenEffectTexture()
		surface.DrawTexturedRect(0, 0, w, h)
	end
	-- the game mixes colours in a brighter way than a picture editor: it needs a strong dark
	surface.SetDrawColor(9, 7, 17, 212)
	surface.DrawRect(0, 0, w, h)
	surface.SetDrawColor(6, 4, 12, 200)
	surface.SetMaterial(gradUp)
	surface.DrawTexturedRect(0, 0, w, h * 0.3)
	surface.SetMaterial(gradDown)
	surface.DrawTexturedRect(0, h * 0.75, w, h * 0.25)
end

-- a big window: light outline, deeper shadow
function UI.Window(x, y, w, h, fill)
	UI.Comic(x, y, w, h, P.S(16), fill or Color(C.bg.r, C.bg.g, C.bg.b, 244), C.edge, P.S(6), 220)
end

-- springy 0..1 curve (overshoots a little, like a cartoon pop)
function UI.EaseBack(t)
	t = math.Clamp(t, 0, 1)
	local c1, c3 = 1.70158, 2.70158
	return 1 + c3 * (t - 1) ^ 3 + c1 * (t - 1) ^ 2
end

-- UI.Tween(pnl, dur, step(pnl, k), done(pnl)): runs `step` every frame with k
-- going 0 -> 1, then `done`. It runs on its own DrawOverlay hook (not the panel's
-- Think, which screens replace freely, and it keeps going with the game paused),
-- so an animation can't stop halfway and leave a panel invisible or out of place.
local tweens = {}
local function tweenStep()
	local now = RealTime()
	for pnl, a in pairs(tweens) do
		if not IsValid(pnl) then
			tweens[pnl] = nil
		else
			local k = (now - a.start) / a.dur
			if k >= 1 then
				tweens[pnl] = nil
				a.step(pnl, 1)
				if a.done then a.done(pnl) end
			elseif k >= 0 then
				a.step(pnl, k)
			end
		end
	end
	if next(tweens) == nil then hook.Remove("DrawOverlay", "Praetor.Tween") end
end
function UI.Tween(pnl, dur, step, done, delay)
	if not IsValid(pnl) then return end
	-- a new tween on the same panel finishes the old one first
	local old = tweens[pnl]
	if old then tweens[pnl] = nil old.step(pnl, 1) if old.done then old.done(pnl) end end
	tweens[pnl] = { start = RealTime() + (delay or 0), dur = math.max(0.01, dur or 0.3), step = step, done = done }
	hook.Add("DrawOverlay", "Praetor.Tween", function()
		local ok, err = pcall(tweenStep)
		if not ok then
			-- never leave a panel half animated because of an error: jump to the end
			local list = tweens
			tweens = {}
			hook.Remove("DrawOverlay", "Praetor.Tween")
			for p, b in pairs(list) do
				if IsValid(p) then pcall(b.step, p, 1) if b.done then pcall(b.done, p) end end
			end
			ErrorNoHalt("[Praetor] animation: " .. tostring(err) .. "\n")
		end
	end)
end

-- Makes a panel pop in: fades in and springs up from a little below.
function UI.PopIn(pnl, dur, delay)
	if not IsValid(pnl) then return end
	local x, y = pnl:GetPos()
	local dy = P.S(18)
	pnl:SetAlpha(0)
	pnl:SetPos(x, y + dy)
	UI.Tween(pnl, dur or 0.32, function(p, k)
		p:SetPos(x, math.Round(y + dy * (1 - UI.EaseBack(k))))
		p:SetAlpha(math.min(255, 255 * k * 2))
	end, function(p)
		p:SetPos(x, y)
		p:SetAlpha(255)
	end, delay)
end

-- thin divider
function UI.Rule(x, y, w, col)
	surface.SetDrawColor(col or C.line)
	surface.DrawRect(x, y, w, 1)
end

-- (1.0 drew a pixel laurel; kept so old calls don't break, it draws nothing)
function UI.Laurel() return 0 end

function UI.Text(t, font, x, y, col, ax, ay)
	return draw.SimpleText(t, font, x, y, col or C.text, ax or TEXT_ALIGN_LEFT, ay or TEXT_ALIGN_TOP)
end

function UI.TextShadow(t, font, x, y, col, ax, ay)
	draw.SimpleText(t, font, x + 1, y + 2, C.shadow, ax or TEXT_ALIGN_LEFT, ay or TEXT_ALIGN_TOP)
	return draw.SimpleText(t, font, x, y, col or C.text, ax or TEXT_ALIGN_LEFT, ay or TEXT_ALIGN_TOP)
end

-- Cuts text with "..." so it fits in `w` pixels.
function UI.Fit(text, font, w)
	text = tostring(text or "")
	surface.SetFont(font)
	if surface.GetTextSize(text) <= w then return text end
	local chars = P.Chars(text)
	local lo, hi = 0, #chars
	while lo < hi do
		local mid = math.ceil((lo + hi) / 2)
		if surface.GetTextSize(table.concat(chars, "", 1, mid) .. "...") <= w then lo = mid else hi = mid - 1 end
	end
	return table.concat(chars, "", 1, lo) .. "..."
end

-- The same, but tries smaller fonts before cutting: returns the text and the font.
local SMALLER = { ["Praetor.H2"] = "Praetor.H3", ["Praetor.H3"] = "Praetor.SmallB", ["Praetor.BodyB"] = "Praetor.SmallB", ["Praetor.Body"] = "Praetor.Small", ["Praetor.SmallB"] = "Praetor.Tiny", ["Praetor.Small"] = "Praetor.Tiny" }
function UI.FitFont(text, font, w)
	text = tostring(text or "")
	if text == "" then return text, font end
	local f = font
	while f do
		surface.SetFont(f)
		if surface.GetTextSize(text) <= w then return text, f end
		font, f = f, SMALLER[f]
	end
	return UI.Fit(text, font, w), font
end

-- Player names: cut with "..." to fit `maxW` and drawn with a font that has the
-- letters (names in Russian, Japanese, Arabic... don't turn into boxes).
-- height of one line of a font (the Praetor fonts are taller than their size, so
-- stacks of name / rank / SteamID are placed from this, not from a fixed number)
function UI.FontH(font)
	surface.SetFont(font)
	local _, h = surface.GetTextSize("ÁgjM")
	return h
end

-- height of a line of a name: names with Cyrillic, Asian... letters use a taller font
function UI.NameH(text, font)
	text = tostring(text or "")
	if UI.PlainName then text = UI.PlainName(text) end
	return UI.FontH(UI.FontFor and UI.FontFor(text, font) or font)
end

function UI.Name(text, font, x, y, col, ax, ay, maxW, shadow)
	text = tostring(text or "")
	if UI.PlainName then text = UI.PlainName(text) end
	local f = UI.FontFor and UI.FontFor(text, font) or font
	if maxW then text = UI.Fit(text, f, maxW) end
	if shadow then draw.SimpleText(text, f, x + 1, y + 1, Color(0, 0, 0, 160), ax, ay) end
	draw.SimpleText(text, f, x, y, col, ax, ay)
	surface.SetFont(f)
	return surface.GetTextSize(text)
end

-- Word wrap: returns a list of lines.
function UI.Wrap(text, font, w)
	surface.SetFont(font)
	local lines = {}
	for para in (tostring(text) .. "\n"):gmatch("(.-)\n") do
		local cur = ""
		for word in para:gmatch("%S+") do
			local try = cur == "" and word or (cur .. " " .. word)
			if surface.GetTextSize(try) <= w then
				cur = try
			else
				if cur ~= "" then lines[#lines + 1] = cur end
				-- very long words are cut
				while surface.GetTextSize(word) > w and #word > 1 do
					local fit = UI.Fit(word, font, w):gsub("%.%.%.$", "")
					if fit == "" then break end
					lines[#lines + 1] = fit
					word = word:sub(#fit + 1)
				end
				cur = word
			end
		end
		lines[#lines + 1] = cur
	end
	return lines
end

-- ------------------------------------------------------------------ sounds

UI.Sounds = {
	hover = "praetor/hover.ogg",
	toggle = "praetor/toggle.ogg",
	click = "praetor/click.ogg",
	open = "praetor/open.ogg",
	close = "praetor/close.ogg",
	tab = "praetor/tab.ogg",
	notify = "praetor/notify.ogg",
	report = "praetor/report.ogg",
	gavel = "praetor/gavel.ogg",
	warn = "praetor/warn.ogg",
	error = "praetor/error.ogg",
	ok = "praetor/ok.ogg",
	seal = "praetor/seal.ogg",
	chat = "praetor/chat.ogg",
}

local soundVar = CreateClientConVar("praetor_sounds", "1", true, false, "Praetor interface sounds")
local soundVol = CreateClientConVar("praetor_sounds_volume", "100", true, false, "Volume of the Praetor interface sounds (0 - 100)", 0, 100)
-- below 100% the sound goes through a sound channel, which takes a volume;
-- one channel per sound is kept and replayed so hovering does not open the file every time
local channels = {}
function UI.Sound(name)
	if not soundVar:GetBool() then return end
	local s = UI.Sounds[name]
	if not s then return end
	local vol = math.Clamp(soundVol:GetFloat(), 0, 100) / 100
	if vol >= 0.99 then surface.PlaySound(s) return end
	if vol <= 0 then return end
	local ch = channels[name]
	if IsValid(ch) then
		ch:SetVolume(vol)
		ch:SetTime(0)
		ch:Play()
		return
	end
	sound.PlayFile("sound/" .. s, "noblock", function(c)
		if not IsValid(c) then return end
		channels[name] = c
		c:SetVolume(vol)
		c:Play()
	end)
end

-- rank badge helpers
function UI.RankStyle(rank)
	local r = istable(rank) and rank or P.Ranks[rank or "user"]
	if not r then return { text = tostring(rank or "?"), c1 = { r = 200, g = 200, b = 200 }, fx = "none" }, "leaf" end
	local s = r.style or { text = r.display or r.name, c1 = { r = 200, g = 200, b = 200 } }
	return s, r.icon
end

-- the badge shown for a player: owners get the "Owner" badge (gold, crown),
-- everyone else the style of their rank
local ownerStyle = { text = "Owner", c1 = { r = 240, g = 176, b = 64 }, c2 = { r = 255, g = 222, b = 140 }, fx = "shine" }
function UI.PlayerRankStyle(ply)
	if IsValid(ply) and P.IsOwner(ply) then
		ownerStyle.text = P.L("owner")
		return ownerStyle, "crown"
	end
	return UI.RankStyle(IsValid(ply) and ply:GetUserGroup() or "user")
end

-- RealFrameTime: FrameTime stops while the game is paused or slowed down, and
-- hover highlights stayed lit on the menu buttons
function UI.Lerp(cur, target, speed)
	-- the same curve at any frame rate
	local v = Lerp(1 - math.exp(-math.min(RealFrameTime(), 0.1) * (speed or 12)), cur or 0, target)
	if math.abs(v - target) < 0.004 then return target end
	return v
end

-- ------------------------------------------------------------------ avatar textures
-- A Steam avatar copied into a small render target, so the same picture can be
-- drawn any number of times in one frame (one AvatarImage panel can only be in
-- one place: the chat showed the picture on a single line). Drawn with round
-- corners and an optional coloured frame by UI.DrawAvatar.
local AV_SIZE = 64
local avTex = {}

local function avatarTex(sid, ply)
	if not sid then return nil end
	local a = avTex[sid]
	if a and IsValid(a.panel) then
		a.used = RealTime()
		return a
	end
	local name = "praetor_av_" .. sid
	local rt = GetRenderTargetEx(name, AV_SIZE, AV_SIZE, RT_SIZE_LITERAL, MATERIAL_RT_DEPTH_NONE, 2, 0, IMAGE_FORMAT_RGBA8888)
	local mat = CreateMaterial(name .. "_m", "UnlitGeneric", {
		["$basetexture"] = rt:GetName(), ["$translucent"] = "1", ["$vertexcolor"] = "1", ["$vertexalpha"] = "1",
	})
	local panel = vgui.Create("AvatarImage")
	panel:SetSize(AV_SIZE, AV_SIZE)
	if IsValid(ply) then panel:SetPlayer(ply, 64) else panel:SetSteamID(sid, 64) end
	panel:SetPaintedManually(true)
	a = { rt = rt, mat = mat, panel = panel, born = RealTime(), nextDraw = 0, used = RealTime(), ready = false }
	avTex[sid] = a
	return a
end
UI.AvatarTex = avatarTex

-- Steam downloads the picture in the background: copy it often at first, then
-- rarely; pictures nobody drew for 5 minutes are thrown away.
hook.Add("HUDPaint", "Praetor.AvatarTex", function()
	local now = RealTime()
	for sid, a in pairs(avTex) do
		if not IsValid(a.panel) or now - a.used > 300 then
			if IsValid(a.panel) then a.panel:Remove() end
			avTex[sid] = nil
		elseif now >= a.nextDraw then
			a.nextDraw = now + ((now - a.born < 12) and 0.4 or 20)
			render.PushRenderTarget(a.rt)
			render.OverrideAlphaWriteEnable(true, true)
			render.Clear(0, 0, 0, 0)
			cam.Start2D()
				a.panel:SetPos(0, 0)
				a.panel:PaintManual()
			cam.End2D()
			render.OverrideAlphaWriteEnable(false)
			render.PopRenderTarget()
			a.ready = true
		end
	end
end)

local polyCache = {}
local function roundPoly(x, y, s, r)
	local key = s .. ":" .. r
	local base = polyCache[key]
	if not base then
		base = {}
		local corners = { { s - r, r, -90 }, { s - r, s - r, 0 }, { r, s - r, 90 }, { r, r, 180 } }
		for _, c in ipairs(corners) do
			for i = 0, 5 do
				local ang = math.rad(c[3] + 90 * i / 5)
				base[#base + 1] = { c[1] + math.cos(ang) * r, c[2] + math.sin(ang) * r }
			end
		end
		polyCache[key] = base
	end
	local pts = {}
	for i, p in ipairs(base) do pts[i] = { x = x + p[1], y = y + p[2] } end
	return pts
end

-- the initial on a colour taken from the name (bots, or while Steam loads)
local function letterAvatar(name, x, y, size, alpha, r)
	local c = HSVToColor((tonumber(util.CRC(name or "?")) or 0) % 360, 0.45, 0.62)
	UI.Round(x, y, size, size, r, Color(c.r, c.g, c.b, alpha))
	local font = size >= 30 and "Praetor.BodyB" or "Praetor.Tiny"
	draw.SimpleText(string.upper(P.Chars(name or "?")[1] or "?"), font, x + size / 2, y + size / 2, Color(255, 255, 255, alpha), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

-- UI.DrawAvatar(sid64, ply, x, y, size, alpha 0-255, frameColour or nil, name for the letter)
function UI.DrawAvatar(sid, ply, x, y, size, alpha, frame, name)
	alpha = alpha or 255
	x, y, size = math.floor(x), math.floor(y), math.floor(size)
	local r = math.max(2, math.floor(size * 0.24))
	if frame then
		UI.Round(x - 2, y - 2, size + 4, size + 4, r + 2, Color(frame.r, frame.g, frame.b, alpha))
		UI.Round(x - 1, y - 1, size + 2, size + 2, r + 1, Color(10, 11, 14, alpha))
	end
	local bot = IsValid(ply) and ply:IsBot()
	local a = (not bot) and avatarTex(sid, ply) or nil
	if not a or not a.ready then
		letterAvatar(name or (IsValid(ply) and ply:Nick()) or "?", x, y, size, alpha, r)
		return
	end
	render.ClearStencil()
	render.SetStencilEnable(true)
	render.SetStencilWriteMask(255)
	render.SetStencilTestMask(255)
	render.SetStencilReferenceValue(1)
	render.SetStencilCompareFunction(STENCIL_ALWAYS)
	render.SetStencilPassOperation(STENCIL_REPLACE)
	render.SetStencilFailOperation(STENCIL_KEEP)
	render.SetStencilZFailOperation(STENCIL_REPLACE)
	draw.NoTexture()
	surface.SetDrawColor(0, 0, 0, 1)
	surface.DrawPoly(roundPoly(x, y, size, r))
	render.SetStencilCompareFunction(STENCIL_EQUAL)
	render.SetStencilPassOperation(STENCIL_KEEP)
	surface.SetMaterial(a.mat)
	surface.SetDrawColor(255, 255, 255, alpha)
	surface.DrawTexturedRect(x, y, size, size)
	render.SetStencilEnable(false)
end

-- frame colour of a player: their rank colour (owners gold)
function UI.AvatarFrame(ply)
	local style = UI.PlayerRankStyle(ply)
	local c = style and style.c1
	if not c then return C.lineL end
	return Color(c.r or 200, c.g or 200, c.b or 200)
end
