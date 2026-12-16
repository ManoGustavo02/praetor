-- Praetor: commands and automations made in game with blocks (no code).
-- A custom command is: when it runs (the trigger), who may run it, some rules (cooldown,
-- price, aliases) and a script: a list of blocks that run top to bottom.
--   triggers   cmd (players type !name), join, spawn, death, chat (a word in the chat),
--              timer (every n minutes)
--   actions    do something to the targets (health, weapons, messages, punishments...)
--   control    if { cond, body, els }   with a player condition the targets are split:
--                                       who passes runs `body`, the rest `els`
--              each { body }            once per target ({target} = that one)
--              repeat { n, body }       n times
--              targets { who, n, body } runs `body` with other targets (everyone, staff,
--                                       alive, a random player, the ones near...)
--              wait { n }, stop {}
--   variables  var_set / var_add keep a value while the script runs: {name} in any text
-- Text accepts placeholders: {caller} {target} {1} {2} {3}, {hp} {armor} {money} {job}
-- {rank} {steamid} {kills} {deaths} {ping} of the target, {count} {players} {map} {time}
-- {date} {rand:1-10} and the variables. The editor (cl_tab_custom.lua) can test a script
-- before saving: it runs on whoever tests it and gets back which blocks ran.
local P = Praetor

P.CustomDefs = P.CustomDefs or {}

local ARG_TYPES = { player = true, number = true, text = true, duration = true }
local TRIGGERS = { cmd = true, join = true, spawn = true, death = true, chat = true, timer = true }
local MAX_BLOCKS, MAX_DEPTH, MAX_OPS = 120, 5, 800
P.CustomMax = MAX_BLOCKS

local FX = { explosion = "Explosion", sparks = "ManhackSparks", magic = "inflator_magic", pop = "balloon_pop", energy = "cball_explode", dispel = "VortDispel" }
local WHO = { all = true, alive = true, dead = true, staff = true, others = true, random = true, near = true, caller = true }

-- block -> parameter rules
local ACTIONS = {
	-- messages
	msg_all = { text = 200, color = true }, msg_target = { text = 200, color = true }, msg_caller = { text = 200, color = true },
	msg_staff = { text = 200, color = true }, announce = { text = 200 }, toast = { text = 120 }, center = { text = 80 },
	sound = { path = true }, sound_all = { path = true },
	-- player
	hp = { n = { 1, 100000 } }, heal = { n = { 1, 100000 } }, damage = { n = { 1, 100000 } }, armor = { n = { 0, 100000 } },
	give = { class = true }, ammo = { n = { 1, 9999 }, int = true }, strip = {}, strip_one = { class = true },
	respawn = {}, slay = {}, freeze = { on = true }, god = { on = true }, cloak = { on = true }, noclip = { on = true },
	ignite = { n = { 1, 300 } }, extinguish = {}, launch = { n = { 100, 5000 } }, slap = { n = { 0, 1000 }, int = true },
	speed = { n = { 0.1, 10 } }, jump = { n = { 0, 2000 }, int = true }, gravity = { n = { 0, 5 } }, scale = { n = { 0.2, 4 } },
	model = { mdl = true }, color = { color = true },
	-- screen and world
	flash = { color = true, n = { 0.1, 10 } }, shake = { n = { 1, 30 } }, effect = { fx = true },
	-- movement
	bring = {}, ["goto"] = {}, ["return"] = {}, tp_pos = { pos = true },
	-- punishment
	kick = { text = 200 }, ban = { min = true, text = 200 }, jail = { min = true }, mute = { min = true },
	-- DarkRP
	setjob = { job = true }, money = { n = { -1e9, 1e9 } }, wanted = { text = 100 }, unwanted = {},
	arrest = { min = true }, unarrest = {}, license = { on = true },
	-- variables
	var_set = { var = true, text = 120 }, var_add = { var = true, text = 60 },
	-- advanced
	run = { text = 250 }, console = { text = 250 }, log = { text = 200 }, discord = { text = 300 },
	call = { cmd = true }, -- runs the blocks of another custom command, with the same targets
	-- control
	wait = { n = { 0.1, 60 } },
	["if"] = { cond = true, body = true, els = true },
	each = { body = true },
	["repeat"] = { n = { 1, 20 }, int = true, body = true },
	targets = { who = true, n = { 1, 5000 }, body = true },
	stop = {},
}
P.CustomActions = ACTIONS

-- conditions of the "if" block (all but chance / arg_set look at each target)
local CONDS = {
	alive = {}, dead = {}, staff = {}, is_caller = {}, is_bot = {}, noclip = {}, vehicle = {}, duty = {}, afk = {},
	rank = { rank = true },
	hp_below = { n = { 1, 100000 } }, armor_below = { n = { 0, 100000 } },
	money_atleast = { n = { 0, 1e12 } }, job = { job = true }, wanted = {}, arrested = {},
	has_weapon = { class = true }, near = { n = { 10, 10000 } },
	compare = { compare = true },
	chance = { n = { 1, 100 } }, arg_set = { i = true },
}
local GLOBAL_COND = { chance = true, arg_set = true }
local OPS = { eq = true, ne = true, gt = true, lt = true, ge = true, le = true, has = true }
P.CustomConds = CONDS

