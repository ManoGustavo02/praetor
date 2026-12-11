-- Praetor: the small facts the TAB shows about each player: since when they are here,
-- packet loss and country (the flag). The country is sent by the player's own game,
-- which lets them hide it (praetor_tab_flag 0).
local P = Praetor

local function stamp(ply)
	if IsValid(ply) then ply:SetNW2Float("pr_join", CurTime() - math.max(0, ply:TimeConnected())) end
end
hook.Add("PlayerInitialSpawn", "Praetor.Tab", function(ply) timer.Simple(0, function() stamp(ply) end) end)
for _, ply in ipairs(player.GetHumans()) do stamp(ply) end

timer.Create("Praetor.TabLoss", 4, 0, function()
	for _, ply in ipairs(player.GetHumans()) do
		local loss = math.Clamp(math.Round(ply:PacketLoss()), 0, 100)
		if ply:GetNW2Int("pr_loss", 0) ~= loss then ply:SetNW2Int("pr_loss", loss) end
	end
end)

P.Receive("tab_country", { rate = 0.5 }, function(ply, data)
	local c = isstring(data.c) and data.c:lower() or ""
	if not c:match("^%l%l$") then c = "" end
	if ply:GetNW2String("pr_cc", "") ~= c then ply:SetNW2String("pr_cc", c) end
end)
