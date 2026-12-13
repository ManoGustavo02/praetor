-- Praetor: how the support room looks (drawn by the praetor_room entity).
-- An office: parquet floor, wood panels and painted walls, a coffered ceiling with lamps, a
-- big window over the map, a desk for the staff with the sign of the room behind it, chairs
-- for the players, a sofa, shelves, and a board with who is there and for how long.
-- Every texture and model is part of the game: nothing to download. Built as meshes once,
-- with the light worked out for each point (see cl_jailcell.lua).
local P = Praetor
local J = P.JailCell

P.SitRoom = P.SitRoom or {}
local R = P.SitRoom

-- inside: 340 x 260 x 124 units; +X is the players' side (the door is behind them)
R.X, R.Y, R.Z, R.T = 170, 130, 124, 10
local X, Y, Z, T = R.X, R.Y, R.Z, R.T
local OX, OY = X + T, Y + T
local WAIN = 40                 -- height of the wood panels
R.WIN = { -100, 60, 46, 106 }   -- the window on the +Y wall: x1, x2, z1, z2
R.DOOR = { -24, 24, 94 }        -- the door on the +X wall: y1, y2, height

local box, plate = J.Box, J.Plate

-- light(x, y, z, nx, ny, nz) -> r, g, b (0 - 255)
function R.Shape(light)
	local out = {}
	local w = R.WIN
	-- floor, ceiling
	box(out, light, -OX, -OY, -T, OX, OY, 0, { zp = "floor", zn = "outer", xp = "outer", xn = "outer", yp = "outer", yn = "outer" }, 64, 20)
	box(out, light, -OX, -OY, Z, OX, OY, Z + T, { zn = "ceil", zp = "outer", xp = "outer", xn = "outer", yp = "outer", yn = "outer" }, 128, 20)
	-- a wall, in the upper (painted) and lower (wood) halves. `side` = the face that looks in
	local function wall(x1, y1, x2, y2, side, z1, z2)
		z1, z2 = z1 or 0, z2 or Z
		if z1 < WAIN then box(out, light, x1, y1, z1, x2, y2, math.min(z2, WAIN), { [side] = "panel" }, 84, 20, WAIN) end
		if z2 > WAIN then box(out, light, x1, y1, math.max(z1, WAIN), x2, y2, z2, { [side] = "wall" }, 128, 20) end
	end
	wall(-OX, -Y, -X, Y, "xp")
	wall(X, -Y, OX, Y, "xn")
	wall(-X, -OY, X, -Y, "yp")
	wall(-X, Y, w[1], OY, "yn")
	wall(w[2], Y, X, OY, "yn")
	wall(w[1], Y, w[2], OY, "yn", 0, w[3])
	wall(w[1], Y, w[2], OY, "yn", w[4], Z)
	-- outside
	box(out, light, -OX, -OY, 0, OX, OY, Z, { xp = "outer", xn = "outer", yn = "outer" }, 128, 40)
	box(out, light, -OX, OY - 0.1, 0, w[1], OY, Z, { yp = "outer" }, 128, 40)
	box(out, light, w[2], OY - 0.1, 0, OX, OY, Z, { yp = "outer" }, 128, 40)
	box(out, light, w[1], OY - 0.1, 0, w[2], OY, w[3], { yp = "outer" }, 128, 40)
	box(out, light, w[1], OY - 0.1, w[4], w[2], OY, Z, { yp = "outer" }, 128, 40)

	-- wood trims: skirting, rail over the panels, crown under the ceiling
	local function trim(z1, z2, d)
		box(out, light, -X, -Y, z1, -X + d, Y, z2, { xp = "trim", zp = "trim", zn = "trim" }, 64, 24)
		local dy1, dy2 = R.DOOR[1] - 5, R.DOOR[2] + 5
		if z1 < R.DOOR[3] then
			box(out, light, X - d, -Y, z1, X, dy1, z2, { xn = "trim", zp = "trim", zn = "trim" }, 64, 24)
			box(out, light, X - d, dy2, z1, X, Y, z2, { xn = "trim", zp = "trim", zn = "trim" }, 64, 24)
		else box(out, light, X - d, -Y, z1, X, Y, z2, { xn = "trim", zp = "trim", zn = "trim" }, 64, 24) end
		box(out, light, -X, -Y, z1, X, -Y + d, z2, { yp = "trim", zp = "trim", zn = "trim" }, 64, 24)
		box(out, light, -X, Y - d, z1, X, Y, z2, { yn = "trim", zp = "trim", zn = "trim" }, 64, 24)
	end
	trim(0, 6, 1.6)
	trim(WAIN - 1.5, WAIN + 2, 2)
	trim(Z - 6, Z, 3)

	-- the window: deep frame, sill, two posts and a bar
	local a, b, c, d = w[1], w[2], w[3], w[4]
	box(out, light, a - 4, Y - 2, c - 4, b + 4, OY, c, "trim", 64, 24)
	box(out, light, a - 4, Y - 2, d, b + 4, OY, d + 4, "trim", 64, 24)
	box(out, light, a - 4, Y - 2, c, a, OY, d, "trim", 64, 24)
	box(out, light, b, Y - 2, c, b + 4, OY, d, "trim", 64, 24)
	box(out, light, a - 7, Y - 8, c - 5.5, b + 7, Y, c - 4, "trim", 64, 24)
	for i = 1, 2 do
		local x = a + (b - a) * i / 3
		box(out, light, x - 1.2, Y + 2, c, x + 1.2, Y + 5, d, "trim", 64, 24)
	end
	box(out, light, a, Y + 2.2, c + (d - c) * 0.68, b, Y + 4.8, c + (d - c) * 0.68 + 1.8, "trim", 64, 24)

	-- the door: frame, the picture of a panelled door and a handle
	local y1, y2, dz = R.DOOR[1], R.DOOR[2], R.DOOR[3]
	box(out, light, X - 3, y1 - 5, 0, X, y1, dz + 5, "trim", 64, 24)
	box(out, light, X - 3, y2, 0, X, y2 + 5, dz + 5, "trim", 64, 24)
	box(out, light, X - 3, y1 - 5, dz, X, y2 + 5, dz + 5, "trim", 64, 24)
	plate(out, "door", light, { X - 1.4, y1, dz }, { 0, y2 - y1, 0 }, { 0, 0, -dz }, { -1, 0, 0 }, { 0.02, 0.14, 0.84, 1 }, 16)

	-- rug under the chairs: a border and the middle
	box(out, light, -6, -72, 0, 128, 72, 0.5, { zp = "gold", xn = "gold", xp = "gold", yp = "gold", yn = "gold" }, 64, 16)
	box(out, light, -3, -69, 0.5, 125, 69, 0.8, { zp = "rug" }, 24, 16)
	box(out, light, 4, -62, 0.8, 118, 62, 1, { zp = "gold" }, 24, 16)
	box(out, light, 5.5, -60.5, 1, 116.5, 60.5, 1.2, { zp = "rug2" }, 24, 16)

	-- ceiling lamps: a wood frame with a bright glass
	for _, l in ipairs(R.Lamps) do
		box(out, light, l[1] - 26, l[2] - 12, Z - 4, l[1] + 26, l[2] + 12, Z, "trim", 64, 16)
		box(out, function() return 255, 244, 222 end, l[1] - 23, l[2] - 9, Z - 4.4, l[1] + 23, l[2] + 9, Z - 4, "glow", 64, 30)
	end
	-- the plaque behind the staff, and the board on the side wall (the texts go over them)
	box(out, light, -X, -62, 58, -X + 2.5, 62, 100, "trim", 64, 16)
	box(out, light, -X + 2.5, -59, 61, -X + 3, 59, 97, { xp = "dark" }, 64, 16)
	box(out, light, 18, -Y, 54, 118, -Y + 2.5, 110, "trim", 64, 16)
	box(out, light, 21, -Y + 2.5, 57, 115, -Y + 3, 107, { yp = "dark" }, 64, 16)
	return out
