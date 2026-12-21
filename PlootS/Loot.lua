-- PlootS: Personal Loot detection from the server's loot line, matched against the client's LOOT_ITEM formats.
local ADDON = ...
local PLS = _G.PlootS

PLS.lastDead = nil

local DEFAULT_FORMATS = {
	other      = "%s receives loot: %s.",
	self       = "You receive loot: %s.",
	otherMulti = "%s receives loot: %sx%d.",
	selfMulti  = "You receive loot: %sx%d.",
}
local GLOBAL_NAMES = {
	other      = "LOOT_ITEM",
	self       = "LOOT_ITEM_SELF",
	otherMulti = "LOOT_ITEM_MULTIPLE",
	selfMulti  = "LOOT_ITEM_SELF_MULTIPLE",
}

local ROLL_FORMATS = {
	LOOT_ROLL_NEED            = "%s has selected Need for: %s",
	LOOT_ROLL_GREED           = "%s has selected Greed for: %s",
	LOOT_ROLL_DISENCHANT      = "%s has selected Disenchant for: %s",
	LOOT_ROLL_PASSED          = "%s passed on: %s",
	LOOT_ROLL_PASSED_AUTO     = "%s automatically passed on: %s because he cannot loot that item.",
	LOOT_ROLL_PASSED_AUTO_FEMALE = "%s automatically passed on: %s because she cannot loot that item.",
	LOOT_ROLL_ALL_PASSED      = "Everyone passed on: %s",
	LOOT_ROLL_WON             = "%s won: %s",
	LOOT_ROLL_YOU_WON         = "You won: %s",
	LOOT_ROLL_NEED_SELF       = "You have selected Need for: %s",
	LOOT_ROLL_GREED_SELF      = "You have selected Greed for: %s",
	LOOT_ROLL_DISENCHANT_SELF = "You have selected Disenchant for: %s",
	LOOT_ROLL_PASSED_SELF     = "You passed on: %s",
	LOOT_ROLL_PASSED_SELF_AUTO = "You automatically passed on: %s because you cannot loot that item.",
	LOOT_ROLL_ROLLED_NEED     = "Need Roll - %d for %s by %s",
	LOOT_ROLL_ROLLED_GREED    = "Greed Roll - %d for %s by %s",
	LOOT_ROLL_ROLLED_DE       = "Disenchant Roll - %d for %s by %s",
}
PLS.ROLL_MEMORY = 300

local function FormatToPattern(fmt)
	if type(fmt) ~= "string" or fmt == "" then return nil end
	local p = fmt
	p = p:gsub("%%%d+%$s", "\001S"):gsub("%%%d+%$d", "\001D")
	p = p:gsub("%%s", "\001S"):gsub("%%d", "\001D")
	p = p:gsub("([%(%)%.%[%]%*%+%-%?%^%$%%])", "%%%1")
	p = p:gsub("\001S", "(.+)"):gsub("\001D", "(%%d+)")
	return "^" .. p .. "$"
end
PLS.FormatToPattern = FormatToPattern

