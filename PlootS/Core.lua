-- PlootS (WotLK 3.3.5): state, addon-channel protocol, deterministic roll, chat announce and loot log.
local ADDON = ...

PlootS = PlootS or {}
local PLS = PlootS

PLS.VERSION = "2.0.7"
PLS.PREFIX  = "PLOOTSH"
PLS.SEP     = "\001"
PLS.TTL     = 2400

PLS.ANN_SETTLE = 1.5
PLS.ANN_CAP    = 15
PLS.ANN_REPEAT = 45
PLS.HEARTBEAT  = 150
PLS.PEER_TTL   = 600
PLS.MSG_MAX    = 240

PLS.P = {
	bg     = { 0.030, 0.033, 0.041, 0.97 },
	head   = { 0.070, 0.076, 0.092, 0.99 },
	sunk   = { 0.016, 0.018, 0.023, 1.00 },
	btn    = { 0.098, 0.106, 0.125, 1.00 },
	btnHov = { 0.160, 0.172, 0.200, 1.00 },
	line   = { 1.000, 1.000, 1.000, 0.070 },
	text   = { 0.921, 0.933, 0.949, 1.00 },
	muted  = { 0.560, 0.590, 0.640, 1.00 },
	dim    = { 0.360, 0.380, 0.425, 1.00 },
	gold   = { 0.831, 0.686, 0.373, 1.00 },
}

PLS.CHOICES = {
	{ id = "B", key = "BIS",     label = "BIS",     r = 1.000, g = 0.820, b = 0.278, order = 1 },
	{ id = "U", key = "UPGRADE", label = "Upgrade", r = 0.380, g = 0.660, b = 1.000, order = 2 },
	{ id = "O", key = "OS",      label = "OS",      r = 0.400, g = 0.859, b = 0.522, order = 3 },
	{ id = "P", key = "PASS",    label = "Pass",    r = 0.549, g = 0.573, b = 0.620, order = 4 },
}
PLS.BY_ID  = {}
PLS.BY_KEY = {}
for _, c in ipairs(PLS.CHOICES) do
	PLS.BY_ID[c.id]  = c
	PLS.BY_KEY[c.key] = c
end

PLS.records = {}
PLS.order   = {}
PLS.seq     = 0

function PLS:PlayerName()
	return UnitName("player") or "Player"
end

function PLS.Now()
	local gst = _G.GetServerTime
	if gst then
		local ok, v = pcall(gst)
		if ok and v then return v end
	end
	return time() or 0
end

function PLS:PlayerClass()
	local _, class = UnitClass("player")
	return class
end

function PLS:KnownClasses()
	local db = self:DB()
	if type(db.classes) ~= "table" then db.classes = {} end
	return db.classes
end

function PLS:RememberClass(name, class)
	if type(name) == "string" and name ~= "" and type(class) == "string" and class ~= "" then
		self:KnownClasses()[name] = class
	end
end

function PLS:ClassColor(name)
	local _, class = UnitClass(name or "")
	if class then
		self:RememberClass(name, class)
	elseif name and name ~= "" then
		class = self:KnownClasses()[name]
	end
	local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
	if c then return c.r, c.g, c.b end
	return 0.86, 0.88, 0.90
end

function PLS:InGroup()
	return GetNumPartyMembers() > 0 or GetNumRaidMembers() > 0
end

function PLS:InRaid()
	return GetNumRaidMembers() > 0
end

function PLS:GroupChannel()
	if GetNumRaidMembers() > 0 then return "RAID" end
	if GetNumPartyMembers() > 0 then return "PARTY" end
	return nil
end

function PLS:GroupSize()
	local raid = GetNumRaidMembers() or 0
	if raid > 0 then return raid end
	return (GetNumPartyMembers() or 0) + 1
end

