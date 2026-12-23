-- Praetor: how the log messages look on Discord.
-- Two kinds of message:
--   * one card for each thing that matters (punishments, AutoMod, reports, ranks, security,
--     settings): what happened on top, who and whom side by side, the reason or the message
--     in a quote, and the Steam picture of the person it is about;
--   * a list for what happens all the time (commands, joins, kills, DarkRP, money...): many
--     lines in one card, with the time of each one, instead of a card per line.
local P = Praetor

P.DC = P.DC or {}
local DC = P.DC

local function lang() return P.Setting("webhook_lang") end
local function T(k, a, f) return P.LText(lang(), k, a, f) end
-- "@sit_sky": the room made by the server, in the language of the webhook
local function room(v) v = tostring(v or "") return v:sub(1, 1) == "@" and T(v:sub(2)) or v end
DC.T = T

local function esc(s) return (tostring(s or ""):gsub("([\\%*_~`|>%[%]])", "\\%1")) end
local function cut(s, n)
	s = tostring(s or "")
	if #s <= n then return s end
	return P.Str(s, n - 3) .. "..."
end
DC.Esc, DC.Cut = esc, cut

DC.Colors = {
	red = 15548997, orange = 15105570, amber = 16705372, green = 5763719, blue = 5793266,
	purple = 9331455, sky = 3447003, grey = 9807270, dark = 5533306,
}
local COL = DC.Colors

-- ------------------------------------------------------------------ Steam pictures
-- Read from the public profile (no key needed) and kept while the server runs.

local pics, asking = {}, {}

