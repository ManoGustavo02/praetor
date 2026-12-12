-- Praetor: signs of cheating. It never punishes anyone: it tells the staff (and Discord)
-- what it saw, how sure it is and how many times, so a person can look and decide.
--  * aim      the view jumps onto a player with no mouse movement and the shot hits
--             (an aimbot writes the angles; a hand always moves the mouse)
--  * lock     the crosshair stays glued to the same point of someone who is moving: a hand
--             always trembles a little
--  * head     almost every hit from far away is on the head
--  * trigger  fires in the same instant a player crosses the crosshair, time after time
--  * wall     the crosshair follows someone moving behind a wall
--  * angles   view angles the game itself never makes (anti-aim, spinbot)
--  * hop      perfect jumps in a row, each with a single key press on the exact tick
--  * speed    sends more movement to the server than time has passed (speedhack)
--  * lua      client scripts that did not come from this server, protected console
--             variables changed, or screenshot functions replaced
-- What honest players do by accident once in a while never reaches an alert: every check
-- needs several signs close together, and one that fires on many players at once (an addon
-- of the server doing the same thing) turns itself off.
local P = Praetor

P.RegisterPerm("cheat_alerts", "server", "moderator")

local function on(k) return P.Setting("cheat_on") and P.Setting("cheat_" .. k) end

local S = {}
local function state(ply)
	local s = S[ply]
	if not s then s = { tries = {}, told = {} } S[ply] = s end
	return s
end
hook.Add("PlayerDisconnected", "Praetor.Cheats", function(ply) S[ply] = nil end)

-- ------------------------------------------------------------------ alerts

-- how sure: 3 = almost certain, 2 = likely, 1 = worth a look
local hits = {}    -- [kind] = { [sid] = true }: who set off each check
local muted = {}   -- checks that turned themselves off

