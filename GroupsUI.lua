-- Postmann - GroupsUI.lua
-- The window where you make groups: names on the left, what is in the chosen one on the right, import and export.

local ADDON, ns = ...

local WIDTH, HEIGHT, ROW = 540, 440, 20
local LEFT_W, LEFT_ROWS, RIGHT_ROWS = 204, 16, 13
local PAD, HEAD = 14, 32

local win
local chosen                      -- the group's id
local mode = "items"              -- items, import, export
local leftOffset, rightOffset = 0, 0
local asked = {}                  -- items whose name was asked for
local picked = {}                 -- [itemID] = true: the selected lines
local anchor                      -- the line a Shift-click goes from
local lines, bags = {}, {}        -- what is shown now
local confirm                     -- Delete was pressed once
local left, right = {}, {}
ns.groupRows, ns.itemRows = left, right

local Refresh

local function Chosen() return chosen and ns.Group(chosen) or nil end

-- The group that clicks in the bags go to, while the window is open
function ns.EditedGroup()
    if win and win:IsShown() then return Chosen() end
end

function ns.BagClickToGroup(what, itemID, link)
    local g = ns.EditedGroup()
    if not g then return end
    local kind = what == "kind" and ns.KindOf(itemID)
    if kind then
        local n = ns.Change("adding a category", function()
            local added = ns.AddKind(g, kind)
            return added > 0 and added
        end) or 0
        ns.Print(("%d %s of %s added to %s."):format(n, n == 1 and "item" or "items", ns.KindName(kind), ns.GroupPath(g)))
    else
        ns.Change("adding an item", function() return ns.AddToGroup(g, itemID, link) end)
    end
    mode = "items"
    Refresh()
end

---------------------------------------------------------------------------
-- Drag and drop
---------------------------------------------------------------------------
-- An item from the bags, held on the cursor. It is only read: if an addon changes the cursor, the action bars
-- run their code as the addon's, and in combat the game then blocks them. So it stays in your hand.
local function Held()
    local what, itemID, link = GetCursorInfo()
    if what ~= "item" or ns.IsSecret(itemID) or type(itemID) ~= "number" then return nil end
    return itemID, not ns.IsSecret(link) and type(link) == "string" and link or nil
end

ns.HeldItem = Held

-- Returns true when something was held, so a click does nothing else
local function TakeHeld(g)
    local itemID, link = Held()
    if not itemID then return false end
    g = g or Chosen()
    if not g then
        ns.Print("make a group first.")
        return true
    end
    local name = link or ns.ItemName(itemID)
    if ns.Change("adding an item", function() return ns.AddToGroup(g, itemID, link) end) then
        ns.Print(("%s added to %s."):format(name, ns.GroupPath(g)))
    else
        ns.Print(("%s is already in %s."):format(name, ns.GroupPath(g)))
    end
    mode = "items"
    Refresh()
    return true
end

-- An item dragged inside the window: a label of our own follows the mouse. The mouse is watched directly
-- and not with the game's drag scripts, which a player reported don't work with Ctrl held.
local START = 5                   -- pixels the mouse has to move before it is a drag
local ghost
local press                       -- { line =, from = group, x =, y = }: the button went down on a line,
                                  -- or { group =, x =, y = } on a group
local listBack                    -- the area the groups are listed in
local drag                        -- the same, once it has moved

local function CopyHeld() return (IsControlKeyDown() or IsShiftKeyDown()) and true or false end

local function RowUnderMouse()
    for _, r in ipairs(left) do
        if r.group and r:IsShown() and r:IsMouseOver() then return r end
    end
end