local function cleanClass(v) return tostring(v or ""):lower():match("^[%w_%-%.]+$") end
local function cleanVar(v) return tostring(v or ""):lower():match("^[%a_][%w_]*$") and tostring(v):lower():sub(1, 16) or nil end

local function cleanCond(c)
	if not istable(c) or not CONDS[c.k] then return { k = "alive" } end
	local rule = CONDS[c.k]
	local out = { k = c.k, neg = c.neg == true or nil }
	if rule.n then out.n = math.Clamp(tonumber(c.n) or rule.n[1], rule.n[1], rule.n[2]) end
	if rule.i then out.i = math.Clamp(math.floor(tonumber(c.i) or 1), 1, 3) end
	if rule.rank then out.rank = (isstring(c.rank) and P.Ranks[c.rank]) and c.rank or "user" end
	if rule.job then out.job = P.Str(c.job or "", 40) end
	if rule.class then out.class = cleanClass(c.class) or "weapon_crowbar" end
	if rule.compare then
		out.a, out.b = P.Str(c.a or "", 60), P.Str(c.b or "", 60)
		out.op = OPS[c.op] and c.op or "eq"
	end
	return out
end

-- true when a script (or any block inside it) uses the server console
local function hasConsole(list)
	for _, a in ipairs(list or {}) do
		if a.t == "console" or hasConsole(a.body) or hasConsole(a.els) then return true end
	end
	return false
end
P.CustomHasConsole = hasConsole

local cleanList

local function cleanAction(a, owner, depth, count)
	if not istable(a) or not ACTIONS[a.t] then return nil end
	local rule = ACTIONS[a.t]
	if a.t == "console" and not owner then return nil, "err_owner_only" end
	-- a command that calls another one with the console must be saved by an owner too
	if a.t == "call" and not owner and P.CustomDefs[tostring(a.cmd or "")] and hasConsole(P.CustomDefs[tostring(a.cmd)].actions) then return nil, "err_owner_only" end
	local out = { t = a.t }
	if rule.text then out.text = P.Str(a.text, rule.text) end
	if rule.color then out.c = P.ColorTable(P.ReadColor(a.c, Color(232, 194, 122))) end
	if rule.n then
		out.n = math.Clamp(tonumber(a.n) or rule.n[1], rule.n[1], rule.n[2])
		if rule.int then out.n = math.floor(out.n) end
	end
	if rule.on then out.on = a.on ~= false end
	if rule.class then out.class = cleanClass(a.class) or "weapon_crowbar" end
	if rule.mdl then out.mdl = tostring(a.mdl or ""):lower():gsub("\\", "/"):match("^[%w_%-%./]+%.mdl$") or "" end
	if rule.path then out.path = tostring(a.path or ""):lower():gsub("\\", "/"):match("^[%w_%-%./]+%.[mwo][pag][3vg]$") or "" end
	if rule.min then out.min = math.Clamp(math.floor(tonumber(a.min) or 0), 0, 5256000) end
	if rule.job then out.job = P.Str(a.job, 40) end
	if rule.fx then out.fx = FX[a.fx] and a.fx or "sparks" end
	if rule.var then out.var = cleanVar(a.var) or "x" end
	if rule.cmd then out.cmd = tostring(a.cmd or ""):lower():match("^[%w_]+$") or "" end
	if rule.who then out.who = WHO[a.who] and a.who or "all" end
	if rule.pos then
		local p = istable(a.pos) and a.pos or {}
		out.pos = { math.Clamp(tonumber(p[1]) or 0, -32768, 32768), math.Clamp(tonumber(p[2]) or 0, -32768, 32768), math.Clamp(tonumber(p[3]) or 0, -32768, 32768) }
	end
	if rule.cond then out.cond = cleanCond(a.cond) end
	if rule.body then
		if depth >= MAX_DEPTH then return nil, "err_cu_depth" end
		local body, err = cleanList(a.body, owner, depth + 1, count)
		if err then return nil, err end
		out.body = body
	end
	if rule.els then
		local els, err = cleanList(a.els, owner, depth + 1, count)
		if err then return nil, err end
		if #els > 0 then out.els = els end
	end
	return out
end