local function alert(ply, kind, sure, info)
	if not IsValid(ply) or muted[kind] then return end
	local s = state(ply)
	local now = CurTime()
	s.count = s.count or {}
	s.count[kind] = (s.count[kind] or 0) + 1
	if (s.told[kind] or 0) > now then return end
	s.told[kind] = now + 180

	local sid = P.SIDOf(ply)
	hits[kind] = hits[kind] or {}
	hits[kind][sid] = true
	local many, online = table.Count(hits[kind]), #player.GetHumans()
	if many >= 4 and many >= online * 0.5 then
		muted[kind] = true
		MsgC(Color(230, 160, 60), "[Praetor] cheat check '", kind, "' turned off until the next map: it fired on half of the server, so it is something this server does.\n")
		return
	end

	local wep = ply:GetActiveWeapon()
	local times = s.count[kind]
	info = P.Str(info or "", 200)
	P.Security(ply, "cheat_" .. kind, info .. (times > 1 and " (x" .. times .. ")" or ""), true)
	local data = { k = kind, n = ply:Nick(), s = sid, sure = sure, i = info, c = times }
	local to = {}
	for _, p in ipairs(player.GetHumans()) do if p ~= ply and (P.IsOwner(p) or P.Has(p, "cheat_alerts")) then to[#to + 1] = p end end
	if #to > 0 then P.Send(to, "cheat_alert", data) end
	hook.Run("Praetor.CheatAlert", ply, kind, sure, info, times)

	if not P.Setting("webhook_cheat") or not P.WebhookURL or not P.WebhookURL("cheats") then return end
	local T = P.DC.T
	local e = {
		title = "🎯  " .. T("cheat_title"), color = P.DC.Colors[sure == 3 and "red" or sure == 2 and "orange" or "amber"],
		description = "**" .. T("sec_cheat_" .. kind) .. "**\n" .. T("cheat_d_" .. kind),
		fields = {
			{ name = T("wh_player"), value = P.DC.Person({ n = data.n, s = sid }), inline = true },
			{ name = T("cheat_sure"), value = (sure == 3 and "🔴" or sure == 2 and "🟠" or "🟡") .. " **" .. T("cheat_sure" .. sure) .. "**", inline = true },
			{ name = T("cheat_times"), value = "**" .. times .. "**", inline = true },
			{ name = T("cheat_where"), value = "`" .. ply:Ping() .. " ms` · `" .. (IsValid(wep) and wep:GetClass() or "-") .. "`", inline = true },
		},
	}
	local r = P.RankOf(ply)
	e.fields[#e.fields + 1] = { name = T("wh_rank"), value = P.DC.Esc(r and (r.display or r.name) or ply:GetUserGroup()), inline = true }
	if info ~= "" then e.fields[#e.fields + 1] = { name = T("wh_details"), value = "> " .. P.DC.Esc(info), inline = false } end
	e.fields[#e.fields + 1] = { name = T("cheat_next"), value = "`!spectate " .. P.SID32(sid) .. "`\n`!screengrab " .. P.SID32(sid) .. "`", inline = false }
	P.SteamPicture(sid, function(url)
		if url then e.thumbnail = { url = url } end
		P.WebhookPush(e, "cheats")
	end)
end
P.CheatAlert = alert

-- `need` signs of `kind` inside `secs` seconds
local function sign(ply, kind, need, secs, weight)
	local t = state(ply).tries
	local now = CurTime()
	local l = t[kind] or {}
	t[kind] = l
	while l[1] and l[1] < now - secs do table.remove(l, 1) end
	for _ = 1, weight or 1 do l[#l + 1] = now end
	if #l < need then return false end
	t[kind] = {}
	return true
end

-- ------------------------------------------------------------------ what the player's hands do

-- the server turned the player (teleport, command, another addon): not the player's doing
local PLAYER = FindMetaTable("Player")
P.OrigSetEyeAngles = P.OrigSetEyeAngles or PLAYER.SetEyeAngles
function PLAYER:SetEyeAngles(a)
	local s = S[self]
	if s then s.quiet = CurTime() + 0.6 + self:Ping() / 500 end
	return P.OrigSetEyeAngles(self, a)
end
local function quiet(ply) if S[ply] then S[ply].quiet = CurTime() + 2 end end
for _, h in ipairs({ "PlayerSpawn", "PlayerEnteredVehicle", "PlayerLeaveVehicle" }) do hook.Add(h, "Praetor.Cheats", quiet) end

local RATE = 1 / engine.TickInterval()
local band = bit.band
local KEYS_TURN = bit.bor(IN_LEFT, IN_RIGHT)

hook.Add("StartCommand", "Praetor.Cheats", function(ply, cmd)
	if not P.Setting("cheat_on") or ply:IsBot() or cmd:IsForced() then return end
	local s = state(ply)
	s.cmds = (s.cmds or 0) + 1
	local a, btn = cmd:GetViewAngles(), cmd:GetButtons()
	local now, tick = CurTime(), engine.TickCount()
	local busy = not ply:Alive() or ply:InVehicle() or ply:GetObserverMode() ~= OBS_MODE_NONE or (s.quiet or 0) > now
	if busy then
		s.y, s.p, s.perfect, s.setAt = a.y, a.p, 0, nil
		s.btn = btn
		return
	end

	-- the game keeps the view between 89 up and 89 down
	if math.abs(a.p) > 90.5 and on("angles") then
		if sign(ply, "angles", 12, 4) then alert(ply, "angles", 3, "pitch " .. math.Round(a.p)) end
	end

	if s.y and on("aim") then
		local dy, dp = math.AngleDifference(a.y, s.y), math.AngleDifference(a.p, s.p)
		local move = math.sqrt(dy * dy + dp * dp)
		local hand = cmd:GetMouseX() ~= 0 or cmd:GetMouseY() ~= 0 or band(btn, KEYS_TURN) ~= 0
		-- silent aim: out to the target and back to the exact same spot in 3 ticks at most. No
		-- hand does that, even with the mouse moving meanwhile
		if s.outAt and s.outHit and tick - s.outAt <= 3 and move > 8 and math.abs(math.AngleDifference(a.y, s.oy)) < 1.2 and math.abs(a.p - s.op) < 1.2 then
			s.outAt = nil
			if hand and sign(ply, "aim", 4, 240, 2) then alert(ply, "aim", 3, math.Round(move) .. "° and back in " .. math.Round(3000 / RATE) .. " ms") end
		elseif move > 8 then s.outAt, s.outHit, s.oy, s.op = tick, nil, s.y, s.p end
		if move > 9 and not hand then
			-- right back to where it was looking: the jump was only for the shot
			if s.setAt and s.hitAt and tick - s.setAt <= 6 and math.abs(math.AngleDifference(a.y, s.fy)) < 4 and math.abs(a.p - s.fp) < 4 then
				if sign(ply, "aim", 4, 240, 2) then alert(ply, "aim", 3, math.Round(move) .. "° and back, no mouse") end
				s.setAt, s.hitAt = nil, nil
			else s.setAt, s.setMove, s.fy, s.fp, s.hitAt = tick, move, s.y, s.p, nil end
		end
		-- always turning the same way, fast, with the mouse still
		if math.abs(dy) > 12 and not hand then s.spin = (s.spin or 0) + 1 elseif (s.spin or 0) > 0 then s.spin = s.spin - 1 end
		if (s.spin or 0) > RATE * 2 then s.spin = 0 alert(ply, "angles", 2, "spinning " .. math.Round(math.abs(dy) * RATE) .. "°/s") end
	end
	s.y, s.p = a.y, a.p

	-- glued to someone: the distance between the crosshair and the middle of their body stays
	-- the same, to a tenth of a degree, for half a second while they move across the view
	if on("aim") and IsValid(s.under) then
		local e = s.under
		local d = e:WorldSpaceCenter() - ply:EyePos()
		local len = d:Length()
		local to = d:Angle()
		if s.lockOn ~= e or len < 250 then s.lockOn, s.lockN, s.lockMove, s.ly = e, 0, 0, nil end
		if s.ly then
			local ey, ep = math.AngleDifference(a.y, to.y), math.AngleDifference(a.p, to.p)
			local steady = math.abs(math.AngleDifference(ey, s.ley)) < 0.06 and math.abs(ep - s.lep) < 0.06
			local went = math.abs(math.AngleDifference(to.y, s.ly)) + math.abs(math.AngleDifference(to.p, s.lp))
			if went > 0.05 then
				if steady then s.lockN, s.lockMove = s.lockN + 1, s.lockMove + went else s.lockN, s.lockMove = 0, 0 end
				if s.lockN >= RATE * 0.5 and s.lockMove > 8 then
					s.lockN, s.lockMove = 0, 0
					if sign(ply, "lock", 2, 300) then alert(ply, "lock", 3, "glued to " .. e:Nick()) end
				end
			end
		end
		s.ly, s.lp = to.y, to.p
		s.ley, s.lep = math.AngleDifference(a.y, to.y), math.AngleDifference(a.p, to.p)
	else s.lockOn, s.ly = nil, nil end

	-- jumps: the key goes down on the very first tick on the ground, every time, and never
	-- before (who uses the mouse wheel presses it many times per jump)
	if on("hop") then
		local edge = band(btn, IN_JUMP) ~= 0 and band(s.btn or 0, IN_JUMP) == 0
		if ply:OnGround() and ply:GetMoveType() == MOVETYPE_WALK then
			if edge then
				if (s.ground or 9) == 0 and (s.air or 9) == 0 then s.perfect = (s.perfect or 0) + 1 else s.perfect = 0 end
				if s.perfect >= 14 then s.perfect = 0 alert(ply, "hop", 2, "14 perfect jumps in a row") end
				s.air = 0
			end
			s.ground = (s.ground or 0) + 1
			if s.ground > 4 then s.perfect = 0 end
		else
			if edge then s.air = (s.air or 0) + 1 end
			s.ground = 0
		end
	end

	-- who is under the crosshair, and how long it took to fire
	if on("trigger") and tick % 2 == 0 then
		local e = ply:GetEyeTraceNoCursor().Entity
		if IsValid(e) and e:IsPlayer() then if s.under ~= e then s.under, s.underAt = e, tick end
		else s.under, s.clear = nil, tick end
	end
	if on("trigger") and band(btn, IN_ATTACK) ~= 0 and band(s.btn or 0, IN_ATTACK) == 0 and IsValid(s.under) then
		local wep = ply:GetActiveWeapon()
		if IsValid(wep) and wep:Clip1() > 0 then
			local l = s.shots or {}
			s.shots = l
			l[#l + 1] = (tick - (s.underAt or 0)) * engine.TickInterval() <= 0.05 and 1 or 0
			if #l > 20 then table.remove(l, 1) end
			local n = 0
			for _, v in ipairs(l) do n = n + v end
			if #l >= 16 and n >= 13 then
				s.shots = {}
				alert(ply, "trigger", 2, n .. " of " .. #l .. " shots within 50 ms")
			end
		end
	end
	s.btn = btn
end)

hook.Add("EntityTakeDamage", "Praetor.Cheats", function(ent, dmg)
	if not ent:IsPlayer() then return end
	local ply = dmg:GetAttacker()
	local s = IsValid(ply) and S[ply]
	if not s or ply == ent or not dmg:IsBulletDamage() or not on("aim") then return end
	if s.outAt and engine.TickCount() - s.outAt <= 2 then s.outHit = true end
	if not s.setAt then return end
	if engine.TickCount() - s.setAt > 2 or s.hitAt then return end
	s.hitAt = engine.TickCount()
	if sign(ply, "aim", 4, 240) then alert(ply, "aim", 3, math.Round(s.setMove or 0) .. "° in one tick, no mouse, hit") end
end)

-- far hits: how many were on the head (shotguns fire many pellets: one per tick counts)
hook.Add("ScalePlayerDamage", "Praetor.Cheats", function(ent, group, dmg)
	local ply = dmg:GetAttacker()
	local s = IsValid(ply) and S[ply]
	if not s or ply == ent or not on("aim") or not dmg:IsBulletDamage() or s.headTick == engine.TickCount() then return end
	if ent:GetPos():DistToSqr(ply:GetPos()) < 700 * 700 then return end
	s.headTick = engine.TickCount()
	local l = s.heads or {}
	s.heads = l
	l[#l + 1] = group == HITGROUP_HEAD and 1 or 0
	if #l > 25 then table.remove(l, 1) end
	local n = 0
	for _, v in ipairs(l) do n = n + v end
	if #l >= 18 and n >= #l * 0.85 then
		s.heads = {}
		alert(ply, "head", 1, n .. " of " .. #l .. " far hits on the head")
	end
end)

-- ------------------------------------------------------------------ speed

timer.Create("Praetor.CheatSpeed", 5, 0, function()
	if not P.Setting("cheat_on") then return end
	local late = P.ACState and (P.ACState.avg or 0) > engine.TickInterval() * 1300
	for _, ply in ipairs(player.GetHumans()) do
		local s = state(ply)
		local ratio = (s.cmds or 0) / (RATE * 5)
		s.cmds = 0
		-- a slow server or a bad connection sends several at once to catch up
		if ratio > 1.35 and not late and ply:PacketLoss() < 3 and ply:TimeConnected() > 60 then s.fast = (s.fast or 0) + 1 else s.fast = 0 end
		if s.fast >= 3 and on("speed") then s.fast = 0 alert(ply, "speed", 2, string.format("%.1fx", ratio)) end
	end
end)

-- ------------------------------------------------------------------ through walls

timer.Create("Praetor.CheatWall", 0.2, 0, function()
	if not on("wall") then return end
	local all = player.GetAll()
	if #all < 2 then return end
	for _, ply in ipairs(player.GetHumans()) do
		local s = state(ply)
		local best, bestA
		-- staff with the ESP see through walls because they can
		if ply:Alive() and not ply:InVehicle() and ply:GetMoveType() == MOVETYPE_WALK and not P.Has(ply, "esp") then
			local eye, dir = ply:EyePos(), ply:GetAimVector()
			for _, t in ipairs(all) do
				if t ~= ply and t:Alive() and t:GetVelocity():Length2DSqr() > 8100 then
					local d = t:WorldSpaceCenter() - eye
					local len = d:Length()
					if len > 350 and len < 5000 then
						local dot = dir:Dot(d / len)
						if dot > 0.9992 and (not bestA or dot > bestA) then best, bestA = t, dot end
					end
				end
			end
			if best then
				local tr = util.TraceLine({ start = eye, endpos = best:WorldSpaceCenter(), mask = MASK_SOLID_BRUSHONLY })
				-- only counts while the view has to move to keep up
				local yaw = ply:EyeAngles().y
				local turned = math.abs(math.AngleDifference(yaw, s.wallYaw or yaw)) > 0.6
				s.wallYaw = yaw
				if not tr.Hit then best = nil elseif not turned then best = false end
			end
		end
		if best and best == s.wallOn then
			s.wall = (s.wall or 0) + 0.2
			if s.wall >= 3 then
				s.wall = 0
				if sign(ply, "wall", 3, 600) then alert(ply, "wall", 2, "3 times, 3s each") end
			end
		elseif best then s.wallOn, s.wall = best, 0.2
		elseif best == nil then s.wallOn, s.wall = nil, 0 end
	end
end)

-- ------------------------------------------------------------------ the client's answers

local WORDS = { "aimbot", "silentaim", "silent_aim", "triggerbot", "trigger_bot", "wallhack", "wall_hack", "spinbot", "norecoil", "no_recoil", "nospread", "antiscreen", "anti_screen", "bunnyhop_script", "cheatmenu", "hackmenu" }

-- a source file as the server knows it: "addons/x/lua/autorun/a.lua" -> "autorun/a.lua"
local known = {}
local function ours(src)
	if known[src] ~= nil then return known[src] end
	local p = src:gsub("\\", "/"):gsub("^@", "")
	local tail = p:match("^.*/lua/(.+)$") or p:match("^lua/(.+)$") or p:match("gamemodes/(.+)$") or p
	local yes = file.Exists(tail, "LUA") or file.Exists(p, "GAME") or file.Exists("lua/" .. tail, "GAME") or file.Exists("gamemodes/" .. tail, "GAME")
	known[src] = yes
	return yes
end

P.Receive("env_report", { rate = 0.5, max = 24576 }, function(ply, d)
	local s = state(ply)
	s.env = CurTime()
	if not on("lua") then return end
	local function cv(name) local c = GetConVar(name) return c and c:GetInt() or 0 end
	if tonumber(d.c) == 1 and cv("sv_cheats") == 0 then
		if sign(ply, "cvar", 2, 400) then alert(ply, "lua", 3, "sv_cheats 1 only on the player") end
	end
	local own = cv("sv_allowcslua") == 1 -- the server itself lets players run scripts
	if tonumber(d.l) == 1 and not own then
		if sign(ply, "cvar", 2, 400) then alert(ply, "lua", 3, "sv_allowcslua 1 only on the player") end
	end
	if own then return end
	if isstring(d.k) and d.k ~= "" then alert(ply, "lua", 2, "console command: " .. P.Str(d.k, 60)) end
	if istable(d.f) and #d.f > 0 then alert(ply, "lua", 2, "replaced: " .. P.Str(table.concat(d.f, ", "), 120)) end
	local bad, named
	for i, h in ipairs(istable(d.h) and d.h or {}) do
		if i > 400 then break end
		local id, src = tostring(istable(h) and h[1] or ""), tostring(istable(h) and h[2] or "")
		if src:match("%.lua$") and not ours(src) then
			bad = bad or (id .. "  " .. src)
			local low = (id .. src):lower()
			for _, w in ipairs(WORDS) do if low:find(w, 1, true) then named = id .. "  " .. src end end
		elseif not src:match("%.lua$") then
			-- code with no file: many addons do it, so only a name that says what it is counts
			local low = id:lower()
			for _, w in ipairs(WORDS) do if low:find(w, 1, true) then named = id .. "  " .. src end end
		end
	end
	if named then alert(ply, "lua", 3, "script: " .. named) elseif bad then alert(ply, "lua", 2, "script not from this server: " .. bad) end
end)
