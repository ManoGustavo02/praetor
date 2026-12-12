-- Praetor: the calendar of the seasonal events. The same dates of the loading screen
-- (docs/loading/index.html): Christmas, New Year, Carnival, Easter, Halloween and the
-- June festival. The loading screen, the TAB and the chat each have their own switch
-- (loading_events, scoreboard_events, chat_events); outside the dates all of them look
-- as always. `event_force` shows one event at any date, to see how it looks.
local P = Praetor

P.Events = { "christmas", "newyear", "carnival", "easter", "halloween", "junina" }

-- Easter Sunday of a year (Gregorian calendar): month, day
local floor = math.floor
function P.EasterOf(y)
	local a, b, c = y % 19, floor(y / 100), y % 100
	local d, e, f = floor(b / 4), b % 4, floor((b + 8) / 25)
	local g = floor((b - f + 1) / 3)
	local h = (19 * a + b - d - g + 15) % 30
	local i, k = floor(c / 4), c % 4
	local l = (32 + 2 * e + 2 * i - h - k) % 7
	local m = floor((a + 11 * h + 22 * l) / 451)
	return floor((h + l - 7 * m + 114) / 31), (h + l - 7 * m + 114) % 31 + 1
end

local function dayNum(y, m, d) return floor(os.time({ year = y, month = m, day = d, hour = 12 }) / 86400) end

-- the event of a date (a table like os.date("*t")), or nil
function P.EventOn(t)
	local m, d = t.month, t.day
	if m == 12 and d <= 26 then return "christmas" end
	if m == 12 or (m == 1 and d <= 6) then return "newyear" end
	local em, ed = P.EasterOf(t.year)
	local away = dayNum(t.year, m, d) - dayNum(t.year, em, ed)
	if away >= -50 and away <= -46 then return "carnival" end
	if away >= -7 and away <= 1 then return "easter" end
	if (m == 10 and d >= 24) or (m == 11 and d <= 2) then return "halloween" end
	if m == 6 then return "junina" end
	return nil
end

local valid = {}
for _, id in ipairs(P.Events) do valid[id] = true end

-- the event to show in one place ("loading", "scoreboard", "chat"), or nil
local cacheDay, cacheEvent
function P.EventFor(place)
	if P.Setting(place .. "_events") == false then return nil end
	local force = P.Setting("event_force")
	if valid[force] then return force end
	local today = os.date("%Y%m%d")
	if cacheDay ~= today then cacheDay, cacheEvent = today, P.EventOn(os.date("*t")) end
	return cacheEvent
end
