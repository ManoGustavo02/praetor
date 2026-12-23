-- Praetor: running commands from the client - console with autocomplete, key
-- shortcuts, the "run command" dialog and the quick actions on player cards.
local P = Praetor
local UI = P.UI
local C = UI.C
local S = P.S

-- ------------------------------------------------------------------ console

local function complete(cmd, line)
	local out = {}
	local args = P.SplitArgs(line)
	local endsSpace = line:sub(-1) == " "
	if #args == 0 or (#args == 1 and not endsSpace) then
		local want = (args[1] or ""):lower()
		local ids = {}
		for id in pairs(P.ServerCmds) do
			if id:sub(1, #want) == want and P.CanRunId(id) then ids[#ids + 1] = id end
		end
		table.sort(ids)
		for _, id in ipairs(ids) do out[#out + 1] = cmd .. " " .. id end
		return out
	end
	-- complete player names for player arguments
	local def = P.ServerCmds[(args[1] or ""):lower()]
	if not def then return out end
	local idx = endsSpace and #args or (#args - 1)
	local a = def.args[idx]
	local cur = endsSpace and "" or (args[#args] or ""):lower()
	local base = cmd .. " " .. table.concat(args, " ", 1, endsSpace and #args or (#args - 1))
	if a and (a.t == "player" or a.t == "offline") then
		for _, p in ipairs(player.GetAll()) do
			if p:Nick():lower():find(cur, 1, true) then out[#out + 1] = base .. " \"" .. p:Nick() .. "\"" end
		end
	elseif a and a.t == "rank" then
		for name in pairs(P.Ranks) do if name:find(cur, 1, true) then out[#out + 1] = base .. " " .. name end end
	elseif a then
		out[#out + 1] = base .. " <" .. (a.h or a.t) .. ">"
	end
	return out
end

local function runLine(_, cmd, args, line)
	if #args == 0 then P.OpenMenu() return end
	P.Request("run_line", { line = line, silent = cmd == "praetor_silent" or nil })
end

concommand.Add("praetor", runLine, complete, "Praetor: run a command (praetor kick bob spam)")
concommand.Add("pr", runLine, complete, "Praetor: short alias (bind g \"pr god\")")
concommand.Add("praetor_silent", runLine, complete, "Praetor: run a command without the broadcast")
concommand.Add("praetor_menu", function() P.OpenMenu() end)

-- ------------------------------------------------------------------ key shortcuts

P.Binds = P.Binds or {}
local BIND_FILE = "praetor_binds.json"

function P.LoadBinds()
	local raw = file.Read(BIND_FILE, "DATA")
	P.Binds = raw and util.JSONToTable(raw) or {}
end

function P.SaveBinds()
	file.Write(BIND_FILE, util.TableToJSON(P.Binds, true))
end

P.LoadBinds()

local held = {}
hook.Add("Think", "Praetor.Binds", function()
	if #P.Binds == 0 then return end
	local blocked = vgui.GetKeyboardFocus() ~= nil or gui.IsGameUIVisible() or gui.IsConsoleVisible() or P.ChatIsOpen
	for i, b in ipairs(P.Binds) do
		local key = tonumber(b.key)
		if key then
			local down = input.IsKeyDown(key)
			if down and not held[i] and not blocked then
				P.Request("run_line", { line = b.line, silent = b.silent or nil })
			end
			held[i] = down
		end
	end
end)

-- ------------------------------------------------------------------ run dialog

local function argLabel(a)
	local t = P.L("arg_" .. (a.h or a.t), nil, a.h or a.t)
	local first = P.Chars(t)[1] or ""
	return P.Upper(first) .. t:sub(#first + 1)
end

-- Opens a dialog to fill the arguments of command `id`. `target`: SteamID64 to pre-fill.
function P.RunDialog(id, target, presets)
	local def = P.ServerCmds[id]
	if not def then return end
	presets = presets or {}
	if #def.args == 0 then P.RunCmd(id, {}) return end

	local hgt = S(140)
	for _, a in ipairs(def.args) do hgt = hgt + ((a.t == "duration") and S(100) or S(62)) end
	if P.MyHas("silent") then hgt = hgt + S(48) end
	hgt = hgt + S(24)
	local m = UI.Modal("!" .. id, S(480), hgt)
	local sc = UI.Scroll(m.body)
	sc:Dock(FILL)
	-- header: the command's icon, name, category and what it does
	local help = P.L("h_" .. id, nil, def.help or "")
	local tint = P.CatTint and P.CatTint(def.cat) or C.bronze
	local icon = P.CmdIcon(id)
	local catName = P.L("cat_" .. (def.cat or "addons"), nil, def.cat or "addons")
	local hd = vgui.Create("DPanel", sc)
	hd:Dock(TOP)
	hd:DockMargin(0, 0, 0, S(8))
	local lines = help ~= "" and UI.Wrap(help, "Praetor.Small", S(480) - S(110)) or {}
	hd:SetTall(math.max(S(56), S(32) + #lines * S(16)))
	hd.Paint = function(_, w, h)
		UI.Round(0, 0, w, h, S(6), C.panel2, C.line)
		local box = S(42)
		UI.Round(S(8), S(7), box, box, S(6), Color(tint.r, tint.g, tint.b, 55))
		local isz = UI.IconSize(S(30))
		if isz > box then isz = 16 end
		UI.Icon(icon, S(8) + (box - isz) / 2, S(7) + (box - isz) / 2, isz)
		local x = S(8) + box + S(12)
		local cat = P.Upper(catName)
		surface.SetFont("Praetor.Tiny")
		local cw = surface.GetTextSize(cat)
		local u = UI.Fit(UI.Usage and UI.Usage(def) or ("!" .. id), "Praetor.BodyB", w - x - cw - S(20))
		UI.Text(u, "Praetor.BodyB", x, S(8), C.ivory)
		surface.SetFont("Praetor.BodyB")
		local uw = surface.GetTextSize(u)
		UI.Text(cat, "Praetor.Tiny", x + uw + S(8), S(12), tint)
		for i, l in ipairs(lines) do UI.Text(l, "Praetor.Small", x, S(28) + (i - 1) * S(16), C.muted) end
	end

	local getters = {}
	for i, a in ipairs(def.args) do
		local l = UI.Label(sc, argLabel(a) .. (a.o and ("  (" .. P.L("optional") .. ")") or ""), "Praetor.SmallB", C.muted)
		l:Dock(TOP)
		l:DockMargin(0, S(4), 0, S(3))
		local pre = presets[i]
		if pre == nil and i == 1 and target and (a.t == "player" or a.t == "offline") then pre = target end
		local ctl
		if a.t == "player" or a.t == "offline" then
			ctl = UI.PlayerPick(sc, pre)
			getters[i] = function() return ctl:GetValue() end
		elseif a.t == "duration" then
			ctl = UI.DurationField(sc, pre or (a.d ~= nil and tostring(a.d) or ""))
			getters[i] = function() return ctl:GetValue() end
		elseif a.t == "rank" then
			local opts = {}
			for _, r in ipairs(P.SortedRanks()) do
				if P.CanManageRank(LocalPlayer(), r.name) then opts[#opts + 1] = { r.name, r.display or r.name } end
			end
			ctl = UI.Combo(sc, opts, pre)
			if not pre and opts[1] then ctl:ChooseOptionID(1) end
			getters[i] = function() local _, d = ctl:GetSelected() return d or "" end
		elseif a.t == "job" then
			local opts = {}
			for _, j in pairs(RPExtraTeams or {}) do opts[#opts + 1] = { j.command, j.name } end
			table.sort(opts, function(x, y) return x[2] < y[2] end)
			ctl = UI.Combo(sc, opts, pre)
			if not pre and opts[1] then ctl:ChooseOptionID(1) end
			getters[i] = function() local _, d = ctl:GetSelected() return d or "" end
		elseif a.t == "choice" and a.opt then
			local opts = {}
			for _, o in ipairs(a.opt) do opts[#opts + 1] = { o, P.L("ch_" .. o, nil, o) } end
			ctl = UI.Combo(sc, opts, pre or a.opt[1])
			getters[i] = function() local _, d = ctl:GetSelected() return d or "" end
		elseif a.t == "bool" then
			ctl = UI.Combo(sc, { { "1", P.L("yes") }, { "0", P.L("no") } }, pre or "1")
			getters[i] = function() local _, d = ctl:GetSelected() return d or "1" end
		elseif a.t == "map" then
			local opts = {}
			for _, f in ipairs(file.Find("maps/*.bsp", "GAME")) do opts[#opts + 1] = { f:gsub("%.bsp$", ""), (f:gsub("%.bsp$", "")) } end
			ctl = UI.Combo(sc, opts, pre or game.GetMap())
			getters[i] = function() local _, d = ctl:GetSelected() return d or "" end
		else
			ctl = UI.Entry(sc, argLabel(a), pre or (a.d ~= nil and tostring(a.d) or ""))
			if a.t == "number" then ctl:SetNumeric(true) end
			getters[i] = function() return ctl:GetValue() end
		end
		ctl:Dock(TOP)
	end

	local silent
	if P.MyHas("silent") then
		silent = UI.Switch(sc, P.L("run_silent"), nil, false)
		silent:Dock(TOP)
		silent:DockMargin(0, S(8), 0, 0)
	end

	local run = UI.Button(m.foot, P.L("run"), "primary", "bolt", function()
		local args = {}
		for i = 1, #def.args do args[i] = P.Trim(getters[i]() or "") end
		-- drop trailing empty optional values so the server uses its defaults
		for i = #args, 1, -1 do
			if args[i] == "" and def.args[i].o then args[i] = nil else break end
		end
		P.RunCmd(id, args, silent and silent:GetValue())
		m:Close()
	end)
	run:Dock(RIGHT)
	run:SetWide(S(140))
	local cancel = UI.Button(m.foot, P.L("ui_cancel"), "ghost", nil, function() m:Close() end)
	cancel:Dock(RIGHT)
	cancel:SetWide(S(110))
	cancel:DockMargin(0, 0, S(8), 0)
	return m
end

-- ------------------------------------------------------------------ quick actions

local function can(id) return P.CanRunId(id) end

-- Ban with quick lengths
function P.BanDialog(ply, sid, name)
	sid = sid or (IsValid(ply) and ply:SteamID64())
	name = name or (IsValid(ply) and ply:Nick()) or sid
	UI.Form(P.L("qa_ban") .. ": " .. tostring(name), {
		{ "min", "duration", P.L("arg_time"), "1d" },
		{ "reason", "text", P.L("arg_reason"), "", P.L("arg_reason") },
	}, function(v)
		if v.min == nil then P.Toast(P.L("toast_error"), P.L("err_duration", { S = "?" }), "warn") return false end
		if IsValid(ply) then
			P.RunCmd("ban", { sid, v.min == 0 and "0" or (v.min .. ""), v.reason })
		else
			P.Request("ban_add", { sid = sid, min = v.min, reason = v.reason, name = name })
		end
	end, P.L("qa_ban"))
end

-- List of actions for a player, used by the players tab, scoreboard and right-click menus.
-- Each action has a group (grp) so the players tab can show them in sections,
-- and toggles carry their current state (on) so their button lights up.
P.QuickGroups = { "move", "state", "life", "fun", "ttt", "punish", "rp", "manage", "info" }

-- the networked states the quick actions depend on (the players tab rebuilds its
-- buttons when this string changes)
local STATE_KEYS = { "pr_frozen", "pr_muted", "pr_gagged", "pr_jailed", "pr_god", "pr_cloak", "pr_blind", "pr_buddha", "pr_sprayban" }
-- TTT: out of the round as far as this client may know (a missing player still
-- looks alive to the living, so the buttons never give a death away)
function P.TTTOut(ply)
	if ScoreGroup then return ScoreGroup(ply) ~= (GROUP_TERROR or 1) end
	return not ply:Alive()
end

function P.QuickState(ply)
	if not IsValid(ply) then return "" end
	local out = {}
	for i, k in ipairs(STATE_KEYS) do out[i] = ply:GetNW2Bool(k) and "1" or "0" end
	out[#out + 1] = (ply:Alive() and "a" or "d") .. (ply:InVehicle() and "v" or "") .. (ply:IsOnFire() and "f" or "") .. (ply:GetMoveType() == MOVETYPE_NOCLIP and "n" or "")
	if P.IsDarkRP() and ply.getDarkRPVar then
		for _, k in ipairs({ "Arrested", "wanted", "HasGunlicense" }) do out[#out + 1] = ply:getDarkRPVar(k) and "1" or "0" end
	end
	-- TTT: in / out of the round and pending slays change the TTT buttons
	if P.IsTTT and P.IsTTT() then
		out[#out + 1] = (P.TTTOut(ply) and "d" or "a") .. ply:GetNW2Int("pr_slaynr", 0) .. (ply:GetNW2Bool("pr_fspec", false) and "s" or "")
	end
	return table.concat(out)
end

-- What you can do with a player, right now: only what your rank has, what makes sense for
-- them (nothing to teleport when it is yourself, no "heal" for the dead) and nothing that
-- their rank protects them from.
function P.QuickActions(ply)
	if not IsValid(ply) then return {} end
	local sid = ply:SteamID64() or ("$" .. ply:UserID())
	local t = ply:IsBot() and ("$" .. ply:UserID()) or sid
	local meP = LocalPlayer()
	local me = ply == meP
	-- someone above you: only what the commands themselves allow (going to them, watching)
	local allowed = me or P.CanTarget(meP, ply)
	local HIGHER = { ["goto"] = true, spectate = true, pm = true, playtime = true, steamid = true }
	local alive, bot = ply:Alive(), ply:IsBot()
	local list = {}
	local grp = "move"
	local function add(id, label, icon, fn, danger, on)
		if can(id) and (allowed or HIGHER[id]) then
			list[#list + 1] = { label = label, icon = P.CmdIcon(id) or icon, fn = fn or function() P.RunCmd(id, { t }) end, danger = danger, id = id, grp = grp, on = on }
		end
	end
	-- things that are not a command (copy, open the profile...)
	local function plain(label, icon, fn) list[#list + 1] = { label = label, icon = icon, fn = fn, grp = grp } end
	-- on/off pair: the label says what the click does, `on` says the current state
	local function pair(state, onId, offId, onLabel, offLabel, icon, fnOff, danger)
		if state then add(offId, P.L(offLabel), icon, nil, false, true)
		else add(onId, P.L(onLabel), icon, fnOff, danger == true, false) end
	end
	local function toggle(key, ...) pair(ply:GetNW2Bool(key), ...) end
	-- one value asked in a small window, then the command
	local function ask(id, label, fields, build)
		return function() UI.Form(label .. ": " .. ply:Nick(), fields, function(v) return P.RunCmd(id, build(v)) end) end
	end
	local function number(id, label, hint, def)
		return ask(id, label, { { "n", "number", P.L(hint), def } }, function(v) return { t, tostring(v.n or def) } end)
	end

	if not me then
		add("goto", P.L("qa_goto"), "flag")
		add("bring", P.L("qa_bring"), "anchor")
		add("send", P.L("qa_send"), "send", function()
			UI.Form(P.L("qa_send") .. ": " .. ply:Nick(), { { "to", "player", P.L("arg_destination"), "" } }, function(v)
				if P.Trim(v.to or "") == "" then return false end
				P.RunCmd("send", { t, v.to })
			end)
		end)
		add("return", P.L("qa_return"), "anchor")
		add("spectate", P.L("qa_spectate"), "eye")
		if not bot or game.SinglePlayer() then add("sit", P.L("qa_sit"), "headset") end
	end

	grp = "state"
	toggle("pr_god", "god", "ungod", "qa_god", "qa_ungod", "shield")
	toggle("pr_cloak", "cloak", "uncloak", "qa_cloak", "qa_uncloak", "ghost")
	if alive then add("noclip", P.L(ply:GetMoveType() == MOVETYPE_NOCLIP and "qa_unnoclip" or "qa_noclip"), "feather", nil, false, ply:GetMoveType() == MOVETYPE_NOCLIP) end
	if not me then toggle("pr_frozen", "freeze", "unfreeze", "qa_freeze", "qa_unfreeze", "gear") end
	if ply:InVehicle() then add("exitvehicle", P.L("qa_exitvehicle"), "car") end
	if alive then
		add("speed", P.L("qa_speed"), "speed", number("speed", P.L("qa_speed"), "arg_multiplier", 1))
		add("scale", P.L("qa_scale"), "scale", number("scale", P.L("qa_scale"), "arg_size", 1))
	end

	grp = "life"
	add("respawn", P.L("qa_respawn"), "heart")
	if alive then
		add("hp", P.L("qa_heal"), "heart", function() P.RunCmd("hp", { t, tostring(math.max(100, ply:GetMaxHealth())) }) end)
		add("hp", P.L("qa_sethp"), "heart", number("hp", P.L("qa_sethp"), "arg_amount", 100))
		add("armor", P.L("qa_armor"), "vest", number("armor", P.L("qa_armor"), "arg_amount", 100))
		add("giveammo", P.L("qa_ammo"), "gun_ok")
		add("give", P.L("qa_give"), "gun", ask("give", P.L("qa_give"), { { "c", "text", P.L("arg_weapon"), "weapon_" } }, function(v) return { P.Trim(v.c or ""), t } end))
		add("strip", P.L("qa_strip"), "wrench", nil, true)
		add("model", P.L("qa_model"), "user", ask("model", P.L("qa_model"), { { "m", "text", P.L("arg_model"), ply:GetModel() or "" } }, function(v) return { t, P.Trim(v.m or "") } end))
	end
	add("clearprops", P.L("qa_clearprops"), "hammer", nil, true)

	if alive then
		grp = "fun"
		add("slap", P.L("qa_slap"), "hand")
		add("launch", P.L("qa_launch"), "rocket")
		pair(ply:IsOnFire(), "ignite", "extinguish", "qa_ignite", "qa_extinguish", "flame")
		toggle("pr_blind", "blind", "unblind", "qa_blind", "qa_unblind", "eye_no")
	end

	-- TTT: revive, slay next round, role, karma, credits, spectator mode
	if P.IsTTT and P.IsTTT() then
		grp = "ttt"
		if P.TTTOut(ply) then add("revive", P.L("qa_revive"), "heart_plus") end
		add("slaynr", P.L("qa_slaynr"), "skull", function()
			UI.Form(P.L("qa_slaynr") .. ": " .. ply:Nick(), {
				{ "n", "number", P.L("arg_rounds"), 1 },
				{ "reason", "text", P.L("arg_reason"), "" },
			}, function(v) P.RunCmd("slaynr", { t, tostring(math.Clamp(math.floor(v.n or 1), 1, 20)), v.reason }) end)
		end, true)
		if ply:GetNW2Int("pr_slaynr", 0) > 0 then add("unslaynr", P.L("qa_unslaynr"), "undo") end
		add("forcerole", P.L("qa_forcerole"), "badge", function()
			UI.Form(P.L("qa_forcerole") .. ": " .. ply:Nick(), {
				{ "role", "choice", P.L("arg_role"), "traitor", { { "traitor", P.L("role_traitor") }, { "detective", P.L("role_detective") }, { "innocent", P.L("role_innocent") } } },
				{ "when", "choice", P.L("arg_when"), "now", { { "now", P.L("ch_now") }, { "next", P.L("ch_next") } } },
			}, function(v) P.RunCmd("forcerole", { t, v.role or "traitor", v.when or "now" }) end)
		end)
		add("karma", P.L("qa_karma"), "scale", function()
			local cur = ply.GetBaseKarma and math.Round(ply:GetBaseKarma()) or 1000
			UI.Form(P.L("qa_karma") .. ": " .. ply:Nick(), { { "n", "number", P.L("arg_amount"), cur } }, function(v)
				if v.n then P.RunCmd("karma", { t, tostring(math.max(0, math.floor(v.n))) }) end
			end)
		end)
		add("credits", P.L("qa_credits"), "coin_plus", function()
			UI.Form(P.L("qa_credits") .. ": " .. ply:Nick(), { { "n", "number", P.L("arg_amount"), 1 } }, function(v)
				P.RunCmd("credits", { t, tostring(math.floor(v.n or 1)) })
			end)
		end)
		if ply:GetNW2Bool("pr_fspec", false) then
			add("unforcespec", P.L("qa_unforcespec"), "eye_ok", nil, false, true)
		else
			add("forcespec", P.L("qa_forcespec"), "eye")
		end
	end

	grp = "punish"
	if not me then
		toggle("pr_muted", "mute", "unmute", "qa_mute", "qa_unmute", "bubble_no")
		toggle("pr_gagged", "gag", "ungag", "qa_gag", "qa_ungag", "mic_no")
	end
	toggle("pr_jailed", "jail", "unjail", "qa_jail", "qa_unjail", "jail", function()
		UI.Form(P.L("qa_jail") .. ": " .. ply:Nick(), {
			{ "min", "duration", P.L("arg_time"), "10m" },
			{ "reason", "text", P.L("arg_reason"), "" },
		}, function(v) P.RunCmd("jail", { t, tostring(v.min or 5), v.reason }) end)
	end)
	if alive then add("slay", P.L("qa_slay"), "skull", nil, true) end
	if not bot and not me then
		add("warn", P.L("qa_warn"), "bolt", function()
			UI.Form(P.L("qa_warn") .. ": " .. ply:Nick(), { { "reason", "text", P.L("arg_reason"), "" } }, function(v)
				if P.Trim(v.reason) == "" then return false end
				P.RunCmd("warn", { t, v.reason })
			end)
		end, true)
	end
	if not me then add("kick", P.L("qa_kick"), "flag", function()
		UI.Form(P.L("qa_kick") .. ": " .. ply:Nick(), { { "reason", "text", P.L("arg_reason"), "" } }, function(v) P.RunCmd("kick", { t, v.reason }) end)
	end, true) end
	if not bot and not me then add("ban", P.L("qa_ban"), "skull", function() P.BanDialog(ply) end, true) end
	if not me and not bot then toggle("pr_sprayban", "sprayban", "unsprayban", "qa_sprayban", "qa_unsprayban", "pen", nil, true) end

	if P.IsDarkRP() then
		grp = "rp"
		local function var(k) return ply.getDarkRPVar and ply:getDarkRPVar(k) end
		add("setjob", P.L("qa_setjob"), "brief", ask("setjob", P.L("qa_setjob"), { { "job", "job", P.L("arg_job") } }, function(v) return { t, v.job or "" } end))
		add("addmoney", P.L("qa_addmoney"), "coin_plus", number("addmoney", P.L("qa_addmoney"), "arg_amount", 1000))
		add("setmoney", P.L("qa_setmoney"), "coin", number("setmoney", P.L("qa_setmoney"), "arg_amount", 0))
		add("rpname", P.L("qa_rpname"), "title", ask("rpname", P.L("qa_rpname"), { { "n", "text", P.L("arg_name"), ply:Nick() } }, function(v) return { t, P.Trim(v.n or "") } end))
		pair(var("HasGunlicense"), "license", "unlicense", "qa_license", "qa_unlicense", "license")
		pair(var("wanted"), "wanted", "unwanted", "qa_wanted", "qa_unwanted", "wanted", ask("wanted", P.L("qa_wanted"), { { "reason", "text", P.L("arg_reason"), "" } }, function(v) return { t, v.reason } end))
		pair(var("Arrested"), "arrest", "unarrest", "qa_arrest", "qa_unarrest", "cuffs", nil, true)
		if not me then add("rpdemote", P.L("qa_demote"), "badge", nil, true) end
		add("jobban", P.L("qa_jobban"), "badge", function()
			UI.Form(P.L("qa_jobban") .. ": " .. ply:Nick(), {
				{ "job", "job", P.L("arg_job"), nil, nil, true },
				{ "min", "duration", P.L("arg_time"), "1d" },
				{ "reason", "text", P.L("arg_reason"), "" },
			}, function(v) P.RunCmd("jobban", { sid, v.job or "", tostring(v.min or 0), v.reason }) end)
		end, true)
	end

	grp = "manage"
	if not bot then
		add("setrank", P.L("qa_setrank"), "crown", function() P.RunDialog("setrank", sid) end)
		if allowed and (P.MyHas("manage_tags") or P.MyHas("manage_titles")) then plain(P.L("qa_tags"), "tag", function() P.OpenMenu("tags", { sid = sid, name = ply:Nick() }) end) end
		if P.MyHas("view_sheet") then plain(P.L("qa_sheet"), "scroll", function() P.OpenMenu("users", { sid = sid }) end) end
		if P.MyHas("logs") then plain(P.L("qa_logs"), "bars", function() P.OpenMenu("logs", { sid = sid }) end) end
		if not me then add("screengrab", P.L("qa_screen"), "image") end
	end

	-- what anyone can do with anyone
	grp = "info"
	if not me and not bot then
		add("pm", P.L("qa_pm"), "envelope", ask("pm", P.L("qa_pm"), { { "m", "text", P.L("arg_message"), "" } }, function(v) return { t, v.m } end))
	end
	if not bot then
		plain(P.L("open_profile"), "players", function() ply:ShowProfile() end)
		plain(P.L("copy_steamid"), "copy", function() SetClipboardText(ply:SteamID()) P.Toast(P.L("copied"), ply:SteamID(), "ok", 3) end)
		plain(P.L("copy_steamid64"), "copy", function() SetClipboardText(ply:SteamID64()) P.Toast(P.L("copied"), ply:SteamID64(), "ok", 3) end)
		add("playtime", P.L("qa_playtime"), "clock")
	end
	plain(P.L("chat_copy_name"), "user", function() SetClipboardText(ply:Nick()) P.Toast(P.L("copied"), ply:Nick(), "ok", 3) end)
	return list
end

-- ------------------------------------------------------------------ action tiles
-- A quick action drawn as a tile: the command's own icon in a tinted square
-- (colour of its section), the label next to it. Used by the players tab, the
-- scoreboard card and the user sheet.
P.QuickGroupStyle = {
	move = { col = "sky", icon = "portal" },
	ttt = { col = "crimson", icon = "crosshair" },
	state = { col = "bronze", icon = "gear" },
	life = { col = "laurel", icon = "heart" },
	fun = { col = "amber", icon = "star" },
	rp = { col = "sky", icon = "brief" },
	info = { col = "bronze", icon = "info" },
	punish = { col = "crimson", icon = "hammer" },
	manage = { col = "amber", icon = "crown" },
}

do
	local PANEL = {}

	function PANEL:Init()
		self:SetText("")
		self.hov = 0
	end

	function PANEL:Setup(a, tint)
		self.a = a
		self.tint = tint or C.bronze
		UI.Tip(self, a.label)
		return self
	end

	function PANEL:OnCursorEntered() UI.Sound("click") end

	function PANEL:DoClick()
		UI.Sound("ok")
		if self.a and self.a.fn then self.a.fn() end
	end

	function PANEL:Paint(w, h)
		local a = self.a
		if not a then return true end
		self.hov = UI.Lerp(self.hov, self:IsHovered() and 1 or 0, 14)
		local down = self:IsDown() and 1 or 0
		local t = self.tint
		local border = a.danger and P.LerpColor(self.hov, C.line, C.crimson) or P.LerpColor(self.hov, C.line, t)
		local fill = P.LerpColor(self.hov, C.panel2, C.hover)
		if a.on then
			fill = P.LerpColor(self.hov, Color(t.r, t.g, t.b, 34), Color(t.r, t.g, t.b, 58))
			border = t
		end
		UI.Round(0, down, w, h - down, S(6), fill, border)
		-- icon square
		local box = h - S(10)
		local bx, by = S(5), S(5) + down
		UI.Round(bx, by, box, box, S(5), Color(t.r, t.g, t.b, 38 + 30 * self.hov))
		local isz = UI.IconSize(box - S(6))
		if isz > box then isz = 16 end
		UI.Icon(a.icon, bx + math.floor((box - isz) / 2), by + math.floor((box - isz) / 2), isz)
		-- label
		local x = bx + box + S(8)
		local col = a.danger and C.crimsonL or (a.on and C.ivory or C.text)
		UI.Text(UI.Fit(a.label, "Praetor.SmallB", w - x - S(14)), "Praetor.SmallB", x, h / 2 + down, col, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		-- active state: small lit dot
		if a.on then UI.Round(w - S(11), S(6) + down, S(6), S(6), S(3), C.laurel) end
		return true
	end

	vgui.Register("PraetorActionTile", PANEL, "DButton")
end

-- Fills a scroll panel with the quick actions of `ply`, in sections.
-- opts: { cols = 3, tall = 44, gap = 6, right = 0 }
function P.FillQuickActions(sc, ply, opts)
	opts = opts or {}
	sc:Clear()
	local groups = {}
	for _, a in ipairs(P.QuickActions(ply)) do
		local g = a.grp or "manage"
		groups[g] = groups[g] or {}
		table.insert(groups[g], a)
	end
	local gap = S(opts.gap or 6)
	for _, g in ipairs(P.QuickGroups) do
		local list = groups[g]
		if list then
			local st = P.QuickGroupStyle[g] or {}
			local tint = C[st.col or "bronze"] or C.bronze
			local hd = vgui.Create("DPanel", sc)
			hd:Dock(TOP)
			hd:SetTall(S(22))
			hd:DockMargin(0, S(4), S(opts.right or 0), S(3))
			local label = P.Upper(P.L("qa_g_" .. g))
			hd.Paint = function(_, w, h)
				UI.Round(0, h / 2 - S(5), S(3), S(10), 1, tint)
				UI.Text(label, "Praetor.Tiny", S(9), h / 2, C.muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
				surface.SetFont("Praetor.Tiny")
				local tw = surface.GetTextSize(label)
				UI.Text(#list, "Praetor.Tiny", S(9) + tw + S(6), h / 2, C.dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
				UI.Rect(S(9) + tw + S(22), math.floor(h / 2), w - tw - S(31), 1, C.line)
			end
			local grid = vgui.Create("DIconLayout", sc)
			grid:Dock(TOP)
			grid:SetSpaceX(gap)
			grid:SetSpaceY(gap)
			grid:DockMargin(0, 0, S(opts.right or 0), S(4))
			for _, a in ipairs(list) do
				local b = grid:Add("PraetorActionTile")
				b:Setup(a, tint)
				b:SetTall(S(opts.tall or 44))
			end
			grid.PerformLayout = function(s2, w, h)
				local cols = opts.cols or 3
				while cols > 1 and (w - gap * (cols - 1)) / cols < S(130) do cols = cols - 1 end
				local bw = math.floor((w - gap * (cols - 1)) / cols)
				for _, c in ipairs(s2:GetChildren()) do c:SetWide(bw) end
				baseclass.Get("DIconLayout").PerformLayout(s2, w, h)
			end
		end
	end
end

-- The quick actions in pages: a row of sections (icon; the open one also shows its
-- name) and only that section's buttons under it. Every button is always whole: there
-- is nothing to scroll and nothing cut at the edge. Used by the TAB.
function P.ActionPages(parent, ply)
	local box = vgui.Create("DPanel", parent)
	local gap = S(6)
	local pills, tiles, groups, order = {}, {}, {}, {}
	local current
	box.Paint = function(s, w)
		if s.named ~= false or not current then return end
		local label = P.L("qa_g_" .. current)
		local cy = S(34) + S(11)
		UI.Text(label, "Praetor.SmallB", 0, cy, C.ivory, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		surface.SetFont("Praetor.SmallB")
		local tw = surface.GetTextSize(label)
		UI.Rect(tw + S(8), math.floor(cy), w - tw - S(8), 1, C.line)
	end

	local function tint(g) return C[(P.QuickGroupStyle[g] or {}).col or "bronze"] or C.bronze end

	local function show(g, anim)
		current = g
		P.ActionPage = g
		for _, t in ipairs(tiles) do t:Remove() end
		tiles = {}
		for i, a in ipairs(groups[g] or {}) do
			local t = vgui.Create("PraetorActionTile", box)
			t:Setup(a, tint(g))
			tiles[i] = t
			if anim then
				t:SetAlpha(0)
				t:AlphaTo(255, 0.14, (i - 1) * 0.015)
			end
		end
		box:InvalidateLayout()
	end

	function box:Fill()
		for _, b in ipairs(pills) do b:Remove() end
		pills, groups, order = {}, {}, {}
		for _, a in ipairs(P.QuickActions(ply)) do
			local g = a.grp or "manage"
			if not groups[g] then groups[g] = {} end
			table.insert(groups[g], a)
		end
		for _, g in ipairs(P.QuickGroups) do if groups[g] then order[#order + 1] = g end end
		for i, g in ipairs(order) do
			local b = vgui.Create("DButton", box)
			b:SetText("")
			UI.Tip(b, P.L("qa_g_" .. g))
			b.hov = 0
			b.OnCursorEntered = function() UI.Sound("hover") end
			b.DoClick = function() if current ~= g then UI.Sound("tab") show(g, true) end end
			b.Paint = function(s, w, h)
				s.hov = UI.Lerp(s.hov, s:IsHovered() and 1 or 0, 14)
				local on = current == g
				s.sel = UI.Lerp(s.sel or (on and 1 or 0), on and 1 or 0, 16)
				local t, k = tint(g), s.sel
				local ph = h - S(3)
				if k > 0.02 then UI.Round(S(2), S(3), w - S(2), ph, ph / 2, Color(C.ink.r, C.ink.g, C.ink.b, 255 * k)) end
				UI.Round(0, 0, w - S(2), ph, ph / 2, P.LerpColor(k, P.LerpColor(s.hov, C.panel2, C.hover), Color(t.r * 0.62, t.g * 0.62, t.b * 0.62)), P.LerpColor(k, P.LerpColor(s.hov, C.line, t), C.ink))
				local icon = (P.QuickGroupStyle[g] or {}).icon or "bolt"
				-- the icon goes from the middle to the left while the pill opens, and the name fades in
				UI.Icon(icon, Lerp(k, (w - S(2) - 18) / 2, S(10)), (ph - 18) / 2, 18, Color(255, 255, 255, 190 + 65 * math.max(k, s.hov)))
				local big = b.big or w
				local ta = math.Clamp((w - big * 0.6) / math.max(1, big * 0.4), 0, 1) * k
				if big > S(60) and ta > 0.02 then
					UI.Text(UI.Fit(P.L("qa_g_" .. g), "Praetor.SmallB", big - S(44)), "Praetor.SmallB", S(34), ph / 2, Color(255, 255, 255, 255 * ta), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
				end
			end
			pills[i] = b
			b.group = g
		end
		local keep = groups[P.ActionPage or ""] and P.ActionPage or (groups[current or ""] and current) or order[1]
		if keep then show(keep) end
	end

	-- the pills open and close smoothly
	local function placePills(w, jump)
		local n = #pills
		if n == 0 then return end
		local ph = S(34)
		-- the open section takes the room its name needs; with many sections there is no
		-- room for a name, so all get the same width and the name goes on a line under them
		local small = math.min(S(38), math.floor((w - gap * (n - 1)) / n))
		local big = w - (small + gap) * (n - 1)
		box.named = big >= S(96)
		if not box.named then small = (w - gap * (n - 1)) / n big = small end
		local x = 0
		for _, b in ipairs(pills) do
			local want = b.group == current and big or small
			b.big = big
			b.cw = (jump or not b.cw) and want or UI.Lerp(b.cw, want, 16)
			if math.abs(b.cw - want) < 0.5 then b.cw = want end
			local x1 = math.Round(x + b.cw)
			local x0 = math.Round(x)
			b:SetPos(x0, 0)
			b:SetSize(x1 - x0, ph)
			x = x + b.cw + gap
		end
	end
	local lastW
	box.Think = function(s)
		local w = s:GetWide()
		if w < 10 then return end
		placePills(w, w ~= lastW)
		lastW = w
	end

	box.PerformLayout = function(_, w, h)
		if #pills == 0 then return end
		local ph = S(34)
		placePills(w, w ~= lastW)
		if not box.named then ph = ph + S(20) end
		local cols = 2
		local rows = math.max(1, math.ceil(#tiles / cols))
		local room = h - ph - S(8)
		if rows * S(30) + (rows - 1) * gap > room and w >= S(330) then cols = 3 rows = math.ceil(#tiles / cols) end
		local th = math.Clamp(math.floor((room - gap * (rows - 1)) / rows), S(26), S(40))
		local tw = math.floor((w - gap * (cols - 1)) / cols)
		for i, t in ipairs(tiles) do
			t:SetPos(((i - 1) % cols) * (tw + gap), ph + S(8) + math.floor((i - 1) / cols) * (th + gap))
			t:SetSize(tw, th)
		end
	end
	box:Fill()
	return box
end

-- Right-click menu with every quick action, one entry for each section.
function P.PlayerMenu(ply)
	local by, items = {}, {}
	for _, a in ipairs(P.QuickActions(ply)) do
		by[a.grp] = by[a.grp] or {}
		table.insert(by[a.grp], { a.label, a.icon, a.fn, a.danger })
	end
	for _, g in ipairs(P.QuickGroups) do
		if by[g] and g ~= "info" then items[#items + 1] = { P.L("qa_g_" .. g), (P.QuickGroupStyle[g] or {}).icon, nil, nil, by[g] } end
	end
	if by.info then
		if #items > 0 then items[#items + 1] = false end
		for _, it in ipairs(by.info) do items[#items + 1] = it end
	end
	if #items > 0 then UI.Popup(items) end
end
