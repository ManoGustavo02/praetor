-- Praetor: finds where a jail cell fits. !jail can catch someone inside the ground, in
-- a wall, in a tiny room, on a ledge, under water or high in the air: the cell goes to
-- the closest free place (first one that can be seen from where they are), and where a
-- full cell doesn't fit it uses a smaller one. The player is then put inside.
local P = Praetor

local HALF, HIGH = 66, 119 -- outside size of the cell (see the praetor_jail entity)
P.JailSmall = 0.8
local BRUSH = MASK_PLAYERSOLID_BRUSHONLY
local DOWN = Vector(0, 0, -1)

-- what blocks a cell: the map, props, vehicles and other cells; not players, what
-- they carry, or things lying around that nothing collides with
local function blocks(e)
	if not IsValid(e) then return true end
	if e:IsPlayer() or e:IsWeapon() or e:IsRagdoll() then return false end
	if e:GetOwner():IsValid() and e:GetOwner():IsPlayer() then return false end
	local g = e:GetCollisionGroup()
	return g ~= COLLISION_GROUP_DEBRIS and g ~= COLLISION_GROUP_WORLD and g ~= COLLISION_GROUP_WEAPON
end

-- the floor under a point: the hit, or nil over the void, the sky or inside a wall
local function ground(p, depth)
	local tr = util.TraceLine({ start = p, endpos = p + DOWN * depth, mask = BRUSH, filter = blocks })
	if tr.StartSolid or not tr.Hit or tr.HitSky or tr.HitNoDraw then return nil end
	if tr.HitNormal.z < 0.6 then return nil end
	return tr.HitPos.z
end

-- can a cell of this size stand at p? Returns the position on the floor, or nil
local function fits(p, k, depth)
	local start = p + Vector(0, 0, 24)
	if not util.IsInWorld(start) then return nil end
	local mid = ground(start, depth)
	if not mid then return nil end
	-- on a slope the cell stands on its highest corner; its base hides up to 40 units
	local half = HALF * k
	local low, high = mid, mid
	for _, c in ipairs({ { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }) do
		local z = ground(Vector(p.x + c[1] * (half - 4), p.y + c[2] * (half - 4), mid + 40), 90)
		if not z then return nil end
		low, high = math.min(low, z), math.max(high, z)
	end
	if high - low > 40 * k then return nil end
	local pos = Vector(p.x, p.y, high)
	local body = { start = pos + Vector(0, 0, 4), endpos = pos + Vector(0, 0, 4), mins = Vector(-half, -half, 0), maxs = Vector(half, half, HIGH * k - 4),
		mask = MASK_PLAYERSOLID, filter = blocks }
	local tr = util.TraceHull(body)
	if tr.Hit or tr.StartSolid then return nil end
	if bit.band(util.PointContents(pos + Vector(0, 0, 50 * k)), CONTENTS_WATER) ~= 0 then return nil end
	return pos
end
P.JailFits = fits

-- a point in the open near `pos` to search from: where the player is, or the first
-- free place above or around when they are stuck in the ground or in a wall
local function openPoint(pos)
	local hull = { mins = Vector(-14, -14, 0), maxs = Vector(14, 14, 60), mask = BRUSH }
	local function free(p)
		if not util.IsInWorld(p + Vector(0, 0, 8)) then return false end
		hull.start, hull.endpos = p, p
		local tr = util.TraceHull(hull)
		return not tr.StartSolid and not tr.Hit and ground(p + Vector(0, 0, 8), 8192) ~= nil
	end
	local p = pos + Vector(0, 0, 4)
	if free(p) then return p end
	for dz = 16, 512, 16 do
		if free(p + Vector(0, 0, dz)) then return p + Vector(0, 0, dz) end
		if dz <= 160 then
			for a = 0, 315, 45 do
				local r = math.rad(a)
				local q = p + Vector(math.cos(r) * dz * 1.5, math.sin(r) * dz * 1.5, dz * 0.5)
				if free(q) then return q end
			end
		end
	end
	return nil
end

local RINGS = { 0, 36, 72, 110, 160, 220, 300, 400, 520, 680, 860 }

local function ring(from, k, limit, seen)
	local base = ground(from + Vector(0, 0, 8), 8192)
	if not base then return nil end
	local eye = Vector(from.x, from.y, math.min(from.z, base + 8) + 48)
	-- in a small room the cell only fits in the middle of it
	local mid = Vector(from.x, from.y, base + 40)
	for _, ax in ipairs({ "x", "y" }) do
		local dir = Vector(ax == "x" and 160 or 0, ax == "y" and 160 or 0, 0)
		local p1 = util.TraceLine({ start = mid, endpos = mid + dir, mask = BRUSH }).HitPos
		local p2 = util.TraceLine({ start = mid, endpos = mid - dir, mask = BRUSH }).HitPos
		mid[ax] = (p1[ax] + p2[ax]) / 2
	end
	for _, r in ipairs(RINGS) do
		if r > limit then break end
		if r == RINGS[2] then
			local pos = fits(mid, k, 300)
			if pos then return pos end
		end
		local n = r == 0 and 1 or (r < 120 and 8 or 12)
		for i = 0, n - 1 do
			local a = i / n * math.pi * 2 + r * 0.01
			local p = Vector(from.x + math.cos(a) * r, from.y + math.sin(a) * r, base + 40)
			local pos = fits(p, k, 300)
			if pos then
				if not seen then return pos end
				local tr = util.TraceLine({ start = eye, endpos = pos + Vector(0, 0, 50), mask = BRUSH })
				if not tr.Hit then return pos end
			end
		end
	end
end

-- the side with the most room, so the bars and the door look at the open
local function bestYaw(pos, k)
	local best, yaw = -1, 0
	for a = 0, 270, 90 do
		local dir = Angle(0, a, 0):Forward()
		local from = pos + Vector(0, 0, 50 * k) + dir * (HALF * k)
		local tr = util.TraceLine({ start = from, endpos = from + dir * 600, mask = MASK_PLAYERSOLID, filter = blocks })
		if tr.Fraction > best + 0.02 then best, yaw = tr.Fraction, a end
	end
	return yaw
end

local SPAWNS = { "info_player_start", "info_player_deathmatch", "info_player_terrorist", "info_player_counterterrorist", "info_player_combine", "info_player_rebel", "gmod_player_start", "info_player_teamspawn" }

-- where the cell goes for someone at `pos`: position, yaw, size. It always answers:
-- if the whole area is full it uses a spawn point, and at the very end the spot itself.
function P.FindJailSpot(pos)
	local from = openPoint(pos)
	if from then
		local small = P.JailSmall
		for _, try in ipairs({ { 1, 300, true }, { small, 300, true }, { 1, 860, true }, { 1, 860 }, { small, 860 } }) do
			local p = ring(from, try[1], try[2], try[3])
			if p then return p, bestYaw(p, try[1]), try[1] end
		end
	end
	for _, class in ipairs(SPAWNS) do
		for _, e in ipairs(ents.FindByClass(class)) do
			local q = openPoint(e:GetPos())
			local p = q and (ring(q, 1, 520) or ring(q, P.JailSmall, 520))
			if p then
				local k = fits(p + Vector(0, 0, 8), 1, 80) and 1 or P.JailSmall
				return p, bestYaw(p, k), k
			end
		end
	end
	return P.JailGround(from or pos), 0, P.JailSmall
end
