-- Praetor: what a jailed player sees: a prison record at the bottom of the screen with
-- the time left (live) or "Permanent", who jailed them and the reason; and the sign
-- that floats over the cell (drawn by the praetor_jail entity) for everyone else.
local P = Praetor
local UI = P.UI
local C = UI.C

-- time left, length, who and why, from the values the server sets on the player
function P.JailInfo(ply)
	local endT = ply:GetNW2Float("pr_jailend", 0)
	local perm = endT <= 0
	local by = ply:GetNW2String("pr_jailby", "")
	local reason = ply:GetNW2String("pr_jailr", "")
	return {
		perm = perm,
		left = perm and 0 or math.max(0, endT - CurTime()),
		len = ply:GetNW2Float("pr_jaillen", 0),
		by = by ~= "" and by or "?",
		bySid = ply:GetNW2String("pr_jailbysid", ""),
		reason = reason ~= "" and reason or P.L("jail_no_reason"),
	}
end

-- 75 -> "01:15", 3725 -> "1:02:05", 90000 -> "1d 01:00:00"
local function clock(sec)
	sec = math.max(0, math.ceil(sec))
	local d = math.floor(sec / 86400)
	local h = math.floor(sec % 86400 / 3600)
	local m = math.floor(sec % 3600 / 60)
	local s = sec % 60
	if d > 0 then return string.format("%dd %02d:%02d:%02d", d, h, m, s) end
	if h > 0 then return string.format("%d:%02d:%02d", h, m, s) end
	return string.format("%02d:%02d", m, s)
end
P.JailClock = clock

-- text in at most `max` lines of `w` pixels. Tries each font in turn and keeps the
-- first where everything fits; if not even the smallest does, the last line ends in
-- "...". So a long reason (or one giant word) never leaves its box.
local function fitLines(text, fonts, w, max)
	local lines, font
	for _, f in ipairs(fonts) do
		lines, font = UI.Wrap(text, f, w), f
		if #lines <= max then return lines, f end
	end
	local out = {}
	for i = 1, max - 1 do out[i] = lines[i] end
	out[max] = UI.Fit(table.concat(lines, " ", max), font, w)
	return out, font
end

local function fontH(f)
	surface.SetFont(f)
	local _, h = surface.GetTextSize("ÁgjM")
	return h
end

