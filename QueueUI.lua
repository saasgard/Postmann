-- Postmann - QueueUI.lua
-- The queue window (/pm queue): names on the left, what is queued for the chosen one on the right.

local ADDON, ns = ...

local WIDTH, HEIGHT, PAD, HEAD = 500, 420, 14, 32
local LEFT_W, ROW, LEFT_ROWS, RIGHT_ROWS = 200, 20, 16, 15
local LEFT_ROOM = 336               -- for the names

local win
local chosen                      -- a name
local leftOffset, rightOffset = 0, 0
local confirm
local editing                     -- the itemID whose amount is being typed
local left, right = {}, {}
ns.queueNames, ns.queueItems = left, right

local Refresh, ItemList

-- The name that clicks in the bags are queued for; "" when none is chosen; nil when the window is closed
function ns.QueueTarget()
    if win and win:IsShown() then return chosen or "" end
end

local function Choose(name)
    chosen, rightOffset, confirm, editing = name, 0, nil, nil
end

function ns.BagClickToQueue(what, itemID, link)
    if not chosen then return ns.Print("choose a name in the queue first.") end
    if ns.IsNever(itemID) then
        return ns.Print(("%s is on your never-mail list. %s takes it off."):format(link, ns.ClickFor("never").label))
    end
    local kind = what == "kind" and ns.KindOf(itemID)
    if kind then
        local n = ns.QueueKind(chosen, kind)
        ns.Print(("%d %s queued for %s."):format(n, n == 1 and "item" or "items", chosen))
    elseif not ns.BagItems()[itemID] then
        ns.Print(("%s can't be mailed."):format(link))
    else
        ns.QueueAdd(chosen, itemID, link)
    end
    Refresh()
end

-- An item held from the bags; it stays in your hand, see GroupsUI.lua
local function TakeHeld(name)
    local itemID, link = ns.HeldItem()
    if not itemID then return false end
    if name then Choose(name) end
    -- what you hold is locked in the bags, so it doesn't count as something you can mail just now
    if not chosen then
        ns.Print("choose a name in the queue first.")
    elseif ns.IsNever(itemID) then
        ns.Print("that item is on your never-mail list.")
    elseif ns.QueueAdd(chosen, itemID, link) then
        ns.Print(("%s queued for %s."):format(link or ns.ItemName(itemID), chosen))
    end
    Refresh()
    return true
end

local function List(parent, count, rows, onClick, onWheel)
    for i = 1, count do
        local r = CreateFrame("Button", nil, parent)
        r:SetHeight(ROW)
        r.ShowHead = ns.HeadBand(r)
        r.ShowHead(false)
        r:SetPoint("TOPLEFT", 4, -6 - (i - 1) * ROW)
        r:SetPoint("TOPRIGHT", -4, -6 - (i - 1) * ROW)
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        r.ShowHover = ns.Bar(r, "HIGHLIGHT", 1, 1, 1, 0.1)
        r.ShowChosen = ns.Bar(r, "BACKGROUND", 1, 0.82, 0, 0.18)
        r.ShowChosen(false)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(16, 16)
        r.icon:SetPoint("LEFT", 4, 0)
        r.text = ns.Text(r)
        r.text:SetPoint("LEFT", 5, 0)
        r.text:SetPoint("RIGHT", -38, 0)
        r.count = ns.Text(r, "RIGHT")
        r.count:SetPoint("RIGHT", -5, 0)
        r:SetScript("OnClick", function(self, button)
            if not TakeHeld(self.row and self.row.name) then onClick(self, button) end
        end)
        r:SetScript("OnReceiveDrag", function(self) TakeHeld(self.row and self.row.name) end)
        rows[i] = r
    end
    parent:EnableMouse(true)
    parent:EnableMouseWheel(true)
    parent:SetScript("OnMouseWheel", function(_, delta)
        onWheel(-delta * 2)
        ns.RetipRows(rows)
    end)
    parent:SetScript("OnReceiveDrag", function() TakeHeld() end)
    parent:SetScript("OnMouseUp", function() TakeHeld() end)
end

