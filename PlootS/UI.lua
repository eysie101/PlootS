-- PlootS: the loot board and the loot log window.
local ADDON = ...
local PLS = _G.PlootS

local UI = {}
PLS.UI = UI

local W       = 402
local PAD     = 12
local HEADER  = 30
local VOTE_H  = 15
local ROWTOP  = 46
local MAXV    = 10
local MAXH    = 470
local BODY_MIN, BODY_MAX = 150, 1000

local WHITE = "Interface\\Buttons\\WHITE8X8"

local LC_W, LC_H = 70, 16
local LC_X = PAD + 66 + 8
local LIST_ROWS, LIST_H = 12, 14

local NEXT_VIEW = { rolls = "winner", winner = "trades", trades = "rolls" }
local VIEW_TIP  = { rolls = "Show rolls", winner = "Only show winner", trades = "Only show trades" }

local function Solid(parent, layer)
	local t = parent:CreateTexture(nil, layer or "ARTWORK")
	t:SetTexture(WHITE)
	return t
end

local function SetC(tex, c, a)
	tex:SetVertexColor(c[1], c[2], c[3], a or c[4] or 1)
end

local GRIP = 14
local function MakeGrip(f, onDown, onUp)
	local grip = CreateFrame("Button", nil, f)
	grip:SetSize(GRIP, GRIP)
	grip:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 1)
	grip:SetFrameLevel(f:GetFrameLevel() + 5)
	grip.dots = {}
	for _, stroke in ipairs({ { 3, 5 }, { 7, 3 } }) do
		for k = 0, stroke[2] - 1 do
			local d = Solid(grip, "OVERLAY")
			d:SetSize(2, 2)
			d:SetPoint("BOTTOMLEFT", stroke[1] + 2 * k, 1 + 2 * k)
			d:SetVertexColor(PLS.P.muted[1], PLS.P.muted[2], PLS.P.muted[3], 0.9)
			grip.dots[#grip.dots + 1] = d
		end
	end
	local function GripColour(r, g, b)
		for _, d in ipairs(grip.dots) do d:SetVertexColor(r, g, b, 0.9) end
	end
	grip:SetScript("OnEnter", function() GripColour(PLS.P.gold[1], PLS.P.gold[2], PLS.P.gold[3]) end)
	grip:SetScript("OnLeave", function() GripColour(PLS.P.muted[1], PLS.P.muted[2], PLS.P.muted[3]) end)
	grip:SetScript("OnMouseDown", function()
		if onDown then onDown() end
		f:StartSizing("BOTTOM")
	end)
	grip:SetScript("OnMouseUp", function()
		f:StopMovingOrSizing()
		if onUp then onUp() end
	end)
	return grip
end

local function QColor(q)
	local r, g, b = GetItemQualityColor(q or 1)
	if not r then return 1, 1, 1 end
	return r, g, b
end

function UI:MakeButton(parent)
	local b = CreateFrame("Button", nil, parent)
	b:SetHeight(21)
	b.bg = Solid(b, "BACKGROUND")
	b.bg:SetAllPoints(b)
	b.top = Solid(b, "ARTWORK")
	b.top:SetHeight(1)
	b.top:SetPoint("TOPLEFT", 0, 0)
	b.top:SetPoint("TOPRIGHT", 0, 0)
	b.label = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	b.label:SetPoint("CENTER", 0, 0)

	b:SetScript("OnEnter", function(self)
		if self.active or self.dim then return end
		SetC(self.bg, PLS.P.btnHov)
	end)
	b:SetScript("OnLeave", function(self)
		if self.active then
			local c = self.choice
			self.bg:SetVertexColor(c.r, c.g, c.b, 0.22)
		elseif self.dim then
			self.bg:SetVertexColor(0.055, 0.060, 0.072, 1)
		else
			SetC(self.bg, PLS.P.btn)
		end
	end)
	b:SetScript("OnClick", function(self)
		if self.rec then PLS:Vote(self.rec, self.key) end
	end)
	return b
end

local function XtraTag(parent)
	local xt = CreateFrame("Frame", nil, parent)
	xt:SetHeight(13)
	xt.bg = Solid(xt, "BACKGROUND")
	xt.bg:SetAllPoints(xt)
	SetC(xt.bg, PLS.P.btn)
	xt.top = Solid(xt, "ARTWORK")
	xt.top:SetHeight(1)
	xt.top:SetPoint("TOPLEFT", 0, 0)
	xt.top:SetPoint("TOPRIGHT", 0, 0)
	xt.top:SetVertexColor(PLS.P.gold[1], PLS.P.gold[2], PLS.P.gold[3], 0.55)
	xt.label = xt:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	xt.label:SetPoint("CENTER", 0, 0)
	xt.label:SetTextColor(PLS.P.gold[1], PLS.P.gold[2], PLS.P.gold[3])
	xt:Hide()
	return xt
end

function UI:MakeRow()
	local row = CreateFrame("Frame", nil, self.content)
	row:SetWidth(W - 2)

	row.accent = Solid(row, "ARTWORK")
	row.accent:SetHeight(2)
	row.accent:SetPoint("TOPLEFT", 0, 0)
	row.accent:SetPoint("TOPRIGHT", 0, 0)

	row.icon = CreateFrame("Frame", nil, row)
	row.icon:SetSize(30, 30)
	row.icon:SetPoint("TOPLEFT", PAD, -10)
	row.icon:EnableMouse(true)
	row.icon.bg = Solid(row.icon, "BACKGROUND")
	row.icon.bg:SetAllPoints(row.icon)
	row.icon.tex = row.icon:CreateTexture(nil, "ARTWORK")
	row.icon.tex:SetPoint("TOPLEFT", 1, -1)
	row.icon.tex:SetPoint("BOTTOMRIGHT", -1, 1)
	row.icon.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	row.icon:SetScript("OnEnter", function(self)
		if not self.link then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetHyperlink(self.link)
		GameTooltip:Show()
	end)
	row.icon:SetScript("OnLeave", function() GameTooltip:Hide() end)

	row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	row.name:SetPoint("TOPLEFT", PAD + 40, -9)
	row.name:SetWidth(W - 2 - PAD * 2 - 40 - 66)
	row.name:SetJustifyH("LEFT")
	row.name:SetWordWrap(false)

	row.xtraTag = XtraTag(row)

	row.byLabel = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	row.byLabel:SetPoint("TOPLEFT", PAD + 40, -24)
	row.byLabel:SetText("looted by")
	row.byLabel:SetTextColor(PLS.P.muted[1], PLS.P.muted[2], PLS.P.muted[3])

	row.byName = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	row.byName:SetJustifyH("LEFT")
	row.byName:SetJustifyV("TOP")
	row.byName:SetWordWrap(true)

	row.badge = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	row.badge:SetPoint("TOPRIGHT", -PAD, -9)
	row.badge:SetJustifyH("RIGHT")
	row.badge:SetText("YOUR LOOT")
	row.badge:SetTextColor(PLS.P.gold[1], PLS.P.gold[2], PLS.P.gold[3])

	local function Box(w, h)
		local bx = CreateFrame("Button", nil, row)
		bx:SetSize(w, h)
		bx.bg = Solid(bx, "BACKGROUND")
		bx.bg:SetAllPoints(bx)
		SetC(bx.bg, PLS.P.btn)
		bx.top = Solid(bx, "ARTWORK")
		bx.top:SetHeight(1)
		bx.top:SetPoint("TOPLEFT", 0, 0)
		bx.top:SetPoint("TOPRIGHT", 0, 0)
		bx.top:SetVertexColor(1, 1, 1, 0.07)
		bx:SetScript("OnEnter", function(self)
			SetC(self.bg, PLS.P.btnHov)
			if self.tip then
				GameTooltip:SetOwner(self, "ANCHOR_TOPRIGHT")
				GameTooltip:SetText(self.tip)
				GameTooltip:Show()
			end
		end)
		bx:SetScript("OnLeave", function(self)
			SetC(self.bg, PLS.P.btn)
			GameTooltip:Hide()
		end)
		bx:Hide()
		return bx
	end
	row.lcBtn = Box(LC_W, LC_H)
	row.lcBtn:SetPoint("TOPRIGHT", -LC_X, -7)
	row.lcBtn.tip = "Loot Council"
	row.lcBtn.label = row.lcBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	row.lcBtn.label:SetPoint("CENTER", 0, 0)
	row.lcBtn.label:SetText("LC")
	row.lcBtn.label:SetTextColor(PLS.P.gold[1], PLS.P.gold[2], PLS.P.gold[3])
	row.lcBtn:SetScript("OnClick", function(self)
		UI:HideLcList()
		if self.rec then PLS:LcPress(self.rec) end
		UI:Refresh()
	end)

	row.lcDrop = Box(LC_W, LC_H)
	row.lcDrop:SetPoint("TOPRIGHT", -LC_X, -(7 + LC_H + 2))
	row.lcDrop.text = row.lcDrop:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	row.lcDrop.text:SetPoint("LEFT", 4, 0)
	row.lcDrop.text:SetPoint("RIGHT", -4, 0)
	row.lcDrop.text:SetJustifyH("LEFT")
	row.lcDrop.text:SetWordWrap(false)
	row.lcDrop:SetScript("OnClick", function(self)
		if self.rec then UI:ToggleLcList(self, self.rec) end
	end)

	row.lcOk = Box(LC_H, LC_H)
	row.lcOk:SetPoint("LEFT", row.lcDrop, "RIGHT", 4, 0)
	row.lcOk.check = row.lcOk:CreateTexture(nil, "OVERLAY")
	row.lcOk.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
	row.lcOk.check:SetPoint("TOPLEFT", -2, 2)
	row.lcOk.check:SetPoint("BOTTOMRIGHT", 2, -2)
	row.lcOk.check:SetVertexColor(0.45, 0.82, 0.55, 1)
	row.lcOk:SetScript("OnClick", function(self)
		local rec = self.rec
		UI:HideLcList()
		if rec and rec.lcPick then PLS:LcConfirm(rec, rec.lcPick) end
		UI:Refresh()
	end)

	row.votes = {}
	for i = 1, MAXV do
		local v = CreateFrame("Frame", nil, row)
		v:SetHeight(VOTE_H)
		v.dot = Solid(v, "ARTWORK")
		v.dot:SetSize(5, 5)
		v.dot:SetPoint("LEFT", 1, 0)
		v.name = v:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		v.name:SetPoint("LEFT", 12, 0)
		v.name:SetJustifyH("LEFT")
		v.name:SetWordWrap(false)
		v.roll = v:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		v.roll:SetWidth(36)
		v.roll:SetJustifyH("RIGHT")
		v.roll:SetTextColor(PLS.P.text[1], PLS.P.text[2], PLS.P.text[3])
		v.tag = v:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		v.tag:SetWidth(66)
		v.tag:SetJustifyH("RIGHT")
		row.votes[i] = v
	end

	row.more = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	row.more:SetJustifyH("LEFT")
	row.more:SetTextColor(PLS.P.dim[1], PLS.P.dim[2], PLS.P.dim[3])

	row.empty = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	row.empty:SetJustifyH("LEFT")
	row.empty:SetTextColor(PLS.P.dim[1], PLS.P.dim[2], PLS.P.dim[3])
	row.empty:SetText("waiting for the group")

	row.line = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	row.line:SetJustifyH("LEFT")
	row.line:SetWordWrap(false)
	row.line:Hide()

	row.strip = CreateFrame("Frame", nil, row)
	row.strip.bg = Solid(row.strip, "BACKGROUND")
	row.strip.bg:SetAllPoints(row.strip)
	SetC(row.strip.bg, PLS.P.sunk)
	row.strip.left = Solid(row.strip, "ARTWORK")
	row.strip.left:SetWidth(2)
	row.strip.left:SetPoint("TOPLEFT", 0, 0)
	row.strip.left:SetPoint("BOTTOMLEFT", 0, 0)
	row.strip.text = row.strip:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	row.strip.text:SetPoint("LEFT", 10, 0)
	row.strip.text:SetPoint("RIGHT", -8, 0)
	row.strip.text:SetJustifyH("LEFT")
	row.strip.text:SetWordWrap(false)

	row.buttons = {}
	for i = 1, 4 do
		local b = self:MakeButton(row)
		b.key = PLS.CHOICES[i].key
		b.choice = PLS.CHOICES[i]
		row.buttons[i] = b
	end

	row.timer = Solid(row, "ARTWORK")
	row.timer:SetHeight(2)
	row.timer:SetPoint("BOTTOMLEFT", 0, 0)

	row.timerText = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	row.timerText:SetJustifyH("RIGHT")
	row.timerText:SetTextColor(PLS.P.dim[1], PLS.P.dim[2], PLS.P.dim[3])

	return row
end

local NAME_LINE = 13
local NAME_LINES = 3

local function TextWidth(fs, text)
	local w = fs and fs.GetStringWidth and fs:GetStringWidth()
	if type(w) ~= "number" or w <= 0 then w = #(text or "") * 5.5 end
	return w
end
UI.TextWidth = TextWidth

local function XtraWidth(xt, text)
	if text == "xtra" then return 32 end
	return math.max(32, math.ceil(TextWidth(xt.label, text)) + 10)
end

local function NameListText(names, width)
	local per = math.max(1, width / 5.5)
	local budget = per * NAME_LINES - 8
	local out = ""
	for i, n in ipairs(names) do
		local nxt = (out == "") and n or (out .. ", " .. n)
		if #nxt > budget and out ~= "" then
			return out .. " +" .. (#names - i + 1), i - 1
		end
		out = nxt
	end
	return out, #names
end

local function OneLineCount(names, width)
	local budget = math.max(1, width / 5.5) - 5
	local len, shown = 0, 0
	for i, n in ipairs(names) do
		local nxt = len + #n + (i > 1 and 2 or 0)
		if nxt > budget and shown > 0 then break end
		len, shown = nxt, i
	end
	return shown
end

local function ColoredNames(names, shown)
	local parts = {}
	for i = 1, shown do
		local r, g, b = PLS:ClassColor(names[i])
		parts[#parts + 1] = string.format("|cff%02x%02x%02x%s|r",
			math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5), names[i])
	end
	local s = table.concat(parts, ", ")
	if shown < #names then s = s .. " +" .. (#names - shown) end
	return s
end

function UI:UpdateRow(row, rec)
	local showOnly = (PLS:EffectiveMode() == "show")
	local view = PLS:DB().view
	local winner = (not showOnly) and (view == "winner" or view == "trades")
	local mine = rec.votes[PLS:PlayerName()]
	local winButtons = winner and not rec.closed and not mine
	local vlines = winner and {} or PLS:VoteLines(rec, MAXV)
	local listH = winner and VOTE_H or (math.max(1, #vlines) * VOTE_H)
	if showOnly and #vlines == 0 then listH = 0 end
	local votesH = listH + (listH > 0 and 6 or 0)
	local isOwner = (rec.owners and rec.owners[PLS:PlayerName()]) and true or false
	local many = (rec.count or 1) > 1
	local showStrip = rec.closed and not showOnly and not winner
	local stripH = showStrip and 26 or 0
	local actH
	if showOnly then actH = 8
	elseif winner then actH = winButtons and (6 + 21 + 6) or 4
	else actH = 6 + stripH + 21 + (rec.closed and 6 or 21) end

	row.byLabel:SetText(rec.test and "test share by"
		or (many and (rec.count .. "x looted by") or "looted by"))
	local labelW = TextWidth(row.byLabel, rec.test and "test share by"
		or (many and (rec.count .. "x looted by") or "looted by"))
	local nameX = PAD + 40 + labelW + 3
	local lc = (not showOnly) and PLS:CanLC()
	local rightX = lc and ((W - 2) - LC_X - LC_W - 6) or ((W - 2) - PAD)
	local nameRoom = rightX - (PAD + 40) - (lc and 0 or 66)
	row.name:SetWidth(nameRoom)
	local nameW = math.max(60, rightX - nameX)
	row.byName:ClearAllPoints()
	row.byName:SetPoint("TOPLEFT", row.byLabel, "TOPRIGHT", 3, 0)
	row.byName:SetWidth(nameW)
	local nameText = rec.owner or ""
	local nameLines = 1
	if many then
		local text, shownNames = NameListText(rec.ownerList or {}, nameW)
		nameText = ColoredNames(rec.ownerList or {}, shownNames)
		local w = #text * 5.5
		row.byName:SetText(nameText)
		local measured = row.byName.GetStringWidth and row.byName:GetStringWidth()
		if type(measured) == "number" and measured > w then w = measured end
		nameLines = math.min(NAME_LINES, math.max(1, math.ceil(w / nameW)))
	end
	local subExtra = (nameLines - 1) * NAME_LINE
	local h = ROWTOP + subExtra + votesH + actH

	local r, g, b = QColor(rec.quality)
	row.accent:SetVertexColor(r, g, b, 0.85)
	row.icon.bg:SetVertexColor(r, g, b, 0.55)
	row.icon.tex:SetTexture(rec.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
	row.icon.link = rec.link
	row.icon.rec = rec
	row.icon:EnableMouse(true)

	local itemText = PLS.ShortName(rec.name, 44)
	row.name:SetText(itemText)
	row.name:SetTextColor(r, g, b)

	local xt = row.xtraTag
	local xn = PLS:XtraCount(rec)
	if xn > 0 then
		local xtext = PLS.XtraLabel(xn, rec.count or 1)
		xt.label:SetText(xtext)
		local tagW = XtraWidth(xt, xtext)
		row.name:SetWidth(nameRoom - tagW - 8)
		local nameW = math.min(TextWidth(row.name, itemText), nameRoom - tagW - 8)
		xt:SetWidth(tagW)
		xt:ClearAllPoints()
		xt:SetPoint("LEFT", row, "TOPLEFT", PAD + 40 + nameW + 8, -15)
		xt:Show()
	else
		xt:Hide()
	end

	local cr, cg, cb = PLS:ClassColor(rec.owner)
	if many then
		row.byName:SetText(nameText)
		row.byName:SetTextColor(1, 1, 1)
	else
		row.byName:SetText(rec.owner)
		row.byName:SetTextColor(cr, cg, cb)
	end
	if isOwner and not rec.test then row.badge:Show() else row.badge:Hide() end

	local held = lc and rec.lc and rec.lc.open
	row.lcBtn.rec, row.lcDrop.rec, row.lcOk.rec = rec, rec, rec
	if lc then
		row.lcBtn.top:SetVertexColor(PLS.P.gold[1], PLS.P.gold[2], PLS.P.gold[3], held and 1 or 0.35)
		row.lcBtn:Show()
	else
		row.lcBtn:Hide()
	end
	if held then
		if rec.lcPick then
			local pr, pg, pb = PLS:ClassColor(rec.lcPick)
			row.lcDrop.text:SetText(rec.lcPick)
			row.lcDrop.text:SetTextColor(pr, pg, pb)
			row.lcOk:Show()
		else
			row.lcDrop.text:SetText("Name")
			row.lcDrop.text:SetTextColor(PLS.P.dim[1], PLS.P.dim[2], PLS.P.dim[3])
			row.lcOk:Hide()
		end
		row.lcDrop:Show()
	else
		row.lcDrop:Hide()
		row.lcOk:Hide()
	end

	local top = ROWTOP + subExtra
	local y = -top
	local slot = 0
	row.more:Hide()
	for _, l in ipairs(vlines) do
		if l.kind == "rest" then
			row.more:ClearAllPoints()
			row.more:SetPoint("TOPLEFT", PAD + 12, y)
			row.more:SetPoint("TOPRIGHT", -PAD, y)
			row.more:SetText(ColoredNames(l.names, OneLineCount(l.names, (W - 2) - 2 * PAD - 12)))
			row.more:SetTextColor(1, 1, 1)
			row.more:Show()
		else
			slot = slot + 1
			local v = row.votes[slot]
			local nameText, nr, ng, nb, rollText, tagText, c
			if l.kind == "vote" then
				c = PLS.BY_ID[l.entry.choice] or PLS.BY_ID.P
				nameText = PLS.ShortName(l.entry.name, 22)
				nr, ng, nb = PLS:ClassColor(l.entry.name)
				rollText = PLS:RollText(rec, l.entry.name)
				tagText = c.label
			elseif l.kind == "sum" then
				c = PLS.BY_ID[l.choice] or PLS.BY_ID.P
				nameText, nr, ng, nb = c.label, c.r, c.g, c.b
				rollText, tagText = "", "x" .. l.n
			else
				c = PLS.BY_ID.P
				nameText, nr, ng, nb = "Pass/No answer", PLS.P.muted[1], PLS.P.muted[2], PLS.P.muted[3]
				rollText, tagText = "", l.pass .. "/" .. l.none
			end
			v:SetPoint("TOPLEFT", PAD, y)
			v:SetPoint("TOPRIGHT", -PAD, y)
			v.dot:SetVertexColor(c.r, c.g, c.b, 1)
			v.name:SetText(nameText)
			v.name:SetTextColor(nr, ng, nb)
			local rollW = math.max(36, #rollText * 7)
			v.roll:SetPoint("RIGHT", v, "RIGHT", -66 - 6, 0)
			v.roll:SetWidth(rollW)
			v.roll:SetText(rollText)
			v.roll:SetTextColor(PLS.P.text[1], PLS.P.text[2], PLS.P.text[3])
			v.tag:SetPoint("RIGHT", v, "RIGHT", 0, 0)
			v.tag:SetText(tagText)
			v.tag:SetTextColor(c.r, c.g, c.b)
			v.name:SetWidth((W - PAD * 2) - 12 - rollW - 66 - 12)
			v:Show()
		end
		y = y - VOTE_H
	end
	for i = slot + 1, MAXV do row.votes[i]:Hide() end

	row.winnerView = winner
	if winner then
		row.line:ClearAllPoints()
		row.line:SetPoint("TOPLEFT", PAD, -top)
		row.line:SetPoint("TOPRIGHT", -PAD, -top)
		local c = (rec.closed and PLS:TopVote(rec)) or (not rec.closed and mine) or nil
		c = c and PLS.BY_ID[c.choice]
		if c then
			row.line:SetTextColor(c.r, c.g, c.b)
		else
			row.line:SetTextColor(PLS.P.muted[1], PLS.P.muted[2], PLS.P.muted[3])
		end
		row.line:SetText(PLS:WinnerViewText(rec))
		row.line:Show()
	else
		row.line:Hide()
	end

	local base = top + votesH

	if #vlines == 0 and not winner then
		row.empty:ClearAllPoints()
		row.empty:SetPoint("TOPLEFT", PAD, -top)
		row.empty:SetPoint("TOPRIGHT", -PAD, -top)
		row.empty:SetText(rec.closed and "no interest" or "waiting for the group")
		if showOnly then row.empty:Hide() else row.empty:Show() end
	else
		row.empty:Hide()
	end

	if showOnly then
		row.strip:Hide()
		for i = 1, 4 do row.buttons[i]:Hide() end
		row.timer:Hide()
		row.timerText:Hide()
		row.timerRec = nil
		return h
	end

	local ay = -(base + 6)
	if showStrip then
		row.strip:ClearAllPoints()
		row.strip:SetPoint("TOPLEFT", PAD, ay)
		row.strip:SetPoint("TOPRIGHT", -PAD, ay)
		row.strip:SetHeight(20)
		local top = PLS:TopVote(rec)
		local result = PLS:ResultText(rec) or ""
		if top then
			local c = PLS.BY_ID[top.choice] or PLS.BY_ID.P
			row.strip.left:SetVertexColor(c.r, c.g, c.b, 1)
			row.strip.text:SetTextColor(c.r, c.g, c.b)
		else
			row.strip.left:SetVertexColor(0.35, 0.36, 0.40, 1)
			row.strip.text:SetTextColor(PLS.P.muted[1], PLS.P.muted[2], PLS.P.muted[3])
		end
		row.strip.text:SetText(result)
		row.strip:Show()
		ay = ay - 26
	else
		row.strip:Hide()
	end

	local bw = math.floor((W - 2 - PAD * 2 - 3 * 4) / 4)
	local nButtons = 4
	if winner and not winButtons then
		for i = 1, 4 do row.buttons[i]:Hide() end
		nButtons = 0
	end
	for i = 1, nButtons do
		local btn = row.buttons[i]
		btn:ClearAllPoints()
		btn:SetPoint("TOPLEFT", PAD + (i - 1) * (bw + 4), ay)
		btn:SetWidth(bw)
		btn.rec = rec
		btn.active = mine and mine.choice == btn.choice.id
		btn.dim = mine and not btn.active and not rec.closed
		btn.label:SetText(btn.choice.label)

		if btn.active then
			btn.bg:SetVertexColor(btn.choice.r, btn.choice.g, btn.choice.b, 0.22)
			btn.top:SetVertexColor(btn.choice.r, btn.choice.g, btn.choice.b, 1)
			btn.label:SetTextColor(btn.choice.r, btn.choice.g, btn.choice.b)
			btn:EnableMouse(true)
		elseif rec.closed then
			btn.bg:SetVertexColor(0.055, 0.060, 0.072, 1)
			btn.top:SetVertexColor(1, 1, 1, 0.04)
			btn.label:SetTextColor(PLS.P.dim[1], PLS.P.dim[2], PLS.P.dim[3])
			btn:EnableMouse(false)
		elseif btn.dim then
			btn.bg:SetVertexColor(0.055, 0.060, 0.072, 1)
			btn.top:SetVertexColor(1, 1, 1, 0.04)
			btn.label:SetTextColor(PLS.P.dim[1], PLS.P.dim[2], PLS.P.dim[3])
			btn:EnableMouse(true)
		else
			SetC(btn.bg, PLS.P.btn)
			btn.top:SetVertexColor(btn.choice.r, btn.choice.g, btn.choice.b, 0.55)
			btn.label:SetTextColor(PLS.P.text[1], PLS.P.text[2], PLS.P.text[3])
			btn:EnableMouse(true)
		end
		btn:Show()
	end

	if rec.closed then
		row.timer:Hide()
		row.timerText:Hide()
		row.timerRec = nil
	else
		row.timerRec = rec
		row.timer:Show()
		self:DrawTimer(row, rec)
	end

	return h
end

function UI:DrawTimer(row, rec)
	local r, g, b = QColor(rec.quality)
	local left, total = PLS:TimeLeft(rec)
	row.timer:ClearAllPoints()
	row.timer:SetPoint("BOTTOMLEFT", 0, 0)
	row.timer:SetWidth(math.max(1, (W - 2) * (left / math.max(total, 1))))
	row.timer:SetVertexColor(r, g, b, left > 0 and 0.45 or 0.12)

	if rawget(row, "winnerView") then
		row.timerText:Hide()
		row.line:SetText(PLS:WinnerViewText(rec))
		return
	end

	row.timerText:ClearAllPoints()
	row.timerText:SetPoint("BOTTOMRIGHT", -PAD, 4)
	if rec.closed then
		row.timerText:SetText("closed")
	elseif rec.lc and rec.lc.open then
		row.timerText:SetText("LC")
	else
		row.timerText:SetText(string.format("%ds", math.floor(left + 0.5)))
	end
	row.timerText:Show()
end

function UI:TickTimers()
	if not self.frame or not self.frame:IsShown() then return end
	for i = 1, #self.pool do
		local row = self.pool[i]
		local rec = rawget(row, "timerRec")
		if type(rec) == "table" and not rec.closed and PLS.records[rec.key] == rec then
			self:DrawTimer(row, rec)
		end
	end
end

function UI:RegisterEsc(name)
	local list = _G.UISpecialFrames
	if type(list) ~= "table" or not name then return end
	for _, n in ipairs(list) do
		if n == name then return end
	end
	list[#list + 1] = name
end

local MM_RADIUS = 80

function UI:CreateMinimapButton()
	if self.mmButton then return self.mmButton end
	local mm = _G.Minimap
	if not mm then return nil end
	local b = CreateFrame("Button", "PlootSMinimapButton", mm)
	b:SetSize(31, 31)
	b:SetFrameStrata("MEDIUM")
	b:SetFrameLevel(8)
	b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
	b.bg = b:CreateTexture(nil, "BACKGROUND")
	b.bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
	b.bg:SetSize(20, 20)
	b.bg:SetPoint("TOPLEFT", 7, -5)
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetTexture("Interface\\Icons\\INV_Misc_Gift_01")
	b.icon:SetSize(20, 20)
	b.icon:SetPoint("TOPLEFT", 6, -6)
	b.border = b:CreateTexture(nil, "OVERLAY")
	b.border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
	b.border:SetSize(53, 53)
	b.border:SetPoint("TOPLEFT", 0, 0)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b:RegisterForDrag("LeftButton")
	b:SetScript("OnClick", function(_, button)
		GameTooltip:Hide()
		if button == "RightButton" then UI:ToggleHistory() else UI:Toggle() end
	end)
	b:SetScript("OnDragStart", function(s)
		GameTooltip:Hide()
		s:SetScript("OnUpdate", function() UI:MinimapDrag() end)
	end)
	b:SetScript("OnDragStop", function(s) s:SetScript("OnUpdate", nil) end)
	b:SetScript("OnEnter", function(s)
		GameTooltip:SetOwner(s, "ANCHOR_LEFT")
		GameTooltip:SetText("PlootS")
		GameTooltip:AddLine("Left-click: window", 1, 1, 1)
		GameTooltip:AddLine("Right-click: Log", 1, 1, 1)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	self.mmButton = b
	self:PlaceMinimapButton()
	self:RefreshMinimapButton()
	return b
end

function UI:PlaceMinimapButton()
	local b, mm = self.mmButton, _G.Minimap
	if not (b and mm) then return end
	local a = math.rad(tonumber(PLS:DB().minimapAngle) or 225)
	b:ClearAllPoints()
	b:SetPoint("CENTER", mm, "CENTER", MM_RADIUS * math.cos(a), MM_RADIUS * math.sin(a))
end

function UI:MinimapDrag()
	local mm = _G.Minimap
	if not mm then return end
	local mx, my = mm:GetCenter()
	local scale = mm:GetEffectiveScale()
	if type(scale) ~= "number" or scale <= 0 then scale = 1 end
	local cx, cy = GetCursorPosition()
	cx, cy = (cx or 0) / scale, (cy or 0) / scale
	PLS:DB().minimapAngle = math.deg(math.atan2(cy - (tonumber(my) or 0), cx - (tonumber(mx) or 0))) % 360
	self:PlaceMinimapButton()
end

function UI:RefreshMinimapButton()
	local b = self.mmButton
	if not b then return end
	if PLS:DB().minimapHide then b:Hide() else b:Show() end
end

function UI:Create()
	if self.frame then return self.frame end
	self:CreateMinimapButton()
	self.pool = {}

	local f = CreateFrame("Frame", "PlootSFrame", UIParent)
	UI:RegisterEsc("PlootSFrame")
	f:SetScript("OnHide", function() UI:HideLcList() end)
	f:SetWidth(W)
	f:SetHeight(HEADER + 80)
	f:SetFrameStrata("DIALOG")
	f:SetClampedToScreen(true)
	f:SetMovable(true)
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", function(self_) self_:StartMoving() end)
	f:SetScript("OnDragStop", function(self_)
		self_:StopMovingOrSizing()
		local point, _, relPoint, x, y = self_:GetPoint(1)
		PLS:DB().point = { point, relPoint, x, y }
	end)
	f:SetResizable(true)
	f:SetMinResize(W, HEADER + 2 + BODY_MIN + 23)
	f:SetMaxResize(W, HEADER + 2 + BODY_MAX + 23)
	f:Hide()

	for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
		local e = Solid(f, "BORDER")
		if side == "TOP" then
			e:SetHeight(1) e:SetPoint("TOPLEFT", 0, 0) e:SetPoint("TOPRIGHT", 0, 0)
		elseif side == "BOTTOM" then
			e:SetHeight(1) e:SetPoint("BOTTOMLEFT", 0, 0) e:SetPoint("BOTTOMRIGHT", 0, 0)
		elseif side == "LEFT" then
			e:SetWidth(1) e:SetPoint("TOPLEFT", 0, 0) e:SetPoint("BOTTOMLEFT", 0, 0)
		else
			e:SetWidth(1) e:SetPoint("TOPRIGHT", 0, 0) e:SetPoint("BOTTOMRIGHT", 0, 0)
		end
		e:SetVertexColor(0.55, 0.46, 0.28, 0.60)
	end

	local bg = Solid(f, "BACKGROUND")
	bg:SetPoint("TOPLEFT", 1, -1)
	bg:SetPoint("BOTTOMRIGHT", -1, 1)
	SetC(bg, PLS.P.bg)

	local head = Solid(f, "ARTWORK")
	head:SetPoint("TOPLEFT", 1, -1)
	head:SetPoint("TOPRIGHT", -1, -1)
	head:SetHeight(HEADER)
	SetC(head, PLS.P.head)

	local hline = Solid(f, "ARTWORK")
	hline:SetPoint("TOPLEFT", 1, -(HEADER + 1))
	hline:SetPoint("TOPRIGHT", -1, -(HEADER + 1))
	hline:SetHeight(1)
	SetC(hline, PLS.P.line)

	local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	title:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -15)
	title:SetText("PLOOTS")
	title:SetTextColor(PLS.P.gold[1], PLS.P.gold[2], PLS.P.gold[3])

	local mark = Solid(f, "OVERLAY")
	mark:SetSize(3, 11)
	mark:SetPoint("LEFT", f, "TOPLEFT", 5, -15)
	mark:SetVertexColor(PLS.P.gold[1], PLS.P.gold[2], PLS.P.gold[3], 1)

	local info = f:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
	info:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -(HEADER + 14))
	info:SetWidth(W - 2 * PAD)
	info:SetJustifyH("LEFT")
	info:SetJustifyV("TOP")
	info:SetSpacing(3)
	info:SetTextColor(PLS.P.muted[1], PLS.P.muted[2], PLS.P.muted[3])
	info:Hide()
	self.info = info

	self.zone = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	self.zone:SetPoint("LEFT", title, "RIGHT", 10, -1)
	self.zone:SetJustifyH("LEFT")
	self.zone:SetTextColor(PLS.P.muted[1], PLS.P.muted[2], PLS.P.muted[3])

	local close = CreateFrame("Button", nil, f)
	close:SetSize(22, 22)
	close:SetPoint("TOPRIGHT", -1, -1)
	close.bg = Solid(close, "BACKGROUND")
	close.bg:SetAllPoints(close)
	close.bg:SetAlpha(0)
	close.label = close:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	close.label:SetPoint("CENTER")
	close.label:SetText("X")
	close.label:SetTextColor(PLS.P.muted[1], PLS.P.muted[2], PLS.P.muted[3])
	close:SetScript("OnEnter", function(self_) self_.label:SetTextColor(0.95, 0.55, 0.55) end)
	close:SetScript("OnLeave", function(self_) self_.label:SetTextColor(PLS.P.muted[1], PLS.P.muted[2], PLS.P.muted[3]) end)
	close:SetScript("OnClick", function() f:Hide() end)

	local footer = CreateFrame("Frame", nil, f)
	footer:SetPoint("BOTTOMLEFT", 1, 1)
	footer:SetPoint("BOTTOMRIGHT", -1, 1)
	footer:SetHeight(22)
	footer.bg = Solid(footer, "BACKGROUND")
	footer.bg:SetAllPoints(footer)
	SetC(footer.bg, PLS.P.head)
	footer.line = Solid(footer, "ARTWORK")
	footer.line:SetPoint("TOPLEFT", 0, 0)
	footer.line:SetPoint("TOPRIGHT", 0, 0)
	footer.line:SetHeight(1)
	SetC(footer.line, PLS.P.line)
	footer:Hide()

	self.footer = footer

	local function BarButton(width, onClick)
		local b = CreateFrame("Button", nil, footer)
		b:SetSize(width, 18)
		b.bg = Solid(b, "BACKGROUND")
		b.bg:SetAllPoints(b)
		b.top = Solid(b, "ARTWORK")
		b.top:SetHeight(1)
		b.top:SetPoint("TOPLEFT", 0, 0)
		b.top:SetPoint("TOPRIGHT", 0, 0)
		b.label = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		b.label:SetPoint("CENTER", 0, 0)
		b.bg:SetVertexColor(0.098, 0.106, 0.125, 1)
		b:SetScript("OnEnter", function(self_)
			self_.bg:SetVertexColor(0.160, 0.172, 0.200, 1)
		end)
		b:SetScript("OnLeave", function(self_)
			self_.bg:SetVertexColor(0.098, 0.106, 0.125, 1)
		end)
		b:SetScript("OnClick", onClick)
		b:Hide()
		return b
	end

	self.modeBtn = BarButton(104, function()
		if PLS:ModeSetter() then
			PLS:SetMode(PLS:Mode() == "roll" and "show" or "roll")
			UI:RefreshMode()
		end
	end)

	self.histBtn = BarButton(64, function()
		UI:ToggleHistory()
	end)

	local view = CreateFrame("Button", nil, footer)
	view:SetSize(18, 18)
	view.bg = Solid(view, "BACKGROUND")
	view.bg:SetAllPoints(view)
	view.bg:SetVertexColor(0.098, 0.106, 0.125, 1)
	view.mark = Solid(view, "ARTWORK")
	view.mark:SetPoint("TOPLEFT", 5, -5)
	view.mark:SetPoint("BOTTOMRIGHT", -5, 5)
	view.mark:SetVertexColor(PLS.P.gold[1], PLS.P.gold[2], PLS.P.gold[3], 1)
	view.x = view:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	view.x:SetPoint("CENTER", 0, 0)
	view.x:SetText("X")
	view.x:SetTextColor(PLS.P.gold[1], PLS.P.gold[2], PLS.P.gold[3])
	view.x:Hide()
	local function ViewTipShow(s)
		GameTooltip:SetOwner(s, "ANCHOR_TOPRIGHT")
		GameTooltip:SetText(UI:ViewTip())
		GameTooltip:Show()
	end
	view:SetScript("OnEnter", function(s)
		s.bg:SetVertexColor(0.160, 0.172, 0.200, 1)
		ViewTipShow(s)
	end)
	view:SetScript("OnLeave", function(s)
		s.bg:SetVertexColor(0.098, 0.106, 0.125, 1)
		GameTooltip:Hide()
	end)
	view:SetScript("OnClick", function(s)
		PLS:DB().view = NEXT_VIEW[PLS:DB().view] or "winner"
		UI.prevVisible = nil
		UI:Refresh()
		UI:RefreshMode()
		ViewTipShow(s)
	end)
	view:Hide()
	self.viewBtn = view

	local cls = CreateFrame("Button", nil, footer)
	cls:SetSize(18, 18)
	cls.bg = Solid(cls, "BACKGROUND")
	cls.bg:SetAllPoints(cls)
	cls.bg:SetVertexColor(0.098, 0.106, 0.125, 1)
	cls.label = cls:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	cls.label:SetPoint("CENTER", 0, 0)
	cls.label:SetTextColor(PLS.P.gold[1], PLS.P.gold[2], PLS.P.gold[3])
	local function ClassTipShow(s)
		GameTooltip:SetOwner(s, "ANCHOR_TOPRIGHT")
		GameTooltip:SetText(UI:ClassTip())
		GameTooltip:Show()
	end
	cls:SetScript("OnEnter", function(s)
		s.bg:SetVertexColor(0.160, 0.172, 0.200, 1)
		ClassTipShow(s)
	end)
	cls:SetScript("OnLeave", function(s)
		s.bg:SetVertexColor(0.098, 0.106, 0.125, 1)
		GameTooltip:Hide()
	end)
	cls:SetScript("OnClick", function(s)
		PLS:DB().classOnly = not PLS:DB().classOnly
		UI.prevVisible = nil
		UI:Refresh()
		UI:RefreshMode()
		ClassTipShow(s)
	end)
	cls:Hide()
	self.classBtn = cls

	local auto = CreateFrame("Button", nil, footer)
	auto:SetSize(18, 18)
	auto.bg = Solid(auto, "BACKGROUND")
	auto.bg:SetAllPoints(auto)
	auto.bg:SetVertexColor(0.098, 0.106, 0.125, 1)
	auto.mark = Solid(auto, "ARTWORK")
	auto.mark:SetPoint("TOPLEFT", 5, -5)
	auto.mark:SetPoint("BOTTOMRIGHT", -5, 5)
	auto.mark:SetVertexColor(0.45, 0.82, 0.55, 1)
	local function OpenTipShow(s)
		GameTooltip:SetOwner(s, "ANCHOR_TOPRIGHT")
		GameTooltip:SetText(UI:OpenTip())
		GameTooltip:Show()
	end
	auto:SetScript("OnEnter", function(s)
		s.bg:SetVertexColor(0.160, 0.172, 0.200, 1)
		OpenTipShow(s)
	end)
	auto:SetScript("OnLeave", function(s)
		s.bg:SetVertexColor(0.098, 0.106, 0.125, 1)
		GameTooltip:Hide()
	end)
	auto:SetScript("OnClick", function(s)
		PLS:DB().autoOpen = not PLS:DB().autoOpen
		UI:RefreshMode()
		OpenTipShow(s)
	end)
	auto:Hide()
	self.openBtn = auto

	self.annBtn = BarButton(92, function()
		if not PLS:CanAnnounce() then return end
		PLS:SetAnnounce(not PLS:DB().announce)
		UI:RefreshMode()
	end)

	local scroll = CreateFrame("ScrollFrame", "PlootSScroll", f)
	scroll:SetPoint("TOPLEFT", 1, -(HEADER + 2))
	scroll:SetPoint("BOTTOMRIGHT", -1, 2)
	scroll:EnableMouseWheel(true)

	local slider = CreateFrame("Slider", nil, f)
	slider:SetOrientation("VERTICAL")
	slider:SetWidth(6)
	slider:SetPoint("TOPRIGHT", scroll, "TOPRIGHT", -2, -2)
	slider:SetPoint("BOTTOMRIGHT", scroll, "BOTTOMRIGHT", -2, 2)
	slider.track = Solid(slider, "BACKGROUND")
	slider.track:SetAllPoints(slider)
	slider.track:SetVertexColor(1, 1, 1, 0.05)
	slider:SetThumbTexture("Interface\\Buttons\\WHITE8X8")
	local thumb = slider:GetThumbTexture()
	if type(thumb) == "table" then
		thumb:SetSize(6, 28)
		thumb:SetVertexColor(PLS.P.gold[1], PLS.P.gold[2], PLS.P.gold[3], 0.55)
	end
	slider:SetMinMaxValues(0, 0)
	slider:SetValueStep(1)
	slider:SetValue(0)
	slider:SetScript("OnValueChanged", function(_, v) scroll:SetVerticalScroll(v or 0) end)
	slider:Hide()

	scroll:SetScript("OnMouseWheel", function(self_, delta)
		local child = self_:GetScrollChild()
		local contentH = (child and child.GetHeight and child:GetHeight()) or 0
		local maxScroll = math.max(0, contentH - (self_:GetHeight() or 0))
		local v = (self_:GetVerticalScroll() or 0) - delta * 40
		if v < 0 then v = 0 end
		if v > maxScroll then v = maxScroll end
		self_:SetVerticalScroll(v)
		slider:SetValue(v)
	end)

	local content = CreateFrame("Frame", nil, scroll)
	content:SetWidth(W - 2)
	content:SetHeight(1)
	scroll:SetScrollChild(content)

	self.frame   = f
	self.scroll  = scroll
	self.content = content
	self.slider  = slider

	self.grip = MakeGrip(f, function() UI.sizing = true end, function()
		UI.sizing = nil
		local h = (tonumber(f:GetHeight()) or 0) - (HEADER + 2 + 23)
		PLS:DB().bodyMax = math.max(BODY_MIN, math.min(BODY_MAX, math.floor(h + 0.5)))
		local point, _, relPoint, x, y = f:GetPoint(1)
		if point then PLS:DB().point = { point, relPoint, x, y } end
		UI:Refresh()
	end)

	local p = PLS:DB().point
	if p then
		f:ClearAllPoints()
		f:SetPoint(p[1], UIParent, p[2], p[3], p[4])
	else
		f:SetPoint("CENTER", 0, 40)
	end

	if PLS:DB().scale and PLS:DB().scale ~= 1 then
		f:SetScale(PLS:DB().scale)
	end

	self:Refresh()
	return f
end

function UI:Refresh()
	if not self.frame then return end
	local lr = self.lcList and self.lcList.rec
	if lr and not (lr.lc and lr.lc.open and PLS.records[lr.key] == lr) then self:HideLcList() end

	local trades = PLS:DB().view == "trades" and PLS:EffectiveMode() ~= "show"
	local function Visible(rec)
		return rec and (not trades or PLS:MustAct(rec)) and not PLS:ClassHides(rec)
	end

	local idxCount = 0
	for i = 1, #PLS.order do
		if Visible(PLS.records[PLS.order[i]]) then idxCount = idxCount + 1 end
	end
	local showInfo = (idxCount == 0) or (self.statusUntil and GetTime() < self.statusUntil)
	local infoH = 0
	if showInfo then
		local lines = PLS:StatusLines()
		self.info:SetText(table.concat(lines, string.char(10)))
		self.info:Show()
		infoH = math.max(62, 16 + #lines * 14)
	else
		self.info:Hide()
	end
	self.infoVisible = showInfo and true or false

	local y = (idxCount > 0) and infoH or 0
	local idx = 0
	for i = #PLS.order, 1, -1 do
		local rec = PLS.records[PLS.order[i]]
		if Visible(rec) then
			idx = idx + 1
			local row = self.pool[idx]
			if not row then
				row = self:MakeRow()
				self.pool[idx] = row
			end
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", self.content, "TOPLEFT", 0, -y)
			row:SetWidth(W - 2)
			local h = self:UpdateRow(row, rec)
			row:SetHeight(h)
			row:Show()
			y = y + h
		end
	end

	for i = idx + 1, #self.pool do
		self.pool[i]:Hide()
		self.pool[i].timerRec = nil
	end

	self.visibleCount = idx
	if trades and idx == 0 and (self.prevVisible or 0) > 0 and self.frame:IsShown() then
		self.frame:Hide()
	end
	self.prevVisible = idx

	self.content:SetHeight(math.max(y, 1))
	if self.scroll:GetVerticalScroll() > math.max(0, y - self.scroll:GetHeight()) then
		self.scroll:SetVerticalScroll(0)
	end

	local maxH = self:BodyMax()
	if idx == 0 then
		self.bodyH = infoH
	else
		self.bodyH = math.min(y, maxH)
	end

	local max = (idx > 0) and math.max(0, y - maxH) or 0
	if self.slider then
		self.slider:SetMinMaxValues(0, max)
		if max > 0 then self.slider:Show() else self.slider:Hide() end
		local cur = self.scroll:GetVerticalScroll() or 0
		if type(cur) ~= "number" then cur = 0 end
		if cur > max then cur = max end
		self.slider:SetValue(cur)
	end
	local inset = (max > 0) and -10 or 0
	for i = 1, idx do
		local acc = self.pool[i].accent
		acc:ClearAllPoints()
		acc:SetPoint("TOPLEFT", 0, 0)
		acc:SetPoint("TOPRIGHT", inset, 0)
	end

	if idx == 0 and not self.emptyShown then
		self.emptyShown = true
	elseif idx > 0 then
		self.emptyShown = false
	end

	self.zone:SetText(GetRealZoneText() or "")
	self:LayoutFooter()
end

function UI:BodyMax()
	local v = tonumber(PLS:DB().bodyMax)
	if not v then return MAXH end
	return math.max(BODY_MIN, math.min(BODY_MAX, v))
end

function UI:RefreshMode()
	if not self.modeBtn then return end
	local mode = PLS:Mode()
	local leader = PLS:ModeSetter() ~= nil
	local canAnn = PLS:CanAnnounce()

	if leader then
		self.modeBtn:Show()
		self.modeBtn.label:SetText(mode == "roll" and "Show Loot" or "Roll Loot")
		if mode == "roll" then
			self.modeBtn.label:SetTextColor(PLS.P.text[1], PLS.P.text[2], PLS.P.text[3])
			self.modeBtn.top:SetVertexColor(0.38, 0.66, 1.00, 0.80)
		else
			self.modeBtn.label:SetTextColor(1.00, 0.82, 0.28)
			self.modeBtn.top:SetVertexColor(1.00, 0.82, 0.28, 0.80)
		end
	else
		self.modeBtn:Hide()
	end

	if canAnn then
		self.annBtn:Show()
		if PLS:DB().announce and not PLS:IsAnnouncer() then
			self.annBtn.label:SetText("Announce: idle")
			self.annBtn.label:SetTextColor(0.95, 0.72, 0.30)
			self.annBtn.top:SetVertexColor(0.95, 0.72, 0.30, 0.80)
		elseif PLS:DB().announce then
			self.annBtn.label:SetText("Announce: on")
			self.annBtn.label:SetTextColor(0.45, 0.82, 0.55)
			self.annBtn.top:SetVertexColor(0.45, 0.82, 0.55, 0.80)
		else
			self.annBtn.label:SetText("Announce: off")
			self.annBtn.label:SetTextColor(PLS.P.dim[1], PLS.P.dim[2], PLS.P.dim[3])
			self.annBtn.top:SetVertexColor(1, 1, 1, 0.10)
		end
	else
		self.annBtn:Hide()
	end

	local right = -7 - (GRIP + 4)
	self.histBtn.label:SetText("Log")
	self.histBtn.label:SetTextColor(PLS.P.text[1], PLS.P.text[2], PLS.P.text[3])
	self.histBtn.top:SetVertexColor(PLS.P.gold[1], PLS.P.gold[2], PLS.P.gold[3], 0.55)
	self.histBtn:ClearAllPoints()
	self.histBtn:SetPoint("RIGHT", right, 0)
	self.histBtn:Show()
	right = right - 68
	local v = PLS:DB().view
	if v == "winner" then self.viewBtn.mark:Show() else self.viewBtn.mark:Hide() end
	if v == "trades" then self.viewBtn.x:Show() else self.viewBtn.x:Hide() end
	self.viewBtn:ClearAllPoints()
	self.viewBtn:SetPoint("RIGHT", right, 0)
	self.viewBtn:Show()
	right = right - 22
	self.classBtn.label:SetText(PLS:DB().classOnly and "C" or "A")
	self.classBtn:ClearAllPoints()
	self.classBtn:SetPoint("RIGHT", right, 0)
	self.classBtn:Show()
	right = right - 22
	if PLS:DB().autoOpen then self.openBtn.mark:Show() else self.openBtn.mark:Hide() end
	self.openBtn:ClearAllPoints()
	self.openBtn:SetPoint("RIGHT", right, 0)
	self.openBtn:Show()
	right = right - 22
	if canAnn then
		self.annBtn:ClearAllPoints()
		self.annBtn:SetPoint("RIGHT", right, 0)
		right = right - 96
	end
	if leader then
		self.modeBtn:ClearAllPoints()
		self.modeBtn:SetPoint("RIGHT", right, 0)
	end
end

function UI:ViewTip()
	local nxt = NEXT_VIEW[PLS:DB().view] or "winner"
	return VIEW_TIP[nxt] .. " | " .. VIEW_TIP[NEXT_VIEW[nxt]]
end

function UI:ClassTip()
	return PLS:DB().classOnly and "Show all" or "Only show my class"
end

function UI:OpenTip()
	return PLS:DB().autoOpen and "Don't open on new loot" or "Open on new loot"
end

function UI:LayoutFooter()
	if not self.frame then return end

	local showBar = true
	if showBar then self.footer:Show() else self.footer:Hide() end
	self:RefreshMode()

	self.scroll:SetPoint("BOTTOMRIGHT", -1, showBar and 24 or 2)

	if self.dung then
		local w, h = self.scroll:GetWidth(), self.scroll:GetHeight()
		if not w or w <= 0 then w = W - 2 end
		if not h or h <= 0 then h = 60 end
		self.dung:SetTexCoord(0, w / 128, 0, h / 128)
	end
	if not self.sizing then
		self.frame:SetHeight(HEADER + 2 + (self.bodyH or 60) + (showBar and 23 or 1))
	end
end

function UI:Show()
	self:Create()
	self.prevVisible = nil
	self.frame:Show()
	self:Refresh()
end

function UI:ShowStatus()
	self.statusUntil = GetTime() + 20
	self:Show()
	if self.scroll then self.scroll:SetVerticalScroll(0) end
	PLS:After(20.1, function() PLS:Dirty() end)
end

function UI:Hide()
	if self.frame then self.frame:Hide() end
	self:HideLcList()
end

function UI:LcList()
	if self.lcList then return self.lcList end
	local f = CreateFrame("Frame", nil, UIParent)
	f:SetFrameStrata("FULLSCREEN_DIALOG")
	f:SetWidth(LC_W + 20)
	f.bg = Solid(f, "BACKGROUND")
	f.bg:SetAllPoints(f)
	SetC(f.bg, PLS.P.head)
	f.top = Solid(f, "ARTWORK")
	f.top:SetHeight(1)
	f.top:SetPoint("TOPLEFT", 0, 0)
	f.top:SetPoint("TOPRIGHT", 0, 0)
	f.top:SetVertexColor(PLS.P.gold[1], PLS.P.gold[2], PLS.P.gold[3], 0.55)
	f:EnableMouse(true)
	f:EnableMouseWheel(true)
	f.names, f.offset, f.buttons = {}, 0, {}
	for i = 1, LIST_ROWS do
		local b = CreateFrame("Button", nil, f)
		b:SetHeight(LIST_H)
		b:SetPoint("TOPLEFT", 1, -(2 + (i - 1) * LIST_H))
		b:SetPoint("TOPRIGHT", -1, -(2 + (i - 1) * LIST_H))
		b.hl = Solid(b, "BACKGROUND")
		b.hl:SetAllPoints(b)
		SetC(b.hl, PLS.P.btnHov)
		b.hl:Hide()
		b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		b.text:SetPoint("LEFT", 5, 0)
		b.text:SetPoint("RIGHT", -5, 0)
		b.text:SetJustifyH("LEFT")
		b.text:SetWordWrap(false)
		b:SetScript("OnEnter", function(self) self.hl:Show() end)
		b:SetScript("OnLeave", function(self) self.hl:Hide() end)
		b:SetScript("OnClick", function(self)
			if f.rec and self.name then f.rec.lcPick = self.name end
			f:Hide()
			UI:Refresh()
		end)
		f.buttons[i] = b
	end
	f:SetScript("OnMouseWheel", function(self, delta)
		self.offset = math.max(0, math.min(#self.names - LIST_ROWS, self.offset - (delta or 0)))
		UI:FillLcList()
	end)
	f:Hide()
	self.lcList = f
	return f
end

function UI:FillLcList()
	local f = self.lcList
	if not f then return end
	for i, b in ipairs(f.buttons) do
		local n = f.names[f.offset + i]
		b.name = n
		if n then
			local r, g, bl = PLS:ClassColor(n)
			b.text:SetText(n)
			b.text:SetTextColor(r, g, bl)
			b:Show()
		else
			b:Hide()
		end
	end
	f:SetHeight(4 + math.min(#f.names, LIST_ROWS) * LIST_H)
end

function UI:ToggleLcList(anchor, rec)
	local f = self:LcList()
	if f:IsShown() and f.rec == rec then
		f:Hide()
		return
	end
	f.rec, f.names, f.offset = rec, PLS:LcNames(), 0
	f:ClearAllPoints()
	f:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
	self:FillLcList()
	f:Show()
end

function UI:HideLcList()
	if self.lcList then self.lcList:Hide() end
end

function UI:Toggle()
	self:Create()
	if self.frame:IsShown() then
		self.frame:Hide()
	else
		self.prevVisible = nil
		self.frame:Show()
		self:Refresh()
	end
end

local HW, HPAD, HHEADER, ROW_H = 484, 12, 30, 42
local HGRIP, HMINH = 14, 30 + 180

function PLS.UI:HW()
	return self.hw or HW
end

local HMODE_W = 64
local function CountWidth(w)
	return w - 2 - 10 - (4 + HGRIP + HMODE_W + 4 + 18 + 4 + 18) - 6
end

function PLS.UI:HistoryShown()
	return (self.hframe and self.hframe:IsShown()) and true or false
end

function PLS.UI:HistoryResized(w)
	w = HW
	self.hw = w
	if self.hcontent then self.hcontent:SetWidth(w - 10) end
	if self.hcount then self.hcount:SetWidth(CountWidth(w)) end
	if self.hframe and self.hframe:IsShown() then self:RefreshHistory() end
end

function PLS.UI:CreateHistory()
	if self.hframe then return self.hframe end

	local f = CreateFrame("Frame", "PlootSHistory", UIParent)
	UI:RegisterEsc("PlootSHistory")
	f:SetWidth(HW)
	f:SetHeight(HHEADER + 240)
	f:SetFrameStrata("DIALOG")
	f:SetClampedToScreen(true)
	f:SetMovable(true)
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", function(s) s:StartMoving() end)
	f:SetScript("OnDragStop", function(s)
		s:StopMovingOrSizing()
		local point, _, relPoint, x, y = s:GetPoint(1)
		PLS:DB().hpoint = { point, relPoint, x, y }
	end)
	f:SetResizable(true)
	f:SetMinResize(HW, HMINH)
	f:SetMaxResize(HW, 1000)
	local hs = PLS:DB().hsize
	if type(hs) == "table" and tonumber(hs[2]) then
		self.hw = HW
		f:SetHeight(math.max(HMINH, math.min(1000, hs[2])))
	end
	f:SetScript("OnSizeChanged", function(s, w) PLS.UI:HistoryResized(w) end)
	f:Hide()

	local hp = PLS:DB().hpoint
	if hp then
		f:SetPoint(hp[1], UIParent, hp[2], hp[3], hp[4])
	else
		f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
	end

	for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
		local e = Solid(f, "BORDER")
		if side == "TOP" then
			e:SetHeight(1) e:SetPoint("TOPLEFT", 0, 0) e:SetPoint("TOPRIGHT", 0, 0)
		elseif side == "BOTTOM" then
			e:SetHeight(1) e:SetPoint("BOTTOMLEFT", 0, 0) e:SetPoint("BOTTOMRIGHT", 0, 0)
		elseif side == "LEFT" then
			e:SetWidth(1) e:SetPoint("TOPLEFT", 0, 0) e:SetPoint("BOTTOMLEFT", 0, 0)
		else
			e:SetWidth(1) e:SetPoint("TOPRIGHT", 0, 0) e:SetPoint("BOTTOMRIGHT", 0, 0)
		end
		e:SetVertexColor(0.55, 0.46, 0.28, 0.60)
	end

	local bg = Solid(f, "BACKGROUND")
	bg:SetPoint("TOPLEFT", 1, -1)
	bg:SetPoint("BOTTOMRIGHT", -1, 1)
	SetC(bg, PLS.P.bg)

	local head = Solid(f, "ARTWORK")
	head:SetPoint("TOPLEFT", 1, -1)
	head:SetPoint("TOPRIGHT", -1, -1)
	head:SetHeight(HHEADER)
	SetC(head, PLS.P.head)

	local mark = Solid(f, "OVERLAY")
	mark:SetSize(3, 11)
	mark:SetPoint("LEFT", f, "TOPLEFT", 5, -15)
	mark:SetVertexColor(PLS.P.gold[1], PLS.P.gold[2], PLS.P.gold[3], 1)

	local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	title:SetPoint("TOPLEFT", HPAD, -15)
	title:SetText("PLOOTS")
	title:SetTextColor(PLS.P.gold[1], PLS.P.gold[2], PLS.P.gold[3])

	local sub = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	sub:SetPoint("LEFT", title, "RIGHT", 10, -1)
	sub:SetText("Log")
	sub:SetTextColor(PLS.P.muted[1], PLS.P.muted[2], PLS.P.muted[3])

	local close = CreateFrame("Button", nil, f)
	close:SetSize(22, 22)
	close:SetPoint("TOPRIGHT", -1, -1)
	close.label = close:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	close.label:SetPoint("CENTER", 0, 0)
	close.label:SetText("X")
	close.label:SetTextColor(PLS.P.muted[1], PLS.P.muted[2], PLS.P.muted[3])
	close:SetScript("OnClick", function() f:Hide() end)
	close:SetScript("OnEnter", function(s)
		s.label:SetTextColor(PLS.P.text[1], PLS.P.text[2], PLS.P.text[3])
	end)
	close:SetScript("OnLeave", function(s)
		s.label:SetTextColor(PLS.P.muted[1], PLS.P.muted[2], PLS.P.muted[3])
	end)

	local reset = CreateFrame("Button", nil, f)
	reset:SetSize(18, 18)
	reset:SetPoint("RIGHT", close, "LEFT", -2, 0)
	reset.bg = Solid(reset, "BACKGROUND")
	reset.bg:SetAllPoints(reset)
	reset.bg:SetVertexColor(0.098, 0.106, 0.125, 1)
	reset.label = reset:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	reset.label:SetPoint("CENTER", 0, 0)
	reset.label:SetText("C")
	reset.label:SetTextColor(0.92, 0.45, 0.42)
	reset:SetScript("OnEnter", function(s)
		s.bg:SetVertexColor(0.160, 0.172, 0.200, 1)
		GameTooltip:SetOwner(s, "ANCHOR_TOPRIGHT")
		GameTooltip:SetText("Clear all")
		GameTooltip:Show()
	end)
	reset:SetScript("OnLeave", function(s)
		s.bg:SetVertexColor(0.098, 0.106, 0.125, 1)
		GameTooltip:Hide()
	end)
	reset:SetScript("OnDoubleClick", function()
		PLS:HistoryReset()
		PLS.UI:RefreshHistory()
	end)
	self.hreset = reset

	local scroll = CreateFrame("ScrollFrame", "PlootSHistoryScroll", f)
	scroll:SetPoint("TOPLEFT", 1, -(HHEADER + 2))
	scroll:SetPoint("BOTTOMRIGHT", -9, 25)
	scroll:EnableMouseWheel(true)

	local content = CreateFrame("Frame", nil, scroll)
	content:SetWidth(self:HW() - 10)
	content:SetHeight(1)
	scroll:SetScrollChild(content)

	local slider = CreateFrame("Slider", nil, f)
	slider:SetOrientation("VERTICAL")
	slider:SetWidth(6)
	slider:SetPoint("TOPRIGHT", f, "TOPRIGHT", -2, -(HHEADER + 4))
	slider:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -2, 27)
	slider.track = Solid(slider, "BACKGROUND")
	slider.track:SetAllPoints(slider)
	slider.track:SetVertexColor(1, 1, 1, 0.05)
	slider:SetThumbTexture("Interface\\Buttons\\WHITE8X8")
	local thumb = slider:GetThumbTexture()
	if type(thumb) == "table" then
		thumb:SetSize(6, 28)
		thumb:SetVertexColor(PLS.P.gold[1], PLS.P.gold[2], PLS.P.gold[3], 0.55)
	end
	slider:SetMinMaxValues(0, 0)
	slider:SetValueStep(1)
	slider:SetValue(0)
	slider:SetScript("OnValueChanged", function(_, v)
		scroll:SetVerticalScroll(v or 0)
		PLS.UI:RefreshHistory(true)
	end)
	slider:Hide()

	scroll:SetScript("OnMouseWheel", function(s, delta)
		local child = s:GetScrollChild()
		local ch = (child and child:GetHeight()) or 0
		local max = math.max(0, ch - ((s:GetHeight()) or 0))
		local v = (s:GetVerticalScroll() or 0) - delta * 48
		if v < 0 then v = 0 end
		if v > max then v = max end
		s:SetVerticalScroll(v)
		slider:SetValue(v)
		PLS.UI:RefreshHistory(true)
	end)
	self.hslider = slider

	local footer = Solid(f, "ARTWORK")
	footer:SetPoint("BOTTOMLEFT", 1, 1)
	footer:SetPoint("BOTTOMRIGHT", -1, 1)
	footer:SetHeight(23)
	SetC(footer, PLS.P.head)

	local count = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	count:SetPoint("LEFT", footer, "LEFT", 10, 0)
	count:SetWidth(CountWidth(self:HW()))
	count:SetJustifyH("LEFT")
	count:SetTextColor(PLS.P.muted[1], PLS.P.muted[2], PLS.P.muted[3])

	local mode = CreateFrame("Button", nil, f)
	mode:SetSize(HMODE_W, 18)
	mode:SetPoint("RIGHT", footer, "RIGHT", -(4 + HGRIP), 0)
	mode.bg = Solid(mode, "BACKGROUND")
	mode.bg:SetAllPoints(mode)
	mode.bg:SetVertexColor(0.098, 0.106, 0.125, 1)
	mode.label = mode:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	mode.label:SetPoint("CENTER", 0, 0)
	mode.label:SetTextColor(0.62, 0.70, 0.86)
	mode:SetScript("OnEnter", function(s2)
		s2.bg:SetVertexColor(0.160, 0.172, 0.200, 1)
	end)
	mode:SetScript("OnLeave", function(s2)
		s2.bg:SetVertexColor(0.098, 0.106, 0.125, 1)
	end)
	mode:SetScript("OnClick", function()
		PLS:DB().logMode = (PLS:DB().logMode == "all") and "boss" or "all"
		PLS.UI:RefreshHistory()
	end)
	self.hmode = mode

	local function Square(anchor, r, g, b, tipText, onClick)
		local sq = CreateFrame("Button", nil, f)
		sq:SetSize(18, 18)
		sq:SetPoint("RIGHT", anchor, "LEFT", -4, 0)
		sq.bg = Solid(sq, "BACKGROUND")
		sq.bg:SetAllPoints(sq)
		sq.bg:SetVertexColor(0.098, 0.106, 0.125, 1)
		sq.mark = Solid(sq, "ARTWORK")
		sq.mark:SetPoint("TOPLEFT", 5, -5)
		sq.mark:SetPoint("BOTTOMRIGHT", -5, 5)
		sq.mark:SetVertexColor(r, g, b, 1)
		local function Tip(s)
			GameTooltip:SetOwner(s, "ANCHOR_TOPRIGHT")
			GameTooltip:SetText(tipText())
			GameTooltip:Show()
		end
		sq:SetScript("OnEnter", function(s)
			s.bg:SetVertexColor(0.160, 0.172, 0.200, 1)
			Tip(s)
		end)
		sq:SetScript("OnLeave", function(s)
			s.bg:SetVertexColor(0.098, 0.106, 0.125, 1)
			GameTooltip:Hide()
		end)
		sq:SetScript("OnClick", function(s)
			onClick()
			PLS.UI:RefreshHistory()
			Tip(s)
		end)
		return sq
	end

	self.hshare = Square(mode, 0.45, 0.82, 0.55, function()
		return PLS:DB().logShares and "Don't add /pls share [ITEM] to log"
			or "Add /pls share [ITEM] to log"
	end, function()
		PLS:DB().logShares = not PLS:DB().logShares
	end)

	self.hacct = Square(self.hshare, PLS.P.gold[1], PLS.P.gold[2], PLS.P.gold[3], function()
		return PLS:DB().logAccount and "Show Character Loot" or "Show Account Loot"
	end, function()
		PLS:DB().logAccount = not PLS:DB().logAccount
	end)

	self.hgrip = MakeGrip(f, nil, function()
		PLS:DB().hsize = { HW, f:GetHeight() }
		local point, _, relPoint, x, y = f:GetPoint(1)
		PLS:DB().hpoint = { point, relPoint, x, y }
	end)

	self.hframe = f
	self.hscroll = scroll
	self.hcontent = content
	self.hrows = {}
	self.hcount = count
	return f
end

function PLS.UI:HistoryRow(i)
	local rows = self.hrows
	if rows[i] then return rows[i] end

	local row = CreateFrame("Frame", nil, self.hcontent)
	row:SetWidth(self:HW() - 10)
	row:SetHeight(ROW_H)

	row.accent = Solid(row, "ARTWORK")
	row.accent:SetHeight(2)
	row.accent:SetPoint("TOPLEFT", 0, 0)
	row.accent:SetPoint("TOPRIGHT", 0, 0)

	row.icon = CreateFrame("Frame", nil, row)
	row.icon:SetSize(24, 24)
	row.icon:SetPoint("TOPLEFT", HPAD, -9)
	row.icon.bg = Solid(row.icon, "BACKGROUND")
	row.icon.bg:SetAllPoints(row.icon)
	row.icon.tex = row.icon:CreateTexture(nil, "ARTWORK")
	row.icon.tex:SetPoint("TOPLEFT", 1, -1)
	row.icon.tex:SetPoint("BOTTOMRIGHT", -1, 1)
	row.icon.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	row.icon:EnableMouse(true)
	row.icon:SetScript("OnEnter", function(s)
		if not s.link then return end
		GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
		GameTooltip:SetHyperlink(s.link)
		GameTooltip:Show()
	end)
	row.icon:SetScript("OnLeave", function() GameTooltip:Hide() end)

	row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	row.name:SetPoint("TOPLEFT", HPAD + 32, -8)
	row.name:SetWidth(self:HW() - 8 - 2 * HPAD - 32)
	row.name:SetJustifyH("LEFT")

	row.xtraTag = XtraTag(row)

	row.sub = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	row.sub:SetPoint("TOPLEFT", HPAD + 32, -23)
	row.sub:SetWidth(self:HW() - 8 - 2 * HPAD - 32 - 70)
	row.sub:SetJustifyH("LEFT")
	row.sub:SetTextColor(PLS.P.dim[1], PLS.P.dim[2], PLS.P.dim[3])

	row.win = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	row.win:SetPoint("TOPRIGHT", -HPAD, -8)
	row.win:SetJustifyH("RIGHT")
	row.win:SetTextColor(0.45, 0.82, 0.55)

	row.choice = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	row.choice:SetPoint("TOPRIGHT", -HPAD, -23)
	row.choice:SetJustifyH("RIGHT")

	rows[i] = row
	return row
end

local function DelButton(parent, tip, onConfirm)
	local del = CreateFrame("Button", nil, parent)
	del.armed = 0
	del:SetSize(14, 14)
	del.bg = Solid(del, "BACKGROUND")
	del.bg:SetAllPoints(del)
	del.bg:SetVertexColor(0.098, 0.106, 0.125, 1)
	del.label = del:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	del.label:SetPoint("CENTER", 0, 0)
	del.label:SetText("C")
	del.label:SetTextColor(0.92, 0.45, 0.42)
	function del:Disarm()
		self.armed = 0
		self.label:SetText("C")
	end
	del:SetScript("OnEnter", function(s)
		s.bg:SetVertexColor(0.160, 0.172, 0.200, 1)
		GameTooltip:SetOwner(s, "ANCHOR_TOPRIGHT")
		GameTooltip:SetText(tip)
		GameTooltip:Show()
	end)
	del:SetScript("OnLeave", function(s)
		s.bg:SetVertexColor(0.098, 0.106, 0.125, 1)
		GameTooltip:Hide()
	end)
	del:SetScript("OnClick", function(s)
		if GetTime() < (s.armed or 0) then
			s:Disarm()
			onConfirm(s)
			PLS.UI:RefreshHistory()
			return
		end
		s.armed = GetTime() + 4
		s.label:SetText("?")
	end)
	del:SetScript("OnUpdate", function(s)
		if (s.armed or 0) > 0 and GetTime() >= s.armed then s:Disarm() end
	end)
	return del
end

local HEAD_H, GAP_H = 24, 10
function PLS.UI:HistoryHead(i)
	self.hheads = self.hheads or {}
	local h = self.hheads[i]
	if h then return h end
	h = CreateFrame("Frame", nil, self.hcontent)
	h:SetWidth(self:HW() - 10)
	h:SetHeight(HEAD_H)
	h.text = h:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	h.text:SetPoint("BOTTOMLEFT", HPAD, 4)
	h.text:SetJustifyH("LEFT")
	h.text:SetTextColor(PLS.P.gold[1], PLS.P.gold[2], PLS.P.gold[3])
	h.when = h:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	h.when:SetPoint("BOTTOMRIGHT", -HPAD, 5)
	h.when:SetJustifyH("RIGHT")
	h.when:SetTextColor(PLS.P.dim[1], PLS.P.dim[2], PLS.P.dim[3])
	h.line = Solid(h, "ARTWORK")
	h.line:SetHeight(1)
	h.line:SetVertexColor(1, 1, 1, 0.10)

	local del = DelButton(h, "Delete this drop", function(s)
		if s.group then PLS:HistoryRemoveGroup(s.group) end
	end)
	del:SetPoint("LEFT", h.text, "RIGHT", 10, 0)
	h.del = del

	self.hheads[i] = h
	return h
end

local DAY_H = 22
function PLS.UI:HistoryDay(i)
	self.hdays = self.hdays or {}
	local d = self.hdays[i]
	if d then return d end
	d = CreateFrame("Frame", nil, self.hcontent)
	d:SetWidth(self:HW() - 10)
	d:SetHeight(DAY_H)
	d.text = d:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	d.text:SetPoint("BOTTOMLEFT", HPAD, 3)
	d.text:SetJustifyH("LEFT")
	d.text:SetTextColor(PLS.P.text[1], PLS.P.text[2], PLS.P.text[3])
	d.line = Solid(d, "ARTWORK")
	d.line:SetHeight(1)
	d.line:SetPoint("BOTTOMLEFT", HPAD, 0)
	d.line:SetPoint("BOTTOMRIGHT", -HPAD, 0)
	d.line:SetVertexColor(PLS.P.gold[1], PLS.P.gold[2], PLS.P.gold[3], 0.35)
	d.del = DelButton(d, "Delete this day", function(s)
		if s.day then PLS:HistoryRemoveDay(s.day) end
	end)
	d.del:SetPoint("LEFT", d.text, "RIGHT", 10, 0)
	self.hdays[i] = d
	return d
end

function PLS.UI:RefreshHistory(scrollOnly)
	if not self.hframe or self.hInRefresh then return end
	self.hInRefresh = true
	local groups = (scrollOnly and self.hGroups) or PLS:HistoryGroups()
	self.hGroups = groups
	local viewH = self.hscroll and self.hscroll:GetHeight()
	local cur = self.hscroll and self.hscroll:GetVerticalScroll()
	local virtual = type(viewH) == "number" and viewH > 0 and type(cur) == "number"
	local lo, hi = 0, 0
	if virtual then lo, hi = cur - 2 * ROW_H, cur + viewH + 2 * ROW_H end
	local function InView(top, h) return not virtual or (top + h >= lo and top <= hi) end
	local y, n, heads, days, lines = 0, 0, 0, 0, 0
	local lastDay

	for gi, gr in ipairs(groups) do
		if lines >= 200 then break end
		if gr.trash then y = y + ROW_H - GAP_H end
		local day = gr.trash and lastDay or date("%d.%m.%Y", gr.t or 0)
		local newDay = (day ~= lastDay)
		if newDay then
			lastDay = day
			if InView(y, DAY_H) then
				days = days + 1
				local d = self:HistoryDay(days)
				d:SetWidth(self:HW() - 10)
				d:ClearAllPoints()
				d:SetPoint("TOPLEFT", 0, -y)
				d.text:SetText(day)
				if d.del.day ~= day then d.del:Disarm() end
				d.del.day = day
				d.__day = day
				d:Show()
			end
			y = y + DAY_H
		end
		local headShown = InView(y, HEAD_H)
		if headShown then heads = heads + 1 end
		local head = headShown and self:HistoryHead(heads)
		if head then
		head:SetWidth(self:HW() - 10)
		head:ClearAllPoints()
		head:SetPoint("TOPLEFT", 0, -y)
		head.text:SetText(gr.trash and gr.title or (gr.title .. ":"))
		if head.del.group ~= gr and (head.del.g ~= gr.g or head.del.t ~= gr.t) then
			head.del:Disarm()
		end
		head.del.group, head.del.g, head.del.t = gr, gr.g, gr.t
		head.when:SetText(gr.trash and "" or date("%H:%M", gr.t or 0))
		head.line:ClearAllPoints()
		head.line:SetPoint("TOPLEFT", HPAD, 0)
		head.line:SetPoint("TOPRIGHT", -HPAD, 0)
		if gi > 1 and not newDay and not gr.trash then head.line:Show() else head.line:Hide() end
		head:Show()
		end
		y = y + HEAD_H

		local rows = gr.items
		if gr.trash then
			rows = {}
			for _, l in ipairs(gr.lines or {}) do
				rows[#rows + 1] = {
					i = l.e.i, q = l.e.q, ic = l.e.ic,
					n = PLS.ShortName(l.e.n or "?", 38) .. (l.count > 1 and (" x" .. l.count) or ""),
					o = table.concat(l.who, ", "), w = "",
				}
			end
		end
		for _, e in ipairs(rows) do
			lines = lines + 1
			if InView(y, ROW_H) then
			n = n + 1
			local row = self:HistoryRow(n)
			row:SetWidth(self:HW() - 10)
			row.name:SetWidth(self:HW() - 8 - 2 * HPAD - 32)
			row.sub:SetWidth(self:HW() - 8 - 2 * HPAD - 32 - 70)
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", 0, -y)
			row:SetHeight(ROW_H)
			row:Show()

			local r, g, b = QColor(e.q)
			row.accent:SetVertexColor(r, g, b, 0.85)
			row.icon.bg:SetVertexColor(r, g, b, 0.55)
			row.icon.tex:SetTexture(e.ic or "Interface\\Icons\\INV_Misc_QuestionMark")
			row.icon.link = e.i and ("item:" .. tostring(e.i) .. ":0:0:0:0:0:0:0:80") or nil

			local nameText = PLS.ShortName(e.n or "?", 44)
			row.name:SetText(nameText)
			row.name:SetTextColor(r, g, b)

			local holders = {}
			for nm in tostring(e.o or ""):gmatch("[^,]+") do
				nm = nm:match("^%s*(.-)%s*$")
				if nm ~= "" then holders[#holders + 1] = nm end
			end

			local xt = row.xtraTag
			if e.x then
				local xtext = PLS.XtraLabel(e.x, #holders)
				xt.label:SetText(xtext)
				local tagW = XtraWidth(xt, xtext)
				local room = self:HW() - 8 - 2 * HPAD - 32 - tagW - 8
				row.name:SetWidth(room)
				local nameW = math.min(TextWidth(row.name, nameText), room)
				xt:SetWidth(tagW)
				xt:ClearAllPoints()
				xt:SetPoint("LEFT", row, "TOPLEFT", HPAD + 32 + nameW + 8, -14)
				xt:Show()
			else
				xt:Hide()
			end

			row.sub:SetText(#holders > 0 and ("looted by " .. ColoredNames(holders, #holders)) or "")
			row.win:SetText(e.w ~= "" and e.w or "")
			if e.w and e.w ~= "" then row.win:SetTextColor(PLS:ClassColor(e.w)) end
			local label = (not gr.trash) and PLS:HistoryLabel(e) or nil
			local lc = label and PLS.BY_KEY[label:upper()]
			row.choice:SetText(label or "")
			if lc then row.choice:SetTextColor(lc.r, lc.g, lc.b) end
			end
			y = y + ROW_H
		end
		y = y + GAP_H
	end

	for i = n + 1, #self.hrows do
		if self.hrows[i] then self.hrows[i]:Hide() end
	end
	for i = heads + 1, #(self.hheads or {}) do
		self.hheads[i]:Hide()
	end
	for i = days + 1, #(self.hdays or {}) do
		self.hdays[i]:Hide()
		self.hdays[i].__day = nil
	end

	self.hcontent:SetHeight(math.max(1, y))
	local view = (self.hscroll and self.hscroll:GetHeight()) or 0
	if type(view) ~= "number" then view = 0 end
	local max = math.max(0, y - view)
	local clamped = false
	if self.hslider then
		self.hslider:SetMinMaxValues(0, max)
		if max > 0 then self.hslider:Show() else self.hslider:Hide() end
		local cur = (self.hscroll and self.hscroll:GetVerticalScroll()) or 0
		if type(cur) ~= "number" then cur = 0 end
		if cur > max then
			cur = max
			clamped = true
			if self.hscroll then self.hscroll:SetVerticalScroll(cur) end
		end
		self.hslider:SetValue(cur)
	end
	self.hcount:SetText(PLS:HistoryCountText())
	self.hmode.label:SetText((PLS:DB().logMode == "all") and "Boss only" or "All loot")
	if self.hshare then
		if PLS:DB().logShares then self.hshare.mark:Show() else self.hshare.mark:Hide() end
	end
	if self.hacct then
		if PLS:DB().logAccount then self.hacct.mark:Show() else self.hacct.mark:Hide() end
	end
	self.hframe:Show()
	self.hInRefresh = false
	if clamped and virtual and not self.hReclamp then
		self.hReclamp = true
		self:RefreshHistory(true)
		self.hReclamp = false
	end
end

function PLS.UI:ToggleHistory()
	local f = self:CreateHistory()
	if f:IsShown() then
		f:Hide()
	else
		self.hInRefresh, self.hReclamp = false, false
		self:RefreshHistory()
	end
end
