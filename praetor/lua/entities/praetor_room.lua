-- Praetor: the support room. A closed office up in the sky: one entity with the floor, the
-- ceiling, the four walls and the desk as collision. How it looks is in
-- praetor/cl_sitroom.lua. Spawned and removed by the support rooms (sv_sits.lua); it can't be
-- picked up, removed or tooled, and nobody gets out of it on their own.
AddCSLuaFile()

ENT.Type = "anim"
ENT.Base = "base_anim"
ENT.PrintName = "Praetor Support Room"
ENT.Spawnable = false
ENT.AdminOnly = true
ENT.RenderGroup = RENDERGROUP_BOTH
ENT.DisableDuplicator = true
ENT.DoNotDuplicate = true
ENT.PhysgunDisabled = true
ENT.m_tblToolsAllowed = {}

-- the same numbers as cl_sitroom.lua; the walls are thicker on the outside, so nothing fast
-- goes through them
local X, Y, Z, T = 170, 130, 124, 10
ENT.InX, ENT.InY, ENT.InZ = X, Y, Z

local function shell()
	local function box(x1, y1, z1, x2, y2, z2)
		return { Vector(x1, y1, z1), Vector(x2, y1, z1), Vector(x1, y2, z1), Vector(x2, y2, z1), Vector(x1, y1, z2), Vector(x2, y1, z2), Vector(x1, y2, z2), Vector(x2, y2, z2) }
	end
	local ox, oy = X + T, Y + T
	return {
		box(-ox, -oy, -T, ox, oy, 0), box(-ox, -oy, Z, ox, oy, Z + T),
		box(-ox, -oy, 0, -X, oy, Z), box(X, -oy, 0, ox, oy, Z),
		box(-X, -oy, 0, X, -Y, Z), box(-X, Y, 0, X, oy, Z),
		box(-86, -46, 0, -39, 46, 31),      -- desk
		box(50, 28, 0, 88, 53, 17), box(50, -51, 0, 88, -26, 17), -- armchairs (low: you can stand on them)
		box(30, -Y, 0, 102, -92, 18),       -- sofa
		box(-X, 74, 0, -150, 122, 86), box(-X, -122, 0, -150, -74, 86), -- shelves
	}
end

function ENT:Initialize()
	self:PhysicsInitMultiConvex(shell())
	self:SetSolid(SOLID_VPHYSICS)
	self:SetMoveType(MOVETYPE_NONE)
	self:EnableCustomCollisions(true)
	self:DrawShadow(false)
	local phys = self:GetPhysicsObject()
	if IsValid(phys) then phys:EnableMotion(false) end
	if CLIENT then self:SetRenderBounds(Vector(-X - 20, -Y - 20, -20), Vector(X + 20, Y + 20, Z + 20)) end
end

if SERVER then
	function ENT:UpdateTransmitState() return TRANSMIT_PVS end
	function ENT:CanTool() return false end
	function ENT:CanProperty() return false end
	function ENT:GravGunPickupAllowed() return false end
	function ENT:GravGunPunt() return false end
	function ENT:OnTakeDamage() end
	return
end

-- ------------------------------------------------------------------ drawing
local P = Praetor
local FAR = 4200 * 4200

function ENT:Think()
	local R = P and P.SitRoom
	if not R or not R.Update or EyePos():DistToSqr(self:GetPos()) > FAR then return end
	if not self.RoomArt or (self.NextLight or 0) < CurTime() then
		self.NextLight = CurTime() + 6
		R.Update(self)
	end
end

function ENT:OnRemove()
	local R = P and P.SitRoom
	if not R or not R.Free then return end
	-- a full update also calls OnRemove: only clean up if it is really gone
	local art, props = self.RoomArt, self.RoomProps
	timer.Simple(0, function() if not IsValid(self) then R.Free({ RoomArt = art, RoomProps = props }) end end)
end

function ENT:Draw()
	local R = P and P.SitRoom
	if not R or not R.Draw then return end
	local d = EyePos():DistToSqr(self:GetPos())
	if d > FAR then return end
	if not self.RoomArt then R.Update(self) end
	R.Draw(self)
	if d < 700 * 700 then R.DrawProps(self) end
end

function ENT:DrawTranslucent()
	local R = P and P.SitRoom
	if not R or not R.DrawTexts or EyePos():DistToSqr(self:GetPos()) > 500 * 500 then return end
	R.DrawTexts(self)
end
