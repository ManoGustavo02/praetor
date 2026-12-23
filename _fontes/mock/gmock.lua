-- O lado Lua do mini GMod (ver gmock.py): tipos, bibliotecas e um Derma simplificado.
CLIENT, SERVER, NOW = true, false, 1000
local M, ST, TB = math, string, table
local function nop() end
local function lib(name, t)
	_G[name] = setmetatable(t or rawget(_G, name) or {}, { __index = function() return nop end })
	return _G[name]
end
local function stub() return setmetatable({}, { __index = function() return nop end }) end

for _, n in ipairs({ "string", "number", "table", "function" }) do _G["is" .. n] = function(v) return type(v) == n end end
function isbool(v) return type(v) == "boolean" end
function isentity(v) return istable(v) and v.IsEnt == true end
IsEntity = isentity
function ispanel(v) return istable(v) and v.IsPnl == true end
function IsValid(v)
	if type(v) ~= "table" then return false end
	local f = v.IsValid
	return f and f(v) or false
end
function IsColor(v) return istable(v) and v.r ~= nil end
function ErrorNoHalt(...) print("ERRO", ...) end
ErrorNoHaltWithStack = ErrorNoHalt
MsgC, Msg, MsgN, include, AddCSLuaFile, SetClipboardText, CompileString, SafeRemoveEntity, CloseDermaMenus = nop, nop, nop, nop, nop, nop, nop, nop, nop

-- ------------------------------------------------------------------ tipos
local CM = {}
CM.__index = CM
CM.__eq = function(a, b) return a.r == b.r and a.g == b.g and a.b == b.b and a.a == b.a end
function Color(r, g, b, a)
	return setmetatable({ r = M.min(255, tonumber(r) or 0), g = M.min(255, tonumber(g) or 0), b = M.min(255, tonumber(b) or 0), a = M.min(255, a or 255) }, CM)
end
function CM:Unpack() return self.r, self.g, self.b, self.a end
function ColorAlpha(c, a) return Color(c.r, c.g, c.b, a) end
color_white, color_black, color_transparent = Color(255, 255, 255), Color(0, 0, 0), Color(0, 0, 0, 0)
function HSVToColor(h, s, v)
	h = h % 360
	local c = v * s
	local x, m = c * (1 - M.abs((h / 60) % 2 - 1)), v - c
	local t = ({ { c, x, 0 }, { x, c, 0 }, { 0, c, x }, { 0, x, c }, { x, 0, c }, { c, 0, x } })[M.floor(h / 60) + 1]
	return Color((t[1] + m) * 255, (t[2] + m) * 255, (t[3] + m) * 255)
end
function ColorToHSV() return 0, 0.5, 0.5 end

local VM = {}
VM.__index = VM
function Vector(x, y, z) return setmetatable({ x = x or 0, y = y or 0, z = z or 0 }, VM) end
function isvector(v) return getmetatable(v) == VM end
VM.__add = function(a, b) return Vector(a.x + b.x, a.y + b.y, a.z + b.z) end
VM.__sub = function(a, b) return Vector(a.x - b.x, a.y - b.y, a.z - b.z) end
VM.__mul = function(a, b) if isnumber(a) then a, b = b, a end return Vector(a.x * b, a.y * b, a.z * b) end
VM.__div = function(a, b) return a * (1 / b) end
VM.__unm = function(a) return a * -1 end
function VM:Length() return M.sqrt(self.x ^ 2 + self.y ^ 2 + self.z ^ 2) end
function VM:LengthSqr() return self:Length() ^ 2 end
function VM:DistToSqr(o) return (self - o):LengthSqr() end
function VM:Distance(o) return (self - o):Length() end
function VM:Angle() return Angle() end
function VM:ToScreen() return { x = 900, y = 500, visible = true } end
function VM:GetNormalized() return self end
VM.Normalize = nop
local AM = {}
AM.__index = AM
function Angle(p, y, r) return setmetatable({ p = p or 0, y = y or 0, r = r or 0 }, AM) end
function AM:Forward() return Vector(1, 0, 0) end
AM.Right, AM.Up, AM.RotateAroundAxis = AM.Forward, AM.Forward, nop
vector_origin, angle_zero = Vector(), Angle()
function Lerp(t, a, b) return a + (b - a) * t end
LerpVector = Lerp

function M.Clamp(v, a, b) return M.max(a, M.min(b, v)) end
function M.Round(v, d) local k = 10 ^ (d or 0) return M.floor(v * k + 0.5) / k end
function M.Rand(a, b) return a + M.random() * (b - a) end
function M.Approach(c, t, i) i = M.abs(i) if c < t then return M.min(c + i, t) end return M.max(c - i, t) end
function M.Remap(v, a, b, c, d) return c + (d - c) * (v - a) / (b - a) end
function M.NormalizeAngle(a) return a end

