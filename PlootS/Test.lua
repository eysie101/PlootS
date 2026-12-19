-- PlootS: test mode, shares an item from the bags as a fresh drop.
local ADDON = ...
local PLS = _G.PlootS
local UI = PLS.UI

local WHITE = "Interface\\Buttons\\WHITE8X8"

local function Solid(parent, layer)
	local t = parent:CreateTexture(nil, layer or "ARTWORK")
	t:SetTexture(WHITE)
	return t
end

local BAGS = { 0, 1, 2, 3, 4 }

local function ScrollBy(scroll, delta)
	if not scroll then return end
	local child
	if scroll.GetScrollChild then child = scroll:GetScrollChild() end
	local contentH = (child and child.GetHeight and child:GetHeight()) or 0
	local maxScroll = math.max(0, contentH - (scroll:GetHeight() or 0))
	local v = (scroll:GetVerticalScroll() or 0) - delta * 40
	if v < 0 then v = 0 end
	if v > maxScroll then v = maxScroll end
	scroll:SetVerticalScroll(v)
	local bar = rawget(scroll, "bar")
	if bar then bar:SetValue(v) end
end

local PICK_VIEW = 320 - 70

local function BagItems()
	local out, seen = {}, {}
	for _, bag in ipairs(BAGS) do
		local slots = GetContainerNumSlots(bag) or 0
		for slot = 1, slots do
			local link = GetContainerItemLink(bag, slot)
			if link then
				local id = tonumber(link:match("item:(%d+)"))
				if id and not seen[id] then
					local name, _, quality, _, _, class, _, _, _, icon = GetItemInfo(id)
					if name and class ~= "Quest" then
						seen[id] = true
						out[#out + 1] = {
							id = id, link = link, name = name,
							quality = quality or 1, icon = icon or WHITE,
						}
					end
				end
			end
		end
	end
	table.sort(out, function(a, b)
		if a.quality ~= b.quality then return a.quality > b.quality end
		return a.name < b.name
	end)
	return out
end

function UI:OpenTestPicker()
	if not self.frame then self:Create() end
	if self.picker then
		self.picker:Show()
		self:FillPicker()
		return
	end

	local f = CreateFrame("Frame", "PlootSTest", UIParent)
	if PLS.UI and PLS.UI.RegisterEsc then PLS.UI:RegisterEsc("PlootSTest") end
	f:SetWidth(356)
	f:SetHeight(320)
	f:SetPoint("CENTER", 0, 0)
	f:SetFrameStrata("FULLSCREEN_DIALOG")
	f:SetClampedToScreen(true)
	f:SetMovable(true)
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", function(self_) self_:StartMoving() end)
	f:SetScript("OnDragStop", function(self_) self_:StopMovingOrSizing() end)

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
	bg:SetVertexColor(0.030, 0.033, 0.041, 0.99)

	local head = Solid(f, "ARTWORK")
	head:SetPoint("TOPLEFT", 1, -1)
	head:SetPoint("TOPRIGHT", -1, -1)
	head:SetHeight(30)
	head:SetVertexColor(0.070, 0.076, 0.092, 0.99)

	local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	title:SetPoint("TOPLEFT", 12, -15)
	title:SetText("SHARE AN ITEM")
	title:SetTextColor(0.831, 0.686, 0.373)

	local hint = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	hint:SetPoint("TOPLEFT", 12, -44)
	hint:SetText("click a bag item to share it with the group")
	hint:SetTextColor(0.505, 0.533, 0.580)

	local close = CreateFrame("Button", nil, f)
	close:SetSize(22, 22)
	close:SetPoint("TOPRIGHT", -1, -1)
	close.label = close:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	close.label:SetPoint("CENTER")
	close.label:SetText("X")
	close.label:SetTextColor(0.505, 0.533, 0.580)
	close:SetScript("OnClick", function() f:Hide() end)

	local scroll = CreateFrame("ScrollFrame", nil, f)
	scroll:SetPoint("TOPLEFT", 10, -60)
	scroll:SetPoint("BOTTOMRIGHT", -10, 10)
	scroll:EnableMouseWheel(true)
	scroll:SetScript("OnMouseWheel", function(_, delta) ScrollBy(scroll, delta) end)

	local slider = CreateFrame("Slider", nil, f)
	slider:SetOrientation("VERTICAL")
	slider:SetWidth(6)
	slider:SetPoint("TOPRIGHT", f, "TOPRIGHT", -2, -60)
	slider:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -2, 10)
	slider.track = Solid(slider, "BACKGROUND")
	slider.track:SetAllPoints(slider)
	slider.track:SetVertexColor(1, 1, 1, 0.05)
	slider:SetThumbTexture(WHITE)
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
	scroll.bar = slider
	f.slider = slider

	local content = CreateFrame("Frame", nil, scroll)
	content:SetWidth(336)
	content:SetHeight(1)
	scroll:SetScrollChild(content)
	content:EnableMouse(true)
	content:EnableMouseWheel(true)
	content:SetScript("OnMouseWheel", function(_, delta) ScrollBy(scroll, delta) end)

	f.content = content
	f.scroll = scroll
	self.picker = f
	self:FillPicker()
	f:Show()
