# Monta as mensagens do Discord fora do jogo, confere os limites e desenha uma prévia em HTML.
# Uso: python discord.py <saida.html>
import io, os, sys, json, glob, html, re
from lupa.luajit21 import LuaRuntime
sys.stdout.reconfigure(encoding="utf-8")
R = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))).replace("\\", "/") + "/praetor/lua/praetor/"
L = LuaRuntime(unpack_returned_tuples=True)
def tolua(v):
    if isinstance(v, dict): return L.table_from({k: tolua(x) for k, x in v.items()})
    if isinstance(v, list): return L.table_from([tolua(x) for x in v])
    return v
def topy(v):
    if type(v).__name__ == "_LuaTable":
        k = list(v.keys())
        if k and all(isinstance(x, int) for x in k): return [topy(v[i]) for i in sorted(k)]
        return {x: topy(v[x]) for x in k}
    return v
G = L.globals()
G.tojson = lambda v: json.dumps(topy(v), ensure_ascii=False)
G.fromjson = lambda s, *a: tolua(json.loads(s))
L.execute(r'''
local M = math
NOW = 100
function isstring(v) return type(v) == "string" end function istable(v) return type(v) == "table" end function isbool(v) return type(v) == "boolean" end
function isnumber(v) return type(v) == "number" end function isfunction(v) return type(v) == "function" end
function IsValid(o) return istable(o) and o.ok == true end
function M.Clamp(v, a, b) return M.max(a, M.min(b, v)) end function M.Round(v) return M.floor(v + 0.5) end
function CurTime() return NOW end SysTime = CurTime
function Color() return {} end MsgC = function(...) local t = {...} for i = 1, #t do t[i] = istable(t[i]) and "" or tostring(t[i]) end io.write("MSGC ", table.concat(t), "\n") end
function isentity() return false end
CLIENT, SERVER = false, true
TIMERS, HOOKS, SIMPLE = {}, {}, {}
timer = { Create = function(id, _, _, f) TIMERS[id] = f end, Simple = function(_, f) SIMPLE[#SIMPLE + 1] = f end, Remove = function() end }
hook = { Add = function(n, id, f) HOOKS[n] = HOOKS[n] or {} HOOKS[n][id] = f end, Run = function(n, ...) for _, f in pairs(HOOKS[n] or {}) do f(...) end end }
util = { TableToJSON = function(t) return tojson(t) end, JSONToTable = function(s) local ok, r = pcall(fromjson, s) return ok and r or nil end, IsBinaryModuleInstalled = function() return false end,
	SteamIDFrom64 = function(s) local n = tonumber(s:sub(-9)) return "STEAM_0:" .. (n % 2) .. ":" .. M.floor(n / 2) end }
engine = { TickCount = function() return TICK end, ActiveGamemode = function() return "darkrp" end, TickInterval = function() return 1 / 66 end } TICK = 1
game = { GetMap = function() return "rp_downtown_v4c_v2" end, MaxPlayers = function() return 64 end, GetIPAddress = function() return "45.10.20.30:27015" end }
function GetHostName() return "[BR] Cidade Nova | DarkRP" end
http = { Fetch = function(url, ok) ok('<avatarFull><![CDATA[https://avatars.fastly.steamstatic.com/fef49e7fa7e1997310d705b2a6158ff8dc1cdfeb_full.jpg]]></avatarFull>') end }
table.Copy = function(t) local o = {} for k, v in pairs(t) do o[k] = istable(v) and table.Copy(v) or v end return o end
table.HasValue = function(t, x) for _, v in pairs(t) do if v == x then return true end end return false end
REQ = {}
function HTTP(r) REQ[#REQ + 1] = r if ANSWER then ANSWER(r) else r.success(204, "") end return true end
player = { GetHumans = function() return PLAYERS or {} end, GetAll = function() return PLAYERS or {} end }
SetGlobal2Int, SetGlobal2Float = function() end, function() end
GAMEMODE = { Name = "DarkRP" }
Praetor = { Lang = { en = {}, pt = {} }, Defaults = {}, Version = "1.9.0", Ranks = { admin = { name = "admin", display = "Administrador" }, vip = { name = "vip", display = "VIP" } } }
local P = Praetor
P.Settings = { webhook_lang = "pt", webhook_url = "https://discord.com/api/webhooks/111/main", webhook_url_chat = "https://discord.com/api/webhooks/222/chat", webhook_name = "Praetor", automod_action = "mute", pp_enabled = true, afk_time = 600, webhook_status_list = true, webhook_status_ip = true, dc_token = "Bot MTIzNDU2.x.y", dc_chat_in = true, dc_chat_images = true }
for _, c in ipairs({ "punish", "automod", "report", "rank", "security", "settings", "cmd", "conn", "kill", "rp", "money", "chat", "cheat" }) do P.Settings["webhook_" .. c] = true end
function P.Setting(k) return P.Settings[k] end
function P.Str(s, n) s = tostring(s or "") if #s <= n then return s end s = s:sub(1, n) while #s > 0 and s:byte(-1) >= 128 and s:byte(-1) < 192 do s = s:sub(1, -2) end if #s > 0 and s:byte(-1) >= 192 then s = s:sub(1, -2) end return s end
function P.Trim(s) return (tostring(s):gsub("^%s+", ""):gsub("%s+$", "")) end
function P.Receive() end function P.Send(_, op, d) SENT = SENT or {} SENT[#SENT + 1] = d end function P.Notify() end function P.Log() end
function P.SyncSettings() end function P.SaveSettings() end
function P.IsStaff(p) return p.staff end function P.RankOf() return P.Ranks.admin end
P.DB = { Get = function() return { d = tonumber(os.date("%Y%m%d")), peak = 41, n = 112, seen = {} } end, Set = function() end }
P.OpenReportCount = function() return 2 end
P.PrivateSettings = { webhook_url = true }
''')
def run(f):
    s = io.open(R + f, encoding="utf-8").read(); s = re.sub(r"\bcontinue\b", "goto cont", s)
    fn = L.eval("function(s,n) local f,e=loadstring(s,n) if not f then error(e) end f() end"); fn(s, "@" + f)