local function Build()
    win = ns.MakeWindow("PostmannQueue", "Postmann queue", WIDTH, HEIGHT)
    ns.queueWindow = win
    win:SetScript("OnReceiveDrag", function() TakeHeld() end)
    win:SetScript("OnMouseUp", function() TakeHeld() end)

    local l = ns.BuildInset(win)
    l:SetPoint("TOPLEFT", PAD, -HEAD)
    l:SetPoint("BOTTOMLEFT", PAD, 40)
    l:SetWidth(LEFT_W)
    List(l, LEFT_ROWS, left, function(self)
        if not (self.row and self.row.name) then return end
        Choose(self.row.name)
        Refresh()
    end, function(by)
        leftOffset = leftOffset + by
        Refresh()
    end)
    for _, r in ipairs(left) do
        ns.TipOn(r, function() return r.row and r.row.name end, function()
            ns.NameTip(r.row.name, { { "Click", "choose what to queue for it" } })
        end)
    end
    -- another name, kept as a favorite
    win.name = ns.Field(win)
    win.name:SetPoint("BOTTOMLEFT", PAD, 12)
    win.name:SetWidth(LEFT_W)
    win.name.hint = ns.Text(win.name)
    win.name.hint:SetPoint("LEFT", 7, 0)
    win.name.hint:SetTextColor(ns.GREY, ns.GREY, ns.GREY)
    win.name.hint:SetText("Add a name and press Enter")
    win.name:SetScript("OnTextChanged", function(self) self.hint:SetShown(self:GetText() == "") end)
    win.name:SetScript("OnEnterPressed", function(self)
        local name = ns.Known(self:GetText())
        self:SetText("")
        self:ClearFocus()
        if not name or ns.Same(name, ns.me) then return end
        if not ns.IsFavorite(name) then ns.ToggleFavorite(name) end
        Choose(name)
        Refresh()
        ns.RefreshAll()
    end)

    local x = PAD + LEFT_W + 8
    local r = ns.BuildInset(win)
    r:SetPoint("TOPLEFT", x, -HEAD)
    r:SetPoint("BOTTOMRIGHT", -PAD, 72)
    local function Remove(self, button)
        if button ~= "RightButton" or not (self.row and self.row.item) then return end
        ns.QueueRemove(chosen, self.row.item)
        ns.HideTip()
        Refresh()
        ns.RefreshPanel()
    end
    List(r, RIGHT_ROWS, right, Remove, function(by)
        rightOffset = rightOffset + by
        Refresh()
    end)
    for _, row in ipairs(right) do
        ns.TipOn(row, function() return row.row and row.row.item end, function()
            ns.TipItem(row.row.item, function()
                ns.TipControls({ { "Click the number", "send only some of it" }, { "Right-click", "take it out of the queue" } })
            end)
        end)
    end

    -- the amount: a click on the number lets you type how many to send
    win.amount = ns.Field(r)
    win.amount:SetSize(54, ROW)
    win.amount:SetNumeric(true)
    win.amount:SetMaxLetters(6)
    win.amount:Hide()
    local function Done(self, keep)
        local id = editing
        editing = nil
        self:Hide()
        if keep and id and chosen then
            ns.QueueSetCount(chosen, id, self:GetText())
            ns.RefreshPanel()
        end
        Refresh()
    end
    win.amount:SetScript("OnEnterPressed", function(self) Done(self, true) end)
    win.amount:SetScript("OnEscapePressed", function(self) Done(self, false) end)
    win.amount:SetScript("OnEditFocusLost", function(self) if editing then Done(self, true) end end)
    for _, row in ipairs(right) do
        local b = CreateFrame("Button", nil, row)
        b:SetPoint("TOPRIGHT")
        b:SetPoint("BOTTOMRIGHT")
        b:SetWidth(40)
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        b:SetScript("OnClick", function(_, button)
            if not (row.row and row.row.item) then return end
            if button == "RightButton" then return Remove(row, button) end
            editing = row.row.item
            local q = ns.QueueFor(chosen)
            local have = ns.BagItems()[editing]
            win.amount:SetText(tostring(ns.QueueCount(q, editing) or have and have.total or ""))
            Refresh()
            win.amount:SetFocus()
            win.amount:HighlightText()
        end)
        ns.TipOn(b, function() return row.row and row.row.item end, function()
            ns.TipTitle("How many to send")
            ns.TipText("Empty or 0 sends all of it.")
            ns.TipControls({ { "Click", "type a number" }, { "Enter", "keep it" } })
        end)
        row.amount = b
    end
    win.help = ns.Text(r)
    win.help:SetWidth(WIDTH - x - PAD - 20)
    win.help:SetWordWrap(true)
    win.help:SetTextColor(ns.GREY, ns.GREY, ns.GREY)

    local width = WIDTH - x - PAD
    win.fromGroups = ns.InRow(ns.Button(win, "From groups", function()
        if not chosen then return ns.Print("choose a name in the queue first.") end
        local n, groups = ns.QueueGroups(chosen)
        if groups == 0 then
            ns.Print(("no groups are ticked for %s. /pm has the names and their groups."):format(chosen))
        else
            ns.Print(("%d %s queued for %s."):format(n, n == 1 and "item" or "items", chosen))
        end
        Refresh()
        ns.RefreshPanel()
    end), 1, 2, x, 12, width)
    ns.Tip(win.fromGroups, "From groups", "Queues everything in your bags that is in the groups ticked for this name.")
    win.clear = ns.InRow(ns.Button(win, "Clear", function()
        if not chosen or #ItemList() == 0 then return ns.Print("there is nothing to clear.") end
        if confirm ~= chosen then
            local asked = chosen
            confirm = asked
            C_Timer.After(3, function()
                if confirm == asked then
                    confirm = nil
                    Refresh()
                end
            end)
        else
            ns.QueueClear(chosen)
            confirm = nil
        end
        Refresh()
        ns.RefreshPanel()
    end), 2, 2, x, 12, width)
    win.post = ns.InRow(ns.Button(win, "Post", function() ns.PostQueue() end), 1, 1, x, 40, width)
    win.post.Main()
    ns.Tip(win.post, "Post", "At a mailbox with Send Mail open: fills the mail from the queue. You press Send for each mail.")
