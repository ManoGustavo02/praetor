# Testa o detector de cheats fora do jogo com "mãos" de mentira. Uso: python cheats.py
import io, os, sys
from lupa.luajit21 import LuaRuntime
sys.stdout.reconfigure(encoding="utf-8")
R = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))).replace("\\", "/") + "/praetor/lua/praetor/"
BASE = r'''
bit = require("bit")
local M = math
NOW, TICK = 100, 1
IN_ATTACK, IN_JUMP, IN_LEFT, IN_RIGHT = 1, 2, 128, 256
MOVETYPE_WALK, OBS_MODE_NONE, MASK_SOLID_BRUSHONLY = 2, 0, 1
function isstring(v) return type(v) == "string" end function istable(v) return type(v) == "table" end
function IsValid(o) return istable(o) and o.ok == true end
function CurTime() return NOW end function Color() end function MsgC() end
function M.Round(v) return M.floor(v + 0.5) end
function M.AngleDifference(a, b) local d = (a - b) % 360 if d > 180 then d = d - 360 end return d end
table.Count = function(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end
engine = { TickInterval = function() return 1 / 66 end, TickCount = function() return TICK end }
HOOKS, TIMERS, OUT = {}, {}, {}
hook = { Add = function(n, id, f) HOOKS[n] = f end, Run = function() end }
timer = { Create = function(id, _, _, f) TIMERS[id] = f end, Simple = function() end }
META = {} function META:SetEyeAngles() end
function FindMetaTable() return META end
player = { GetHumans = function() return PL end, GetAll = function() return PL end }
util = { TraceLine = function() return { Hit = WALL } end }
file = { Exists = function(p) return p == "autorun/bom.lua" end }
function GetConVar() return { GetInt = function() return 0 end } end
V = {} V.__index = V V.__sub = function(a, b) return setmetatable({ x = a.x - b.x, y = a.y - b.y }, V) end V.__div = function(a, k) return setmetatable({ x = a.x / k, y = a.y / k }, V) end
function V:Angle() return { y = math.deg(math.atan2(self.y, self.x)), p = 0 } end function V:DistToSqr(o) return (self.x - o.x) ^ 2 + (self.y - o.y) ^ 2 end HITGROUP_HEAD = 1
function V:Length() return M.sqrt(self.x ^ 2 + self.y ^ 2) end function V:Dot(o) return self.x * o.x + self.y * o.y end function V:Length2DSqr() return self.x ^ 2 + self.y ^ 2 end
function Vec(x, y) return setmetatable({ x = x, y = y }, V) end
Praetor = { Ranks = {} } local P = Praetor
function P.RegisterPerm() end function P.Setting(k) return k ~= "webhook_cheat" end function P.SIDOf(p) return p.n end function P.Str(s) return s end
function P.IsOwner() return false end function P.Has() return false end function P.Send() end function P.Receive(_, _, f) ENV = f end
function Head(p, t, g) TICK = TICK + 1 HOOKS.ScalePlayerDamage(t, g, { GetAttacker = function() return p end, IsBulletDamage = function() return true end }) end
function Track(n, shake) A.look = B for i = 1, n do local y = i * 0.3 B.pos = Vec(900 * math.cos(math.rad(y)), 900 * math.sin(math.rad(y))) Cmd(A, y + 0.7 + (math.random() - 0.5) * shake, 0, 1, 12) end end
function P.Security(p, k, i) OUT[#OUT + 1] = p.n .. " " .. k .. " " .. i end
function Ply(n) return setmetatable({ ok = true, n = n, pos = Vec(0, 0), ground = true, ang = { y = 0 }, vel = Vec(0, 0) }, { __index = function(t, k) return META[k] or ({ IsBot = function() return false end, Alive = function() return true end, InVehicle = function() return false end,
	GetObserverMode = function() return 0 end, OnGround = function(s) return s.ground end, GetMoveType = function() return 2 end, Ping = function() return 30 end, Nick = function(s) return s.n end, IsPlayer = function() return true end,
	GetActiveWeapon = function() return { ok = true, Clip1 = function() return 10 end, GetClass = function() return "weapon_ak" end } end, GetEyeTraceNoCursor = function(s) return { Entity = s.look } end, PacketLoss = function() return 0 end, TimeConnected = function() return 999 end,
	EyePos = function(s) return s.pos end, GetPos = function(s) return s.pos end, WorldSpaceCenter = function(s) return s.pos end, GetVelocity = function(s) return s.vel end, EyeAngles = function(s) return s.ang end, GetAimVector = function(s) return s.aim or Vec(1, 0) end })[k] end }) end
function Cmd(p, y, pit, btn, mouse) TICK = TICK + 1 NOW = NOW + 1 / 66
	HOOKS.StartCommand(p, { IsForced = function() return false end, GetViewAngles = function() return { y = y, p = pit or 0 } end, GetButtons = function() return btn or 0 end, GetMouseX = function() return mouse or 0 end, GetMouseY = function() return 0 end }) end
function Hit(p, t) HOOKS.EntityTakeDamage(t, { GetAttacker = function() return p end, IsBulletDamage = function() return true end }) end
PL = { Ply("A"), Ply("B"), Ply("C"), Ply("D"), Ply("E"), Ply("F"), Ply("G"), Ply("H") } A, B = PL[1], PL[2]
'''
def caso(nome, corpo, quer):
    L = LuaRuntime(); L.execute(BASE); L.execute(io.open(R + "sv_cheats.lua", encoding="utf-8").read()); L.execute(corpo)
    o = list(L.eval("OUT").values()); ok = (any(quer in x for x in o) if quer else not o); print("OK  " if ok else "ERRO", nome, o); return ok