local function DragStart()
    drag = press
    GameTooltip:Hide()
    ghost.text:Show()
    if drag.group then
        ghost.icon:Hide()
        drag.text = drag.group.name
        return
    end
    local icon = C_Item.GetItemIconByID and C_Item.GetItemIconByID(drag.line.item)
    if icon then ghost.icon:SetTexture(icon) end
    ghost.icon:SetShown(icon ~= nil)
    -- a selected line takes the whole selection with it
    drag.items = {}
    if picked[drag.line.item] then
        for id in pairs(picked) do drag.items[#drag.items + 1] = id end
    else
        drag.items[1] = drag.line.item
    end
    drag.text = #drag.items == 1 and drag.line.text or #drag.items .. " items"
end

-- Where a dragged group would go: true and the group it goes under (nil: on its own)
local function GroupTarget(g)
    local row = RowUnderMouse()
    if row then
        local to = row.group.parent and ns.Group(row.group.parent) or row.group
        if to == g or g.parent == to.id then return false end
        return true, to
    end
    if g.parent and listBack and listBack:IsMouseOver() then return true, nil end
    return false
end

local function DragMove()
    local over = RowUnderMouse()
    local to = over and over.group
    local what = ""
    if drag.group then
        local go, under = GroupTarget(drag.group)
        if go then what = under and "Put under " .. under.name .. ": " or "Out on its own: " end
        to = go and under or nil
    elseif to and to ~= drag.from then
        what = (CopyHeld() and "Copy to " or "Move to ") .. ns.GroupPath(to) .. ": "
    end
    ghost.text:SetText(what .. drag.text)
    for _, r in ipairs(left) do
        r.ShowChosen(r.group ~= nil and (r.group == to or (not to and r.group.id == chosen)))
    end
end

local function DragCancel()
    press, drag = nil, nil
    if ghost then ghost:Hide() end
end

-- A click without moving: choose one, Ctrl adds or takes away, Shift takes all in between
local function Pick(line)
    local id = line.item
    if IsShiftKeyDown() and anchor then
        local from, to
        for i, l in ipairs(lines) do
            if l.item == anchor then from = i end
            if l.item == id then to = i end
        end
        if from and to then
            wipe(picked)
            for i = math.min(from, to), math.max(from, to) do picked[lines[i].item] = true end
            return
        end
    end
    if IsControlKeyDown() then
        picked[id] = not picked[id] or nil
    else
        wipe(picked)
        picked[id] = true
    end
    anchor = id
end

local function PutUnder(g, under)
    local why
    local done = ns.Change("moving a group", function()
        local ok, reason = ns.PutUnder(g, under)
        why = reason
        return ok
    end)
    if why then ns.Print(why) end
    if done then ns.Print(under and ("%s is under %s now."):format(g.name, under.name) or ("%s is on its own now."):format(g.name)) end
end

local function DragDrop()
    local p, d = press, drag
    DragCancel()
    if not d then
        if p and p.line then Pick(p.line) end
        return Refresh()
    end
    if d.group then
        local go, under = GroupTarget(d.group)
        if go then PutUnder(d.group, under) end
        return Refresh()
    end
    local row = RowUnderMouse()
    local to, copy = row and row.group, CopyHeld()
    if to and to ~= d.from then
        local there = 0
        for _, id in ipairs(d.items) do
            if to.items[id] then there = there + 1 end
        end
        ns.Change(copy and "copying" or "moving", function()
            local any = false
            for _, id in ipairs(d.items) do
                local was = to.items[id] ~= nil
                if ns.MoveItem(d.from, to, id, copy) and not (copy and was) then any = true end
            end
            return any
        end)
        if copy and there == #d.items then
            ns.Print(("%s is already in %s."):format(d.text, ns.GroupPath(to)))
        else
            ns.Print(("%s %s %s."):format(d.text, copy and "copied to" or "moved to", ns.GroupPath(to)))
        end
        wipe(picked)
    end
    Refresh()
end

local function Press(line, group)
    local g = Chosen()
    if not (group or (line and g)) or Held() then return end
    if not ghost then
        ghost = CreateFrame("Frame", nil, UIParent)
        ns.ghost = ghost
        ghost:SetSize(200, 20)
        ghost:SetFrameStrata("TOOLTIP")
        ghost.icon = ghost:CreateTexture(nil, "ARTWORK")
        ghost.icon:SetSize(20, 20)
        ghost.icon:SetPoint("LEFT")
        ghost.text = ns.Text(ghost)
        ghost.text:SetPoint("LEFT", 24, 0)
        ghost:SetScript("OnUpdate", function(self)
            if not press then return self:Hide() end
            if not IsMouseButtonDown("LeftButton") then return DragDrop() end
            local x, y = GetCursorPosition()
            if not drag and (math.abs(x - press.x) > START or math.abs(y - press.y) > START) then DragStart() end
            if not drag then return end
            local s = self:GetEffectiveScale()
            self:ClearAllPoints()
            self:SetPoint("LEFT", UIParent, "BOTTOMLEFT", x / s + 14, y / s - 6)
            DragMove()
        end)
    end
    local x, y = GetCursorPosition()
    press, drag = { line = line, from = g, group = group, x = x, y = y }, nil
    ghost.icon:Hide()
    ghost.text:Hide()
    ghost:Show()
end

---------------------------------------------------------------------------
-- Pieces
---------------------------------------------------------------------------
local function Field(parent)
    local e = CreateFrame("EditBox", nil, parent)
    e:SetAutoFocus(false)
    e:SetFontObject(GameFontHighlightSmall)
    e:SetTextInsets(6, 6, 0, 0)
    e:SetHeight(22)
    ns.FillColor(e, 0, 0, 0, 0.5)
    ns.Border(e, 0.25)
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    return e
end

ns.Field = Field

local function List(parent, count, rows, onClick, onWheel)
    for i = 1, count do
        local r = CreateFrame("Button", nil, parent)
        r:SetHeight(ROW)
        r:SetPoint("TOPLEFT", 4, -6 - (i - 1) * ROW)
        r:SetPoint("TOPRIGHT", -4, -6 - (i - 1) * ROW)
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        ns.Bar(r, "HIGHLIGHT", 1, 1, 1, 0.1)
        r.ShowChosen = ns.Bar(r, "BACKGROUND", 1, 0.82, 0, 0.18)
        r.ShowChosen(false)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(16, 16)
        r.icon:SetPoint("LEFT", 4, 0)
        r.text = ns.Text(r)
        r.text:SetPoint("RIGHT", -40, 0)
        r.count = ns.Text(r, "RIGHT")
        r.count:SetPoint("RIGHT", -5, 0)
        r:SetScript("OnClick", function(self, button)
            if not TakeHeld(self.group) then onClick(self, button) end
        end)
        r:SetScript("OnReceiveDrag", function(self) TakeHeld(self.group) end)
        rows[i] = r
    end
    parent:EnableMouseWheel(true)
    parent:SetScript("OnMouseWheel", function(_, delta) onWheel(-delta * 2) end)
    parent:EnableMouse(true)
    parent:SetScript("OnReceiveDrag", function() TakeHeld() end)
    parent:SetScript("OnMouseUp", function() TakeHeld() end)
end

-- The text box for import and export
local function BuildBox(parent)
    local scroll = CreateFrame("ScrollFrame", nil, parent)
    scroll:SetPoint("TOPLEFT", 8, -8)
    scroll:SetPoint("BOTTOMRIGHT", -8, 8)
    scroll:EnableMouse(true)
    scroll:EnableMouseWheel(true)
    local e = CreateFrame("EditBox", nil, scroll)
    e:SetMultiLine(true)
    e:SetMaxLetters(0)
    e:SetAutoFocus(false)
    e:SetFontObject(GameFontHighlightSmall)
    e:SetWidth(WIDTH - LEFT_W - 3 * PAD - 20)
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    e:SetScript("OnTextChanged", function(_, byUser)
        if mode == "export" and byUser then
            win.ShowExport()
        elseif mode == "import" then
            win.ShowFound()
        end
    end)
    e:SetScript("OnCursorChanged", function(_, _, y, _, height)
        local top, view = scroll:GetVerticalScroll(), scroll:GetHeight()
        if -y < top then
            scroll:SetVerticalScroll(-y)
        elseif -y + height > top + view then
            scroll:SetVerticalScroll(-y + height - view)
        end
    end)
    scroll:SetScrollChild(e)
    scroll:SetScript("OnMouseDown", function() e:SetFocus() end)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local max = math.max(0, e:GetHeight() - self:GetHeight())
        self:SetVerticalScroll(math.max(0, math.min(max, self:GetVerticalScroll() - delta * 30)))
    end)
    win.scroll, win.box = scroll, e
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
local function Choose(id)
    -- a click on a button does not take the cursor out of a field: typing on would rename the next group
    win.name:ClearFocus()
    chosen, rightOffset, mode, confirm = id, 0, "items", nil
    wipe(picked)
    anchor = nil
    win.search:SetText("")
