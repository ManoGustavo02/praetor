-- Praetor: what the seasonal events draw in the game (TAB and chat), in the same
-- cartoon style of the loading screen: flat colours and a thick dark outline.
--   UI.EventSky(store, ev, x, y, w, h, n)   things that move: snow, confetti, bats...
--   UI.EventString(ev, x, y, w, k)          hangs from an edge: lights, flags, streamers
--   UI.EventHat(ev, x, y, size)             worn by a picture whose corner is at x, y
-- A player can turn them off only for themself (praetor_events 0).
local P = Praetor
local UI = P.UI
local C = UI.C

local var = CreateClientConVar("praetor_events", "1", true, false, "Seasonal decorations of Praetor in the TAB and the chat")
function UI.Event(place)
	if not var:GetBool() then return nil end
	return P.EventFor(place)
end

UI.EventInfo = {
	christmas = { col = Color(232, 52, 63), icon = "gift" },
	newyear = { col = Color(233, 169, 28), icon = "confetti" },
	carnival = { col = Color(255, 79, 180), icon = "confetti" },
	easter = { col = Color(255, 124, 192), icon = "egg" },
	halloween = { col = Color(255, 138, 42), icon = "ghost" },
	junina = { col = Color(240, 162, 26), icon = "flame" },
}

-- ------------------------------------------------------------------ shapes

local sin, cos, floor, max, min, rand = math.sin, math.cos, math.floor, math.max, math.min, math.Rand
local INK = C.ink

local function disc(x, y, r, col) draw.RoundedBox(floor(r), floor(x - r), floor(y - r), floor(r * 2), floor(r * 2), col) end

