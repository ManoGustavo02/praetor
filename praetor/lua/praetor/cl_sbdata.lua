-- Praetor: what the TAB remembers on this computer (data/praetor_tab.json): pinned
-- players, private notes, the voice volume of each player and whose chat is hidden;
-- plus the ping history, the country flags and the activity (who came in, left or took
-- the lead) that it shows.
local P = Praetor
local SB = P.Scoreboard or {}
P.Scoreboard = SB

local FILE = "praetor_tab.json"
local prefs
-- keys are "s" + SteamID64: JSON would turn a plain number into one that loses digits
local function load()
	if prefs then return prefs end
	local t = util.JSONToTable(file.Read(FILE, "DATA") or "")
	prefs = istable(t) and t or {}
	for _, k in ipairs({ "pins", "notes", "vol", "nochat" }) do prefs[k] = istable(prefs[k]) and prefs[k] or {} end
	return prefs
end
local function save()
	timer.Create("Praetor.TabPrefs", 1, 1, function() file.Write(FILE, util.TableToJSON(load())) end)
end
local function key(ply)
	if not IsValid(ply) or ply:IsBot() then return nil end
	local sid = ply:SteamID64()
	return sid and ("s" .. sid) or nil
end

function SB.Pinned(ply) local k = key(ply) return k ~= nil and load().pins[k] ~= nil end
function SB.TogglePin(ply)
	local k = key(ply)
	if not k then return end
	load().pins[k] = not prefs.pins[k] and 1 or nil
	save()
end

function SB.Note(ply) local k = key(ply) return k and load().notes[k] or "" end
function SB.SetNote(ply, text)
	local k = key(ply)
	if not k then return end
	text = P.Trim(P.Str(text, 200))
	load().notes[k] = text ~= "" and text or nil
	save()
end

function SB.ChatHidden(ply) local k = key(ply) return k ~= nil and load().nochat[k] ~= nil end
function SB.ToggleChat(ply)
	local k = key(ply)
	if not k then return end
	load().nochat[k] = not prefs.nochat[k] and 1 or nil
	save()