cleanList = function(list, owner, depth, count)
	local out = {}
	if not istable(list) then return out end
	for i = 1, #list do
		count.n = count.n + 1
		if count.n > MAX_BLOCKS then return nil, "err_cu_big" end
		local act, err = cleanAction(list[i], owner, depth, count)
		if err then return nil, err end
		if act then out[#out + 1] = act end
	end
	return out
end


function P.CleanCustom(d, owner)
	if not istable(d) then return nil, "err_internal" end
	local id = tostring(d.id or ""):lower():gsub("[^%w_]", "")
	if #id < 2 or #id > 24 then return nil, "err_cmd_name" end
	local existing = P.Commands[id]
	if existing and not existing.custom then return nil, "err_cmd_exists" end
	local tr = istable(d.trigger) and d.trigger or {}
	local out = {
		id = id,
		help = P.Str(d.help or "", 120),
		def = P.Ranks[d.def] and d.def or "superadmin",
		icon = isstring(d.icon) and d.icon:match("^[%w_]+$") and #d.icon <= 32 and d.icon or "wrench",
		col = istable(d.col) and P.ColorTable(P.ReadColor(d.col, Color(142, 98, 255))) or nil,
		args = {},
		silent = d.silent == true,
		enabled = d.enabled ~= false,
		trigger = { k = TRIGGERS[tr.k] and tr.k or "cmd" },
		cooldown = math.Clamp(math.floor(tonumber(d.cooldown) or 0), 0, 86400),
		gcooldown = math.Clamp(math.floor(tonumber(d.gcooldown) or 0), 0, 86400),
		cost = math.Clamp(math.floor(tonumber(d.cost) or 0), 0, 1e9),
		alive = d.alive == true or nil,
		aliases = {},
	}
	if out.trigger.k == "timer" then out.trigger.n = math.Clamp(math.floor(tonumber(tr.n) or 10), 1, 1440) end
	if out.trigger.k == "chat" then
		out.trigger.word = P.Trim(P.Str(tr.word or "", 40)):lower()
		if out.trigger.word == "" then return nil, "err_cu_word" end
	end
	if out.trigger.k == "cmd" then
		for _, al in ipairs(istable(d.aliases) and d.aliases or {}) do
			local a = tostring(al):lower():gsub("[^%w_]", "")
			if #a >= 2 and #a <= 24 and a ~= id and #out.aliases < 3 and not (P.Commands[a] and not P.Commands[a].custom) then out.aliases[#out.aliases + 1] = a end
		end
		for i = 1, math.min(#(d.args or {}), 3) do
			local a = d.args[i]
			if istable(a) and ARG_TYPES[a.type] then
				out.args[#out.args + 1] = { type = a.type, hint = P.Str(a.hint or a.type, 20), optional = a.optional == true, default = a.type == "number" and (tonumber(a.default) or 0) or (a.type == "duration" and (tonumber(a.default) or 0)) or (a.type == "text" and P.Str(a.default or "", 100)) or nil }
			end
		end
	end
	local count = { n = 0 }
	local actions, err = cleanList(d.actions, owner, 1, count)
	if err then return nil, err end
	if count.n == 0 or #actions == 0 then return nil, "err_cmd_empty" end
	out.actions = actions
	out.blocks = count.n
	-- the workspace of the editor: where the start block is and the loose stacks (pieces
	-- that are not connected to it: kept for later, they never run)
	local lay = istable(d.layout) and d.layout or {}
	out.layout = { x = math.Clamp(tonumber(lay.x) or 40, -20000, 20000), y = math.Clamp(tonumber(lay.y) or 40, -20000, 20000), loose = {} }
	local spare = { n = 0 }
	for _, st in ipairs(istable(lay.loose) and lay.loose or {}) do
		if #out.layout.loose >= 30 then break end
		if istable(st) then
			local list, lerr = cleanList(st.actions, owner, 1, spare)
			if lerr == "err_cu_big" then break end
			if lerr then return nil, lerr end
			if spare.n > MAX_BLOCKS then break end
			if list and #list > 0 then
				out.layout.loose[#out.layout.loose + 1] = { x = math.Clamp(tonumber(st.x) or 0, -20000, 20000), y = math.Clamp(tonumber(st.y) or 0, -20000, 20000), actions = list }
			end
		end
	end
	return out
end

-- ------------------------------------------------------------------ text

local function money(v) return DarkRP and DarkRP.formatMoney and DarkRP.formatMoney(v) or tostring(v) end

local function fill(text, ctx, target)
	local vals = ctx.vals
	return (tostring(text or ""):gsub("{([%w_:%-]+)}", function(k)
		local key = k:lower()
		if key == "caller" then return P.NameOf(ctx.caller) end
		if key == "target" then return IsValid(target) and target:Nick() or "" end
		local n = tonumber(key)
		if n then
			local v = vals[n]
			if istable(v) then
				local names = {}
				for _, p in ipairs(v) do if IsValid(p) then names[#names + 1] = p:Nick() end end
				return table.concat(names, ", ")
			end
			return v ~= nil and tostring(v) or ""
		end
		local a, b = key:match("^rand:(%-?%d+)%-(%-?%d+)$")
		if a then a, b = tonumber(a), tonumber(b) return tostring(math.random(math.min(a, b), math.max(a, b))) end
		if key == "count" then return tostring(#(ctx.targets or {})) end
		if key == "players" then return tostring(player.GetCount()) end
		if key == "map" then return game.GetMap() end
		if key == "time" then return os.date("%H:%M") end
		if key == "date" then return os.date("%d/%m/%Y") end
		if IsValid(target) then
			if key == "hp" then return tostring(target:Health()) end
			if key == "armor" then return tostring(target:Armor()) end
			if key == "kills" then return tostring(target:Frags()) end
			if key == "deaths" then return tostring(target:Deaths()) end
			if key == "ping" then return tostring(target:Ping()) end
			if key == "steamid" then return target:SteamID() or "" end
			if key == "rank" then local r = P.RankOf(target) return r and (r.display or r.name) or target:GetUserGroup() end
			if key == "money" then return money(target.getDarkRPVar and target:getDarkRPVar("money") or 0) end
			if key == "job" then return target.getDarkRPVar and target:getDarkRPVar("job") or team.GetName(target:Team()) end
		end
		local v = ctx.vars[key]
		if v ~= nil then return tostring(v) end
	end))
end

local function num(v) return tonumber(v) end

-- ------------------------------------------------------------------ actions

local function runAction(a, ctx, targets)
	local t, caller = a.t, ctx.caller
	local first = targets[1]
	local function txt(p) return fill(a.text, ctx, p or first) end
	local col = P.ReadColor(a.c, P.Col.bronzeL)
	if t == "msg_all" then P.ChatTo(nil, col, txt()) return end
	if t == "msg_caller" then if IsValid(caller) then P.ChatTo(caller, col, txt()) end return end
	if t == "msg_staff" then for _, p in ipairs(player.GetAll()) do if P.IsStaff(p) then P.ChatTo(p, col, txt()) end end return end
	if t == "announce" then P.Send(nil, "announce", { t = txt(), n = P.NameOf(caller) }) return end
	if t == "sound_all" then if a.path ~= "" then P.Send(nil, "custom_fx", { k = "sound", p = a.path }) end return end
	if t == "var_set" then
		local v = txt()
		ctx.vars[a.var] = num(v) or v
		return
	end
	if t == "var_add" then ctx.vars[a.var] = (num(ctx.vars[a.var]) or 0) + (num(txt()) or 0) return end
	if t == "log" then P.Log("settings", "l_custom_log", { A = IsValid(caller) and P.LogPly(caller) or nil, V = ctx.id, V2 = txt() }, { caller }) return end
	if t == "discord" then
		if P.WebhookPost and P.Setting("webhook_url") ~= "" then
			P.WebhookPost({ { title = "!" .. ctx.id, description = txt(), color = 0x8e62ff } })
		end
		return
	end
	if t == "run" then
		if ctx.depth > 3 then return end
		ctx.depth = ctx.depth + 1
		P.RunLine(caller, txt(), true)
		ctx.depth = ctx.depth - 1
		return
	end
	if t == "console" then
		local line = txt()
		local first = (P.SplitArgs(line)[1] or ""):lower()
		if first == "praetor_owner" or first == "rcon_password" or first == "lua_run" then return end
		game.ConsoleCommand(line .. "\n")
		return
	end

	for _, p in ipairs(targets) do
		if IsValid(p) then
			if t == "msg_target" then P.ChatTo(p, col, txt(p))
			elseif t == "toast" then P.Send(p, "custom_fx", { k = "toast", t = txt(p), id = ctx.id })
			elseif t == "center" then P.Send(p, "custom_fx", { k = "center", t = txt(p) })
			elseif t == "hp" then if a.n > p:GetMaxHealth() then p:SetMaxHealth(a.n) end p:SetHealth(a.n)
			elseif t == "heal" then p:SetHealth(math.min(math.max(p:GetMaxHealth(), p:Health()), p:Health() + a.n))
			elseif t == "damage" then p:TakeDamage(a.n, IsValid(caller) and caller or game.GetWorld())
			elseif t == "armor" then p:SetArmor(a.n)
			elseif t == "give" then p:Give(a.class)
			elseif t == "ammo" then
				local w = p:GetActiveWeapon()
				if IsValid(w) and w:GetPrimaryAmmoType() >= 0 then p:GiveAmmo(a.n, w:GetPrimaryAmmoType(), true) end
			elseif t == "strip" then p:StripWeapons()
			elseif t == "strip_one" then p:StripWeapon(a.class)
			elseif t == "slay" then if p:Alive() then p:Kill() end
			elseif t == "respawn" then p:Spawn()
			elseif t == "freeze" then P.Freeze(p, a.on)
			elseif t == "god" then P.SetGod(p, a.on)
			elseif t == "cloak" then P.SetCloak(p, a.on)
			elseif t == "noclip" then p:SetMoveType(a.on and MOVETYPE_NOCLIP or MOVETYPE_WALK)
			elseif t == "ignite" then p:Ignite(a.n)
			elseif t == "extinguish" then p:Extinguish()
			elseif t == "launch" then p:SetVelocity(Vector(0, 0, a.n))
			elseif t == "slap" then
				if a.n > 0 then p:TakeDamage(a.n, IsValid(caller) and caller or game.GetWorld()) end
				p:SetVelocity(Vector(math.random(-300, 300), math.random(-300, 300), math.random(200, 400)))
				p:EmitSound("physics/body/body_medium_impact_hard" .. math.random(1, 6) .. ".wav")
			elseif t == "speed" then P.SetSpeed(p, a.n)
			elseif t == "jump" then p:SetJumpPower(a.n)
			elseif t == "gravity" then p:SetGravity(a.n)
			elseif t == "scale" then P.SetScale(p, a.n)
			elseif t == "model" and a.mdl ~= "" and util.IsValidModel(a.mdl) then p:SetModel(a.mdl)
			elseif t == "color" then p:SetColor(Color(col.r, col.g, col.b, p:GetColor().a))
			elseif t == "flash" then p:ScreenFade(SCREENFADE.IN, Color(col.r, col.g, col.b, 200), a.n, 0)
			elseif t == "shake" then util.ScreenShake(p:GetPos(), a.n, 40, 1.5, 120)
			elseif t == "effect" then
				local ed = EffectData()
				ed:SetOrigin(p:WorldSpaceCenter())
				ed:SetMagnitude(1)
				ed:SetScale(1)
				util.Effect(FX[a.fx] or "ManhackSparks", ed, true, true)
			elseif t == "sound" and a.path ~= "" then p:EmitSound(a.path)
			elseif t == "bring" and IsValid(caller) and p ~= caller then
				local pos = P.FindSpot(caller, p)
				if pos then P.SaveReturn(p) p:SetPos(pos) end
			elseif t == "goto" and IsValid(caller) and p ~= caller then
				local pos = P.FindSpot(p, caller)
				if pos then P.SaveReturn(caller) caller:SetPos(pos) end
			elseif t == "return" then P.DoReturn(p)
			elseif t == "tp_pos" then P.SaveReturn(p) p:SetPos(Vector(a.pos[1], a.pos[2], a.pos[3]))
			elseif t == "kick" and P.CanTarget(caller, p) then p:Kick(txt(p))
			elseif t == "ban" and P.CanTarget(caller, p) and P.CheckBanLimit(caller, a.min) then
				P.AddBan(p:SteamID64(), p:Nick(), a.min, txt(p), caller)
			elseif t == "jail" then P.Jail(p, a.min, caller)
			elseif t == "mute" then P.SetMute(p, a.min, caller)
			elseif P.IsDarkRP() then
				if t == "setjob" then
					local _, idx = P.JobByCommand(a.job)
					if idx then p:changeTeam(idx, true, true) end
				elseif t == "money" then p:addMoney(a.n)
				elseif t == "wanted" and p.wanted then p:wanted(IsValid(caller) and caller or nil, txt(p) ~= "" and txt(p) or "!" .. ctx.id)
				elseif t == "unwanted" and p.unWanted then p:unWanted(IsValid(caller) and caller or nil)
				elseif t == "arrest" and p.arrest then p:arrest(a.min > 0 and a.min * 60 or nil, IsValid(caller) and caller or nil)
				elseif t == "unarrest" and p.unArrest then p:unArrest(IsValid(caller) and caller or nil)
				elseif t == "license" then p:setDarkRPVar("HasGunlicense", a.on or nil)
				end
			end
		end
	end
end

local function compare(a, op, b)
	local x, y = tonumber(a), tonumber(b)
	if op == "has" then return tostring(a):lower():find(tostring(b):lower(), 1, true) ~= nil end
	if x and y then a, b = x, y else a, b = tostring(a):lower(), tostring(b):lower() end
	if op == "eq" then return a == b end
	if op == "ne" then return a ~= b end
	if type(a) ~= type(b) then return false end
	if op == "gt" then return a > b end
	if op == "lt" then return a < b end
	if op == "ge" then return a >= b end
	if op == "le" then return a <= b end
	return false
end

local function condPasses(c, ctx, p)
	local k, r = c.k, false
	local caller = ctx.caller
	if k == "chance" then r = math.random(1, 100) <= (c.n or 50)
	elseif k == "arg_set" then
		local v = ctx.vals[c.i or 1]
		r = v ~= nil and v ~= "" and not (istable(v) and #v == 0)
	elseif k == "compare" then r = compare(fill(c.a, ctx, p), c.op, fill(c.b, ctx, p))
	elseif IsValid(p) then
		if k == "alive" then r = p:Alive()
		elseif k == "dead" then r = not p:Alive()
		elseif k == "staff" then r = P.IsStaff(p)
		elseif k == "is_caller" then r = p == caller
		elseif k == "is_bot" then r = p:IsBot()
		elseif k == "noclip" then r = p:GetMoveType() == MOVETYPE_NOCLIP
		elseif k == "vehicle" then r = p:InVehicle()
		elseif k == "duty" then r = P.OnDuty(p)
		elseif k == "afk" then r = P.IsAFK(p)
		elseif k == "rank" then
			local rk = P.Ranks[c.rank or "user"]
			r = P.Authority(p) >= (rk and rk.immunity or 0)
		elseif k == "hp_below" then r = p:Health() < c.n
		elseif k == "armor_below" then r = p:Armor() < c.n
		elseif k == "has_weapon" then r = p:HasWeapon(c.class or "")
		elseif k == "near" then r = IsValid(caller) and p:GetPos():DistToSqr(caller:GetPos()) <= c.n * c.n
		elseif P.IsDarkRP() and p.getDarkRPVar then
			if k == "money_atleast" then r = (tonumber(p:getDarkRPVar("money")) or 0) >= c.n
			elseif k == "wanted" then r = p:getDarkRPVar("wanted") == true
			elseif k == "arrested" then r = p:getDarkRPVar("Arrested") == true
			elseif k == "job" then
				local _, idx = P.JobByCommand(c.job)
				r = idx ~= nil and p:Team() == idx
			end
		end
	end
	if c.neg then r = not r end
	return r == true
end

-- the players a "targets" block picks
local function pick(a, ctx)
	local all, out = player.GetAll(), {}
	local caller = ctx.caller
	local w = a.who
	if w == "caller" then return IsValid(caller) and { caller } or {} end
	if w == "random" then
		local alive = {}
		for _, p in ipairs(all) do if p:Alive() then alive[#alive + 1] = p end end
		for _ = 1, math.min(a.n or 1, #alive) do out[#out + 1] = table.remove(alive, math.random(#alive)) end
		return out
	end
	for _, p in ipairs(all) do
		local ok = w == "all"
			or (w == "alive" and p:Alive()) or (w == "dead" and not p:Alive())
			or (w == "staff" and P.IsStaff(p)) or (w == "others" and p ~= caller)
			or (w == "near" and IsValid(caller) and p ~= caller and p:GetPos():DistToSqr(caller:GetPos()) <= (a.n or 300) ^ 2)
		if ok then out[#out + 1] = p end
	end
	return out
end

-- ------------------------------------------------------------------ running

-- walks a list of blocks; runs inside a coroutine so "wait" can pause anywhere.
-- `path` names each block for the test trace ("2", "2.b1", "2.e3")
local function execList(list, ctx, targets, path)
	for i, a in ipairs(list or {}) do
		if ctx.stop then return end
		ctx.ops = ctx.ops + 1
		if ctx.ops > MAX_OPS then ctx.stop = true return end
		local here = path and (path .. i) or tostring(i)
		local t = a.t
		local function mark(r, extra) if ctx.trace and #ctx.trace < 300 then ctx.trace[#ctx.trace + 1] = { p = here, r = r, x = extra } end end
		if t == "wait" then
			mark(true)
			coroutine.yield(a.n)
		elseif t == "stop" then
			mark(true)
			ctx.stop = true
			return
		elseif t == "if" then
			local c = a.cond or { k = "alive" }
			if GLOBAL_COND[c.k] then
				local ok = condPasses(c, ctx, targets[1])
				mark(ok)
				if ok then execList(a.body, ctx, targets, here .. ".b") else execList(a.els, ctx, targets, here .. ".e") end
			else
				local yes, no = {}, {}
				for _, p in ipairs(targets) do
					if condPasses(c, ctx, p) then yes[#yes + 1] = p else no[#no + 1] = p end
				end
				mark(#yes > 0, #yes .. "/" .. #targets)
				if #yes > 0 then execList(a.body, ctx, yes, here .. ".b") end
				if #no > 0 and a.els then execList(a.els, ctx, no, here .. ".e") end
			end
		elseif t == "each" then
			mark(#targets > 0, tostring(#targets))
			for _, p in ipairs(targets) do
				if ctx.stop then return end
				if IsValid(p) then execList(a.body, ctx, { p }, here .. ".b") end
			end
		elseif t == "repeat" then
			mark(true)
			for _ = 1, a.n or 1 do
				if ctx.stop then return end
				execList(a.body, ctx, targets, here .. ".b")
			end
		elseif t == "call" then
			-- another command, as if its blocks were here (at most 4 inside each other)
			local other = P.CustomDefs[a.cmd or ""]
			local ok = other ~= nil and (ctx.calls or 0) < 4
			mark(ok)
			if ok then
				ctx.calls = (ctx.calls or 0) + 1
				execList(other.actions, ctx, targets, here .. ".c")
				ctx.calls = ctx.calls - 1
			end
		elseif t == "targets" then
			local list2 = pick(a, ctx)
			mark(#list2 > 0, tostring(#list2))
			local old = ctx.targets
			ctx.targets = list2
			if #list2 > 0 then execList(a.body, ctx, list2, here .. ".b") end
			ctx.targets = old
		else
			local ok, err = pcall(runAction, a, ctx, targets)
			mark(ok, not ok and tostring(err):sub(1, 120) or nil)
			if not ok then MsgC(Color(220, 80, 80), "[Praetor] custom command ", ctx.id, ": ", tostring(err), "\n") end
		end
	end
end

-- done(trace) is called when the script ends (or after 20 s, for long waits)
local function runScript(d, caller, targets, vals, done)
	local ctx = { id = d.id, caller = caller, vals = vals or {}, vars = {}, ops = 0, depth = 0, targets = targets, trace = done and {} or nil }
	local co = coroutine.create(function() execList(d.actions, ctx, targets) end)
	local finished = false
	local function finish()
		if finished then return end
		finished = true
		if done then done(ctx.trace) end
	end
	if done then timer.Simple(20, finish) end
	local function resume()
		local ok, wait = coroutine.resume(co)
		if not ok then
			MsgC(Color(220, 80, 80), "[Praetor] custom command ", d.id, ": ", tostring(wait), "\n")
			finish()
			return
		end
		if coroutine.status(co) ~= "dead" then timer.Simple(tonumber(wait) or 0.1, resume) else finish() end
	end
	resume()
end

-- the rules before running: cooldown (per player and for everyone), price, alive
local function allowed(d, ply, quiet)
	local now = CurTime()
	d.used = d.used or {}
	if d.gcooldown > 0 and (d.usedAll or 0) > now then
		if not quiet and IsValid(ply) then P.Notify(ply, "err_cu_cooldown", { V = math.ceil(d.usedAll - now) }) end
		return false
	end
	if IsValid(ply) then
		local sid = ply:SteamID64() or "?"
		if d.cooldown > 0 and (d.used[sid] or 0) > now then
			if not quiet then P.Notify(ply, "err_cu_cooldown", { V = math.ceil(d.used[sid] - now) }) end
			return false
		end
		if d.alive and not ply:Alive() then
			if not quiet then P.Notify(ply, "err_cu_alive") end
			return false
		end
		if d.cost > 0 and P.IsDarkRP() and ply.canAfford then
			if not ply:canAfford(d.cost) then
				if not quiet then P.Notify(ply, "err_cu_cost", { V = money(d.cost) }) end
				return false
			end
			ply:addMoney(-d.cost)
		end
		if d.cooldown > 0 then d.used[sid] = now + d.cooldown end
	end
	if d.gcooldown > 0 then d.usedAll = now + d.gcooldown end
	return true
end

-- who an automation runs for: the rank of the def and the ranks that inherit it
local function rankOk(d, ply)
	if d.def == "user" or P.IsOwner(ply) then return true end
	return P.Inherits and P.Inherits(ply:GetUserGroup(), d.def) or false
end

local function unregister(id)
	if P.Commands[id] and P.Commands[id].custom then P.RemoveCommand(id) end
	timer.Remove("Praetor.CustomTimer." .. id)
end

local function register(d)
	unregister(d.id)
	if not d.enabled then return end
	local k = d.trigger.k
	if k == "cmd" then
		local def = {
			id = d.id, cat = "custom", def = d.def, custom = true, helpText = d.help, icon = d.icon,
			args = table.Copy(d.args), aliases = d.aliases,
			run = function(caller, ...)
				if not allowed(d, caller) then return end
				local vals = { ... }
				local targets = (d.args[1] and d.args[1].type == "player" and istable(vals[1])) and vals[1] or { caller }
				runScript(d, caller, targets, vals)
				if not d.silent then
					P.Echo(caller, "e_custom", { V = d.id, T = (d.args[1] and d.args[1].type == "player") and targets or nil })
				end
			end,
		}
		P.AddCommand(def)
		if P.Perms[d.id] then P.Perms[d.id].def = d.def end
	elseif k == "timer" then
		timer.Create("Praetor.CustomTimer." .. d.id, d.trigger.n * 60, 0, function()
			if not P.CustomDefs[d.id] or not allowed(d, nil, true) then return end
			runScript(d, nil, player.GetAll(), {})
		end)
	end
end

-- the automations: the player of the event is who used it and the target
local function fire(kind, ply, vals, extra)
	if not IsValid(ply) then return end
	for _, d in pairs(P.CustomDefs) do
		if d.enabled and d.trigger.k == kind and (not extra or extra(d)) and rankOk(d, ply) and allowed(d, ply, true) then
			runScript(d, ply, { ply }, vals or {})
		end
	end
end
hook.Add("PlayerInitialSpawn", "Praetor.CustomAuto", function(ply)
	timer.Simple(3, function() fire("join", ply) end)
end)
hook.Add("PlayerSpawn", "Praetor.CustomAuto", function(ply)
	timer.Simple(0, function() if IsValid(ply) and ply:Alive() then fire("spawn", ply) end end)
end)
hook.Add("PlayerDeath", "Praetor.CustomAuto", function(ply, _, attacker)
	local by = IsValid(attacker) and attacker:IsPlayer() and attacker ~= ply and attacker:Nick() or ""
	fire("death", ply, { by })
end)
hook.Add("PlayerSay", "Praetor.CustomAuto", function(ply, text)
	local low = tostring(text or ""):lower()
	fire("chat", ply, { text }, function(d) return low:find(d.trigger.word, 1, true) ~= nil end)
end)

function P.LoadCustom()
	for id in pairs(P.CustomDefs) do unregister(id) end
	P.CustomDefs = {}
	for _, d in ipairs(P.DB.Get("customcmds", {})) do
		local c = P.CleanCustom(d, true)
		if c then
			P.CustomDefs[c.id] = c
			register(c)
		end
	end
end

local function save()
	local list = {}
	for _, d in pairs(P.CustomDefs) do
		local c = table.Copy(d)
		c.used, c.usedAll = nil, nil
		list[#list + 1] = c
	end
	P.DB.Set("customcmds", list)
end

local function listFor()
	local list = {}
	for _, d in pairs(P.CustomDefs) do
		local c = table.Copy(d)
		c.used, c.usedAll = nil, nil
		list[#list + 1] = c
	end
	return list
end

P.Receive("custom_list", { perm = "manage_commands", rate = 3 }, function(ply)
	P.Send(ply, "custom_list", { list = listFor() })
end)

P.Receive("custom_save", { perm = "manage_commands", rate = 1, max = 65536 }, function(ply, data)
	local d, err = P.CleanCustom(data.d, P.IsOwner(ply))
	if not d then P.Notify(ply, err or "err_internal") return end
	-- editing a command that has a console block needs an owner too
	local old = P.CustomDefs[d.id]
	if old and not P.IsOwner(ply) and hasConsole(old.actions) then P.Notify(ply, "err_owner_only") return end
	if not P.CanManageRank(ply, d.def) and d.def ~= "user" then P.Notify(ply, "err_rank_authority") return end
	-- renaming: the editor sends the old name, which is removed
	local was = isstring(data.was) and data.was or nil
	-- a new command (or a rename) must not overwrite another custom command
	if old and was ~= d.id then P.Notify(ply, "err_cu_taken", { S = d.id }) return end
	if was and was ~= d.id and P.CustomDefs[was] then
		if hasConsole(P.CustomDefs[was].actions) and not P.IsOwner(ply) then P.Notify(ply, "err_owner_only") return end
		unregister(was)
		P.CustomDefs[was] = nil
	end
	P.CustomDefs[d.id] = d
	register(d)
	save()
	P.Log("settings", "l_custom_save", { A = P.LogPly(ply), V = d.id }, { ply })
	P.SyncAll()
	P.Notify(ply, "ok_saved", nil, "ok")
	P.Send(ply, "custom_saved", { id = d.id })
	P.Send(ply, "custom_list", { list = listFor() })
end)

-- on / off without opening the editor
P.Receive("custom_toggle", { perm = "manage_commands", rate = 3 }, function(ply, data)
	local d = P.CustomDefs[isstring(data.id) and data.id or ""]
	if not d then return end
	if hasConsole(d.actions) and not P.IsOwner(ply) then P.Notify(ply, "err_owner_only") return end
	d.enabled = data.on == true
	register(d)
	save()
	P.SyncAll()
	P.Send(ply, "custom_list", { list = listFor() })
end)

P.Receive("custom_delete", { perm = "manage_commands", rate = 2 }, function(ply, data)
	local id = isstring(data.id) and data.id or ""
	local d = P.CustomDefs[id]
	if not d then return end
	if hasConsole(d.actions) and not P.IsOwner(ply) then P.Notify(ply, "err_owner_only") return end
	P.CustomDefs[id] = nil
	unregister(id)
	save()
	P.Log("settings", "l_custom_delete", { A = P.LogPly(ply), V = id }, { ply })
	P.SyncAll()
	P.Notify(ply, "ok_removed", nil, "ok")
	P.Send(ply, "custom_list", { list = listFor() })
end)

-- the editor's test: the script as it is in the editor (saved or not) runs on whoever tests
-- it, and the blocks that ran come back so the editor can light them up
P.Receive("custom_test", { perm = "manage_commands", rate = 1, max = 65536 }, function(ply, data)
	local d, err = P.CleanCustom(data.d, P.IsOwner(ply))
	if not d then P.Notify(ply, err or "err_internal") return end
	local vals = {}
	for i, a in ipairs(d.args) do
		if a.type == "player" then vals[i] = { ply }
		elseif a.type == "text" then vals[i] = a.default ~= "" and a.default or "test"
		else vals[i] = a.default or 1 end
	end
	if d.trigger.k == "death" then vals[1] = ply:Nick() end
	if d.trigger.k == "chat" then vals[1] = d.trigger.word end
	P.Log("settings", "l_custom_test", { A = P.LogPly(ply), V = d.id }, { ply })
	runScript(d, ply, { ply }, vals, function(trace)
		if IsValid(ply) then P.Send(ply, "custom_trace", { id = d.id, steps = trace or {} }) end
	end)
end)
