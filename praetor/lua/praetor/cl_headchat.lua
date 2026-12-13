-- Praetor: the speech bubble on top of the tag (cl_overhead.lua).
--   * somebody is typing: three dots jumping;
--   * they sent it: the same bubble writes the message, letter by letter, and closes.
-- It only shows messages this player also gets in the chat, and never what is still being
-- typed (the server only knows "typing" or "not typing").
local P = Praetor
local UI = P.UI
local C = UI.C

-- ------------------------------------------------------------------ telling the server

local want, sent, sentAt, changedAt = false, false, 0, 0

local function sync()
	if want == sent or not IsValid(LocalPlayer()) then return end
	-- at most two messages a second; the timer below sends what is left
	if RealTime() - sentAt < 0.5 then return end
	sent, sentAt = want, RealTime()
	P.Request("typing", { on = want })
end

hook.Add("ChatTextChanged", "Praetor.Typing", function(text)
	text = P.Trim(tostring(text or ""))
	-- commands and the staff chat are nobody else's business
	local hidden = text:find("^[!/@%.]") or (P.ChatBox and P.ChatBox.chan == "staff")
	want = text ~= "" and not hidden
	changedAt = RealTime()
	sync()
end)
hook.Add("FinishChat", "Praetor.Typing", function() want = false sync() end)
timer.Create("Praetor.Typing", 0.5, 0, function()
	-- stopped writing with the box open
	if want and RealTime() - changedAt > 6 then want = false end
	sync()
end)

-- ------------------------------------------------------------------ the bubbles

local FONT = "Praetor.OH.Chat"
local LINE, PADX, PADY, MAXW, LINES = 54, 34, 22, 900, 3
local DOTS_W, DOTS_H = 150, 76
local said = {}

local function plain(text)
	text = tostring(text or ""):gsub("[%c]", " "):gsub("%s+", " ")
	return P.Trim(text)
end

-- a message this player can read: it goes over the head of who said it
function P.HeadSay(ply, text)
	if not IsValid(ply) or P.Setting("overhead_bubble") == false then return end
	text = plain(text)
	if text == "" or text:find("^[!/]") then return end
	local lines = UI.Wrap(UI.Fit(text, FONT, MAXW * LINES), FONT, MAXW)
	if #lines > LINES then
		local last = lines[LINES]
		for i = #lines, LINES + 1, -1 do lines[i] = nil end
		lines[LINES] = UI.Fit(last .. " ....", FONT, MAXW):gsub("[%s%.]+$", "") .. "..."
	end
	-- lines of about the same length, instead of one word alone at the bottom
	if #lines == 2 then
		for w = MAXW * 0.5, MAXW, 30 do
			local try = UI.Wrap(text, FONT, w)
			if #try == 2 then lines = try break end
		end
	end
	local n = 0
	local rows = {}
	for i, l in ipairs(lines) do
		rows[i] = { chars = P.Chars(l), from = n }
		n = n + #rows[i].chars
	end
	local write = math.Clamp(n / 34, 0.3, 2.2)
	local old = said[ply]
	said[ply] = { rows = rows, n = n, at = RealTime(), write = write, till = RealTime() + write + math.Clamp(2.2 + n * 0.055, 2.8, 8),
		w = old and old.w, h = old and old.h, open = old and old.open }
end

hook.Add("EntityRemoved", "Praetor.HeadChat", function(e) said[e] = nil end)

local function triangle(x1, y1, x2, y2, x3, y3, col)
	draw.NoTexture()
	surface.SetDrawColor(col)
	surface.DrawPoly({ { x = x1, y = y1 }, { x = x2, y = y2 }, { x = x3, y = y3 } })
end

-- draws inside the 3D2D of the tag; `bottom` = the top of what is already there
function P.HeadBubble(ply, alpha, bottom)
	local now = RealTime()
	local b = said[ply]
	local msg = b and b.rows and now < b.till
	local typing = not msg and P.Setting("overhead_typing") ~= false and ply:GetNW2Bool("pr_typing", false)
	if not msg and not typing and not b then return end
	if not b then b = {} said[ply] = b end

	-- what is written up to now, and the size it needs
	local tw, th = b.w or DOTS_W, b.h or DOTS_H
	local shown, inner
	if msg then
		shown = math.min(b.n, math.floor((now - b.at) / b.write * b.n) + 1)
		surface.SetFont(FONT)
		local wide, rows = 0, 0
		for _, r in ipairs(b.rows) do
			local k = math.min(#r.chars, shown - r.from)
			if k <= 0 then break end
			if r.k ~= k then
				r.k, r.text = k, table.concat(r.chars, "", 1, k)
				r.w = surface.GetTextSize(r.text)
			end
			wide, rows = math.max(wide, r.w), rows + 1
		end
		inner = wide
		tw, th = math.max(DOTS_W, wide + PADX * 2), rows * LINE + PADY * 2
	elseif typing then
		tw, th = DOTS_W, DOTS_H
	end
	-- the first frame starts at the right size; after that it stretches
	b.w = b.w and UI.Lerp(b.w, tw, 16) or tw
	b.h = b.h and UI.Lerp(b.h, th, 16) or th
	b.open = math.Approach(b.open or 0, (msg or typing) and 1 or 0, FrameTime() * ((msg or typing) and 5 or 6.5))
	if b.open <= 0 then
		if not msg and not typing then said[ply] = nil end
		return
	end
	local closing = not msg and not typing
	local k = closing and b.open * b.open or UI.EaseBack(b.open)
	local a = alpha * math.min(1, b.open * 2)
	local A = 255 * a

	-- it grows out of the tip of the tail
	local w, h = b.w * (0.35 + 0.65 * k), b.h * (0.35 + 0.65 * k)
	local tip = bottom - 8
	local TAIL = 26 * k
	local x, y = -w / 2, tip - TAIL - h
	local ink = Color(C.ink.r, C.ink.g, C.ink.b, A)
	local paper = Color(C.ivory.r, C.ivory.g, C.ivory.b, A)
	UI.Round(x + 9, y + 9, w, h, 34, Color(C.ink.r, C.ink.g, C.ink.b, 150 * a))
	triangle(-26, y + h - 8, 34, y + h - 8, -4, tip + 8, ink)
	UI.Round(x, y, w, h, 34, paper, ink, 6)
	triangle(-16, y + h - 8, 22, y + h - 8, -2, tip - 5, paper)

	if closing then return end
	if msg then
		local ty = y + PADY + LINE / 2
		local tx = #b.rows == 1 and math.max(-b.w / 2 + PADX, -inner / 2) or -b.w / 2 + PADX
		for _, r in ipairs(b.rows) do
			if not r.text or r.from >= shown then break end
			draw.SimpleText(r.text, FONT, tx, ty, ink, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			ty = ty + LINE
		end
	else
		for i = -1, 1 do
			-- one after another, with a short rest between jumps
			local p = (now * 1.25 - (i + 1) * 0.14) % 1
			local jump = p < 0.5 and math.sin(p / 0.5 * math.pi) or 0
			local r = 10 + 2 * jump
			local c = P.LerpColor(jump, C.bronzeD, C.bronze)
			UI.Round(i * 34 - r, y + h / 2 - r - jump * 13 + 3, r * 2, r * 2, r, Color(c.r, c.g, c.b, A))
		end
	end
end
