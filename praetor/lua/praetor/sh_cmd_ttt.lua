-- Praetor: Trouble in Terrorist Town commands (TTT and TTT2).
--   !slaynr        slays a player at the start of the next round(s); works on
--                  players who already left (it waits for them)
--   !unslaynr      cancels it
--   !forcerole     traitor / detective / innocent, now or in the next round
--   !karma         shows or sets the karma
--   !revive        brings a dead player back during the round, where the body was
--   !forcespec / !unforcespec   spectator mode on / off (AFK players)
--   !credits       gives or takes equipment credits
--   !roundrestart  starts the round again
-- Role changes and credits are only told to staff who are not playing the
-- round, so the chat never gives a traitor away. A slain player becomes innocent
-- first, so the round never loses its traitor.
local P = Praetor
local C = P.AddCommand

function P.IsTTT() return engine.ActiveGamemode() == "terrortown" end

function P.TTTRound()
	return P.IsTTT() and GetRoundState ~= nil and ROUND_ACTIVE ~= nil and GetRoundState() == ROUND_ACTIVE
end

-- alive in a running round: no logs of this round and no ESP (setting ttt_fair)
function P.TTTLocked(ply)
	if P.Setting("ttt_fair") == false or not P.TTTRound() then return false end
	return IsValid(ply) and ply.IsTerror ~= nil and ply:IsTerror() and ply:Alive()
end

P.TTTRoles = { "traitor", "detective", "innocent" }
local ROLE_ALIAS = {
	t = "traitor", tr = "traitor", traitors = "traitor", traidor = "traitor",
	d = "detective", det = "detective", detetive = "detective",
	i = "innocent", inno = "innocent", inocente = "innocent",
}
local WHEN_ALIAS = { agora = "now", proxima = "next", ["próxima"] = "next", nextround = "next" }

-- server helpers (declared here so the commands below can see them)
local slays, saveSlays, syncSlay, corpseOf, refit, pushRoles, trade, roleId