local timers = {}
function PLS:After(seconds, fn)
	timers[#timers + 1] = { at = GetTime() + (seconds or 0), fn = fn }
end

local function RunTimers(now)
	local i = 1
	while i <= #timers do
		local t = timers[i]
		if now >= t.at then
			table.remove(timers, i)
			t.fn()
		else
			i = i + 1
		end
	end
end

function PLS:StatusLines()
	local out = {}
	out[#out + 1] = "Loot mode: " .. (self:EffectiveMode() == "roll"
		and "BIS / Upgrade / OS / Pass"
		or "display only")
	if self:IsAnnouncer() then
		out[#out + 1] = "Announce: on"
	else
		out[#out + 1] = "Announce: " .. tostring(self:CurrentAnnouncer() or "off")
	end
	out[#out + 1] = "Rolls: " .. tostring(self:Roller() or "each player")
	out[#out + 1] = "Minimum quality: " .. (self.QUALITY_NAMES[self:MinQuality() + 1] or "?")
		.. ((self:LeaderDecides() and self.leaderQuality) and " (set by the raid leader)" or "")
	local peers = self:PeerCount()
	if peers == 0 then
		out[#out + 1] = "Others with PlootS: none"
	else
		out[#out + 1] = "Others with PlootS: " .. peers
	end
	return out
end

function PLS:Reveal()
	if self.UI and self.UI.Show then self.UI:Show() end
end

local PM_M = 2147483647
local PM_A = 16807

local function MixString(s)
	local h = 5381
	for i = 1, #s do
		h = (h * 131 + s:byte(i)) % PM_M
	end
	return h
end
PLS.MixString = MixString

local M32 = 4294967296

local function xor8(a, b)
	local r, bit = 0, 1
	for _ = 1, 8 do
		local ab, bb = a % (bit * 2), b % (bit * 2)
		if (ab >= bit) ~= (bb >= bit) then r = r + bit end
		bit = bit * 2
	end
	return r
end

local function xor32(a, b)
	local r, mul = 0, 1
	for _ = 1, 4 do
		r = r + xor8(a % 256, b % 256) * mul
		a, b = math.floor(a / 256), math.floor(b / 256)
		mul = mul * 256
	end
	return r
end

local function mul32(a, b)
	a = a % M32
	local bhi = math.floor(b / 65536)
	local blo = b % 65536
	local lo = (a * blo) % M32
	local hi = ((a * bhi) % 65536) * 65536
	return (lo + hi) % M32
end

local function fmix32(h)
	h = xor32(h, math.floor(h / 65536))
	h = mul32(h, 2246822507)
	h = xor32(h, math.floor(h / 8192))
	h = mul32(h, 3266489909)
	h = xor32(h, math.floor(h / 65536))
	return h
end

function PLS.RollFromSeed(seed)
	local x = math.floor(math.abs(tonumber(seed) or 0)) % M32
	x = fmix32(x + 1)
	return (x % 100) + 1
end

PLS.TIE_ROUNDS = 10
function PLS.TieRoll(seed, k)
	if not k or k <= 1 then return PLS.RollFromSeed(seed) end
	return PLS.RollFromSeed(MixString(tostring(seed) .. "\001tie\001" .. tostring(k)))
end

function PLS:SeedFor(name, key)
	return MixString((name or "") .. "\001" .. (key or "") .. "\001" .. tostring(self.Now() or 0))
end

function PLS:ItemInfo(id)
	local name, link, quality, _, _, class, _, _, _, icon = GetItemInfo(id)
	if not name then
		return "Item #" .. tostring(id), nil, 1, "Interface\\Icons\\INV_Misc_QuestionMark", nil
	end
	return name, link, quality or 1, icon or "Interface\\Icons\\INV_Misc_QuestionMark", class
end

PLS.scanTip = CreateFrame("GameTooltip", "PlootSScanTip", UIParent, "GameTooltipTemplate")
function PLS:QueryItem(id)
	local tip = self.scanTip
	if not tip or not id then return end
	tip:SetOwner(UIParent, "ANCHOR_NONE")
	tip:SetHyperlink("item:" .. tostring(id) .. ":0:0:0:0:0:0:0")
	tip:Hide()
end

local WEARS = {
	WARRIOR     = { cloth = true, leather = true, mail = true, plate = true },
	PALADIN     = { cloth = true, leather = true, mail = true, plate = true },
	DEATHKNIGHT = { cloth = true, leather = true, mail = true, plate = true },
	HUNTER      = { cloth = true, leather = true, mail = true },
	SHAMAN      = { cloth = true, leather = true, mail = true },
	ROGUE       = { cloth = true, leather = true },
	DRUID       = { cloth = true, leather = true },
	PRIEST      = { cloth = true },
	MAGE        = { cloth = true },
	WARLOCK     = { cloth = true },
}
local NO_CASTER = { WARRIOR = true, DEATHKNIGHT = true, HUNTER = true, ROGUE = true }
local JEWEL_SLOT = { INVTYPE_FINGER = true, INVTYPE_NECK = true, INVTYPE_CLOAK = true }
local JEWEL_STR_OK = { WARRIOR = true, DEATHKNIGHT = true }
local CLOTH_ONLY = { PRIEST = true, MAGE = true, WARLOCK = true }
local CASTER_KEYS = { "ITEM_MOD_INTELLECT_SHORT", "ITEM_MOD_SPELL_POWER_SHORT",
	"ITEM_MOD_SPELL_DAMAGE_DONE_SHORT", "ITEM_MOD_SPELL_HEALING_DONE_SHORT" }
local PHYSICAL_KEYS = { "ITEM_MOD_ATTACK_POWER_SHORT", "ITEM_MOD_MELEE_ATTACK_POWER_SHORT",
	"ITEM_MOD_RANGED_ATTACK_POWER_SHORT", "ITEM_MOD_HIT_RATING_SHORT", "ITEM_MOD_HIT_MELEE_RATING_SHORT",
	"ITEM_MOD_HIT_RANGED_RATING_SHORT", "ITEM_MOD_CRIT_RATING_SHORT", "ITEM_MOD_CRIT_MELEE_RATING_SHORT",
	"ITEM_MOD_CRIT_RANGED_RATING_SHORT", "ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT",
	"ITEM_MOD_EXPERTISE_RATING_SHORT" }

local function Any(stats, keys)
	for _, k in ipairs(keys) do
		if (stats[k] or 0) > 0 then return true end
	end
	return false
end

function PLS.ClassFilterHides(class, kind, slot, stats)
	if not WEARS[class] then return false end
	stats = stats or {}
	local str = stats.ITEM_MOD_STRENGTH_SHORT or 0
	local agi = stats.ITEM_MOD_AGILITY_SHORT or 0
	local int = stats.ITEM_MOD_INTELLECT_SHORT or 0
	if JEWEL_SLOT[slot] then
		if str == 0 and agi == 0 and not Any(stats, CASTER_KEYS) and Any(stats, PHYSICAL_KEYS) then
			if CLOTH_ONLY[class] then return true end
			return class == "HUNTER" and (stats.ITEM_MOD_EXPERTISE_RATING_SHORT or 0) > 0
		end
		if CLOTH_ONLY[class] then return str > 0 or agi > 0 end
		if not NO_CASTER[class] then return false end
		return not (agi > 0 or (JEWEL_STR_OK[class] and str > 0))
	end
	if not kind then return false end
	if not WEARS[class][kind] then return true end
	if NO_CASTER[class] and (kind == "cloth" or (int > 0 and agi == 0)) then return true end
	return false
end

local ARMOR_KINDS = { [2] = "cloth", [3] = "leather", [4] = "mail", [5] = "plate" }
local armorName, kindByName
local function ArmorNames()
	if kindByName then return armorName, kindByName end
	if not (GetAuctionItemClasses and GetAuctionItemSubClasses) then return nil end
	local armor = select(2, GetAuctionItemClasses())
	local subs = { GetAuctionItemSubClasses(2) }
	if not armor or not subs[5] then return nil end
	armorName, kindByName = armor, {}
	for i, k in pairs(ARMOR_KINDS) do kindByName[subs[i]] = k end
	return armorName, kindByName
end

function PLS:ClassHides(rec)
	if not (rec and self:DB().classOnly) then return false end
	if rec.owners and rec.owners[self:PlayerName()] then return false end
	if rec.closed and self:MustAct(rec) then return false end
	local _, link, _, _, _, class, subclass, _, slot = GetItemInfo(rec.link or rec.itemID)
	if not link then return false end
	local me = self:PlayerClass()
	local c = rec.hideCache
	if c and c.cls == me and c.link == link then return c.v end
	local armor, kinds = ArmorNames()
	local kind = armor and class == armor and kinds[subclass] or nil
	local v = false
	if kind or JEWEL_SLOT[slot] then
		local stats = GetItemStats and GetItemStats(link) or {}
		v = PLS.ClassFilterHides(me, kind, slot, stats) and true or false
	end
	rec.hideCache = { cls = me, link = link, v = v }
	return v
end

local function ShortName(name, max)
	if not name then return "" end
	if #name <= max then return name end
	return (name:sub(1, max - 3)) .. "..."
end
PLS.ShortName = ShortName

function PLS:NewKey(itemID)
	return "i" .. tostring(itemID)
end

function PLS:AddOwner(rec, name)
	if not name or name == "" then return false end
	if not rec.owners then rec.owners, rec.ownerList, rec.count = {}, {}, 0 end
	if rec.owners[name] then return false end
	rec.owners[name] = true
	rec.ownerList[#rec.ownerList + 1] = name
	rec.count = #rec.ownerList
	if not rec.owner then rec.owner = name end
	if rec.hist then rec.hist.o = table.concat(rec.ownerList, ", ") end
	local t = GetTime()
	rec.autoFirst = rec.autoFirst or t
	rec.autoDue = math.min(t + (self.ANN_SETTLE or 1.5), rec.autoFirst + (self.ANN_CAP or 15))
	return true
end

function PLS:HasRecent(itemID, owner, seconds)
	local now = self.Now()
	for _, k in ipairs(self.order) do
		local r = self.records[k]
		if r and r.itemID == itemID
			and (r.owner == owner or (r.owners and r.owners[owner]))
			and (now - r.created) < (seconds or 20) then
			return r
		end
	end
	return false
end

PLS.NEVER_SHOWN = { [34057] = true, [131009] = true, [131010] = true, [131011] = true,
	[131012] = true, [315001] = true, [133066] = true, [45038] = true,
	[45857] = true, [45506] = true }

PLS.LOG_ONLY = { [133066] = true, [45038] = true }

function PLS:NeverShown(itemID)
	if not itemID then return true end
	if self.NEVER_SHOWN[itemID] then return true end
	local class = select(6, GetItemInfo(itemID))
	return class == "Money"
end

function PLS:CreateRecord(itemID, owner, boss, key, isTest)
	itemID = tonumber(itemID)
	if self:NeverShown(itemID) then return nil end

	isTest = isTest and true or false
	key = key or (isTest and ("t" .. itemID)) or self:NewKey(itemID)

	local gap = not self.lastBatch or (self:Now() - self.lastBatch) > (self.BATCH_GAP or 10)
	if gap and self:RollRunning() then gap = false end
	if gap and not isTest and self.lastBatch and self.lastKill and self.lastBatchKill == self.lastKill
		and self:KillWindow() then
		gap = false
	end
	if self.joining then
		gap = false
	elseif isTest then
		if gap then self:DropCards(function(r) return not r.test end) end
	else
		self:DropCards(function(r) return gap or r.test end)
		if gap and self.bossGuessAt and (self:Now() - self.bossGuessAt) > 120 then
			self.bossGuess = nil
		end
		if gap then
			self.batchStart = self:Now()
			self.lastBatchKill = self:KillWindow() and self.lastKill or nil
		end
		self.lastBatch = self:Now()
	end

	if not self.records[key] then
		local r = self:FindRecord(itemID, isTest)
		if r then key = r.key end
	end

	local rec = self.records[key]
	if rec then
		if self:AddOwner(rec, owner or self:PlayerName()) then self:Dirty() end
		return rec
	end

	if not self.rebuilding and not self.joining and self:DB().draws then
		self:DB().draws[key] = nil
	end

	local name, link, quality, icon = self:ItemInfo(itemID)
	rec = {
		key     = key,
		itemID  = itemID,
		name    = name,
		link    = link,
		quality = quality,
		icon    = icon,
		owner   = owner or self:PlayerName(),
		owners  = {},
		ownerList = {},
		count   = 0,
		boss    = boss or "",
		test    = isTest or false,
		created = self:Now(),
		expires = self:Now() + (self:DB().timer or 90),
		votes   = {},
		vcount  = 0,
		closed  = false,
		annSet  = {},
		infoPending = (link == nil) or nil,
	}
	self:StartClock(rec)
	self:AddOwner(rec, owner or self:PlayerName())
	self.records[key] = rec
	self.order[#self.order + 1] = key
	if not rec.test and self.HistoryAdd then self:HistoryAdd(rec) end

	local deadline = self:Now() - (self.TTL or 2400)
	local kept = {}
	for _, k in ipairs(self.order) do
		local r = self.records[k]
		if r and r.created >= deadline then kept[#kept + 1] = k
		elseif r then self.records[k] = nil end
	end
	self.order = kept

	self:Dirty()
	return rec
end

function PLS:RollRunning()
	if self:EffectiveMode() ~= "roll" then return false end
	local now = self:Now()
	for _, k in ipairs(self.order) do
		local r = self.records[k]
		if r and not r.test and not r.closed and now < r.expires then return true end
	end
	return false
end

function PLS:FindRecord(itemID, isTest)
	for _, k in ipairs(self.order) do
		local r = self.records[k]
		if r and r.itemID == itemID
			and (isTest == nil or (r.test and true or false) == (isTest and true or false)) then
			return r
		end
	end
	return nil
end

local function DropTime(r)
	if r.born then return r.born end
	if r.replayed or r.ageUnknown then return nil end
	return r.created
end

PLS.SAME_DROP = 60
function PLS:SameDrop(rec, born)
	local t = DropTime(rec)
	if not t or not born then return true end
	return math.abs(born - t) <= (self.SAME_DROP or 60)
end

function PLS:DropVersus(born, isTest)
	local newest
	for _, k in ipairs(self.order) do
		local r = self.records[k]
		if r and (r.test and true or false) == (isTest and true or false) then
			if self:SameDrop(r, born) then return "same" end
			local t = DropTime(r)
			if not newest or t > newest then newest = t end
		end
	end
	if not newest then return nil end
	return (born > newest) and "newer" or "older"
end

function PLS:DropCards(drop)
	local kept = {}
	for _, k in ipairs(self.order) do
		local r = self.records[k]
		if r and not drop(r) then kept[#kept + 1] = k end
	end
	for k, r in pairs(self.records) do
		if drop(r) then self.records[k] = nil end
	end
	self.order = kept
end

function PLS:ClearTests()
	self:DropCards(function(r) return r.test end)
	self:Dirty()
end

local function VoteRoll(v, k)
	if v.seed == nil then return 0 end
	if k <= 1 then return v.roll or 0 end
	return PLS.TieRoll(v.seed, k)
end

function PLS:SortedVotes(rec)
	local list = {}
	for name, v in pairs(rec.votes) do
		list[#list + 1] = { name = name, choice = v.choice, roll = v.roll, seed = v.seed, class = v.class }
	end
	table.sort(list, function(a, b)
		local ca = self.BY_ID[a.choice]
		local cb = self.BY_ID[b.choice]
		local oa = ca and ca.order or 9
		local ob = cb and cb.order or 9
		if oa ~= ob then return oa < ob end
		for k = 1, self.TIE_ROUNDS do
			local ra, rb = VoteRoll(a, k), VoteRoll(b, k)
			if ra ~= rb then return ra > rb end
		end
		return a.name < b.name
	end)
	return list
end

function PLS:RollDepth(rec, name)
	local v = rec.votes[name]
	if not v or v.choice == "P" or v.seed == nil then return 1 end
	local depth = 1
	for other, w in pairs(rec.votes) do
		if other ~= name and w.choice == v.choice and w.seed ~= nil then
			local k = 1
			while k < self.TIE_ROUNDS and VoteRoll(v, k) == VoteRoll(w, k) do k = k + 1 end
			if k > depth then depth = k end
		end
	end
	return depth
end

function PLS:RollText(rec, name)
	local v = rec and rec.votes[name]
	if not v or v.choice == "P" then return "" end
	if v.seed == nil then return ".." end
	local parts = {}
	for k = 1, self:RollDepth(rec, name) do parts[k] = tostring(VoteRoll(v, k)) end
	return table.concat(parts, " | ")
end

function PLS:TopVote(rec)
	local list = self:SortedVotes(rec)
	for _, v in ipairs(list) do
		if v.choice ~= "P" then return v end
	end
	return nil
end

PLS.ROLLS_SHOWN = 3
function PLS:VoteLines(rec, maxLines)
	local votes = self:SortedVotes(rec)
	if #votes == 0 then return {} end
	local tiers, passes = { B = {}, U = {}, O = {} }, 0
	for _, v in ipairs(votes) do
		if tiers[v.choice] then
			local t = tiers[v.choice]
			t[#t + 1] = v
		else
			passes = passes + 1
		end
	end
	local copies = math.max(1, #(rec.ownerList or {}), tonumber(rec.count) or 0)
	local rolls, sums = {}, {}
	for _, id in ipairs({ "B", "U", "O" }) do
		local t = tiers[id]
		if #t > 0 then
			if #rolls < copies then
				for _, v in ipairs(t) do rolls[#rolls + 1] = v end
			else
				sums[#sums + 1] = { kind = "sum", choice = id, n = #t }
			end
		end
	end
	local pass = { kind = "pass", pass = passes, none = math.max(0, self:GroupSize() - #votes) }

	local lines = {}
	local keep = math.min(#rolls, math.max(self.ROLLS_SHOWN or 3, copies))
	if maxLines then
		local room = maxLines - #sums - 1
		if keep < #rolls then room = room - 1 end
		if keep > room then keep = math.max(0, room) end
	end
	for i = 1, keep do lines[#lines + 1] = { kind = "vote", entry = rolls[i] } end
	if keep < #rolls then
		local names = {}
		for i = keep + 1, #rolls do names[#names + 1] = rolls[i].name end
		lines[#lines + 1] = { kind = "rest", names = names, n = #names }
	end
	for _, s in ipairs(sums) do lines[#lines + 1] = s end
	lines[#lines + 1] = pass
	return lines
end

function PLS:Result(rec)
	local winners = {}
	local lw = rec.lc and rec.lc.winner
	if lw then winners[1] = lw end
	for _, v in ipairs(self:SortedVotes(rec)) do
		if v.choice ~= "P" and v.name ~= lw and #winners < #(rec.ownerList or {}) then
			winners[#winners + 1] = v.name
		end
	end
	local pairs_, used = {}, {}
	local owners = rec.owners or {}
	for _, w in ipairs(winners) do
		if owners[w] then
			pairs_[#pairs_ + 1] = { winner = w, holder = w }
			used[w] = true
		end
	end
	local free = {}
	for _, o in ipairs(rec.ownerList or {}) do
		if not used[o] then free[#free + 1] = o end
	end
	for _, w in ipairs(winners) do
		if not owners[w] then
			pairs_[#pairs_ + 1] = { winner = w, holder = table.remove(free, 1) }
		end
	end
	return pairs_
end

function PLS:MustAct(rec)
	if not rec then return false end
	if not rec.closed then return true end
	local me = self:PlayerName()
	for _, p in ipairs(self:Result(rec)) do
		if p.holder ~= p.winner and (p.holder == me or p.winner == me)
			and not self:PairTraded(rec, p) then return true end
	end
	return false
end

local function TradeItemID(link)
	return type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil
end

local function BareName(n)
	return n and (tostring(n):gsub("%-.*$", "")) or nil
end

function PLS:PairTraded(rec, p)
	return (rec.traded and rec.traded[tostring(p.holder) .. ">" .. tostring(p.winner)]) and true or false
end

function PLS:TradeSnapshot()
	local t = self.trade
	if not t then return end
	local who = UnitName("NPC")
	if who then t.partner = BareName(who) end
	local gave, got = {}, {}
	for i = 1, 6 do
		local g = TradeItemID(GetTradePlayerItemLink and GetTradePlayerItemLink(i))
		if g then gave[#gave + 1] = g end
		local r = TradeItemID(GetTradeTargetItemLink and GetTradeTargetItemLink(i))
		if r then got[#got + 1] = r end
	end
	t.gave, t.got = gave, got
end

function PLS:TradeDone(partner, gave, got)
	partner = BareName(partner)
	if not partner then return 0 end
	local me = self:PlayerName()
	local ticked = 0
	local function Mark(id, holder, winner)
		for _, k in ipairs(self.order) do
			local r = self.records[k]
			if r and r.closed and not r.test and r.itemID == id then
				for _, p in ipairs(self:Result(r)) do
					if BareName(p.holder) == holder and BareName(p.winner) == winner and not self:PairTraded(r, p) then
						r.traded = r.traded or {}
						r.traded[tostring(p.holder) .. ">" .. tostring(p.winner)] = true
						ticked = ticked + 1
						self:Dirty()
						return
					end
				end
			end
		end
	end
	for _, id in ipairs(gave or {}) do Mark(id, me, partner) end
	for _, id in ipairs(got or {}) do Mark(id, partner, me) end
	return ticked
end

function PLS:EV_TRADE_SHOW()
	self.trade = {}
	self:TradeSnapshot()
end
function PLS:EV_TRADE_UPDATE() self:TradeSnapshot() end
function PLS:EV_TRADE_PLAYER_ITEM_CHANGED() self:TradeSnapshot() end
function PLS:EV_TRADE_TARGET_ITEM_CHANGED() self:TradeSnapshot() end
function PLS:EV_TRADE_ACCEPT_UPDATE(player, target)
	self:TradeSnapshot()
	local t = self.trade
	if t then t.locked = { partner = t.partner, gave = t.gave, got = t.got } end
end
function PLS:EV_TRADE_CLOSED() end

function PLS:EV_UI_INFO_MESSAGE(...)
	local t = self.trade
	if not t then return end
	for i = 1, select("#", ...) do
		local s = select(i, ...)
		if s ~= nil and s == ERR_TRADE_COMPLETE then
			self.trade = nil
			local w = t.locked or t
			local ticked = self:TradeDone(w.partner, w.gave, w.got)
			self.lastTrade = string.format("Last trade: %s, gave %d, got %d, ticked %d",
				tostring(w.partner), #(w.gave or {}), #(w.got or {}), ticked or 0)
			return
		elseif s ~= nil and s == ERR_TRADE_CANCELLED then
			self.trade = nil
			return
		end
	end
end
PLS.EV_UI_ERROR_MESSAGE = PLS.EV_UI_INFO_MESSAGE

function PLS:WinnerViewText(rec)
	if not rec then return "" end
	local me = self:PlayerName()
	if not rec.closed then
		local left = math.floor(self:TimeLeft(rec) + 0.5)
		local timer = (rec.lc and rec.lc.open) and "LC" or ("Timer remaining: " .. left .. "s")
		local mine = rec.votes and rec.votes[me]
		local c = mine and self.BY_ID[mine.choice]
		if c then return "Selected: " .. c.label .. ", " .. timer end
		return timer
	end
	local res = self:Result(rec)
	if #res == 0 then return "nobody needs it" end
	local names, trade, traded = {}, nil, false
	for _, p in ipairs(res) do
		names[#names + 1] = p.winner
		if p.holder ~= p.winner and (p.holder == me or p.winner == me) then
			if self:PairTraded(rec, p) then
				traded = true
			elseif p.holder == me then trade = p.winner
			else trade = tostring(p.holder) end
		end
	end
	local s = table.concat(names, ", ") .. " won"
	if trade then s = s .. ", trade " .. trade
	elseif traded then s = s .. ", traded" end
	return s
end

function PLS:ResultText(rec)
	if not rec or not rec.closed then return nil end
	local me = self:PlayerName()
	local res = self:Result(rec)
	if #res == 0 then return "nobody needs it" end
	local names = {}
	for _, p in ipairs(res) do
		if p.holder == me and p.winner == me then return "you won - keep it" end
		local verb = self:PairTraded(rec, p) and "traded " or "trade "
		if p.holder == me then return verb .. p.winner end
		if p.winner == me then return verb .. tostring(p.holder) end
		names[#names + 1] = p.winner
	end
	return table.concat(names, ", ") .. " won"
end

function PLS:AddVote(key, name, choiceID, roll, seed, how)
	local rec = self.records[key]
	if not rec then return false end
	if not self.BY_ID[choiceID] then return false end
	if rec.closed and not how then return false end
	if rec.lc and not how then return false end
	if self:Mode() == "show" then return false end
	if how == "repeat" and rec.votes[name] then
		rec.votes[name].heard = GetTime()
		return false
	end

	seed = tonumber(seed)
	if seed == 0 then seed = nil end
	roll = seed and self.RollFromSeed(seed) or nil

	local old = rec.votes[name]
	local roller = self:Roller()
	local drawn, lead = old and old.drawn or nil, old and old.lead or nil
	local pre = rec.draws and rec.draws[name]
	if old then
		if how == "mine" then choiceID = old.choice end
		if old.seed ~= nil and (how ~= "mine" or roller or old.drawn) then
			roll, seed = old.roll, old.seed
		elseif roller then
			roll, seed = old.roll, old.seed
		end
	elseif pre then
		seed, roll, drawn, lead = pre.seed, self.RollFromSeed(pre.seed), true, pre.lead
	elseif roller then
		seed, roll = nil, nil
	end

	local _, class = UnitClass(name or "")
	rec.votes[name] = { choice = choiceID, roll = roll, seed = seed, class = class, heard = GetTime(),
		drawn = drawn, lead = lead }

	local n = 0
	for _ in pairs(rec.votes) do n = n + 1 end
	rec.vcount = n

	if rec.vcount >= self:GroupSize() then rec.closed = true end

	self:VotesChanged(rec)
	if roller == self:PlayerName() and not drawn then self:Draw(rec, name) end
	return true
end

function PLS:VotesChanged(rec)
	if rec.hist then
		local lw = rec.lc and rec.lc.winner
		if lw then
			rec.hist.w, rec.hist.c, rec.hist.lc = lw, nil, true
		else
			local top = self:TopVote(rec)
			rec.hist.w = top and top.name or ""
			rec.hist.c = top and top.choice or nil
			rec.hist.lc = nil
		end
	end
	self:Dirty()
end

PLS.drawPeers = {}

function PLS:BroadcastDrawSupport()
	self:Enqueue("K")
end

function PLS:AllPeersDraw()
	for name in pairs(self.peers or {}) do
		if not self.drawPeers[name] and self:IsLivePeer(name) then return false end
	end
	return true
end

function PLS:Roller()
	if not self:InGroup() then return self:PlayerName() end
	if not self:AllPeersDraw() then return nil end
	if self:LeaderHasAddon() then return self:LeaderName() end
	local me, best = self:PlayerName(), nil
	if self:RaidRank(me) == 1 then best = me end
	for name in pairs(self.peers or {}) do
		if name ~= me and self:RaidRank(name) == 1 and self:IsLivePeer(name)
			and (not best or name < best) then
			best = name
		end
	end
	return best
end

function PLS:SenderMayDraw(sender)
	if not sender then return false end
	return sender == self:Roller() or self:SenderIsLeader(sender)
end

function PLS:DrawStore(key)
	local db = self:DB()
	db.draws = db.draws or {}
	local now = self:Now()
	for k, d in pairs(db.draws) do
		if type(d) ~= "table" or (now - (tonumber(d.at) or 0)) > (self.TTL or 2400) then db.draws[k] = nil end
	end
	local d = db.draws[key]
	if not d then
		d = { at = now, seeds = {} }
		db.draws[key] = d
	end
	d.seeds = d.seeds or {}
	return d
end

local drawCount = 0
local function NewDrawSeed(key, name)
	drawCount = drawCount + 1
	return MixString(tostring(math.random(1, PM_M - 1)) .. "\001" .. tostring(math.random(1, PM_M - 1))
		.. "\001" .. tostring(key) .. "\001" .. tostring(name) .. "\001" .. tostring(GetTime())
		.. "\001" .. drawCount)
end

function PLS:Draw(rec, name)
	local d = self:DrawStore(rec.key)
	local seed = tonumber(d.seeds[name])
	if not seed then
		seed = NewDrawSeed(rec.key, name)
		d.seeds[name] = seed
	end
	self:ApplyDraw(rec, name, seed, self:IsLeader())
	if not self:InGroup() then return end
	local msg = "D" .. self.SEP .. rec.key .. self.SEP .. name .. self.SEP .. seed
	self:Enqueue(msg)
	local key = rec.key
	self:After(1.5, function()
		local r = PLS.records[key]
		local v = r and r.votes[name]
		if v and v.seed == seed and PLS:Roller() == PLS:PlayerName() then PLS:Enqueue(msg) end
	end)
end

function PLS:ApplyDraw(rec, name, seed, lead)
	seed = tonumber(seed)
	if not (rec and name and seed) then return end
	lead = lead and true or nil
	local v = rec.votes[name]
	if not v then
		rec.draws = rec.draws or {}
		local p = rec.draws[name]
		if not p or (lead and not p.lead) then rec.draws[name] = { seed = seed, lead = lead } end
		return
	end
	if v.drawn and (v.lead or not lead) then return end
	v.seed, v.roll, v.drawn, v.lead = seed, self.RollFromSeed(seed), true, lead
	self:VotesChanged(rec)
end

local queue = {}
local nextSend = 0

function PLS:Enqueue(msg, channel, target, skip)
	if not channel then channel = self:GroupChannel() end
	if not channel then return false end
	queue[#queue + 1] = { msg = msg, ch = channel, target = target, skip = skip }
	return true
end

local function DrainQueue()
	local now = GetTime()
	if now < nextSend then return end
	local item = table.remove(queue, 1)
	while item and item.skip and item.skip() do
		item = table.remove(queue, 1)
	end
	if not item then return end
	local msg = item.msg
	if type(msg) == "function" then msg = msg() end
	if not msg then return end
	local prefix = item.prefix or PLS.PREFIX
	if item.target then
		SendAddonMessage(prefix, msg, item.ch, item.target)
	else
		SendAddonMessage(prefix, msg, item.ch)
	end
	nextSend = now + 0.12
end

local function NameChunks(names, room)
	local out, cur = {}, ""
	for _, n in ipairs(names) do
		if n ~= "" then
			local nxt = (cur == "") and n or (cur .. "," .. n)
			if #nxt > room and cur ~= "" then
				out[#out + 1] = cur
				cur = n
			else
				cur = nxt
			end
		end
	end
	if cur ~= "" then out[#out + 1] = cur end
	return out
end
PLS.NameChunks = NameChunks

function PLS:BroadcastRecord(rec, owners, skip)
	if not rec then return end
	owners = owners or rec.ownerList or { rec.owner }
	local head = "N" .. self.SEP .. rec.key .. self.SEP .. tostring(rec.itemID) .. self.SEP
	local flag = ""
	if not rec.test then
		if rec.shared then flag = self.SEP .. "s"
		elseif not rec.replayed and self:KillWindow() then flag = self.SEP .. "k" end
	end
	local tail = self.SEP .. (rec.boss or "") .. self.SEP .. (rec.test and "1" or "0") .. flag
	local chunks = NameChunks(owners, (self.MSG_MAX or 240) - #head - #tail)
	if #chunks == 0 then chunks[1] = rec.owner or "" end
	for _, list in ipairs(chunks) do
		self:Enqueue(head .. list .. tail, nil, nil, skip)
	end
end

function PLS:BroadcastAnnounced(rec, names, skip)
	if not rec or not names or #names == 0 then return end
	local head = "A" .. self.SEP .. rec.key .. self.SEP
	for _, list in ipairs(NameChunks(names, (self.MSG_MAX or 240) - #head)) do
		self:Enqueue(head .. list, nil, nil, skip)
	end
end

function PLS:BroadcastVote(rec, name)
	local v = rec.votes[name]
	if not v then return end
	self:Enqueue("V" .. self.SEP .. rec.key .. self.SEP .. v.choice .. self.SEP
		.. tostring(v.roll or 0) .. self.SEP .. tostring(v.seed or 0))
end

function PLS:RequestSync()
	if not self:InGroup() then return end
	local t = GetTime()
	if self.lastSyncAt and (t - self.lastSyncAt) < 5 then return end
	self.lastSyncAt = t
	self.syncingUntil = t + 20
	self:Enqueue("Q" .. self.SEP .. "k")
	self:BroadcastAnnounceState()
end

function PLS:ScheduleSyncReply()
	if self.replyDue then return end
	self.replyAt = GetTime()
	local spread = self.MixString(self:PlayerName()) % 20
	self.replyDue = GetTime() + 0.2 + spread * 0.1
end

function PLS:SendSyncReply()
	local since = self.replyAt or 0
	self.replyDue, self.replyAt = nil, nil
	self:Enqueue("P" .. self.SEP .. "k")
	self:BroadcastAnnounceState()
	if self:IsLeader() then
		self:BroadcastMode(self:Mode())
		self:BroadcastQuality()
	elseif self:ModeSetter() == "assist" then
		self:BroadcastAssistMode()
	end
	local iRoll = self:Roller() == self:PlayerName()
	for _, k in ipairs(self.order) do
		local rec = self.records[k]
		if rec then
			local key = k
			local function heardCard()
				local r = PLS.records[key]
				return not r or (r.heardN and r.heardN > since
					and (r.heardOwners or 0) >= #(r.ownerList or {}))
			end
			self:Enqueue(function()
				local r = PLS.records[key]
				local t = r and DropTime(r)
				if not t then return nil end
				return "R" .. PLS.SEP .. key .. PLS.SEP .. math.max(0, math.floor(PLS:Now() - t))
			end, nil, nil, heardCard)
			self:BroadcastRecord(rec, nil, heardCard)
			if (rec.round or 0) > 0 or rec.lc then
				self:Enqueue(function()
					local r = PLS.records[key]
					if not r then return nil end
					return PLS:LcMessage(r)
				end)
			end
			self:Enqueue(function()
				local r = PLS.records[key]
				if not r then return nil end
				local total = math.max(1, math.floor(r.expires - r.created + 0.5))
				local left = r.closed and 0 or math.max(0, math.floor(r.expires - PLS:Now()))
				return "T" .. PLS.SEP .. key .. PLS.SEP .. left .. PLS.SEP .. total
					.. PLS.SEP .. (r.closed and "1" or "0")
			end, nil, nil, function()
				local r = PLS.records[key]
				return not r or (r.heardT and r.heardT > since)
			end)
			local ann = {}
			for n in pairs(rec.annSet or {}) do ann[#ann + 1] = n end
			if #ann > 0 then
				table.sort(ann)
				self:BroadcastAnnounced(rec, ann, function()
					local r = PLS.records[key]
					return not r or (r.heardA and r.heardA > since)
				end)
			end
			local me = self:PlayerName()
			for name, v in pairs(rec.votes) do
				local who = name
				local function skip()
					local r = PLS.records[key]
					local vv = r and r.votes[who]
					return not vv or (vv.heard and vv.heard > since)
				end
				local tail = v.choice .. self.SEP .. tostring(v.roll or 0) .. self.SEP .. tostring(v.seed or 0)
				if who == me then
					self:Enqueue("V" .. self.SEP .. rec.key .. self.SEP .. tail, nil, nil, skip)
				end
				self:Enqueue("W" .. self.SEP .. rec.key .. self.SEP .. who .. self.SEP .. tail, nil, nil, skip)
			end
			if iRoll then
				local head = "D" .. self.SEP .. rec.key
				local cur = head
				for name, v in pairs(rec.votes) do
					if v.drawn and v.seed then
						local part = self.SEP .. name .. self.SEP .. v.seed
						if #cur + #part > (self.MSG_MAX or 240) and cur ~= head then
							self:Enqueue(cur)
							cur = head
						end
						cur = cur .. part
					end
				end
				if cur ~= head then self:Enqueue(cur) end
			end
		end
	end
end

function PLS:OnAddonMessage(prefix, msg, channel, sender)
	if prefix == self.VPREFIX then return self:OnVersionMessage(msg, channel, sender) end
	if prefix ~= self.PREFIX then return end
	if not sender or sender == "" then return end
	if sender == self:PlayerName() then return end

	self:MarkPeer(sender)

	local cmd, rest = strsplit(self.SEP, msg, 2)
	if rest == "k" and (cmd == "Q" or cmd == "P") then self.drawPeers[sender] = true end
	if cmd == "S" then
		self.peerAnn[sender] = (rest == "1")
		self:Dirty()
	elseif cmd == "N" then
		local key, id, ownerField, boss, test, flag = strsplit(self.SEP, rest or "", 6)
		id = tonumber(id)
		if key and id then
			local isTest = (test == "1")
			local shared = (flag == "s") and not isTest
			local hint = self.repeats and self.repeats[sender .. self.SEP .. key]
			local isRepeat = hint ~= nil and (GetTime() - hint.at) <= (self.REPEAT_HINT or 3)
				and (not hint.used or (GetTime() - hint.used) <= 0.5)
			if isRepeat then hint.used = hint.used or GetTime() end
			local born = isRepeat and hint.born or nil
			local fresh = self.freshShares and self.freshShares[sender .. self.SEP .. key]
			local live = (flag == "s") and not isTest and not isRepeat
				and fresh ~= nil and (GetTime() - fresh) <= (self.REPEAT_HINT or 3)
			if not isTest and not shared then
				local _, _, q = GetItemInfo(id)
				if q and q < self:MinQuality() then return end
			end
			local names, valid = {}, {}
			for n in tostring(ownerField or ""):gmatch("[^,]+") do
				names[#names + 1] = n
				local rn = self:RosterName(n)
				if rn then valid[#valid + 1] = rn end
			end
			local unknown = (#valid == 0)
			if unknown then valid[1] = sender end
			if isTest and not self:TestAllowedFrom(valid[1]) then return end
			local asked = (self.lastQ and (GetTime() - self.lastQ) < 20)
				or (self.syncingUntil and GetTime() < self.syncingUntil)
			if shared and not isRepeat and (live or not asked) then self:DropFinished(id) end
			local had = self:FindRecord(id, isTest)
			local news = not had
			for _, n in ipairs(valid) do
				if had and not (had.owners and had.owners[n]) then news = true end
			end
			local rec = had
			local joining = false
			if isRepeat then
				local versus = self:DropVersus(born, isTest)
				local same = had and versus == "same"
				if unknown then
					if same then had.heardN, had.heardOwners = GetTime(), #names end
					return
				end
				if same then
					if news then
						for _, n in ipairs(valid) do
							if self:AddOwner(had, n) then self:Dirty() end
						end
					end
					news = false
				else
					if versus == "older"
						or (isTest and self:DropVersus(born, false) == "older") then
						hint.stale = true
						return
					end
					joining = isTest or (versus ~= nil and versus ~= "newer")
					news = true
				end
			end
			if news then
				local old = not live and (isRepeat or (not had and self.syncingUntil and GetTime() < self.syncingUntil))
				if flag == "k" and not old and not isTest and not shared and not joining then
					self:PeerKill(boss)
				end
				self.rebuilding = old or nil
				self.sharing = shared or nil
				self.joining = joining or nil
				rec = self:CreateRecord(id, valid[1], boss, key, isTest)
				self.rebuilding, self.sharing, self.joining = nil, nil, nil
				if rec and old and rec ~= had then
					rec.replayed = true
					rec.born = rec.born or born
				elseif rec and rec ~= had and self.lastQ and (GetTime() - self.lastQ) < 20 then
					rec.ageUnknown = true
				end
			end
			if rec and shared then rec.shared = true end
			if rec then
				for i = 2, #valid do
					if self:AddOwner(rec, valid[i]) then self:Dirty() end
				end
				rec.heardN = GetTime()
				rec.heardOwners = #names
				if not had and self.syncingUntil and GetTime() < self.syncingUntil then
					rec.autoDue, rec.autoFirst = nil, nil
				end
			end
			local quiet = self.quietUntil and GetTime() < self.quietUntil
			if news and (live or not quiet) then self:AutoShow(rec) end
		end
	elseif cmd == "R" then
		local key, age = strsplit(self.SEP, rest or "", 2)
		age = tonumber(age)
		if key and age and age >= 0 then
			self.repeats = self.repeats or {}
			local t = GetTime()
			for k, h in pairs(self.repeats) do
				if t - h.at > 60 then self.repeats[k] = nil end
			end
			self.repeats[sender .. self.SEP .. key] = { born = self:Now() - age, at = t }
		end
	elseif cmd == "F" then
		local key = strsplit(self.SEP, rest or "", 1)
		if key and key ~= "" then
			self.freshShares = self.freshShares or {}
			local t = GetTime()
			for k, at in pairs(self.freshShares) do
				if t - at > 60 then self.freshShares[k] = nil end
			end
			self.freshShares[sender .. self.SEP .. key] = t
		end
	elseif cmd == "A" then
		local key, list = strsplit(self.SEP, rest or "", 2)
		local rec = key and self.records[key]
		if rec and not self:StaleFrom(sender, key) then
			rec.annSet = rec.annSet or {}
			for n in tostring(list or ""):gmatch("[^,]+") do rec.annSet[n] = true end
			rec.announced = self:Now()
			rec.heardA = GetTime()
		end
	elseif cmd == "V" then
		local key, choice, roll, seed = strsplit(self.SEP, rest or "", 4)
		if key and choice then
			self:AddVote(key, sender, choice, roll, seed)
		end
	elseif cmd == "C" then
		self:OnLcMessage(sender, rest)
	elseif cmd == "D" then
		local parts = { strsplit(self.SEP, rest or "") }
		local rec = parts[1] and self.records[parts[1]]
		if rec and self:SenderMayDraw(sender) then
			local lead = self:SenderIsLeader(sender)
			for i = 2, #parts - 1, 2 do
				local rn = self:RosterName(parts[i])
				if rn then self:ApplyDraw(rec, rn, parts[i + 1], lead) end
			end
		end
	elseif cmd == "K" then
		self.drawPeers[sender] = true
	elseif cmd == "W" then
		local key, name, choice, roll, seed = strsplit(self.SEP, rest or "", 5)
		local rn = name and self:RosterName(name)
		if key and rn and choice and not self:StaleFrom(sender, key) then
			self:AddVote(key, rn, choice, roll, seed, (rn == self:PlayerName()) and "mine" or "repeat")
		end
	elseif cmd == "T" then
		local key, left, total, closed = strsplit(self.SEP, rest or "", 4)
		local rec = key and self.records[key]
		left, total = tonumber(left), tonumber(total)
		if rec and left and total and not self:StaleFrom(sender, key) and not self:OldRound(sender, key) then
			local exp = self:Now() + left
			if exp < rec.expires then
				rec.expires = exp
				rec.created = exp - total
			end
			if closed == "1" or left <= 0 then rec.closed = true end
			rec.heardT = GetTime()
			self:Dirty()
		end
	elseif cmd == "M" then
		local m, age = strsplit(self.SEP, rest or "", 2)
		m = (m or ""):match("^(%a+)")
		if m == "roll" or m == "show" then
			if self:SenderIsLeader(sender) then
				self:SetMode(m, true)
			elseif self:RaidRank(sender) == 1 and not self:LeaderHasAddon() then
				self:TakeAssistMode(m, sender, age)
			end
		end
	elseif cmd == "X" then
		if self:TestAllowedFrom(sender) then self:ClearTests() end
	elseif cmd == "L" then
		local q = tonumber(rest)
		if q and q >= 0 and q <= 5 and self:SenderIsLeader(sender) then
			self.leaderQuality, self.leaderQualityFrom = math.floor(q), sender
			self:Dirty()
		end
	elseif cmd == "Q" then
		self.lastQ = GetTime()
		self:ScheduleSyncReply()
	end
end

function PLS:StaleFrom(sender, key)
	local h = self.repeats and self.repeats[tostring(sender) .. self.SEP .. tostring(key)]
	return (h and h.stale and (GetTime() - h.at) <= 10) and true or false
end

function PLS:OldRound(sender, key)
	local rec = key and self.records[key]
	local round = rec and rec.round or 0
	if round == 0 then return false end
	local pr = self.peerRounds and self.peerRounds[tostring(sender) .. self.SEP .. tostring(key)] or 0
	return pr < round
end

PLS.VPREFIX       = "PLOOTSV"
PLS.VCHECK_DELAY  = 8
PLS.VCHECK_WINDOW = 60
PLS.RELEASES_URL  = "https://github.com/eysie101/PlootS/releases"
local VCHANNELS = { PARTY = true, RAID = true, GUILD = true }

local function VersionParts(v)
	if type(v) ~= "string" or #v > 29 then return nil end
	local base, rc = v, nil
	local head, n = v:match("^(.-)rc(%d+)$")
	if head then
		if #n > 4 then return nil end
		base, rc = head, tonumber(n)
	end
	if not base:find("^%d+[%.%d]*$") or base:find("..", 1, true) or base:sub(-1) == "." then return nil end
	local out = {}
	for p in base:gmatch("%d+") do
		if #p > 4 or #out >= 6 then return nil end
		out[#out + 1] = tonumber(p)
	end
	return out, rc
end

function PLS.VersionNewer(a, b)
	local x, xrc = VersionParts(a)
	local y, yrc = VersionParts(b)
	if not x or not y then return nil end
	for i = 1, math.max(#x, #y) do
		local p, q = x[i] or 0, y[i] or 0
		if p ~= q then return p > q end
	end
	if xrc == yrc then return false end
	if not xrc then return true end
	if not yrc then return false end
	return xrc > yrc
end

function PLS.IsCandidate(v)
	local parts, rc = VersionParts(v)
	return parts ~= nil and rc ~= nil
end

function PLS:SendVersion(kind, channel, r)
	queue[#queue + 1] = {
		ch = channel, prefix = self.VPREFIX,
		skip = r and function() return r.cancel end,
		msg = function()
			if r and PLS.vReply[channel] == r then PLS.vReply[channel] = nil end
			return kind .. PLS.SEP .. PLS.VERSION
		end,
	}
end

function PLS:StartVersionCheck()
	self.vWindowEnd = GetTime() + self.VCHECK_DELAY + self.VCHECK_WINDOW
	self.vNewest = nil
	self:After(self.VCHECK_DELAY, function()
		local group = PLS:GroupChannel()
		if group then PLS:SendVersion("C", group) end
		if IsInGuild and IsInGuild() then PLS:SendVersion("C", "GUILD") end
	end)
end

function PLS:OnVersionMessage(msg, channel, sender)
	if not sender or sender == "" or sender == self:PlayerName() then return end
	if not VCHANNELS[channel] then return end
	local kind, ver = strsplit(self.SEP, msg or "", 2)
	if (kind ~= "C" and kind ~= "A") or not VersionParts(ver) then return end
	local mineNewer = self.VersionNewer(self.VERSION, ver)

	self.vReply = self.vReply or {}
	local pending = self.vReply[channel]
	if pending and not mineNewer then pending.cancel = true end

	if self.VersionNewer(ver, self.VERSION) and (self.IsCandidate(self.VERSION) or not self.IsCandidate(ver)) then
		self:NoteNewer(ver)
	end

	if kind == "C" and mineNewer and not (pending and not pending.cancel) then
		local r = {}
		self.vReply[channel] = r
		self:After(1 + math.random() * 3, function()
			if not r.cancel then PLS:SendVersion("A", channel, r) end
		end)
	end
end

function PLS:NoteNewer(ver)
	if not self.vWindowEnd or GetTime() > self.vWindowEnd then return end
	if self.vNewest and not self.VersionNewer(ver, self.vNewest) then return end
	local first = (self.vNewest == nil)
	self.vNewest = ver
	if first then self:After(6, function() PLS:ShowNewer() end) end
end

function PLS:ShowNewer()
	local out = DEFAULT_CHAT_FRAME
	if out and self.vNewest then
		out:AddMessage("|cffffd100PlootS " .. self.vNewest .. " available:|r " .. self.RELEASES_URL)
	end
end

function PLS:Vote(rec, choiceKey)
	if not rec or rec.closed or rec.lc or self:Locked(rec) then return end
	if self:Mode() == "show" then return end
	local choice = self.BY_KEY[choiceKey]
	if not choice then return end

	local me = self:PlayerName()
	local old = rec.votes[me]
	local roller = self:Roller()
	local seed, roll, drawn, lead
	local pre = rec.draws and rec.draws[me]
	if old and (old.seed ~= nil or roller) then
		seed, roll, drawn, lead = old.seed, old.roll, old.drawn, old.lead
	elseif pre then
		seed, drawn, lead = pre.seed, true, pre.lead
		roll = self.RollFromSeed(seed)
	elseif not roller then
		seed = self:SeedFor(me, rec.key)
		roll = self.RollFromSeed(seed)
	end
	local _, class = UnitClass("player")
	rec.votes[me] = { choice = choice.id, roll = roll, seed = seed, class = class, drawn = drawn, lead = lead }

	local n = 0
	for _ in pairs(rec.votes) do n = n + 1 end
	rec.vcount = n
	if rec.vcount >= self:GroupSize() then rec.closed = true end

	self:VotesChanged(rec)
	if roller == me and not drawn then self:Draw(rec, me) end

	self:BroadcastVote(rec, self:PlayerName())
	local key = rec.key
	self:After(1.5, function()
		local r = PLS.records[key]
		if r and r.votes[PLS:PlayerName()] then PLS:BroadcastVote(r, PLS:PlayerName()) end
	end)

	self:Dirty()
end

PLS.VOTE_LOCK = 3

function PLS:StartClock(rec)
	local lock = self.VOTE_LOCK or 0
	rec.created = self:Now()
	rec.lock = lock
	rec.lockEnd = GetTime() + lock
	rec.expires = rec.created + lock + (self:DB().timer or 90)
end

function PLS:Locked(rec)
	if not rec or rec.closed or not rec.lockEnd then return false end
	return GetTime() < rec.lockEnd and self:Now() <= rec.created + (rec.lock or 0)
end

function PLS:TimeLeft(rec)
	local total = rec.total or ((rec.expires - rec.created) - (rec.lock or 0))
	return math.max(0, math.min(total, rec.expires - self:Now())), total
end

PLS.LC_EXTRA = 5

function PLS:LcHolder()
	if self:EffectiveMode() ~= "roll" then return nil end
	if not self:InGroup() then return self:PlayerName() end
	if self:LeaderHasAddon() then return self:LeaderName() end
	local am = self:AssistMode()
	return am and am.from or nil
end

function PLS:CanLC()
	local h = self:LcHolder()
	return h ~= nil and h == self:PlayerName()
end

function PLS:LcNames()
	local list, seen = {}, {}
	local function add(n)
		if n and n ~= "" and n ~= UNKNOWN and not seen[n] then
			seen[n] = true
			list[#list + 1] = n
		end
	end
	local n = GetNumRaidMembers() or 0
	if n > 0 then
		for i = 1, n do add((GetRaidRosterInfo(i))) end
	else
		add(self:PlayerName())
		for i = 1, (GetNumPartyMembers() or 0) do add(UnitName("party" .. i)) end
	end
	table.sort(list)
	return list
end

function PLS:LcMessage(rec)
	local state, arg
	if rec.lc and rec.lc.winner then
		state, arg = "w", rec.lc.winner
	elseif rec.lc and rec.lc.open then
		state, arg = "o", tostring(math.floor((rec.lcLeft or 0) + 0.5))
	else
		local _, total = self:TimeLeft(rec)
		local left = rec.closed and 0 or math.max(0, rec.expires - self:Now())
		state, arg = "r", math.floor(left + 0.5) .. self.SEP .. math.floor(total + 0.5)
	end
	return "C" .. self.SEP .. rec.key .. self.SEP .. (rec.round or 0) .. self.SEP .. state .. self.SEP .. arg
end

function PLS:SendLc(rec)
	if self:InGroup() then self:Enqueue(self:LcMessage(rec)) end
end

function PLS:LcHold(rec, left)
	rec.lc = { open = true }
	rec.lcLeft = math.max(0, left or 0)
	rec.lcPick = nil
	if rec.lcLeft > 0 then
		rec.closed = false
		rec.expires = self:Now() + rec.lcLeft
	end
	self:Dirty()
end

function PLS:LcGive(rec, name)
	rec.lc = { winner = name }
	rec.lcPick = nil
	rec.closed = true
	self:VotesChanged(rec)
end

function PLS:LcResume(rec, left, total)
	rec.lc, rec.lcLeft, rec.lcPick, rec.lcTotal = nil, nil, nil, nil
	left = math.max(0, left or 0)
	if left > 0 then
		rec.closed = false
		rec.expires = self:Now() + left
		rec.total = (total and total > 0) and total or nil
	else
		rec.closed = true
	end
	self:VotesChanged(rec)
end

function PLS:LcPress(rec)
	if not rec or not self:CanLC() then return end
	rec.round = (rec.round or 0) + 1
	if not rec.lc then
		local _, total = self:TimeLeft(rec)
		self:LcHold(rec, rec.closed and 0 or math.max(0, (rec.expires or 0) - self:Now()))
		rec.lcTotal = total
	else
		local left = rec.lcLeft or 0
		if left > 0 then left = left + self.LC_EXTRA end
		self:LcResume(rec, left, rec.lcTotal and (rec.lcTotal + self.LC_EXTRA) or nil)
	end
	self:SendLc(rec)
	self:Dirty()
end

function PLS:LcConfirm(rec, name)
	if not rec or not name or not self:CanLC() then return end
	if not (rec.lc and rec.lc.open) then return end
	rec.round = (rec.round or 0) + 1
	self:LcGive(rec, name)
	self:SendLc(rec)
	if self:DB().announce and self:ChatChannel() then
		self:QueueChat(name .. " gets " .. (rec.link or rec.name or "?") .. " (LC)")
	end
end

function PLS:OnLcMessage(sender, rest)
	local key, round, state, arg, arg2 = strsplit(self.SEP, rest or "", 5)
	round = tonumber(round)
	if not key or not round or round < 0 then return end
	round = math.floor(round)
	self.peerRounds = self.peerRounds or {}
	local pk = sender .. self.SEP .. key
	if round > (self.peerRounds[pk] or 0) then self.peerRounds[pk] = round end
	local rec = self.records[key]
	if not rec then return end
	local fromHolder = (sender == self:LcHolder())
	local syncing = self.syncingUntil and GetTime() < self.syncingUntil
	if not fromHolder and not syncing then return end
	if round <= (rec.round or 0) then return end
	rec.round = round
	if state == "o" then
		self:LcHold(rec, tonumber(arg) or 0)
	elseif state == "w" then
		local rn = arg and self:RosterName(arg)
		if rn then self:LcGive(rec, rn) end
	elseif state == "r" then
		local left = tonumber(arg) or 0
		self:LcResume(rec, left, tonumber(arg2))
		if left > 0 and fromHolder and not syncing and self.UI then self.UI:Show() end
	end
	self:Dirty()
end

function PLS:DropFinished(itemID)
	local r = itemID and self:FindRecord(itemID, false)
	if r and (r.closed or self:Now() >= (r.expires or 0)) then
		self:DropCards(function(x) return x == r end)
		self:Dirty()
		return true
	end
	return false
end

function PLS:Share(itemID, boss, isTest)
	if isTest and not self:TestAllowedFrom(nil) then
		self:Reveal()
		return nil
	end
	if not isTest then self:DropFinished(tonumber(itemID)) end
	self.sharing = (not isTest) or nil
	local rec = self:CreateRecord(itemID, self:PlayerName(), boss or "", nil, isTest)
	self.sharing = nil
	if rec and not isTest then rec.shared = true end
	if rec then
		if not isTest and self:InGroup() then self:Enqueue("F" .. self.SEP .. rec.key) end
		self:BroadcastRecord(rec)
		self:Reveal()
	end
	return rec
end

function PLS:Dirty()
	self._dirty = true
end

local DEFAULTS = {
	minQuality = 4,
	timer      = 30,
	scale      = 1.0,
	point      = nil,
	autoShare  = true,
	mode       = "roll",
	ownMode    = "show",
	announce   = true,
	logMode    = "boss",
	logShares  = false,
	logAccount = false,
	view       = "rolls",
	classOnly  = false,
	autoOpen   = true,
	cfgVersion = 5,
}

PLS.QUALITY_NAMES = { "Poor", "Common", "Uncommon", "Rare", "Epic", "Legendary" }

function PLS:MinQuality()
	if self.leaderQuality and self.leaderQualityFrom == self:LeaderName() and self:LeaderDecides() then
		return self.leaderQuality
	end
	return self:DB().minQuality or 3
end

function PLS:BroadcastQuality()
	if self:InGroup() then self:Enqueue("L" .. self.SEP .. tostring(self:DB().minQuality or 3)) end
end

function PLS:SetMinQuality(q)
	q = tonumber(q)
	if not q then return false end
	q = math.floor(q)
	if q < 0 or q > 5 then return false end
	if self:LeaderDecides() then
		self:Reveal()
		return true
	end
	self:DB().minQuality = q
	if self:IsLeader() then self:BroadcastQuality() end
	self:Reveal()
	if self.UI and self.UI.RefreshQuality then self.UI:RefreshQuality() end
	self:Dirty()
	return true
end

PLS.MODE_UNSET = 86400

function PLS:RaidRank(name)
	for i = 1, (GetNumRaidMembers() or 0) do
		local nm, rank = GetRaidRosterInfo(i)
		if nm == name then return rank or 0 end
	end
	return 0
end

function PLS:AssistDecides()
	for name in pairs(self.assistHeard or {}) do
		if self:RaidRank(name) == 1 and self:IsLivePeer(name) then return true end
	end
	return false
end

function PLS:ModeSetter()
	if self:IsLeader() then return "leader" end
	if self:LeaderHasAddon() then return nil end
	if self:RaidRank(self:PlayerName()) == 1 then return "assist" end
	if self:AssistDecides() then return nil end
	return "self"
end

function PLS:AssistMode()
	if self.assistMode then return self.assistMode end
	if self:RaidRank(self:PlayerName()) == 1 then
		return { mode = (self:DB().ownMode == "roll") and "roll" or "show", from = self:PlayerName(), setAt = -math.huge }
	end
	return nil
end

function PLS:Mode()
	local who = self:ModeSetter()
	if who == "leader" or (who == nil and self:LeaderHasAddon()) then
		return (self:DB().mode == "show") and "show" or "roll"
	end
	local own = (self:DB().ownMode == "roll") and "roll" or "show"
	if who == "assist" or who == nil then
		local am = self.assistMode
		if am then return (am.mode == "roll") and "roll" or "show" end
		return (who == "assist") and own or "show"
	end
	return own
end

function PLS:TakeAssistMode(m, from, age)
	self.assistHeard = self.assistHeard or {}
	self.assistHeard[from] = true
	age = tonumber(age)
	local setAt = (not age or age >= self.MODE_UNSET) and -math.huge or (self:Now() - math.max(0, age))
	local cur = self:AssistMode()
	local newer = not cur or setAt > cur.setAt
		or (setAt == cur.setAt and from < cur.from)
	if not newer then return end
	self.assistMode = { mode = m, from = from, setAt = setAt }
	self:Dirty()
end

function PLS:BroadcastAssistMode()
	local am = self:AssistMode()
	if not am then return end
	local age = (am.setAt == -math.huge) and self.MODE_UNSET or math.max(0, math.floor(self:Now() - am.setAt))
	self:Enqueue("M" .. self.SEP .. am.mode .. self.SEP .. age)
end

function PLS:IsLeader()
	if (GetNumRaidMembers() or 0) > 0 then
		return IsRaidLeader() and true or false
	end
	if (GetNumPartyMembers() or 0) > 0 then
		return IsPartyLeader() and true or false
	end
	return true
end

function PLS:SenderIsLeader(name)
	if not name then return false end
	if name == UnitName("player") then return self:IsLeader() end

	local n = GetNumRaidMembers() or 0
	if n > 0 then
		for i = 1, n do
			local nm, rank = GetRaidRosterInfo(i)
			if nm == name then return rank == 2 end
		end
		return false
	end
	for i = 1, (GetNumPartyMembers() or 0) do
		if UnitName("party" .. i) == name then
			return (UnitIsPartyLeader and UnitIsPartyLeader("party" .. i)) and true or false
		end
	end
	return false
end

function PLS:BroadcastMode(m)
	self:Enqueue("M" .. self.SEP .. (m or self:Mode()))
end

function PLS:SetMode(m, remote)
	if m ~= "roll" and m ~= "show" then return false end
	if remote then
		if self:DB().mode == m then return true end
		self:DB().mode = m
		self:Dirty()
		return true
	end
	local who = self:ModeSetter()
	if not who then return false end
	if who == "leader" then
		if self:DB().mode == m then return true end
		self:DB().mode = m
		self:BroadcastMode(m)
	elseif who == "assist" then
		self:DB().ownMode = m
		self.assistMode = { mode = m, from = self:PlayerName(), setAt = self:Now() }
		self:BroadcastAssistMode()
	else
		if self:Mode() == m then return true end
		self:DB().ownMode = m
	end
	self:Dirty()
	return true
end

function PLS:DB()
	if type(PlootSDB) ~= "table" then PlootSDB = {} end
	for k, v in pairs(DEFAULTS) do
		if PlootSDB[k] == nil then PlootSDB[k] = v end
	end
	if (PlootSDB.cfgVersion or 0) < 2 then
		PlootSDB.cfgVersion = 2
		PlootSDB.announce = true
	end
	if (PlootSDB.cfgVersion or 0) < 3 then
		PlootSDB.cfgVersion = 3
	end
	if (PlootSDB.cfgVersion or 0) < 4 then
		PlootSDB.cfgVersion = 4
		if PlootSDB.timer == 90 then PlootSDB.timer = 30 end
	end
	if (PlootSDB.cfgVersion or 0) < 5 then
		PlootSDB.cfgVersion = 5
		for _, e in ipairs(PlootSDB.history or {}) do
			if e.b == "Saronite Animus" then e.b = "General Vezax" end
		end
	end
	return PlootSDB
end

PLS.peers = {}
PLS.peerAnn = {}

function PLS:MarkPeer(name)
	if name and name ~= "" then self.peers[name] = self:Now() end
end

function PLS:IsLivePeer(name)
	local seen = self.peers[name]
	if not seen or (self:Now() - seen) >= (self.PEER_TTL or 600) then return false end
	if self.RosterName and not self:RosterName(name) then return false end
	return true
end

function PLS:PeerCount()
	local n = 0
	for name in pairs(self.peers) do
		if self:IsLivePeer(name) then n = n + 1 end
	end
	return n
end

function PLS:ClearPeers()
	self.peers = {}
	self.peerAnn = {}
	self.repeats = nil
	self.assistMode, self.assistHeard = nil, nil
	self:Dirty()
end

function PLS:AnnouncerRank(name)
	if name == self:LeaderName() then return 1 end
	return 2
end

function PLS:CurrentAnnouncer()
	local me = self:PlayerName()
	if self:IsLeader() then
		return self:DB().announce and me or nil
	end
	if self:LeaderDecides() then
		local lead = self:LeaderName()
		return self.peerAnn[lead] and lead or nil
	end
	local best, bestRank
	if self:DB().announce then best, bestRank = me, self:AnnouncerRank(me) end
	for name, on in pairs(self.peerAnn) do
		if on and name ~= me and self:IsLivePeer(name) then
			local rank = self:AnnouncerRank(name)
			if not best or rank < bestRank or (rank == bestRank and name < best) then
				best, bestRank = name, rank
			end
		end
	end
	return best
end

function PLS:IsAnnouncer()
	if not self:DB().announce then return false end
	return self:CurrentAnnouncer() == self:PlayerName()
end

function PLS:BroadcastAnnounceState()
	self:Enqueue("S" .. self.SEP .. (self:DB().announce and "1" or "0"))
end

function PLS:SetAnnounce(on)
	self:DB().announce = on and true or false
	self:BroadcastAnnounceState()
	self:Dirty()
end

function PLS:LeaderName()
	local n = GetNumRaidMembers() or 0
	if n > 0 then
		for i = 1, n do
			local nm, rank = GetRaidRosterInfo(i)
			if rank == 2 then return nm end
		end
		return nil
	end
	if (GetNumPartyMembers() or 0) > 0 then
		if IsPartyLeader() then return UnitName("player") end
		for i = 1, (GetNumPartyMembers() or 0) do
			if UnitIsPartyLeader and UnitIsPartyLeader("party" .. i) then
				return UnitName("party" .. i)
			end
		end
	end
	return UnitName("player")
end

function PLS:LeaderHasAddon()
	local nm = self:LeaderName()
	if not nm then return false end
	if nm == self:PlayerName() then return true end
	return self:IsLivePeer(nm)
end

function PLS:LeaderDecides()
	if self:IsLeader() then return false end
	local nm = self:LeaderName()
	return nm ~= nil and nm ~= self:PlayerName() and self:IsLivePeer(nm)
end

function PLS:CanAnnounce()
	return not self:LeaderDecides()
end

function PLS:TestAllowedFrom(name)
	if name == nil or name == self:PlayerName() then return not self:LeaderDecides() end
	if not (self:IsLeader() or self:LeaderDecides()) then return true end
	return self:SenderIsLeader(name)
end

function PLS:ShouldAutoAnnounce(rec)
	return self:IsAnnouncer()
end

function PLS:EffectiveMode()
	return self:Mode()
end

function PLS:ChatChannel()
	if (GetNumRaidMembers() or 0) > 0 then return "RAID" end
	if (GetNumPartyMembers() or 0) > 0 then return "PARTY" end
	return nil
end

local announceQueue, announceBusy, announceGen = {}, false, 0

PLS.ANN_GAP      = 0.1
PLS.FLOOD_BURST  = 3
PLS.FLOOD_WINDOW = 1.0
PLS.FLOOD_PAUSE  = 1.2
local lastSent, streak = nil, 0

local function pumpAnnounce(gen)
	if gen ~= announceGen then return end
	local line = table.remove(announceQueue, 1)
	if not line then
		announceBusy = false
		return
	end
	local now = GetTime()
	local ch = PLS:ChatChannel()
	if ch then SendChatMessage(line, ch) end
	if lastSent and (now - lastSent) < (PLS.FLOOD_WINDOW or 1.0) then
		streak = streak + 1
	else
		streak = 1
	end
	lastSent = now
	local wait = PLS.ANN_GAP or 0.1
	if streak >= (PLS.FLOOD_BURST or 3) then
		wait = math.max(wait, PLS.FLOOD_PAUSE or 1.2)
	end
	PLS:After(wait, function() pumpAnnounce(gen) end)
end

function PLS:QueueChat(line)
	if not line or line == "" then return end
	announceQueue[#announceQueue + 1] = line
	if not announceBusy then
		announceBusy = true
		pumpAnnounce(announceGen)
	end
end

function PLS:AnnounceText(rec, names)
	if not rec then return nil end
	names = names or rec.ownerList or { rec.owner or "?" }
	local link = rec.link or ("[" .. tostring(rec.name or "?") .. "]")
	local tail = " looted " .. link
	local lines = {}
	local function Group(list, t)
		local cur = ""
		for _, n in ipairs(list) do
			local nxt = (cur == "") and n or (cur .. ", " .. n)
			if #nxt + #t > 250 and cur ~= "" then
				lines[#lines + 1] = cur .. t
				cur = n
			else
				cur = nxt
			end
		end
		if cur ~= "" then lines[#lines + 1] = cur .. t end
	end
	local plain, extra = {}, {}
	for _, n in ipairs(names) do
		if rec.xtra and rec.xtra[n] then extra[#extra + 1] = n else plain[#plain + 1] = n end
	end
	Group(plain, tail)
	Group(extra, tail .. " (xtra)")
	if #lines == 0 then lines[1] = "?" .. tail end
	return lines[1], lines
end

function PLS:AnnounceRecord(rec, how)
	if not rec then return false end
	rec.annSet = rec.annSet or {}
	local recent = rec.announced and (self:Now() - rec.announced) < (self.ANN_REPEAT or 45)
	local names = {}
	for _, n in ipairs(rec.ownerList or { rec.owner }) do
		if (how ~= "new" and not recent) or not rec.annSet[n] then
			names[#names + 1] = n
		end
	end
	if #names == 0 then return false end
	if not self:ChatChannel() then return false end
	local _, lines = self:AnnounceText(rec, names)
	if not lines then return false end
	for _, n in ipairs(names) do rec.annSet[n] = true end
	rec.announced = self:Now()
	rec.autoDue, rec.autoFirst = nil, nil
	self:BroadcastAnnounced(rec, names)
	for _, line in ipairs(lines) do
		announceQueue[#announceQueue + 1] = line
	end
	if not announceBusy then
		announceBusy = true
		pumpAnnounce(announceGen)
	end
	return true
end

function PLS:ProcessAutoAnnounce()
	local t = GetTime()
	for _, k in ipairs(self.order) do
		local rec = self.records[k]
		if rec and rec.autoDue and t >= rec.autoDue then
			if not rec.link and t < (rec.autoFirst or t) + (self.ANN_CAP or 15) then
				rec.autoDue = t + 0.5
			else
				rec.autoDue = nil
				if self:DB().announce and self:IsAnnouncer() then
					self:AnnounceRecord(rec, "new")
				end
				rec.autoFirst = nil
			end
		end
	end
end

function PLS:DropAnnounceQueue()
	announceQueue = {}
	announceBusy = false
	announceGen = announceGen + 1
end

local ev = CreateFrame("Frame")

ev:SetScript("OnEvent", function(_, event, ...)
	local fn = PLS["EV_" .. (event or "")]
	if fn then fn(PLS, ...) end
end)

ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("CHAT_MSG_ADDON")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:RegisterEvent("PLAYER_REGEN_DISABLED")
ev:RegisterEvent("START_LOOT_ROLL")
ev:RegisterEvent("SPELL_CONFIRMATION_PROMPT")
ev:RegisterEvent("BONUS_ROLL_RESULT")
ev:RegisterEvent("PARTY_MEMBERS_CHANGED")
ev:RegisterEvent("RAID_ROSTER_UPDATE")
ev:RegisterEvent("GROUP_ROSTER_UPDATE")
ev:RegisterEvent("GET_ITEM_INFO_RECEIVED")
for _, e in ipairs({ "TRADE_SHOW", "TRADE_UPDATE", "TRADE_PLAYER_ITEM_CHANGED", "TRADE_TARGET_ITEM_CHANGED",
	"TRADE_ACCEPT_UPDATE", "TRADE_CLOSED", "UI_INFO_MESSAGE", "UI_ERROR_MESSAGE" }) do
	ev:RegisterEvent(e)
end

local function InInstance()
	if not IsInInstance then return false end
	local ok, inside = pcall(IsInInstance)
	return ok and inside and true or false
end

PLS.KILL_LATE = 5
function PLS:MarkKill(name, guid, rank, late)
	local now = self:Now()
	local same = self.lastKill and ((now - self.lastKill) < 15
		or (self.killFight ~= nil and self.killFight == self.fightStartAt and self:KillWindow()))
	if not same then
		self.lastKill = now
		self.killFight = self.fightStartAt
	end
	self.combatSinceKill = false
	if self.batchKill ~= self.lastKill and self.lineRunEnd
		and (GetTime() - self.lineRunEnd) <= (self.KILL_LATE or 5) then
		self.batchKill, self.batchAt = self.lastKill, self.lineRunStart
	end
	self:GuessBoss(name, guid, rank or 1)
	local open, mine
	for _, k in ipairs(self.order) do
		local r = self.records[k]
		if r and not r.shared and not r.replayed
			and (now - r.created) <= (late or self.KILL_LATE or 5) then
			if self.HistoryAdd and not r.hist then self:HistoryAdd(r) end
			if not r.test then
				if self.bossGuess then r.boss = self.bossGuess end
				mine = true
				if not self:ClassHides(r) then open = true end
			end
		end
	end
	if mine and self.lastBatch then self.lastBatchKill = self.lastKill end
	if open then self:OpenByItself() end
end

PLS.XTRA_AFTER  = 0.75
PLS.XTRA_WINDOW = 185
PLS.LINE_GAP    = 1.0

function PLS:LootLineTiming()
	local t = GetTime()
	if not (self.lineRunEnd and (t - self.lineRunEnd) <= self.LINE_GAP) then self.lineRunStart = t end
	self.lineRunEnd = t
	if not self.lastKill or self.combatSinceKill then return false end
	if self.batchKill ~= self.lastKill then
		self.batchKill, self.batchAt = self.lastKill, self.lineRunStart
	end
	local d = t - (self.batchAt or t)
	return d > self.XTRA_AFTER and d <= self.XTRA_WINDOW
end

function PLS:MarkXtra(rec, owner)
	if not rec or not owner then return end
	rec.xtra = rec.xtra or {}
	rec.xtra[owner] = true
	if rec.hist then rec.hist.x = self:XtraCount(rec) end
end

function PLS:XtraCount(rec)
	local n = 0
	if rec and rec.xtra then
		for _ in pairs(rec.xtra) do n = n + 1 end
	end
	return n
end

function PLS.XtraLabel(n, copies)
	if type(n) == "number" and n >= 1 and n < (copies or 1) then return n .. "x xtra" end
	return "xtra"
end

function PLS:EV_BONUS_ROLL_RESULT(kind, link)
	if kind ~= "item" or type(link) ~= "string" then return end
	local id = tonumber(link:match("item:(%d+)"))
	if not id then return end
	local me = self:PlayerName()
	for _, k in ipairs(self.order) do
		local r = self.records[k]
		if r and r.itemID == id and r.owners and r.owners[me] and (self:Now() - (r.created or 0)) <= 10 then
			self:MarkXtra(r, me)
			return
		end
	end
	self.bonusPending = { id = id, at = GetTime() }
end

function PLS:TakeBonusPending(id, owner)
	local p = self.bonusPending
	if not p or p.id ~= id or owner ~= self:PlayerName() or (GetTime() - p.at) > 10 then return false end
	self.bonusPending = nil
	return true
end

function PLS:OpenByItself()
	if self.UI and self:DB().autoOpen then self.UI:Show() end
end

function PLS:AutoShow(rec)
	if not self.UI or not rec or self:ClassHides(rec) then return end
	if rec.test or rec.shared or self:KillWindow() then self:OpenByItself() end
end

function PLS:HookDBM()
	if self.dbmHooked then return end
	local dbm = _G.DBM
	if type(dbm) ~= "table" or type(dbm.RegisterCallback) ~= "function" then return end
	local ok = pcall(dbm.RegisterCallback, dbm, "DBM_Kill", function(_, mod)
		local name = type(mod) == "table" and PLS.ENCOUNTER_MODS and PLS.ENCOUNTER_MODS[mod.id or ""]
		if name then PLS:MarkKill(name, nil, 3) end
	end)
	self.dbmHooked = ok and true or nil
end

local function NpcID(guid)
	return guid and tonumber(tostring(guid):sub(8, 12), 16) or nil
end
PLS.NpcID = NpcID

function PLS:GuessBoss(name, guid, rank)
	local enc = self.ENCOUNTERS and self.ENCOUNTERS[NpcID(guid) or 0]
	if enc then name, rank = enc, 2 end
	if not name or name == "" then return end
	local top = self.bossRank or 0
	if top == 3 and self.bossGuessAt and (self:Now() - self.bossGuessAt) > (self.DBM_HOLD or 30) then top = 0 end
	if rank >= top then
		self.bossGuess, self.bossGuessAt, self.bossRank = name, self:Now(), rank
	end
end

PLS.ENCOUNTERS = {
	[16151] = "Attumen the Huntsman", [16152] = "Attumen the Huntsman",
	[17521] = "The Big Bad Wolf",
	[21752] = "Chess Event", [21684] = "Chess Event",
	[15691] = "The Curator",
	[16457] = "Maiden of Virtue",
	[15687] = "Moroes",
	[16180] = "Shadikith the Glider",
	[16179] = "Hyakiss the Lurker",
	[16181] = "Rokad the Ravager",
	[15689] = "Netherspite",
	[17225] = "Nightbane",
	[15690] = "Prince Malchezaar",
	[17534] = "Romulo and Julianne", [17533] = "Romulo and Julianne",
	[16524] = "Shade of Aran",
	[15688] = "Terestian Illhoof",
	[18168] = "Wizard of Oz",
	[24882] = "Brutallus",
	[25165] = "Eredar Twins", [25166] = "Eredar Twins",
	[25038] = "Felmyst",
	[24850] = "Kalecgos", [24892] = "Kalecgos",
	[25315] = "Kil'jaeden",
	[25741] = "M'uru", [25840] = "M'uru",
	[15956] = "Anub'Rekhan",
	[15953] = "Grand Widow Faerlina",
	[15952] = "Maexxna",
	[15932] = "Gluth",
	[15931] = "Grobbulus",
	[16028] = "Patchwerk",
	[15928] = "Thaddius",
	[15990] = "Kel'Thuzad",
	[15989] = "Sapphiron",
	[16060] = "Gothik the Harvester",
	[16063] = "Four Horsemen", [16064] = "Four Horsemen", [16065] = "Four Horsemen", [30549] = "Four Horsemen",
	[16061] = "Instructor Razuvious",
	[15936] = "Heigan the Unclean",
	[16011] = "Loatheb",
	[15954] = "Noth the Plaguebringer",
	[28860] = "Sartharion",
	[30451] = "Shadron",
	[30452] = "Tenebron",
	[30449] = "Vesperon",
	[39751] = "Baltharus the Warborn",
	[39863] = "Halion the Twilight Destroyer", [40142] = "Halion the Twilight Destroyer",
	[39747] = "Saviana Ragefire",
	[39746] = "General Zarithrian",
	[28859] = "Malygos",
	[31125] = "Archavon the Stone Watcher",
	[33993] = "Emalon the Storm Watcher",
	[35013] = "Koralon the Flame Watcher",
	[38433] = "Toravon the Ice Watcher",
	[32871] = "Algalon the Observer",
	[33515] = "Auriaya",
	[33113] = "Flame Leviathan",
	[32906] = "Freya", [32913] = "Freya", [32914] = "Freya", [32915] = "Freya",
	[33271] = "General Vezax",
	[32845] = "Hodir", [32926] = "Hodir",
	[33118] = "Ignis the Furnace Master",
	[32867] = "The Iron Council", [32927] = "The Iron Council", [32857] = "The Iron Council",
	[32930] = "Kologarn",
	[33432] = "Mimiron",
	[33186] = "Razorscale",
	[32865] = "Thorim",
	[33293] = "XT-002 Deconstructor",
	[33288] = "Yogg-Saron",
	[34564] = "Anub'arak",
	[34458] = "Faction Champions", [34451] = "Faction Champions", [34459] = "Faction Champions", [34448] = "Faction Champions", [34449] = "Faction Champions", [34445] = "Faction Champions", [34456] = "Faction Champions", [34447] = "Faction Champions", [34441] = "Faction Champions", [34454] = "Faction Champions", [34444] = "Faction Champions", [34455] = "Faction Champions", [34450] = "Faction Champions", [34453] = "Faction Champions", [34461] = "Faction Champions", [34460] = "Faction Champions", [34469] = "Faction Champions", [34467] = "Faction Champions", [34468] = "Faction Champions", [34471] = "Faction Champions", [34465] = "Faction Champions", [34466] = "Faction Champions", [34473] = "Faction Champions", [34472] = "Faction Champions", [34470] = "Faction Champions", [34463] = "Faction Champions", [34474] = "Faction Champions", [34475] = "Faction Champions", [110000] = "Faction Champions", [110004] = "Faction Champions", [110010] = "Faction Champions",
	[34780] = "Lord Jaraxxus",
	[34797] = "Northrend Beasts",
	[34497] = "Val'kyr Twins", [34496] = "Val'kyr Twins",
	[36853] = "Sindragosa",
	[36789] = "Valithria Dreamwalker",
	[37970] = "Blood Prince Council", [37972] = "Blood Prince Council", [37973] = "Blood Prince Council",
	[37955] = "Blood-Queen Lana'thel",
	[36597] = "The Lich King",
	[37813] = "Deathbringer Saurfang",
	[36855] = "Lady Deathwhisper",
	[36939] = "Icecrown Gunship Battle", [37215] = "Icecrown Gunship Battle", [36948] = "Icecrown Gunship Battle", [37540] = "Icecrown Gunship Battle",
	[36612] = "Lord Marrowgar",
	[36626] = "Festergut",
	[36678] = "Professor Putricide",
	[36627] = "Rotface",
	[10184] = "Onyxia",
}
PLS.ENCOUNTER_MODS = {
	["Attumen"] = "Attumen the Huntsman", ["BigBadWolf"] = "The Big Bad Wolf", ["Chess"] = "Chess Event", ["Curator"] = "The Curator", ["Maiden"] = "Maiden of Virtue", ["Moroes"] = "Moroes", ["Shadikith"] = "Shadikith the Glider", ["Hyakiss"] = "Hyakiss the Lurker", ["Rokad"] = "Rokad the Ravager", ["Netherspite"] = "Netherspite", ["NightbaneRaid"] = "Nightbane", ["Prince"] = "Prince Malchezaar", ["RomuloAndJulianne"] = "Romulo and Julianne", ["Aran"] = "Shade of Aran", ["TerestianIllhoof"] = "Terestian Illhoof", ["Oz"] = "Wizard of Oz",
	["Brutallus"] = "Brutallus", ["Twins"] = "Eredar Twins", ["Felmyst"] = "Felmyst", ["Kal"] = "Kalecgos", ["Kil"] = "Kil'jaeden", ["Muru"] = "M'uru",
	["Anub'Rekhan"] = "Anub'Rekhan", ["Faerlina"] = "Grand Widow Faerlina", ["Maexxna"] = "Maexxna", ["Gluth"] = "Gluth", ["Grobbulus"] = "Grobbulus", ["Patchwerk"] = "Patchwerk", ["Thaddius"] = "Thaddius", ["Kel'Thuzad"] = "Kel'Thuzad", ["Sapphiron"] = "Sapphiron", ["Gothik"] = "Gothik the Harvester", ["Horsemen"] = "Four Horsemen", ["Razuvious"] = "Instructor Razuvious", ["Heigan"] = "Heigan the Unclean", ["Loatheb"] = "Loatheb", ["Noth"] = "Noth the Plaguebringer",
	["Sartharion"] = "Sartharion", ["Shadron"] = "Shadron", ["Tenebron"] = "Tenebron", ["Vesperon"] = "Vesperon", ["Baltharus"] = "Baltharus the Warborn", ["Halion"] = "Halion the Twilight Destroyer", ["Saviana"] = "Saviana Ragefire", ["Zarithrian"] = "General Zarithrian",
	["Malygos"] = "Malygos",
	["Archavon"] = "Archavon the Stone Watcher", ["Emalon"] = "Emalon the Storm Watcher", ["Koralon"] = "Koralon the Flame Watcher", ["Toravon"] = "Toravon the Ice Watcher",
	["Algalon"] = "Algalon the Observer", ["Auriaya"] = "Auriaya", ["FlameLeviathan"] = "Flame Leviathan", ["Freya"] = "Freya", ["GeneralVezax"] = "General Vezax", ["Hodir"] = "Hodir", ["Ignis"] = "Ignis the Furnace Master", ["IronCouncil"] = "The Iron Council", ["Kologarn"] = "Kologarn", ["Mimiron"] = "Mimiron", ["Razorscale"] = "Razorscale", ["Thorim"] = "Thorim", ["XT002"] = "XT-002 Deconstructor", ["YoggSaron"] = "Yogg-Saron",
	["Anub'arak_Coliseum"] = "Anub'arak", ["Champions"] = "Faction Champions", ["Jaraxxus"] = "Lord Jaraxxus", ["NorthrendBeasts"] = "Northrend Beasts", ["ValkTwins"] = "Val'kyr Twins",
	["Sindragosa"] = "Sindragosa", ["Valithria"] = "Valithria Dreamwalker", ["BPCouncil"] = "Blood Prince Council", ["Lanathel"] = "Blood-Queen Lana'thel", ["LichKing"] = "The Lich King", ["Deathbringer"] = "Deathbringer Saurfang", ["Deathwhisper"] = "Lady Deathwhisper", ["GunshipBattle"] = "Icecrown Gunship Battle", ["LordMarrowgar"] = "Lord Marrowgar", ["Festergut"] = "Festergut", ["Putricide"] = "Professor Putricide", ["Rotface"] = "Rotface",
	["Onyxia"] = "Onyxia",
}

PLS.FIGHT_LOOT = 120
PLS.FIGHT_END_LATE = 15
function PLS:FightLootKill(late)
	local enc, at = self.pendingEnc, self.pendingEncAt
	if not enc or not at then return false end
	if self.inFight or (self:Now() - at) > (self.FIGHT_LOOT or 120) then return false end
	self.pendingEnc, self.pendingEncAt = nil, nil
	self:MarkKill(enc, nil, 2, late)
	return true
end

PLS.BURST_NAMES = 3
PLS.BURST_SPAN  = 0.75
PLS.burstNames = {}
function PLS:LootBurstKill(id, owner, msg)
	if self:WasRolled(id) then return false end
	local _, _, quality = GetItemInfo(id)
	if not quality then
		quality = self.LINK_QUALITY[(msg:match("|c%x%x(%x%x%x%x%x%x)|Hitem:") or ""):lower()]
	end
	if not quality or quality < 4 then return false end
	local t, names = GetTime(), self.burstNames
	if not (self.burstAt and (t - self.burstAt) <= self.BURST_SPAN) then
		for k in pairs(names) do names[k] = nil end
		self.burstAt, self.burstN = t, 0
	end
	if not names[owner] then
		names[owner] = true
		self.burstN = self.burstN + 1
	end
	if self.burstN < self.BURST_NAMES then return false end
	if self:KillWindow() or not InInstance() then return false end
	if self.lastKill and self.fightStartAt and self.lastKill >= self.fightStartAt then return false end
	local enc = self.fightSeen
	if not enc and self.prevEnc and self.prevEncAt
		and (self:Now() - self.prevEncAt) <= (self.FIGHT_LOOT or 120) then
		enc = self.prevEnc
	end
	if not enc then return false end
	self.prevEnc, self.prevEncAt = nil, nil
	self:MarkKill(enc, nil, 2)
	return true
end

function PLS:GroupInCombat()
	if self.selfCombat then return true end
	local f = UnitAffectingCombat
	if type(f) ~= "function" then return false end
	if f("player") then return true end
	local raid = GetNumRaidMembers() or 0
	if raid > 0 then
		for i = 1, raid do
			if f("raid" .. i) then return true end
		end
	else
		for i = 1, (GetNumPartyMembers() or 0) do
			if f("party" .. i) then return true end
		end
	end
	return false
end

function PLS:FightCheck()
	local on = self:GroupInCombat()
	if on and not self.inFight then
		self:FightStart()
	elseif not on and self.inFight then
		self:FightEnd()
	end
end

function PLS:FightStart()
	self.combatSinceKill = true
	self.fightStartAt = self:Now()
	self.bossRank = 0
	self.inFight = true
	self.fightSeen = nil
	self.prevEnc, self.prevEncAt = self.pendingEnc, self.pendingEncAt
	self.pendingEnc, self.pendingEncAt = nil, nil
end

function PLS:FightEnd()
	self.inFight = false
	local now, start = self:Now(), self.fightStartAt or 0
	if self.fightSeen and not (self.lastKill and self.lastKill >= start) then
		self.pendingEnc, self.pendingEncAt = self.fightSeen, now
		local late = math.min(self.FIGHT_END_LATE or 15, now - start)
		for _, k in ipairs(self.order) do
			local r = self.records[k]
			if r and not r.shared and not r.replayed and not r.test
				and (now - r.created) <= late then
				self:FightLootKill(late)
				break
			end
		end
	end
	self.fightSeen = nil
end

function PLS:EV_PLAYER_REGEN_ENABLED()
	self:TrackBossGuess()
	if InInstance() and self.bossGradeAt and (self:Now() - self.bossGradeAt) <= 5 then
		self:MarkKill(nil)
	end
	self.selfCombat = false
	self:FightCheck()
end

function PLS:EV_PLAYER_REGEN_DISABLED()
	self.selfCombat = true
	self:FightCheck()
end

function PLS:KillWindow()
	return self.lastKill ~= nil and (self:Now() - self.lastKill) <= 120
		and not self.combatSinceKill
end

function PLS:PeerKill(name)
	if not name or name == "" or self:KillWindow() then return end
	if not self.encNames then
		self.encNames = {}
		for _, n in pairs(self.ENCOUNTERS or {}) do self.encNames[n] = true end
	end
	self.pendingEnc, self.pendingEncAt = nil, nil
	self:MarkKill(name, nil, self.encNames[name] and 2 or 1)
end

PLS.PROMPT_BOSS = {
	["Cache of Living Stone"] = "Kologarn",
	["Cache of Winter"] = "Hodir", ["Rare Cache of Winter"] = "Hodir",
	["Cache of Storms"] = "Thorim", ["Rare Cache of Storms"] = "Thorim",
	["Freya's Gift"] = "Freya",
	["Cache of Innovation"] = "Mimiron",
	["Gift of the Observer"] = "Algalon the Observer",
	["Steelbreaker"] = "The Iron Council", ["Runemaster Molgeim"] = "The Iron Council",
	["Stormcaller Brundir"] = "The Iron Council",
	["Four Horsemen Chest"] = "Four Horsemen",
	["Alexstrasza's Gift"] = "Malygos",
	["Champions' Cache"] = "Faction Champions",
	["Gormok the Impaler"] = "Northrend Beasts", ["Acidmaw"] = "Northrend Beasts",
	["Dreadscale"] = "Northrend Beasts", ["Icehowl"] = "Northrend Beasts",
	["Fjola Lightbane"] = "Val'kyr Twins", ["Eydis Darkbane"] = "Val'kyr Twins",
	["Gunship Armory"] = "Icecrown Gunship Battle",
	["Deathbringer's Cache"] = "Deathbringer Saurfang",
	["Prince Valanar"] = "Blood Prince Council", ["Prince Keleseth"] = "Blood Prince Council",
	["Prince Taldaram"] = "Blood Prince Council",
	["Cache of the Dreamwalker"] = "Valithria Dreamwalker",
}
function PLS:EV_SPELL_CONFIRMATION_PROMPT(key, ctype, text)
	if ctype ~= (_G.CONFIRMATION_PROMPT_BONUS_ROLL or 1) then return end
	if type(text) ~= "string" or text == "" then return end
	if not self.encNames then
		self.encNames = {}
		for _, n in pairs(self.ENCOUNTERS or {}) do self.encNames[n] = true end
	end
	local name = self.PROMPT_BOSS[text] or text
	if not (self.lastKill and (self:Now() - self.lastKill) < 15) then self.bossRank = 0 end
	self.pendingEnc, self.pendingEncAt = nil, nil
	self:MarkKill(name, nil, (self.PROMPT_BOSS[text] or self.encNames[name]) and 2 or 1)
end

function PLS:EV_START_LOOT_ROLL(rollID)
	local link = GetLootRollItemLink and GetLootRollItemLink(rollID)
	local id = link and link:match("item:(%d+)")
	if id and self.MarkRolled then self:MarkRolled(id) end
end

function PLS:EV_CHAT_MSG_ADDON(prefix, msg, channel, sender)
	self:OnAddonMessage(prefix, msg, channel, sender)
end

function PLS:UpdateItemInfo(onlyID)
	local changed = false
	local keep
	for idx, k in ipairs(self.order) do
		local rec = self.records[k]
		local drop = false
		if rec and rec.infoPending and (not onlyID or rec.itemID == onlyID) then
			local name, link, quality, _, _, _, _, _, _, icon = GetItemInfo(rec.itemID)
			if name then
				rec.name, rec.link, rec.quality = name, link, quality or 1
				rec.icon = icon or rec.icon
				rec.infoPending = nil
				if rec.hist then rec.hist.n, rec.hist.q, rec.hist.ic = rec.name, rec.quality, rec.icon end
				if not rec.test and not rec.shared and (quality or 1) < self:MinQuality() then drop = true end
				if self:NeverShown(rec.itemID) then drop = true end
				changed = true
			elseif not rec.queriedAt or (GetTime() - rec.queriedAt) >= 5 then
				rec.queriedAt = GetTime()
				self:QueryItem(rec.itemID)
			end
		end
		if (drop or not rec) and not keep then
			keep = {}
			for j = 1, idx - 1 do keep[j] = self.order[j] end
		end
		if drop then
			if self.HistoryForget then self:HistoryForget(rec) end
			self.records[k] = nil
		elseif rec and keep then
			keep[#keep + 1] = k
		end
	end
	if keep then self.order = keep end
	if changed then self:Dirty() end
end

function PLS:EV_GET_ITEM_INFO_RECEIVED(itemID)
	self:UpdateItemInfo(tonumber(itemID))
end

function PLS:OnRosterChanged()
	local raid = GetNumRaidMembers() or 0
	local unit, count = (raid > 0) and "raid" or "party", (raid > 0) and raid or (GetNumPartyMembers() or 0)
	for i = 1, count do
		local _, class = UnitClass(unit .. i)
		self:RememberClass(UnitName(unit .. i), class)
	end
	if self:InGroup() then
		self.rosterSyncAt = GetTime() + 3
	else
		self.rosterSyncAt = nil
		self:ClearPeers()
	end
end
function PLS:EV_PARTY_MEMBERS_CHANGED() self:OnRosterChanged() end
function PLS:EV_RAID_ROSTER_UPDATE() self:OnRosterChanged() end
function PLS:EV_GROUP_ROSTER_UPDATE() self:OnRosterChanged() end

function PLS:EV_PLAYER_ENTERING_WORLD()
	self:ClearPeers()
	if self:InGroup() then
		self.lastSyncAt = nil
		self:After(4.0, function() PLS:RequestSync() end)
	end
end

function PLS:EV_PLAYER_LOGIN()
	self.quietUntil = GetTime() + 30
	self:RememberClass(UnitName("player"), select(2, UnitClass("player")))
	self:BroadcastAnnounceState()
	self:DB()
	self:InitLoot()
	self:HookDBM()
	self:StartVersionCheck()
	if self.UI then self.UI:Create() end
	SLASH_PLOOTS1 = "/pls"
	SLASH_PLOOTS2 = "/ploots"
	SlashCmdList["PLOOTS"] = function(text) PLS:Slash(text) end
end

local driver = CreateFrame("Frame")
local nextTick = 0

local nextInfo = 0

driver:SetScript("OnUpdate", function()
	DrainQueue()

	local tick = GetTime()
	RunTimers(tick)

	PLS:ProcessAutoAnnounce()

	if PLS.replyDue and tick >= PLS.replyDue then PLS:SendSyncReply() end

	if PLS.rosterSyncAt and tick >= PLS.rosterSyncAt then
		PLS.rosterSyncAt = nil
		PLS:RequestSync()
	end

	if PLS.HEARTBEAT and PLS:InGroup() and tick >= (PLS.nextBeat or 0) then
		PLS.nextBeat = tick + PLS.HEARTBEAT
		PLS:BroadcastAnnounceState()
		PLS:BroadcastDrawSupport()
	end

	if tick >= nextInfo then
		nextInfo = tick + 1
		PLS:FightCheck()
		PLS:UpdateItemInfo()
	end

	if tick >= nextTick then
		nextTick = tick + 0.35

		local srv = PLS.Now()
		for _, k in ipairs(PLS.order) do
			local rec = PLS.records[k]
			if rec and rec.lc and rec.lc.open and not rec.closed then
				rec.expires = srv + (rec.lcLeft or 0)
			end
			if rec and not rec.closed and srv >= rec.expires then
				rec.closed = true
				PLS:Dirty()
			end
		end

		if PLS.UI and PLS.UI.TickTimers then PLS.UI:TickTimers() end

		if PLS._histDirty then
			PLS._histDirty = false
			if PLS.UI and PLS.UI.HistoryShown and PLS.UI:HistoryShown() then PLS.UI:RefreshHistory() end
		end
	end

	if PLS._dirty then
		PLS._dirty = false
		PLS._histDirty = true
		if PLS.UI then PLS.UI:Refresh() end
	end
end)

function PLS:ItemArgs(arg)
	local ids = {}
	arg = arg or ""
	for id in arg:gmatch("item:(%d+)") do ids[#ids + 1] = tonumber(id) end
	if #ids == 0 then
		for tok in arg:gmatch("%S+") do
			if tonumber(tok) then ids[#ids + 1] = tonumber(tok) end
		end
	end
	if #ids == 0 and GetCursorInfo then
		local kind, id = GetCursorInfo()
		if kind == "item" and tonumber(id) then ids[1] = tonumber(id) end
	end
	if #ids == 0 and GameTooltip and GameTooltip:IsShown() then
		local _, link = GameTooltip:GetItem()
		local id = type(link) == "string" and link:match("item:(%d+)")
		if id then ids[1] = tonumber(id) end
	end
	return ids
end

function PLS:Slash(text)
	text = (text or ""):gsub("^%s+", ""):gsub("%s+$", "")
	local cmd = (text:match("^(%S*)") or ""):lower()
	local arg = text:match("^%S*%s*(.*)$") or ""

	if cmd == "" or cmd == "show" then
		if self.UI then self.UI:Toggle() end
	elseif cmd == "test" then
		if not self:TestAllowedFrom(nil) then
			self:Reveal()
			return
		end
		if arg:lower() == "clear" then
			self:ClearTests()
			self:Enqueue("X")
			self:Reveal()
			return
		end
		local ids = self:ItemArgs(arg)
		if #ids > 0 then
			for _, id in ipairs(ids) do self:Share(id, "Test", true) end
		else
			if self.UI and self.UI.OpenTestPicker then self.UI:OpenTestPicker() end
		end
	elseif cmd == "clear" then
		self.records = {}
		self.order = {}
		self:DropAnnounceQueue()
		self:Dirty()
		self:Reveal()
	elseif cmd == "share" then
		local ids = self:ItemArgs(arg)
		if #ids == 0 then self:Reveal() end
		for _, id in ipairs(ids) do self:Share(id, GetRealZoneText() or "", false) end
	elseif cmd == "quality" or cmd == "q" then
		if not (arg and arg ~= "" and self:SetMinQuality(tonumber(arg))) then self:Reveal() end
	elseif cmd == "announce" then
		local flag = (arg or ""):lower()
		local manual = (flag == "" or flag == "once")
		if not manual and not self:CanAnnounce() then
			self:Reveal()
			return
		end
		if flag == "on" or flag == "off" then
			self:SetAnnounce(flag == "on")
			self:Reveal()
			return
		end
		if flag ~= "" and flag ~= "once" then
			self:Reveal()
			return
		end
		if self:ChatChannel() then
			for _, k in ipairs(self.order) do
				local rec = self.records[k]
				if rec then self:AnnounceRecord(rec) end
			end
		end
		self:Reveal()
	elseif cmd == "log" or cmd == "history" then
		local which = (arg or ""):lower()
		if which == "all" or which == "boss" then
			self:DB().logMode = which
			self:Reveal()
			if self.UI and self.UI.hframe then self.UI:RefreshHistory() end
		elseif self.UI and self.UI.ToggleHistory then
			self.UI:ToggleHistory()
		end
	elseif cmd == "reset" then
		self:HistoryReset()
		self:Reveal()
	elseif cmd == "status" then
		if self.UI then
			if self.UI.ShowStatus then self.UI:ShowStatus() else self.UI:Show() end
		end
	elseif cmd == "minimap" then
		self:DB().minimapHide = not self:DB().minimapHide
		if self.UI and self.UI.RefreshMinimapButton then self.UI:RefreshMinimapButton() end
	elseif cmd == "sync" then
		self:RequestSync()
		self:Reveal()
	else
		self:Help()
	end
end

PLS.HELP = {
	"/pls - window",
	"/pls test <item> ... - test cards",
	"/pls test clear",
	"/pls clear - empty board",
	"/pls share <item> ... - real card",
	"/pls announce on|off",
	"/pls quality 0-5",
	"/pls log - loot log",
	"/pls log boss|all",
	"/pls reset - empty log",
	"/pls status",
	"/pls sync",
	"/pls minimap - show / hide the button",
}

function PLS:Help()
	local out = DEFAULT_CHAT_FRAME
	if not out then return end
	out:AddMessage("|cffffd100PlootS " .. tostring(self.VERSION) .. "|r")
	for _, line in ipairs(self.HELP) do out:AddMessage(line) end
end

PLS.HISTORY_MAX = 400
PLS.HISTORY_ACCOUNT_MAX = 1600

local WHITE = "Interface\\Buttons\\WHITE8X8"

function PLS:History()
	local db = self:DB()
	if type(db.history) ~= "table" then db.history = {} end
	local h = db.history
	if not self.neverSwept then
		self.neverSwept = true
		local n = 0
		for j = 1, #h do
			local e = h[j]
			if not (type(e) == "table" and e.i and self:NeverShown(e.i)) then n = n + 1; h[n] = e end
		end
		for j = #h, n + 1, -1 do h[j] = nil end
	end
	return h
end

function PLS:CharKey()
	local realm = GetRealmName and GetRealmName() or ""
	return (UnitName("player") or "?") .. "-" .. tostring(realm or "")
end

function PLS:HistoryView()
	local h = self:History()
	if self:DB().logAccount then return h end
	local me, out = self:CharKey(), {}
	for _, e in ipairs(h) do
		if e.ch == nil or e.ch == me then out[#out + 1] = e end
	end
	return out
end

function PLS:HistoryForget(rec)
	local gone = rec and rec.hist
	if not gone or rec.histTied then return end
	local h = self:History()
	for i = #h, 1, -1 do
		if h[i] == gone then
			table.remove(h, i)
			break
		end
	end
	rec.hist = nil
	self:Dirty()
end

function PLS:HistoryAdd(rec)
	if not rec or rec.test then return end

	if self.rebuilding then
		local h = self:History()
		local oldest = self:Now() - (self.TTL or 2400)
		local first = ", " .. tostring(rec.owner) .. ", "
		for i = #h, 1, -1 do
			local e = h[i]
			if e.t and e.t < oldest then break end
			if e.i == rec.itemID and (", " .. tostring(e.o) .. ", "):find(first, 1, true) then
				rec.hist = e
				rec.histTied = true
				return
			end
		end
	end

	local kill = self:KillWindow()
	if self.sharing then
		if not self:DB().logShares then return end
	elseif (self:DB().logMode or "boss") == "boss" and not kill then
		return
	end
	local h = self:History()
	local owners = table.concat(rec.ownerList or { rec.owner or "?" }, ", ")
	local top = self:TopVote(rec)
	local xn = self:XtraCount(rec)
	local entry = {
		t = self:Now(),
		z = GetRealZoneText and (GetRealZoneText() or "") or "",
		b = self.bossGuess or "",
		g = self.batchStart,
		ch = self:CharKey(),
		i = rec.itemID,
		n = rec.name,
		q = rec.quality,
		ic = rec.icon,
		o = owners,
		w = top and top.name or "",
		c = top and top.choice or nil,
		x = xn > 0 and xn or nil,
	}
	rec.hist = entry
	table.insert(h, entry)
	self:HistoryTrim()
	self:Dirty()
end

function PLS:HistoryTrim()
	local h, me, n = self:History(), self:CharKey(), 0
	for _, e in ipairs(h) do
		if e.ch == nil or e.ch == me then n = n + 1 end
	end
	local i = 1
	while n > PLS.HISTORY_MAX and i <= #h do
		local e = h[i]
		if e.ch == nil or e.ch == me then
			table.remove(h, i)
			n = n - 1
		else
			i = i + 1
		end
	end
	local total = #h
	local over = total - (PLS.HISTORY_ACCOUNT_MAX or 1600)
	if over > 0 then
		for j = 1, total - over do h[j] = h[j + over] end
		for j = total - over + 1, total do h[j] = nil end
	end
end

function PLS:HistoryReset()
	local db = self:DB()
	local before = #self:History()
	local gone, kept = {}, {}
	for _, e in ipairs(self:HistoryView()) do gone[e] = true end
	for _, e in ipairs(self:History()) do
		if not gone[e] then kept[#kept + 1] = e end
	end
	db.history = kept
	self:Dirty()
	return before - #kept
end

function PLS:HistoryCount()
	return #self:History()
end

local LINK_QUALITY = { ["9d9d9d"] = 0, ["ffffff"] = 1, ["1eff00"] = 2, ["0070dd"] = 3, ["a335ee"] = 4, ["ff8000"] = 5 }
PLS.LINK_QUALITY = LINK_QUALITY

function PLS:RolledEntry(itemID, winner, link)
	itemID = tonumber(itemID)
	if self:NeverShown(itemID) and not self.LOG_ONLY[itemID] then return nil end
	local name, _, quality, icon = self:ItemInfo(itemID)
	if not GetItemInfo(itemID) then
		quality = nil
		if link then name = link:match("%[([^%]]*)%]") or name end
	end
	if quality and quality < self:MinQuality() then return nil end
	if not quality and link then
		quality = LINK_QUALITY[(link:match("|c%x%x(%x%x%x%x%x%x)") or ""):lower()]
	end
	return {
		t = self:Now(),
		z = GetRealZoneText and (GetRealZoneText() or "") or "",
		ch = self:CharKey(),
		i = itemID,
		n = name,
		q = quality,
		ic = icon,
		o = winner or "",
		w = "",
	}
end

function PLS:HistoryTrash(itemID, winner, link)
	local e = self:RolledEntry(itemID, winner, link)
	if not e then return end
	e.tr = true
	table.insert(self:History(), e)
	self:HistoryTrim()
	self:Dirty()
end

function PLS:HistoryRolledBoss(itemID, winner, link, note)
	local e = self:RolledEntry(itemID, winner, link)
	if not e then return end
	local g = self.batchStart
	if not (g and g >= note.killAt - 15 and g <= note.killAt + 120) then g = note.killAt end
	e.g, e.b, e.rl = g, note.b or "", true
	table.insert(self:History(), e)
	self:HistoryTrim()
	self:Dirty()
end

local function TrashLines(items)
	local lines, at = {}, {}
	for _, e in ipairs(items) do
		local k = e.i or e.n
		local l = at[k]
		if not l then
			l = { e = e, count = 0, who = {}, seen = {} }
			at[k] = l
			lines[#lines + 1] = l
		end
		l.count = l.count + 1
		if e.o and e.o ~= "" and not l.seen[e.o] then
			l.seen[e.o] = true
			l.who[#l.who + 1] = e.o
		end
	end
	return lines
end

function PLS:HistoryGroups(showTrash)
	if showTrash == nil then showTrash = (self:DB().logMode == "all") end
	local gap = self.BATCH_GAP or 10
	local groups, byG, cur = {}, {}, nil
	for _, e in ipairs(self:HistoryView()) do
		local gr
		if e.tr then
			if cur and cur.trash then gr = cur end
		elseif e.g and byG[e.g] then
			gr = byG[e.g]
		elseif cur and not cur.trash and not e.g and not cur.g and ((e.t or 0) - cur.last) <= gap then
			gr = cur
		end
		if not gr then
			gr = { g = e.g, t = e.t or 0, last = e.t or 0, items = {}, boss = nil, trash = e.tr and true or nil }
			groups[#groups + 1] = gr
			if e.g then byG[e.g] = gr end
		end
		gr.items[#gr.items + 1] = e
		gr.last = e.t or gr.last
		if not gr.boss and e.b and e.b ~= "" then gr.boss = e.b end
		cur = gr
	end

	local units, unit = {}, nil
	for _, gr in ipairs(groups) do
		if gr.trash then
			if not unit then
				unit = {}
				units[#units + 1] = unit
			end
			if unit.trash then
				for _, e in ipairs(gr.items) do unit.trash.items[#unit.trash.items + 1] = e end
			else
				unit.trash = gr
			end
		else
			gr.title = gr.boss or date("%H:%M", gr.t)
			unit = { main = gr }
			units[#units + 1] = unit
		end
	end

	local out = {}
	for i = #units, 1, -1 do
		local u = units[i]
		if u.main then out[#out + 1] = u.main end
		if u.trash and showTrash then
			u.trash.title = "Trash"
			u.trash.lines = TrashLines(u.trash.items)
			out[#out + 1] = u.trash
		end
	end
	return out
end

function PLS:HistoryShownCount(showTrash)
	local n = 0
	for _, gr in ipairs(self:HistoryGroups(showTrash)) do
		n = n + (gr.trash and #gr.lines or #gr.items)
	end
	return n
end

function PLS:HistoryLabel(e)
	if not e or e.tr or e.rl then return nil end
	if e.lc then return "LC" end
	if not e.w or e.w == "" then return "Pass" end
	local c = e.c and self.BY_ID[e.c]
	return c and c.label or nil
end

function PLS:HistoryCountText(showTrash)
	if showTrash == nil then showTrash = (self:DB().logMode == "all") end
	local n, trash, leggy = 0, 0, 0
	local by = { BIS = 0, Upgrade = 0, OS = 0, Pass = 0 }
	for _, gr in ipairs(self:HistoryGroups(showTrash)) do
		if gr.trash then
			n = n + #gr.lines
			trash = trash + #gr.lines
			for _, l in ipairs(gr.lines) do
				if l.e.q == 5 then leggy = leggy + l.count end
			end
		else
			for _, e in ipairs(gr.items) do
				n = n + 1
				local l = self:HistoryLabel(e)
				if l and by[l] then by[l] = by[l] + 1 end
				if e.q == 5 then leggy = leggy + 1 end
			end
		end
	end
	local s = n .. " (" .. by.BIS .. " BIS, " .. by.Upgrade
		.. " Upgrade, " .. by.OS .. " OS, " .. by.Pass .. " Pass, " .. leggy .. " Leggy"
	if showTrash then s = s .. ", " .. trash .. " Trash" end
	return s .. ")"
end

function PLS:HistoryRemoveGroup(group)
	if not group or not group.items then return end
	local gone = {}
	for _, e in ipairs(group.items) do gone[e] = true end
	local db = self:DB()
	local kept = {}
	for _, e in ipairs(self:History()) do
		if not gone[e] then kept[#kept + 1] = e end
	end
	db.history = kept
	self:Dirty()
end

function PLS:HistoryRemoveDay(day)
	if not day then return 0 end
	local gone, n, last = {}, 0, nil
	for _, gr in ipairs(self:HistoryGroups(true)) do
		local d = gr.trash and last or date("%d.%m.%Y", gr.t or 0)
		last = d
		if d == day then
			for _, e in ipairs(gr.items) do
				gone[e] = true
				n = n + 1
			end
		end
	end
	if n == 0 then return 0 end
	local kept = {}
	for _, e in ipairs(self:History()) do
		if not gone[e] then kept[#kept + 1] = e end
	end
	self:DB().history = kept
	self:Dirty()
	return n
end

function PLS:HistoryList()
	local h = self:History()
	local out = {}
	for i = #h, 1, -1 do out[#out + 1] = h[i] end
	return out
end

local function BossGrade(unit)
	local lvl = UnitLevel and UnitLevel(unit) or 0
	if lvl == -1 then return true end
	local cls = UnitClassification and UnitClassification(unit)
	return cls == "worldboss"
end

function PLS:TrackBossGuess()
	if not UnitExists or not UnitExists("target") then return end
	if UnitIsPlayer and UnitIsPlayer("target") then return end
	if UnitIsDead and UnitIsDead("target") then
		self:GuessBoss(UnitName and UnitName("target"), UnitGUID and UnitGUID("target"), 0)
		if BossGrade("target") then self.bossGradeAt = self:Now() end
	end
end

local partyTargets = { "target", "focus", "party1target", "party2target", "party3target", "party4target" }
local raidTargets = { "target", "focus" }
for i = 1, 40 do raidTargets[#raidTargets + 1] = "raid" .. i .. "target" end

function PLS:OnUnitDied(guid, name)
	if not guid or not UnitGUID or not IsInInstance then return end
	local ok, inside = pcall(IsInInstance)
	if not (ok and inside) then return end
	if self.ENCOUNTERS and self.ENCOUNTERS[NpcID(guid) or 0] then
		self:MarkKill(name, guid)
		return
	end
	local raid = GetNumRaidMembers() or 0
	local units = (raid > 0) and raidTargets or partyTargets
	local n = 2 + ((raid > 0) and raid or (GetNumPartyMembers() or 0))
	for i = 1, math.min(n, #units) do
		local u = units[i]
		if UnitGUID(u) == guid then
			if BossGrade(u) then self:MarkKill(name, guid) end
			return
		end
	end
end

local function ListedBoss(list, g)
	if type(g) ~= "string" or g:sub(3, 4) ~= "F1" then return nil end
	return list[NpcID(g) or 0]
end

function PLS:OnCombatLog(_, event, srcGUID, _, _, destGUID, destName)
	if self.inFight and self.ENCOUNTERS then
		local enc = ListedBoss(self.ENCOUNTERS, destGUID) or ListedBoss(self.ENCOUNTERS, srcGUID)
		if enc then self.fightSeen = enc end
	end
	if event ~= "UNIT_DIED" and event ~= "UNIT_DESTROYED" then return end
	if destName and destName ~= "" then self.lastDead = destName end
	self:OnUnitDied(destGUID, destName)
end
