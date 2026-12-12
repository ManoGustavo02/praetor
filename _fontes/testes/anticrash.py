# Testa a lógica do anti-crash fora do jogo: cada caso monta props de mentira e roda o Think.
# Uso: python anticrash.py
import io, os, sys
from lupa.luajit21 import LuaRuntime
sys.stdout.reconfigure(encoding="utf-8")
R = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))).replace("\\", "/") + "/praetor/lua/praetor/"
BASE = r'''
local M = math
NOW, SIM = 1000, 0
function SysTime() return NOW end
function CurTime() return NOW end
function IsValid(o) return o ~= nil and o ~= false and o.ok == true end
function isstring(v) return type(v) == "string" end
function istable(v) return type(v) == "table" end
function M.Clamp(v, a, b) return M.max(a, M.min(b, v)) end
function M.Round(v, d) local k = 10 ^ (d or 0) return M.floor(v * k + 0.5) / k end
function Color() return {} end function MsgC() end
HOOKS = {}
hook = { Add = function(n, id, f) HOOKS[n] = HOOKS[n] or {} HOOKS[n][id] = f end, Run = function() end }
TIMERS = {}
timer = { Create = function(id, _, _, f) TIMERS[id] = f end, Simple = function(_, f) end }
engine = { TickInterval = function() return 0.015 end }
physenv = { GetLastSimulationTime = function() return SIM end }
net = { Incoming = function() end }
ENTS = {}
ents = { GetAll = function() local t = {} for _, e in ipairs(ENTS) do if e.ok then t[#t + 1] = e end end return t end }
player = { GetHumans = function() return {} end }
constraint, cleanup = {}, {}
vector_origin = {}
OUT = {}
Praetor = { Settings = { ac_enabled = true, ac_lag = true, ac_lag_ms = 120, ac_min_awake = 25, ac_action = "remove", ac_last = "freeze", ac_block_secs = 30, ac_notify = true, ac_crazy = false } }
local P = Praetor
function P.Setting(k) return P.Settings[k] end
function P.IsOwner(p) return p.owner == true end
function P.Has() return false end
function P.LogPly(p) return p end
function P.Log(_, k, a) OUT[#OUT + 1] = k .. ":" .. tostring(a and a.V) end
function P.Notify(p, k) OUT[#OUT + 1] = "@" .. p.name .. " " .. k end
function P.Send() end function P.Receive(n, _, f) P["rq_" .. n] = f end
local id = 0
function Ply(name) id = id + 1 return { ok = true, name = name, IsPlayer = function() return true end, Nick = function() return name end, SteamID64 = function() return "7656" .. name end } end
function Prop(owner, o)
	o = o or {}
	local ph = { ok = true, on = o.frozen ~= true, sleep = o.sleep, pen = o.stuck }
	function ph:IsMotionEnabled() return self.on end
	function ph:IsAsleep() return self.sleep == true end
	function ph:IsPenetrating() return self.pen == true end
	function ph:EnableMotion(v) self.on = v end
	function ph:Sleep() self.sleep = true end function ph:Wake() self.sleep = false end
	local e = { ok = true, class = o.class or "prop_physics", ph = ph, PraetorOwner = not o.bought and owner or nil }
	for _, k in ipairs({ "IsPlayer", "IsNPC", "IsWorld", "IsVehicle", "IsWeapon" }) do e[k] = function() return false end end
	function e:GetClass() return self.class end
	function e:GetPhysicsObject() return self.ph end
	function e:Remove() self.ok = false end
	function e:CPPIGetOwner() return owner end
	ENTS[#ENTS + 1] = e
	return e
end
-- roda `secs` segundos com ticks de `dt`, a física gastando `share` do tick
function Run(secs, dt, share, stop)
	local t = 0
	while t < secs do
		NOW = NOW + dt t = t + dt SIM = dt * share
		HOOKS.Think["Praetor.AntiCrash"]()
		if stop and stop() then break end
	end
end
'''
def caso(nome, corpo, espera):
    L = LuaRuntime(unpack_returned_tuples=True); L.execute(BASE)
    src = io.open(R + "sv_anticrash.lua", encoding="utf-8").read()
    L.execute(src); L.execute("Run(70, 0.015, 0.1)  OUT = {}")
    L.execute(corpo)
    out = list(L.eval("OUT").values()); viva = L.eval("function() local a,f=0,0 for _,e in ipairs(ENTS) do if e.ok then a=a+1 if e.PraetorACLock then f=f+1 end end end return a,f end")()
    ok = espera(out, *viva); print("OK  " if ok else "ERRO", nome, "|", out, "| vivos, travados:", viva)
    return ok
