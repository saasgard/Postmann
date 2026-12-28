-- Postmann - InboxItemsUI.lua
-- Every item in the mail in one list, beside the mail window. Click items to choose them, click the number to
-- type how many, and press Take. Shift-click takes one at once. Opened with a tab on the side of the mail window,
-- like the folded list on Send Mail.

local ADDON, ns = ...

local WIDTH, HEIGHT, PAD, HEAD = 280, 430, 14, 32
local SEARCH = 28                 -- the row with the search box
local ROW, ROWS = 20, 15          -- 15 rows are made; as many as fit are used
local TOP, BOTTOM = HEAD + SEARCH, 69        -- what is above and below the list
local shownRows = ROWS

local win, tab, boxesTab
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
    win.search:SetWidth(WIDTH - 2 * PAD)
    win.search.hint = ns.Text(win.search)
    win.search.hint:SetPoint("LEFT", 7, 0)
    win.search.hint:SetTextColor(ns.GREY, ns.GREY, ns.GREY)
    win.search.hint:SetText("Search")
    win.search:SetScript("OnTextChanged", function(self)
        self.hint:SetShown(self:GetText() == "")
        search = ns.Key(self:GetText())
        offset = 0
        Refresh()
    end)
    win.search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    local inset = ns.BuildInset(win)
    inset:SetPoint("TOPLEFT", PAD, -HEAD - SEARCH)
    inset:SetPoint("BOTTOMRIGHT", -PAD, BOTTOM)
    inset:EnableMouseWheel(true)
    inset:SetScript("OnMouseWheel", function(_, delta)
        offset = offset - delta * 2
        Refresh()
        ns.RetipRows(rows)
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
        ns.TipOn(r, function() return r.row end, function()
            local row = r.row
            ns.TipItem(row.item, function()
                ns.TipText(("%d in %d %s."):format(row.total, row.mails, row.mails == 1 and "mail" or "mails"))
                ns.TipControls({ { "Click", "choose it" }, { "Click the number", "choose how many" }, { "Shift-click", "take it at once" } })
            end)
        end)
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
        ns.TipOn(b, function() return r.row end, function()
            ns.TipTitle("How many to take")
            ns.TipText("Mail gives whole stacks, so you can get a little more.")
            ns.TipControls({ { "Click", "type a number" }, { "Enter", "keep it" } })
        end)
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
    -- under the rows, when there is room for it
    win.note = ns.Text(inset)
    win.note:SetWidth(WIDTH - 2 * PAD - 20)
    win.note:SetWordWrap(true)
    win.note:SetTextColor(ns.GREY, ns.GREY, ns.GREY)
    local width = WIDTH - 2 * PAD
    win.take = ns.Button(win, "Take", function()
        if next(chosen) == nil then return ns.Print("click the items you want first.") end
        local wanted = {}
        for id, n in pairs(chosen) do wanted[id] = n end
        wipe(chosen)
        ns.InboxTakeItems(wanted)
        Refresh()
    end)
    ns.InRow(win.take, 1, 1, PAD, 37, width)
    win.take.Main()
    ns.Tip(win.take, "Take", function()
        local num, total = GetInboxNumItems()
        local waiting = math.max(0, (total or 0) - (num or 0))
        return "Takes the items you chose from your mail, all of them or the number you typed."
            .. (waiting > 0 and (" %d more mails are not in the inbox yet."):format(waiting) or "")
    end)
    win.none = ns.Button(win, "Choose none", function()
        wipe(chosen)
        Refresh()
    end)
    ns.InRow(win.none, 1, 2, PAD, 12, width)
    win.gold = ns.InRow(ns.Button(win, "Take gold", function() ns.InboxTakeGold() end), 2, 2, PAD, 12, width)
    win.gold:SetMotionScriptsWhileDisabled(true)
    ns.Tip(win.gold, "Take gold", function()
        return ("Takes the gold out of your mail, %s, and leaves the items. COD mail is left alone."):format(ns.Coins(ns.MailGoldToTake()))
    end)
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
    win.take.SetOn(n > 0)
    win.none.SetOn(n > 0)
    local gold = ns.MailGoldToTake()
    win.gold:SetEnabled(gold > 0)
    win.gold.SetOn(gold > 0)
    win.note:SetShown(#items <= shownRows - 3)
    win.note:ClearAllPoints()
    win.note:SetPoint("TOPLEFT", 10, -12 - #items * ROW)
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

-- A tab on the side of the mail window, partly behind it, while the inbox is open and the list is not
local function SideTab(y, picture, onClick, title, body)
    local tab = CreateFrame("Button", nil, UIParent)
    tab:SetSize(ns.TAB_W, ns.TAB_H)
    tab:SetPoint("TOPLEFT", MailFrame, "TOPRIGHT", -ns.TUCK, y)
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
    icon:SetTexture(picture)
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
        ns.HideTip()
        onClick()
    end)
    ns.Tip(tab, title, body)
    return tab
end

local function BuildTabs()
    tab = SideTab(-30, "Interface\\AddOns\\Postmann\\Media\\Letter", function() ns.ToggleMailItems() end,
        "Items in the mail", "Every item in your mail in one list. Take all of an item, or as many as you want.")
    ns.mailItemsTab = tab
    boxesTab = SideTab(-34 - ns.TAB_H, "Interface\\AddOns\\Postmann\\Media\\Mailbag", function() ns.ToggleMailboxes() end,
        "All mailboxes", "The mail of all your characters, from the last time each one had its mailbox open.")
    ns.mailboxesTab = boxesTab
end

-- shown: the inbox is open
local inboxOpen
function ns.DrawMailItemsTab(shown)
    if shown ~= nil then inboxOpen = shown end
    if inboxOpen and not tab then BuildTabs() end
    if not tab then return end
    -- the list covers the place of both
    local show = inboxOpen and not (win and win:IsShown()) and true or false
    tab:SetShown(show)
    boxesTab:SetShown(show)
end