for f in ["sh_lang.lua"] + sorted(os.path.basename(x) for x in glob.glob(R + "sh_lang_*.lua")) + ["sh_discord.lua", "sv_dcembed.lua", "sv_webhook.lua", "sv_livechat.lua", "sv_status.lua"]: run(f)
A = dict(n="Mano Gustavo", s="76561198000000011"); T = dict(n="xXx_DarkRP_Killer_2013_xXx", s="76561198000000022"); C = dict(n="ana *_*", s="76561198000000033")
EV = [("punish", "l_ban", dict(A=A, T=T, V="1d", V2="Matou três jogadores no spawn sem motivo e xingou todo mundo no chat de voz", M=1440)),
 ("punish", "l_warn", dict(A=A, T=C, V="Spam no chat", V2=2)), ("punish", "l_jail", dict(A=A, T=T, V="10m", V2="RDM", M=10)), ("punish", "l_unban", dict(A=A, T=T)), ("punish", "l_mute", dict(A=A, T=C)),
 ("automod", "l_automod", dict(A=T, V="palavra", V2="uma mensagem feia com *asteriscos* e `crase`")), ("automod", "l_automod_img", dict(A=T, V="nsfw", V2="https://media.tenor.com/abc/nsfw.gif")),
 ("report", "l_report", dict(A=C, T=T, V="Prop kill: ficou jogando prop em todo mundo na praça")), ("report", "l_report_close", dict(A=A, V=12, V2="Punido: ban de 1 dia")),
 ("rank", "l_setrank", dict(A=A, T=C, V="vip", V2="4w 2d", S="menu", O="user")), ("security", "l_ac_owner_rm", dict(A=T, V=214, S="380 ms")),
 ("settings", "l_settings", dict(A=A, V="pp_enabled, afk_time, webhook_url")), ("settings", "l_rs_set", dict(A=A, V="weapon_rpg", V2="só staff"))]
for cat, key, args in EV:
    L.execute("TICK=TICK+1"); G.HOOKS["Praetor.Logged"]["Praetor.Webhook"](cat, key, tolua(args))
