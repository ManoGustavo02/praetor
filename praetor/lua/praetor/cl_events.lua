-- Praetor: what the seasonal events draw in the game (TAB and chat), in the same
-- cartoon style of the loading screen. The pictures are in materials/praetor/events
-- (made by _fontes/eventos.py).
--   UI.EventSky(store, ev, x, y, w, h, n, a)   things that move: snow, confetti, bats...
--   UI.EventScene(store, ev, w, h, margin)     the same for a whole screen (Halloween has its own)
--   UI.EventString(store, ev, x, y, w, k, a)   stands on the top edge of a window (y = the edge):
--                                              posts with a string of lights, flags, pumpkins...
--   UI.EventPic(ev, x, y, size)                a sticker on a picture whose corner is at x, y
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

-- ------------------------------------------------------------------ pictures

local sin, cos, abs, floor, max, min, rand = math.sin, math.cos, math.abs, math.floor, math.max, math.min, math.Rand
local INK = C.ink
local WHITE = Color(255, 255, 255)
local mats = {}

-- one picture with its centre at cx, cy, turned by `ang`, tinted with `col`. Positions
-- with decimals are fine (drawn as a polygon), so slow things don't move in steps.
local function spr(name, cx, cy, w, h, ang, col, a)
	local m = mats[name]
	if not m then
		m = Material("praetor/events/" .. name .. ".png", "smooth mips")
		mats[name] = m
	end
	if m:IsError() then return end
	surface.SetMaterial(m)
	surface.SetDrawColor(col.r, col.g, col.b, 255 * (a or 1))
	surface.DrawTexturedRectRotated(cx, cy, w, h, ang or 0)
end

-- the same, hanging from the middle of its top (or standing on the middle of its base, up = true)
local function hang(name, x, y, w, h, ang, col, a, up)
	local r = math.rad(ang)
	local d = up and -h / 2 or h / 2
	spr(name, x + sin(r) * d, y + cos(r) * d, w, h, ang, col, a)
end

local PARTY = { Color(255, 79, 180), Color(255, 210, 63), Color(75, 224, 138), Color(74, 168, 255), Color(255, 154, 66), Color(169, 139, 255) }
local GOLD = { Color(255, 210, 63), Color(255, 255, 255), Color(233, 169, 28) }
local PETAL = { Color(255, 179, 217), Color(255, 214, 234), Color(255, 241, 168) }
local LIGHTS = { Color(255, 77, 94), Color(75, 224, 138), Color(255, 210, 63), Color(74, 168, 255), Color(255, 154, 66) }
local EGGS = { { Color(255, 179, 217), Color(255, 111, 174) }, { Color(168, 230, 255), Color(74, 168, 255) }, { Color(255, 241, 168), Color(255, 191, 47) }, { Color(195, 247, 200), Color(63, 207, 116) }, { Color(224, 204, 255), Color(154, 107, 255) } }

-- ------------------------------------------------------------------ what moves