if SERVER then
	-- pending slays by SteamID64; the key has a letter in front because JSON
	-- turns number-like keys into numbers (and a SteamID64 loses digits)
	function slays()
		if not P.SlayNR then P.SlayNR = P.DB.Get("ttt_slaynr", {}) end
		return P.SlayNR
	end
	function saveSlays() P.DB.Set("ttt_slaynr", slays()) end
	function syncSlay(sid)
		local p = P.BySID(sid)
		if not IsValid(p) then return end
		local e = slays()["s" .. sid]
		p:SetNW2Int("pr_slaynr", e and tonumber(e.n) or 0)
	end
	function P.SlayNRCount(sid)
		local e = slays()["s" .. tostring(sid)]
		return e and tonumber(e.n) or 0
	end

	hook.Add("PlayerInitialSpawn", "Praetor.TTTSlay", function(p)
		if not P.IsTTT() then return end
		timer.Simple(1, function() if IsValid(p) and not p:IsBot() then syncSlay(p:SteamID64()) end end)
	end)

	function roleId(name)
		if name == "traitor" then return ROLE_TRAITOR end
		if name == "detective" then return ROLE_DETECTIVE end
		return ROLE_INNOCENT
	end

	-- the body of a player (TTT and TTT2 mark it with the SteamID)
	function corpseOf(p)
		local sid, sid64 = p:SteamID(), p:SteamID64()
		for _, r in ipairs(ents.FindByClass("prop_ragdoll")) do
			if r.player_ragdoll and (r.sid == sid or r.sid64 == sid64 or r.sid == sid64) then return r end
		end
	end

	-- credits and the loadout of the new role
	function refit(p)
		if p.SetDefaultCredits then p:SetDefaultCredits() end
		if p:Alive() then hook.Call("PlayerLoadout", GAMEMODE, p) end
	end

	-- every client learns what it may know about the roles
	function pushRoles()
		if SendFullStateUpdate then SendFullStateUpdate() end
	end

	-- gives `p` the role `role` by trading with someone who has it, so the
	-- number of traitors and detectives stays the same (`keep` is never traded)
	function trade(p, role, keep)
		local mine = p:GetRole()
		if mine == role then return end
		local pool = {}
		for _, o in ipairs(player.GetAll()) do
			if o ~= p and o:IsTerror() and o:Alive() and o:GetRole() == role and not keep[o] then pool[#pool + 1] = o end
		end
		if #pool > 0 then
			local o = pool[math.random(#pool)]
			o:SetRole(mine)
			refit(o)
		end
		p:SetRole(role)
		refit(p)
	end

	-- the staff that may read a role: who ran the command and staff out of the round
	function P.TTTSecretTo(caller)
		local to = {}
		for _, p in ipairs(P.WithPerm("see_silent")) do
			if not P.TTTLocked(p) then to[#to + 1] = p end
		end
		if IsValid(caller) and not table.HasValue(to, caller) then to[#to + 1] = caller end
		return to
	end

	P.TTTNext = P.TTTNext or {} -- [player] = role name, for the next round only

	-- TTT keeps the spectator mode on the server only: the TAB and the buttons read this copy
	timer.Create("Praetor.TTTSpec", 2, 0, function()
		if not P.IsTTT() then timer.Remove("Praetor.TTTSpec") return end
		for _, p in ipairs(player.GetHumans()) do
			local on = p.GetForceSpec ~= nil and p:GetForceSpec() == true
			if p:GetNW2Bool("pr_fspec", false) ~= on then p:SetNW2Bool("pr_fspec", on) end
		end
	end)

	hook.Add("TTTPrepareRound", "Praetor.TTT", function() P.TTTRoundT = nil end)
	hook.Add("TTTEndRound", "Praetor.TTT", function() P.TTTRoundT = nil end)

	hook.Add("TTTBeginRound", "Praetor.TTT", function()
		P.TTTRoundT = os.time()
		local changed = false

		-- roles asked for this round
		local keep = {}
		for p in pairs(P.TTTNext) do
			if IsValid(p) and p:IsTerror() and p:Alive() then keep[p] = true end
		end
		for p, role in pairs(P.TTTNext) do
			if keep[p] then
				trade(p, roleId(role), keep)
				changed = true
			end
		end
		P.TTTNext = {}

		-- slays: the player is made innocent first so no traitor is lost (never
		-- by trading with another player who is about to be slain)
		local victims = {}
		for _, p in ipairs(player.GetAll()) do
			local key = "s" .. (p:SteamID64() or "")
			local e = slays()[key]
			if e and (tonumber(e.n) or 0) > 0 and p:IsTerror() and p:Alive() then
				keep[p] = true
				e.n = tonumber(e.n) - 1
				if e.n <= 0 then slays()[key] = nil end
				victims[#victims + 1] = { p, e.n, e.r }
			end
		end
		for _, v in ipairs(victims) do
			if v[1]:GetRole() ~= ROLE_INNOCENT then
				trade(v[1], ROLE_INNOCENT, keep)
				changed = true
			end
		end
		if changed then pushRoles() end
		if #victims == 0 then return end
		saveSlays()
		for _, v in ipairs(victims) do
			local p, left, reason = v[1], v[2], v[3]
			p:Kill()
			local body = corpseOf(p)
			if IsValid(body) then
				if CORPSE and CORPSE.SetFound then CORPSE.SetFound(body, true) end
				body:Remove()
			end
			p:SetNWBool("body_found", true)
			syncSlay(p:SteamID64())
			if P.Setting("ttt_slay_announce") ~= false then
				P.Echo(nil, left > 0 and "e_slaynr_done" or "e_slaynr_last", { T = { p }, V = math.max(0, left), V2 = reason or "" })
			end
			P.Log("round", "l_ttt_slain", { T = P.LogPly(p), V = math.max(0, left) }, { p })
		end
	end)
end

local function ttt() return P.IsTTT() end
local function named(who) return { IsValid(who.ply) and who.ply or who.name } end

C({ id = "slaynr", cat = "ttt", def = "moderator", aliases = { "slaynextround", "slayround", "slaynext" }, preset = true,
	args = {
		{ type = "offline", hint = "player / steamid" },
		{ type = "number", hint = "rounds", min = 1, max = 20, optional = true, default = 1, skippable = true },
		{ type = "text", hint = "reason", optional = true, default = "" },
	},
	run = function(caller, who, n, reason)
		if not ttt() then return "err_no_ttt" end
		local key = "s" .. who.sid
		local e = slays()[key] or { n = 0 }
		e.n = math.min(20, (tonumber(e.n) or 0) + n)
		if reason ~= "" then e.r = reason end
		e.by = IsValid(caller) and caller:Nick() or "Console"
		e.name = who.name
		slays()[key] = e
		saveSlays()
		syncSlay(who.sid)
		P.Echo(caller, reason ~= "" and "e_slaynr_r" or "e_slaynr", { T = named(who), V = e.n, V2 = reason })
	end })

C({ id = "unslaynr", cat = "ttt", def = "moderator", aliases = { "rslaynr", "cancelslaynr", "removeslaynr" },
	args = { { type = "offline", hint = "player / steamid" } },
	run = function(caller, who)
		if not ttt() then return "err_no_ttt" end
		local key = "s" .. who.sid
		if not slays()[key] then return "err_no_slaynr", { S = who.name } end
		slays()[key] = nil
		saveSlays()
		syncSlay(who.sid)
		P.Echo(caller, "e_unslaynr", { T = named(who) })
	end })

C({ id = "forcerole", cat = "ttt", def = "superadmin", aliases = { "force", "setrole" },
	args = {
		{ type = "player" },
		{ type = "choice", hint = "role", options = P.TTTRoles, alias = ROLE_ALIAS },
		{ type = "choice", hint = "when", options = { "now", "next" }, alias = WHEN_ALIAS, optional = true, default = "now" },
	},
	run = function(caller, t, role, when)
		if not ttt() then return "err_no_ttt" end
		-- outside a round (or when asked) it waits for the next one
		if when == "next" or not P.TTTRound() then
			for _, p in ipairs(t) do P.TTTNext[p] = role end
			P.Echo(caller, "e_forcerole_next", { T = t, V = "@role_" .. role }, P.TTTSecretTo(caller))
			return
		end
		local done = {}
		for _, p in ipairs(t) do
			if p:IsTerror() and p:Alive() then
				p:SetRole(roleId(role))
				refit(p)
				done[#done + 1] = p
			end
		end
		if #done == 0 then return "err_ttt_dead" end
		pushRoles()
		P.Echo(caller, "e_forcerole", { T = done, V = "@role_" .. role }, P.TTTSecretTo(caller))
	end })

C({ id = "karma", cat = "ttt", def = "admin", aliases = { "setkarma" },
	args = { { type = "player" }, { type = "number", hint = "amount", min = 0, max = 100000, optional = true } },
	run = function(caller, t, n)
		if not ttt() then return "err_no_ttt" end
		if not t[1].GetBaseKarma then return "err_no_ttt" end
		-- without a number: just shows it
		if n == nil then
			for _, p in ipairs(t) do
				P.Notify(caller, "n_karma", { S = p:Nick(), V = math.Round(p:GetBaseKarma()) }, "info")
			end
			return
		end
		local cv = GetConVar("ttt_karma_max")
		n = math.min(n, cv and cv:GetFloat() or 1000)
		for _, p in ipairs(t) do
			p:SetBaseKarma(n)
			if p.SetLiveKarma then p:SetLiveKarma(n) end
			if KARMA and KARMA.ApplyKarma then KARMA.ApplyKarma(p) end
		end
		P.Echo(caller, "e_karma", { T = t, V = n })
	end })

C({ id = "revive", cat = "ttt", def = "admin", aliases = { "tttrespawn", "rrespawn", "reviver" },
	args = {
		{ type = "player" },
		{ type = "choice", hint = "where", options = { "body", "spawn" }, alias = { corpo = "body", corpse = "body", spawnpoint = "spawn" }, optional = true, default = "body" },
	},
	run = function(caller, t, where)
		if not ttt() then return "err_no_ttt" end
		local done = {}
		for _, p in ipairs(t) do
			if not (p:IsTerror() and p:Alive()) then
				local body = corpseOf(p)
				local pos = IsValid(body) and body:GetPos() or nil
				if p.SetForceSpec then p:SetForceSpec(false) end
				if p.SpawnForRound then p:SpawnForRound(true) else p:Spawn() end
				if p:Alive() then
					-- standing on the floor under the body
					if where == "body" and pos then
						local tr = util.TraceHull({
							start = pos + Vector(0, 0, 24), endpos = pos - Vector(0, 0, 96),
							mins = p:OBBMins(), maxs = p:OBBMaxs(), filter = { p, body },
						})
						if not tr.StartSolid then p:SetPos(tr.HitPos) end
					end
					if IsValid(body) then body:Remove() end
					p:SetNWBool("body_found", false)
					done[#done + 1] = p
				end
			end
		end
		if #done == 0 then return "err_ttt_alive" end
		pushRoles()
		P.Echo(caller, "e_revive", { T = done })
	end })

-- the same as the "spectator mode" box of TTT's F1 menu, so the player's own
-- setting changes too (and they turn it off there when they are back)
C({ id = "forcespec", cat = "ttt", def = "moderator", aliases = { "fspec", "afkspec" },
	args = { { type = "player" } },
	run = function(caller, t)
		if not ttt() then return "err_no_ttt" end
		for _, p in ipairs(t) do
			p:ConCommand("ttt_spectator_mode 1")
			p:ConCommand("ttt_spectate 1")
		end
		P.Echo(caller, "e_forcespec", { T = t })
	end })

C({ id = "unforcespec", cat = "ttt", def = "moderator", aliases = { "unfspec", "specoffttt" },
	args = { { type = "player" } },
	run = function(caller, t)
		if not ttt() then return "err_no_ttt" end
		for _, p in ipairs(t) do
			p:ConCommand("ttt_spectator_mode 0")
			p:ConCommand("ttt_spectate 0")
		end
		P.Echo(caller, "e_unforcespec", { T = t })
	end })

C({ id = "credits", cat = "ttt", def = "superadmin", aliases = { "givecredits", "addcredits" },
	args = { { type = "player" }, { type = "number", hint = "amount", min = -100, max = 100, optional = true, default = 1 } },
	run = function(caller, t, n)
		if not ttt() then return "err_no_ttt" end
		for _, p in ipairs(t) do
			if p.SetCredits then p:SetCredits(math.max(0, (p:GetCredits() or 0) + n)) end
		end
		P.Echo(caller, "e_credits", { T = t, V = n }, P.TTTSecretTo(caller))
	end })

C({ id = "roundrestart", cat = "ttt", def = "admin", aliases = { "restartround", "tttrestart" },
	run = function(caller)
		if not ttt() then return "err_no_ttt" end
		game.ConsoleCommand("ttt_roundrestart\n")
		P.Echo(caller, "e_roundrestart", {})
	end })
