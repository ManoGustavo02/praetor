-- Praetor menu: DarkRP jobs. Who can take each job (everyone, or only chosen
-- ranks + the players on its whitelist), job bans (blacklist) and whitelist
-- entries, all by SteamID so they work offline too.
local P = Praetor
local UI = P.UI
local C = UI.C
local S = P.S

local function rankName(r) return (P.Ranks[r] and P.Ranks[r].display) or r end

-- one line saying who can take the job
local function accessText(j)
	if j.wl ~= 1 then return P.L("job_acc_all"), C.dim end
	local names = {}
	for _, r in ipairs(j.ranks or {}) do names[#names + 1] = rankName(r) end
	table.sort(names)
	if #names == 0 then return P.L("job_acc_list"), C.amber end
	return P.L("job_acc_ranks", { S = table.concat(names, ", ") }), C.amber
end

-- the window: everyone / only who is allowed, and which ranks
local function accessWindow(j, done)
	local ranks = P.SortedRanks()
	local m = UI.Modal(P.L("job_access_t", { S = j.name or j.cmd }), S(480), math.min(S(640), S(330) + #ranks * S(38)))
	local sc = UI.Scroll(m.body)
	sc:Dock(FILL)
	local l1 = UI.Label(sc, P.L("job_acc_who"), "Praetor.SmallB", C.muted)
	l1:Dock(TOP)
	l1:DockMargin(0, S(4), 0, S(3))
	local mode = j.wl == 1 and "only" or "all"
	local switches = {}
	local combo = UI.Combo(sc, { { "all", P.L("job_acc_all") }, { "only", P.L("job_acc_only") } }, mode, function(v)
		mode = v
		for _, sw in pairs(switches) do sw:SetEnabled(mode == "only") end
	end)
	combo:Dock(TOP)
	local note = UI.Label(sc, P.L("job_acc_note"), "Praetor.Small", C.muted)
	note:SetWrap(true)
	note:SetAutoStretchVertical(true)
	note:Dock(TOP)
	note:DockMargin(0, S(8), 0, S(8))
	local l2 = UI.Label(sc, P.L("job_acc_ranks_t"), "Praetor.SmallB", C.muted)
	l2:Dock(TOP)
	l2:DockMargin(0, S(4), 0, S(3))
	local has = {}
	for _, r in ipairs(j.ranks or {}) do has[r] = true end
	for _, r in ipairs(ranks) do
		local sw = UI.Switch(sc, r.display or r.name, nil, has[r.name] == true)
		sw:Dock(TOP)
		sw:DockMargin(0, 0, 0, S(2))
		sw:SetEnabled(mode == "only")
		switches[r.name] = sw
	end
	local save = UI.Button(m.foot, P.L("ui_save"), "primary", nil, function()
		local list = {}
		if mode == "only" then
			for name, sw in pairs(switches) do if sw:GetValue() then list[#list + 1] = name end end
		end
		P.Request("jobs_access", { cmd = j.cmd, on = mode == "only", ranks = list })
		m:Close()
		if done then timer.Simple(0.4, done) end
	end)
	save:Dock(RIGHT)
	save:SetWide(S(130))
	local cancel = UI.Button(m.foot, P.L("ui_cancel"), "ghost", nil, function() m:Close() end)
	cancel:Dock(RIGHT)
	cancel:SetWide(S(110))
	cancel:DockMargin(0, 0, S(8), 0)
end

P.AddTab("jobs", {
	cat = "management", icon = "key", order = 4,
	can = function() return P.MyHas("manage_jobs") and P.IsDarkRP() end,
	build = function(panel, data)
		local left = vgui.Create("DPanel", panel)
		left:Dock(LEFT)
		left:SetWide(S(330))
		left:DockMargin(0, 0, S(12), 0)
		left.Paint = nil
		UI.Header(left, P.L("job_list"), P.L("job_list_sub")):Dock(TOP)
		local jobs = UI.Scroll(left)
		jobs:Dock(FILL)
		jobs:DockMargin(0, S(6), 0, 0)

		local bar = UI.Toolbar(panel)
		local search = UI.Tool(bar, UI.Entry(bar, P.L("job_search"), data.sid or ""), nil, FILL)
		local add = UI.Tool(bar, UI.Button(bar, P.L("job_add"), "primary", "key"), S(170), RIGHT)
		local tbl = UI.Table(panel, { { P.L("col_name"), 0.25 }, { P.L("job_kind"), 0.12 }, { P.L("sb_job"), 0.2 }, { P.L("arg_reason"), 0.25 }, { P.L("ban_expires"), 0.18 }, { "", 70, TEXT_ALIGN_RIGHT } })
		tbl:Dock(FILL)

		local function ask() P.Request("jobs_info", { q = search:GetValue() }) end
		search.OnEnter = ask
		add.DoClick = function()
			UI.Form(P.L("job_add"), {
				{ "sid", "player", P.L("ui_player_or_steamid"), data.sid or "" },
				{ "kind", "choice", P.L("job_kind"), "bl", { { "bl", P.L("job_bl") }, { "wl", P.L("job_wl") } } },
				{ "cmd", "job", P.L("sb_job"), nil, nil, true },
				{ "min", "duration", P.L("arg_time"), "" },
				{ "reason", "text", P.L("arg_reason"), "" },
			}, function(v)
				if P.Trim(v.sid) == "" or not v.cmd then return false end
				P.Request("jobs_add", { sid = v.sid, kind = v.kind, cmd = v.cmd, min = v.min or 0, reason = v.reason })
				timer.Simple(0.4, ask)
			end, P.L("job_add"))
		end

		P.On("jobs_info", function(d)
			if not IsValid(tbl) then return end
			jobs:Clear()
			table.sort(d.jobs, function(a, b) return (a.name or "") < (b.name or "") end)
			for _, j in ipairs(d.jobs) do
				local row = vgui.Create("DPanel", jobs)
				row:Dock(TOP)
				row:SetTall(S(50))
				row:DockMargin(0, 0, S(4), S(4))
				local col = P.ReadColor(j.col, C.text)
				local btn = UI.Button(row, P.L("job_access"), "ghost", "key", function() accessWindow(j, ask) end)
				btn:Dock(RIGHT)
				btn:SetWide(S(96))
				btn:DockMargin(0, S(10), S(8), S(10))
				row.Paint = function(_, w, h)
					UI.Round(0, 0, w, h, S(8), C.panel2, C.line)
					UI.Round(S(5), S(8), S(4), h - S(16), S(2), col)
					local tw = w - S(18) - S(96) - S(16)
					UI.Text(UI.Fit(j.name or "?", "Praetor.BodyB", tw), "Praetor.BodyB", S(18), S(7), C.ivory)
					local txt, tc = accessText(j)
					UI.Text(UI.Fit(txt .. "  ·  " .. (j.n or 0) .. " " .. P.L("online"), "Praetor.Tiny", tw), "Praetor.Tiny", S(18), S(29), tc)
				end
			end
			tbl:Clear()
			if #d.rows == 0 then tbl:Empty(P.L("job_none"), "badge") return end
			for _, r in ipairs(d.rows) do
				local exp = tonumber(r.expires) or 0
				tbl:AddRow({
					r.name,
					{ r.kind == "wl" and P.L("job_wl") or P.L("job_bl"), r.kind == "wl" and C.laurel or C.crimsonL },
					r.job == "*" and P.L("ui_all_jobs") or r.job,
					(r.reason or "") ~= "NULL" and (r.reason or "") or "",
					{ exp > 0 and P.Date(exp) or P.L("ui_perm"), C.muted },
					{ P.L("ui_remove"), C.crimsonL },
				}, { accent = r.kind == "wl" and C.laurel or C.crimsonL, onClick = function()
					UI.Confirm(P.L("ui_remove"), P.L("job_remove_q", { S = r.name, V = r.job }), function()
						P.Request("jobs_remove", { id = r.id })
						timer.Simple(0.4, ask)
					end, true)
				end })
			end
		end)
		ask()
	end,
})