end
-- for the chat of the game and of other addons (Praetor's own chat asks by itself)
hook.Add("OnPlayerChat", "Praetor.HiddenChat", function(ply) if SB.ChatHidden(ply) then return true end end)

function SB.Volume(ply) local k = key(ply) return k and tonumber(load().vol[k]) or 1 end
local function applyVolume(ply)
	if not IsValid(ply) or ply == LocalPlayer() or not ply.SetVoiceVolumeScale then return end
	local v = SB.Volume(ply)
	if v < 1 then ply:SetVoiceVolumeScale(v) end
end
function SB.SetVolume(ply, v)
	local k = key(ply)
	if not k then return end
	v = math.Clamp(math.Round(v, 2), 0, 1)
	load().vol[k] = v < 0.995 and v or nil
	if ply.SetVoiceVolumeScale then ply:SetVoiceVolumeScale(v) end
	save()
end
hook.Add("InitPostEntity", "Praetor.TabVolume", function() for _, p in ipairs(player.GetAll()) do applyVolume(p) end end)
hook.Add("NetworkEntityCreated", "Praetor.TabVolume", function(ent)
	if IsValid(ent) and ent:IsPlayer() then timer.Simple(1, function() applyVolume(ent) end) end
end)

-- ------------------------------------------------------------------ country

local flagVar = CreateClientConVar("praetor_tab_flag", "1", true, false, "Show your country's flag to the others in the TAB")
local function sendCountry()
	local c = system.GetCountry and system.GetCountry() or ""
	P.Request("tab_country", { c = flagVar:GetBool() and c or "" })
end
hook.Add("InitPostEntity", "Praetor.TabFlag", function() timer.Simple(6, sendCountry) end)
cvars.AddChangeCallback("praetor_tab_flag", sendCountry, "Praetor.TabFlag")

local flags = {}
-- the flag (16 x 11) of a player, or nil; the game brings the pictures of all countries
function SB.Flag(ply)
	if P.Setting("scoreboard_flags") == false then return nil end
	local c = ply:GetNW2String("pr_cc", "")
	if c == "" then return nil end
	if flags[c] == nil then
		local path = "flags16/" .. c .. ".png"
		flags[c] = file.Exists("materials/" .. path, "GAME") and Material(path) or false
	end
	return flags[c] or nil, c:upper()
end

-- ------------------------------------------------------------------ ping history

local KEEP = 40
SB.Pings = {}
timer.Create("Praetor.TabPing", 2, 0, function()
	local now = {}
	for _, p in ipairs(player.GetAll()) do
		local id = p:UserID()
		local h = SB.Pings[id] or {}
		h[#h + 1] = p:Ping()
		if #h > KEEP then table.remove(h, 1) end
		now[id] = h
	end
	SB.Pings = now
end)

-- ------------------------------------------------------------------ activity

SB.Feed = {}
local function feed(kind, name)
	table.insert(SB.Feed, 1, { kind = kind, name = tostring(name or "?"), t = RealTime() })
	SB.Feed[7] = nil
end
gameevent.Listen("player_connect_client")
gameevent.Listen("player_disconnect")
hook.Add("player_connect_client", "Praetor.TabFeed", function(d) if d and d.bot ~= 1 then feed("join", d.name) end end)
hook.Add("player_disconnect", "Praetor.TabFeed", function(d) if d and d.bot ~= 1 then feed("leave", d.name) end end)

-- 1, 2 and 3 of the score (only when there is a score to speak of)
SB.Podium = {}
local leader
function SB.UpdatePodium()
	local list = {}
	for _, p in ipairs(player.GetAll()) do if p:Frags() > 0 then list[#list + 1] = p end end
	table.sort(list, function(a, b)
		if a:Frags() ~= b:Frags() then return a:Frags() > b:Frags() end
		return a:Deaths() < b:Deaths()
	end)
	SB.Podium = {}
	if player.GetCount() > 2 and not P.IsDarkRP() then
		for i = 1, math.min(3, #list) do SB.Podium[list[i]] = i end
		if IsValid(leader) and list[1] and list[1] ~= leader then feed("lead", list[1]:Nick()) end
		leader = list[1]
	end
end
timer.Create("Praetor.TabPodium", 3, 0, SB.UpdatePodium)

-- links of the server for the bottom of the TAB: one per line, "Name | https://..."
function SB.Links()
	local out = {}
	for line in (tostring(P.Setting("scoreboard_links") or "") .. "\n"):gmatch("([^\n]*)\n") do
		local name, url = line:match("^%s*(.-)%s*|%s*(https?://%S+)%s*$")
		if not url then url = line:match("^%s*(https?://%S+)%s*$") name = url and url:match("^https?://w?w?w?%.?([^/]+)") end
		if url and #out < 4 then out[#out + 1] = { P.Str(name ~= "" and name or "Link", 24), url } end
	end
	return out
end

-- ------------------------------------------------------------------ own FPS
-- The average of this game, for the "FPS of the players" in the TAB and on Discord. Not
-- measured while the window is behind others (the game slows itself down there).
local fpsN, fpsT, fpsSent = 0, 0, 0
hook.Add("Think", "Praetor.OwnFPS", function()
	if not system.HasFocus() or gui.IsGameUIVisible() then return end
	local dt = RealFrameTime()
	if dt <= 0 or dt > 1 then return end
	fpsN, fpsT = fpsN + 1, fpsT + dt
	if RealTime() - fpsSent < 20 or fpsT < 5 then return end
	if P.Synced then P.Request("my_fps", { v = math.floor(fpsN / fpsT + 0.5) }) end
	fpsN, fpsT, fpsSent = 0, 0, RealTime()
end)