C = [
 ("culpado claro: apaga só os dele", 'A,B=Ply("A"),Ply("B") for i=1,60 do Prop(A,{stuck=i<30}) end for i=1,20 do Prop(B) end Run(6,0.2,0.8,function() return #OUT>0 end) Run(5,0.015,0.1)', lambda o, v, f: v == 20 and f == 0 and any("owner_rm" in x for x in o)),
 ("lag de script com props se mexendo: não toca em nada", 'A=Ply("A") for i=1,60 do Prop(A,{stuck=i<10}) end Run(20,0.2,0.1)', lambda o, v, f: v == 60 and f == 0 and not o),
 ("travadinha única: não faz nada", 'A=Ply("A") for i=1,60 do Prop(A) end Run(1,0.015,0.1) Run(0.7,0.7,0.9) Run(5,0.015,0.1)', lambda o, v, f: v == 60 and not o),
 ("congelados e dormindo não contam", 'A=Ply("A") for i=1,200 do Prop(A,{frozen=i%2==0,sleep=true}) end Run(20,0.2,0.8)', lambda o, v, f: v == 200 and not o),
 ("sem culpado claro e lag continua: congela tudo, travado", 'A,B,D=Ply("A"),Ply("B"),Ply("D") for i=1,30 do Prop(A) Prop(B) Prop(D) end Run(9,0.2,0.8)', lambda o, v, f: v == 90 and f == 90),
 ("opção de apagar tudo no fim", 'Praetor.Settings.ac_last="remove" A,B,D=Ply("A"),Ply("B"),Ply("D") for i=1,30 do Prop(A) Prop(B) Prop(D) end Run(9,0.2,0.8)', lambda o, v, f: v == 0),
 ("coisas compradas no DarkRP não são apagadas", 'A=Ply("A") for i=1,40 do Prop(A,{stuck=true}) end for i=1,5 do Prop(A,{class="money_printer",bought=true}) end Run(5,0.2,0.8,function() return #OUT>0 end)', lambda o, v, f: v == 5),
 ("tick de 3 s na física com pilha: age na hora", 'A=Ply("A") for i=1,50 do Prop(A,{stuck=true}) end Run(3,3,0.9)', lambda o, v, f: v == 0 and any("owner_rm" in x for x in o)),
 ("tick de 3 s fora da física: ignora", 'A=Ply("A") for i=1,50 do Prop(A,{stuck=true}) end Run(3,3,0.05) Run(3,0.015,0.1)', lambda o, v, f: v == 50 and not o),
 ("travado: física, ferramenta e R negados; remover passa", 'A=Ply("A") Praetor.Settings.ac_action="freeze" for i=1,40 do Prop(A,{stuck=true}) end Run(5,0.2,0.8,function() return #OUT>0 end) local e=ENTS[1] local H=HOOKS local L="Praetor.ACLock" OUT={ tostring(H.CanPlayerUnfreeze[L](A,e)), tostring(H.PhysgunPickup[L](A,e)), tostring(H.CanTool[L](A,{Entity=e},"weld")), tostring((H.CanTool[L](A,{Entity=e},"remover"))) } e.ph:EnableMotion(true) TIMERS["Praetor.ACLock"]() OUT[5]=tostring(e.ph.on)', lambda o, v, f: o == ["false", "false", "false", "nil", "false"]),
]
bad = sum(not caso(*c) for c in C)
print("falhas:", bad); sys.exit(bad)