end

local function SaveName()
    local g = Chosen()
    if g then ns.RenameGroup(g, win.name:GetText()) end
end

local function AddFromField()
    local g = Chosen()
    if not g then return end
    local r = ns.ReadItems(win.id:GetText())
    if r.found == 0 then return ns.Print("no item with that ID.") end
    ns.Change("adding items", function() return ns.ImportInto(g, r) > 0 end)
    win.id:SetText("")
    Refresh()
end

local function Import(new)
    local r = ns.ReadItems(win.box:GetText())
    if r.found == 0 then return ns.Print("found no item IDs in the text.") end
    local g = Chosen()
    local n = 0
    ns.Change("an import", function()
        if new or not g then
            g = ns.NewGroup(r.name or "Imported")
            new = true
        end
        n = ns.ImportInto(g, r)
        return new or n > 0
    end)
    if new then Choose(g.id) end
    ns.Print(("%d added to %s."):format(n, ns.GroupPath(g)))
    mode = "items"
    Refresh()
end

local function Delete()
    local g = Chosen()
    if not g then return end
    if confirm ~= g.id then
        confirm = g.id
        C_Timer.After(3, function()
            if confirm == g.id then
                confirm = nil
                Refresh()
            end
        end)
    else
        local parent = g.parent
        local n = ns.Change("deleting " .. g.name, function() return ns.DeleteGroup(g.id) end)
        if n > 1 then
            ns.Print(("%s and %d %s deleted. Undo brings them back."):format(g.name, n - 1, n == 2 and "subgroup" or "subgroups"))
        end
        local first = parent and ns.Group(parent) or ns.Groups()[1]
        Choose(first and first.id)
    end
    Refresh()
