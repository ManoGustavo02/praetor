-- Praetor: Discord webhooks. Log lines of the chosen categories are sent to the
-- channel of their subject (see sh_discord.lua); how they look is in
-- sv_dcembed.lua. Lines are queued and sent a few at a time so Discord's rate limit
-- is respected. The links never reach players.
local P = Praetor

-- Discord's protection refuses many GMod servers before it even reads the link (403,
-- code 40333), and the game doesn't let an addon change how it identifies itself. So a
-- message has three ways to go, tried in order; the one that worked goes first next time:
--   module  gmsv_reqwest or gmsv_chttp, if the owner installed one
--   relay   the owner's own relay (Discord tab), a small page that passes messages on
--   direct  the HTTP of the game
for _, m in ipairs({ "reqwest", "chttp" }) do
	if util.IsBinaryModuleInstalled and util.IsBinaryModuleInstalled(m) then pcall(require, m) end
end
local AGENT = "Praetor/" .. tostring(P.Version or "1") .. " (Garry's Mod server)"
local lastRoute
local function routes(url)
	local out = {}
	local mod = isfunction(_G.reqwest) and _G.reqwest or isfunction(_G.CHTTP) and _G.CHTTP or nil
	if mod then out[#out + 1] = { id = "module", send = mod, url = url, headers = { ["User-Agent"] = AGENT } } end
	local relay = P.CleanRelay(P.Setting("webhook_relay"))
	local path = url:match("^https://[%w%.]+(/api/.+)$")
	if relay and path then out[#out + 1] = { id = "relay", send = HTTP, url = relay .. path } end
	out[#out + 1] = { id = "direct", send = HTTP, url = url }
	for i, r in ipairs(out) do
		if r.id == lastRoute then table.insert(out, 1, table.remove(out, i)) break end
	end
	return out
end

-- "https://name.workers.dev/" -> "https://name.workers.dev"; nil if it is not an address
function P.CleanRelay(s)
	if not isstring(s) then return nil end
	s = (P.Trim(s):gsub("/+$", ""))
	if s == "" or not s:match("^https://[%w%-]+%.[%w%-%.]+$") or s:find("discord", 1, true) then return nil end
	return s
end

-- an answer that is not from Discord: its protection, the relay or the network
local function blocked(code, resp)
	if code == 0 then return true end
	local js = isstring(resp) and resp:sub(1, 1) == "{" and util.JSONToTable(resp) or nil
	local dc = istable(js) and tonumber(js.code) or nil
	if dc == 40333 then return true end
	return not istable(js) and (code == 401 or code == 403 or code == 404 or code == 405)
end

local HOSTS = { ["discord.com"] = true, ["discordapp.com"] = true, ["ptb.discord.com"] = true, ["canary.discord.com"] = true }

-- Accepts the link the way Discord gives it and the usual variations people
-- paste: /api/v10/webhooks/..., a slash at the end, spaces around it, and a
-- ?thread_id=... (a thread or a forum post). Returns the clean link or nil.
function P.NormalizeWebhook(url)
	if not isstring(url) then return nil end
	url = (P.Trim(url):gsub("^http://", "https://"))
	local host, rest = url:match("^https://([%w%.]+)(/.*)$")
	if not host or not HOSTS[host:lower()] then return nil end
	local path, query = rest:match("^([^%?#]*)%??([^#]*)")
	path = (path or ""):gsub("/+$", "")
	local id, token = path:match("^/api/webhooks/(%d+)/([%w_%-]+)$")
	if not id then id, token = path:match("^/api/v%d+/webhooks/(%d+)/([%w_%-]+)$") end
	if not id then return nil end
	local out = "https://" .. host:lower() .. "/api/webhooks/" .. id .. "/" .. token
	local thread = (query or ""):match("thread_id=(%d+)")
	if thread then out = out .. "?thread_id=" .. thread end
	return out
end

function P.ValidWebhook(url) return P.NormalizeWebhook(url) ~= nil end

local function lang() return P.Setting("webhook_lang") end

local function esc(s)
	return (tostring(s or ""):gsub("([\\%*_~`|>%[%]])", "\\%1"))
end

local function cut(s, n)
	s = tostring(s or "")
	if #s <= n then return s end
	return P.Str(s, n - 3) .. "..."
end

-- the name shown on the messages: Discord refuses an empty one and any name
-- with "discord" or "clyde" in it (the whole message fails with 400)
local function hookName()
	local n = P.Trim(tostring(P.Setting("webhook_name") or ""))
	n = n:gsub("[Dd][Ii][Ss][Cc][Oo][Rr][Dd]", ""):gsub("[Cc][Ll][Yy][Dd][Ee]", "")
	n = P.Trim(n)
	if n == "" then return nil end
	return cut(n, 80)
end

-- the footer with the server name (Discord refuses an empty footer)
function P.WebhookFooter()
	local h = P.Trim(tostring(GetHostName and GetHostName() or ""))
	if h == "" then return nil end
	return { text = cut(h, 120) .. "  •  " .. game.GetMap() }
end

-- a message for the staff that says what went wrong, from Discord's answer.
-- Codes below 1 are Praetor's own: 0 no answer, -1 bad link, -2/-3 internal.
function P.WebhookError(code, resp)
	code = tonumber(code) or 0
	resp = isstring(resp) and resp or ""
	if code == -1 then return "err_wh_badurl" end
	if code == -4 then return "err_wh_wait" end
	if code < 0 then return "err_wh_internal" end
	if code == 0 then return "err_wh_noconn", { V = cut(resp ~= "" and resp or "-", 80) } end
	local info = util.JSONToTable(resp)
	local msg = istable(info) and isstring(info.message) and info.message or nil
	local low = resp:lower()
	-- refused by the protection in front of Discord, not by Discord itself
	if istable(info) and tonumber(info.code) == 40333 then return "err_wh_blocked", { V = code } end
	if low:find("<html", 1, true) or low:find("cloudflare", 1, true) then return "err_wh_blocked", { V = code } end
	if code == 401 or code == 403 or code == 404 then return "err_wh_gone", { V = code } end
	if code == 429 then return "err_wh_rate" end
	if code == 400 and (istable(info) and (info.code == 220001 or info.code == 220003) or (msg and msg:lower():find("thread", 1, true))) then
		return "err_wh_forum"
	end
	if code >= 400 and code < 500 then return "err_wh_refused", { V = code, S = cut(msg or "-", 120) } end
	return "err_webhook", { V = code }
end

-- ------------------------------------------------------------------ links and sending

-- the link of a channel (sh_discord.lua): its own, or the main one; nil = none
function P.WebhookURL(ch)
	local own = ch and P.Setting("webhook_url_" .. ch) or ""
	return P.NormalizeWebhook(own ~= "" and own or P.Setting("webhook_url"))
end

-- sends a request through the routes until one gets an answer that is really from Discord
local function request(base, method, body, auth, finish)
	local list, first = routes(base), nil
	local function try(i)
		local r = list[i]
		local replied = false
		local function reply(code, resp)
			if replied then return end
			replied = true
			if blocked(code, resp) then
				if lastRoute == r.id then lastRoute = nil end
				-- of all the failures, the block is the one the owner can do something about
				if not first or (first[1] == 0 and code ~= 0) then first = { code, resp } end
				if list[i + 1] then try(i + 1) return end
				finish(first[1], first[2])
				return
			end
			lastRoute = r.id
			finish(code, resp)
		end
		local headers = table.Copy(r.headers or {})
		if auth then headers.Authorization = auth end
		local ok, res = pcall(r.send, {
			url = r.url, method = method, type = body and "application/json" or nil, body = body, headers = headers,
			success = function(code, resp) reply(tonumber(code) or 0, resp) end,
			failed = function(reason) reply(0, tostring(reason)) end,
		})
		if not ok then reply(0, tostring(res)) elseif res == false then reply(0, "HTTP refused") end
	end
	try(1)
end

-- reads something from Discord: path = "/api/...", done(code, table or nil, text)
function P.DiscordGet(path, auth, done)
	request("https://discord.com" .. path, "GET", nil, auth, function(code, resp)
		local js = isstring(resp) and resp:match("^%s*[%[{]") and util.JSONToTable(resp, false, true) or nil
		done(code, istable(js) and js or nil, resp)
	end)
end

-- opts: url (default: the main link), edit = id of a message to change instead of
-- sending a new one, wait = Discord answers with the message it created,
-- as = { name, picture } and content for a message written "by" someone
local function post(embeds, done, opts)
	opts = opts or {}
	-- the answer is given once, whatever the HTTP library does
	local answered = false
	local function finish(code, resp)
		if answered then return end
		answered = true
		if done then done(code, resp) end
	end
	local url = P.NormalizeWebhook(opts.url or P.Setting("webhook_url"))
	if not url then finish(-1, "invalid link") return end
	local base, thread = url:match("^([^%?]+)%??(.*)$")
	local query = thread ~= "" and { thread } or {}
	if opts.edit then base = base .. "/messages/" .. opts.edit elseif opts.wait then query[#query + 1] = "wait=true" end
	if #query > 0 then base = base .. "?" .. table.concat(query, "&") end
	for _, e in ipairs(embeds or {}) do
		if e.description == "" then e.description = nil end
		if istable(e.fields) and #e.fields == 0 then e.fields = nil end
	end
	local msg = { embeds = embeds, content = opts.content }
	if opts.as then msg.username, msg.avatar_url = opts.as.name, opts.as.picture
	elseif not opts.edit then msg.username = hookName() end
	local body = util.TableToJSON(msg)
	if not isstring(body) or body:sub(-1) ~= "}" then finish(-2, "json") return end
	-- integers must not leave as 123.0, and nobody can be pinged by a log line
	body = body:gsub('"color":(%d+)%.0+', '"color":%1')
	body = body:sub(1, -2) .. ',"allowed_mentions":{"parse":[]}}'
	request(base, opts.edit and "PATCH" or "POST", body, nil, finish)
end

P.WebhookPost = post

-- one queue per link: a slow or broken channel never holds the others
local queues = {}
local warned = {}

local function weight(e)
	local n = #(e.title or "") + #(e.description or "") + 140
	for _, f in ipairs(e.fields or {}) do n = n + #f.name + #f.value end
	return n
end

local function pump(url, q)
	local now = CurTime()
	if #q == 0 or now < (q.busy or 0) or now < (q.wait or 0) then return end
	local batch, embeds = {}, {}
	-- Discord takes 6000 letters in all the cards of a message together
	local size = 0
	while #batch < 5 and q[1] do
		size = size + weight(q[1].e)
		if size > 5600 and #batch > 0 then break end
		local item = table.remove(q, 1)
		batch[#batch + 1] = item
		embeds[#embeds + 1] = table.Copy(item.e)
	end
	q.busy = now + 20
	post(embeds, function(code, resp)
		q.busy = 0
		if code == 429 then
			for i = #batch, 1, -1 do table.insert(q, 1, batch[i]) end
			local info = util.JSONToTable(resp or "") or {}
			q.wait = CurTime() + math.Clamp(tonumber(info.retry_after) or 5, 1, 60)
		elseif code < 200 or code >= 300 then
			q.wait = CurTime() + 15
			-- no answer or a Discord hiccup (5xx): the lines are tried again, 3 times at most
			if code == 0 or code >= 500 then
				for i = #batch, 1, -1 do
					local item = batch[i]
					item.tries = (item.tries or 0) + 1
					if item.tries < 3 then table.insert(q, 1, item) end
				end
			end
			if (warned[url] or 0) < CurTime() then
				warned[url] = CurTime() + 300
				local key, args = P.WebhookError(code, resp)
				MsgC(Color(230, 120, 60), "[Praetor] Discord webhook failed (", tostring(code), "): ", P.LText("en", key, args), "\n")
			end
		end
	end, { url = url })
end

timer.Create("Praetor.Webhook", 2.5, 0, function()
	for url, q in pairs(queues) do
		if #q == 0 and CurTime() > (q.busy or 0) and CurTime() > (q.wait or 0) then queues[url] = nil else pump(url, q) end
	end
end)

local function enqueue(url, embed)
	embed.timestamp = embed.timestamp or os.date("!%Y-%m-%dT%H:%M:%SZ")
	embed.footer = P.WebhookFooter()
	local q = queues[url]
	if not q then q = {} queues[url] = q end
	q[#q + 1] = { e = embed }
	while #q > 120 do table.remove(q, 1) end
end

local function push(embed, channel)
	local url = P.WebhookURL(channel)
	if url then enqueue(url, embed) end
end
P.WebhookPush = push

-- ------------------------------------------------------------------ log lines

-- what happens all the time is gathered for a few seconds and goes as one list
local lists = {} -- [link .. category] = { url, cat, lines, size, t }

local function flushList(k)
	local l = lists[k]
	lists[k] = nil
	if l and #l.lines > 0 then enqueue(l.url, P.DC.List(l.cat, l.lines)) end
end
local function addLine(url, cat, text)
	local k = url .. cat
	local l = lists[k]
	if l and l.size + #text > 3600 then flushList(k) l = nil end
	if not l then l = { url = url, cat = cat, lines = {}, size = 0, t = CurTime() } lists[k] = l end
	l.lines[#l.lines + 1] = text
	l.size = l.size + #text + 1
	if #l.lines >= 20 then flushList(k) end
end
timer.Create("Praetor.WebhookLists", 1, 0, function()
	for k, l in pairs(lists) do if CurTime() - l.t >= 6 then flushList(k) end end
end)
hook.Add("ShutDown", "Praetor.WebhookLists", function()
	for k in pairs(lists) do flushList(k) end
	for url, q in pairs(queues) do q.busy, q.wait = 0, 0 pump(url, q) end
end)

local SKIP = { dmg = true, prop = true, tool = true, dupe = true, chat = true } -- chat: sv_livechat.lua
local punishTick = {}
local secTick = {} -- what already went as a log line in this tick

hook.Add("Praetor.Logged", "Praetor.Webhook", function(cat, key, args)
	if SKIP[cat] then return end
	local url = P.WebhookURL(P.DiscordByCat[cat])
	if not url then return end
	local a = istable(args.A) and args.A or nil
	if cat == "punish" and a then punishTick[a.s or ""] = engine.TickCount() end
	if cat == "security" then secTick[engine.TickCount()] = true end
	if not P.Setting("webhook_" .. cat) then return end
	-- a ban already arrives as "punish": in the same Discord channel the "command
	-- used" line for it would be a copy
	if key == "l_cmd" and a and P.Setting("webhook_punish") and url == P.WebhookURL("punish") and punishTick[a.s or ""] == engine.TickCount() then return end
	if P.DC.IsList(cat) then addLine(url, cat, P.DC.Line(key, args)) return end
	P.DC.Card(cat, key, args, function(e) enqueue(url, e) end)
end)

hook.Add("Praetor.SecurityEvent", "Praetor.Webhook", function(kind, name, sid, info)
	if not P.Setting("webhook_security") or not P.WebhookURL("security") then return end
	if tostring(kind):sub(1, 6) == "cheat_" then return end -- cheat alerts have a card of their own
	-- many of these also write a log line, with more details: only one of the two goes
	local tick = engine.TickCount()
	timer.Simple(0, function()
		if secTick[tick] then return end
		P.DC.Alert(kind, name, sid, info, function(e) push(e, "security") end)
	end)
	timer.Simple(5, function() secTick[tick] = nil end)
end)

-- ------------------------------------------------------------------ test button

-- tells the staff member how the request went (and the console, for the owner)
function P.WebhookAnswer(ply, okKey, code, resp)
	if code >= 200 and code < 300 then
		if IsValid(ply) then P.Notify(ply, okKey, nil, "ok") end
		return
	end
	local key, args = P.WebhookError(code, resp)
	MsgC(Color(230, 120, 60), "[Praetor] webhook (", tostring(code), "): ", P.LText("en", key, args), "  ", tostring(resp or ""):sub(1, 200), "\n")
	if IsValid(ply) then P.Notify(ply, key, args) end
end

-- data.ch: the channel to test; without it, every different link in use gets one
P.Receive("webhook_test", { perm = "settings", owner = true, rate = 0.5 }, function(ply, data)
	local ch = isstring(data.ch) and data.ch or nil
	local L = lang()
	if ch == "status" then
		if not P.WebhookURL("status") then P.Notify(ply, "err_webhook_none") return end
		P.StatusUpdate(nil, nil, function(code, resp) P.WebhookAnswer(ply, "ok_status", code, resp) end)
		return
	end
	-- link -> the names of what arrives there
	local links, order = {}, {}
	local function add(id, name)
		local url = P.WebhookURL(id)
		if not url then return end
		if not links[url] then links[url] = {} order[#order + 1] = url end
		table.insert(links[url], "**" .. name .. "**")
	end
	for _, c in ipairs(P.DiscordChannels) do
		if not ch or c.id == ch then add(c.id, P.LText(L, "dc_" .. c.id)) end
	end
	if #order == 0 then P.Notify(ply, "err_webhook_none") return end
	for _, url in ipairs(order) do
		local ok, err = pcall(post, { {
			title = "✅  " .. P.LText(L, "wh_test_title"), color = P.DC.Colors.green,
			description = P.LText(L, "wh_test_text", { S = esc(ply:Nick()) }),
			fields = { { name = P.LText(L, "wh_test_list"), value = "▸ " .. table.concat(links[url], "\n▸ "), inline = false } },
			timestamp = os.date("!%Y-%m-%dT%H:%M:%SZ"), footer = P.WebhookFooter(),
		} }, function(code, resp) P.WebhookAnswer(ply, "ok_webhook", code, resp) end, { url = url })
		if not ok then
			MsgC(Color(220, 80, 80), "[Praetor] webhook test: ", tostring(err), "\n")
			P.Notify(ply, "err_wh_internal")
		end
	end
end)