C = [
 ("aimbot: pula 40° sem mouse, acerta e volta", "for i=1,6 do for j=1,30 do Cmd(A,0,0,0,3) end Cmd(A,40,0,1,0) Hit(A,B) Cmd(A,40,0,1,0) Cmd(A,0,0,0,0) end", "cheat_aim"),
 ("mira silenciosa com o mouse mexendo", "for i=1,4 do for j=1,30 do Cmd(A,j*0.1,0,0,3) end Cmd(A,43,0,1,3) Hit(A,B) Cmd(A,3.1,0,0,3) end", "cheat_aim"),
 ("mira grudada em quem se mexe", "Track(120, 0)", "cheat_lock"),
 ("mão boa acompanhando (treme 0,5°)", "Track(3000, 0.5)", None),
 ("24 de 25 na cabeça de longe", "for j=1,3 do Cmd(A,0,0,0,1) end B.pos=Vec(2000,0) for i=1,25 do Head(A,B,i==5 and 2 or 1) end", "cheat_head"),
 ("metade na cabeça", "for j=1,3 do Cmd(A,0,0,0,1) end B.pos=Vec(2000,0) for i=1,99 do Head(A,B,i%2) end", None),
 ("flick com o mouse e acerto", "for i=1,40 do for j=1,20 do Cmd(A,0,0,0,3) end for j=1,3 do Cmd(A,j*13.3,0,0,400) end for j=1,4 do Cmd(A,40+j*0.2,0,1,9) end Hit(A,B) for j=1,4 do Cmd(A,40-j*10+math.random()*2,0,0,-300) end end", None),
 ("servidor vira o jogador (teleporte)", "for i=1,30 do Cmd(A,0,0,0,1) A:SetEyeAngles() Cmd(A,90,0,1,0) Hit(A,B) for j=1,200 do Cmd(A,90,0,0,1) end A:SetEyeAngles() Cmd(A,0,0,0,0) for j=1,200 do Cmd(A,0,0,0,1) end end", None),
 ("triggerbot", "for i=1,20 do A.look=nil for j=1,20 do Cmd(A,0,0,0,2) end A.look=B Cmd(A,0,0,0,2) Cmd(A,0,0,0,2) Cmd(A,0,0,1,2) end", "cheat_trigger"),
 ("reação humana (200 ms)", "for i=1,40 do A.look=nil for j=1,20 do Cmd(A,0,0,0,2) end A.look=B for j=1,13 do Cmd(A,0,0,0,2) end Cmd(A,0,0,1,2) end", None),
 ("spinbot", "for i=1,400 do Cmd(A,(i*30)%360,0,0,0) end", "cheat_angles"),
 ("anti-aim: pitch 180", "for i=1,30 do Cmd(A,0,180,0,1) end", "cheat_angles"),
 ("script de pulo", "for i=1,20 do A.ground=true Cmd(A,0,0,2,1) A.ground=false for j=1,30 do Cmd(A,0,0,0,1) end end", "cheat_hop"),
 ("pulo com a rodinha do mouse", "for i=1,40 do A.ground=true Cmd(A,0,0,(i%2==0) and 2 or 0,1) A.ground=false for j=1,30 do Cmd(A,0,0,(j>25 and j%2==0) and 2 or 0,1) end end", None),
 ("espaço segurado (auto bhop do servidor)", "for i=1,40 do A.ground=true Cmd(A,0,0,2,1) A.ground=false for j=1,30 do Cmd(A,0,0,2,1) end end", None),
 ("speedhack 2x", "for k=1,5 do for i=1,660 do Cmd(A,0,0,0,1) end TIMERS['Praetor.CheatSpeed']() end", "cheat_speed"),
 ("velocidade normal", "for k=1,9 do for i=1,332 do Cmd(A,0,0,0,1) end TIMERS['Praetor.CheatSpeed']() end", None),
 ("segue pela parede", "WALL=true for k=1,4 do for i=1,20 do NOW=NOW+0.2 local a=i*0.02+k B.pos=Vec(1000*math.cos(a),1000*math.sin(a)) B.vel=Vec(200,0) A.aim=Vec(math.cos(a),math.sin(a)) A.ang={y=math.deg(a)} TIMERS['Praetor.CheatWall']() end end", "cheat_wall"),
 ("segue quem está à vista", "WALL=false for k=1,4 do for i=1,20 do NOW=NOW+0.2 local a=i*0.02+k B.pos=Vec(1000*math.cos(a),1000*math.sin(a)) B.vel=Vec(200,0) A.aim=Vec(math.cos(a),math.sin(a)) A.ang={y=math.deg(a)} TIMERS['Praetor.CheatWall']() end end", None),
 ("script de fora", "ENV(A,{c=0,l=0,f={},h={{'CreateMove:x','lua/coisa.lua'}}})", "cheat_lua"),
 ("só scripts do servidor", "for i=1,9 do NOW=NOW+95 ENV(A,{c=0,l=0,f={},h={{'CreateMove:x','addons/a/lua/autorun/bom.lua'},{'HUDPaint:y','LuaCmd'}}}) end", None),
 ("sv_cheats só no jogador", "for i=1,3 do NOW=NOW+95 ENV(A,{c=1,l=0,f={},h={}}) end", "sv_cheats"),
 ("metade do servidor acusa: desliga", "for k=1,8 do ENV(PL[k],{c=0,l=0,f={'render.Capture'},h={}}) end OUT[#OUT]=nil OUT[#OUT]=nil OUT[#OUT]=nil OUT = #OUT==0 and {} or {'x'}", None),
]
bad = sum(not caso(*c) for c in C); print("falhas:", bad); sys.exit(bad)