-- fn(url or nil), at once when it is known. Never waits more than 4 seconds.
function P.SteamPicture(sid, fn)
	sid = tostring(sid or "")
	if not sid:match("^7656%d+$") then if fn then fn(nil) end return end
	local known = pics[sid]
	if known and (known.url or known.t > SysTime()) then if fn then fn(known.url) end return end
	local list = asking[sid]
	if list then if fn then list[#list + 1] = fn end return end
	list = { fn }
	asking[sid] = list
	local function answer(url)
		if asking[sid] ~= list then return end
		asking[sid] = nil
		pics[sid] = { url = url, t = SysTime() + 600 }
		for _, f in ipairs(list) do f(url) end
	end
	timer.Simple(4, function() answer(nil) end)
	http.Fetch("https://steamcommunity.com/profiles/" .. sid .. "?xml=1", function(body)
		answer(tostring(body or ""):match("<avatarFull>%s*<!%[CDATA%[(https://[^%]]+)%]%]>"))
	end, function() answer(nil) end)
end
hook.Add("PlayerInitialSpawn", "Praetor.SteamPicture", function(ply)
	if ply:IsBot() or not P.WebhookURL or not (P.WebhookURL("chat") or P.WebhookURL("punish")) then return end
	timer.Simple(8, function() if IsValid(ply) then P.SteamPicture(ply:SteamID64()) end end)
end)

-- ------------------------------------------------------------------ pieces

-- name in bold, SteamID under it, both leading to the profile
local function person(p)
	if not istable(p) then return nil end
	local sid = tostring(p.s or "")
	local name = "**" .. esc(cut(p.n or "?", 48)) .. "**"
	if sid:match("^%d+$") then
		return name .. "\n[" .. util.SteamIDFrom64(sid) .. "](https://steamcommunity.com/profiles/" .. sid .. ")"
	end
	if sid == "CONSOLE" then return "**" .. T("wh_console") .. "**" end
	return name
end

-- for the lists: only the name, which is the link
local function short(p)
	if not istable(p) then return "?" end
	local sid = tostring(p.s or "")
	local name = esc(cut(p.n or "?", 32))
	if sid:match("^%d+$") then return "[" .. name .. "](https://steamcommunity.com/profiles/" .. sid .. ")" end
	if sid == "CONSOLE" then return "**" .. T("wh_console") .. "**" end
	return "**" .. name .. "**"
end
DC.Person, DC.Short = person, short

local function people(t, fn)
	if not istable(t) then return nil end
	local list, out = t.n and { t } or t, {}
	for i, x in ipairs(list) do
		if i > 4 then out[#out + 1] = "+" .. (#list - 4) break end
		if istable(x) then out[#out + 1] = fn(x) end
	end
	return #out > 0 and table.concat(out, fn == short and ", " or "\n") or nil
end

local function quote(text) return "> " .. (esc(cut(text, 900)):gsub("\n", "\n> ")) end

-- "until Monday at 10:00", from a length in minutes
local function untilText(min)
	min = tonumber(min)
	if not min or min <= 0 then return nil end
	return "<t:" .. (os.time() + min * 60) .. ":R>"
end

-- ------------------------------------------------------------------ the cards
-- e = emoji, t = title (language key), c = colour, pic = whose picture (A or T)
-- body(args) -> { { name key, text, wide? } ... }, quote text, quote title

-- the length, and under it when it ends (Discord shows it in the reader's own time)
local function length(a, none)
	local v = a.V
	if v == nil or v == "" then v = T(none or "wh_perm") elseif v == "permanent" then v = T("wh_perm") end
	local ends = untilText(a.M)
	return "**" .. tostring(v) .. "**" .. (ends and "\n" .. ends or "")
end

local CARDS = {
	-- punishments
	l_ban = { e = "🔨", c = "red", pic = "T", body = function(a) return { { "wh_time", length(a) } }, a.V2, "wh_reason" end },
	l_ban_edit = { e = "✏️", c = "orange", pic = "T", body = function(a) return { { "wh_time", length(a) } }, a.V2, "wh_reason" end },
	l_unban = { e = "🕊️", c = "green", pic = "T" },
	l_kick = { e = "👢", c = "orange", pic = "T", body = function(a) return {}, a.V, "wh_reason" end },
	l_warn = { e = "⚠️", c = "amber", pic = "T", body = function(a) return { { "wh_points", "**" .. tostring(a.V2 or 1) .. "**" } }, a.V, "wh_reason" end },
	l_warn_del = { e = "🧽", c = "green", pic = "T" },
	l_mute = { e = "🔇", c = "orange", pic = "T", body = function(a) return { { "wh_time", length(a, "wh_until_removed") } } end },
	l_unmute = { e = "🔊", c = "green", pic = "T" },
	l_gag = { e = "🤐", c = "orange", pic = "T", body = function(a) return { { "wh_time", length(a, "wh_until_removed") } } end },
	l_ungag = { e = "🎙️", c = "green", pic = "T" },
	l_jail = { e = "⛓️", c = "orange", pic = "T", body = function(a) return { { "wh_time", length(a, "wh_until_removed") } }, a.V2, "wh_reason" end },
	l_unjail = { e = "🔓", c = "green", pic = "T" },
	l_sprayban = { e = "🎨", c = "orange", pic = "T" },
	l_unsprayban = { e = "🎨", c = "green", pic = "T" },
	l_note = { e = "📝", c = "grey", pic = "T", body = function(a) return {}, a.V, "wh_note" end },
	l_pv_done = { e = "🗳️", c = "orange", body = function(a) return { { "wh_target", "**" .. esc(a.S) .. "**" }, { "wh_action", "`" .. tostring(a.V) .. "`" } }, a.V2, "wh_reason" end },
	-- AutoMod
	l_automod = { e = "🛡️", c = "amber", pic = "A", who = "wh_player", body = function(a) return { { "wh_word", "`" .. tostring(a.V):gsub("`", "'") .. "`" }, { "wh_done", T("wh_am_" .. tostring(P.Setting("automod_action")), nil, "-") } }, a.V2, "wh_message" end },
	l_automod_img = { e = "🖼️", c = "amber", pic = "A", who = "wh_player", body = function(a) return { { "wh_word", "`" .. tostring(a.V):gsub("`", "'") .. "`" }, { "wh_done", T("wh_am_" .. tostring(P.Setting("automod_action")), nil, "-") }, { "wh_link", "`" .. cut(tostring(a.V2):gsub("`", "'"), 400) .. "`", true } } end },
	l_automod_ws = { e = "🧥", c = "amber", pic = "A", who = "wh_player", body = function(a) return { { "wh_word", "`" .. tostring(a.V):gsub("`", "'") .. "`" }, { "wh_item", esc(a.V2), true } } end },
	-- reports and support rooms
	l_report = { e = "🚩", c = "red", pic = "T", who = "wh_reporter", target = "wh_reported", body = function(a) return {}, a.V, "wh_reason" end },
	l_report_claim = { e = "🙋", c = "sky", who = "wh_staff", body = function(a) return { { "wh_report", "**#" .. tostring(a.V) .. "**" } } end },
	l_report_drop = { e = "↩️", c = "grey", who = "wh_player", body = function(a) return { { "wh_report", "**#" .. tostring(a.V) .. "**" } } end },
	l_report_close = { e = "✅", c = "green", who = "wh_staff", body = function(a) return { { "wh_report", "**#" .. tostring(a.V) .. "**" } }, a.V2, "wh_verdict" end },
	l_sit_start = { e = "🎧", c = "sky", who = "wh_staff", target = "wh_with", body = function(a) return { { "wh_room", esc(room(a.V)) } } end },
	l_sit_end = { e = "🚪", c = "grey", who = "wh_staff", body = function(a) return { { "wh_room", esc(room(a.V)) }, { "wh_lasted", "**" .. tostring(a.V2) .. "**" } } end },
	-- ranks
	l_setrank = { e = "👑", c = "purple", pic = "T", body = function(a)
		local function name(id) local r = P.Ranks[id or ""] return esc(r and r.display or id or "?") end
		local f = { { "wh_rank", (a.O and name(a.O) .. "  →  " or "") .. "**" .. name(a.V) .. "**" } }
		if a.V2 and a.V2 ~= "" then f[#f + 1] = { "wh_time", "**" .. esc(a.V2) .. "**" } end
		return f
	end },
	l_userperms = { e = "🔑", c = "purple", pic = "T" },
	l_rank_create = { e = "➕", c = "purple", body = function(a) return { { "wh_rank", "**" .. esc(a.V) .. "**" } } end },
	l_rank_update = { e = "🛠️", c = "purple", body = function(a) return { { "wh_rank", "**" .. esc(a.V) .. "**" } } end },
	l_rank_delete = { e = "🗑️", c = "orange", body = function(a) return { { "wh_rank", "**" .. esc(a.V) .. "**" } } end },
	l_rank_rename = { e = "✏️", c = "purple", body = function(a) return { { "wh_before", esc(a.V) }, { "wh_after", "**" .. esc(a.V2) .. "**" } } end },
	l_tag = { e = "🏷️", c = "purple", pic = "T", body = function(a) return { { "wh_tag", "**" .. esc(a.V) .. "**" } } end },
	l_title = { e = "🎖️", c = "purple", pic = "T", body = function(a) return { { "wh_title", "**" .. esc(a.V) .. "**" } } end },
	-- security
	l_ac_owner = { e = "🧊", c = "red", pic = "A", who = "wh_player", body = function(a) return { { "wh_props", "**" .. tostring(a.V) .. "**" }, { "wh_tick", "`" .. tostring(a.S) .. "`" } } end },
	l_ac_owner_rm = { e = "🧹", c = "red", pic = "A", who = "wh_player", body = function(a) return { { "wh_props", "**" .. tostring(a.V) .. "**" }, { "wh_tick", "`" .. tostring(a.S) .. "`" } } end },
	l_ac_freeze = { e = "🧊", c = "orange", body = function(a) return { { "wh_props", "**" .. tostring(a.V) .. "**" }, { "wh_tick", "`" .. tostring(a.S) .. "`" }, { "wh_owners", esc(a.V2 ~= "" and a.V2 or "-"), true } } end },
	l_ac_freezeall = { e = "🧊", c = "red", body = function(a) return { { "wh_props", "**" .. tostring(a.V) .. "**" }, { "wh_tick", "`" .. tostring(a.S) .. "`" } } end },
	l_ac_remove = { e = "🧹", c = "red", body = function(a) return { { "wh_props", "**" .. tostring(a.V) .. "**" } } end },
	l_ac_recovered = { e = "💚", c = "green", body = function(a) return { { "wh_lasted", "**" .. tostring(a.V) .. "s**" } } end },
	l_rcon = { e = "⌨️", c = "orange", pic = "A", body = function(a) return { { "wh_command", "`" .. cut(tostring(a.V):gsub("`", "'"), 600) .. "`", true } } end },
	l_alt = { e = "👥", c = "amber", pic = "A", who = "wh_player", body = function(a) return { { "wh_same", esc(a.V), true } } end },
	l_alt_banned = { e = "🚨", c = "red", pic = "A", who = "wh_player", body = function(a) return { { "wh_same", esc(a.V), true }, { "wh_banned", "**" .. esc(a.V2) .. "**" } } end },
}

local CAT_EMOJI = { punish = "🔨", automod = "🛡️", report = "🚩", rank = "👑", security = "🚨", settings = "⚙️" }
local CAT_COLOR = { punish = "red", automod = "amber", report = "sky", rank = "purple", security = "red", settings = "grey" }

-- "l_ban" -> the title "Player banned" (wt_ban), or the name of the category
local function titleOf(cat, key) return T("wt_" .. key:sub(3), nil, T("logcat_" .. cat)) end

-- settings: each one with its name in the menu and the new value
local function settingLines(v)
	local out = {}
	for k in tostring(v or ""):gmatch("[^,%s]+") do
		local val = P.Setting(k)
		local show
		if P.PrivateSettings and P.PrivateSettings[k] then show = T("wh_hidden")
		elseif isbool(val) then show = val and "🟢 " .. T("wh_on") or "⚫ " .. T("wh_off")
		elseif istable(val) then show = "..."
		else show = "`" .. cut(tostring(val or ""):gsub("[`\n]", " "), 80) .. "`" end
		local name = T("set_" .. k, nil, "")
		if name == "" then name = T("dc_" .. (k:match("^webhook_url_(.+)$") or ""), nil, "") end
		out[#out + 1] = "▸ **" .. esc(name ~= "" and name or k) .. "**  " .. show
		if #out >= 15 then out[#out + 1] = "..." break end
	end
	return table.concat(out, "\n")
end

-- the card of a log line; `done(embed)` because the picture may take a moment
function DC.Card(cat, key, args, done)
	local c = CARDS[key] or {}
	local e = {
		title = (c.e or CAT_EMOJI[cat] or "📄") .. "  " .. titleOf(cat, key),
		color = COL[c.c or CAT_COLOR[cat]] or COL.grey, fields = {},
	}
	local function field(k, v, wide)
		if v and v ~= "" then e.fields[#e.fields + 1] = { name = T(k), value = cut(v, 1000), inline = not wide } end
	end
	if istable(args.A) then field(c.who or "wh_staff", person(args.A)) end
	if args.T then
		local self = istable(args.T) and istable(args.A) and args.T.s and args.T.s == args.A.s
		field(c.target or "wh_player", self and T("wh_self") or people(args.T, person))
	end
	local text, textKey
	if c.body then
		local f
		f, text, textKey = c.body(args)
		for _, x in ipairs(f or {}) do field(x[1], x[2], x[3]) end
	elseif key == "l_settings" then e.description = settingLines(args.V)
	elseif not CARDS[key] then e.description = cut(esc(T(key, args)), 900) end
	if text and P.Trim(tostring(text)) ~= "" then field(textKey, quote(text), true) end
	local who = c.pic and args[c.pic]
	P.SteamPicture(istable(who) and who.s or nil, function(url)
		if url then e.thumbnail = { url = url } end
		done(e)
	end)
end

-- the card of something from the security tab
function DC.Alert(kind, name, sid, info, done)
	local e = {
		title = "🚨  " .. T("security_alert"), color = COL.red, fields = {},
		description = "**" .. esc(T("sec_" .. tostring(kind), nil, tostring(kind))) .. "**",
	}
	if sid ~= "SERVER" then e.fields[1] = { name = T("wh_player"), value = person({ n = name, s = sid }), inline = true } end
	if info and info ~= "" then e.fields[#e.fields + 1] = { name = T("wh_details"), value = quote(info), inline = false } end
	P.SteamPicture(sid, function(url)
		if url then e.thumbnail = { url = url } end
		done(e)
	end)
end

-- ------------------------------------------------------------------ the lists

local LINE_EMOJI = {
	l_cmd = "⌨️", l_duty_on = "🟢", l_duty_off = "⚫", l_join = "🟢", l_leave = "🔴", l_connecting = "🔄", l_ban_try = "⛔",
	l_kill = "💀", l_kill_hs = "🎯", l_kill_role = "💀", l_kill_role_hs = "🎯", l_suicide = "☠️", l_propkill = "📦", l_runover = "🚗", l_npckill = "👾", l_died = "☠️",
	l_job = "💼", l_job_first = "💼", l_arrest = "🚓", l_unarrest = "🔓", l_wanted = "🔎", l_unwanted = "✅", l_warrant = "📜", l_confiscate = "🔫", l_lockpick = "🗝️", l_lockpick_owner = "🗝️",
	l_buy = "🛒", l_door_buy = "🚪", l_door_sell = "🚪", l_money_give = "💵", l_money_drop = "💸", l_money_pick = "💰", l_cheque = "🧾", l_cheque_cash = "🧾", l_lottery = "🎟️", l_lottery_win = "🏆",
	l_rename = "✏️", l_noclip_on = "🪽", l_noclip_off = "🪽", l_vehicle_in = "🚗", l_vehicle_in_other = "🚗", l_physgun_ply = "🧲", l_spray = "🎨",
	l_round_start = "🏁", l_round_end = "🏁", l_round_traitors = "🔪", l_round_innocents = "🛡️", l_round_time = "⏰",
}
local LIST = {
	cmd = { e = "⌨️", c = "blue" }, conn = { e = "🚪", c = "green" }, kill = { e = "💀", c = "dark" }, rp = { e = "🏙️", c = "sky" },
	money = { e = "💰", c = "amber" }, player = { e = "👤", c = "grey" }, round = { e = "🏁", c = "purple" },
}
function DC.IsList(cat) return LIST[cat] ~= nil end

function DC.Line(key, args)
	local text
	if key == "l_cmd" then
		local line = P.Trim("!" .. tostring(args.V or "") .. " " .. tostring(args.V2 or "")):gsub("`", "'")
		text = short(args.A) .. "  `" .. cut(line, 140) .. "`"
		local same = istable(args.T) and istable(args.A) and #args.T == 1 and args.T[1].s == args.A.s
		if args.T and not same then text = text .. "  →  " .. (people(args.T, short) or "") end
		if args.S then text = text .. "  *(" .. T("silent") .. ")*" end
	else
		-- the sentence of the log, with the names as links
		local a = {}
		for k, v in pairs(args) do
			if istable(v) then a[k] = { n = people(v, short) or "?" } else a[k] = esc(cut(v, 160)) end
		end
		text = T(key, a)
	end
	return "<t:" .. os.time() .. ":T> " .. (LINE_EMOJI[key] or "▸") .. " " .. text
end

function DC.List(cat, lines)
	local l = LIST[cat] or { e = "📄", c = "grey" }
	return { title = l.e .. "  " .. T("logcat_" .. cat), color = COL[l.c], description = table.concat(lines, "\n") }
end
