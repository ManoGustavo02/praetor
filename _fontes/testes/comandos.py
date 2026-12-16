# Testa o motor dos comandos personalizados (sv_custom.lua) fora do jogo.
# Uso: python comandos.py
import io, os, re, sys
from lupa.luajit21 import LuaRuntime
sys.stdout.reconfigure(encoding="utf-8")
R = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))).replace("\\", "/") + "/praetor/lua/praetor/"
BASE = r'''
NOW = 100
function CurTime() return NOW end
function IsValid(o) return type(o) == "table" and o.ok == true end
function isstring(v) return type(v) == "string" end function istable(v) return type(v) == "table" end function isnumber(v) return type(v) == "number" end
function math.Clamp(v, a, b) return math.max(a, math.min(b, v)) end
function Color(r, g, b, a) return { r = r, g = g, b = b, a = a or 255 } end
function Vector(x, y, z) return { x = x or 0, y = y or 0, z = z or 0 } end
function MsgC(...) ERRS = (ERRS or "") .. table.concat({ select(2, ...) }, "") end
function table.Copy(t) local o = {} for k, v in pairs(t) do o[k] = type(v) == "table" and table.Copy(v) or v end return o end
HOOKS, LATER, TIMERS, OUT = {}, {}, {}, {}
hook = { Add = function(n, id, f) HOOKS[n] = HOOKS[n] or {} HOOKS[n][id] = f end, Run = function() end }
function Fire(n, ...) for _, f in pairs(HOOKS[n] or {}) do f(...) end end
timer = { Simple = function(t, f) LATER[#LATER + 1] = { NOW + t, f } end, Create = function(id, t, r, f) TIMERS[id] = f end, Remove = function(id) TIMERS[id] = nil end }
function Run(secs) local e = NOW + secs while NOW < e do NOW = NOW + 0.05 local l = LATER LATER = {} for _, x in ipairs(l) do if x[1] <= NOW then x[2]() else LATER[#LATER + 1] = x end end end end
game = { GetMap = function() return "gm_construct" end, GetWorld = function() return {} end, ConsoleCommand = function(l) OUT[#OUT + 1] = "console " .. l end }
os = os
PL = {}
player = { GetAll = function() return PL end, GetCount = function() return #PL end }
team = { GetName = function() return "Cidadão" end }
util = { IsValidModel = function() return true end, Effect = function(n) OUT[#OUT + 1] = "fx " .. n end, ScreenShake = function() end }
function EffectData() return setmetatable({}, { __index = function() return function() end end }) end
MOVETYPE_NOCLIP, MOVETYPE_WALK = 8, 2
SCREENFADE = { IN = 1 }
Praetor = { Ranks = { user = { immunity = 0 }, vip = { immunity = 10 }, admin = { immunity = 70 }, superadmin = { immunity = 100 } }, Commands = {}, Perms = {}, Col = { bronzeL = Color(1, 2, 3) }, DB = { Get = function(_, d) return d end, Set = function(k, v) SAVED = v end } }
local P = Praetor
function P.Str(s, n) return tostring(s or ""):sub(1, n) end
function P.Trim(s) return (tostring(s):gsub("^%s+", ""):gsub("%s+$", "")) end
function P.ColorTable(c) return { r = c.r, g = c.g, b = c.b } end
function P.ReadColor(c, d) return istable(c) and Color(c.r, c.g, c.b) or d end
function P.NameOf(p) return IsValid(p) and p:Nick() or "Console" end
function P.ChatTo(p, c, t) OUT[#OUT + 1] = "chat " .. (IsValid(p) and p:Nick() or "todos") .. ": " .. t end
function P.Send(p, op, d) OUT[#OUT + 1] = "send " .. op .. " " .. tostring(d.t or d.k or "") end
function P.Notify(p, k) OUT[#OUT + 1] = "notify " .. k end
function P.Echo() end function P.Log() end function P.SyncAll() end function P.LogPly(p) return p end
function P.IsStaff(p) return p.staff == true end function P.IsOwner(p) return p.owner == true end
function P.Authority(p) return p.auth or 0 end function P.IsDarkRP() return true end function P.OnDuty() return false end function P.IsAFK() return false end
function P.Inherits(r, base) return r == base or (base == "vip" and (r == "admin" or r == "superadmin")) end
function P.RankOf(p) return { display = p.rank } end
function P.Receive(op, o, f) P["rq_" .. op] = f end
function P.AddCommand(d) P.Commands[d.id] = d end function P.RemoveCommand(id) P.Commands[id] = nil end
function P.CanManageRank() return true end
function Ply(name, o)
	local p = { ok = true, name = name, hp = 100, maxhp = 100, armor = 0, alive = true, weapons = {}, money = 1000, rank = "Jogador", sid = "7656" .. name }
	for k, v in pairs(o or {}) do p[k] = v end
	setmetatable(p, { __index = function(t, k)
		local m = { Nick = function(s) return s.name end, Health = function(s) return s.hp end, GetMaxHealth = function(s) return s.maxhp end, SetHealth = function(s, v) s.hp = v end,
			SetMaxHealth = function(s, v) s.maxhp = v end, Armor = function(s) return s.armor end, SetArmor = function(s, v) s.armor = v end, Alive = function(s) return s.alive end,
			Give = function(s, c) s.weapons[c] = true end, HasWeapon = function(s, c) return s.weapons[c] == true end, Kill = function(s) s.alive = false end,
			SteamID64 = function(s) return s.sid end, SteamID = function(s) return "STEAM_0:1:" .. s.name end, Frags = function() return 3 end, Deaths = function() return 1 end, Ping = function() return 20 end,
			GetPos = function(s) return s.pos or Vector() end, IsBot = function() return false end, InVehicle = function() return false end, GetMoveType = function() return 2 end,
			getDarkRPVar = function(s, k) if k == "money" then return s.money end if k == "job" then return "Médico" end end, canAfford = function(s, v) return s.money >= v end,
			addMoney = function(s, v) s.money = s.money + v end, GetUserGroup = function(s) return s.group or "user" end, TakeDamage = function(s, v) s.hp = s.hp - v end,
			EmitSound = function() end, IsPlayer = function() return true end, SetVelocity = function() end }
		return m[k]
	end })
	PL[#PL + 1] = p
	return p
end
function Vector(x, y, z) local v = { x = x or 0, y = y or 0, z = z or 0 } v.DistToSqr = function(a, b) return (a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 end return v end
'''
def novo():
    L = LuaRuntime(unpack_returned_tuples=True); L.execute(BASE)
    L.execute(io.open(R + "sv_custom.lua", encoding="utf-8").read()); return L
