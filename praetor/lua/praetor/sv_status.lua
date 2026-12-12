-- Praetor: live server status on Discord. One message in the status channel that
-- Praetor keeps editing (it never fills the channel): players, staff online, map, how
-- the server is running, average ping, uptime, the peak of the day, open reports and who
-- is online. Also keeps the numbers of the day that the TAB shows.
local P = Praetor

-- ------------------------------------------------------------------ numbers of the day

local day -- { d = 20261211, peak = 12, n = 40, seen = { s7656... = 1 } }
local function today() return tonumber(os.date("%Y%m%d")) end
local function publish()
	SetGlobal2Int("pr_peak", day.peak or 0)
	SetGlobal2Int("pr_unique", day.n or 0)
end
local function dayStats()
	if not day then day = P.DB.Get("day_stats", {}) end
	if day.d ~= today() then day = { d = today(), peak = 0, n = 0, seen = {} } end
	day.seen = istable(day.seen) and day.seen or {}
	return day
end
local function saveDay()
	P.DB.Set("day_stats", day)
	publish()
end
local function countPlayers(ply)
	local d = dayStats()
	local online = player.GetHumans()
	d.peak = math.max(d.peak or 0, #online)
	for _, p in ipairs(IsValid(ply) and { ply } or online) do
		local sid = not p:IsBot() and p:SteamID64()
		if sid and not d.seen["s" .. sid] then
			d.seen["s" .. sid] = 1
			d.n = (d.n or 0) + 1
		end
	end
	saveDay()
end
hook.Add("PlayerInitialSpawn", "Praetor.DayStats", function(ply)
	timer.Simple(0, function() if IsValid(ply) then countPlayers(ply) end end)
end)
timer.Create("Praetor.DayStats", 120, 0, function() if day and day.d ~= today() then countPlayers() end end)
hook.Add("InitPostEntity", "Praetor.DayStats", function() countPlayers() end)

-- how many ticks really happen each second: the FPS of the server
local ticks, since, rate = 0, SysTime(), nil
hook.Add("Tick", "Praetor.Rate", function()
	ticks = ticks + 1
	local t = SysTime() - since
	if t >= 10 then
		local now = ticks / t
		rate = rate and rate * 0.4 + now * 0.6 or now
		ticks, since = 0, SysTime()
		SetGlobal2Float("pr_rate", math.Round(rate, 1))
		SetGlobal2Float("pr_up", SysTime() - CurTime())
	end
end)

function P.ServerRate()
	local want = 1 / engine.TickInterval()
	return math.min(rate or want, want), want
end

-- ------------------------------------------------------------------ the message

local function T(k, a) return P.LText(P.Setting("webhook_lang"), k, a) end
local function esc(s) return (tostring(s or ""):gsub("([\\%*_~`|>%[%]])", "\\%1")) end

-- 0 good, 1 so-so, 2 bad
local DOT = { [0] = "🟢", [1] = "🟡", [2] = "🔴" }
local COL = { [0] = 5557386, [1] = 16761930, [2] = 16733288 }

local function span(sec)
	sec = math.max(0, math.floor(sec))
	local d, h, m = math.floor(sec / 86400), math.floor(sec % 86400 / 3600), math.floor(sec % 3600 / 60)
	if d > 0 then return d .. "d " .. h .. "h" end
	if h > 0 then return h .. "h " .. m .. "m" end
	return m .. "m"
end

local function gauge(n, max)
	local full = math.Clamp(math.floor(n / math.max(1, max) * 10 + 0.5), n > 0 and 1 or 0, 10)
	return string.rep("▰", full) .. string.rep("▱", 10 - full)
end

-- names in one field: at most 1000 characters, "+N" for the rest
local function nameList(list)
	local out, len = {}, 0
	for i, line in ipairs(list) do
		if len + #line > 940 then out[#out + 1] = "+" .. (#list - i + 1) break end
		out[#out + 1] = line
		len = len + #line + 3
	end
	return table.concat(out, " · ")
end

function P.StatusEmbed(left, offline)
	local humans = {}
	for _, p in ipairs(player.GetHumans()) do if p ~= left then humans[#humans + 1] = p end end
	local max = game.MaxPlayers()
	local ping, staff, names = 0, {}, {}
	for _, p in ipairs(humans) do
		ping = ping + p:Ping()
		local r = P.RankOf(p)
		if P.IsStaff(p) then staff[#staff + 1] = "**" .. esc(p:Nick()) .. "** (" .. esc(r and (r.display or r.name) or p:GetUserGroup()) .. ")" end
		names[#names + 1] = esc(p:Nick())
	end
	table.sort(names, function(a, b) return a:lower() < b:lower() end)
	ping = #humans > 0 and math.Round(ping / #humans) or 0
	local fps, want = P.ServerRate()
	local fl = fps >= want * 0.95 and 0 or fps >= want * 0.75 and 1 or 2
	local pl = ping <= 80 and 0 or ping <= 150 and 1 or 2
	local worst = offline and 2 or math.max(fl, #humans > 0 and pl or 0)
	local d = dayStats()
	local now = os.time()

	local e = {
		title = P.Str(GetHostName() ~= "" and GetHostName() or "Garry's Mod", 200),
		color = COL[worst], timestamp = os.date("!%Y-%m-%dT%H:%M:%SZ"),
		footer = { text = T("ws_footer") }, fields = {},
	}
	if offline then
		e.description = "🔴 **" .. T("ws_offline") .. "**\n" .. T("ws_since", { V = "<t:" .. now .. ":R>" })
		return e
	end
	local state = fl == 0 and "ws_ok" or fl == 1 and "ws_slow" or "ws_bad"
	e.description = DOT[fl] .. " **" .. T(state) .. "**\n" .. T("ws_updated", { V = "<t:" .. now .. ":R>" })
	local function field(k, v, wide) e.fields[#e.fields + 1] = { name = T(k), value = v ~= "" and v or "-", inline = not wide } end
	field("ws_players", "**" .. #humans .. "** / " .. max .. "\n" .. gauge(#humans, max))
	field("ws_staff", "**" .. #staff .. "** " .. T("ws_online"))
	field("ws_map", "`" .. game.GetMap() .. "`\n" .. esc((GAMEMODE and GAMEMODE.Name) or engine.ActiveGamemode()))
	field("ws_fps", DOT[fl] .. " **" .. math.Round(fps) .. "** / " .. math.Round(want) .. "\n" .. T("ws_q" .. fl))
	field("ws_ping", #humans > 0 and (DOT[pl] .. " **" .. ping .. " ms**\n" .. T("ws_q" .. pl)) or "-")
	field("ws_up", "**" .. span(SysTime()) .. "**\n" .. T("ws_maptime", { V = span(CurTime()) }))
	field("ws_today", T("ws_today_v", { V = d.peak or 0, V2 = d.n or 0 }))
	local open = P.OpenReportCount and P.OpenReportCount()
	if open then field("ws_reports", (open > 0 and "**" .. open .. "**" or "0")) end
	local ip = game.GetIPAddress and game.GetIPAddress() or ""
	if P.Setting("webhook_status_ip") and ip ~= "" and not ip:find("^0%.0%.0%.0") and not ip:find("^loopback") then field("ws_connect", "`connect " .. ip .. "`") end
	if #staff > 0 then field("ws_staffnow", nameList(staff), true) end
	if P.Setting("webhook_status_list") and #names > 0 then field("ws_list", nameList(names), true) end
	return e
end

-- ------------------------------------------------------------------ keeping it up to date

local busy, again, lastTry, fails = false, false, 0, 0

-- `answer` (optional) gets the code and the text of Discord, for the test button
function P.StatusUpdate(left, offline, answer)
	if not P.WebhookPost then return end
	if busy and not offline then again = true if answer then answer(-4, "") end return end
	local url = P.WebhookURL("status")
	if not url then if answer then answer(-1, "") end return end
	local ok, embed = pcall(P.StatusEmbed, left, offline)
	if not ok then
		MsgC(Color(220, 80, 80), "[Praetor] status: ", tostring(embed), "\n")
		if answer then answer(-3, tostring(embed)) end
		return
	end
	local saved = P.DB.Get("status_msg", {}) or {}
	local edit = saved.url == url and isstring(saved.id) and saved.id:sub(2) or nil
	busy, lastTry = true, CurTime()
	local function done(code, resp)
		busy = false
		-- somebody deleted the message: a new one is posted
		-- (Discord says "Unknown Message"; a 404 of anything else is another problem)
		if edit and code == 404 and tostring(resp):find("10008", 1, true) and not offline then
			P.DB.Set("status_msg", {})
			P.StatusUpdate(nil, nil, answer)
			return
		end
		if code >= 200 and code < 300 then
			fails = 0
			if not edit then
				-- the id of the message (the webhook's own id also comes in the answer)
				local own = url:match("/webhooks/(%d+)/")
				for id in tostring(resp or ""):gmatch('"id"%s*:%s*"(%d+)"') do
					if id ~= own then P.DB.Set("status_msg", { url = url, id = "m" .. id }) break end
				end
			end
		else
			fails = fails + 1
			if not answer and fails == 3 then P.WebhookAnswer(nil, nil, code, resp) end
		end
		if answer then answer(code, resp) end
		if again and not offline then again = false timer.Simple(3, function() P.StatusUpdate() end) end
	end
	P.WebhookPost({ embed }, done, { url = url, edit = edit, wait = not edit })
end

timer.Create("Praetor.Status", 5, 0, function()
	if not P.Setting("webhook_status") or not P.WebhookURL or not P.WebhookURL("status") then return end
	local every = math.Clamp(tonumber(P.Setting("webhook_status_secs")) or 60, 30, 3600)
	-- after several failures in a row it slows down instead of insisting
	if fails >= 3 then every = math.max(every, 600) end
	if CurTime() - lastTry < every and lastTry > 0 then return end
	P.StatusUpdate()
end)

-- an empty server sleeps and its timers stop: the last one to leave updates it
hook.Add("PlayerDisconnected", "Praetor.Status", function(ply)
	if ply:IsBot() or not P.Setting("webhook_status") or not P.WebhookURL or not P.WebhookURL("status") then return end
	if #player.GetHumans() <= 1 then busy = false P.StatusUpdate(ply) end
end)
hook.Add("ShutDown", "Praetor.Status", function()
	if P.Setting("webhook_status") and P.WebhookURL and P.WebhookURL("status") then P.StatusUpdate(nil, true) end
end)
