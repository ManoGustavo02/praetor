# Testa o registro de permissões e a ponte ULib / SAM / CAMI fora do jogo. Uso: python permissoes.py
import io, os, re, sys
from lupa.luajit21 import LuaRuntime
sys.stdout.reconfigure(encoding="utf-8")
R = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))).replace("\\", "/") + "/praetor/lua/praetor/"
BASE = r'''
function isstring(v) return type(v) == "string" end function istable(v) return type(v) == "table" end function isbool(v) return type(v) == "boolean" end function isfunction(v) return type(v) == "function" end
function IsValid(o) return istable(o) and o.ok == true end
SERVER, CLIENT = true, false
HOOKS = {} hook = { Add = function(n, id, f) HOOKS[n] = HOOKS[n] or {} HOOKS[n][id] = f end, Run = function() end,
	Call = function(n, gm, ...) for _, f in pairs(HOOKS[n] or {}) do local r = f(...) if r ~= nil then return r end end if gm and gm[n] then return gm[n](gm, ...) end end }
file = { Exists = function() return false end } timer = { Simple = function() end, Create = function() end }
player = { GetHumans = function() return {} end, GetAll = function() return {} end, GetCount = function() return 0 end }
META = {} function FindMetaTable() return META end game = { SinglePlayer = function() return false end } ErrorNoHalt = print
Praetor = { Commands = {}, Aliases = {}, Settings = {} } P = Praetor
function P.Setting() end SYNC = 0 function P.QueuePermSync() SYNC = SYNC + 1 end
function P.AddCommand(d) d.perm = d.perm or d.id P.RegisterPerm(d.perm, d.cat or "addons", d.def) P.Commands[d.id] = d end
function Ply(rank) return setmetatable({ ok = true, GetUserGroup = function() return rank end, SteamID64 = function() return "7656" .. rank end, IsListenServerHost = function() return false end, IsPlayer = function() return true end }, { __index = META }) end
function N(sub) local n = 0 for k, p in pairs(P.Perms) do if (p.name or k):lower():find(sub, 1, true) then n = n + 1 end end return n end
'''
L = LuaRuntime(); L.execute(BASE)
for f in ("sh_cami.lua", "sh_ranks.lua", "sh_bridge.lua"):
    s = io.open(R + f, encoding="utf-8").read()
    if f == "sh_bridge.lua": s = s.replace("function(s)", "function(s)")
    e = L.eval("function(s,n) local f,e=loadstring(s,n) if not f then return e end f() end")(s, "@" + f); assert not e, e
# o pedaço de verdade do servidor que grava a permissão de um cargo
s = io.open(R + "sv_ranks.lua", encoding="utf-8").read(); L.execute("function P.SaveRanks() end " + s[s.index("function P.SetRankPerm"):s.index("-- ------------------------------------------------------------------ requests")])
L.execute("for n, r in pairs(P.DefaultRanks) do r.perms = {} P.Ranks[n] = r end USER, MOD, ADM, SUP = Ply('user'), Ply('moderator'), Ply('admin'), Ply('superadmin')")
bad = 0
def t(nome, corpo):
    global bad
    ok = L.eval("function() " + corpo + " end")(); bad += not ok; print("OK  " if ok else "ERRO", nome)
t("mesma permissão por ULib, SAM e CAMI aparece uma vez", "ULib.ucl.registerAccess('FSpectate', ULib.ACCESS_ADMIN, '', '') sam.permissions.add('FSpectate', 'x', 'admin') CAMI.RegisterPrivilege({ Name = 'FSpectate', MinAccess = 'admin' }) return N('fspectate') == 1")
t("mostra o nome com maiúsculas, na ordem que vier", "ULib.ucl.registerAccess('coisa_nova', 'admin') CAMI.RegisterPrivilege({ Name = 'Coisa_Nova', MinAccess = 'admin' }) return P.PermName('COISA_NOVA') == 'Coisa_Nova' and P.PermName('fspectate') == 'FSpectate'")
t("os três jeitos de perguntar respondem igual", "return ULib.ucl.query(ADM, 'FSpectate') and ADM:query('fspectate') and ADM:HasPermission('FSpectate') and CAMI.PlayerHasAccess(ADM, 'FSpectate') and not CAMI.PlayerHasAccess(MOD, 'FSpectate') and not MOD:query('FSPECTATE')")
t("bloquear vale para todos os jeitos", "P.SetRankPerm('admin', 'FSpectate', false) local a = ADM:query('FSpectate') or ADM:HasPermission('FSpectate') or CAMI.PlayerHasAccess(ADM, 'FSpectate') or SUP:HasPermission('fspectate') P.SetRankPerm('admin', 'fspectate', nil) return not a and P.Denied ~= nil and ADM:HasPermission('FSpectate')")
t("pergunta antes do registro não fixa superadmin", "ULib.ucl.query(USER, 'Loja Abrir') CAMI.RegisterPrivilege({ Name = 'Loja Abrir', MinAccess = 'user' }) return USER:HasPermission('loja abrir') and N('loja abrir') == 1")
t("só perguntada continua para superadmin", "return not ULib.ucl.query(ADM, 'ulx segredo') and ULib.ucl.query(SUP, 'ulx segredo')")
t("ULib sem grupo não libera para todo mundo", "ULib.ucl.registerAccess('perigo') return not USER:query('perigo') and SUP:query('perigo')")
t("permissão de outro addon chamada 'Menu' não ganha a nossa 'menu'", "CAMI.RegisterPrivilege({ Name = 'Menu', MinAccess = 'superadmin' }) return P.Has(USER, 'menu') and not CAMI.PlayerHasAccess(USER, 'Menu') and CAMI.PlayerHasAccess(SUP, 'Menu')")
t("salvo com as duas grafias: junta, e o bloqueio vence", "local c = P.CleanPermTable({ FSpectate = true, fspectate = false, Coisa_Nova = true, kick = true, Menu = true }) return c.fspectate == false and c.FSpectate == nil and c.coisa_nova == true and c.Coisa_Nova == nil and c.kick == true and c.Menu == true")
t("permissões de um jogador: junta, e o bloqueio vence", "local u = P.CleanUserPerms({ allow = { FSpectate = true, Coisa_Nova = true }, deny = { fspectate = true } }) return u.deny.fspectate and not u.allow.fspectate and u.allow.coisa_nova and P.CleanUserPerms({ allow = {}, deny = {} }) == nil")
t("comando do ULX e CAMI com o mesmo nome: um só", "ulx.command('Fun', 'ulx Foguete', function() end, '!foguete'):defaultAccess(ULib.ACCESS_ADMIN) CAMI.RegisterPrivilege({ Name = 'ulx Foguete', MinAccess = 'admin' }) return N('foguete') == 1 and P.Has(ADM, 'ulx foguete') and not P.Has(MOD, 'ulx foguete')")
t("registrar de novo não manda sincronizar", "local n = SYNC sam.permissions.add('FSpectate', 'x', 'admin') CAMI.RegisterPrivilege({ Name = 'FSpectate', MinAccess = 'admin' }) return SYNC == n")
t("sam.permissions.exists com qualquer grafia", "return sam.permissions.exists('FSpectate') and sam.permissions.exists('fspectate') and not sam.permissions.exists('nada')")
t("nenhuma permissão repetida só por maiúsculas (fora a do caso 'Menu')", "local seen, n = {}, 0 for k in pairs(P.Perms) do local l = k:lower() if seen[l] then n = n + 1 end seen[l] = true end return n == 1")
print("falhas:", bad); sys.exit(bad)
