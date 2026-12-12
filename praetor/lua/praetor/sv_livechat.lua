-- Praetor: the chat of the server on Discord, and back.
--   server -> Discord  every message of the open chat goes to the webhook of the "chat"
--                      channel as if its author wrote it there: their Steam picture, their
--                      name and SteamID. Links of GIFs and pictures show by themselves.
--   Discord -> server  a webhook can only write, so reading needs a bot of the owner in that
--                      channel (setting dc_token). What people write there appears in the
--                      game with their Discord name and picture, marked as Discord.
-- Nothing written on Discord can run a command: it is only shown.
local P = Praetor

local function on() return P.Setting("webhook_chat") == true and P.WebhookURL("chat") or nil end

-- ------------------------------------------------------------------ server -> Discord

-- "Name (STEAM_0:1:23)". Discord refuses its own name and "clyde" in it, and 80 letters at most.
local function authorName(a)
	local name = P.Trim((tostring(a.n or "?"):gsub("%c", "")))
	name = name:gsub("[Dd]([Ii])([Ss][Cc][Oo][Rr][Dd])", "D-%1%2"):gsub("[Cc]([Ll][Yy][Dd][Ee])", "C-%1")
	if name == "" then name = "?" end
	local sid = tostring(a.s or "")
	local tail = sid:match("^7656%d+$") and " (" .. util.SteamIDFrom64(sid) .. ")" or ""
	return P.Str(name, 78 - #tail) .. tail
end

-- what the player wrote, without letting * and _ turn into bold or italics; links stay whole
local function clean(text)
	return (tostring(text or ""):gsub("%S+", function(w)
		if w:find("^https?://") then return w end
		return (w:gsub("([\\%*_~`|>#])", "\\%1"))
	end))
end

local queue = {}   -- { key, a = author, lines = { } }
local busy, wait = false, 0

local function pump()
	local url = on()
	if not url then queue = {} return end
	if busy or not queue[1] or CurTime() < wait then return end
	busy = true
	local m = table.remove(queue, 1)
	local function send(picture)
		P.WebhookPost(nil, function(code, resp)
			busy = false
			if code == 429 then
				table.insert(queue, 1, m)
				local info = util.JSONToTable(resp or "") or {}
				wait = CurTime() + math.Clamp(tonumber(info.retry_after) or 2, 0.5, 30)
			elseif code < 200 or code >= 300 then
				m.tries = (m.tries or 0) + 1
				if (code == 0 or code >= 500) and m.tries < 3 then table.insert(queue, 1, m) end
				wait = CurTime() + 5
				if (P.LiveChatWarn or 0) < CurTime() then
					P.LiveChatWarn = CurTime() + 300
					P.WebhookAnswer(nil, nil, code, resp)
				end
			else wait = CurTime() + 0.45 end -- Discord takes 5 messages every 2 seconds
		end, { url = url, content = P.Str(table.concat(m.lines, "\n"), 1900), as = { name = authorName(m.a), picture = picture } })
	end
	P.SteamPicture(m.a.s, send)
	-- an answer that never comes can't hold the chat
	timer.Create("Praetor.LiveChatBusy", 20, 1, function() busy = false end)
end
timer.Create("Praetor.LiveChat", 0.25, 0, pump)

hook.Add("Praetor.Logged", "Praetor.LiveChat", function(cat, key, args)
	-- only what everyone can read: not the team, the staff or the nearby chat
	if cat ~= "chat" or key ~= "l_chat" or not on() or not istable(args.A) then return end
	local text = P.Trim(tostring(args.V or ""))
	-- "/ooc hello" and "// hello" are open chat; the other commands of the gamemode are not
	local ooc = text:match("^/[Oo][Oo][Cc]%s+(.+)$") or text:match("^//%s*(.+)$") or text:match("^/[Aa]%s+(.+)$")
	if ooc then text = ooc elseif text:find("^[/!]") then return end
	if text == "" then return end
	local last = queue[#queue]
	-- two messages in a row of the same person go together when there is a queue
	if last and last.a.s == args.A.s and last.a.n == args.A.n and #last.lines < 6 then last.lines[#last.lines + 1] = clean(text) return end
	queue[#queue + 1] = { a = args.A, lines = { clean(text) } }
	while #queue > 60 do table.remove(queue, 1) end
end)

-- ------------------------------------------------------------------ Discord -> server

local chan           -- { url = webhook link, id = channel id }
local last           -- id of the last message seen
local reading, slow, fails = false, 0, 0
P.LiveChatState = P.LiveChatState or { code = 0 }

local function token()
	local t = P.Trim(tostring(P.Setting("dc_token") or "")):gsub("^[Bb][Oo][Tt]%s+", "")
	return t ~= "" and t or nil
end

local GIF = { ["image/gif"] = true, ["image/png"] = true, ["image/jpeg"] = true, ["image/webp"] = true }
local function safeURL(u) return isstring(u) and #u < 600 and u:match("^https://[%w%-%._~:/%?#%[%]@!%$&%(%)%*%+,;=%%]+$") or nil end

-- the picture or GIF of a message: attached, a sticker, or a link Discord recognised
local function picture(m)
	for _, a in ipairs(istable(m.attachments) and m.attachments or {}) do
		if GIF[tostring(a.content_type):match("^[^;]+") or ""] and safeURL(a.url) then return a.url end
	end
	for _, s in ipairs(istable(m.sticker_items) and m.sticker_items or {}) do
		local f, id = tonumber(s.format_type), tostring(s.id or "")
		if id:match("^%d+$") and f and f ~= 3 then return "https://media.discordapp.net/stickers/" .. id .. (f == 4 and ".gif" or ".png") .. "?size=160" end
	end
	for _, e in ipairs(istable(m.embeds) and m.embeds or {}) do
		local th = istable(e.thumbnail) and e.thumbnail.url or istable(e.image) and e.image.url or nil
		if safeURL(th) and (e.type == "gifv" or e.type == "image") then
			-- Tenor: the preview is a still picture; the same address with this ending is the GIF
			local id, file = th:match("^https://media%.tenor%.com/([%w_%-]+)AAAA%w/([^%?]+)%.%w+")
			if id then return "https://media.tenor.com/" .. id .. "AAAAC/" .. file .. ".gif" end
			if e.type == "image" and safeURL(e.url) then return e.url end
			return th
		end
	end
end

-- mentions, channels and emojis as people read them
local function readable(m)
	local text = tostring(m.content or "")
	local names = {}
	for _, u in ipairs(istable(m.mentions) and m.mentions or {}) do names[tostring(u.id)] = u.global_name or u.username end
	text = text:gsub("<@!?(%d+)>", function(id) return "@" .. tostring(names[id] or "?") end)
	text = text:gsub("<@&%d+>", "@"):gsub("<#%d+>", "#"):gsub("<a?:([%w_]+):%d+>", ":%1:"):gsub("<t:%d+:?%a?>", "")
	text = text:gsub("%*%*", ""):gsub("__", ""):gsub("[\r\n]+", "  ")
	return P.Trim(text)
end

local function show(m)
	local u = istable(m.author) and m.author or {}
	if u.bot or m.webhook_id then return end -- our own messages come back here too
	local member = istable(m.member) and m.member or {}
	local name = P.Trim(tostring(member.nick or u.global_name or u.username or "?"):gsub("%c", ""))
	local text, pic = readable(m), P.Setting("dc_chat_images") and picture(m) or nil
	-- a message that is only the link of the GIF shows only the GIF
	if pic and text:match("^https://%S+$") then text = "" end
	if text == "" and not pic then return end
	if P.Setting("automod") and P.AutoModScan and (P.AutoModScan(text) or P.AutoModScan(name)) then return end
	local id, hash = tostring(u.id or ""), tostring(u.avatar or "")
	local face
	if id:match("^%d+$") then
		face = hash:match("^[%w_]+$") and hash ~= "nil" and "https://cdn.discordapp.com/avatars/" .. id .. "/" .. hash .. ".png?size=64"
			or "https://cdn.discordapp.com/embed/avatars/" .. (tonumber(id:sub(-4)) or 0) % 6 .. ".png"
	end
	local data = { n = P.Str(name, 32), m = P.Str(text, 300), p = pic, f = face }
	P.Send(nil, "chat_discord", data)
	P.Log("chat", "l_chat_discord", { A = { n = data.n, s = "" }, V = data.m ~= "" and data.m or pic })
	hook.Run("Praetor.DiscordChat", data.n, data.m, pic)
end

local function failed(code, js)
	fails = fails + 1
	P.LiveChatState = { code = code }
	-- wrong token or no access: insisting only gets the bot blocked
	slow = CurTime() + (code == 429 and math.Clamp(tonumber(istable(js) and js.retry_after) or 5, 1, 60) or (code == 401 or code == 403) and 120 or math.min(60, 5 * fails))
end

local function read()
	if reading or CurTime() < slow or not P.Setting("dc_chat_in") then return end
	local url, tk = on(), token()
	if not url or not tk or #player.GetHumans() == 0 then last = nil return end
	local api, auth = url:match("^https://[^/]+(/api/webhooks/%d+/[%w_%-]+)"), "Bot " .. tk
	if not api then return end
	reading = true
	timer.Create("Praetor.LiveChatRead", 15, 1, function() reading = false end)
	if not chan or chan.url ~= url then
		-- the webhook itself says which channel it belongs to
		P.DiscordGet(api, nil, function(code, js)
			reading = false
			if not js or not isstring(js.channel_id) then failed(js and 200 or code == 200 and 1 or code, js) return end
			local thread = url:match("thread_id=(%d+)")
			chan, last = { url = url, id = thread or js.channel_id }, nil
		end)
		return
	end
	local first = last == nil
	P.DiscordGet("/api/v10/channels/" .. chan.id .. "/messages?limit=" .. (first and 1 or 20) .. (first and "" or "&after=" .. last), auth, function(code, js)
		reading = false
		if code ~= 200 or not js then failed(code == 200 and 1 or code, js) return end
		fails = 0
		P.LiveChatState = { code = 200 }
		-- newest first; the first read only marks where to start
		if first then last = istable(js[1]) and tostring(js[1].id) or "0" return end
		for i = #js, 1, -1 do
			local m = js[i]
			if istable(m) and isstring(m.id) then
				last = m.id
				local ok, err = pcall(show, m)
				if not ok then ErrorNoHalt("[Praetor] Discord chat: " .. tostring(err) .. "\n") end
			end
		end
	end)
end
timer.Create("Praetor.DiscordRead", 2.5, 0, read)
hook.Add("Praetor.SettingsChanged", "Praetor.LiveChat", function(changed)
	for _, k in ipairs(istable(changed) and changed or {}) do
		if k == "dc_token" or k == "dc_chat_in" or k:find("^webhook") then chan, last, slow, fails = nil, nil, 0, 0 P.LiveChatState = { code = 0 } return end
	end
end)

-- the first part of a bot token is the id of the bot: enough to make its invite link
hook.Add("Praetor.SettingsChanged", "Praetor.DiscordApp", function(changed)
	if not istable(changed) or not table.HasValue(changed, "dc_token") then return end
	local head = (token() or ""):match("^([%w_%-]+)%.")
	local id = head and util.Base64Decode(head .. string.rep("=", -#head % 4)) or ""
	P.Settings.dc_app = isstring(id) and id:match("^%d+$") or ""
	P.SaveSettings()
	P.SyncSettings()
end)

-- the Discord tab asks how the reading is going
P.Receive("dc_chat_test", { perm = "settings", owner = true, rate = 1 }, function(ply)
	if not on() then P.Notify(ply, "err_dc_nolink") return end
	local tk = token()
	if not tk then P.Notify(ply, "err_dc_notoken") return end
	P.DiscordGet(on():match("^https://[^/]+(/api/webhooks/%d+/[%w_%-]+)"), nil, function(code, js, resp)
		if not js or not isstring(js.channel_id) then
			-- a relay from before this version answers "running" to every read
			if code == 200 then P.Notify(ply, "err_dc_relay_old") else P.WebhookAnswer(ply, nil, code, resp) end
			return
		end
		P.DiscordGet("/api/v10/channels/" .. js.channel_id .. "/messages?limit=1", "Bot " .. tk, function(c2, list, r2)
			if c2 == 200 and list then
				local m = list[1]
				-- without the "message content" switch Discord sends the messages empty
				if istable(m) and not m.webhook_id and (m.content or "") == "" and #(m.attachments or {}) == 0 and #(m.embeds or {}) == 0 and #(m.sticker_items or {}) == 0 then
					P.Notify(ply, "err_dc_intent")
				else P.Notify(ply, "ok_dc_chat", nil, "ok") end
				chan, last, slow, fails = nil, nil, 0, 0
			elseif c2 == 401 then P.Notify(ply, "err_dc_token")
			elseif c2 == 403 or c2 == 404 then P.Notify(ply, "err_dc_access")
			else P.WebhookAnswer(ply, nil, c2, r2) end
		end)
	end)
end)