for key, args in [("l_cmd", dict(A=A, T=[T], V="bring", V2="killer")), ("l_cmd", dict(A=C, V="menu")), ("l_cmd", dict(A=A, T=[T, C], V="slap", V2="* 10", S="silent"))]: G.HOOKS["Praetor.Logged"]["Praetor.Webhook"]("cmd", key, tolua(args))
for key, args in [("l_join", dict(A=A)), ("l_leave", dict(A=T, V="Disconnect by user."))]: G.HOOKS["Praetor.Logged"]["Praetor.Webhook"]("conn", key, tolua(args))
for key, args in [("l_kill_hs", dict(A=A, T=T, V="AK-47", V2=32)), ("l_suicide", dict(A=C))]: G.HOOKS["Praetor.Logged"]["Praetor.Webhook"]("kill", key, tolua(args))
L.execute('''for i = 1, 12 do NOW = NOW + 7 TIMERS["Praetor.WebhookLists"]() TIMERS["Praetor.Webhook"]() end''')
# alerta de cheat
cheat = io.open(R + "sv_cheats.lua", encoding="utf-8").read()
L.execute('''
function P_ply(n, sid, staff, t, ping, fps) return { ok = true, n = n, sid = sid, staff = staff, PraetorFPS = fps, PraetorFPSAt = NOW, Nick = function() return n end, SteamID64 = function() return sid end, Ping = function() return ping end, TimeConnected = function() return t * 60 end, GetUserGroup = function() return "admin" end, GetActiveWeapon = function() return nil end, IsBot = function() return false end } end
PLAYERS = {} local N = { "Mano Gustavo", "Fulano da Silva Sauro Pereira Neto", "ana", "xXx_DarkRP_Killer_2013_xXx", "Carlos", "Илья Муромец", "Duda", "Bia", "João", "Pedro", "Lucas", "Nina", "Rafa" }
for i, n in ipairs(N) do PLAYERS[i] = P_ply(n, "765611980000000" .. (10 + i), i <= 2, i * 17, 20 + i * 6, 60 + i * 5) end
''')
st = L.eval('function() local ok, e = pcall(Praetor.StatusEmbed) return ok, ok and tojson(e) or e end')()
if not st[0]: print('STATUS', st[1]); sys.exit(1)
res = [json.loads(r.body) for r in L.globals().REQ.values()] + [dict(username='Praetor', embeds=[json.loads(st[1])])]
# chat ao vivo
L.execute("REQ = {}")
for who, t in [(A, "salve galera"), (A, "olha isso https://media.tenor.com/abc/gato-dancando.gif"), (C, "//alguém vende *AWP*?"), (T, "/pm ana segredo"), (dict(n="Discord Clyde fan", s="76561198000000044"), "oi")]:
    G.HOOKS["Praetor.Logged"]["Praetor.LiveChat"]("chat", "l_chat", tolua(dict(A=who, V=t)))
L.execute('for i = 1, 12 do NOW = NOW + 1 TIMERS["Praetor.LiveChat"]() end')
live = [json.loads(r.body) for r in L.globals().REQ.values()]
# Discord -> jogo
L.execute("REQ = {} SENT = {} STEP = 0")
msgs = [dict(id="905", content="", author=dict(id="1", username="bia", global_name="Bia", avatar="a_12ab"), embeds=[], attachments=[dict(url="https://cdn.discordapp.com/attachments/1/2/gato.gif?ex=1", content_type="image/gif")]),
 dict(id="904", content="https://tenor.com/view/dance-123", author=dict(id="2", username="leo"), attachments=[], embeds=[dict(type="gifv", url="https://tenor.com/view/dance-123", thumbnail=dict(url="https://media.tenor.com/Ab_CdAAAAe/dance-cat.png"))]),
 dict(id="903", content="oi <@5> **tudo** <:kek:99>\nbeleza?", author=dict(id="3", username="rui", avatar="ff00"), mentions=[dict(id="5", username="gus", global_name="Gus")], attachments=[], embeds=[]),
 dict(id="902", content="eco", webhook_id="222", author=dict(id="222", username="Mano"), attachments=[], embeds=[])]
G.py_get = lambda u: json.dumps(dict(channel_id="777", id="222") if "/webhooks/" in u else ([dict(id="900", content="velha", author=dict(id="9", username="x"), attachments=[], embeds=[])] if "limit=1" in u and "after" not in u else (msgs if "after=900" in u else [])))
L.execute('ANSWER = function(r) r.success(200, py_get(r.url)) end for i = 1, 6 do NOW = NOW + 3 TIMERS["Praetor.DiscordRead"]() end')
print("pedidos:", [r.method + " " + r.url.replace("https://discord.com", "") + (" auth" if r.headers and r.headers.Authorization else "") for r in L.globals().REQ.values()])
print("no jogo:"); [print("   ", topy(x)) for x in L.globals().SENT.values()]
bad = 0
for m in res + live:
    for e in m.get("embeds") or []:
        n = len(e.get("title", "")) + len(e.get("description", "")) + sum(len(f["name"]) + len(f["value"]) for f in e.get("fields", []))
        if n > 6000 or len(e.get("fields", [])) > 25 or any(not f["value"] or len(f["value"]) > 1024 or not f["name"] for f in e.get("fields", [])): bad += 1; print("LIMITE", e)
    if m.get("username") and (len(m["username"]) > 80 or re.search("discord|clyde", m["username"], re.I)): bad += 1; print("NOME", m["username"])
