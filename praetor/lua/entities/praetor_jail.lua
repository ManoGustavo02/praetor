-- Praetor: the jail cell. A real prison cell that blocks players and props (one
-- entity with six collision boxes: floor, roof and four walls). How it looks is in
-- praetor/cl_jailcell.lua; a sign over it shows the name, the time left and the reason.
-- The door closes when the player goes in and opens when the jail ends.
-- Spawned and removed by Praetor's !jail; it can't be picked up, removed or tooled.
AddCSLuaFile()

ENT.Type = "anim"
ENT.Base = "base_anim"
ENT.PrintName = "Praetor Jail"
ENT.Spawnable = false
ENT.AdminOnly = true
ENT.RenderGroup = RENDERGROUP_BOTH
ENT.DisableDuplicator = true
ENT.DoNotDuplicate = true
ENT.PhysgunDisabled = true
ENT.m_tblToolsAllowed = {}

-- inside: 120 x 120 x 112, walls 6 thick (the same numbers as cl_jailcell.lua);
-- a smaller cell (GetSize below 1) is used where the full one doesn't fit
local HALF, HIGH, T = 60, 112, 6

local function shell(k)
	local function box(x1, y1, z1, x2, y2, z2)
		return {
			Vector(x1, y1, z1) * k, Vector(x2, y1, z1) * k, Vector(x1, y2, z1) * k, Vector(x2, y2, z1) * k,
			Vector(x1, y1, z2) * k, Vector(x2, y1, z2) * k, Vector(x1, y2, z2) * k, Vector(x2, y2, z2) * k,
		}
	end
	local o = HALF + T
	return {
		box(-o, -o, -T, o, o, 1.5),           -- floor
		box(-o, -o, HIGH, o, o, HIGH + T),    -- roof
		box(-o, -o, 0, -HALF, o, HIGH),       -- walls
		box(HALF, -o, 0, o, o, HIGH),
		box(-HALF, -o, 0, HALF, -HALF, HIGH),
		box(-HALF, HALF, 0, HALF, o, HIGH),
	}
end

function ENT:SetupDataTables()
	self:NetworkVar("Entity", 0, "Prisoner")
	self:NetworkVar("Float", 0, "Size")
	self:NetworkVar("Bool", 0, "Opened")
end

function ENT:Scale()
	local s = self:GetSize()
	return s > 0 and s or 1
end

function ENT:BuildShell()
	local k = self:Scale()
	-- the same collision on both sides, so walking into the walls doesn't stutter
	self:PhysicsInitMultiConvex(shell(k))
	self:SetSolid(SOLID_VPHYSICS)
	self:SetMoveType(MOVETYPE_NONE)
	self:EnableCustomCollisions(true)
	self:DrawShadow(false)
	local phys = self:GetPhysicsObject()
	if IsValid(phys) then phys:EnableMotion(false) end
	self.BuiltSize = k
	if CLIENT then
		local o = (HALF + T + 50) * k
		self:SetRenderBounds(Vector(-o, -o, -50 * k), Vector(o, o, HIGH * k + 70))
	end
end

function ENT:Initialize()
	if SERVER and self:GetSize() <= 0 then self:SetSize(1) end
	self:BuildShell()
	if CLIENT then
		self.Born = CurTime()
		self.Door = 1
	end
end

if SERVER then
	function ENT:UpdateTransmitState() return TRANSMIT_PVS end
	function ENT:CanTool() return false end
	function ENT:CanProperty() return false end
	function ENT:GravGunPickupAllowed() return false end
	function ENT:GravGunPunt() return false end
	function ENT:OnTakeDamage() end

	-- the jail is over: the door opens, nothing blocks anymore and the cell goes away
	function ENT:Release()
		if self:GetOpened() then return end
		self:SetOpened(true)
		self:SetPrisoner(NULL)
		self:SetNotSolid(true)
		self:EmitSound("doors/door_metal_thin_open1.wav", 70, 95)
		SafeRemoveEntityDelayed(self, 1.6)
	end
	return
end

-- ------------------------------------------------------------------ drawing
local P = Praetor
local FAR = 2600 * 2600

function ENT:Think()
	-- the size arrives a moment after the entity on some connections
	if self.BuiltSize ~= self:Scale() then self:BuildShell() end
	local open = self:GetOpened()
	if open and not self.LetGo then
		self.LetGo = true
		self:SetNotSolid(true)
	end
	-- open when it appears, then it slams shut; open again at the end
	local target = open and 1 or ((CurTime() - (self.Born or 0) > 0.25) and 0 or 1)
	local old = self.Door or 1
	self.Door = math.Approach(old, target, FrameTime() * (open and 1.4 or 3.2))
	if old > 0 and self.Door == 0 and target == 0 then
		self:EmitSound("doors/door_metal_medium_close1.wav", 70, 100)
	end

	local J = P and P.JailCell
	if not J or not J.Update then return end
	local d = EyePos():DistToSqr(self:GetPos())
	if d > FAR then return end
	-- the light is checked when it appears and every 4 seconds
	if not self.CellArt or (self.NextLight or 0) < CurTime() then
		self.NextLight = CurTime() + 4
		J.Update(self, self:Scale())
	end
	if d < 900 * 900 then
		local dl = DynamicLight(self:EntIndex())
		if dl then
			dl.pos = self:LocalToWorld(Vector(0, 0, HIGH - 14) * self:Scale())
			dl.r, dl.g, dl.b = 255, 214, 150
			dl.brightness = 1
			dl.decay = 800
			dl.size = 170 * self:Scale()
			dl.dietime = CurTime() + 0.3
		end
	end
end

function ENT:OnRemove()
	local J = P and P.JailCell
	if not J or not J.Free then return end
	-- a full update also calls OnRemove: only clean up if it is really gone
	local art, props = self.CellArt, self.CellProps
	timer.Simple(0, function()
		if not IsValid(self) then J.Free({ CellArt = art, CellProps = props }) end
	end)
end

function ENT:Draw()
	local J = P and P.JailCell
	if not J or not J.Draw then return end
	if EyePos():DistToSqr(self:GetPos()) > FAR * 4 then return end
	if not self.CellArt then J.Update(self, self:Scale()) end
	local e = self.Door or 0
	J.Draw(self, self:Scale(), e * e * (3 - 2 * e))
	if EyePos():DistToSqr(self:GetPos()) < 1800 * 1800 then J.DrawProps(self, self:Scale()) end
end

-- the halo of the lamp, and the sign above the cell: name, time left and reason
function ENT:DrawTranslucent()
	if not P or not P.UI or not P.JailInfo then return end
	local eye = EyePos()
	local k = self:Scale()
	local top = self:GetPos() + Vector(0, 0, HIGH * k + 22)
	if eye:DistToSqr(top) > 1400 * 1400 then return end
	if P.JailCell and P.JailCell.DrawGlow then P.JailCell.DrawGlow(self, k) end
	local ply = self:GetPrisoner()
	if not IsValid(ply) then return end
	local info = P.JailInfo(ply)
	local ang = (eye - top):Angle()
	ang = Angle(0, ang.y + 90, 90)
	cam.Start3D2D(top + Vector(0, 0, math.sin(RealTime() * 1.5) * 1.2), ang, 0.09)
		P.DrawJailSign(ply, info)
	cam.End3D2D()
end
