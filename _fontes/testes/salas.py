# Testa a sala de atendimento fora do jogo: quem senta onde, a virada das cadeiras, levantar, sentar de novo e o fim.
# Uso: python salas.py
import io, os, re, sys
from lupa.luajit21 import LuaRuntime
sys.stdout.reconfigure(encoding="utf-8")
R = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))).replace("\\", "/") + "/praetor/lua/praetor/"
BASE = r'''
local M = math
NOW = 100
function CurTime() return NOW end function SysTime() return NOW end
function IsValid(o) return o ~= nil and o ~= false and o.ok == true end
function isstring(v) return type(v) == "string" end function istable(v) return type(v) == "table" end
function M.Round(v, d) local k = 10 ^ (d or 0) return M.floor(v * k + 0.5) / k end
function M.Clamp(v, a, b) return M.max(a, M.min(b, v)) end
local V = {} V.__index = V
function Vector(x, y, z) return setmetatable({ x = x or 0, y = y or 0, z = z or 0 }, V) end
V.__add = function(a, b) return Vector(a.x + b.x, a.y + b.y, a.z + b.z) end
V.__sub = function(a, b) return Vector(a.x - b.x, a.y - b.y, a.z - b.z) end
V.__mul = function(a, k) return Vector(a.x * k, a.y * k, a.z * k) end
function V:DistToSqr(o) local d = self - o return d.x * d.x + d.y * d.y + d.z * d.z end
function V:Angle() return Angle(0, M.deg(M.atan2(self.y, self.x)), 0) end
function Angle(p, y, r) return { p = p or 0, y = y or 0, r = r or 0, Forward = function(s) return Vector(M.cos(M.rad(s.y)), M.sin(M.rad(s.y)), 0) end } end
local function rot(v, yaw) local c, s = M.cos(M.rad(yaw)), M.sin(M.rad(yaw)) return Vector(v.x * c - v.y * s, v.x * s + v.y * c, v.z) end
function WorldToLocal(p, _, o, a) return rot(p - o, -a.y) end
vector_origin, angle_zero, color_black = Vector(), Angle(), {}
function Color(...) return { ... } end
SCREENFADE = { IN = 1 } MOVETYPE_NOCLIP, MOVETYPE_WALK, COLLISION_GROUP_WORLD, RENDERMODE_TRANSALPHA = 8, 2, 20, 1
MASK_SOLID, MASK_SOLID_BRUSHONLY, MASK_PLAYERSOLID = 1, 2, 3
HOOKS = {}
hook = { Add = function(n, id, f) HOOKS[n] = HOOKS[n] or {} HOOKS[n][id] = f end, Run = function() end }
function Fire(n, ...) for _, f in pairs(HOOKS[n] or {}) do f(...) end end
TIMERS, LATER = {}, {}
timer = { Create = function(id, _, _, f) TIMERS[id] = f end, Simple = function(_, f) LATER[#LATER + 1] = f end }
function Later() local l = LATER LATER = {} for _, f in ipairs(l) do f() end end
function Tick(secs) for _ = 1, M.floor(secs * 66) do NOW = NOW + 1 / 66 Fire("Think") end Later() TIMERS["Praetor.SitsInside"]() end
util = { IsValidModel = function() return true end, IsInWorld = function() return true end,
	TraceLine = function(t) return { HitSky = true, HitPos = t.start + Vector(0, 0, 3000) } end,
	TraceHull = function() return { Hit = false, StartSolid = false } end }
game = { GetMap = function() return "gm_construct" end }
os = os
ENTS = {}
ents = { FindByClass = function() return {} end, Create = function(c)
	local e = { ok = true, class = c, pos = Vector(), ang = Angle() }
	function e:SetPos(p) self.pos = p end function e:GetPos() return self.pos end
	function e:SetAngles(a) self.ang = a end function e:GetAngles() return self.ang end
	function e:LocalToWorld(v) return self.pos + rot(v, self.ang.y) end
	function e:GetDriver() return self.driver end
	function e:GetPhysicsObject() return { ok = true, EnableMotion = function() end } end
	function e:EmitSound() SOUNDS = (SOUNDS or 0) + 1 end
	function e:Remove() self.ok = false if self.driver then self.driver.veh = nil end end
	for _, k in ipairs({ "SetModel", "SetKeyValue", "Spawn", "Activate", "SetVehicleClass", "SetCollisionGroup", "DrawShadow", "SetRenderMode", "SetColor", "SetNW2Int", "SetNW2Bool" }) do e[k] = function() end end
	ENTS[#ENTS + 1] = e return e
end }
PL = {}
player = { GetAll = function() return PL end, GetBySteamID64 = function(s) for _, p in ipairs(PL) do if p.sid == s then return p end end end }
Praetor = { Settings = { sit_auto = true, sit_god = true, lang = "pt" }, DB = { Get = function(_, d) return d end, Set = function() end, Row = function() end } }
local P = Praetor
function P.Setting(k) return P.Settings[k] end
function P.Str(s) return s end function P.Trim(s) return s end function P.LText(_, k) return k end
function P.LogPly(p) return p end function P.Log() end function P.Notify() end function P.Send() end function P.Receive() end
function P.SaveReturn() end function P.Has() return true end function P.WithPerm() return {} end function P.KnownName() return "?" end function P.FormatDuration() return "" end
function Ply(name, o)
	local p = { ok = true, name = name, sid = "7656" .. name, pos = Vector(#PL * 50, 0, 0), ang = Angle(), move = 2 }
	for k, v in pairs(o or {}) do p[k] = v end
	function p:SteamID64() return self.sid end function p:Nick() return self.name end function p:IsPlayer() return true end
	function p:Alive() return true end function p:Spawn() end
	function p:GetPos() return self.veh and self.veh.pos or self.pos end function p:SetPos(v) self.pos = v end
	function p:EyeAngles() return self.ang end function p:SetEyeAngles(a) self.ang = a end
	function p:SetLocalVelocity() end function p:GetHull() return Vector(), Vector() end
	function p:GetMoveType() return self.move end function p:SetMoveType(m) self.move = m end
	function p:ScreenFade() self.fades = (self.fades or 0) + 1 end
	function p:SetNW2Bool(k, v) self[k] = v end
	function p:InVehicle() return self.veh ~= nil end
	function p:EnterVehicle(v) if self.novehicle or v.driver then return end self.veh = v v.driver = self Fire("PlayerEnteredVehicle", self, v) end
	function p:ExitVehicle() local v = self.veh if not v then return end self.pos = v.pos self.veh = nil v.driver = nil Fire("PlayerLeaveVehicle", self, v) end
	PL[#PL + 1] = p return p
end
'''
def novo():
    L = LuaRuntime(unpack_returned_tuples=True); L.execute(BASE)
    s = re.sub(r"\bcontinue\b", "goto CONT", io.open(R + "sv_sits.lua", encoding="utf-8").read())
    s = s.replace("if room and room.gen and not inOffice(room, p, 18) then goto CONT end", "if not (room and room.gen and not inOffice(room, p, 18)) then").replace("if not tr.Hit then return p end\n", "if not tr.Hit then return p end\n\t\tend\n")
    L.execute(s); return L
