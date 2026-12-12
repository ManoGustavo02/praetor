-- Praetor: how the jail cell looks (drawn by the praetor_jail entity).
-- A small prison cell: painted concrete walls with a barred window, a front of
-- steel bars with a door that closes when the player goes in, a metal roof, a lamp,
-- and the prison furniture of Half-Life 2 (bed, toilet, sink). Every texture and
-- model is part of the game, so players have nothing to download.
--
-- The shape is built once as meshes. The light is worked out when the cell appears
-- (the light of the map around it plus the lamp inside) and checked again now and
-- then, so the cell is dark at night and bright in the sun.
local P = Praetor

P.JailCell = P.JailCell or {}
local J = P.JailCell

-- inside 120 x 120 x 112 units, walls 6 thick; the front (with the door) looks at +X
J.H, J.Z, J.T = 60, 112, 6
J.DOOR_Y1, J.DOOR_Y2, J.DOOR_Z = -4, 44, 94 -- the door opening
local H, Z, T = J.H, J.Z, J.T
local O = H + T
local DEEP = -44 -- the base goes down into the ground, so a slope leaves no gap

-- ------------------------------------------------------------------ geometry
-- out[material] = list of vertices { x, y, z, u, v, r, g, b }, three per triangle

local function add(out, mat, list)
	local t = out[mat]
	if not t then t = {} out[mat] = t end
	for i = 1, #list do t[#t + 1] = list[i] end
end