end

local function NameList(found)
    local list, seen = {}, {}
    for _, row in ipairs(ns.Rows()) do
        list[#list + 1] = row
        if row.name then seen[ns.Key(row.name)] = true end
    end
    local other
    for _, q in ipairs(ns.Queues()) do
        if not seen[ns.Key(q.name)] then
            if not other then list[#list + 1] = { header = "Others" } end
            other = true
            list[#list + 1] = { name = q.name }
        end
    end
    for _, row in ipairs(list) do
        local q = row.name and ns.QueueFor(row.name)
        row.stacks = q and ns.QueueStacks(q, found) or 0
        row.queued = q ~= nil
    end
    return list
end

function ItemList()
    local q = chosen and ns.QueueFor(chosen)
    local list = {}
    for id, saved in pairs(q and q.items or {}) do
        local name, known = ns.ItemName(id, saved)
        list[#list + 1] = { item = id, text = name, known = known }
    end
    table.sort(list, function(a, b)
        if a.text ~= b.text then return a.text < b.text end
        return a.item < b.item
    end)
    return list
end

function Refresh()
    if not (win and win:IsShown()) then return end
    local found = ns.BagItems()
    local names = NameList(found)
    leftOffset = ns.LayRows(left, names, leftOffset, LEFT_ROOM, 6)
    for _, r in ipairs(left) do
        local row = r.row
        r.icon:Hide()
        if row then
            r.ShowHead(row.header ~= nil)
            r.text:SetText(row.header or ns.Short(row.name))
            r.ShowHover(not row.header)
            r.ShowChosen(row.name ~= nil and ns.Same(row.name, chosen))
            -- green: stacks in the bags; 0 when something is queued but not here
            r.count:SetText(row.queued and row.stacks or "")
            if row.stacks > 0 then r.count:SetTextColor(0.4, 0.9, 0.4) else r.count:SetTextColor(ns.GREY, ns.GREY, ns.GREY) end
            local color = row.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[row.class]
            if row.header then
                r.text:SetTextColor(1, 0.82, 0)
            elseif color then
                r.text:SetTextColor(color.r, color.g, color.b)
            else
                r.text:SetTextColor(1, 1, 1)
            end
        end
    end

    local items = ItemList()
    local shownEdit
    rightOffset = math.max(0, math.min(rightOffset, #items - RIGHT_ROWS))
    for i, r in ipairs(right) do
        local row = items[i + rightOffset]
        r.row = row
        r:SetShown(row ~= nil)
        if row then
            local icon = C_Item.GetItemIconByID and C_Item.GetItemIconByID(row.item)
            r.icon:SetShown(icon ~= nil)
            if icon then r.icon:SetTexture(icon) end
            r.text:SetPoint("LEFT", 24, 0)
            r.text:SetText(row.text)
            local have = found[row.item]
            local v = have and 1 or ns.GREY
            r.text:SetTextColor(v, v, v)
            -- gold: only this many are sent
            local want = ns.QueueCount(ns.QueueFor(chosen), row.item)
            if want then
                r.count:SetText(want)
                if have then r.count:SetTextColor(1, 0.82, 0) else r.count:SetTextColor(ns.GREY, ns.GREY, ns.GREY) end
            else
                r.count:SetText(have and have.total or "")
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
    local room = #items <= RIGHT_ROWS - 5
    win.help:SetShown(room)
    if room then
        win.help:ClearAllPoints()
        win.help:SetPoint("TOPLEFT", 10, -12 - #items * ROW)
        win.help:SetText(not chosen and "Choose a name on the left."
            or ("%s on an item in your bags queues all of it, %s its whole category. You can drag items here too. At a mailbox, Post fills the mail, and items leave the queue when they are sent.")
                :format(ns.ClickFor("item").label, ns.ClickFor("kind").label))
    end
    win.title:SetText(ns.HeldItem() and "Put the item back in your bags" or chosen and "Queue for " .. chosen or "Postmann queue")
    win.post.SetOn(ns.QueueTotal(found) > 0)
    win.fromGroups.SetOn(chosen ~= nil)
    win.clear.SetOn(#items > 0)
    win.clear.text:SetText(confirm ~= nil and confirm == chosen and "Really?" or "Clear")
end
ns.RefreshQueue = function() Refresh() end

function ns.ToggleQueue()
    if not win then Build() end
    if win:IsShown() then return win:Hide() end
    -- the same clicks in the bags can't mean two things
    if ns.groupsWindow then ns.groupsWindow:Hide() end
    if not chosen then
        local q = ns.Queues()[1]
        chosen = ns.OnSendTab() and ns.Recipient() or q and q.name
    end
    confirm = nil
    win:Show()
    Refresh()
end