ok = 0; ruins = 0
def caso(nome, lua):
    global ok, ruins
    try: r = novo().execute("local P = Praetor\n" + lua)
    except Exception as e: r = str(e)[:300]
    if r is None: ok += 1; print("OK   ", nome)
    else: ruins += 1; print("FALHA", nome, "->", r)
START = '''
local A, B, C = Ply("staff"), Ply("ana"), Ply("bia")
local s0 = A.pos
assert(P.StartSit(A, { B, C }))
local sit = P.Sits[1]
local function at(p) local d = WorldToLocal(p:GetPos(), nil, sit.room.c, Angle(0, sit.room.yaw, 0)) return math.Round(d.x), math.Round(d.y) end
'''
caso("staff na cadeira grande, jogadores nas duas da frente", START + '''
assert(A.veh and A.veh.PraetorSeat.staff, "staff em pé") assert(B.veh and C.veh and B.veh ~= C.veh, "jogador em pé")
assert(not B.veh.PraetorSeat.hidden and not C.veh.PraetorSeat.hidden, "foi para o sofá")
assert(A.fades == 1, "sem escurecer") assert(A.pr_insit and B.pr_insit, "sem o selo de atendimento")''')
caso("a cadeira começa virada e termina de frente", START + '''
assert(A.veh.PraetorOff == 150, "não começou virada: " .. A.veh.PraetorOff)
local last, big = 150, 0
for i = 1, 200 do NOW = NOW + 1 / 66 Fire("Think") big = math.max(big, math.abs(A.veh.PraetorOff - last)) last = A.veh.PraetorOff end
assert(A.veh.PraetorOff == 0, "não chegou: " .. A.veh.PraetorOff) assert(big < 5, "deu um pulo de " .. big)
assert(SOUNDS == 3, "sons " .. tostring(SOUNDS))
assert(A.veh.ang.y == A.veh.PraetorYaw)''')
caso("a staff olha para os jogadores e eles para ela", START + '''
Tick(3)
local function front(p) return (p.veh.ang.y + p.ang.y) % 360 end
local function to(a, b) local d = b:GetPos() - a:GetPos() return d:Angle().y % 360 end
for _, q in ipairs({ { A, B }, { B, A }, { C, A } }) do local d = math.abs((front(q[1]) - to(q[1], q[2]) + 180) % 360 - 180) assert(d < 20, q[1].name .. " olha " .. d .. " graus fora") end''')
caso("E levanta: fica ao lado, e a cadeira vira um pouco", START + '''
Tick(3) local v = B.veh B:ExitVehicle() Tick(2)
local x, y = at(B) assert(not B.veh and math.abs(y) > 60, "ficou em " .. x .. "," .. y) assert(math.abs(v.PraetorOff) == 48, "cadeira em " .. v.PraetorOff)
B:EnterVehicle(v) Tick(2) assert(B.veh == v and v.PraetorOff == 0, "não voltou")''')
caso("sentar de novo enquanto a cadeira ainda vira", START + '''
Tick(3) local v = A.veh A:ExitVehicle() Tick(0.2) A:EnterVehicle(v) Tick(2) assert(v.PraetorOff == 0, "parou em " .. v.PraetorOff)''')
caso("mais gente do que lugar: sofá e depois em pé", '''
local A = Ply("staff") local l = {} for i = 1, 6 do l[i] = Ply("j" .. i) end
assert(P.StartSit(A, l)) local sofa, pe = 0, 0
for _, p in ipairs(l) do if not p.veh then pe = pe + 1 elseif p.veh.PraetorSeat.hidden then sofa = sofa + 1 end end
assert(sofa == 2 and pe == 2, "sofá " .. sofa .. " em pé " .. pe)''')
caso("outro addon não deixa sentar: fica em pé dentro da sala", '''
local A, B = Ply("staff"), Ply("ana", { novehicle = true })
assert(P.StartSit(A, { B })) Tick(1)
local d = WorldToLocal(B:GetPos(), nil, P.Sits[1].room.c, Angle(0, P.Sits[1].room.yaw, 0)) assert(not B.veh and math.abs(d.x) < 160 and math.abs(d.y) < 120)''')
caso("quem saiu da sala volta sentado", START + '''
Tick(3) B:ExitVehicle() Tick(1) B.pos = Vector(9999, 0, 0) Tick(1) assert(B.veh, "não voltou")''')
caso("levado para outro lugar pela staff não é puxado para a cadeira", START + '''
Tick(3) P.Sits[1].members[B.sid] = nil B:ExitVehicle() B:SetPos(Vector(5, 5, 5)) Tick(1) assert(B.pos.x == 5, "puxou")''')
caso("limpar o mapa refaz a sala e senta todo mundo de novo", START + '''
Tick(3) for _, e in ipairs(ENTS) do e:Remove() end Fire("PostCleanupMap") Later() Tick(3) assert(IsValid(sit.room.ent) and A.veh and A.veh.ok and B.veh and C.veh)''')
caso("fim: todos voltam para onde estavam e nada sobra", START + '''
local b0 = sit.back[B.sid].pos Tick(3) P.EndSit(sit, A) Tick(1)
assert(not A.veh and not B.veh and not C.veh) assert(B.pos.x == b0.x and B.pos.z == b0.z, "voltou para outro lugar") assert(B.pr_insit == false and A.pr_insit == false, "ficou em atendimento")
for _, e in ipairs(ENTS) do assert(not e.ok, "sobrou " .. e.class) end''')
print(ok, "OK,", ruins, "falhas"); sys.exit(1 if ruins else 0)