-- a flat piece from corner (x, y, z) along two edges, cut in small squares so the
-- light can change along it. uv = { u0, v0, u1, v1 }, n = normal
local function plate(out, mat, light, p, e1, e2, n, uv, cut)
	local l1 = math.sqrt(e1[1] ^ 2 + e1[2] ^ 2 + e1[3] ^ 2)
	local l2 = math.sqrt(e2[1] ^ 2 + e2[2] ^ 2 + e2[3] ^ 2)
	if l1 < 0.01 or l2 < 0.01 then return end
	local n1, n2 = math.max(1, math.ceil(l1 / cut)), math.max(1, math.ceil(l2 / cut))
	local function vert(i, j)
		local a, b = i / n1, j / n2
		local x = p[1] + e1[1] * a + e2[1] * b
		local y = p[2] + e1[2] * a + e2[2] * b
		local z = p[3] + e1[3] * a + e2[3] * b
		local r, g, bl = light(x, y, z, n[1], n[2], n[3])
		return { x, y, z, uv[1] + (uv[3] - uv[1]) * a, uv[2] + (uv[4] - uv[2]) * b, r, g, bl }
	end
	local list = {}
	for i = 0, n1 - 1 do
		for j = 0, n2 - 1 do
			local a, b, c, d = vert(i, j), vert(i + 1, j), vert(i + 1, j + 1), vert(i, j + 1)
			list[#list + 1] = a list[#list + 1] = b list[#list + 1] = c
			list[#list + 1] = a list[#list + 1] = c list[#list + 1] = d
		end
	end
	add(out, mat, list)
end

-- a box; `sides` picks the faces and their material: { xp =, xn =, yp =, yn =, zp =, zn = }
-- uvs = size in units of one repeat of the texture; fit = the texture covers the height once
local function box(out, light, x1, y1, z1, x2, y2, z2, sides, uvs, cut, fit)
	uvs, cut = uvs or 128, cut or 24
	local dx, dy, dz = x2 - x1, y2 - y1, z2 - z1
	-- v runs from the top down, like the pictures
	local function v(z) if fit then return (fit - z) / fit end return -z / uvs end
	local function m(k) return isstring(sides) and sides or sides[k] end
	if m("xp") then plate(out, m("xp"), light, { x2, y1, z2 }, { 0, dy, 0 }, { 0, 0, -dz }, { 1, 0, 0 }, { y1 / uvs, v(z2), y2 / uvs, v(z1) }, cut) end
	if m("xn") then plate(out, m("xn"), light, { x1, y2, z2 }, { 0, -dy, 0 }, { 0, 0, -dz }, { -1, 0, 0 }, { -y2 / uvs, v(z2), -y1 / uvs, v(z1) }, cut) end
	if m("yp") then plate(out, m("yp"), light, { x2, y2, z2 }, { -dx, 0, 0 }, { 0, 0, -dz }, { 0, 1, 0 }, { -x2 / uvs, v(z2), -x1 / uvs, v(z1) }, cut) end
	if m("yn") then plate(out, m("yn"), light, { x1, y1, z2 }, { dx, 0, 0 }, { 0, 0, -dz }, { 0, -1, 0 }, { x1 / uvs, v(z2), x2 / uvs, v(z1) }, cut) end
	if m("zp") then plate(out, m("zp"), light, { x1, y1, z2 }, { dx, 0, 0 }, { 0, dy, 0 }, { 0, 0, 1 }, { x1 / uvs, y1 / uvs, x2 / uvs, y2 / uvs }, cut) end
	if m("zn") then plate(out, m("zn"), light, { x1, y2, z1 }, { dx, 0, 0 }, { 0, -dy, 0 }, { 0, 0, -1 }, { x1 / uvs, y2 / uvs, x2 / uvs, y1 / uvs }, cut) end
end

-- a round bar between two points along one axis ("x", "y" or "z")
local SIDES = 8
local function bar(out, light, axis, x, y, z, len, r)
	local cuts = math.max(1, math.ceil(len / 40))
	local list = {}
	local function vert(k, i)
		local a = k / SIDES * math.pi * 2
		local c, s, d = math.cos(a), math.sin(a), i / cuts * len
		local px, py, pz, nx, ny, nz
		if axis == "z" then px, py, pz, nx, ny, nz = x + c * r, y + s * r, z + d, c, s, 0
		elseif axis == "y" then px, py, pz, nx, ny, nz = x + c * r, y + d, z + s * r, c, 0, s
		else px, py, pz, nx, ny, nz = x + d, y + c * r, z + s * r, 0, c, s end
		local lr, lg, lb = light(px, py, pz, nx, ny, nz)
		return { px, py, pz, k / SIDES * 0.12, d / 64, lr, lg, lb }
	end
	for i = 0, cuts - 1 do
		for k = 0, SIDES - 1 do
			local a, b, c, d = vert(k, i), vert(k + 1, i), vert(k + 1, i + 1), vert(k, i + 1)
			list[#list + 1] = a list[#list + 1] = b list[#list + 1] = c
			list[#list + 1] = a list[#list + 1] = c list[#list + 1] = d
		end
	end
	add(out, "steel", list)
end

-- the same pieces build the support room (cl_sitroom.lua)
J.Plate, J.Box, J.Bar = plate, box, bar

-- the cell without the door. light(x, y, z, nx, ny, nz) -> r, g, b (0 - 255)
function J.Shell(light)
	local out = {}
	local wall = { xp = "outer", xn = "outer", yp = "outer", yn = "outer" }
	-- floor (its top a little over the ground, so the two don't flicker) and base
	box(out, light, -O, -O, DEEP, O, O, 1.5, { xp = "outer", xn = "outer", yp = "outer", yn = "outer", zp = "floor" }, 96, 22)
	-- side walls
	box(out, light, -O, -O, 1.5, O, -H, Z, { yn = "outer", xn = "outer", xp = "outer" }, 112, 22)
	box(out, light, -H, -H, 1.5, H, -H, Z, { yp = "inner" }, 112, 15, Z)
	box(out, light, -O, H, 1.5, O, O, Z, { yp = "outer", xn = "outer", xp = "outer" }, 112, 22)
	box(out, light, -H, H, 1.5, H, H, Z, { yn = "inner" }, 112, 15, Z)
	-- back wall with a small barred window
	local wy, wz1, wz2 = 15, 72, 94
	local function back(y1, y2, z1, z2)
		box(out, light, -O, y1, z1, -H, y2, z2, { xn = "outer" }, 112, 22)
		box(out, light, -O, y1, z1, -H, y2, z2, { xp = "inner" }, 112, 15, Z)
	end
	back(-H, -wy, 1.5, Z)
	back(wy, H, 1.5, Z)
	back(-wy, wy, 1.5, wz1)
	back(-wy, wy, wz2, Z)
	box(out, light, -O, -wy, wz1 - 1, -H, wy, wz1, { zp = "roof" }, 64, 15)
	box(out, light, -O, -wy, wz2, -H, wy, wz2 + 1, { zn = "roof" }, 64, 15)
	box(out, light, -O, -wy - 1, wz1, -H, -wy, wz2, { yp = "roof" }, 64, 15)
	box(out, light, -O, wy, wz1, -H, wy + 1, wz2, { yn = "roof" }, 64, 15)
	for i = -2, 2 do bar(out, light, "z", -H - T / 2, i * 5.6, wz1, wz2 - wz1, 0.9) end
	bar(out, light, "y", -H - T / 2, -wy, (wz1 + wz2) / 2, wy * 2, 0.9)
	-- roof: a slab that sticks out a little, with a steel edge
	box(out, light, -O - 2, -O - 2, Z, O + 2, O + 2, Z + 5, { xp = "roof", xn = "roof", yp = "roof", yn = "roof", zp = "roof", zn = "roof" }, 128, 22)
	-- front: steel posts and beams, then the bars beside and over the door
	local d1, d2, dz = J.DOOR_Y1, J.DOOR_Y2, J.DOOR_Z
	local fx1, fx2 = H, O
	local function beam(y1, y2, z1, z2) box(out, light, fx1, y1, z1, fx2, y2, z2, "steelbox", 48, 22) end
	beam(-H, -H + 5, 1.5, Z)
	beam(H - 5, H, 1.5, Z)
	beam(-H + 5, H - 5, Z - 5, Z)
	beam(-H + 5, d1 - 4, 1.5, 5.5)
	beam(d2 + 4, H - 5, 1.5, 5.5)
	beam(d1 - 4, d1, 1.5, Z - 5)
	beam(d2, d2 + 4, 1.5, Z - 5)
	beam(d1, d2, dz, dz + 4)
	local mid = H + T / 2
	local function bars(y1, y2, z1, z2)
		local n = math.max(1, math.floor((y2 - y1) / 8 + 0.5))
		for i = 1, n - 1 do bar(out, light, "z", mid, y1 + (y2 - y1) * i / n, z1, z2 - z1, 1.15) end
	end
	bars(-H + 5, d1 - 4, 5.5, Z - 5)
	bars(d1, d2, dz + 4, Z - 5)
	for _, z in ipairs({ 38, 72 }) do
		box(out, light, mid - 0.8, -H + 5, z - 1.5, mid + 0.8, d1 - 4, z + 1.5, "steelbox", 48, 22)
	end
	-- drain in the middle of the floor
	box(out, light, -6, -6, 1.5, 6, 6, 1.8, { zp = "steelbox" }, 48, 12)
	for i = -2, 2 do box(out, light, -5, i * 2 - 0.45, 1.8, 5, i * 2 + 0.45, 1.95, { zp = "dark" }, 16, 12) end
	-- lamp: a steel plate on the roof with a bright glass under it
	box(out, light, -9, -9, Z - 2, 9, 9, Z, "steelbox", 48, 12)
	box(out, function() return 255, 236, 190 end, -6, -6, Z - 4.5, 6, 6, Z - 2, "glow", 48, 12)
	return out, wall
end

-- the door on its own, with the hinge at (0, 0): it goes from y = 0 to y = -width
function J.Door(light)
	local out = {}
	local w, h = J.DOOR_Y2 - J.DOOR_Y1 - 1, J.DOOR_Z - 3
	local function b(y1, z1, y2, z2, x) box(out, light, -(x or 1.6), y1, z1, x or 1.6, y2, z2, "steelbox", 48, 22) end
	b(-3, 2.5, 0, h + 2.5)
	b(-w, 2.5, -w + 3, h + 2.5)
	b(-w + 3, 2.5, -3, 5.5)
	b(-w + 3, h - 0.5, -3, h + 2.5)
	b(-w + 3, 36.5, -3, 39.5, 1)
	b(-w + 3, 70.5, -3, 73.5, 1)
	local n = 6
	for i = 1, n - 1 do bar(out, light, "z", 0, -w + 3 + (w - 6) * i / n, 5.5, h - 6, 1.15) end
	-- lock: a box with a brass plate and the keyhole, and a handle on each side
	box(out, light, -2.6, -w, 44, 2.6, -w + 9, 58, "steelbox", 48, 12)
	box(out, light, 2.6, -w + 2, 46.5, 3, -w + 7, 55.5, "brass", 24, 12)
	box(out, light, 3, -w + 3.9, 49, 3.15, -w + 5.1, 52.5, "dark", 16, 12)
	bar(out, light, "z", 4.6, -w + 11.5, 43, 16, 0.8)
	bar(out, light, "x", 0, -w + 11.5, 44, 4.6, 0.8)
	bar(out, light, "x", 0, -w + 11.5, 58, 4.6, 0.8)
	-- hinges
	for _, z in ipairs({ 14, 48, 82 }) do bar(out, light, "z", 0, 0.6, z, 7, 1.9) end
	return out
end

-- furniture: model, position, angle
J.Props = {
	{ "models/props_wasteland/prison_metalbed001a.mdl", -49.4, 16, 19, 0 },
	{ "models/props_wasteland/prison_toilet01.mdl", -46, -48, 16.3, 0 },
	{ "models/props_wasteland/prison_sink001a.mdl", -8, -46.5, 36, 90 },
}

if not render or not CreateMaterial then return end

-- ------------------------------------------------------------------ materials

local function mat(id, tex)
	return CreateMaterial("praetor_cell_" .. id, "UnlitGeneric", {
		["$basetexture"] = tex, ["$vertexcolor"] = 1, ["$nocull"] = 1,
	})
end
local MATS
local function materials()
	MATS = MATS or {
		outer = mat("outer", "concrete/concretewall019a"), inner = mat("inner", "concrete/concretewall009a"),
		floor = mat("floor", "concrete/concretefloor016a"), roof = mat("roof", "concrete/concretewall001a"),
		steel = mat("steel", "metal/metalfloor002a"), steelbox = mat("steelbox", "metal/metalfloor002a"),
		brass = mat("brass", "vgui/white"), dark = mat("dark", "vgui/white"), glow = mat("glow", "vgui/white"),
	}
	return MATS
end

local TINT = {
	outer = { 1.2, 1.2, 1.2 }, steel = { 0.95, 1, 1.12 }, steelbox = { 0.8, 0.85, 0.98 }, brass = { 0.78, 0.6, 0.26 }, dark = { 0.05, 0.05, 0.06 },
}

-- ------------------------------------------------------------------ light

local function bright(v)
	-- the light of the map in a range that never leaves the cell pitch black or burnt
	local function f(x) return math.Clamp((math.max(0, x)) ^ 0.55, 0.16, 1) end
	return { f(v.x), f(v.y), f(v.z) }
end

-- the light of the map around the cell: each side, the top and the middle
function J.Sample(ent, scale)
	local function at(x, y, z) return bright(render.GetLightColor(ent:LocalToWorld(Vector(x, y, z) * scale))) end
	local far = O + 14
	return {
		xp = at(far, 0, 60), xn = at(-far, 0, 60), yp = at(0, far, 60), yn = at(0, -far, 60), top = at(0, 0, Z + 24), mid = at(far, 0, 30),
	}
end

-- how much two samples differ (0 - 1), to know when the cell must be lit again
function J.Differs(a, b)
	local d = 0
	for k, c in pairs(a) do
		for i = 1, 3 do d = math.max(d, math.abs(c[i] - b[k][i])) end
	end
	return d
end

function J.LightFn(s)
	return function(x, y, z, nx, ny, nz)
		local inside = math.abs(x) <= H + 0.6 and math.abs(y) <= H + 0.6 and z > 0 and z <= Z + 0.1
		-- what looks inwards gets the lamp; the rest the light of its side of the map
		local inward = inside and (x * nx + y * ny <= 1 or nz ~= 0)
		local r, g, b
		if inward or (x > H - 1 and nx <= 0.3 and z > 1 and z < Z) then
			local dx, dy, dz = x, y, z - (Z - 8)
			local dist = math.sqrt(dx * dx + dy * dy + dz * dz)
			local lamp = 1.25 / (1 + (dist / 62) ^ 2)
			local face = dist > 1 and math.max(0.25, -(dx * nx + dy * ny + dz * nz) / dist) or 1
			lamp = lamp * (0.45 + 0.55 * face)
			local m = s.mid
			-- light from outside gets in through the bars of the front
			local depth = 0.45 * math.max(0, math.min(1, (x + H) / (H * 2)))
			r = lamp * 1 + m[1] * (0.16 + depth)
			g = lamp * 0.88 + m[2] * (0.16 + depth)
			b = lamp * 0.66 + m[3] * (0.16 + depth)
			-- corners are darker
			local cx, cy = H - math.abs(x), H - math.abs(y)
			local ao = 1
			if math.abs(nx) < 0.5 then ao = ao * (0.72 + 0.28 * math.min(1, math.max(0, cx) / 16)) end
			if math.abs(ny) < 0.5 then ao = ao * (0.72 + 0.28 * math.min(1, math.max(0, cy) / 16)) end
			if math.abs(nz) < 0.5 then ao = ao * (0.7 + 0.3 * math.min(1, math.max(0, z) / 18)) end
			r, g, b = r * ao, g * ao, b * ao
		else
			local wx, wy, wz = nx * nx, ny * ny, nz * nz
			local a, c, t = nx >= 0 and s.xp or s.xn, ny >= 0 and s.yp or s.yn, s.top
			local dn = nz < 0 and 0.55 or 1
			r = a[1] * wx * 0.92 + c[1] * wy * 0.8 + t[1] * wz * dn
			g = a[2] * wx * 0.92 + c[2] * wy * 0.8 + t[2] * wz * dn
			b = a[3] * wx * 0.92 + c[3] * wy * 0.8 + t[3] * wz * dn
			-- darker next to the ground and under the edge of the roof
			if nz == 0 then
				local ao = 0.7 + 0.3 * math.max(0, math.min(1, z / 20))
				if z > Z - 12 then ao = ao * (0.75 + 0.25 * (Z - z) / 12) end
				r, g, b = r * ao, g * ao, b * ao
			end
		end
		return math.min(255, r * 255), math.min(255, g * 255), math.min(255, b * 255)
	end
end

-- ------------------------------------------------------------------ meshes

local function toMeshes(shape)
	local out = {}
	for id, verts in pairs(shape) do
		local tint = TINT[id]
		local list = {}
		for i, v in ipairs(verts) do
			local r, g, b = v[6], v[7], v[8]
			if tint then r, g, b = r * tint[1], g * tint[2], b * tint[3] end
			list[i] = { pos = Vector(v[1], v[2], v[3]), u = v[4], v = v[5], color = Color(math.min(255, r), math.min(255, g), math.min(255, b)) }
		end
		local m = Mesh()
		m:BuildFromTriangles(list)
		out[#out + 1] = { mesh = m, mat = materials()[id] }
	end
	return out
end

local function free(list)
	for _, p in ipairs(list or {}) do if p.mesh and p.mesh:IsValid() then p.mesh:Destroy() end end
end

-- keeps what one cell needs to be drawn; called by the entity
function J.Update(ent, scale)
	local s = J.Sample(ent, scale)
	local c = ent.CellArt
	if c and J.Differs(s, c.sample) < 0.07 then return c end
	if c then free(c.shell) free(c.door) end
	c = c or {}
	local light = J.LightFn(s)
	c.sample = s
	c.shell = toMeshes((J.Shell(light)))
	-- the door is lit as if it stood closed in its place
	c.door = toMeshes(J.Door(function(x, y, z, nx, ny, nz) return light(H + T / 2 + x, J.DOOR_Y2 + y, z, nx, ny, nz) end))
	ent.CellArt = c
	return c
end

function J.Free(ent)
	local c = ent.CellArt
	if c then free(c.shell) free(c.door) end
	ent.CellArt = nil
	for _, p in ipairs(ent.CellProps or {}) do if IsValid(p) then p:Remove() end end
	ent.CellProps = nil
end

local function drawList(list, matrix)
	cam.PushModelMatrix(matrix)
	for _, p in ipairs(list) do
		render.SetMaterial(p.mat)
		p.mesh:Draw()
	end
	cam.PopModelMatrix()
end

local GLOW = Material("sprites/light_glow02_add")

-- open = 0 (closed) to 1 (wide open)
function J.Draw(ent, scale, open)
	local c = ent.CellArt
	if not c then return end
	local m = Matrix()
	m:SetTranslation(ent:GetPos())
	m:SetAngles(ent:GetAngles())
	m:Scale(Vector(scale, scale, scale))
	drawList(c.shell, m)
	local d = Matrix()
	d:SetTranslation(ent:LocalToWorld(Vector(H + T / 2, J.DOOR_Y2, 0) * scale))
	d:SetAngles(ent:LocalToWorldAngles(Angle(0, 95 * open, 0)))
	d:Scale(Vector(scale, scale, scale))
	drawList(c.door, d)
end

function J.DrawProps(ent, scale)
	if not ent.CellProps then
		ent.CellProps = {}
		for _, d in ipairs(J.Props) do
			if util.IsValidModel(d[1]) or file.Exists(d[1], "GAME") then
				local p = ClientsideModel(d[1], RENDERGROUP_OPAQUE)
				if IsValid(p) then
					p:SetNoDraw(true)
					p:SetModelScale(scale, 0)
					p.spot, p.yaw = Vector(d[2], d[3], d[4]), d[5]
					ent.CellProps[#ent.CellProps + 1] = p
				end
			end
		end
	end
	for _, p in ipairs(ent.CellProps) do
		if IsValid(p) then
			local pos, ang = ent:LocalToWorld(p.spot * scale), ent:LocalToWorldAngles(Angle(0, p.yaw, 0))
			p:SetPos(pos)
			p:SetAngles(ang)
			p:SetRenderOrigin(pos)
			p:SetRenderAngles(ang)
			p:SetupBones()
			p:DrawModel()
		end
	end
end

-- the halo of the lamp
function J.DrawGlow(ent, scale)
	render.SetMaterial(GLOW)
	local k = 0.92 + math.sin(RealTime() * 11 + ent:EntIndex()) * 0.03
	render.DrawSprite(ent:LocalToWorld(Vector(0, 0, Z - 6) * scale), 52 * scale * k, 52 * scale * k, Color(255, 222, 160, 120))
end