end

function UI:FillPicker()
	local f = self.picker
	if not f then return end
	local content = f.content
	if type(content.buttons) ~= "table" then content.buttons = {} end

	local items = BagItems()
	local cols, cell = 8, 40

	for i, item in ipairs(items) do
		local b = content.buttons[i]
		if not b then
			b = CreateFrame("Button", nil, content)
			b:SetSize(34, 34)
			b.border = Solid(b, "BACKGROUND")
			b.border:SetAllPoints(b)
			b.tex = b:CreateTexture(nil, "ARTWORK")
			b.tex:SetPoint("TOPLEFT", 1, -1)
			b.tex:SetPoint("BOTTOMRIGHT", -1, 1)
			b.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
			b:SetScript("OnEnter", function(self_)
				if not self_.link then return end
				GameTooltip:SetOwner(self_, "ANCHOR_RIGHT")
				GameTooltip:SetHyperlink(self_.link)
				GameTooltip:AddLine("click to share", 0.6, 0.6, 0.6)
				GameTooltip:Show()
			end)
			b:SetScript("OnLeave", function() GameTooltip:Hide() end)
			b:SetScript("OnClick", function(self_)
				if self_.itemID then
					PLS:Share(self_.itemID, "Test", true)
					f:Hide()
				end
			end)
			b:EnableMouseWheel(true)
			b:SetScript("OnMouseWheel", function(_, delta) ScrollBy(f.scroll, delta) end)
			content.buttons[i] = b
		end

		local col = (i - 1) % cols
		local row = math.floor((i - 1) / cols)
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", col * cell, -row * cell)
		local q = item.quality or 1
		local r, g, bl = GetItemQualityColor(q)
		if not r then r, g, bl = 1, 1, 1 end
		b.border:SetVertexColor(r, g, bl, 0.55)
		b.tex:SetTexture(item.icon)
		b.link = item.link
		b.itemID = item.id
		b:Show()
	end

	for i = #items + 1, #content.buttons do
		content.buttons[i]:Hide()
	end

	local rows = math.max(1, math.ceil(#items / cols))
	content:SetHeight(rows * cell)
	local bar = rawget(f, "slider")
	if bar then
		local max = math.max(0, rows * cell - PICK_VIEW)
		bar:SetMinMaxValues(0, max)
		if max > 0 then bar:Show() else bar:Hide() end
		local cur = f.scroll:GetVerticalScroll() or 0
		if type(cur) ~= "number" then cur = 0 end
		if cur > max then cur = max end
		bar:SetValue(cur)
	end
end

SLASH_PLOOTSTEST1 = nil
