-- Praetor: anti-crash. On by default. Every module only acts on things that are
-- certainly wrong, to avoid false positives:
--  * lag guard: measures how long each server tick really takes and how much of it is
--    the physics. It only acts when the lag is steady AND the physics is the cause:
--      1) finds who owns the props that are doing it. The same player has to come out on
--         top in several checks in a row; then their props are removed (setting ac_action);
--      2) with no clear owner, the props stuck in each other are frozen;
--      3) if the lag goes on, every player prop is frozen or removed (setting ac_last).
--    What it freezes is locked: it can be removed, but not unfrozen (staff can, in the
--    Security tab).
--  * spawn guard: props spawned inside other props start frozen.
--  * broken physics: NaN positions / speeds, props flung out of the world.
--  * physics budget: limits collision checks per tick so a pile of props slows
--    down instead of hanging the server (setting ac_physenv).
--  * spawn spam / chat flood / net message flood / entity cap per player.
-- Everything it does goes to the security log (Security tab) and to the staff.
local P = Praetor

local function on(key) return P.Setting("ac_enabled") and P.Setting(key) end

local function alertStaff(key, args)
	if not P.Setting("ac_notify") then return end
	local to = {}
	for _, p in ipairs(player.GetHumans()) do
		if P.IsOwner(p) or P.Has(p, "logs") then to[#to + 1] = p end
	end
	if #to > 0 then P.Send(to, "notify", { k = key, a = args, kind = "warn" }) end
end

-- goes to the Security tab too (without the red alert, staff got a notice)
local function secLog(ply, kind, info)
	if P.Security then P.Security(ply, kind, info, true) end
end

local function ownerOf(e)
	local o = (e.CPPIGetOwner and e:CPPIGetOwner()) or (e.GetCreator and e:GetCreator())
	if IsValid(o) and o:IsPlayer() then return o end
	o = e.PraetorOwner
	if IsValid(o) and o:IsPlayer() then return o end
end

-- spawned entities remember who made them (works without a prop protection addon)
hook.Add("PlayerSpawnedProp", "Praetor.ACOwner", function(ply, _, e) if IsValid(e) then e.PraetorOwner = ply end end)
hook.Add("PlayerSpawnedSENT", "Praetor.ACOwner", function(ply, e) if IsValid(e) then e.PraetorOwner = ply end end)
hook.Add("PlayerSpawnedVehicle", "Praetor.ACOwner", function(ply, e) if IsValid(e) then e.PraetorOwner = ply end end)
hook.Add("PlayerSpawnedRagdoll", "Praetor.ACOwner", function(ply, _, e) if IsValid(e) then e.PraetorOwner = ply end end)

local function physOf(e)
	if not IsValid(e) or e:IsPlayer() or e:IsNPC() or e:IsWorld() or e.PraetorSitProp or e:IsVehicle() and IsValid(e:GetDriver()) then return end
	local phys = e:GetPhysicsObject()
	if IsValid(phys) then return phys end
end

-- ------------------------------------------------------------------ tick timing

local TICK = engine.TickInterval()
local frames, sum, last = {}, 0, SysTime()
local history = {}          -- one entry per second for the live chart (ms)
local secBucket, secMax, secN, secSum = math.floor(SysTime()), 0, 0, 0
P.ACState = P.ACState or { avg = 0, peak = 0, stage = 0, actions = {} }
local state = P.ACState

local function remember(kind, n, who)
	table.insert(state.actions, 1, { t = os.time(), k = kind, n = n, w = who })
	while #state.actions > 8 do table.remove(state.actions) end
end

-- ------------------------------------------------------------------ locked props
-- What the anti-crash froze stays frozen: unfreezing it would bring the lag back. It can be
-- removed (undo, remover, Q menu) by its owner, and only the staff can unfreeze it.

local locked = setmetatable({}, { __mode = "k" })

local function lock(e, phys)
	phys:EnableMotion(false)
	phys:Sleep()
	locked[e] = true
	e.PraetorACLock = true
end

local function denyLocked(ply, e)
	if not IsValid(e) or not e.PraetorACLock then return end
	if IsValid(ply) and (ply.PraetorLockMsg or 0) < CurTime() then
		ply.PraetorLockMsg = CurTime() + 3
		P.Notify(ply, "n_ac_locked", nil, "warn")
	end
	return false
end
hook.Add("CanPlayerUnfreeze", "Praetor.ACLock", function(ply, e) return denyLocked(ply, e) end)
hook.Add("PhysgunPickup", "Praetor.ACLock", function(ply, e) return denyLocked(ply, e) end)
hook.Add("GravGunPickupAllowed", "Praetor.ACLock", function(ply, e) if IsValid(e) and e.PraetorACLock then return false end end)
hook.Add("CanTool", "Praetor.ACLock", function(ply, tr, tool)
	if tr and IsValid(tr.Entity) and tr.Entity.PraetorACLock and tool ~= "remover" then return denyLocked(ply, tr.Entity) end
end)
hook.Add("CanProperty", "Praetor.ACLock", function(ply, prop, e)
	if IsValid(e) and e.PraetorACLock and prop ~= "remover" then return denyLocked(ply, e) end
end)
-- a chip or another addon woke one up: back to frozen
timer.Create("Praetor.ACLock", 1, 0, function()
	for e in pairs(locked) do
		if IsValid(e) and e.PraetorACLock then
			local phys = e:GetPhysicsObject()
			if IsValid(phys) and phys:IsMotionEnabled() then phys:EnableMotion(false) phys:Sleep() end
		end
	end
end)

-- ------------------------------------------------------------------ lag guard

local lagSince, cooldown = nil, 0
local mapStart = SysTime()
local suspect, strikes = nil, 0
local banned = {}           -- [sid64] = until when this player can't spawn (their props lagged the server)

-- how long the physics took in the last second, on average per tick (seconds), or nil when
-- the game can't tell
local simT, simSum = {}, 0
local lastSim = 0
local simTime = physenv and physenv.GetLastSimulationTime
local function physicsTime()
	if not simTime or #simT == 0 then return nil end
	return simSum / #simT
end

-- Is the physics what is slow? A hitch of the game itself (the host of a local server
-- loading a texture, alt-tab, a map change) or a heavy script also makes the server late,
-- and touching props then does nothing but hurt whoever was building.
-- Returns whether to blame it, and how many props are awake / stuck in each other.
local function physicsBusy(avg)
	local awake, stuck = 0, 0
	for _, e in ipairs(ents.GetAll()) do
		local phys = physOf(e)
		if phys and phys:IsMotionEnabled() and not phys:IsAsleep() then
			awake = awake + 1
			if phys:IsPenetrating() then stuck = stuck + 1 end
		end
	end
	local enough = awake >= (tonumber(P.Setting("ac_min_awake")) or 25) or stuck >= 6
	local pt = physicsTime()
	-- measured: the physics has to be at least 45% of the time of the tick
	if pt and avg then return enough and pt >= avg * 0.45, awake, stuck end
	return enough, awake, stuck
end

-- how much each player weighs on the physics right now: a prop stuck in another costs far
-- more than one that only moves, and one that is asleep or frozen costs nothing
local function blame()
	local owners, total = {}, 0
	for _, e in ipairs(ents.GetAll()) do
		local phys = physOf(e)
		if phys and phys:IsMotionEnabled() and not phys:IsAsleep() then
			local o = ownerOf(e)
			local pts = phys:IsPenetrating() and 6 or 1
			total = total + pts
			if o then
				local r = owners[o] or { pts = 0, n = 0, stuck = 0 }
				owners[o] = r
				r.pts, r.n = r.pts + pts, r.n + 1
				if pts > 1 then r.stuck = r.stuck + 1 end
			end
		end
	end
	local best, br
	for p, r in pairs(owners) do if not br or r.pts > br.pts then best, br = p, r end end
	-- clearly one player: more than half of everything, and not just a couple of props
	if br and total > 0 and br.pts >= total * 0.55 and (br.n >= 20 or br.stuck >= 6) then return best, br, total end
	return nil, nil, total
end

-- what was spawned by a player and can go: never doors, money, shipments or other things
-- of the gamemode, a vehicle with someone in it, or the support rooms
local function removable(e)
	if not IsValid(e) or e:IsPlayer() or e:IsWorld() or e:IsWeapon() or e.PraetorSitProp then return false end
	if e:IsVehicle() and IsValid(e:GetDriver()) then return false end
	if e.PraetorOwner or e.PraetorOwnerSID then return true end
	local c = e:GetClass()
	return c:find("^prop_physics") ~= nil or c == "prop_ragdoll" or c:find("^gmod_") ~= nil
end

local function cleanOwner(ply, freeze)
	local n = 0
	for _, e in ipairs(ents.GetAll()) do
		if ownerOf(e) == ply then
			if freeze then
				local phys = physOf(e)
				if phys and phys:IsMotionEnabled() then lock(e, phys) n = n + 1 end
			elseif removable(e) then
				e:Remove()
				n = n + 1
			end
		end
	end
	return n
end

local function cleanAll(freeze)
	local n = 0
	for _, e in ipairs(ents.GetAll()) do
		if ownerOf(e) then
			if freeze then
				local phys = physOf(e)
				if phys and phys:IsMotionEnabled() then lock(e, phys) n = n + 1 end
			elseif removable(e) then
				e:Remove()
				n = n + 1
			end
		end
	end
	return n
end

local function freezeStuck()
	local n, owners = 0, {}
	for _, e in ipairs(ents.GetAll()) do
		local phys = physOf(e)
		if phys and phys:IsMotionEnabled() and phys:IsPenetrating() then
			lock(e, phys)
			n = n + 1
			local o = ownerOf(e)
			if o then owners[o] = (owners[o] or 0) + 1 end
		end
	end
	return n, owners
end

local function ownersText(owners)
	local list = {}
	for p, c in pairs(owners) do if IsValid(p) then list[#list + 1] = { p:Nick(), c } end end
	table.sort(list, function(a, b) return a[2] > b[2] end)
	local out = {}
	for i = 1, math.min(#list, 5) do out[i] = list[i][1] .. " (" .. list[i][2] .. ")" end
	return table.concat(out, ", ")
end

-- the props of the player who is causing it
local function actOwner(ply, r, ms)
	local freeze = P.Setting("ac_action") == "freeze"
	local n = cleanOwner(ply, freeze)
	if n == 0 then return false end
	local wait = math.Clamp(tonumber(P.Setting("ac_block_secs")) or 30, 0, 600)
	local sid = ply:SteamID64()
	if sid and wait > 0 and not P.IsOwner(ply) then banned[sid] = CurTime() + wait end
	remember(freeze and "owner" or "owner_rm", n, ply:Nick())
	P.Log("security", freeze and "l_ac_owner" or "l_ac_owner_rm", { A = P.LogPly(ply), V = n, S = ms }, { ply })
	secLog(ply, freeze and "ac_owner" or "ac_owner_rm", n .. " props, " .. ms .. ", " .. r.n .. " moving, " .. r.stuck .. " stuck")
	alertStaff(freeze and "n_ac_owner" or "n_ac_owner_rm", { S = ply:Nick(), V = n })
	P.Notify(ply, freeze and "n_ac_you_frozen" or "n_ac_you_removed", { V = n }, "warn")
	return true
end

local function actStuck(ms)
	local n, owners = freezeStuck()
	if n == 0 then return false end
	local who = ownersText(owners)
	remember("freeze", n, who)
	P.Log("security", "l_ac_freeze", { V = n, V2 = who, S = ms })
	secLog(nil, "ac_freeze", n .. " props, " .. ms .. (who ~= "" and (" - " .. who) or ""))
	alertStaff("n_ac_freeze", { V = n, S = who ~= "" and who or "-" })
	return true
end

local function actAll(ms)
	local freeze = P.Setting("ac_last") ~= "remove"
	local n = cleanAll(freeze)
	if n == 0 then return false end
	remember(freeze and "all" or "remove", n)
	P.Log("security", freeze and "l_ac_freezeall" or "l_ac_remove", { V = n, S = ms })
	secLog(nil, freeze and "ac_freezeall" or "ac_remove", n .. " props, " .. ms)
	alertStaff(freeze and "n_ac_freezeall" or "n_ac_remove", { V = n })
	return true
end

hook.Add("Think", "Praetor.AntiCrash", function()
	local now = SysTime()
	local dt = now - last
	last = now
	-- per second numbers for the Security tab, always measured
	local sec = math.floor(now)
	if sec ~= secBucket then
		if secN > 0 then
			history[#history + 1] = { math.Round(secSum / secN * 1000, 1), math.Round(secMax * 1000, 1) }
			while #history > 60 do table.remove(history, 1) end
		end
		secBucket, secMax, secN, secSum = sec, 0, 0, 0
	end
	secN = secN + 1
	secSum = secSum + dt
	if dt > secMax then secMax = dt end

	lastSim = simTime and (simTime() or 0) or 0
	frames[#frames + 1] = dt
	simT[#simT + 1] = lastSim
	sum, simSum = sum + dt, simSum + lastSim
	while sum > 1.05 and #frames > 1 do
		sum = sum - table.remove(frames, 1)
		simSum = simSum - table.remove(simT, 1)
	end
	local avg = sum / #frames
	state.avg = avg * 1000
	state.phys = simTime and simSum / #simT * 1000 or nil
	if dt * 1000 > state.peak then state.peak = dt * 1000 end
	if not on("ac_lag") then return end
	-- the first minute of a map is loading, not a crash
	if now - mapStart < 60 then return end

	-- one tick of more than a second spent in the physics: a pile-up is starting, and the
	-- next one may never end. No time for averages.
	if dt > 1 and now >= cooldown and (not simTime or lastSim > dt * 0.5) then
		local _, _, stuck = physicsBusy()
		if stuck >= (simTime and 4 or 8) then
			local ms = math.Round(dt * 1000) .. " ms"
			local ply, r = blame()
			local done = ply and actOwner(ply, r, ms) or actStuck(ms)
			if done then
				state.stage = math.max(state.stage, 1)
				lagSince = lagSince or now
				suspect, strikes = nil, 0
				cooldown = now + 1.5
				return
			end
		end
	end
	if sum < 0.9 then return end
	-- the server can never be faster than its tick rate: compare above that
	local limit = math.max(0.05, TICK * 2, P.Setting("ac_lag_ms") / 1000)
	-- one long frame (a hitch) pushes the average up for a second: only count
	-- it as lag when most of the frames were slow
	local slow = 0
	for _, f in ipairs(frames) do if f > TICK * 1.5 then slow = slow + 1 end end
	local steady = slow >= #frames * 0.6

	if avg < limit or not steady then
		if lagSince and state.stage > 0 then
			remember("ok", 0)
			P.Log("security", "l_ac_recovered", { V = math.Round(now - lagSince) })
		end
		lagSince, state.stage = nil, 0
		suspect, strikes = nil, 0
		return
	end
	if now < cooldown then return end
	lagSince = lagSince or now
	local lagFor = now - lagSince
	-- slow for a second and a half before anything is even looked at
	if lagFor < 1.5 then return end
	-- the server is slow for another reason (scripts, the host's game): the props stay alone
	if not physicsBusy(avg) then
		suspect, strikes = nil, 0
		cooldown = now + 2
		return
	end
	local ms = math.Round(avg * 1000) .. " ms"

	if state.stage < 2 then
		-- the same player has to be the cause in 3 checks in a row
		local ply, r = blame()
		if ply and ply == suspect then strikes = strikes + 1 else suspect, strikes = ply, ply and 1 or 0 end
		if ply then
			if strikes < 3 then cooldown = now + 0.4 return end
			if actOwner(ply, r, ms) then
				-- someone else may be next: it stays looking for a culprit
				state.stage = 1
				suspect, strikes = nil, 0
				cooldown = now + 2
				return
			end
		end
		if lagFor < 3 then cooldown = now + 0.4 return end
		actStuck(ms)
		state.stage = 2
		cooldown = now + 2
	elseif state.stage == 2 and lagFor > 5 then
		actAll(ms)
		state.stage = 3
		cooldown = now + 4
	elseif state.stage == 3 and lagFor > 12 and P.Setting("ac_last") ~= "remove" then
		-- everything is frozen and the physics is still what is slow: what is left goes
		local n = cleanAll(false)
		state.stage = 4
		cooldown = now + 10
		if n > 0 then
			remember("remove", n)
			P.Log("security", "l_ac_remove", { V = n })
			secLog(nil, "ac_remove", n .. " props, " .. ms)
			alertStaff("n_ac_remove", { V = n })
		end
	end
end)

-- seconds this player still has to wait to spawn again, after their props lagged the server
local function waiting(ply)
	local t = banned[ply:SteamID64() or ""]
	if not t then return nil end
	if t <= CurTime() then banned[ply:SteamID64()] = nil return nil end
	return math.ceil(t - CurTime())
end

-- ------------------------------------------------------------------ spawn guard
-- A prop spawned inside another one starts frozen: piles of props stuck in each
-- other are what crashes the physics.

hook.Add("PlayerSpawnedProp", "Praetor.ACSpawnFreeze", function(ply, _, e)
	if not on("ac_spawn_freeze") then return end
	timer.Simple(0, function()
		if not IsValid(e) then return end
		local phys = e:GetPhysicsObject()
		if IsValid(phys) and phys:IsMotionEnabled() and phys:IsPenetrating() then
			phys:EnableMotion(false)
			phys:Sleep()
		end
	end)
end)

-- ------------------------------------------------------------------ big contraptions
-- Crash dupes are usually many props piled in the same spot and tied with ropes.
-- Pasted frozen they do nothing; unfrozen all at once, the physics has to solve
-- every collision and every rope in one tick and the server hangs or dies.
--  * Piled props: props whose centres sit in the same spot (3 or more in a few
--    units). Normal builds almost never do that, so it is a safe sign.
--  * Unfreezing (physgun reload) a contraption of ac_unfreeze_min+ frozen props:
--    when many of them are piled it stays frozen; otherwise it is unfrozen a few
--    props per tick while the server is watched, and if the ticks turn slow
--    everything goes back to frozen. A normal car or house just unfreezes over a
--    few ticks.
--  * A dupe pasted already unfrozen with many piled props is frozen at once.

-- how many of these entities share their spot with 2+ others
local function piled(list)
	local cells, n = {}, 0
	for _, e in ipairs(list) do
		if IsValid(e) then
			local p = e:WorldSpaceCenter()
			local k = math.floor(p.x / 4) .. ":" .. math.floor(p.y / 4) .. ":" .. math.floor(p.z / 4)
			cells[k] = (cells[k] or 0) + 1
		end
	end
	for _, c in pairs(cells) do if c >= 3 then n = n + c end end
	return n
end
P.ACPiled = piled

local function tooPiled(n, total)
	return n >= math.max(8, math.ceil(total * 0.2))
end

local unfreezeJobs = {}
local jobLast = SysTime()

hook.Add("OnPhysgunReload", "Praetor.ACUnfreeze", function(_, ply)
	if not on("ac_unfreeze") or not IsValid(ply) or P.IsOwner(ply) then return end
	if unfreezeJobs[ply] then return false end
	local ent = ply:GetEyeTrace().Entity
	if not IsValid(ent) or ent:IsPlayer() or ent:IsWorld() then return end
	local all = constraint.GetAllConstrainedEntities(ent) or { ent }
	local objs, list = {}, {}
	for _, e in pairs(all) do
		if IsValid(e) then
			list[#list + 1] = e
			for i = 0, e:GetPhysicsObjectCount() - 1 do
				local po = e:GetPhysicsObjectNum(i)
				if IsValid(po) and not po:IsMoveable() and hook.Run("CanPlayerUnfreeze", ply, e, po) ~= false then
					objs[#objs + 1] = { e, po }
				end
			end
		end
	end
	local min = math.max(5, tonumber(P.Setting("ac_unfreeze_min")) or 25)
	if #objs < min then return end -- small: GMod unfreezes it as always

	local n = piled(list)
	if tooPiled(n, #list) then
		P.Notify(ply, "n_ac_piled_you", { V = n }, "warn")
		P.Log("security", "l_ac_piled", { A = P.LogPly(ply), V = n, V2 = #list }, { ply })
		secLog(ply, "ac_piled", n .. " / " .. #list .. " props piled, unfreeze refused")
		alertStaff("n_ac_piled", { S = ply:Nick(), V = n })
		return false
	end
	unfreezeJobs[ply] = { objs = objs, i = 0, done = {}, slow = 0, total = #objs }
	ply:SendLua("if GAMEMODE.UnfrozeObjects then GAMEMODE:UnfrozeObjects(" .. #objs .. ") end")
	return false
end)

local function refreeze(job)
	for _, o in ipairs(job.done) do
		if IsValid(o[2]) then
			o[2]:EnableMotion(false)
			o[2]:Sleep()
		end
	end
end

hook.Add("Think", "Praetor.ACUnfreeze", function()
	local now = SysTime()
	local dt = now - jobLast
	jobLast = now
	if not next(unfreezeJobs) then return end
	for ply, job in pairs(unfreezeJobs) do
		-- a very slow tick, or a few slow ones, while it unfreezes: back to frozen
		if job.i > 0 then
			if dt > 0.5 then job.slow = job.slow + 2 elseif dt > 0.2 then job.slow = job.slow + 1 end
		end
		if job.slow >= 2 then
			refreeze(job)
			unfreezeJobs[ply] = nil
			if IsValid(ply) then
				local ms = math.Round(dt * 1000) .. " ms"
				P.Notify(ply, "n_ac_unfreeze_stop_you", { V = #job.done }, "warn")
				P.Log("security", "l_ac_unfreeze_stop", { A = P.LogPly(ply), V = #job.done, V2 = job.total, S = ms }, { ply })
				secLog(ply, "ac_unfreeze", #job.done .. " / " .. job.total .. " props, " .. ms)
				alertStaff("n_ac_unfreeze_stop", { S = ply:Nick(), V = #job.done })
			end
		elseif not IsValid(ply) then
			unfreezeJobs[ply] = nil
		elseif job.i < #job.objs then
			for _ = 1, 6 do
				job.i = job.i + 1
				local o = job.objs[job.i]
				if not o then break end
				if IsValid(o[1]) and IsValid(o[2]) and not o[2]:IsMoveable() then
					o[2]:EnableMotion(true)
					o[2]:Wake()
					job.done[#job.done + 1] = o
				end
			end
			job.finished = now
		elseif now - (job.finished or now) > 3 then
			-- watched for 3 seconds after the last prop: all fine
			unfreezeJobs[ply] = nil
		end
	end
end)
hook.Add("PlayerDisconnected", "Praetor.ACUnfreeze", function(ply) unfreezeJobs[ply] = nil end)

-- a dupe pasted unfrozen with a pile of props in it (called by the dupe guard)
function P.ACCheckPasted(ply, list)
	if not on("ac_unfreeze") or not istable(list) or (IsValid(ply) and P.IsOwner(ply)) then return end
	local arr, moving = {}, 0
	for _, e in pairs(list) do
		if IsValid(e) then
			arr[#arr + 1] = e
			local po = e:GetPhysicsObject()
			if IsValid(po) and po:IsMoveable() then moving = moving + 1 end
		end
	end
	if moving < 5 then return end
	local n = piled(arr)
	if not tooPiled(n, #arr) then return end
	for _, e in ipairs(arr) do
		local po = e:GetPhysicsObject()
		if IsValid(po) then po:EnableMotion(false) po:Sleep() end
	end
	if IsValid(ply) then
		P.Notify(ply, "n_ac_piled_you", { V = n }, "warn")
		P.Log("security", "l_ac_piled", { A = P.LogPly(ply), V = n, V2 = #arr }, { ply })
		secLog(ply, "ac_piled", n .. " / " .. #arr .. " props piled, pasted unfrozen: frozen")
		alertStaff("n_ac_piled", { S = ply:Nick(), V = n })
	end
end

-- ------------------------------------------------------------------ physics budget

local function applyPhysenv()
	if not physenv or not physenv.GetPerformanceSettings then return end
	local s = physenv.GetPerformanceSettings()
	P.ACPhysDefault = P.ACPhysDefault or table.Copy(s)
	if on("ac_physenv") then
		s.MaxCollisionsPerObjectPerTimestep = 6
		s.MaxCollisionChecksPerTimestep = 20000
	else
		s.MaxCollisionsPerObjectPerTimestep = P.ACPhysDefault.MaxCollisionsPerObjectPerTimestep
		s.MaxCollisionChecksPerTimestep = P.ACPhysDefault.MaxCollisionChecksPerTimestep
	end
	physenv.SetPerformanceSettings(s)
end
hook.Add("InitPostEntity", "Praetor.ACPhysenv", applyPhysenv)
hook.Add("Praetor.SettingsChanged", "Praetor.ACPhysenv", applyPhysenv)
timer.Simple(1, applyPhysenv)

-- ------------------------------------------------------------------ broken physics

local WORLD = 32000
timer.Create("Praetor.AntiCrash.Crazy", 1.5, 0, function()
	if not on("ac_crazy") then return end
	for _, e in ipairs(ents.GetAll()) do
		if IsValid(e) and not e:IsPlayer() and not e:IsWorld() and e:EntIndex() > 0 then
			local pos = e:GetPos()
			if pos.x ~= pos.x or pos.y ~= pos.y or pos.z ~= pos.z then
				local o = ownerOf(e)
				P.Log("security", "l_ac_nan", { V = e:GetClass(), A = o and P.LogPly(o) or nil }, { o })
				secLog(o, "ac_nan", e:GetClass())
				e:Remove()
			else
				local phys = physOf(e)
				if phys and phys:IsMotionEnabled() then
					local v = phys:GetVelocity()
					local av = phys:GetAngleVelocity()
					if v.x ~= v.x or av.x ~= av.x or v:LengthSqr() > 30000 * 30000 then
						phys:EnableMotion(false)
						phys:SetVelocityInstantaneous(vector_origin)
						local o = ownerOf(e)
						P.Log("security", "l_ac_speed", { V = e:GetClass(), A = o and P.LogPly(o) or nil }, { o })
						secLog(o, "ac_speed", e:GetClass())
					elseif ownerOf(e) and (math.abs(pos.x) > WORLD or math.abs(pos.y) > WORLD or math.abs(pos.z) > WORLD) then
						-- flung out of the map: it would fall forever
						local o = ownerOf(e)
						P.Log("security", "l_ac_speed", { V = e:GetClass(), A = o and P.LogPly(o) or nil }, { o })
						e:Remove()
					end
				end
			end
		end
	end
end)

-- ------------------------------------------------------------------ spawn spam + entity cap

local spawns = {}

local function ownedCount(ply)
	local n = 0
	local list = cleanup.GetList and cleanup.GetList() or {}
	for _, kinds in pairs(list[ply:UniqueID()] or {}) do
		for _, e in pairs(kinds) do if IsValid(e) then n = n + 1 end end
	end
	return n
end

-- dupes spawn a lot of props at once: that is not spam (the dupe guard already
-- checked the size)
local function pasting(ply)
	return ply.PraetorPasting or (ply.AdvDupe2 and ply.AdvDupe2.Pasting) or (ply.AdvDupe and ply.AdvDupe.Pasting)
end

local function spawnGuard(ply)
	if not P.Setting("ac_enabled") or not IsValid(ply) or P.IsOwner(ply) then return end
	local left = waiting(ply)
	if left then
		if (ply.PraetorCapMsg or 0) < CurTime() then
			ply.PraetorCapMsg = CurTime() + 3
			P.Notify(ply, "err_ac_wait", { V = left })
		end
		return false
	end
	local cap = P.Setting("ac_ent_cap")
	if cap > 0 and ownedCount(ply) >= cap then
		if (ply.PraetorCapMsg or 0) < CurTime() then
			ply.PraetorCapMsg = CurTime() + 3
			P.Notify(ply, "err_ent_cap", { V = cap })
		end
		return false
	end
	if not P.Setting("ac_spam") or pasting(ply) then return end
	local now = CurTime()
	local list = spawns[ply] or {}
	spawns[ply] = list
	local window = P.Setting("ac_spam_secs")
	while list[1] and list[1] < now - window do table.remove(list, 1) end
	if #list >= P.Setting("ac_spam_count") then
		if (ply.PraetorSpamMsg or 0) < now then
			ply.PraetorSpamMsg = now + 3
			P.Notify(ply, "err_spawn_spam")
			ply.PraetorSpamHits = (ply.PraetorSpamHits or 0) + 1
			if ply.PraetorSpamHits % 5 == 0 then
				P.Log("security", "l_ac_spam", { A = P.LogPly(ply) }, { ply })
				secLog(ply, "ac_spam", tostring(#list) .. " / " .. window .. "s")
				alertStaff("n_ac_spam", { S = ply:Nick() })
			end
		end
		return false
	end
	list[#list + 1] = now
end

for _, h in ipairs({ "PlayerSpawnProp", "PlayerSpawnSENT", "PlayerSpawnRagdoll", "PlayerSpawnVehicle", "PlayerSpawnNPC", "PlayerSpawnEffect" }) do
	hook.Add(h, "Praetor.AntiCrash", spawnGuard)
end
hook.Add("PlayerDisconnected", "Praetor.AntiCrash", function(ply) spawns[ply] = nil end)

-- ------------------------------------------------------------------ chat flood

local chats = {}
hook.Add("PlayerSay", "Praetor.AntiCrashChat", function(ply, text)
	if not on("ac_chat") or P.IsOwner(ply) or P.Has(ply, "adminchat") then return end
	local now = CurTime()
	local list = chats[ply] or {}
	chats[ply] = list
	local window = P.Setting("ac_chat_secs")
	while list[1] and list[1] < now - window do table.remove(list, 1) end
	list[#list + 1] = now
	if #list > P.Setting("ac_chat_count") then
		chats[ply] = {}
		P.SetMute(ply, 2, nil)
		P.Notify(ply, "n_ac_chatmute")
		P.Log("security", "l_ac_chat", { A = P.LogPly(ply) }, { ply })
		secLog(ply, "ac_chat", #list .. " / " .. window .. "s")
		return ""
	end
end)
hook.Add("PlayerDisconnected", "Praetor.AntiCrashChat", function(ply) chats[ply] = nil end)

-- ------------------------------------------------------------------ net flood

local netCount, netSecond = {}, 0
P._origIncoming = P._origIncoming or net.Incoming
local origIncoming = P._origIncoming
function net.Incoming(len, client)
	if IsValid(client) and P.Setting("ac_enabled") and P.Setting("ac_net") then
		local sec = math.floor(SysTime())
		if sec ~= netSecond then netSecond = sec netCount = {} end
		local n = (netCount[client] or 0) + 1
		netCount[client] = n
		local limit = P.Setting("ac_net_limit")
		if n > limit then
			if n == limit + 1 then
				P.Security(client, "net_flood", n .. " msgs/s")
				P.Log("security", "l_ac_net", { A = P.LogPly(client), V = n }, { client })
				if not P.IsOwner(client) then client:Kick("Network flood / Flood de rede") end
			end
			return
		end
	end
	return origIncoming(len, client)
end

-- ------------------------------------------------------------------ live status
-- The Security tab asks every two seconds while it is open.

P.Receive("ac_status", { perm = "security", rate = 2 }, function(ply)
	local props, awake, ents_, owners = 0, 0, 0, {}
	for _, e in ipairs(ents.GetAll()) do
		ents_ = ents_ + 1
		local o = ownerOf(e)
		if o then
			local row = owners[o]
			if not row then row = { 0, 0 } owners[o] = row end
			row[1] = row[1] + 1
			props = props + 1
			local phys = physOf(e)
			if phys and phys:IsMotionEnabled() and not phys:IsAsleep() then
				awake = awake + 1
				row[2] = row[2] + 1
			end
		end
	end
	local top = {}
	for p, r in pairs(owners) do
		if IsValid(p) then top[#top + 1] = { n = p:Nick(), s = p:SteamID64(), c = r[1], a = r[2] } end
	end
	table.sort(top, function(a, b) if a.a ~= b.a then return a.a > b.a end return a.c > b.c end)
	while #top > 6 do table.remove(top) end
	P.Send(ply, "ac_status", {
		on = P.Setting("ac_enabled") and 1 or nil,
		avg = math.Round(state.avg, 1), peak = math.Round(state.peak, 1), tick = math.Round(TICK * 1000, 1),
		limit = P.Setting("ac_lag_ms"), stage = state.stage, phys = state.phys and math.Round(state.phys, 1) or nil,
		ents = ents_, props = props, awake = awake, top = top, hist = history, acts = state.actions,
	})
	state.peak = 0
end)

-- staff can unfreeze what the anti-crash froze (after fixing the cause)
P.Receive("ac_unfreeze", { perm = "security", rate = 0.5 }, function(ply)
	local n = 0
	for e in pairs(locked) do
		if IsValid(e) then
			e.PraetorACLock = nil
			local phys = e:GetPhysicsObject()
			if IsValid(phys) and not phys:IsPenetrating() then phys:EnableMotion(true) phys:Wake() n = n + 1 end
		end
	end
	locked = setmetatable({}, { __mode = "k" })
	P.Log("security", "l_ac_unfreeze", { A = P.LogPly(ply), V = n }, { ply })
	P.Notify(ply, "n_ac_unfrozen", { V = n }, "ok")
end)
