-- Praetor menu: Discord. The main webhook link, the live status of the server (with a
-- preview of the message) and one card for each subject of sh_discord.lua, where it can
-- have a link of its own and the categories that go there are turned on and off.
-- The links never come back from the server: it only says whether each one is set.
local P = Praetor
local UI = P.UI
local C = UI.C
local S = P.S

local function send(k, v)
	P.Settings[k] = v -- shown at once; the server confirms with a sync
	P.Request("settings_set", { v = { [k] = v } })
end
local function urlKey(id) return id == "main" and "webhook_url" or id == "relay" and "webhook_relay" or id == "bot" and "dc_token" or ("webhook_url_" .. id) end
local function isSet(id) return (P.Setting(urlKey(id)) or "") ~= "" end

-- ------------------------------------------------------------------ pieces

-- an on / off pill: a little switch and the name. Returns the panel, already sized.
local function pill(parent, label, get, set, enabled)
	local b = vgui.Create("DButton", parent)
	b:SetText("")
	surface.SetFont("Praetor.SmallB")
	b:SetSize(surface.GetTextSize(label) + S(54), S(28))
	b:SetEnabled(enabled ~= false)
	b.k = get() and 1 or 0
	b.Paint = function(s, w, h)
		local on = get()
		s.k = UI.Lerp(s.k, on and 1 or 0, 14)
		UI.Round(0, 0, w, h, h / 2, s:IsHovered() and C.hover or C.panel2, P.LerpColor(s.k, C.line, C.bronze))
		UI.Round(S(7), h / 2 - S(7), S(26), S(14), S(7), P.LerpColor(s.k, C.bg, C.bronze), C.ink, 1)
		UI.Round(S(9) + S(12) * s.k, h / 2 - S(5), S(10), S(10), S(5), color_white)
		UI.Text(label, "Praetor.SmallB", S(41), h / 2, on and C.ivory or C.muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end
	b.DoClick = function() UI.Sound("toggle") set(not get()) end
	return b
end

-- the box of a link with its buttons: test, and remove when there is one
local function linkRow(parent, id, hint, owner)
	local row = vgui.Create("DPanel", parent)
	row.Paint = nil
	local e = UI.Entry(row, "", "")
	e:SetFont("Praetor.Small")
	e:SetEnabled(owner)
	local function ph() e:SetPlaceholderText(isSet(id) and P.L("dc_saved") or P.L(hint)) end
	ph()
	local function commit()
		local v = P.Trim(e:GetValue())
		if v == "" then return end
		e:SetValue("")
		-- the server answers with an error if it is not a Discord link
		P.Request("settings_set", { v = { [urlKey(id)] = v } })
	end
	e.OnEnter = commit
	e.OnLoseFocus = function(s) commit() hook.Call("OnTextEntryLoseFocus", nil, s) end
	local test = UI.Button(row, P.L(id == "main" and "dc_test_all" or "dc_test"), id == "main" and "primary" or "ghost", "send", function()
		commit()
		timer.Simple(0.4, function()
			if id == "bot" then P.Request("dc_chat_test", {}) return end
			P.Request("webhook_test", (id ~= "main" and id ~= "relay") and { ch = id } or {})
		end)
	end)
	test:SetFont("Praetor.SmallB")
	test:SizeToLabel(S(12))
	test:SetEnabled(owner)
	local del = vgui.Create("DButton", row)
	del:SetText("")
	del:SetTooltip(P.L("dc_remove"))
	del.Paint = function(s, w, h)
		UI.Round(0, 0, w, h, S(10), s:IsHovered() and Color(96, 30, 44) or C.panel2, s:IsHovered() and C.crimson or C.line)
		UI.Icon("trash", (w - 18) / 2, (h - 18) / 2, 18)
	end
	del.DoClick = function()
		UI.Confirm(P.L("dc_remove"), P.L("dc_remove_q"), function() send(urlKey(id), "") end, true)
	end
	row.PerformLayout = function(_, w, h)
		local has = owner and isSet(id)
		local x = w
		del:SetVisible(has)
		if has then
			x = x - h
			del:SetPos(x, 0)
			del:SetSize(h, h)
			x = x - S(6)
		end
		x = x - test:GetWide()
		test:SetPos(x, 0)
		test:SetTall(h)
		e:SetPos(0, 0)
		e:SetSize(math.max(S(60), x - S(8)), h)
	end
	row.Think = function(s)
		local now = isSet(id)
		if s.was ~= now then s.was = now ph() s:InvalidateLayout() end
	end
	return row
end

-- icon, title, what it is, and a chip that says which link it uses
local function cardHead(id, icon, w, on)
	UI.Round(S(14), S(14), S(40), S(40), S(12), C.panel3, C.line)
	UI.Icon(icon, S(14) + (S(40) - 24) / 2, S(14) + (S(40) - 24) / 2, 24)
	local chip, col
	if on == false then chip, col = "dc_off", C.dim
	elseif id == "bot" then chip, col = isSet("bot") and "dc_on" or "dc_bot_none", isSet("bot") and C.laurel or C.dim
	elseif id ~= "main" and isSet(id) then chip, col = "dc_own", C.laurel
	elseif isSet("main") then chip, col = id == "main" and "dc_on" or "dc_uses_main", id == "main" and C.laurel or C.bronzeL
	else chip, col = "dc_none", C.dim end
	local txt = P.L(chip)
	surface.SetFont("Praetor.Tiny")
	local cw = surface.GetTextSize(txt) + S(28)
	UI.Round(w - S(14) - cw, S(14), cw, S(20), S(10), C.bg, col)
	UI.Round(w - S(14) - cw + S(8), S(21), S(6), S(6), S(3), col)
	UI.Text(txt, "Praetor.Tiny", w - S(14) - cw + S(19), S(24), C.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	UI.Text(UI.Fit(P.L("dc_" .. id), "Praetor.H3", w - S(80) - cw - S(14)), "Praetor.H3", S(66), S(13), C.ivory)
end
local function descLines(id, w) return UI.Wrap(P.L("dc_" .. id .. "_d"), "Praetor.Small", math.max(S(80), w - S(80))) end

-- puts panels side by side from x, y, going to the next line when one doesn't fit; returns the end
local function flow(list, x, y, w, gap)
	local cx, cy, rowH = x, y, 0
	for _, b in ipairs(list) do
		if cx > x and cx + b:GetWide() > x + w then cx, cy, rowH = x, cy + rowH + gap, 0 end
		b:SetPos(cx, cy)
		cx = cx + b:GetWide() + gap
		rowH = math.max(rowH, b:GetTall())
	end
	return #list > 0 and cy + rowH or y
end

-- a card that sizes itself: head, description, controls that flow, and the link row
local function card(parent, id, icon, controls, owner, extra)
	local c = vgui.Create("DPanel", parent)
	c.controls = controls(c) or {}
	c.link = linkRow(c, id, id == "main" and "dc_paste" or id == "bot" and "dc_bot_paste" or "dc_paste_own", owner)
	c.Paint = function(s, w, h)
		UI.Comic(0, 0, w - S(4), h - S(4), S(14), C.panel, C.line, S(4))
		cardHead(id, icon, w - S(4), extra and extra.on and extra.on())
		local lh = UI.FontH("Praetor.Small")
		for i, l in ipairs(s.lines or {}) do UI.Text(l, "Praetor.Small", S(66), S(35) + (i - 1) * lh, C.muted) end
	end
	-- the height it needs at a width (the grid asks, to make the two of a line equal)
	function c:Need(w)
		local iw = w - S(4) - S(28) - (extra and extra.side and extra.side(w) or 0)
		self.lines = descLines(id, w - S(4) - (extra and extra.side and extra.side(w) or 0))
		local y = math.max(S(64), S(35) + #self.lines * UI.FontH("Praetor.Small") + S(10))
		y = flow(self.controls, S(14), y, iw, S(8))
		if #self.controls > 0 then y = y + S(12) end
		self.linkY, self.linkW = y, iw
		return math.max(y + S(34) + S(18), extra and extra.min or 0)
	end
	c.PerformLayout = function(s, w, h)
		s:Need(w)
		-- the link always at the bottom, so the cards of a line match
		s.link:SetPos(S(14), extra and extra.side and s.linkY or h - S(4) - S(14) - S(34))
		s.link:SetSize(s.linkW, S(34))
		if extra and extra.layout then extra.layout(s, w, h) end
	end
	return c
end

-- number box with its name on the left, as one control
local function numberCtl(parent, label, key, lo, hi)
	local p = vgui.Create("DPanel", parent)
	surface.SetFont("Praetor.SmallB")
	local tw = surface.GetTextSize(label)
	p:SetSize(tw + S(10) + S(64), S(28))
	p.Paint = function(_, _, h) UI.Text(label, "Praetor.SmallB", 0, h / 2, C.muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER) end
	local e = UI.Entry(p, "", tostring(P.Setting(key) or ""))
	e:SetFont("Praetor.SmallB")
	e:SetNumeric(true)
	e:SetPos(tw + S(10), 0)
	e:SetSize(S(64), S(28))
	local function commit()
		local v = tonumber(e:GetValue())
		if not v then return end
		v = math.Clamp(math.floor(v), lo, hi)
		e:SetValue(tostring(v))
		if v ~= P.Setting(key) then send(key, v) end
	end
	e.OnEnter = commit
	e.OnLoseFocus = function(s) commit() hook.Call("OnTextEntryLoseFocus", nil, s) end
	return p
end

-- ------------------------------------------------------------------ relay

-- what the owner pastes in a free Cloudflare Worker: it only passes on webhook messages and
-- the reading of the live chat channel
local RELAY_CODE = [[
// Praetor relay 2: passes messages between your GMod server and Discord.
const WEBHOOK = /^\/api\/webhooks\/\d+\/[\w-]+(\/messages\/\d+)?$/;
const CHANNEL = /^\/api\/v10\/channels\/\d+\/messages$/;
export default {
  async fetch(request) {
    const url = new URL(request.url);
    const read = request.method === "GET";
    const ok = (WEBHOOK.test(url.pathname) && ["GET", "POST", "PATCH"].includes(request.method)) || (CHANNEL.test(url.pathname) && read);
    if (!ok) return read && url.pathname === "/" ? new Response("Praetor relay is running.") : new Response("Not found", { status: 404 });
    const query = new URLSearchParams();
    for (const key of ["thread_id", "wait", "limit", "after"]) if (url.searchParams.has(key)) query.set(key, url.searchParams.get(key));
    const tail = query.toString() ? "?" + query.toString() : "";
    const headers = { "User-Agent": "Praetor-Relay/2.0" };
    if (!read) headers["Content-Type"] = "application/json";
    if (CHANNEL.test(url.pathname)) headers["Authorization"] = request.headers.get("Authorization") || "";
    const answer = await fetch("https://discord.com" + url.pathname + tail, { method: request.method, headers, body: read ? undefined : await request.text() });
    const back = new Headers({ "Content-Type": answer.headers.get("Content-Type") || "text/plain" });
    return new Response(answer.status === 204 ? null : await answer.text(), { status: answer.status, headers: back });
  },
};
]]

local function relayCard(parent, owner)
	local c = vgui.Create("DPanel", parent)
	local copy = UI.Button(c, P.L("dc_relay_copy"), "ghost", "copy", function()
		SetClipboardText(RELAY_CODE)
		P.Toast(P.L("copied"), P.L("dc_relay_copied"), "ok", 4)
	end)
	copy:SetFont("Praetor.SmallB")
	copy:SizeToLabel(S(12))
	local row = linkRow(c, "relay", "dc_relay_paste", owner)
	c.Paint = function(s, w, h)
		UI.Comic(0, 0, w - S(4), h - S(4), S(14), C.panel, C.line, S(4))
		UI.Round(S(14), S(14), S(40), S(40), S(12), C.panel3, C.line)
		UI.Icon("broadcast", S(14) + (S(40) - 24) / 2, S(14) + (S(40) - 24) / 2, 24)
		UI.Text(UI.Fit(P.L("dc_relay"), "Praetor.H3", w - S(100)), "Praetor.H3", S(66), S(13), C.ivory)
		local lh = UI.FontH("Praetor.Small")
		for i, l in ipairs(s.lines or {}) do UI.Text(l, "Praetor.Small", S(66), S(35) + (i - 1) * lh, C.muted) end
	end
	c.PerformLayout = function(s, w, h)
		s.lines = UI.Wrap(P.L("dc_relay_d"), "Praetor.Small", w - S(84))
		local y = math.max(S(64), S(35) + #s.lines * UI.FontH("Praetor.Small") + S(10))
		copy:SetPos(S(14), y)
		copy:SetTall(S(34))
		row:SetPos(S(14) + copy:GetWide() + S(8), y)
		row:SetSize(w - S(4) - S(28) - copy:GetWide() - S(8), S(34))
		local need = y + S(34) + S(18)
		if h ~= need then s:SetTall(need) end
	end
	return c
end

-- ------------------------------------------------------------------ preview of the status message

local function preview(parent)
	local p = vgui.Create("DPanel", parent)
	p.Paint = function(_, w, h)
		UI.Round(0, 0, w, h, S(12), Color(49, 51, 56), C.ink)
		local x, y = S(12), S(10)
		UI.Round(x, y, S(28), S(28), S(14), C.bronze)
		UI.Icon("discord", x + (S(28) - 18) / 2, y + (S(28) - 18) / 2, 18)
		local bot = P.Setting("webhook_name")
		UI.Text(UI.Fit(bot ~= "" and bot or "Praetor", "Praetor.SmallB", w - S(120)), "Praetor.SmallB", x + S(38), y + S(14), color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		UI.Text(P.L("dc_preview"), "Praetor.Tiny", w - S(12), y + S(14), Color(148, 155, 164), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		-- the embed
		local ex, ey = x + S(38), y + S(34)
		local ew, eh = w - ex - S(12), h - ey - S(12)
		UI.Round(ex, ey, ew, eh, S(5), Color(43, 45, 49))
		draw.RoundedBoxEx(S(4), ex, ey, S(4), eh, Color(84, 204, 138), true, false, true, false)
		local tx, iw = ex + S(14), ew - S(26)
		local ty = ey + S(10)
		UI.Text(UI.Fit(GetHostName(), "Praetor.BodyB", iw), "Praetor.BodyB", tx, ty, color_white)
		ty = ty + UI.FontH("Praetor.BodyB") + S(2)
		local n, ping, staff, names = 0, 0, 0, {}
		for _, pl in ipairs(player.GetHumans()) do
			n, ping = n + 1, ping + pl:Ping()
			if P.IsStaff(pl) then staff = staff + 1 end
			names[#names + 1] = UI.PlainName(pl:Nick())
		end
		ping = n > 0 and math.Round(ping / n) or 0
		local pf = GetGlobal2Int("pr_fps", 0)
		local dot = Color(84, 204, 138)
		UI.Round(tx, ty + S(4), S(9), S(9), S(4), dot)
		UI.Text(UI.Fit(P.L("ws_ok"), "Praetor.SmallB", iw - S(16)), "Praetor.SmallB", tx + S(15), ty, Color(219, 222, 225))
		ty = ty + UI.FontH("Praetor.SmallB") + S(6)
		-- the bar of how full it is
		local frac = math.Clamp(n / math.max(1, game.MaxPlayers()), 0, 1)
		local count = n .. " / " .. game.MaxPlayers()
		surface.SetFont("Praetor.SmallB")
		local bw = iw - surface.GetTextSize(count) - S(10)
		UI.Round(tx, ty + S(5), bw, S(8), S(4), Color(70, 72, 79))
		if frac > 0 then UI.Round(tx, ty + S(5), math.max(S(8), bw * frac), S(8), S(4), color_white) end
		UI.Text(count, "Praetor.SmallB", tx + bw + S(10), ty, color_white)
		ty = ty + UI.FontH("Praetor.SmallB") + S(8)
		local fields = {
			{ "ws_map", game.GetMap() }, { "ws_up", "3h 12m" }, { "ws_staff", staff .. " " .. P.L("ws_online") },
			{ "ws_pfps", pf > 0 and (pf .. " FPS") or "-" }, { "ws_ping", ping .. " ms" }, { "ws_today", tostring(GetGlobal2Int("pr_peak", n)) },
		}
		local cw = math.floor(iw / 3)
		local th, sh = UI.FontH("Praetor.Tiny"), UI.FontH("Praetor.Small")
		for i, f in ipairs(fields) do
			local fx = tx + ((i - 1) % 3) * cw
			local fy = ty + math.floor((i - 1) / 3) * (th + sh + S(8))
			if fy + th + sh > ey + eh - S(6) then break end
			UI.Text(UI.Fit(P.L(f[1]), "Praetor.Tiny", cw - S(8)), "Praetor.Tiny", fx, fy, color_white)
			UI.Text(UI.Fit(f[2], "Praetor.Small", cw - S(8)), "Praetor.Small", fx, fy + th, Color(219, 222, 225))
		end
		ty = ty + 2 * (th + sh + S(8))
		if P.Setting("webhook_status_list") and ty + th + sh <= ey + eh - S(4) then
			UI.Text(P.L("ws_list"), "Praetor.Tiny", tx, ty, color_white)
			UI.Text(UI.Fit(table.concat(names, " · "), "Praetor.Small", iw), "Praetor.Small", tx, ty + th, Color(219, 222, 225))
		end
	end
	return p
end

-- ------------------------------------------------------------------ the tab

P.AddTab("discord", {
	cat = "server", icon = "discord", order = 3,
	can = function() return P.MyHas("settings") end,
	build = function(panel)
		local owner = P.IsOwner(LocalPlayer())
		local sc = UI.Scroll(panel)
		sc:Dock(FILL)
		if not owner then
			local l = UI.Label(sc, P.L("dc_owner"), "Praetor.Small", C.amber)
			l:Dock(TOP)
			l:DockMargin(0, 0, 0, S(8))
		end

		-- full width: the main link, and the status with its preview
		local function wide(c, h)
			c:Dock(TOP)
			c:DockMargin(0, 0, S(6), S(10))
			local old = c.PerformLayout
			c.PerformLayout = function(s, w, ht)
				local need = s:Need(w)
				if ht ~= need then s:SetTall(need) end
				old(s, w, need)
			end
		end
		local main = card(sc, "main", "discord", function(c)
			local name = vgui.Create("DPanel", c)
			local label = P.L("dc_name")
			surface.SetFont("Praetor.SmallB")
			local tw = surface.GetTextSize(label)
			name:SetSize(tw + S(10) + S(180), S(28))
			name.Paint = function(_, _, h) UI.Text(label, "Praetor.SmallB", 0, h / 2, C.muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER) end
			local e = UI.Entry(name, "Praetor", tostring(P.Setting("webhook_name") or ""))
			e:SetFont("Praetor.Small")
			e:SetPos(tw + S(10), 0)
			e:SetSize(S(180), S(28))
			local function commit() if e:GetValue() ~= P.Setting("webhook_name") then send("webhook_name", e:GetValue()) end end
			e.OnEnter = commit
			e.OnLoseFocus = function(s) commit() hook.Call("OnTextEntryLoseFocus", nil, s) end
			local lang = vgui.Create("DPanel", c)
			local l2 = P.L("dc_lang")
			local lw = surface.GetTextSize(l2)
			lang:SetSize(lw + S(10) + S(150), S(28))
			lang.Paint = name.Paint and function(_, _, h) UI.Text(l2, "Praetor.SmallB", 0, h / 2, C.muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER) end
			local combo = UI.Combo(lang, { { "pt", P.L("opt_pt", nil, "Português") }, { "en", P.L("opt_en", nil, "English") } }, P.Setting("webhook_lang"), function(v) send("webhook_lang", v) end)
			combo:SetPos(lw + S(10), 0)
			combo:SetSize(S(150), S(28))
			return { name, lang }
		end, owner)
		wide(main)

		local prev
		local function sideW(w) return w >= S(720) and math.floor(w * 0.44) or 0 end
		local status = card(sc, "status", "bars", function(c)
			prev = preview(c)
			return {
				pill(c, P.L("dc_on"), function() return P.Setting("webhook_status") end, function(v) send("webhook_status", v) end),
				pill(c, P.L("dc_list"), function() return P.Setting("webhook_status_list") end, function(v) send("webhook_status_list", v) end),
				pill(c, P.L("dc_ip"), function() return P.Setting("webhook_status_ip") end, function(v) send("webhook_status_ip", v) end),
				numberCtl(c, P.L("dc_every"), "webhook_status_secs", 30, 3600),
			}
		end, owner, {
			side = sideW, min = S(292),
			on = function() return P.Setting("webhook_status") == true end,
			layout = function(_, w, h)
				local sw = sideW(w)
				prev:SetVisible(sw > 0)
				if sw > 0 then
					prev:SetPos(w - S(4) - sw, S(44))
					prev:SetSize(sw - S(14), h - S(4) - S(44) - S(14))
				end
			end,
		})
		wide(status)

		-- the live chat: the link of the channel, and the bot that reads what is written there
		local chat = card(sc, "chat", "bubble", function(c)
			return {
				pill(c, P.L("dc_on"), function() return P.Setting("webhook_chat") == true end, function(v) send("webhook_chat", v) end),
				pill(c, P.L("dc_chat_in"), function() return P.Setting("dc_chat_in") == true end, function(v) send("dc_chat_in", v) end),
				pill(c, P.L("dc_chat_images"), function() return P.Setting("dc_chat_images") == true end, function(v) send("dc_chat_images", v) end),
			}
		end, owner, { on = function() return P.Setting("webhook_chat") == true end })
		wide(chat)
		local bot = card(sc, "bot", "npc", function(c)
			local make = UI.Button(c, P.L("dc_bot_make"), "ghost", "link", function() gui.OpenURL("https://discord.com/developers/applications") end)
			local inv = UI.Button(c, P.L("dc_bot_invite"), "ghost", "user", function()
				local id = P.Setting("dc_app") or ""
				if id == "" then P.Toast(P.L("dc_bot"), P.L("err_dc_notoken"), "warn", 5) return end
				-- only what it needs: see the channel and read what was written
				gui.OpenURL("https://discord.com/oauth2/authorize?client_id=" .. id .. "&scope=bot&permissions=66560")
			end)
			for _, b in ipairs({ make, inv }) do
				b:SetFont("Praetor.SmallB")
				b:SetTall(S(28))
				b:SizeToLabel(S(12))
				b:SetEnabled(owner)
			end
			return { make, inv }
		end, owner)
		wide(bot)

		-- the subjects, two by two; both cards of a line get the same height
		local grid = vgui.Create("DPanel", sc)
		grid:Dock(TOP)
		grid:DockMargin(0, 0, S(6), S(10))
		grid.Paint = nil
		local cards = {}
		for _, ch in ipairs(P.DiscordChannels) do
			if ch.id == "weekly" then
				cards[#cards + 1] = card(grid, ch.id, ch.icon, function(c)
					local day = vgui.Create("DPanel", c)
					local l = P.L("dc_day")
					surface.SetFont("Praetor.SmallB")
					local lw = surface.GetTextSize(l)
					day:SetSize(lw + S(10) + S(130), S(28))
					day.Paint = function(_, _, h) UI.Text(l, "Praetor.SmallB", 0, h / 2, C.muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER) end
					local opts = {}
					for _, d in ipairs({ "mon", "tue", "wed", "thu", "fri", "sat", "sun" }) do opts[#opts + 1] = { d, P.L("opt_" .. d, nil, d) } end
					local combo = UI.Combo(day, opts, P.Setting("webhook_weekly_day"), function(v) send("webhook_weekly_day", v) end)
					combo:SetPos(lw + S(10), 0)
					combo:SetSize(S(130), S(28))
					local now = UI.Button(c, P.L("dc_send_now"), "ghost", nil, function() P.Request("webhook_weekly_now") end)
					now:SetFont("Praetor.SmallB")
					now:SetTall(S(28))
					now:SizeToLabel(S(12))
					now:SetEnabled(owner)
					return { pill(c, P.L("dc_on"), function() return P.Setting("webhook_weekly") end, function(v) send("webhook_weekly", v) end), day, numberCtl(c, P.L("dc_hour"), "webhook_weekly_hour", 0, 23), now }
				end, owner, { on = function() return P.Setting("webhook_weekly") == true end })
			elseif ch.cats and ch.id ~= "chat" then
				cards[#cards + 1] = card(grid, ch.id, ch.icon, function(c)
					local out = {}
					for _, cat in ipairs(ch.cats) do
						local k = "webhook_" .. cat
						out[#out + 1] = pill(c, P.L("logcat_" .. cat), function() return P.Setting(k) == true end, function(v) send(k, v) end)
					end
					return out
				end, owner, { on = function()
					for _, cat in ipairs(ch.cats) do if P.Setting("webhook_" .. cat) then return true end end
					return false
				end })
			end
		end
		grid.PerformLayout = function(s, w)
			local gap = S(10)
			local cols = w >= S(720) and 2 or 1
			local cw = math.floor((w - gap * (cols - 1)) / cols)
			local y = 0
			for i = 1, #cards, cols do
				local h = 0
				for j = i, math.min(#cards, i + cols - 1) do h = math.max(h, cards[j]:Need(cw)) end
				for j = i, math.min(#cards, i + cols - 1) do
					cards[j]:SetPos((j - i) * (cw + gap), y)
					cards[j]:SetSize(cw, h)
				end
				y = y + h + gap
			end
			if s:GetTall() ~= y then s:SetTall(y) end
		end

		local relay = relayCard(sc, owner)
		relay:Dock(TOP)
		relay:DockMargin(0, 0, S(6), S(10))
	end,
})