end

R.Lamps = { { -88, 0 }, { 62, 0 } }

-- The furniture: model, x, y, z, and the turn (yaw, or { pitch, yaw, roll }). Heights are the
-- real ones of each model (_fontes/mock/mdl.py measures them; roomprev.py draws the room).
-- The chairs are not here: they are real seats, made by the server (sv_sits.lua).
R.Props = {
	{ "models/props_combine/breendesk.mdl", -62, 0, 0, 0 },
	{ "models/props_interiors/furniture_couch01a.mdl", 66, -108, 21.5, 90 },
	{ "models/props_interiors/furniture_lamp01a.mdl", 152, -114, 33.4, 0 },
	-- on the desk: the screen and the keyboard in front of the staff, the lamp at the other
	-- end, and the clock turned to whoever is being helped
	{ "models/props_lab/monitor01b.mdl", -56, -27, 36.9, 186 },
	{ "models/props_c17/computer01_keyboard.mdl", -75, -24, 31, 184 },
	{ "models/props_lab/clipboard.mdl", -74, 7, 31, 92 },
	{ "models/props_lab/desklamp01.mdl", -55, 36, 40, 205 },
	{ "models/props_combine/breenclock.mdl", -46, 4, 35.2, 0 },
	{ "models/props_junk/garbage_coffeemug001a.mdl", -66, 22, 33.9, 40 },
}