local function pick(t) return t[math.random(#t)] end

-- v / vx = speed, sz = size, sw = how much it goes from side to side
local NEW = {
	christmas = function(q) q.sz = rand(3, 7) q.v, q.sw, q.big = 12 + q.sz * 4, rand(6, 14), math.random(7) == 1 if q.big then q.sz, q.v = rand(11, 15), rand(18, 26) end end,
	confetti = function(q) q.v, q.sw, q.c, q.sz, q.turn = rand(26, 52), rand(6, 16), pick(PARTY), rand(7, 11), rand(50, 110) end,
	newyear = function(q) q.v, q.sw, q.c, q.sz, q.turn = rand(20, 42), rand(6, 14), pick(GOLD), rand(6, 9), rand(40, 90) end,
	easter = function(q) q.v, q.sw, q.c, q.sz, q.turn = rand(14, 26), rand(16, 30), pick(PETAL), rand(8, 12), rand(20, 50) end,
	halloween = function(q) q.vx, q.sz, q.amp = rand(24, 46), rand(26, 40), rand(8, 18) end,
	junina = function(q) q.v, q.sw, q.sz = -rand(18, 40), rand(8, 18), rand(3, 5) end,
}
NEW.carnival = NEW.confetti

local function reset(q, ev, w, h, any)
	NEW[ev](q)
	q.s = rand(0, 6.28)
	if ev == "halloween" then
		q.x, q.y = any and rand(0, w) or -q.sz, rand(h * 0.12, h * 0.8)
	else
		q.x, q.y = rand(0, w), any and rand(0, h) or (q.v < 0 and h or 0)
	end
end

-- store: a table that belongs to the caller (it keeps the pieces). a = opacity 0 - 1.
-- Pieces fade in and out near the edges of the area, so none pops up or is cut.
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
	local edge = 34 * S
	for _, q in ipairs(store.list) do
		if ev == "halloween" then
			q.x = q.x + q.vx * dt * S
			if q.x > w + q.sz then reset(q, ev, w, h) end
			local k = math.Clamp(min(q.x, w - q.x) / edge, 0, 1) * a
			if k > 0 then
				-- the wings close fast and open slowly
				local flap = 0.5 + 0.5 * sin(now * 9 + q.s + 0.6 * sin(now * 9 + q.s))
				local by = y + q.y + sin(now * 1.3 + q.s) * q.amp * S - flap * 2 * S
				spr("bat", x + q.x, by, q.sz * S * (0.72 + 0.28 * flap), q.sz * 0.5 * S, sin(now * 1.3 + q.s + 1.57) * -6, WHITE, 0.6 * k)
			end
		else
			q.y = q.y + q.v * dt * S
			if q.y > h or q.y < 0 then reset(q, ev, w, h) end
			local px = x + math.Clamp(q.x + sin(now * 0.9 + q.s) * q.sw * S, q.sz, w - q.sz)
			local py = y + q.y
			local k = math.Clamp(min(q.y, h - q.y) / edge, 0, 1) * a
			local s = q.sz * S
			if ev == "christmas" then
				if q.big then spr("flake", px, py, s, s, now * 18 + q.s * 60, WHITE, 0.55 * k)
				else spr("dot", px, py, s, s, 0, WHITE, 0.7 * k) end
			elseif ev == "easter" then
				spr("petal", px, py, s, s * (0.6 + 0.4 * abs(cos(now * 1.1 + q.s))), now * q.turn + q.s * 60, q.c, 0.8 * k)
			elseif ev == "junina" then
				-- sparks of the bonfire: they go out on the way up
				k = min(1, k * 1.5 * (q.y / h)) * (0.75 + 0.25 * sin(now * 5 + q.s))
				spr("glow", px, py, s * 6, s * 6, 0, LIGHTS[5], 0.9 * k)
				spr("dot", px, py, s, s, 0, GOLD[1], k)
			else
				-- paper turning in the air: the height goes in and out
				spr("paper", px, py, s, max(1.5, s * 0.75 * abs(cos(now * 2.4 + q.s))), now * q.turn + q.s * 60, q.c, 0.85 * k)
			end
		end
	end
end

-- ------------------------------------------------------------------ a whole scene (the TAB with no window)

-- Halloween has the whole screen there: a moon, bats of many sizes (the far ones small and
-- slow), a flock that crosses the screen now and then, fog on the floor, ghosts that go up, and
-- in the corners webs, a spider and two pumpkins. Everything big stays in the margins
-- (`margin` = the empty space at each side of the list), so nothing covers what is written.
-- store.moon = { x, y, size }: the empty place the caller found for it.
local function halloweenScene(st, w, h, margin)
	local S = P.S(100) / 100
	local now = RealTime()
	if not st.bats then
		st.bats, st.ghosts, st.fog, st.at, st.t = {}, {}, {}, now, now
		for i = 1, 30 do
			-- 0 = far, 1 = close; most of them are far
			local d = rand(0, 1) ^ 2.2
			st.bats[i] = { d = d, dir = math.random(2) == 1 and 1 or -1, x = rand(0, w), y = rand(h * 0.04, h * 0.86), s = rand(0, 6.28) }
		end
		table.sort(st.bats, function(a, b) return a.d < b.d end)
		for i = 1, 5 do st.ghosts[i] = { x = rand(0.04, 0.96), t = rand(0, 1), v = rand(0.05, 0.085), sz = rand(44, 76), s = rand(0, 6.28) } end
		for i = 1, 14 do st.fog[i] = { x = rand(0, 1), v = rand(0.006, 0.016) * (i % 2 == 0 and 1 or -1), sz = rand(420, 760), y = rand(0.15, 0.6), s = rand(0, 6.28), c = i % 4 == 0 and Color(255, 138, 42) or Color(150, 110, 255) } end
	end
	local dt = math.Clamp(now - st.t, 0, 0.1)
	st.t = now
	local age = now - st.at
	local a = math.Clamp(age / 0.4, 0, 1)

	local m = st.moon
	if m then
		spr("glow", m[1], m[2], m[3] * (3.1 + 0.12 * sin(now * 0.8)), m[3] * (3.1 + 0.12 * sin(now * 0.8)), 0, Color(255, 214, 130), 0.34 * a)
		spr("moon", m[1], m[2], m[3], m[3], 8, WHITE, a)
	end
	-- fog, slow, along the floor
	for _, q in ipairs(st.fog) do
		q.x = (q.x + q.v * dt) % 1
		local sz = q.sz * S
		local k = math.Clamp(min(q.x, 1 - q.x) * 6, 0, 1)
		spr("glow", -sz / 2 + q.x * (w + sz), h - q.y * 90 * S + sin(now * 0.4 + q.s) * 10 * S, sz, sz * 0.36, 0, q.c, 0.15 * k * a)
	end
	-- ghosts come out of the fog and fade on the way up
	for _, q in ipairs(st.ghosts) do
		q.t = q.t + q.v * dt
		if q.t > 1 then q.t, q.x = 0, rand(0.04, 0.96) end
		local k = math.Clamp(min(q.t * 5, (1 - q.t) * 2.2), 0, 1)
		local lean = sin(now * 1.1 + q.s)
		spr("ghost", q.x * w + lean * 22 * S, h - q.t * h * 0.75, q.sz * S, q.sz * S, lean * -7, WHITE, 0.34 * k * a)
	end
	local function bat(x, y, sz, seed, k)
		local flap = 0.5 + 0.5 * sin(now * 9.5 + seed + 0.6 * sin(now * 9.5 + seed))
		spr("bat", x, y - flap * sz * 0.07, sz * (0.66 + 0.34 * flap), sz * 0.5, sin(now * 1.3 + seed) * -8, WHITE, k)
	end
	for _, q in ipairs(st.bats) do
		local sz = (20 + 74 * q.d) * S
		q.x = q.x + q.dir * (30 + 110 * q.d) * S * dt
		if q.x < -sz or q.x > w + sz then
			q.x, q.dir, q.y = q.dir > 0 and w + sz or -sz, -q.dir, rand(h * 0.04, h * 0.86)
		end
		bat(q.x, q.y + sin(now * (1 + q.d * 0.6) + q.s) * (10 + 26 * q.d) * S, sz, q.s, (0.4 + 0.45 * q.d) * a)
	end
	-- the flock: as soon as it opens, and then every 12 seconds, each time from the other side
	local turn = floor((age - 0.25) / 12)
	local k = ((age - 0.25) % 12) / 3.2
	if turn >= 0 and k < 1 then
		local side = turn % 2 == 0
		for i = 1, 18 do
			local kk = k * 1.25 - (i % 6) * 0.045
			if kk > 0 and kk < 1 then
				local s = i * 2.39
				local x = (side and kk or 1 - kk) * w * 1.2 - w * 0.1 + cos(s) * 90 * S
				local y = h * (0.86 - 0.62 * kk) - sin(kk * 3.14) * h * 0.08 + sin(s * 1.7) * 110 * S + sin(now * 5 + s) * 8 * S
				bat(x, y, (30 + (i * 37 % 46)) * S * (0.8 + 0.4 * kk), s, 0.85 * min(1, min(kk, 1 - kk) * 7) * a)
			end
		end
	end
	-- corners
	if margin < 120 * S then return end
	local web = min(170 * S, margin * 0.8)
	spr("web", web / 2, web / 2, web, web, 0, WHITE, 0.3 * a)
	spr("web", w - web / 2, web / 2, web, web, -90, WHITE, 0.3 * a)
	-- a spider on its thread, going up and down
	local sx = w - margin * 0.42
	local sy = (150 + 46 * sin(now * 0.7)) * S * math.Clamp(age / 0.9, 0, 1)
	surface.SetDrawColor(255, 255, 255, 110 * a)
	surface.DrawRect(floor(sx), 0, 1, floor(sy))
	spr("spider", sx, sy + 14 * S, 42 * S, 42 * S, sin(now * 1.4) * 6, WHITE, a)
	-- pumpkins on the floor, with a candle inside
	for i, q in ipairs({ { margin * 0.34, 92, 0 }, { margin * 0.74, 60, 2 }, { w - margin * 0.36, 78, 4 } }) do
		local f = 0.6 + 0.22 * sin(now * 3.1 + q[3]) + 0.1 * sin(now * 7.7 + q[3] * 2)
		local sz = q[2] * S
		local y = h - 74 * S
		spr("glow", q[1], y + sz * 0.02, sz * 1.5, sz * 0.36, 0, INK, 0.85 * a)
		spr("glow", q[1], y - sz * 0.42, sz * 2.3, sz * 2.3, 0, LIGHTS[5], 0.4 * f * a)
		hang("pic_halloween", q[1], y + sz * 0.14, sz, sz * (0.5 + 0.5 * UI.EaseBack(math.Clamp((age - 0.1 * i) / 0.45, 0, 1))), 0, WHITE, a, true)
	end
end

function UI.EventScene(store, ev, w, h, margin)
	if ev == "halloween" then return halloweenScene(store, w, h, margin) end
	UI.EventSky(store, ev, 0, 0, w, h, 60, 0.5)
end

-- ------------------------------------------------------------------ what stands on the edge

-- sizes of the design (1 = 1080p, the TAB). The string is tied 40 above the edge.
local TIE, POST = 40, { w = 32, h = 64 }
local KIND = {
	christmas = { cord = Color(63, 143, 90), gap = 29, sag = 12, dx = 3, hang = { "bulb" } },
	newyear = { cord = Color(240, 181, 44), gap = 36, sag = 10, hang = { "star", "ball" } },
	carnival = { cord = Color(255, 255, 255), gap = 19, sag = 12, hang = { "pennant" } },
	halloween = { cord = Color(107, 74, 142), gap = 42, sag = 8, dx = 1, hang = { "lantern", "ghost" } },
	junina = { cord = Color(233, 217, 184), gap = 19, sag = 12, hang = { "flag" } },
}

local function piece(ev, kind, i, x, y, s, ang, now, a)
	local w, h = 16 * s, 32 * s
	if kind == "bulb" then
		local c = LIGHTS[i % #LIGHTS + 1]
		-- the neighbours take turns, slowly: 0 = off, 1 = on
		local on = 0.5 + 0.5 * sin(now * 1.9 + (i % 2) * math.pi)
		on = on * on * (3 - 2 * on)
		local r = math.rad(ang)
		spr("glow", x + sin(r) * 14 * s, y + cos(r) * 14 * s, 40 * s, 40 * s, 0, c, 0.5 * on * a)
		local d = 0.5 + 0.5 * on
		hang("bulb", x, y, w, h, ang, Color(c.r * d, c.g * d, c.b * d), a)
		hang("bulb_cap", x, y, w, h, ang, WHITE, a)
	elseif kind == "ball" then
		hang("ball", x, y, w, h, ang, i % 4 < 2 and PARTY[4] or PARTY[1], a)
		hang("ball_cap", x, y, w, h, ang, WHITE, a)
	elseif kind == "flag" or kind == "pennant" then
		hang(kind, x, y - s, w, h, ang, PARTY[i % #PARTY + 1], a)
	else
		if kind == "lantern" then
			-- the candle inside
			local f = 0.55 + 0.25 * sin(now * 3.1 + i) + 0.1 * sin(now * 7.3 + i * 2)
			spr("glow", x, y + 16 * s, 52 * s, 52 * s, 0, LIGHTS[5], 0.45 * f * a)
		end
		hang(kind, x, y, 32 * s, 32 * s, ang, WHITE, a)
	end
end

local function easter(x, y, w, s, up, now, a)
	-- eggs and tulips take turns in the grass; a bunny looks out near the right end
	local n = max(3, floor(w / (44 * s)))
	local step = w / n
	local bunny = n - 2
	for i = 0, n - 1 do
		local cx = x + step * (i + 0.5)
		local sway = sin(now * 1.1 + i * 0.7)
		if i == bunny then
			-- breathes, and leans a little with the wind
			hang("bunny", cx, y + s, 26 * s, (39 + sin(now * 1.6)) * s * up, sway * -2, WHITE, a, true)
		elseif i % 2 == 0 then
			local c = EGGS[(i / 2) % #EGGS + 1]
			local ex, ey, es = cx, y - 12 * s * up, 26 * s
			local ang = (i % 4 == 0 and 8 or -8) + sway * 1.5
			spr("egg", ex, ey, es, es, ang, c[1], a)
			spr("egg_band", ex, ey, es, es, ang, c[2], a)
			spr("egg_shine", ex, ey, es, es, ang, WHITE, a)
		else
			local ty = y + (1 - up) * 30 * s
			hang("tulip", cx, ty, 14 * s, 28 * s, sway * -5, WHITE, a, true)
			hang("tulip_top", cx, ty, 14 * s, 28 * s, sway * -5, EGGS[((i + 1) / 2 + 2) % #EGGS + 1][2], a, true)
		end
	end
	-- the grass in front, in whole tiles
	local t = max(1, floor(w / (64 * s) + 0.5))
	local tw = w / t
	for i = 0, t - 1 do spr("grass", x + tw * (i + 0.5), y - 7 * s * up, tw + 1, 16 * s, 0, WHITE, a) end
end

-- y = the top edge of the window. k = size (1 = the TAB, smaller in the chat). Call it inside
-- DisableClipping(true): it uses 60 * k above the edge. store.at = when it started to come up.
function UI.EventString(store, ev, x, y, w, k, a)
	a = a or 1
	local s = P.S(100) / 100 * (k or 1)
	local now = RealTime()
	if store.ev ~= ev then store.ev, store.at = ev, now end
	-- everything comes up from the edge together when it opens
	local up = UI.EaseBack(math.Clamp((now - store.at - 0.08) / 0.5, 0, 1))
	a = a * math.Clamp((now - store.at) / 0.2, 0, 1)
	if ev == "easter" then return easter(x, y, w, s, up, now, a) end
	local K = KIND[ev]
	if not K then return end
	local n = max(2, floor(w / (200 * s) + 0.5))
	local x0, span = x + 14 * s, (w - 28 * s) / n
	local tie = y - TIE * s * up
	local dx = (K.dx or 0) * s
	local per = max(2, floor(span / (K.gap * s) + 0.5))
	-- wind: one slow wave that goes from left to right, the same for the string and what hangs
	local function at(i, t)
		local sag = (K.sag + sin(now * 0.9 - i * 0.8) * 1.2) * s * up
		return x0 + dx + span * (i + t), tie + 4 * t * (1 - t) * sag
	end
	-- the string: dark under, colour over
	for pass = 1, 2 do
		local th = (pass == 1 and 9 or 4.4) * s
		for i = 0, n - 1 do
			local px, py = at(i, 0)
			local steps = 14
			for j = 1, steps do
				local qx, qy = at(i, j / steps)
				local ddx, ddy = qx - px, qy - py
				spr("cord", (px + qx) / 2, (py + qy) / 2, math.sqrt(ddx * ddx + ddy * ddy) + 0.6, th, -math.deg(math.atan2(ddy, ddx)), pass == 1 and INK or K.cord, a)
				px, py = qx, qy
			end
		end
	end
	local c = 0
	for i = 0, n - 1 do
		for j = 1, per - 1 do
			local hx, hy = at(i, j / per)
			local ang = sin(now * 1.5 - (i + j / per) * 2.2) * 5
			piece(ev, K.hang[c % #K.hang + 1], c, hx, hy, s * min(1, 0.4 + 0.6 * up), ang, now, a)
			c = c + 1
		end
	end
	for i = 0, n do hang("post_" .. ev, x0 + span * i, y + s, POST.w * s, POST.h * s * up, 0, WHITE, a, true) end
end

-- ------------------------------------------------------------------ what is on the picture

-- A hat is worn by the picture: the middle of its brim goes on the top left corner, tilted, with
-- the rest of it outside. { middle of the brim in the drawing, where it goes on the picture (from
-- the corner), size, tilt }. The others are stickers on the bottom right.
local HAT = {
	christmas = { 0.58, 0.71, 0.19, 0.13, 0.92, 27 },
	newyear = { 0.49, 0.80, 0.17, 0.13, 0.80, 38 },
	junina = { 0.50, 0.70, 0.17, 0.12, 0.98, 27 },
}
function UI.EventHasHat(ev) return HAT[ev] ~= nil end
function UI.EventPic(ev, x, y, size)
	local d = HAT[ev]
	if not d then
		local sz = size * 0.66
		spr("pic_" .. ev, x + size * 0.52 + sz / 2, y + size * 0.5 + sz / 2, sz, sz, sin(RealTime() * 1.4) * 3, WHITE, 1)
		return
	end
	local sz = size * d[5]
	-- a slight sway, always around the brim: it never leaves the corner
	local ang = d[6] + sin(RealTime() * 1.3) * 2
	local r = math.rad(ang)
	local dx, dy = (0.5 - d[1]) * sz, (0.5 - d[2]) * sz
	spr("pic_" .. ev, x + size * d[3] + dx * math.cos(r) + dy * math.sin(r), y + size * d[4] - dx * math.sin(r) + dy * math.cos(r), sz, sz, ang, WHITE, 1)
end