local patterns
local function Patterns()
	if patterns then return patterns end
	patterns = {}
	for key, global in pairs(GLOBAL_NAMES) do
		local fmt = _G[global]
		patterns[key] = FormatToPattern(type(fmt) == "string" and fmt or DEFAULT_FORMATS[key])
	end
	patterns.roll = {}
	for global, default in pairs(ROLL_FORMATS) do
		local fmt = _G[global]
		local p = FormatToPattern(type(fmt) == "string" and fmt or default)
		if p then patterns.roll[#patterns.roll + 1] = p end
	end
	local function Roll(global)
		local fmt = _G[global]
		return FormatToPattern(type(fmt) == "string" and fmt or ROLL_FORMATS[global])
	end
	patterns.youWon = Roll("LOOT_ROLL_YOU_WON")
	patterns.won = Roll("LOOT_ROLL_WON")
	patterns.allPassed = Roll("LOOT_ROLL_ALL_PASSED")
	return patterns
end

PLS.rolled = {}

function PLS:MarkRolled(itemID)
	itemID = tonumber(itemID)
	if not itemID then return end
	local now, keepFor = GetTime(), self.ROLL_MEMORY or 300
	for id, t in pairs(self.rolled) do
		if now - t >= keepFor then self.rolled[id] = nil end
	end
	self.rolled[itemID] = now
	self:NoteRollStart(itemID)
end

PLS.rollBoss = {}
function PLS:NoteRollStart(itemID)
	local now, keepFor = GetTime(), self.ROLL_MEMORY or 300
	for id, n in pairs(self.rollBoss) do
		if now - n.at >= keepFor then self.rollBoss[id] = nil end
	end
	if self.rollBoss[itemID] then return end
	local kill = self.KillWindow and self:KillWindow()
	self.rollBoss[itemID] = { at = now, killAt = kill and self.lastKill or nil, b = kill and (self.bossGuess or "") or nil }
end

function PLS:WasRolled(itemID)
	local t = self.rolled[tonumber(itemID) or 0]
	return t ~= nil and (GetTime() - t) < (self.ROLL_MEMORY or 300)
end

function PLS:CheckRollLine(msg)
	for _, p in ipairs(Patterns().roll) do
		if msg:match(p) then
			local id = msg:match("|Hitem:(%d+)")
			self:MarkRolled(id)
			self:CheckRollEnd(msg, id)
			return true
		end
	end
	return false
end

function PLS:CheckRollEnd(msg, id)
	if not id or not self.HistoryTrash then return end
	local P = Patterns()
	local winner
	if P.youWon and msg:match(P.youWon) then
		winner = UnitName("player")
	elseif P.allPassed and msg:match(P.allPassed) then
		winner = ""
	elseif P.won and msg:match(P.won) then
		winner = msg:match(P.won)
	else
		return
	end
	local link = msg:match("(|c%x+|Hitem:%d+[^|]*|h%[[^%]]*%]|h|r)")
	local note = self.rollBoss[tonumber(id)]
	if note and note.killAt and self.HistoryRolledBoss then
		self:HistoryRolledBoss(tonumber(id), winner, link, note)
	else
		self:HistoryTrash(tonumber(id), winner, link)
	end
end

function PLS:InitLoot()
	local f = CreateFrame("Frame")
	f:RegisterEvent("ZONE_CHANGED_NEW_AREA")
	f:RegisterEvent("CHAT_MSG_LOOT")
	f:RegisterEvent("CHAT_MSG_SYSTEM")
	f:SetScript("OnEvent", function(_, event, ...)
		if event == "ZONE_CHANGED_NEW_AREA" then
			PLS.lastDead = nil
		elseif event == "CHAT_MSG_LOOT" then
			PLS:OnLootMessage((...))
		elseif event == "CHAT_MSG_SYSTEM" then
			PLS:OnLootMessage((...))
		end
	end)
end

local function RosterName(token)
	if not token then return nil end
	if token == UnitName("player") then return token end

	local raids = GetNumRaidMembers() or 0
	if raids > 0 then
		for i = 1, raids do
			local name = UnitName("raid" .. i)
			if name and name == token then return name end
		end
	else
		for i = 1, (GetNumPartyMembers() or 0) do
			local name = UnitName("party" .. i)
			if name and name == token then return name end
		end
	end
	return nil
end

function PLS:RosterName(token) return RosterName(token) end

function PLS:ParseLootLine(msg)
	if type(msg) ~= "string" or msg == "" then return nil end
	local P = Patterns()

	local _, _, n = msg:match(P.otherMulti or "^$")
	if not n then _, n = msg:match(P.selfMulti or "^$") end
	if n and tonumber(n) and tonumber(n) > 1 then return nil end

	local owner, item
	item = msg:match(P.self or "^$")
	if item then
		owner = UnitName("player")
	else
		local who, it = msg:match(P.other or "^$")
		if who then
			owner = RosterName(who)
			item = it
		end
	end
	if not owner or owner == "" or not item then return nil end

	local id = item:match("|Hitem:(%d+)")
	if not id then
		local plain = item:match("%[([^%]]+)%]")
		if plain then
			local _, link = GetItemInfo(plain)
			if link then id = link:match("item:(%d+)") end
		end
	end
	id = tonumber(id)
	if not id then return nil end
	return owner, id
end

function PLS:OnLootMessage(msg)
	if type(msg) ~= "string" or msg == "" then return end
	if self:CheckRollLine(msg) then return end
	local owner, id = self:ParseLootLine(msg)
	if not owner then return end
	if self.LootBurstKill then self:LootBurstKill(id, owner, msg) end
	local xtra = self.LootLineTiming and self:LootLineTiming()
	if self.TakeBonusPending and self:TakeBonusPending(id, owner) then xtra = true end
	if self:WasRolled(id) then return end

	local _, _, quality, _, _, class = GetItemInfo(id)
	if quality and quality < self:MinQuality() then return end
	if class == "Quest" or class == "Recipe" then return end

	local seen = self:HasRecent(id, owner, 20)
	if seen then
		if type(seen) == "table" then
			seen.ageUnknown = nil
			if xtra then self:MarkXtra(seen, owner) end
		end
		return
	end

	if self.FightLootKill then self:FightLootKill() end
	local boss = self.bossGuess or self.lastDead or GetRealZoneText() or ""
	local rec = self:CreateRecord(id, owner, boss, self:NewKey(id), false)
	if not rec then return end
	if xtra then self:MarkXtra(rec, owner) end

	if rec.infoPending and not rec.link then
		local link = msg:match("(|c%x+|Hitem:%d+[^|]*|h%[[^%]]*%]|h|r)")
		if link then
			rec.link = link
			rec.name = link:match("%[([^%]]*)%]") or rec.name
		end
	end

	if owner == self:PlayerName() then
		self:BroadcastRecord(rec, { owner })
	end
	self:AutoShow(rec)
end

local cleu = CreateFrame("Frame")
cleu:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
cleu:SetScript("OnEvent", function(_, _, ...)
	PLS:OnCombatLog(...)
end)