print("mensagens:", len(res), "+", len(live), "problemas:", bad)
for m in live: print("   ", m["username"], "|", m["content"], "|", (m.get("avatar_url") or "")[:40])
# ---- prévia
def md(s):
    s = html.escape(s)
    s = re.sub(r"```\n?(.*?)\n?```", r'<pre>\1</pre>', s, flags=re.S); s = re.sub(r"(?<!\\)`([^`]+)`", r'<code>\1</code>', s)
    s = re.sub(r"\[((?:\\.|[^\]\\])+)\]\((https?://[^)]+)\)", r'<a>\1</a>', s); s = re.sub(r"\*\*(.+?)\*\*", r"<b>\1</b>", s); s = re.sub(r"(?<!\\)\*([^*]+?)(?<!\\)\*", r"<i>\1</i>", s)
    s = re.sub(r"&lt;t:\d+:R&gt;", '<code>em 1 dia</code>', s); s = re.sub(r"&lt;t:\d+:T&gt;", '<code>12:31:04</code>', s); s = re.sub(r"(?m)^&gt; (.*)$", r'<q>\1</q>', s)
    return re.sub(r"\\([\\*_~`|>\[\]#])", r"\1", s).replace("\n", "<br>")
H = ['<meta charset=utf-8><style>body{background:#313338;color:#dbdee1;font:14px "Segoe UI","Segoe UI Emoji";margin:14px;columns:3;column-gap:16px}.m{break-inside:avoid;margin-bottom:14px}.u{font-weight:600;color:#fff;margin-bottom:4px;display:flex;gap:8px;align-items:center}.u img,.u i{width:26px;height:26px;border-radius:50%;background:#8e62ff;display:inline-block}.e{background:#2b2d31;border-left:4px solid;border-radius:4px;padding:10px 14px;margin-bottom:5px;position:relative}.t{font-weight:700;color:#fff;margin-bottom:6px}.f{display:grid;grid-template-columns:repeat(3,1fr);gap:8px;margin-top:8px}.f>div.w{grid-column:1/4}.f b.n{color:#fff;display:block;font-size:13px}code{background:#1e1f22;padding:0 4px;border-radius:3px;font-size:12px}pre{background:#1e1f22;padding:6px;margin:0}q{border-left:4px solid #4e5058;padding-left:8px;quotes:none;display:block}a{color:#00a8fc}.th{position:absolute;right:12px;top:10px;width:56px;height:56px;border-radius:4px;background:linear-gradient(135deg,#5b7fa8,#2c3e57)}.foot{font-size:11px;margin-top:8px;color:#b5bac1}</style>']
def emb(e):
    o = f'<div class=e style="border-color:#{e.get("color",0):06x}">' + ('<div class=th></div>' if e.get("thumbnail") else "")
    o += f'<div class=t style="padding-right:{60 if e.get("thumbnail") else 0}px">{md(e.get("title",""))}</div>' + (f'<div>{md(e["description"])}</div>' if e.get("description") else "")
    if e.get("fields"): o += f'<div class=f style="padding-right:{60 if e.get("thumbnail") else 0}px">' + "".join(f'<div class={"w" if not f["inline"] else "i"}><b class=n>{md(f["name"])}</b>{md(f["value"])}</div>' for f in e["fields"]) + "</div>"
    return o + f'<div class=foot>{html.escape((e.get("footer") or {}).get("text",""))} • hoje às 12:31</div></div>'
for m in res + live:
    H.append(f'<div class=m><div class=u><i></i>{html.escape(m.get("username") or "Praetor")}</div>' + md(m.get("content") or "") + "".join(emb(e) for e in m.get("embeds") or []) + "</div>")
io.open(sys.argv[1], "w", encoding="utf-8").write("".join(H)); sys.exit(bad)