-- two bookcases behind the staff. Their boards are at these heights, from the floor
local BOARDS = { 4.6, 20.4, 36.6, 54.2, 70.4 }
local TOP = 86.8
local B = { g = "bindergreen", b = "binderblue", G = "bindergreenlabel", B = "binderbluelabel", r = "binderredlabel", a = "bindergraylabel01a", A = "bindergraylabel01b" }
-- each board: folders standing side by side from the left ("." = an empty place), and boxes
local CASES = {
	{ y = -98, boards = { "", "aaAa..BB", "rrr.gGgg", "bBbbb.aA", "GG..rrBb" }, boxes = { { 1, -13 }, { 1, -4.5 }, { 1, 11 }, { 2, 14 } } },
	{ y = 98, boards = { "", "bbB.gg..", "aAaaA.rr", "gGg.BBbb", "rr.aa.GG" }, boxes = { { 1, -11 }, { 1, 5 }, { 1, 13.5 } } },
}
for _, c in ipairs(CASES) do
	local x = -158.4
	R.Props[#R.Props + 1] = { "models/props_interiors/furniture_shelf01a.mdl", x, c.y, 43.4, 0 }
	for i, row in ipairs(c.boards) do
		for k = 1, #row do
			local m = B[row:sub(k, k)]
			if m then R.Props[#R.Props + 1] = { "models/props_lab/" .. m .. ".mdl", x + 0.6, c.y - 17.5 + (k - 1) * 4.6, BOARDS[i], 0, small = true } end
		end
	end
	for _, b in ipairs(c.boxes) do R.Props[#R.Props + 1] = { "models/props_lab/box01a.mdl", x + 1, c.y + b[2], BOARDS[b[1]] + 3.2, 4, small = true } end
end
R.Props[#R.Props + 1] = { "models/props_combine/breenglobe.mdl", -157, -98, TOP + 8.9, 20 }
R.Props[#R.Props + 1] = { "models/props_combine/breenbust.mdl", -157, 98, TOP + 14.6, 0 }

-- ------------------------------------------------------------------ light

-- s = { sky = { r, g, b } } (0 - 1), the light of the map at the window
function R.LightFn(s)
	local w = R.WIN
	local wx, wz = (w[1] + w[2]) / 2, (w[3] + w[4]) / 2
	local lamps = { { R.Lamps[1][1], R.Lamps[1][2], Z - 6, 1.02, 0.95, 0.82, 120 }, { R.Lamps[2][1], R.Lamps[2][2], Z - 6, 1.02, 0.95, 0.82, 120 },
		{ -58, 34, 44, 0.34, 0.25, 0.12, 26 }, { 152, -114, 62, 0.62, 0.46, 0.26, 46 },
		{ wx, Y - 4, wz, s.sky[1] * 0.7, s.sky[2] * 0.74, s.sky[3] * 0.85, 90 } }
	return function(x, y, z, nx, ny, nz)
		local inside = math.abs(x) <= X + 0.2 and math.abs(y) <= Y + 8 and z >= -0.2 and z <= Z + 0.2
		if not inside or math.abs(x) > X + 0.1 and nx ~= 0 then
			local k = (nz > 0.5 and 1 or nz < -0.5 and 0.45 or 0.75) * 235
			return s.sky[1] * k, s.sky[2] * k, s.sky[3] * k
		end
		local r, g, b = 0.17, 0.165, 0.18
		for _, l in ipairs(lamps) do
			local dx, dy, dz = l[1] - x, l[2] - y, l[3] - z
			local dist = math.sqrt(dx * dx + dy * dy + dz * dz)
			local face = dist > 1 and (dx * nx + dy * ny + dz * nz) / dist or 1
			local k = (0.3 + 0.7 * math.max(0, face)) / (1 + (dist / l[7]) ^ 2)
			r, g, b = r + l[4] * k, g + l[5] * k, b + l[6] * k
		end
		-- corners are darker
		local ao = 1
		if math.abs(nx) < 0.5 then ao = ao * (0.74 + 0.26 * math.min(1, math.max(0, X - math.abs(x)) / 22)) end
		if math.abs(ny) < 0.5 then ao = ao * (0.74 + 0.26 * math.min(1, math.max(0, Y - math.abs(y)) / 22)) end
		if math.abs(nz) < 0.5 then ao = ao * (0.72 + 0.28 * math.min(1, math.max(0, z) / 20)) * (0.8 + 0.2 * math.min(1, math.max(0, Z - z) / 16)) end
		-- the shade under the furniture
		if nz > 0.5 and z < 2 then
			for _, f in ipairs(R.Shades) do
				local dx, dy = math.max(0, math.abs(x - f[1]) - f[3]), math.max(0, math.abs(y - f[2]) - f[4])
				ao = ao * (0.5 + 0.5 * math.min(1, math.sqrt(dx * dx + dy * dy) / 16))
			end
		end
		return math.min(255, r * ao * 255), math.min(255, g * ao * 255), math.min(255, b * ao * 255)
	end
end
R.Shades = { { -62, 0, 16, 44 }, { -112, 0, 9, 9 }, { 42, 34, 8, 8 }, { 42, -34, 8, 8 }, { 66, -108, 34, 12 }, { -158, 98, 8, 18 }, { -158, -98, 8, 18 } }

R.Tint = { wall = { 0.82, 0.84, 1.18 }, outer = { 0.42, 0.42, 0.5 }, gold = { 0.86, 0.66, 0.3 }, rug = { 0.42, 0.23, 0.74 }, rug2 = { 0.6, 0.36, 1 }, dark = { 0.085, 0.065, 0.15 }, ceil = { 0.95, 1.02, 1.42 }, panel = { 1.5, 1.35, 1.3 }, trim = { 1.5, 1.35, 1.25 }, floor = { 1.45, 1.35, 1.3 }, door = { 1.5, 1.4, 1.35 } }
R.Textures = {
	floor = "wood/woodstair002b", ceil = "plaster/plasterceiling002b", wall = "plaster/plasterwall005a", panel = "wood/woodwall016a", trim = "wood/woodstair002c",
	door = "wood/wooddoor048a", outer = "metal/metalwall101a", gold = "vgui/white", rug = "metal/metalceiling005a", rug2 = "metal/metalceiling005a", dark = "vgui/white", glow = "vgui/white",
}

if not render or not CreateMaterial then return end

-- ------------------------------------------------------------------ meshes

local MATS
local function mats()
	if MATS then return MATS end
	MATS = {}
	for id, tex in pairs(R.Textures) do
		MATS[id] = CreateMaterial("praetor_room_" .. id, "UnlitGeneric", { ["$basetexture"] = tex, ["$vertexcolor"] = 1, ["$nocull"] = 1 })
	end
	return MATS
end

local function free(list) for _, p in ipairs(list or {}) do if p.mesh and p.mesh:IsValid() then p.mesh:Destroy() end end end

function R.Update(ent)
	local v = render.GetLightColor(ent:LocalToWorld(Vector((R.WIN[1] + R.WIN[2]) / 2, OY + 24, 76)))
	local function f(x) return math.Clamp(math.max(0, x) ^ 0.55, 0.06, 1) end
	local sky = { f(v.x), f(v.y), f(v.z) }
	local a = ent.RoomArt
	if a and math.abs(a.sky[1] - sky[1]) + math.abs(a.sky[2] - sky[2]) + math.abs(a.sky[3] - sky[3]) < 0.2 then return end
	if a then free(a.list) end
	a = { sky = sky, list = {} }
	for id, verts in pairs(R.Shape(R.LightFn({ sky = sky }))) do
		local t = R.Tint[id] or { 1, 1, 1 }
		local list = {}
		for i, q in ipairs(verts) do
			list[i] = { pos = Vector(q[1], q[2], q[3]), u = q[4], v = q[5], color = Color(math.min(255, q[6] * t[1]), math.min(255, q[7] * t[2]), math.min(255, q[8] * t[3])) }
		end
		-- a mesh takes 65 thousand points at most
		for from = 1, #list, 30000 do
			local part = {}
			for i = from, math.min(#list, from + 29999) do part[#part + 1] = list[i] end
			local m = Mesh()
			m:BuildFromTriangles(part)
			a.list[#a.list + 1] = { mesh = m, mat = mats()[id] }
		end
	end
	ent.RoomArt = a
end

function R.Free(ent)
	if ent.RoomArt then free(ent.RoomArt.list) end
	ent.RoomArt = nil
	for _, p in ipairs(ent.RoomProps or {}) do if IsValid(p) then p:Remove() end end
	ent.RoomProps = nil
end

function R.Draw(ent)
	local a = ent.RoomArt
	if not a then return end
	local m = Matrix()
	m:SetTranslation(ent:GetPos())
	m:SetAngles(ent:GetAngles())
	cam.PushModelMatrix(m)
	for _, p in ipairs(a.list) do
		render.SetMaterial(p.mat)
		p.mesh:Draw()
	end
	cam.PopModelMatrix()
end

-- the light of the lamps at one spot of the room, for a model standing there. It is worked out
-- once, and again only when the light of the sky changes
local SIDES = { Vector(1, 0, 0), Vector(-1, 0, 0), Vector(0, 1, 0), Vector(0, -1, 0), Vector(0, 0, 1), Vector(0, 0, -1) }
local function lightAs(ent, p, spot)
	if not p.lit or p.litFor ~= ent.RoomArt then
		p.litFor, p.lit = ent.RoomArt, {}
		local light = R.LightFn({ sky = ent.RoomArt and ent.RoomArt.sky or { 0.5, 0.5, 0.5 } })
		local x, y, z = math.Clamp(spot.x, -X + 24, X - 24), math.Clamp(spot.y, -Y + 24, Y - 24), math.Clamp(spot.z + 12, 30, 80)
		for i, n in ipairs(SIDES) do
			local r, g, b = light(x, y, z, n.x, n.y, n.z)
			-- the box of light is in the world's directions
			local w, side = ent:LocalToWorldAngles(n:Angle()):Forward(), nil
			if math.abs(w.x) > 0.7 then side = w.x > 0 and BOX_FRONT or BOX_BACK
			elseif math.abs(w.y) > 0.7 then side = w.y > 0 and BOX_RIGHT or BOX_LEFT
			else side = w.z > 0 and BOX_TOP or BOX_BOTTOM end
			-- a little under the walls: the models are lighter than the textures
			p.lit[i] = { side, r / 255 * 0.82, g / 255 * 0.82, b / 255 * 0.82 }
		end
	end
	render.ResetModelLighting(0.3, 0.3, 0.3)
	for _, l in ipairs(p.lit) do render.SetModelLighting(l[1], l[2], l[3], l[4]) end
end

function R.DrawProps(ent)
	if not ent.RoomProps then
		ent.RoomProps = {}
		for _, d in ipairs(R.Props) do
			if util.IsValidModel(d[1]) or file.Exists(d[1], "GAME") then
				local p = ClientsideModel(d[1], RENDERGROUP_OPAQUE)
				if IsValid(p) then
					p:SetNoDraw(true)
					p.spot = Vector(d[2], d[3], d[4])
					p.turn = istable(d[5]) and Angle(d[5][1], d[5][2], d[5][3]) or Angle(0, d[5], 0)
					p.small = d.small
					ent.RoomProps[#ent.RoomProps + 1] = p
				end
			end
		end
	end
	render.SuppressEngineLighting(true)
	for _, p in ipairs(ent.RoomProps) do
		if IsValid(p) then
			lightAs(ent, p, p.spot)
			local pos, ang = ent:LocalToWorld(p.spot), ent:LocalToWorldAngles(p.turn)
			p:SetPos(pos)
			p:SetAngles(ang)
			p:SetRenderOrigin(pos)
			p:SetRenderAngles(ang)
			p:SetupBones()
			p:DrawModel()
		end
	end
	render.SuppressEngineLighting(false)
end

-- the chairs are real seats of the game: here they only get the light of the room (they would
-- take the light of the sky they are floating in). The ones of the sofa are not drawn
local function drawSeat(s)
	local room = s.PrRoom
	if s:GetNW2Int("pr_seat", 0) == 2 then return end
	if not IsValid(room) then s:DrawModel() return end
	render.SuppressEngineLighting(true)
	lightAs(room, s, room:WorldToLocal(s:GetPos()))
	s:DrawModel()
	render.SuppressEngineLighting(false)
end

function R.Seats(ent)
	for _, s in ipairs(ents.FindByClass("prop_vehicle_prisoner_pod")) do
		if s:GetNW2Int("pr_seat", 0) > 0 and s:GetPos():DistToSqr(ent:GetPos()) < 260 * 260 then
			s.PrRoom = ent
			if s.RenderOverride ~= drawSeat then s.RenderOverride = drawSeat end
		end
	end
end

-- DarkRP writes "press F2 to buy" over every vehicle
hook.Add("HUDDrawDoorData", "Praetor.SitRoom", function(e)
	if IsValid(e) and e:GetNW2Int("pr_seat", 0) > 0 then return true end
end)

-- ------------------------------------------------------------------ what is written on the walls

local UI = P.UI
local C = UI.C

surface.CreateFont("Praetor.Room.Big", { font = "Praetor Display", size = 92, weight = 500, antialias = true })
surface.CreateFont("Praetor.Room.Mid", { font = "Praetor Display", size = 46, weight = 400, antialias = true })
surface.CreateFont("Praetor.Room.Small", { font = "Praetor Body", size = 32, weight = 500, antialias = true })

-- the plaque behind the staff: w x h in pixels (118 x 36 units at 0.1)
function R.Plaque(w, h)
	local pulse = 0.5 + 0.5 * math.sin(RealTime() * 1.4)
	UI.IconRot("headset", w / 2 - 44, 22, 88, math.sin(RealTime() * 1.1) * 3)
	draw.SimpleText(P.L("sit_room_sign"), "Praetor.Room.Big", w / 2 + 4, 176 + 4, Color(C.bronzeD.r, C.bronzeD.g, C.bronzeD.b), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	draw.SimpleText(P.L("sit_room_sign"), "Praetor.Room.Big", w / 2, 176, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	local lw = 180 + 60 * pulse
	UI.Round(w / 2 - lw / 2, 238, lw, 8, 4, C.bronze)
	draw.SimpleText(UI.Fit(GetHostName(), "Praetor.Room.Small", w - 80), "Praetor.Room.Small", w / 2, 290, C.muted, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

-- the board: who is here, the time, and what to do
function R.Board(w, h)
	local s = P.MySit
	draw.SimpleText(P.L("sit_board"), "Praetor.Room.Mid", 34, 46, C.bronzeL, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	if s then
		local secs = math.max(0, math.floor(RealTime() - (s.t0 or RealTime())))
		draw.SimpleText(string.format("%02d:%02d", math.floor(secs / 60), secs % 60), "Praetor.Room.Mid", w - 34, 46, color_white, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
	end
	UI.Round(34, 82, w - 68, 4, 2, C.line)
	local y = 102
	for i, m in ipairs(s and s.m or {}) do
		if i > 4 then break end
		local p = player.GetBySteamID64(m.sid)
		UI.Round(34, y, w - 68, 72, 18, Color(255, 255, 255, 10), m.st and C.sky or C.line)
		UI.DrawAvatar(m.sid, IsValid(p) and p or nil, 44, y + 9, 54, 255, m.st and C.sky or nil, m.n)
		UI.Name(tostring(m.n), "Praetor.Room.Small", 116, y + 36, C.ivory, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER, w - 380)
		draw.SimpleText(P.L(m.st and "sit_board_staff" or "sit_board_player"), "Praetor.Room.Small", w - 54, y + 36, m.st and C.sky or C.muted, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		y = y + 82
	end
end

function R.DrawTexts(ent)
	-- on the -X wall, looking at +X
	local K = 0.1
	cam.Start3D2D(ent:LocalToWorld(Vector(-X + 3.2, -59, 97)), ent:LocalToWorldAngles(Angle(0, 90, 90)), K)
		local ok = pcall(R.Plaque, 1180, 360)
	cam.End3D2D()
	-- on the -Y wall, looking at +Y
	cam.Start3D2D(ent:LocalToWorld(Vector(115, -Y + 3.2, 107)), ent:LocalToWorldAngles(Angle(0, 180, 90)), K)
		pcall(R.Board, 940, 500)
	cam.End3D2D()
	return ok
end