end

local function Build()
    win = CreateFrame("Frame", "PostmannGroups", UIParent)
    ns.groupsWindow = win
    ns.CloseOnEsc("PostmannGroups")
    win:Hide()
    win:SetSize(WIDTH, HEIGHT)
    win:SetPoint("CENTER")
    win:SetFrameStrata("DIALOG")
    win:SetToplevel(true)
    win:SetClampedToScreen(true)
    win:EnableMouse(true)
    win:SetMovable(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", function(self) self:StartMoving() end)
    win:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        self:SetUserPlaced(false)
    end)
    win:SetScript("OnReceiveDrag", function() TakeHeld() end)
    win:SetScript("OnMouseUp", function() TakeHeld() end)
    win:SetScript("OnHide", function()
        confirm = nil
        DragCancel()
        ns.RefreshPanel()
    end)
    ns.BuildBack(win)
    local top = CreateFrame("Frame", nil, win)
    top:SetAllPoints()
    top:SetFrameLevel(win:GetFrameLevel() + 30)
    local title = ns.Text(top, "CENTER")
    title:SetFontObject(GameFontNormal)
    win.ShowHand = function()
        title:SetText(Held() and "Put the item back in your bags" or "Postmann groups")
    end
    win.title = title
    win.close = ns.CornerButton(win, function() win:Hide() end)
    win.close:SetFrameLevel(win:GetFrameLevel() + 40)
    ns.Skin(function(game)
        title:ClearAllPoints()
        if game then title:SetPoint("TOP", win, "TOP", 0, -6) else title:SetPoint("TOPLEFT", win, "TOPLEFT", 10, -7) end
        win.DrawBack(false)
        win.close.Draw("RedButton-Exit", "x")
    end)

    -- left: the groups
    local l = ns.BuildInset(win)
    l:SetPoint("TOPLEFT", PAD, -HEAD)
    l:SetPoint("BOTTOMLEFT", PAD, 40)
    l:SetWidth(LEFT_W)
    listBack = l
    ns.groupList = l
    List(l, LEFT_ROWS, left, function(self, button)
        local g = self.group
        if not g then return end
        if button == "RightButton" and g.parent then
            PutUnder(g, nil)
        else
            Choose(g.id)
        end
        Refresh()
    end, function(by)
        leftOffset = leftOffset + by
        Refresh()
    end)
    for _, row in ipairs(left) do
        row:SetScript("OnMouseDown", function(self, button)
            if button == "LeftButton" and self.group then Press(nil, self.group) end
        end)
        row:SetScript("OnEnter", function(self)
            local g = self.group
            if not g or drag then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(ns.GroupPath(g), 1, 1, 1)
            GameTooltip:AddLine(g.parent and "Drag it to another group to put it there. Right-click to make it a group of its own."
                or "Drag it to another group to make it a subgroup of that one.", 0.6, 0.6, 0.6, true)
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        row.fold = ns.FoldButton(row, function()
            local g = row.group
            if not g then return end
            ns.Fold(g)
            -- a hidden group can't stay the chosen one
            local now = Chosen()
            if g.folded and now and now.parent == g.id then Choose(g.id) end
            Refresh()
        end)
    end
    win.noGroups = ns.Text(l)
    win.noGroups:SetPoint("TOPLEFT", 10, -12)
    win.noGroups:SetWidth(LEFT_W - 20)
    win.noGroups:SetWordWrap(true)
    win.noGroups:SetTextColor(0.6, 0.6, 0.6)
    win.noGroups:SetText("No groups yet. Press New.")
    win.new = ns.Button(win, "New", function()
        Choose(ns.Change("a new group", function() return ns.NewGroup() end).id)
        Refresh()
        win.name:SetFocus()
        win.name:HighlightText()
    end)
    win.new:SetPoint("BOTTOMLEFT", PAD, 12)
    win.new:SetWidth(LEFT_W / 3 - 2)
    win.newSub = ns.Button(win, "New sub", function()
        local g = Chosen()
        if not g then return end
        Choose(ns.Change("a new subgroup", function() return ns.NewGroup(nil, g) end).id)
        Refresh()
        win.name:SetFocus()
        win.name:HighlightText()
    end)
    win.newSub:SetPoint("BOTTOMLEFT", PAD + LEFT_W / 3, 12)
    win.newSub:SetWidth(LEFT_W / 3 - 2)
    ns.Tip(win.newSub, "New subgroup", "Makes a group under the chosen one, for example Leather under Leatherworking.")
    win.delete = ns.Button(win, "Delete", Delete)
    win.delete:SetPoint("BOTTOMLEFT", PAD + 2 * LEFT_W / 3, 12)
    win.delete:SetWidth(LEFT_W / 3)

    -- right: the chosen one
    local x = PAD + LEFT_W + 8
    win.label = ns.Text(win)
    win.label:SetPoint("TOPLEFT", x + 2, -HEAD - 5)
    win.label:SetText("Name")
    win.name = Field(win)
    win.name:SetPoint("TOPLEFT", x + 40, -HEAD)
    win.name:SetPoint("TOPRIGHT", -PAD, -HEAD)
    win.name:SetMaxLetters(40)
    win.name:SetScript("OnTextChanged", function(_, byUser)
        if not byUser then return end
        SaveName()
        Refresh(true)
    end)
    win.name:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    win.name:SetScript("OnEditFocusLost", function() Refresh() end)

    win.search = Field(win)
    win.search:SetPoint("TOPLEFT", x, -HEAD - 27)
    win.search:SetPoint("TOPRIGHT", -PAD, -HEAD - 27)
    win.search.hint = ns.Text(win.search)
    win.search.hint:SetPoint("LEFT", 7, 0)
    win.search.hint:SetTextColor(0.5, 0.5, 0.5)
    win.search.hint:SetText("Search in this group")
    win.search:SetScript("OnTextChanged", function(self, byUser)
        self.hint:SetShown(self:GetText() == "")
        if not byUser then return end
        rightOffset = 0
        wipe(picked)
        Refresh(true)
    end)
    win.search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)

    local r = ns.BuildInset(win)
    win.inset = r
    r:SetPoint("TOPLEFT", x, -HEAD - 54)
    r:SetPoint("BOTTOMRIGHT", -PAD, 68)
    win.items = CreateFrame("Frame", nil, r)
    win.items:SetAllPoints()
    List(win.items, RIGHT_ROWS, right, function(self, button)
        local g = Chosen()
        if button ~= "RightButton" or not g or not self.line then return end
        local id = self.line.item
        ns.Change("removing", function()
            if picked[id] then
                for one in pairs(picked) do ns.RemoveFromGroup(g, one) end
            else
                ns.RemoveFromGroup(g, id)
            end
            return true
        end)
        wipe(picked)
        GameTooltip:Hide()
        Refresh()
    end, function(by)
        rightOffset = rightOffset + by
        Refresh()
    end)
    for _, row in ipairs(right) do
        row:SetScript("OnMouseDown", function(self, button)
            if button == "LeftButton" then Press(self.line) end
        end)
        row:SetScript("OnEnter", function(self)
            if not self.line or drag then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetHyperlink("item:" .. self.line.item)
            local also = ns.AlsoIn(self.line.item, Chosen())
            if #also > 0 then GameTooltip:AddLine("Also in: " .. table.concat(also, ", "), 1, 0.82, 0, true) end
            GameTooltip:AddLine("Drag to another group to move it, hold Ctrl or Shift to copy it. Right-click to take it out. Ctrl-click or Shift-click to select several.", 0.6, 0.6, 0.6, true)
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    win.help = ns.Text(win.items)
    win.help:SetWidth(WIDTH - LEFT_W - 3 * PAD - 24)
    win.help:SetWordWrap(true)
    win.help:SetTextColor(0.6, 0.6, 0.6)
    BuildBox(r)

    -- under it: one line for each mode, then the buttons
    win.id = Field(win)
    win.id:SetPoint("BOTTOMLEFT", x, 40)
    win.id:SetPoint("BOTTOMRIGHT", -PAD - 70, 40)
    win.id:SetScript("OnEnterPressed", AddFromField)
    win.add = ns.Button(win, "Add ID", AddFromField)
    win.add:SetPoint("BOTTOMRIGHT", -PAD, 40)
    win.add:SetWidth(66)
    ns.Tip(win.id, "Item ID", "One or more item IDs, or a Wowhead link. Press Enter to add them.")
    win.status = ns.Text(win)
    win.status:SetPoint("BOTTOMLEFT", x + 2, 45)
    win.status:SetPoint("BOTTOMRIGHT", -PAD, 45)

    local third = (WIDTH - x - PAD) / 3
    local function Bottom(i, label, onClick)
        local b = ns.Button(win, label, onClick)
        b:SetPoint("BOTTOMLEFT", x + (i - 1) * third, 12)
        b:SetWidth(third - 2)
        return b
    end
    win.import = Bottom(1, "Import", function()
        mode = "import"
        win.box:SetText("")
        Refresh()
        win.box:SetFocus()
    end)
    win.export = Bottom(2, "Export", function()
        if not Chosen() then return end
        mode = "export"
        Refresh()
        win.ShowExport()
    end)
    win.toGroup = Bottom(1, "Add to group", function() Import(false) end)
    win.toNew = Bottom(2, "As new group", function() Import(true) end)
    win.back = Bottom(3, "Back", function()
        mode = "items"
        Refresh()
    end)

    win.undo = Bottom(3, "Undo", function()
        local label = ns.Undo()
        if not label then return end
        ns.Print(("undid %s."):format(label))
        wipe(picked)
        if not Chosen() then
            local first = ns.Groups()[1]
            Choose(first and first.id)
        end
        Refresh()
    end)
    win.undo:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Undo", 1, 1, 1)
        GameTooltip:AddLine(ns.CanUndo() and "Undoes " .. ns.CanUndo() .. "." or "Nothing to undo.", nil, nil, nil, true)
        GameTooltip:Show()
    end)
    win.undo:SetScript("OnLeave", function() GameTooltip:Hide() end)

    win.ShowExport = function()
        local g = Chosen()
        if not g then return end
        win.box:SetText(ns.ExportGroup(g))
        win.box:SetFocus()
        win.box:HighlightText()
    end
    win.ShowFound = function()
        local found = ns.ReadItems(win.box:GetText())
        if found.found == 0 and found.unknown == 0 then
            win.status:SetText("Paste item IDs, a list or Wowhead links.")
        else
            local text = ("%d found"):format(found.found)
            if found.unknown > 0 then text = text .. (", %d not items in this game"):format(found.unknown) end
            win.status:SetText(text .. ".")
        end
    end