-- a shape from pairs of numbers, with an outline: the same shape drawn bigger behind
local function shape(pts, col, line)
	local poly, cx, cy = {}, 0, 0
	for i = 1, #pts, 2 do
		poly[#poly + 1] = { x = pts[i], y = pts[i + 1] }
		cx, cy = cx + pts[i], cy + pts[i + 1]
	end
	cx, cy = cx / #poly, cy / #poly
	draw.NoTexture()
	if line and line > 0 then
		local big = {}
		for i, p in ipairs(poly) do
			local dx, dy = p.x - cx, p.y - cy
			local l = max(0.01, math.sqrt(dx * dx + dy * dy))
			big[i] = { x = p.x + dx / l * line * 1.5, y = p.y + dy / l * line * 1.5 }
		end
		surface.SetDrawColor(INK.r, INK.g, INK.b, col.a or 255)
		surface.DrawPoly(big)
	end
	surface.SetDrawColor(col)
	surface.DrawPoly(poly)
end

local PARTY = { Color(255, 79, 180), Color(255, 210, 63), Color(75, 224, 138), Color(74, 168, 255), Color(255, 154, 66), Color(169, 139, 255) }
local GOLD = { Color(255, 210, 63), Color(255, 255, 255), Color(233, 169, 28) }
local EGGS = { { Color(255, 179, 217), Color(255, 111, 174) }, { Color(168, 230, 255), Color(74, 168, 255) }, { Color(255, 241, 168), Color(255, 191, 47) }, { Color(195, 247, 200), Color(63, 207, 116) }, { Color(224, 204, 255), Color(154, 107, 255) } }

-- ------------------------------------------------------------------ what moves

local function pick(t) return t[math.random(#t)] end

local NEW = {
	christmas = function(q, w, h) q.r, q.v, q.s = rand(1, 3), rand(16, 42), rand(0, 6) end,
	confetti = function(q) q.v, q.vx, q.s, q.c, q.sz = rand(26, 60), rand(-10, 10), rand(0, 6), pick(PARTY), rand(5, 9) end,
	newyear = function(q) q.v, q.vx, q.s, q.c, q.sz = rand(18, 44), rand(-8, 8), rand(0, 6), pick(GOLD), rand(4, 7) end,
	easter = function(q) q.v, q.s, q.c, q.sz = rand(14, 30), rand(0, 6), pick(EGGS), rand(6, 10) end,
	halloween = function(q, w, h) q.vx, q.s, q.sz, q.amp = rand(26, 60), rand(0, 6), rand(8, 14), rand(6, 18) end,
	junina = function(q) q.v, q.s, q.r, q.life = -rand(18, 46), rand(0, 6), rand(1, 2.4), rand(2, 5) q.max = q.life end,
}
NEW.carnival = NEW.confetti

local function reset(q, ev, w, h, any)
	q.x, q.y = rand(0, w), any and rand(0, h) or (ev == "junina" and h + 4 or -12)
	if ev == "halloween" then q.x, q.y = any and rand(0, w) or -30, rand(h * 0.08, h * 0.75) end
	NEW[ev](q, w, h)
end

-- store: a table that belongs to the caller (it keeps the pieces). a = opacity 0 - 1
function UI.EventSky(store, ev, x, y, w, h, n, a)
	if not NEW[ev] or w < 10 or h < 10 then return end
	a = a or 1
	local S = P.S(100) / 100
	if store.ev ~= ev or store.n ~= n or not store.list then
		store.ev, store.n, store.list, store.t = ev, n, {}, RealTime()
		for i = 1, n do store.list[i] = {} reset(store.list[i], ev, w, h, true) end
	end
	local now = RealTime()
	local dt = math.Clamp(now - (store.t or now), 0, 0.1)
	store.t = now
	for _, q in ipairs(store.list) do
		if ev == "halloween" then
			q.x = q.x + q.vx * dt * S
			if q.x > w + 30 then reset(q, ev, w, h) end
		else
			q.y = q.y + q.v * dt * S
			q.x = q.x + ((q.vx or 0) + sin(now * 1.4 + q.s) * 10) * dt * S
			if q.y > h + 14 or (q.v < 0 and q.y < -6) then reset(q, ev, w, h) end
		end
		local px, py = x + q.x, y + q.y
		if ev == "christmas" then
			disc(px, py, max(1, q.r * S), Color(255, 255, 255, 170 * a))
		elseif ev == "easter" then
			local s = q.sz * S
			local ww, hh = floor(s * 1.5), floor(s * 2)
			draw.RoundedBox(floor(ww / 2), px - 1, py - 1, ww + 2, hh + 2, Color(INK.r, INK.g, INK.b, 230 * a))
			draw.RoundedBox(floor(ww / 2), px, py, ww, hh, Color(q.c[1].r, q.c[1].g, q.c[1].b, 235 * a))
			UI.Rect(px + 1, py + hh * 0.42, ww - 2, max(2, hh * 0.18), Color(q.c[2].r, q.c[2].g, q.c[2].b, 235 * a))
		elseif ev == "halloween" then
			local s = q.sz * S
			local by = py + sin(now * 1.6 + q.s) * q.amp * S
			local flap = sin(now * 11 + q.s) * s * 0.55
			local col = Color(74, 53, 112, 220 * a)
			shape({ px, by, px - s * 2, by - s * 0.4 + flap, px - s * 1.1, by + s * 0.5 + flap * 0.4 }, col, 1)
			shape({ px, by, px + s * 1.1, by + s * 0.5 + flap * 0.4, px + s * 2, by - s * 0.4 + flap }, col, 1)
			disc(px, by + s * 0.1, s * 0.42, Color(96, 72, 142, 235 * a))
		elseif ev == "junina" then
			q.life = q.life - dt
			if q.life <= 0 then reset(q, ev, w, h) end
			local k = math.Clamp(q.life / q.max, 0, 1) * a
			disc(px, py, max(2, q.r * 2.4 * S), Color(255, 150, 50, 50 * k))
			disc(px, py, max(1, q.r * S), Color(255, 210, 110, 220 * k))
		else
			-- confetti: the width goes in and out, like paper turning in the air
			local s = q.sz * S
			draw.NoTexture()
			surface.SetDrawColor(q.c.r, q.c.g, q.c.b, 225 * a)
			surface.DrawTexturedRectRotated(px, py, max(1, s * math.abs(cos(now * 3 + q.s))), s * 0.6, (now * 70 + q.s * 60) % 360)
		end
	end
end

-- ------------------------------------------------------------------ what hangs

local LIGHTS = { Color(255, 77, 94), Color(75, 224, 138), Color(255, 210, 63), Color(74, 168, 255), Color(255, 154, 66) }

-- k = size (1 = the TAB, smaller in the chat). Everything stays between y and y + 26 * k.
function UI.EventString(ev, x, y, w, k, a)
	a = a or 1
	local s = P.S(100) / 100 * (k or 1)
	local now = RealTime()
	if ev == "christmas" or ev == "junina" then
		local seg = max(60 * s, w / max(1, floor(w / (150 * s) + 0.5)))
		local sag = 9 * s
		local cord = ev == "christmas" and Color(63, 143, 90, 255 * a) or Color(217, 201, 168, 255 * a)
		local n = 0
		local px, py
		local steps = floor(w / (6 * s))
		for i = 0, steps do
			local cx = x + w * i / steps
			local t = ((cx - x) % seg) / seg
			local cy = y + 4 * t * (1 - t) * sag
			if px then UI.Rect(px, min(py, cy), cx - px + 1, max(2, floor(2 * s)), cord) end
			px, py = cx, cy
		end
		local per = ev == "christmas" and 5 or 7
		for i = 0, floor(w / seg * per + 0.01) do
			local cx = x + seg * i / per
			if i % per ~= 0 and cx < x + w - 4 * s then
				local t = (i % per) / per
				local cy = y + 4 * t * (1 - t) * sag
				n = n + 1
				if ev == "christmas" then
					local c = LIGHTS[n % #LIGHTS + 1]
					local on = (floor(now * 1.3) + n) % 2 == 0
					local bw, bh = floor(8 * s), floor(12 * s)
					if on then draw.RoundedBox(floor(9 * s), cx - 9 * s, cy + 1 * s, floor(18 * s), floor(20 * s), Color(c.r, c.g, c.b, 46 * a)) end
					UI.Rect(cx - 2 * s, cy + 1, max(3, 4 * s), max(2, 4 * s), Color(59, 53, 80, 255 * a))
					draw.RoundedBox(floor(bw / 2) + 1, cx - bw / 2 - 1, cy + 4 * s - 1, bw + 2, bh + 2, Color(INK.r, INK.g, INK.b, 255 * a))
					draw.RoundedBox(floor(bw / 2), cx - bw / 2, cy + 4 * s, bw, bh, on and Color(c.r, c.g, c.b, 255 * a) or Color(c.r * 0.45, c.g * 0.45, c.b * 0.45, 255 * a))
					if on then UI.Rect(cx - bw / 4, cy + 6 * s, max(1, 2 * s), max(2, 4 * s), Color(255, 255, 255, 170 * a)) end
				else
					local c = PARTY[n % #PARTY + 1]
					local fw, fh = 15 * s, 17 * s
					local sw = sin(now * 1.7 + n * 0.8) * 2 * s
					shape({ cx - fw / 2, cy, cx + fw / 2, cy, cx + sw, cy + fh }, Color(c.r, c.g, c.b, 255 * a), max(1, s))
				end
			end
		end
	elseif ev == "carnival" or ev == "newyear" then
		local cols = ev == "carnival" and PARTY or GOLD
		local n = floor(w / (64 * s))
		for i = 1, n do
			local cx = x + w * (i - 0.5) / n
			local len = floor((10 + math.abs(sin(i * 7.3)) * 15) * s)
			local c = cols[i % #cols + 1]
			for j = 0, len, 2 do
				local off = sin(j * 0.42 / s + now * 1.2 + i) * 4 * s
				UI.Rect(cx + off - 1, y + j, floor(5 * s), 3, Color(INK.r, INK.g, INK.b, 120 * a))
				UI.Rect(cx + off, y + j, floor(3 * s), 2, Color(c.r, c.g, c.b, 255 * a))
			end
		end
	elseif ev == "halloween" then
		-- a web in each corner and a spider that goes up and down
		for _, side in ipairs({ 1, -1 }) do
			local ox = side == 1 and x or x + w
			surface.SetDrawColor(216, 210, 238, 120 * a)
			for i = 0, 3 do
				local an = math.rad(8 + i * 24)
				surface.DrawLine(ox, y, ox + cos(an) * 40 * s * side, y + sin(an) * 26 * s)
			end
			for r = 1, 3 do
				for i = 0, 2 do
					local a1, a2 = math.rad(8 + i * 24), math.rad(32 + i * 24)
					local d = r * 12 * s
					surface.DrawLine(ox + cos(a1) * d * side, y + sin(a1) * d * 0.65, ox + cos(a2) * d * side, y + sin(a2) * d * 0.65)
				end
			end
		end
		local cx, cy = x + w * 0.62, y + (13 + sin(now * 0.9) * 5) * s
		UI.Rect(cx, y, 1, cy - y, Color(216, 210, 238, 170 * a))
		surface.SetDrawColor(157, 132, 224, 255 * a)
		for _, d in ipairs({ -1, 1 }) do
			for i = -1, 1 do surface.DrawLine(cx, cy, cx + d * 9 * s, cy + (i * 5 - 2) * s) end
		end
		disc(cx, cy, 5 * s, Color(INK.r, INK.g, INK.b, 255 * a))
		disc(cx, cy, 4 * s, Color(96, 72, 142, 255 * a))
		UI.Rect(cx - 2 * s, cy - 1, 2, 2, Color(255, 77, 94, 255 * a))
		UI.Rect(cx + 1 * s, cy - 1, 2, 2, Color(255, 77, 94, 255 * a))
	elseif ev == "easter" then
		local n = floor(w / (30 * s))
		for i = 0, n - 1 do
			local cx, c = x + w * (i + 0.5) / n, EGGS[i % #EGGS + 1]
			local ew, eh = floor(11 * s), floor(15 * s)
			local ey = y + math.abs(sin(now * 1.3 + i * 0.9)) * 3 * s
			draw.RoundedBox(floor(ew / 2) + 1, cx - ew / 2 - 1, ey - 1, ew + 2, eh + 2, Color(INK.r, INK.g, INK.b, 255 * a))
			draw.RoundedBox(floor(ew / 2), cx - ew / 2, ey, ew, eh, Color(c[1].r, c[1].g, c[1].b, 255 * a))
			UI.Rect(cx - ew / 2 + 1, ey + eh * 0.42, ew - 2, max(2, 3 * s), Color(c[2].r, c[2].g, c[2].b, 255 * a))
		end
	end
end

-- ------------------------------------------------------------------ what is worn

-- over a picture `size` wide whose top left corner is x, y
function UI.EventHat(ev, x, y, size)
	local k = size / 44
	local function p(list)
		local o = {}
		for i = 1, #list, 2 do o[i], o[i + 1] = x + list[i] * k, y + list[i + 1] * k end
		return o
	end
	if ev == "christmas" then
		shape(p({ -5, 7, 4, -9, 17, -14, 27, -6, 31, 4 }), Color(232, 52, 63), 1.6)
		shape(p({ 17, -14, 33, -12, 38, -1, 27, -4 }), Color(200, 38, 52), 1.6)
		draw.RoundedBox(floor(5 * k), x - 8 * k, y + 1 * k, 42 * k, 10 * k, INK)
		draw.RoundedBox(floor(4 * k), x - 6.5 * k, y + 2.5 * k, 39 * k, 7 * k, color_white)
		disc(x + 38 * k, y + 1 * k, 5.6 * k, INK)
		disc(x + 38 * k, y + 1 * k, 4.2 * k, color_white)
	elseif ev == "newyear" then
		shape(p({ 6, 5, 20, -19, 36, 5 }), Color(74, 168, 255), 1.6)
		shape(p({ 12, -5, 28, -5, 31, 0, 9, 0 }), Color(255, 210, 63))
		disc(x + 20 * k, y - 19 * k, 5 * k, INK)
		disc(x + 20 * k, y - 19 * k, 3.6 * k, Color(255, 77, 94))
	elseif ev == "easter" then
		for _, ex in ipairs({ 7, 26 }) do
			draw.RoundedBox(floor(6 * k), x + (ex - 1.5) * k, y - 21.5 * k, 14 * k, 27 * k, INK)
			draw.RoundedBox(floor(5 * k), x + ex * k, y - 20 * k, 11 * k, 25 * k, color_white)
			draw.RoundedBox(floor(3 * k), x + (ex + 3) * k, y - 15 * k, 5 * k, 18 * k, Color(255, 179, 217))
		end
	elseif ev == "halloween" then
		local ox, oy = x + 30 * k, y + 27 * k
		UI.Rect(ox + 8 * k, oy - 5 * k, 4 * k, 7 * k, Color(86, 150, 70))
		draw.RoundedBox(floor(9 * k), ox - 1.5 * k, oy - 1.5 * k, 23 * k, 21 * k, INK)
		draw.RoundedBox(floor(8 * k), ox, oy, 20 * k, 18 * k, Color(255, 138, 42))
		shape({ ox + 3.5 * k, oy + 8 * k, ox + 6 * k, oy + 4 * k, ox + 8.5 * k, oy + 8 * k }, Color(60, 22, 8))
		shape({ ox + 11.5 * k, oy + 8 * k, ox + 14 * k, oy + 4 * k, ox + 16.5 * k, oy + 8 * k }, Color(60, 22, 8))
		shape({ ox + 4 * k, oy + 11 * k, ox + 16 * k, oy + 11 * k, ox + 12 * k, oy + 15 * k, ox + 8 * k, oy + 15 * k }, Color(60, 22, 8))
	elseif ev == "junina" then
		draw.RoundedBox(floor(4 * k), x - 8 * k, y - 1 * k, 60 * k, 9 * k, INK)
		draw.RoundedBox(floor(3 * k), x - 6.5 * k, y + 0.5 * k, 57 * k, 6 * k, Color(232, 192, 106))
		shape(p({ 8, 1, 11, -13, 33, -13, 36, 1 }), Color(242, 207, 122), 1.6)
		shape(p({ 9, -5, 35, -5, 36, 1, 8, 1 }), Color(232, 52, 63))
	elseif ev == "carnival" then
		local ox, oy = x + 18 * k, y + 28 * k
		shape({ ox, oy, ox + 8 * k, oy - 3 * k, ox + 15 * k, oy, ox + 22 * k, oy - 3 * k, ox + 30 * k, oy, ox + 25 * k, oy + 12 * k, ox + 15 * k, oy + 8 * k, ox + 5 * k, oy + 12 * k }, Color(169, 139, 255), 1.6)
		disc(ox + 8 * k, oy + 4 * k, 3 * k, Color(18, 14, 32))
		disc(ox + 22 * k, oy + 4 * k, 3 * k, Color(18, 14, 32))
	end
end