-- ------------------------------------------------------------------ sign over the cell
-- drawn in 3D2D (big fonts, small scale); centred on x = 0, bottom at y = 0:
-- a red band with PRESO and the time, then the name, who jailed them and the reason.
-- Every line is placed from the real height of its font, and nothing is wider than the sign.
local SIGN_MAXW = 860
function P.DrawJailSign(ply, info)
	local pad, maxW = 34, SIGN_MAXW
	local name = UI.PlainName and UI.PlainName(ply:Nick()) or ply:Nick()
	local time = info.perm and P.L("jail_perm") or clock(info.left)
	local tag = P.L("jail_sign")
	local by = P.L("jail_by") .. " " .. info.by

	surface.SetFont("Praetor.OH.Tag")
	local tagW, timeW = surface.GetTextSize(tag), surface.GetTextSize(time)
	local nameFont = UI.FontFor and UI.FontFor(name, "Praetor.OH.Name") or "Praetor.OH.Name"
	surface.SetFont(nameFont)
	local nameW = surface.GetTextSize(name)
	surface.SetFont("Praetor.OH.Small")
	local byW = surface.GetTextSize(by)
	local lines = fitLines(info.reason, { "Praetor.OH.Small" }, maxW - 60, 3)
	surface.SetFont("Praetor.OH.Small")
	local reasonW = 0
	for _, l in ipairs(lines) do reasonW = math.max(reasonW, (surface.GetTextSize(l))) end

	local inner = math.Clamp(math.max(tagW + timeW + 48 + 14 + 60, nameW, byW, reasonW + 60), 420, maxW)
	local bandH, nameH, lineH = 76, fontH(nameFont), fontH("Praetor.OH.Small")
	local boxH = #lines * lineH + 28
	local w = inner + pad * 2
	local h = bandH + 14 + nameH + lineH + 16 + boxH + pad
	local x, y = -w / 2, -h

	UI.Round(x + 10, y + 12, w, h, 26, Color(C.ink.r, C.ink.g, C.ink.b, 200))
	UI.Round(x, y, w, h, 26, Color(C.panel.r, C.panel.g, C.panel.b, 252), C.ink, 6)
	draw.RoundedBoxEx(20, x + 6, y + 6, w - 12, bandH - 6, C.crimson, true, true, false, false)
	UI.Icon("jail", x + pad, y + (bandH - 48) / 2 + 3, 48)
	draw.SimpleText(tag, "Praetor.OH.Tag", x + pad + 62, y + bandH / 2 + 3, color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	UI.Round(x + w - pad - timeW - 34, y + 15, timeW + 40, bandH - 26, 25, Color(C.ink.r, C.ink.g, C.ink.b, 150))
	draw.SimpleText(time, "Praetor.OH.Tag", x + w - pad - 14, y + bandH / 2 + 3, info.perm and C.amber or color_white, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)

	local cy = y + bandH + 14
	UI.Name(name, "Praetor.OH.Name", 0, cy, C.ivory, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP, inner)
	cy = cy + nameH
	UI.Name(by, "Praetor.OH.Small", 0, cy, C.bronzeL, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP, inner)
	cy = cy + lineH + 16
	UI.Round(x + pad, cy, inner, boxH, 16, C.bg, C.line, 3)
	for i, l in ipairs(lines) do
		draw.SimpleText(l, "Praetor.OH.Small", 0, cy + 14 + (i - 1) * lineH, C.text, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
	end
end

-- ------------------------------------------------------------------ card for the prisoner
-- A prison record: the mug shot (the Steam picture in front of a height chart, behind
-- bars), the time left in big numbers with how much already passed and the time of the
-- day you get out, the staff member who jailed you, and the reason in its own box.
local fade, slam = 0, 0

local function mugshot(x, y, w, h, ply, a, A)
	UI.Round(x, y, w, h, P.S(10), A(C.bg), A(C.ink), P.S(2))
	-- height chart
	local rows = 7
	for i = 1, rows - 1 do
		local ly = y + h * i / rows
		UI.Rect(x + P.S(4), ly, w - P.S(8), 1, A(C.line, 0.9))
		UI.Rect(x + P.S(4), ly, P.S(i % 2 == 0 and 10 or 6), 2, A(C.lineL, 0.8))
	end
	local size = math.floor(math.min(w, h) * 0.72)
	UI.DrawAvatar(ply:SteamID64(), ply, x + (w - size) / 2, y + (h - size) / 2, size, 255 * a, C.ink)
	-- the bars drop when you are jailed
	local n, drop = 5, UI.EaseBack(slam)
	local bh = (h - P.S(6)) * math.Clamp(drop, 0, 1)
	for i = 1, n do
		local bx = x + w * i / (n + 1) - P.S(2)
		UI.Round(bx + P.S(1), y + P.S(3), P.S(4), bh, P.S(2), A(C.ink, 0.7))
		UI.Round(bx, y + P.S(3), P.S(4), bh, P.S(2), A(Color(128, 122, 152)))
		UI.Rect(bx + P.S(1), y + P.S(4), math.max(1, P.S(1)), math.max(0, bh - P.S(2)), A(Color(190, 186, 212)))
	end
	for _, f in ipairs({ 0.22, 0.78 }) do
		if bh > h * f then UI.Round(x + P.S(3), y + h * f - P.S(2), w - P.S(6), P.S(5), P.S(2), A(Color(104, 98, 130)), A(C.ink, 0.8), 1) end
	end
end

hook.Add("HUDPaint", "Praetor.JailHUD", function()
	local me = LocalPlayer()
	if not IsValid(me) then return end
	local jailed = me:GetNW2Bool("pr_jailed")
	fade = math.Approach(fade, jailed and 1 or 0, FrameTime() * 4)
	slam = jailed and fade >= 1 and math.Approach(slam, 1, FrameTime() * 2.5) or (jailed and slam or 0)
	if fade <= 0 then return end
	local a, S = fade, P.S
	local info = P.JailInfo(me)
	local function A(c, k) return Color(c.r, c.g, c.b, (c.a or 255) * a * (k or 1)) end

	-- sizes first, from the real height of the fonts
	local w = math.min(ScrW() - S(40), S(560))
	local pad, gap = S(14), S(14)
	local headH, mugW = S(38), S(118)
	local inner = w - pad * 2
	local rw = inner - mugW - gap -- the column beside the picture
	local tinyH, smallH, boldH = fontH("Praetor.Tiny"), fontH("Praetor.Small"), fontH("Praetor.BodyB")
	local timeFont = info.perm and "Praetor.Num" or "Praetor.Hero"
	local timeH = fontH(timeFont)
	local staffH = S(46)
	local colH = tinyH + timeH + S(4) + S(12) + S(4) + smallH + S(10) + staffH
	local reason, rFont = fitLines(info.reason, { "Praetor.Body", "Praetor.Small" }, inner - S(28), 4)
	local rLineH = fontH(rFont)
	local boxH = S(8) + tinyH + S(3) + #reason * rLineH + S(10)
	local h = headH + pad + colH + gap + boxH + pad
	local x = math.floor((ScrW() - w) / 2)
	local y = math.floor(ScrH() - h - S(84) + (1 - a) * S(30))

	UI.Comic(x, y, w, h, S(16), A(C.panel, 0.97), A(C.edge), S(5), 200 * a)
	-- header: JAILED, and the record number on the right
	local bw = UI.BW()
	draw.RoundedBoxEx(S(13), x + bw, y + bw, w - bw * 2, headH - bw, A(C.crimson), true, true, false, false)
	for i = 0, 5 do -- hazard stripes fading to the right
		local sx = x + w - S(150) + i * S(26)
		draw.NoTexture()
		surface.SetDrawColor(A(C.ink, 0.1))
		surface.DrawPoly({ { x = sx + S(12), y = y + bw }, { x = sx + S(25), y = y + bw }, { x = sx + S(13), y = y + headH }, { x = sx, y = y + headH } })
	end
	UI.Icon("jail", x + pad, y + (headH - 24) / 2, 24, Color(255, 255, 255, 255 * a))
	local num = "Nº " .. string.format("%05d", (tonumber(util.CRC(me:SteamID64() or "0")) or 0) % 100000)
	surface.SetFont("Praetor.Tag")
	local numW = surface.GetTextSize(num) + S(18)
	UI.Round(x + w - pad - numW, y + (headH - S(22)) / 2 + 1, numW, S(22), S(11), A(C.ink, 0.65))
	UI.Text(num, "Praetor.Tag", x + w - pad - numW / 2, y + headH / 2 + 1, A(color_white), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	UI.Text(UI.Fit(P.L("jail_hud_title"), "Praetor.H2", inner - S(34) - numW - S(10)), "Praetor.H2", x + pad + S(34), y + headH / 2 + 1, A(color_white), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

	-- picture
	local cy = y + headH + pad
	mugshot(x + pad, cy, mugW, colH, me, a, A)

	-- time left
	local rx = x + pad + mugW + gap
	UI.Text(UI.Fit(P.Upper(P.L("jail_left")), "Praetor.Tiny", rw), "Praetor.Tiny", rx, cy, A(C.muted))
	local ty = cy + tinyH
	local timeTxt = info.perm and P.L("jail_perm") or clock(info.left)
	local timeCol = info.perm and C.amber or C.ivory
	if not info.perm and info.left <= 10 then
		timeCol = P.LerpColor(math.abs(math.sin(RealTime() * 5)), C.ivory, C.laurel)
	end
	UI.Text(UI.Fit(timeTxt, timeFont, rw), timeFont, rx + S(2), ty + S(2), A(C.ink))
	UI.Text(UI.Fit(timeTxt, timeFont, rw), timeFont, rx, ty, A(timeCol))
	local by = ty + timeH + S(4)
	local frac = info.perm and 1 or (info.len > 0 and math.Clamp(1 - info.left / info.len, 0, 1) or 0)
	UI.Round(rx, by, rw, S(12), S(6), A(C.bg), A(C.ink), 2)
	if frac > 0 then UI.Round(rx + 2, by + 2, math.max(S(8), (rw - 4) * frac), S(12) - 4, S(5), A(info.perm and C.amber or C.bronze)) end
	by = by + S(12) + S(4)
	if info.perm then
		UI.Text(UI.Fit(P.L("jail_perm_sub"), "Praetor.Small", rw), "Praetor.Small", rx, by, A(C.muted))
	else
		local total = P.L("jail_total") .. ": " .. P.FormatDuration(math.max(1, math.ceil(info.len / 60)), P.L("jail_perm"))
		local out = P.L("jail_out", { V = os.date("%H:%M", os.time() + math.ceil(info.left)) })
		surface.SetFont("Praetor.Small")
		local ow = surface.GetTextSize(out)
		UI.Text(out, "Praetor.Small", rx + rw, by, A(C.laurel), TEXT_ALIGN_RIGHT)
		UI.Text(UI.Fit(total, "Praetor.Small", rw - ow - S(10)), "Praetor.Small", rx, by, A(C.muted))
	end

	-- who jailed you
	local sy = by + smallH + S(10)
	UI.Round(rx, sy, rw, staffH, S(10), A(C.panel2), A(C.line))
	local staff = info.bySid ~= "" and player.GetBySteamID64(info.bySid) or nil
	local av = staffH - S(12)
	if info.bySid ~= "" then
		UI.DrawAvatar(info.bySid, IsValid(staff) and staff or nil, rx + S(7), sy + S(6), av, 255 * a, IsValid(staff) and UI.AvatarFrame(staff) or C.lineL, info.by)
	else
		UI.Icon("gavel", rx + S(7) + (av - 24) / 2, sy + (staffH - 24) / 2, 24, Color(255, 255, 255, 255 * a))
	end
	local nx = rx + S(7) + av + S(10)
	local nw = rx + rw - nx - S(8)
	if IsValid(staff) then
		local style, icon = UI.PlayerRankStyle(staff)
		local bwid = UI.BadgeWidth(style, icon, "Praetor.Tiny", S(18))
		if bwid < nw * 0.5 then
			UI.Badge(style, icon, "Praetor.Tiny", rx + rw - S(8) - bwid, sy + (staffH - S(18)) / 2, S(18))
			nw = nw - bwid - S(8)
		end
	end
	local ny = sy + (staffH - tinyH - boldH) / 2
	UI.Text(UI.Fit(P.Upper(P.L("jail_by")), "Praetor.Tiny", nw), "Praetor.Tiny", nx, ny, A(C.muted))
	UI.Name(info.by, "Praetor.BodyB", nx, ny + tinyH, A(C.ivory), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP, nw)

	-- reason
	local bx, oy = x + pad, cy + colH + gap
	UI.Round(bx, oy, inner, boxH, S(10), A(C.bg), A(C.line))
	UI.Round(bx + S(7), oy + S(8), S(4), boxH - S(16), S(2), A(C.crimson))
	UI.Text(P.Upper(P.L("jail_reason")), "Praetor.Tiny", bx + S(19), oy + S(8), A(C.muted))
	for i, l in ipairs(reason) do
		UI.Text(l, rFont, bx + S(19), oy + S(8) + tinyH + S(3) + (i - 1) * rLineH, A(C.text))
	end
end)