end

local function RefreshLeft()
    local groups = ns.VisibleGroups()
    local indent = ns.HasSubgroups() and 14 or 0
    leftOffset = math.max(0, math.min(leftOffset, #groups - LEFT_ROWS))
    for i, r in ipairs(left) do
        local g = groups[i + leftOffset]
        r.group = g
        r:SetShown(g ~= nil)
        r.icon:Hide()
        if g then
            local subs = not g.parent and #ns.Subgroups(g) > 0
            r.fold:SetShown(subs)
            r.fold.Draw(g.folded)
            r.text:SetPoint("LEFT", 6 + (g.parent and indent * 2 or indent), 0)
            r.text:SetText(("%s (%d)"):format(g.name, ns.TreeSize(g)))
            local n = ns.GroupStacks(g, bags)
            r.count:SetText(n > 0 and n or "")
            r.ShowChosen(g.id == chosen)
        end
    end
    win.noGroups:SetShown(#groups == 0)
end

local function RefreshRight(g)
    lines = g and ns.GroupLines(g, win.search:GetText()) or {}
    rightOffset = math.max(0, math.min(rightOffset, #lines - RIGHT_ROWS))
    for i, r in ipairs(right) do
        local line = lines[i + rightOffset]
        r.line = line
        r:SetShown(line ~= nil)
        if line then
            local icon = C_Item.GetItemIconByID and C_Item.GetItemIconByID(line.item)
            r.icon:SetShown(icon ~= nil)
            if icon then r.icon:SetTexture(icon) end
            r.text:SetPoint("LEFT", icon and 24 or 6, 0)
            r.text:SetText(line.text)
            -- bright when you have it
            local have = bags[line.item]
            local v = have and 1 or 0.55
            r.text:SetTextColor(v, v, v)
            r.count:SetText(have and have.total or "")
            r.ShowChosen(picked[line.item] == true)
        end
    end
    -- once each: some items never get an answer
    for _, line in ipairs(lines) do
        if not line.known and not asked[line.item] and C_Item.RequestLoadItemDataByID then
            asked[line.item] = true
            C_Item.RequestLoadItemDataByID(line.item)
        end
    end
    local room = #lines <= RIGHT_ROWS - 5
    local searching = ns.Clean(win.search:GetText()) ~= nil
    win.help:SetShown(room)
    if room then
        win.help:ClearAllPoints()
        win.help:SetPoint("TOPLEFT", 10, -12 - #lines * ROW)
        win.help:SetText(searching and #lines == 0 and "Nothing found in this group." or searching and "" or g and ("Drag items here from your bags, or use %s. %s adds every item of the same category. You can also write an item ID below, or press Import.")
            :format(ns.ClickFor("item").label, ns.ClickFor("kind").label)
            or "Make a group with New, or press Import to make one from a list.")
    end
end

function Refresh(keepName)
    if not (win and win:IsShown()) then return end
    local g = Chosen()
    if not g then chosen = nil end
    bags = ns.BagItems()
    RefreshLeft()
    RefreshRight(g)
    if not keepName and not win.name:HasFocus() then win.name:SetText(g and g.name or "") end
    local items = mode == "items"
    win.name:SetShown(g ~= nil)
    win.label:SetShown(g ~= nil)
    win.items:SetShown(items)
    win.scroll:SetShown(not items)
    win.id:SetShown(items and g ~= nil)
    win.add:SetShown(items and g ~= nil)
    win.status:SetShown(not items)
    win.import:SetShown(items)
    win.export:SetShown(items and g ~= nil)
    win.toGroup:SetShown(mode == "import" and g ~= nil)
    win.toNew:SetShown(mode == "import")
    win.back:SetShown(not items)
    win.search:SetShown(items and g ~= nil)
    win.undo:SetShown(items and ns.CanUndo() ~= nil)
    win.ShowHand()
    win.delete:SetShown(g ~= nil)
    win.newSub:SetShown(g ~= nil)
    win.delete.text:SetText(g and confirm == g.id and "Really?" or "Delete")
    if mode == "import" then
        win.ShowFound()
    elseif mode == "export" then
        win.status:SetText("Press Ctrl+C to copy.")
    end
    ns.RefreshPanel()
    ns.RefreshSettings()
end
ns.RefreshGroups = function() Refresh() end

function ns.ToggleGroups()
    if not win then Build() end
    if win:IsShown() then return win:Hide() end
    -- the same clicks in the bags can't mean two things
    if ns.queueWindow then ns.queueWindow:Hide() end
    if not Chosen() then
        local first = ns.Groups()[1]
        Choose(first and first.id)
    end
    mode = "items"
    win:Show()
    Refresh()
end

-- names of items the game has not seen yet arrive later
local waiting
local events = CreateFrame("Frame")
ns.groupEvents = events
pcall(events.RegisterEvent, events, "ITEM_DATA_LOAD_RESULT")
pcall(events.RegisterEvent, events, "CURSOR_CHANGED")
for _, e in ipairs({ "BAG_UPDATE_DELAYED", "MAIL_SEND_INFO_UPDATE" }) do events:RegisterEvent(e) end
events:SetScript("OnEvent", function(_, event)
    if event == "CURSOR_CHANGED" then
        if win and win:IsShown() then win.ShowHand() end
        ns.RefreshQueue()
        return
    end
    if waiting or drag then return end
    waiting = true
    C_Timer.After(0.3, function()
        waiting = nil
        if drag then return end
        ns.RefreshQueue()
        -- the window refreshes the panel too
        if win and win:IsShown() then Refresh(true) else ns.RefreshPanel() end
    end)
end)