ok = bad = 0
def caso(nome, lua):
    global ok, bad
    try: r = novo().execute("local P = Praetor\n" + lua)
    except Exception as e: r = str(e)[:400]
    if r is None: ok += 1; print("OK   ", nome)
    else: bad += 1; print("FALHA", nome, "->", r)
def has(s): return f'local f = false for _, o in ipairs(OUT) do if o:find({s!r}, 1, true) then f = true end end assert(f, "faltou: " .. {s!r} .. "\\n" .. table.concat(OUT, "\\n"))\n'
caso("limpa e guarda pilhas soltas e o gatilho", '''
local d = P.CleanCustom({ id = "Kit!", def = "vip", trigger = { k = "chat", word = "  AJUDA " }, actions = { { t = "heal", n = 999999 } }, layout = { x = 5, y = 6, loose = { { x = 1, y = 2, actions = { { t = "toast", text = "oi" }, { t = "nada" } } } } } }, false)
assert(d and d.id == "kit" and d.trigger.word == "ajuda" and d.actions[1].n == 100000)
assert(#d.layout.loose == 1 and #d.layout.loose[1].actions == 1 and d.layout.x == 5)
local d2, e2 = P.CleanCustom({ id = "xx", actions = { { t = "console", text = "x" } } }, false) assert(not d2 and e2 == "err_owner_only")
local d3, e3 = P.CleanCustom({ id = "xx", trigger = { k = "chat", word = "" }, actions = { { t = "heal" } } }, true) assert(e3 == "err_cu_word")''')
caso("marcadores, variáveis e comparação", '''
local A, B = Ply("ana"), Ply("bia", { hp = 40 })
local d = P.CleanCustom({ id = "dado", actions = {
  { t = "var_set", var = "n", text = "6" }, { t = "var_add", var = "n", text = "{hp}" },
  { t = "msg_all", text = "{caller} {target} {n} {money} {job} {players} {map}" },
  { t = "if", cond = { k = "compare", a = "{n}", op = "gt", b = "100" }, body = { { t = "msg_all", text = "grande" } }, els = { { t = "msg_all", text = "pequeno" } } } } }, true)
P.CustomDefs.dado = d
P.rq_custom_test(A, { d = d }) Run(1)
''' + has("chat todos: ana ana 106 1000 Médico 2 gm_construct") + has("grande"))
caso("se divide os alvos e senão recebe o resto", '''
local A, B = Ply("ana"), Ply("bia", { alive = false })
local d = P.CleanCustom({ id = "kit", args = { { type = "player" } }, actions = { { t = "if", cond = { k = "alive" }, body = { { t = "give", class = "weapon_ar2" } }, els = { { t = "msg_caller", text = "{target} morto" } } } } }, true)
local reg = P.rq_custom_save P.rq_custom_save(A, { d = d })
P.Commands.kit.run(A, { A, B }) Run(1)
assert(A.weapons.weapon_ar2 and not B.weapons.weapon_ar2)
''' + has("chat ana: bia morto"))
caso("com os jogadores: aleatório, staff, perto", '''
local A = Ply("ana", { pos = Vector(0, 0) }) local B = Ply("bia", { staff = true, pos = Vector(100, 0) }) local C2 = Ply("caio", { pos = Vector(5000, 0) })
local d = P.CleanCustom({ id = "tt", actions = { { t = "targets", who = "staff", body = { { t = "msg_target", text = "staff {target}" } } }, { t = "targets", who = "near", n = 300, body = { { t = "msg_target", text = "perto {target}" } } }, { t = "targets", who = "random", n = 2, body = { { t = "armor", n = 7 } } } } }, true)
P.rq_custom_test(A, { d = d }) Run(1)
assert(not ERRS, ERRS) local n = 0 for _, p in ipairs(PL) do if p.armor == 7 then n = n + 1 end end assert(n == 2, "aleatórios " .. n)
''' + has("chat bia: staff bia") + has("chat bia: perto bia") + 'for _, o in ipairs(OUT) do assert(not o:find("perto caio"), "longe entrou") end')
caso("chamar outro comando e não entrar em laço", '''
local A = Ply("ana")
P.CustomDefs.cura = P.CleanCustom({ id = "cura", actions = { { t = "heal", n = 5 }, { t = "call", cmd = "cura" } } }, true)
local d = P.CleanCustom({ id = "kit", actions = { { t = "call", cmd = "cura" } } }, true)
A.hp = 50 P.rq_custom_test(A, { d = d }) Run(1)
assert(A.hp == 70, "vida " .. A.hp) -- 4 chamadas no máximo''')
caso("esperar pausa e o teste devolve os blocos que rodaram", '''
local A = Ply("ana")
local d = P.CleanCustom({ id = "ww", actions = { { t = "msg_all", text = "a" }, { t = "wait", n = 2 }, { t = "msg_all", text = "b" }, { t = "if", cond = { k = "dead" }, body = { { t = "msg_all", text = "c" } } } } }, true)
P.rq_custom_test(A, { d = d }) Run(1)
for _, o in ipairs(OUT) do assert(not o:find("todos: b"), "não esperou") end
Run(2)
''' + has("todos: b") + has("send custom_trace"))
caso("espera por jogador, preço e só vivos", '''
local A = Ply("ana", { money = 150 })
local d = P.CleanCustom({ id = "loja", cooldown = 30, cost = 100, alive = true, actions = { { t = "armor", n = 50 } } }, true)
P.rq_custom_save(A, { d = d })
P.Commands.loja.run(A) Run(0.1) assert(A.armor == 50 and A.money == 50)
A.armor = 0 P.Commands.loja.run(A) assert(A.armor == 0) ''' + has("notify err_cu_cooldown") + '''
NOW = NOW + 31 P.Commands.loja.run(A) Run(0.1) assert(A.armor == 0, "sem dinheiro rodou") ''' + has("notify err_cu_cost") + '''
A.money = 999 A.alive = false NOW = NOW + 31 P.Commands.loja.run(A) assert(A.armor == 0) ''' + has("notify err_cu_alive"))
caso("gatilhos: entrar, palavra no chat, morrer e de tempo em tempo", '''
local A = Ply("ana")
P.rq_custom_save(A, { d = { id = "oi", def = "user", trigger = { k = "join" }, actions = { { t = "center", text = "bem-vindo {target}" } } } })
P.rq_custom_save(A, { d = { id = "aj", def = "user", trigger = { k = "chat", word = "ajuda" }, actions = { { t = "toast", text = "msg: {1}" } } } })
P.rq_custom_save(A, { d = { id = "mo", def = "user", trigger = { k = "death" }, actions = { { t = "msg_target", text = "morto por {1}" } } } })
P.rq_custom_save(A, { d = { id = "tm", def = "user", trigger = { k = "timer", n = 5 }, actions = { { t = "msg_all", text = "relógio" } } } })
P.rq_custom_save(A, { d = { id = "vip", def = "vip", trigger = { k = "spawn" }, actions = { { t = "msg_target", text = "vip nasceu" } } } })
assert(not P.Commands.oi and TIMERS["Praetor.CustomTimer.tm"])
Fire("PlayerInitialSpawn", A) Run(4)
Fire("PlayerSay", A, "alguém me AJUDA aqui")
local B = Ply("bia") Fire("PlayerDeath", A, nil, B)
TIMERS["Praetor.CustomTimer.tm"]()
Fire("PlayerSpawn", A) Run(0.2)
for _, o in ipairs(OUT) do assert(not o:find("vip nasceu"), "rodou para quem não é vip") end
''' + has("send custom_fx bem-vindo ana") + has("send custom_fx msg: alguém me AJUDA aqui") + has("chat ana: morto por bia") + has("chat todos: relógio"))
caso("desligar tira o comando e o relógio", '''
local A = Ply("ana")
P.rq_custom_save(A, { d = { id = "tm", trigger = { k = "timer", n = 5 }, actions = { { t = "heal" } } } })
P.rq_custom_save(A, { d = { id = "cm", actions = { { t = "heal" } } } })
P.rq_custom_toggle(A, { id = "tm", on = false }) P.rq_custom_toggle(A, { id = "cm", on = false })
assert(not TIMERS["Praetor.CustomTimer.tm"] and not P.Commands.cm)
P.rq_custom_toggle(A, { id = "cm", on = true }) assert(P.Commands.cm)''')
print(ok, "OK,", bad, "falhas"); sys.exit(1 if bad else 0)