function ST.Explode(sep, s)
	local o, i = {}, 1
	while true do
		local a, b = s:find(sep, i, true)
		if not a or sep == "" then o[#o + 1] = s:sub(i) return o end
		o[#o + 1] = s:sub(i, a - 1)
		i = b + 1
	end
end
function ST.Split(s, sep) return ST.Explode(sep, s) end
function ST.Trim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
function ST.StartWith(s, b) return s:sub(1, #b) == b end
ST.StartsWith = ST.StartWith
function ST.EndsWith(s, e) return e == "" or s:sub(-#e) == e end
function ST.Comma(n)
	local s, k = tostring(M.floor(tonumber(n) or 0)), 1
	while k > 0 do s, k = s:gsub("^(-?%d+)(%d%d%d)", "%1,%2") end
	return s
end
function ST.Replace(s, a, b) return TB.concat(ST.Explode(a, s), b) end
function ST.GetFileFromFilename(s) return s:match("([^/\\]+)$") or s end
function ST.Left(s, n) return s:sub(1, n) end
ST.NiceSize = tostring

function TB.Copy(t)
	local o = {}
	for k, v in pairs(t or {}) do o[k] = istable(v) and not IsValid(v) and TB.Copy(v) or v end
	return setmetatable(o, getmetatable(t))
end
function TB.HasValue(t, v) for _, x in pairs(t) do if x == v then return true end end return false end
function TB.Count(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end
function TB.GetKeys(t) local o = {} for k in pairs(t) do o[#o + 1] = k end return o end
function TB.IsEmpty(t) return next(t) == nil end
function TB.Empty(t) for k in pairs(t) do t[k] = nil end end
function TB.Merge(a, b) for k, v in pairs(b) do a[k] = v end return a end
function TB.Add(a, b) for _, v in pairs(b) do a[#a + 1] = v end return a end
function TB.RemoveByValue(t, v) for i, x in ipairs(t) do if x == v then TB.remove(t, i) return i end end end
function TB.KeyFromValue(t, v) for k, x in pairs(t) do if x == v then return k end end end
function TB.Random(t) return t[1], 1 end
function TB.Reverse(t) local o = {} for i = #t, 1, -1 do o[#o + 1] = t[i] end return o end
local function byKeys(t, cmp)
	local k, i = TB.GetKeys(t), 0
	TB.sort(k, cmp)
	return function() i = i + 1 if k[i] ~= nil then return k[i], t[k[i]] end end
end
function SortedPairs(t) return byKeys(t, function(a, b) return tostring(a) < tostring(b) end) end
function SortedPairsByMemberValue(t, m) return byKeys(t, function(a, b) return t[a][m] < t[b][m] end) end

utf8 = { charpattern = "[%z\1-\127\194-\244][\128-\191]*" }
function utf8.codes(s)
	local i = 1
	return function()
		if i > #s then return nil end
		local p, c = i, s:byte(i)
		local n = c < 128 and 1 or c < 224 and 2 or c < 240 and 3 or 4
		local v = n == 1 and c or c % (2 ^ (7 - n))
		for k = 1, n - 1 do v = v * 64 + (s:byte(i + k) or 128) % 64 end
		i = i + n
		return p, v
	end
end
function utf8.char(...)
	local o, f = "", M.floor
	for _, c in ipairs({ ... }) do
		if c < 128 then o = o .. ST.char(c)
		elseif c < 2048 then o = o .. ST.char(192 + f(c / 64), 128 + c % 64)
		elseif c < 65536 then o = o .. ST.char(224 + f(c / 4096), 128 + f(c / 64) % 64, 128 + c % 64)
		else o = o .. ST.char(240 + f(c / 262144), 128 + f(c / 4096) % 64, 128 + f(c / 64) % 64, 128 + c % 64) end
	end
	return o
end
function utf8.len(s) local n = 0 for _ in utf8.codes(s) do n = n + 1 end return n end
function utf8.offset(s, n) local i = 1 for c in s:gmatch(utf8.charpattern) do if n == 1 then return i end n = n - 1 i = i + #c end return i end
function utf8.force(s) return s end
bit = require("bit")

-- ------------------------------------------------------------------ constantes
FILL, LEFT, RIGHT, TOP, BOTTOM, NODOCK = 1, 2, 3, 4, 5, 0
TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP, TEXT_ALIGN_BOTTOM = 0, 1, 2, 3, 4
MOUSE_LEFT, MOUSE_RIGHT, MOUSE_MIDDLE = 107, 108, 109
TEAM_UNASSIGNED, TEAM_SPECTATOR = 1001, 1002
local PRE = { "KEY_", "STENCIL", "MAT", "RT_", "IMAGE", "BOX_", "NOTIFY", "MASK", "MOVETYPE", "FCVAR", "GMOD_", "CONTENTS", "RENDER", "IN_", "OBS", "COLL", "HUD", "BLEND" }
setmetatable(_G, { __index = function(_, k)
	if type(k) ~= "string" or not k:match("^[A-Z][A-Z0-9]*_[A-Z0-9_]+$") then return nil end
	for _, p in ipairs(PRE) do if k:sub(1, #p) == p then return #k end end
end })

-- ------------------------------------------------------------------ bibliotecas
function CurTime() return NOW end
RealTime, SysTime, UnPredictedCurTime = CurTime, CurTime, CurTime
function FrameTime() return 0.5 end
RealFrameTime = FrameTime
function ScrW() return SCRW end
function ScrH() return SCRH end
HOOKS = {}
hook = { GetTable = function() return HOOKS end }
function hook.Add(n, id, f) HOOKS[n] = HOOKS[n] or {} HOOKS[n][id] = f end
function hook.Remove(n, id) if HOOKS[n] then HOOKS[n][id] = nil end end
function hook.Call(n, gm, ...) for _, f in pairs(HOOKS[n] or {}) do local r = f(...) if r ~= nil then return r end end end
function hook.Run(n, ...) return hook.Call(n, nil, ...) end
TIMERS = {}
lib("timer", { Simple = function(_, f) TIMERS[#TIMERS + 1] = f end, Exists = function() return false end })
function RunTimers() for _ = 1, 4 do local t = TIMERS TIMERS = {} for _, f in ipairs(t) do f() end end end

CVARS = {}
local CV = {}
CV.__index = CV
function CV:GetString() return tostring(self.v) end
function CV:GetFloat() return tonumber(self.v) or 0 end
function CV:GetInt() return M.floor(tonumber(self.v) or 0) end
function CV:GetBool() return (tonumber(self.v) or 0) ~= 0 end
function CV:SetString(v) self.v = v end
CV.SetInt, CV.SetFloat = CV.SetString, CV.SetString
function CV:SetBool(v) self.v = v and 1 or 0 end
function CreateClientConVar(n, d) CVARS[n] = CVARS[n] or setmetatable({ v = d, n = n }, CV) return CVARS[n] end
CreateConVar = CreateClientConVar
function GetConVar(n) return CVARS[n] end
function GetConVarString(n) return CVARS[n] and CVARS[n]:GetString() or "" end
function GetConVarNumber(n) return CVARS[n] and CVARS[n]:GetFloat() or 0 end
function RunConsoleCommand(n, v) if CVARS[n] then CVARS[n].v = v end end

local function no() return false end
local function m1() return -1, -1 end
local function empty() return {}, {} end
for _, n in ipairs({ "cvars", "concommand", "net", "cam", "sound", "http", "steamworks", "notification", "gameevent", "cleanup", "undo", "resource", "derma", "killicon", "draw", "surface", "properties", "presets" }) do lib(n, {}) end
lib("baseclass", {})
lib("cookie", { GetString = function(_, d) return d end, GetNumber = function(_, d) return d end })
lib("render", { GetLightColor = function() return Vector(.5, .5, .5) end })
lib("input", { IsKeyDown = no, IsMouseDown = no, IsShiftDown = no, IsControlDown = no, GetCursorPos = m1, GetKeyName = function() return "F6" end })
lib("gui", { MouseX = m1, MouseY = m1, MousePos = m1, IsGameUIVisible = no, IsConsoleVisible = no })
lib("system", { IsWindows = function() return true end, IsOSX = no, IsLinux = no, HasFocus = function() return true end, GetCountry = function() return "BR" end })
lib("engine", { ActiveGamemode = function() return GM_NAME or "sandbox" end, GetAddons = empty, TickInterval = function() return 1 / 66 end })
lib("game", { GetMap = function() return MAP or "gm_construct" end, MaxPlayers = function() return 32 end, SinglePlayer = no, GetWorld = function() return NULL end })
lib("chat", { GetChatBoxPos = function() return 30, 600 end, GetChatBoxSize = function() return 520, 260 end })
lib("file", { Exists = function(p) return PYEXISTS(p) end, Read = function(p) return FILES and FILES[p] end, Find = empty, Size = function() return 0 end })
lib("language", { GetPhrase = function(s) return s end })
lib("spawnmenu", { GetPropTable = empty })
lib("list", { Get = empty, GetForEdit = empty })
lib("weapons", { GetList = empty })
lib("scripted_ents", { GetList = empty })
lib("ents", { GetAll = empty, FindByClass = empty, Iterator = function() return ipairs({}) end })
lib("permissions", { IsGranted = no })
lib("util", { CRC = PYCRC, SteamIDFrom64 = function(s) return "STEAM_0:1:" .. tostring(s):sub(-8) end, SteamIDTo64 = function() return "76561198000000001" end,
	TableToJSON = function() return "{}" end, Compress = function(s) return s end, Decompress = function(s) return s end, IsValidModel = function() return true end,
	TraceLine = function() return { Hit = false, HitPos = Vector(), Fraction = 1, Entity = NULL } end, TraceHull = function() return { Hit = false, Fraction = 1 } end, IsBinaryModuleInstalled = no })
GLOBALS = {}
function GetGlobal2Float(n, d) if GLOBALS[n] ~= nil then return GLOBALS[n] end return d or 0 end
GetGlobalFloat, GetGlobalInt, GetGlobal2Int, GetGlobal2Var = GetGlobal2Float, GetGlobal2Float, GetGlobal2Float, GetGlobal2Float
function GetGlobalString(n, d) return GLOBALS[n] or d or "" end
GetGlobal2String = GetGlobalString
function GetGlobalBool(n, d) if GLOBALS[n] ~= nil then return GLOBALS[n] end return d or false end
GetGlobal2Bool = GetGlobalBool
function GetHostName() return SERVER_NAME or "Servidor de Teste do Praetor" end
function GetViewEntity() return LocalPlayer() end
function EyePos() return Vector(0, 0, 64) end
function EyeAngles() return Angle() end
function EyeVector() return Vector(1, 0, 0) end
function DisableClipping(v) PY:noclip(v) return false end
DynamicLight, ClientsideModel = nop, nop
function GetRenderTargetEx(n) return { GetName = function() return n end } end
GetRenderTarget = GetRenderTargetEx
EffectData, Mesh = stub, stub
-- matriz: só deslocamento e escala (o simulador desenha o deslocamento e a escala 1)
local MX = {} MX.__index = MX
function Matrix() return setmetatable({ tx = 0, ty = 0, a = 1 }, MX) end
function MX:Translate(v) self.tx = self.tx + self.a * (v.x or v[1] or 0) self.ty = self.ty + self.a * (v.y or v[2] or 0) end
function MX:Scale(v) self.a = self.a * (v.x or v[1] or 1) end
function MX:Rotate() end
function MX:SetTranslation(v) self.tx, self.ty = v.x or 0, v.y or 0 end
function MX:SetAngles() end
cam.PushModelMatrix = function(m) PY:push(m.tx, m.ty) end
cam.PopModelMatrix = function() PY:pop() end
function Entity() return NULL end
Player = Entity
function AccessorFunc(t, v, n) t["Get" .. n] = function(s) return s[v] end t["Set" .. n] = function(s, x) s[v] = x end end

local MM = {}
MM.__index = MM
function MM:IsError() return not self.ok end
function MM:GetName() return self.p end
function MM:Width() return 64 end
MM.Height = MM.Width
MM.GetTexture, MM.SetTexture, MM.SetFloat, MM.SetInt, MM.SetVector, MM.Recompute = nop, nop, nop, nop, nop, nop
function Material(p) p = tostring(p):gsub("^%.%./", "") return setmetatable({ p = p, ok = PY:mat(p) }, MM) end
function CreateMaterial() return setmetatable({ p = "#none", ok = true }, MM) end

-- ------------------------------------------------------------------ desenho
local dc, tcol, tx, ty, curmat = color_white, color_white, 0, 0, { p = "#white" }
function surface.CreateFont(n, d) PY:mkfont(n, d.font or "Segoe UI", M.floor(d.size or 13), d.weight or 500) end
surface.CreateFont("DermaDefault", { size = 14 })
surface.CreateFont("DermaDefaultBold", { size = 14 })
surface.CreateFont("DermaLarge", { size = 32 })
function surface.SetFont(f) PY:setfont(f or "DermaDefault") end
function surface.GetTextSize(t) return PY:size(tostring(t)) end
function surface.SetDrawColor(r, g, b, a) dc = istable(r) and r or Color(r, g, b, a) end
function surface.GetDrawColor() return dc end
function surface.SetTextColor(r, g, b, a) tcol = istable(r) and r or Color(r, g, b, a) end
function surface.SetTextPos(x, y) tx, ty = x, y end
function surface.DrawText(t)
	PY:text(tostring(t), tx, ty, tcol.r, tcol.g, tcol.b, tcol.a or 255)
	tx = tx + (PY:size(tostring(t)))
end
function surface.DrawRect(x, y, w, h) PY:rect(x, y, w, h, dc.r, dc.g, dc.b, dc.a or 255) end
function surface.DrawOutlinedRect(x, y, w, h, t)
	t = t or 1
	surface.DrawRect(x, y, w, t) surface.DrawRect(x, y + h - t, w, t)
	surface.DrawRect(x, y + t, t, h - t * 2) surface.DrawRect(x + w - t, y + t, t, h - t * 2)
end
function surface.DrawLine(a, b, c, d)
	local n = M.max(M.abs(c - a), M.abs(d - b), 1)
	for i = 0, n do surface.DrawRect(a + (c - a) * i / n, b + (d - b) * i / n, 1, 1) end
end
function surface.DrawPoly(p)
	local o = {}
	for i, v in ipairs(p) do o[i] = { v.x, v.y, v.u or 0, v.v or 0 } end
	if curmat and curmat.p ~= "#white" and p[1] and p[1].u then PY:polytex(curmat.p, o, dc.r, dc.g, dc.b, dc.a or 255) return end
	if #o > 2 then PY:poly(o, dc.r, dc.g, dc.b, dc.a or 255) end
end
function surface.SetMaterial(m) curmat = m end
-- recorte (stencil): só os modos que o Praetor usa
do
	local on, cmp, pass = false, nil, nil
	local function go()
		PY:stencil(not on and "" or cmp == STENCIL_EQUAL and "eq" or cmp == STENCIL_NOTEQUAL and "ne" or (cmp == STENCIL_ALWAYS and pass == STENCIL_REPLACE) and "w" or "")
	end
	render.ClearStencil = function() PY:stencil("clear") end
	render.SetStencilEnable = function(v) on = v go() end
	render.SetStencilCompareFunction = function(v) cmp = v go() end
	render.SetStencilPassOperation = function(v) pass = v go() end
end
function draw.NoTexture() curmat = { p = "#white" } end
local function tex(x, y, w, h, a) PY:texrect(curmat.p, x, y, w, h, dc.r, dc.g, dc.b, dc.a or 255, a or 0) end
function surface.DrawTexturedRect(x, y, w, h) tex(x, y, w, h) end
-- cantos do UI.Box: um quarto do círculo; o resto ignora o uv
function surface.DrawTexturedRectUV(x, y, w, h, u1, v1, u2, v2)
	if curmat.p:find("ui/circle", 1, true) then
		local c = v1 == 0 and (u1 == 0 and "1000" or "0100") or (u1 == 0 and "0010" or "0001")
		PY:quarter(w, x, y, c, dc.r, dc.g, dc.b, dc.a or 255)
		return
	end
	tex(x, y, w, h)
end
function surface.DrawTexturedRectRotated(x, y, w, h, a) tex(x - w / 2, y - h / 2, w, h, a) end
function draw.RoundedBox(r, x, y, w, h, c) PY:rbox(r, x, y, w, h, c.r, c.g, c.b, c.a or 255, "1111") end
function draw.RoundedBoxEx(r, x, y, w, h, c, a, b, d, e)
	PY:rbox(r, x, y, w, h, c.r, c.g, c.b, c.a or 255, (a and "1" or "0") .. (b and "1" or "0") .. (d and "1" or "0") .. (e and "1" or "0"))
end
function draw.SimpleText(t, f, x, y, c, ax, ay)
	surface.SetFont(f)
	local w, h = surface.GetTextSize(t)
	x, y, c = x or 0, y or 0, c or color_white
	if ax == 1 then x = x - w / 2 elseif ax == 2 then x = x - w end
	if ay == 1 then y = y - h / 2 elseif ay == 4 then y = y - h end
	PY:text(tostring(t), M.ceil(x), M.ceil(y), c.r, c.g, c.b, c.a or 255)
	return w, h
end
draw.DrawText, draw.SimpleTextOutlined = draw.SimpleText, draw.SimpleText

-- ------------------------------------------------------------------ jogadores
NULL = setmetatable({ IsValid = no, IsEnt = true }, { __index = function() return nop end })
local PL, PN = {}, {}
PL.__index = PL
local metas = { Player = PL, Entity = {}, Panel = PN, Weapon = {}, Vector = VM, Angle = AM, Color = CM }
setmetatable(PL, { __index = metas.Entity })
function FindMetaTable(n) return metas[n] or {} end
PL.IsEnt = true
local function ret(v) return function() return v end end
for k, v in pairs({ IsValid = true, IsPlayer = true, IsWorld = false, IsNPC = false, IsAdmin = false, IsSuperAdmin = false, GetMaxHealth = 100, GetMaxArmor = 100,
	GetModel = "models/player/kleiner.mdl", GetSkin = 0, GetNumBodyGroups = 0, VoiceVolume = 0.3, GetVoiceVolumeScale = 1, InVehicle = false, GetMoveType = 2, IsTyping = false,
	TimeConnected = 100, PacketLoss = 0, KeyDown = false, GetClass = "player", GetObserverMode = 0, IsDormant = false, GetNoDraw = false, IsOnFire = false, ShouldDrawLocalPlayer = false, Crouching = false, GetBodygroup = 0 }) do PL[k] = ret(v) end
for _, k in ipairs({ "SetVoiceVolumeScale", "SetMuted", "ShowProfile", "ConCommand", "LookupBone" }) do PL[k] = nop end
function PL:IsBot() return self.bot or false end
function PL:Nick() return self.nick end
PL.Name, PL.GetName = PL.Nick, PL.Nick
function PL:SteamID64() return self.sid end
PL.UniqueID = PL.SteamID64
function PL:SteamID() return "STEAM_0:1:" .. self.sid:sub(-8) end
function PL:UserID() return self.id end
PL.EntIndex = PL.UserID
function PL:GetUserGroup() return self.rank or "user" end
function PL:Team() return self.team or 1001 end
function PL:Frags() return self.k or 0 end
function PL:Deaths() return self.d or 0 end
function PL:Ping() return self.ping or 20 end
function PL:Alive() return self.alive ~= false end
function PL:Health() return self.hp or 100 end
function PL:Armor() return self.ar or 0 end
function PL:IsMuted() return self.muted or false end
function PL:IsSpeaking() return self.speaking or false end
function PL:GetFriendStatus() return self.friend or "none" end
PL.GetBodyGroups, PL.GetWeapons = empty, empty
function PL:GetPos() return Vector() end
PL.EyePos, PL.WorldSpaceCenter, PL.GetVelocity, PL.GetPlayerColor, PL.GetAimVector, PL.OBBMaxs = PL.GetPos, PL.GetPos, PL.GetPos, PL.GetPos, PL.GetPos, PL.GetPos
function PL:EyeAngles() return Angle() end
PL.GetAngles = PL.EyeAngles
function PL:GetColor() return color_white end
function PL:GetActiveWeapon() return NULL end
function PL:GetEyeTrace() return { Entity = NULL, HitPos = Vector(), Hit = false } end
local DEF = { Bool = false, Int = 0, Float = 0, String = "" }
for _, n in ipairs({ "Bool", "Int", "Float", "String", "Vector", "Entity", "Var" }) do
	for _, p in ipairs({ "GetNW2", "GetNW" }) do
		PL[p .. n] = function(s, k, d)
			local v = s.nw[k]
			if v ~= nil then return v end
			if d ~= nil then return d end
			return n == "Entity" and NULL or DEF[n]
		end
	end
end
PLAYERS = {}
function NewPlayer(t)
	t.id = #PLAYERS + 1
	t.sid = t.sid or ("7656119800000" .. (1000 + t.id))
	t.nw = t.nw or {}
	PLAYERS[t.id] = setmetatable(t, PL)
	return t
end
function LocalPlayer() return PLAYERS[1] or NULL end
local function pick(f) return function(a) local o = {} for _, v in ipairs(PLAYERS) do if not f or f(v, a) then o[#o + 1] = v end end return o end end
lib("player", { GetAll = pick(), GetHumans = pick(function(v) return not v.bot end), GetBots = pick(function(v) return v.bot end), GetCount = function() return #PLAYERS end,
	Iterator = function() return ipairs(PLAYERS) end, GetBySteamID = no, GetBySteamID64 = function(s) for _, p in ipairs(PLAYERS) do if p.sid == s then return p end end return false end })
TEAMS = { [1001] = { "Sem time", Color(255, 255, 100) }, [1002] = { "Espectadores", Color(150, 150, 150) } }
local inTeam = pick(function(v, t) return v:Team() == t end)
lib("team", { GetName = function(i) return TEAMS[i] and TEAMS[i][1] or "" end, GetColor = function(i) return TEAMS[i] and TEAMS[i][2] or Color(255, 255, 100) end,
	GetAllTeams = empty, GetPlayers = inTeam, NumPlayers = function(i) return #inTeam(i) end })

-- ------------------------------------------------------------------ painéis
PN.__index = PN
PN.IsPnl = true
local CTRL, CLS = { Panel = PN }, {}
WORLD = nil
lib("vgui", { CursorVisible = function() return true end, GetKeyboardFocus = nop, GetHoveredPanel = nop })
function vgui.Register(name, t, base)
	t.BaseClass, t.ClassName = CTRL[base or "Panel"] or CTRL.DPanel, name
	t.__index = t
	CTRL[name] = setmetatable(t, { __index = t.BaseClass })
	return t
end
function derma.DefineControl(n, _, t, b) return vgui.Register(n, t, b) end
function vgui.GetControlTable(n) return CTRL[n] end
function vgui.GetWorldPanel() return WORLD end
function baseclass.Get(n) return CTRL[n] end
local function init(p, c)
	local b = rawget(c, "BaseClass")
	if b then init(p, b) end
	local i = rawget(c, "Init")
	if i then i(p) end
end
function vgui.Create(name, parent)
	local c = CTRL[name]
	if not c then print("SEM CONTROLE " .. tostring(name)) c = CTRL.DPanel end
	local inf = debug.getinfo(2, "Sl")
	if inf and tostring(inf.source):find("cl_widgets") then inf = debug.getinfo(3, "Sl") or inf end
	local p = { x = 0, y = 0, w = 64, h = 24, kids = {}, vis = true, alpha = 255, dock = 0, m = { 0, 0, 0, 0 }, pd = { 0, 0, 0, 0 }, cls = name }
	p.where = inf and (tostring(inf.source):match("([%w_]+)%.lua") or "?") .. ":" .. inf.currentline or "?"
	CLS[c] = CLS[c] or { __index = function(_, k) if k ~= "Paint" then return c[k] end end }
	setmetatable(p, CLS[c])
	p.Paint = c.Paint
	parent = parent or WORLD
	if parent then p:SetParent(parent) end
	init(p, c)
	return p
end
local function unlink(p)
	if not p.par then return end
	for i, k in ipairs(p.par.kids) do if k == p then TB.remove(p.par.kids, i) return end end
end
function PN:IsValid() return not self.dead end
function PN:SetParent(o)
	unlink(self)
	if o and o.canvas and o.canvas ~= self and self ~= o.vbar then o = o.canvas end
	self.par = o
	if o then
		o.kids[#o.kids + 1] = self
		if o.OnChildAdded then o:OnChildAdded(self) end
	end
end
function PN:GetParent() return self.par end
function PN:GetChildren() local o = {} for i, v in ipairs(self.kids) do o[i] = v end return o end
function PN:GetChild(i) return self.kids[i + 1] end
function PN:ChildCount() return #self.kids end
function PN:Remove()
	if self.dead then return end
	if self.OnRemove then self:OnRemove() end
	for _, k in ipairs(self:GetChildren()) do k:Remove() end
	unlink(self)
	self.dead = true
end
function PN:Clear() for _, k in ipairs(self:GetChildren()) do k:Remove() end end
local function px(v) return M.max(0, M.floor(v)) end
function PN:SetPos(x, y) self.x, self.y = M.floor(x), M.floor(y) end
function PN:GetPos() return self.x, self.y end
function PN:SetX(v) self.x = v end
function PN:SetY(v) self.y = v end
function PN:GetX() return self.x end
function PN:GetY() return self.y end
function PN:SetSize(w, h) self.w, self.h = px(w), px(h) end
function PN:GetSize() return self.w, self.h end
function PN:SetWide(w) self.w = px(w) end
function PN:SetTall(h) self.h = px(h) end
function PN:GetWide() return self.w end
function PN:GetTall() return self.h end
function PN:GetBounds() return self.x, self.y, self.w, self.h end
function PN:Dock(d) self.dock = d end
function PN:DockMargin(...) self.m = { ... } end
function PN:DockPadding(...) self.pd = { ... } end
function PN:SetVisible(v) self.vis = v and true or false end
function PN:IsVisible() return self.vis end
function PN:Show() self.vis = true end
function PN:Hide() self.vis = false end
function PN:SetAlpha(a) self.alpha = a end
function PN:GetAlpha() return self.alpha end
function PN:AlphaTo(a, _, _, cb) self.alpha = a if cb then TIMERS[#TIMERS + 1] = function() cb({}, self) end end end
function PN:MoveTo(x, y) self:SetPos(x, y) end
function PN:SizeTo(w, h) if w >= 0 then self.w = w end if h >= 0 then self.h = h end end
function PN:SetZPos(z) self.z = z end
function PN:GetZPos() return self.z or 0 end
function PN:Center() self:SetPos((self.par.w - self.w) / 2, (self.par.h - self.h) / 2) end
function PN:AlignRight(o) self.x = self.par.w - self.w - (o or 0) end
function PN:LocalToScreen(x, y) local p = self x, y = x or 0, y or 0 while p do x, y = x + p.x, y + p.y p = p.par end return x, y end
function PN:ScreenToLocal(x, y) local a, b = self:LocalToScreen(0, 0) return x - a, y - b end
PN.CursorPos, PN.LocalCursorPos = m1, m1
function PN:IsHovered() return self.hover or false end
PN.IsChildHovered = PN.IsHovered
function PN:IsEnabled() return self.en ~= false end
function PN:SetEnabled(v) self.en = v end
function PN:HasFocus() return false end
PN.IsDown, PN.IsKeyboardInputEnabled = no, no
function PN:InvalidateLayout(now) if now then LayoutOne(self) end end
PN.InvalidateParent, PN.InvalidateChildren, PN.MoveToFront, PN.MoveToBack = nop, nop, nop, nop
function PN:GetClassName() return self.cls end
PN.GetName = PN.GetClassName
function PN:SizeToChildren(w, h)
	local mw, mh = 0, 0
	for _, k in ipairs(self.kids) do if k.vis then mw = M.max(mw, k.x + k.w + k.m[3]) mh = M.max(mh, k.y + k.h + k.m[4]) end end
	if w then self.w = mw + self.pd[3] end
	if h then self.h = mh + self.pd[4] end
end
function PN:ChildrenSize() local mw, mh = 0, 0 for _, k in ipairs(self.kids) do mw = M.max(mw, k.x + k.w) mh = M.max(mh, k.y + k.h) end return mw, mh end
function PN:Add(n) if istable(n) then n:SetParent(self) return n end return vgui.Create(n, self) end
function PN:SetText(t) self.text = tostring(t or "") end
function PN:GetText() return self.text or "" end
PN.SetValue, PN.GetValue = PN.SetText, PN.GetText
function PN:SetFont(f) self.font = f end
function PN:GetFont() return self.font end
function PN:SetTextColor(c) self.tc = c end
PN.SetColor = PN.SetTextColor
function PN:SetContentAlignment(a) self.al = a end
function PN:SetTextInset(x) self.ins = x end
function PN:SetTooltip(t) self.tip = t end
function PN:GetToolTip() return self.tip end
function PN:SetWrap(v) self.wrap = v end
function PN:SetAutoStretchVertical(v) self.stretch = v end
function PN:GetContentSize() surface.SetFont(self.font) return surface.GetTextSize(self.text or "") end
PN.GetTextSize = PN.GetContentSize
function PN:SizeToContents() local w, h = self:GetContentSize() self.w, self.h = w + (self.ins or 0), h end
function PN:SizeToContentsX(a) self.w = self:GetContentSize() + (a or 0) end
function PN:SizeToContentsY(a) local _, h = self:GetContentSize() self.h = h + (a or 0) end
local QUIET = { MakePopup = 1, KillFocus = 1, RequestFocus = 1, MouseCapture = 1, ParentToHUD = 1, NoClipping = 1, SelectAllText = 1, PaintManual = 1, Stop = 1, RunJavascript = 1, AddFunction = 1, OpenURL = 1, RunAnimation = 1, DoClick = 1, OnMousePressed = 1, OnMouseReleased = 1, OnCursorEntered = 1, OnCursorExited = 1 }
setmetatable(PN, { __index = function(_, k) if type(k) == "string" and (k:match("^Set") or k:match("^Enable") or QUIET[k]) then return nop end end })

local function reg(n, b, t) return vgui.Register(n, t or {}, b) end
reg("DPanel", "Panel", { Paint = function(_, w, h) surface.SetDrawColor(255, 0, 255, 60) surface.DrawRect(0, 0, w, h) end })
reg("EditablePanel", "Panel")
local function wraplines(t, f, w)
	surface.SetFont(f)
	local o = {}
	for para in (t .. "\n"):gmatch("(.-)\n") do
		local cur = ""
		for word in para:gmatch("%S+") do
			local try = cur == "" and word or cur .. " " .. word
			if cur == "" or surface.GetTextSize(try) <= w then cur = try else o[#o + 1] = cur cur = word end
		end
		o[#o + 1] = cur
	end
	return o
end
reg("DLabel", "Panel", {
	Init = function(s) s.h = 20 end,
	Paint = function(s, w, h)
		local f, c, a = s.font, s.tc or color_white, s.al or 4
		surface.SetFont(f)
		local _, lh = surface.GetTextSize("A")
		if s.wrap then
			for i, l in ipairs(wraplines(s.text or "", f, w)) do draw.SimpleText(l, f, s.ins or 0, (i - 1) * lh, c) end
			return
		end
		local ax, ay = (a - 1) % 3, M.floor((a - 1) / 3)
		draw.SimpleText(s.text or "", f, ax == 0 and (s.ins or 0) or ax == 1 and w / 2 or w, ay == 1 and h / 2 or ay == 0 and h or 0, c, ax, ay == 1 and 1 or ay == 0 and 4 or 3)
	end,
})
reg("DButton", "DLabel", { isbtn = true, Init = function(s) s.text, s.al, s.h = "Label", 5, 22 end })
local function letter(s) return s:match(utf8.charpattern) or "?" end
reg("AvatarImage", "Panel", {
	Paint = function(s, w, h)
		local n = s.ply and s.ply:Nick() or "?"
		surface.SetDrawColor(HSVToColor(tonumber(util.CRC(n)) % 360, .45, .62))
		surface.DrawRect(0, 0, w, h)
		draw.SimpleText(letter(n), "Praetor.BodyB", w / 2, h / 2, color_white, 1, 1)
	end,
	SetPlayer = function(s, p) s.ply = p end,
	SetSteamID = function(s, id) s.ply = player.GetBySteamID64(id) or nil end,
})
reg("SpawnIcon", "Panel", { Paint = function(_, w, h) surface.SetDrawColor(90, 100, 120) surface.DrawRect(4, 4, w - 8, h - 8) end })
local fakeEnt = setmetatable({ IsValid = function() return true end, GetRenderBounds = function() return Vector(-16, -16, 0), Vector(16, 16, 72) end, LookupSequence = function() return 1 end, GetNumBodyGroups = function() return 0 end }, { __index = function() return nop end })
reg("DModelPanel", "Panel", {
	Init = function(s) s.Entity = fakeEnt end, GetEntity = function(s) return s.Entity end,
	Paint = function(_, w, h) draw.RoundedBox(20, w / 2 - h * .13, h * .1, h * .26, h * .8, Color(150, 160, 185, 110)) end,
})
reg("DTextEntry", "Panel", {
	Init = function(s) s.text, s.h = "", 24 end, GetPlaceholderText = function(s) return s.ph end, SetPlaceholderText = function(s, t) s.ph = t end,
	IsMultiline = function(s) return s.ml or false end, SetMultiline = function(s, v) s.ml = v end, GetCaretPos = function() return 0 end,
	DrawTextEntryText = function(s, c)
		if s.text == "" then return end
		draw.SimpleText(s.text:gsub("\n.*", ""), s.font, 6, s.ml and 4 or s.h / 2, c, 0, s.ml and 3 or 1)
	end,
})
reg("DVScrollBar", "Panel", {
	Init = function(s)
		s.w, s.sc = 15, 0
		for _, n in ipairs({ "btnUp", "btnDown", "btnGrip" }) do s[n] = vgui.Create("DButton", s) s[n].text = "" end
		s.btnUp.vis, s.btnDown.vis = false, false
	end,
	GetScroll = function(s) return s.sc end, SetScroll = function(s, v) s.sc = M.max(0, v) end, AnimateTo = function(s, v) s.sc = v end, AddScroll = nop, Paint = nop,
})
reg("DScrollPanel", "Panel", {
	Init = function(s)
		local cv, vb = vgui.Create("Panel", s), vgui.Create("DVScrollBar", s)
		s.canvas, s.pnlCanvas, s.vbar, s.VBar = cv, cv, vb, vb
	end,
	GetCanvas = function(s) return s.canvas end, GetVBar = function(s) return s.vbar end, Clear = function(s) s.canvas:Clear() end,
	AddItem = function(s, p) p:SetParent(s.canvas) end, ScrollToChild = nop, Paint = nop,
})
reg("DIconLayout", "Panel", {
	sx = 0, sy = 0, SetSpaceX = function(s, v) s.sx = v end, SetSpaceY = function(s, v) s.sy = v end, Layout = function(s) s:PerformLayout(s.w, s.h) end,
	PerformLayout = function(s)
		local x, y, rh = 0, 0, 0
		for _, k in ipairs(s.kids) do
			if k.vis then
				if x > 0 and x + k.w > s.w then x, y, rh = 0, y + rh + s.sy, 0 end
				k.x, k.y = x, y
				x, rh = x + k.w + s.sx, M.max(rh, k.h)
			end
		end
		s.h = y + rh
	end,
})
reg("DComboBox", "DButton", {
	Init = function(s) s.ch, s.text = {}, "" s.DropButton = vgui.Create("DPanel", s) s.DropButton.vis = false end,
	AddChoice = function(s, t, d, sel) local i = #s.ch + 1 s.ch[i] = { t, d } if sel then s:ChooseOptionID(i) end return i end,
	ChooseOptionID = function(s, i) if s.ch[i] then s.cur = i s.text = tostring(s.ch[i][1]) end end,
	GetSelected = function(s) local c = s.ch[s.cur or 0] if c then return c[1], c[2] end end,
	GetSelectedID = function(s) return s.cur end, GetOptionData = function(s, i) return s.ch[i] and s.ch[i][2] end,
	SetValue = function(s, v) s.text = tostring(v) end, Clear = function(s) s.ch, s.text = {}, "" end, IsMenuOpen = no,
})
reg("DNumSlider", "Panel", {
	Init = function(s)
		s.Label, s.TextArea, s.Slider, s.Scratch = vgui.Create("DLabel", s), vgui.Create("DTextEntry", s), vgui.Create("DPanel", s), vgui.Create("DPanel", s)
		s.Slider.Knob = vgui.Create("DButton", s.Slider)
		s.Scratch.vis, s.val = false, 0
	end,
	GetValue = function(s) return s.val end, SetValue = function(s, v) s.val = tonumber(v) or 0 s.TextArea.text = tostring(v) end,
})
reg("DColorMixer", "Panel", { GetColor = function(s) return s.c or color_white end, SetColor = function(s, c) s.c = c end })
reg("DBinder", "DButton", { GetValue = function(s) return s.v or 0 end, SetValue = function(s, v) s.v = v end })
reg("DHTML", "Panel")
reg("DFrame", "EditablePanel")
reg("DMenu", "DScrollPanel", { AddOption = function(s, t) local b = vgui.Create("DButton", s) b.text = t return b end, AddSpacer = function(s) return vgui.Create("DPanel", s) end, AddSubMenu = function(s) return vgui.Create("DMenu"), vgui.Create("DButton", s) end, Open = nop })
function DermaMenu() local m = vgui.Create("DMenu") m.vis = false return m end

local function ordered(p)
	local ks = {}
	for i, k in ipairs(p.kids) do ks[i] = { k, i } end
	TB.sort(ks, function(a, b)
		local x, y = a[1].z or 0, b[1].z or 0
		if x ~= y then return x < y end
		return a[2] < b[2]
	end)
	return ks
end
function LayoutOne(p)
	local w, h = p.w, p.h
	if p.canvas then
		local vb, need = p.vbar, p.canvas.h > h
		vb.vis = need
		vb.x, vb.y, vb.h = w - vb.w - vb.m[3], vb.m[2], h
		p.canvas.x, p.canvas.y, p.canvas.w = 0, -M.min(vb.sc, M.max(0, p.canvas.h - h)), need and w - vb.w or w
		local g = vb.btnGrip
		g.x, g.y, g.w, g.h = 0, 0, vb.w, M.max(20, h * h / M.max(1, p.canvas.h))
	else
		local l, t, r, b, fills = p.pd[1], p.pd[2], w - p.pd[3], h - p.pd[4], {}
		for _, e in ipairs(ordered(p)) do
			local k, d = e[1], e[1].dock
			if k.vis and d ~= 0 then
				local m = k.m
				if d == TOP then k.x, k.y, k.w = l + m[1], t + m[2], M.max(0, r - l - m[1] - m[3]) t = t + k.h + m[2] + m[4]
				elseif d == BOTTOM then k.x, k.w, k.y = l + m[1], M.max(0, r - l - m[1] - m[3]), b - k.h - m[4] b = b - k.h - m[2] - m[4]
				elseif d == LEFT then k.x, k.y, k.h = l + m[1], t + m[2], M.max(0, b - t - m[2] - m[4]) l = l + k.w + m[1] + m[3]
				elseif d == RIGHT then k.x, k.y, k.h = r - k.w - m[3], t + m[2], M.max(0, b - t - m[2] - m[4]) r = r - k.w - m[1] - m[3]
				else fills[#fills + 1] = k end
			end
		end
		for _, k in ipairs(fills) do
			local m = k.m
			k.x, k.y, k.w, k.h = l + m[1], t + m[2], M.max(0, r - l - m[1] - m[3]), M.max(0, b - t - m[2] - m[4])
		end
	end
	if p.stretch and p.wrap then
		surface.SetFont(p.font)
		local _, lh = surface.GetTextSize("A")
		p.h = #wraplines(p.text or "", p.font, M.max(20, p.w)) * lh
	end
	if p.PerformLayout then p:PerformLayout(p.w, p.h) end
end
local function layall(p)
	LayoutOne(p)
	for _, k in ipairs(p:GetChildren()) do if k.vis and not k.dead then layall(k) end end
	if p.canvas then
		local mh = 0
		for _, k in ipairs(p.canvas.kids) do if k.vis then mh = M.max(mh, k.y + k.h + k.m[4]) end end
		p.canvas.h = mh
	end
end
local function think(p)
	if p.Think then p:Think() end
	for _, k in ipairs(p:GetChildren()) do if k.vis and not k.dead then think(k) end end
end
local function paint(p, ox, oy, x1, y1, x2, y2, mul)
	if not p.vis or p.dead then return end
	ox, oy = ox + p.x, oy + p.y
	x1, y1, x2, y2 = M.max(x1, ox), M.max(y1, oy), M.min(x2, ox + p.w), M.min(y2, oy + p.h)
	if x2 <= x1 or y2 <= y1 then return end
	mul = mul * M.min(255, p.alpha) / 255
	local function st() PY:state(ox, oy, x1, y1, x2, y2, mul, p.cls .. "@" .. p.where, p.w, p.h) end
	st()
	local drawn
	if p.Paint then drawn = p:Paint(p.w, p.h) end
	-- o motor escreve o texto dos botões quando o Paint não devolve true
	if p.isbtn and drawn ~= true and p.Paint and p.Paint ~= CTRL.DLabel.Paint and (p.text or "") ~= "" then CTRL.DLabel.Paint(p, p.w, p.h) end
	for _, e in ipairs(ordered(p)) do paint(e[1], ox, oy, x1, y1, x2, y2, mul) end
	if p.PaintOver then st() p:PaintOver(p.w, p.h) end
end
WORLD = vgui.Create("Panel")
WORLD.w, WORLD.h = SCRW, SCRH

-- deixa timers, animações e layout chegarem ao fim
function Settle(n)
	for _ = 1, n or 6 do
		NOW = NOW + 0.5
		RunTimers()
		for _, ev in ipairs({ "DrawOverlay", "Think" }) do for _, f in pairs(TB.Copy(HOOKS[ev] or {})) do f() end end
		think(WORLD)
		for _ = 1, 3 do layall(WORLD) end
	end
end
-- grava a tela; hud = nome (ou parte) dos HUDPaint que devem aparecer
function Shot(name, hud)
	PY:new()
	PY:state(0, 0, 0, 0, SCRW, SCRH, 1, "HUD", SCRW, SCRH)
	for id, f in pairs(HOOKS.HUDPaint or {}) do
		if hud and tostring(id):find(hud) then
			for _ = 1, 4 do PY:new() f() end
		end
	end
	paint(WORLD, 0, 0, 0, 0, SCRW, SCRH, 1)
	PY:save(name)
end

-- ------------------------------------------------------------------ carrega o addon
GAMEMODE = { Name = "Sandbox" }
GM = GAMEMODE
function Load(path)
	local f, e = loadstring(PYREAD("lua/" .. path), "@" .. path)
	if not f then error(e) end
	local ok, er = xpcall(f, function(x) return tostring(x) .. "\n" .. debug.traceback("", 2) end)
	if not ok then print("FALHOU " .. path .. ": " .. er) end
end
local boot = PYREAD("lua/autorun/_praetor.lua")
Praetor = Praetor or {}
Praetor.Version = boot:match('Praetor.Version = "([%d%.]+)"')
for _, l in ipairs({ "shared", "client" }) do
	for f in boot:match("local " .. l .. " = (%b{})"):gmatch('"([%w_%.]+)"') do Load("praetor/" .. f) end
end
