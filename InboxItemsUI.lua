-- Postmann - InboxItemsUI.lua
-- Every item in the mail in one list, beside the mail window. Click items to choose them, click the number to
-- type how many, and press Take. Shift-click takes one at once. Opened with a tab on the side of the mail window,
-- like the folded list on Send Mail.

local ADDON, ns = ...

local WIDTH, HEIGHT, PAD, HEAD = 280, 430, 14, 32
local SEARCH = 30                 -- the row with the search box and Take gold
local ROW, ROWS = 20, 15          -- 15 rows are made; as many as fit are used
local TOP, BOTTOM = 62, 62        -- what is above and below the list
local shownRows = ROWS

local win, tab
local offset = 0
local editing                     -- the itemID whose number is being typed
local chosen = {}                 -- [itemID] = how many, or true for all
local search                      -- the text in the search box, as a key
local rows = {}
ns.mailItemsChosen = chosen
ns.mailItemRows = rows

local Refresh

local function Build()
    win = ns.MakeWindow("PostmannMailItems", "Items in the mail", WIDTH, HEIGHT)
    ns.mailItemsWindow = win
    win.search = ns.Field(win)
    win.search:SetPoint("TOPLEFT", PAD, -HEAD)
    win.search:SetWidth(WIDTH - 2 * PAD - 104)
    win.search.hint = ns.Text(win.search)
    win.search.hint:SetPoint("LEFT", 7, 0)
    win.search.hint:SetTextColor(0.5, 0.5, 0.5)
    win.search.hint:SetText("Search")
    win.search:SetScript("OnTextChanged", function(self)
        self.hint:SetShown(self:GetText() == "")
        search = ns.Key(self:GetText())
        offset = 0
        Refresh()
    end)
    win.search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    win.gold = ns.Button(win, "Take gold", function() ns.InboxTakeGold() end)
    win.gold:SetPoint("TOPRIGHT", -PAD, -HEAD)
    win.gold:SetWidth(100)
    win.gold:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Take gold")
        GameTooltip:AddLine(("Takes the gold out of your mail, %s, and leaves the items. COD mail is left alone.")
            :format(ns.Coins(ns.MailGoldToTake())), 0.6, 0.6, 0.6, true)
        GameTooltip:Show()
    end)
    win.gold:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local inset = ns.BuildInset(win)
    inset:SetPoint("TOPLEFT", PAD, -HEAD - SEARCH)
    inset:SetPoint("BOTTOMRIGHT", -PAD, 62)
    inset:EnableMouseWheel(true)
    inset:SetScript("OnMouseWheel", function(_, delta)
        offset = offset - delta * 2
        Refresh()
    end)
    for i = 1, ROWS do
        local r = CreateFrame("Button", nil, inset)
        r:SetHeight(ROW)
        r:SetPoint("TOPLEFT", 4, -6 - (i - 1) * ROW)
        r:SetPoint("TOPRIGHT", -4, -6 - (i - 1) * ROW)
        ns.Bar(r, "HIGHLIGHT", 1, 1, 1, 0.1)
        r.ShowChosen = ns.Bar(r, "BACKGROUND", 1, 0.82, 0, 0.18)
        r.ShowChosen(false)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(16, 16)
        r.icon:SetPoint("LEFT", 4, 0)
        r.text = ns.Text(r)
        r.text:SetPoint("LEFT", 24, 0)
        r.text:SetPoint("RIGHT", -60, 0)
        r.count = ns.Text(r, "RIGHT")
        r.count:SetPoint("RIGHT", -5, 0)
        r:SetScript("OnClick", function(self)
            if not self.row then return end
            local id = self.row.item
            if IsShiftKeyDown() then
                ns.InboxTakeItem(id, chosen[id] ~= true and chosen[id] or nil)
                chosen[id] = nil
            elseif chosen[id] then
                chosen[id] = nil
            else
                chosen[id] = true
            end
            Refresh()
        end)
        r:SetScript("OnEnter", function(self)
            if not self.row then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetHyperlink("item:" .. self.row.item)
            GameTooltip:AddLine(("%d in %d %s. Click to choose it, click the number to choose how many. Shift-click takes it at once.")
                :format(self.row.total, self.row.mails, self.row.mails == 1 and "mail" or "mails"), 0.6, 0.6, 0.6, true)
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        -- the number: type how many to take
        local b = CreateFrame("Button", nil, r)
        b:SetPoint("TOPRIGHT")
        b:SetPoint("BOTTOMRIGHT")
        b:SetWidth(56)
        b:SetScript("OnClick", function()
            if not r.row then return end
            editing = r.row.item
            local n = chosen[editing]
            win.amount:SetText(tostring(n ~= true and n or r.row.total))
            Refresh()
            win.amount:SetFocus()
            win.amount:HighlightText()
        end)
        b:SetScript("OnEnter", function()
            if not r.row then return end
            GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
            GameTooltip:SetText("How many to take")
            GameTooltip:AddLine("Click, type a number and press Enter. Mail gives whole stacks, so you can get a little more.",
                0.6, 0.6, 0.6, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        r.amount = b
        rows[i] = r
    end
    win.amount = ns.Field(inset)
    win.amount:SetSize(54, ROW)
    win.amount:SetNumeric(true)
    win.amount:SetMaxLetters(6)
    win.amount:Hide()
    local function Done(self, keep)
        local id = editing
        editing = nil
        self:Hide()
        if keep and id then
            local n = tonumber(self:GetText())
            -- empty, 0 or all of it: chosen for all
            local total
            for _, e in ipairs(ns.MailItems()) do
                if e.item == id then total = e.total end
            end
            chosen[id] = n and n >= 1 and not (total and n >= total) and math.floor(n) or true
        end
        Refresh()
    end
    win.amount:SetScript("OnEnterPressed", function(self) Done(self, true) end)
    win.amount:SetScript("OnEscapePressed", function(self) Done(self, false) end)
    win.amount:SetScript("OnEditFocusLost", function(self) if editing then Done(self, false) end end)
    win.note = ns.Text(win)
    win.note:SetPoint("BOTTOMLEFT", PAD + 2, 44)
    win.note:SetPoint("BOTTOMRIGHT", -PAD - 2, 44)
    win.note:SetTextColor(0.6, 0.6, 0.6)
    local half = (WIDTH - 2 * PAD) / 2
    win.take = ns.Button(win, "Take", function()
        if next(chosen) == nil then return ns.Print("click the items you want first.") end
        local wanted = {}
        for id, n in pairs(chosen) do wanted[id] = n end
        wipe(chosen)
        ns.InboxTakeItems(wanted)
        Refresh()
    end)
    win.take:SetPoint("BOTTOMLEFT", PAD, 12)
    win.take:SetWidth(half - 2)
    ns.Tip(win.take, "Take", "Takes the items you chose from your mail, all of them or the number you typed.")
    win.none = ns.Button(win, "Choose none", function()
        wipe(chosen)
        Refresh()
    end)
    win.none:SetPoint("BOTTOMRIGHT", -PAD, 12)
    win.none:SetWidth(half - 2)
    win:SetScript("OnHide", function()
        editing = nil
        ns.DrawMailItemsTab()
    end)
end

function Refresh()
    if not (win and win:IsShown()) then return end
    local all, items = ns.MailItems(), {}
    -- what is no longer in the mail can't be chosen
    local there = {}
    for _, e in ipairs(all) do
        there[e.item] = true
        if not search or (ns.Key(e.name) or ""):find(search, 1, true) then items[#items + 1] = e end
    end
    for id in pairs(chosen) do
        if not there[id] then chosen[id] = nil end
    end
    offset = math.max(0, math.min(offset, #items - shownRows))
    local shownEdit
    for i, r in ipairs(rows) do
        local row = i <= shownRows and items[i + offset] or nil
        r.row = row
        r:SetShown(row ~= nil)
        if row then
            local icon = C_Item.GetItemIconByID and C_Item.GetItemIconByID(row.item)
            r.icon:SetShown(icon ~= nil)
            if icon then r.icon:SetTexture(icon) end
            r.text:SetText(row.name)
            local n = chosen[row.item]
            r.ShowChosen(n ~= nil)
            -- gold: only this many are taken
            if n and n ~= true then
                r.count:SetText(n .. "/" .. row.total)
                r.count:SetTextColor(1, 0.82, 0)
            else
                r.count:SetText(row.total)
                r.count:SetTextColor(1, 1, 1)
            end
            if row.item == editing then
                win.amount:ClearAllPoints()
                win.amount:SetPoint("RIGHT", r, "RIGHT", 2, 0)
                win.amount:Show()
                r.count:SetText("")
                shownEdit = true
            end
        end
    end
    if not shownEdit then
        editing = nil
        win.amount:Hide()
    end
    local num, total = GetInboxNumItems()
    local waiting = math.max(0, (total or 0) - (num or 0))
    local n = 0
    for _ in pairs(chosen) do n = n + 1 end
    win.take.text:SetText(n > 0 and ("Take (%d)"):format(n) or "Take")
    win.none:SetShown(n > 0)
    local gold = ns.MailGoldToTake()
    win.gold:SetEnabled(gold > 0)
    win.gold:SetAlpha(gold > 0 and 1 or 0.5)
    if #all == 0 then
        win.note:SetText("There are no items in the mail.")
    elseif #items == 0 then
        win.note:SetText("No items match the search.")
    elseif waiting > 0 then
        win.note:SetText(("%d more mails are not in the inbox yet."):format(waiting))
    else
        win.note:SetText("COD and GM mail is not in this list.")
    end
end
ns.RefreshMailItems = function() Refresh() end

function ns.ToggleMailItems()
    if not win then Build() end
    if win:IsShown() then return win:Hide() end
    win:ClearAllPoints()
    win:SetPoint("TOPLEFT", MailFrame, "TOPRIGHT", 4, 0)
    -- as tall as the mail window, with the rows that fit
    local h = MailFrame:GetHeight()
    h = h and h > 300 and h or HEIGHT
    win:SetHeight(h)
    shownRows = math.max(1, math.min(ROWS, math.floor((h - TOP - BOTTOM - 12) / ROW)))
    offset, editing = 0, nil
    win:Show()
    Refresh()
    ns.DrawMailItemsTab()
end

function ns.HideMailItems()
    wipe(chosen)
    if win then win.search:SetText("") end
    if win then win:Hide() end
    ns.DrawMailItemsTab(false)
end

-- The tab on the side of the mail window, partly behind it, while the inbox is open and the list is not
local function BuildTab()
    tab = CreateFrame("Button", nil, UIParent)
    ns.mailItemsTab = tab
    tab:SetSize(ns.TAB_W, ns.TAB_H)
    tab:SetPoint("TOPLEFT", MailFrame, "TOPRIGHT", -ns.TUCK, -30)
    -- behind the mail window, so the edge of the tab is hidden by it
    tab:SetFrameStrata("LOW")
    local hover = tab:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    local art
    if ns.HasAtlas("common-sidetab") and ns.HasAtlas("common-sidetab-hover") then
        art = tab:CreateTexture(nil, "BACKGROUND")
        art:SetAllPoints()
        art:SetAtlas("common-sidetab")
        hover:SetAtlas("common-sidetab-hover")
    end
    local flat, edge = ns.FillColor(tab, 0.09, 0.07, 0.05, 1), ns.Border(tab, 0.25)
    local shine = ns.FillColor(tab, 1, 1, 1, 0.08, "HIGHLIGHT")
    local icon = tab:CreateTexture(nil, "ARTWORK")
    icon:SetTexture("Interface\\AddOns\\Postmann\\Media\\Letter")
    icon:SetSize(26, 26)
    ns.Skin(function(game)
        local useArt = game and art ~= nil
        if art then art:SetShown(useArt) end
        hover:SetShown(useArt)
        flat:SetShown(not useArt)
        shine:SetShown(not useArt)
        edge(not useArt)
        icon:ClearAllPoints()
        -- in the middle of what is seen; the game's art has some empty space on the right
        icon:SetPoint("CENTER", useArt and 0.75 or ns.TUCK / 2, 0)
    end)
    tab:SetScript("OnClick", function()
        GameTooltip:Hide()
        ns.ToggleMailItems()
    end)
    ns.Tip(tab, "Items in the mail", "Every item in your mail in one list. Take all of an item, or as many as you want.")
end

-- shown: the inbox is open
local inboxOpen
function ns.DrawMailItemsTab(shown)
    if shown ~= nil then inboxOpen = shown end
    if inboxOpen and not tab then BuildTab() end
    if tab then tab:SetShown(inboxOpen and not (win and win:IsShown()) and true or false) end
end
