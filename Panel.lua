-- Postmann - Panel.lua
-- The list beside the mail window, with a page of groups, in two looks (switched live):
--   game   - the mail window's own metal frame, stone and red buttons
--   modern - flat and dark
-- Only own frames with the game's textures: none of its popups, menus or widget templates, and nothing is added
-- inside the mail window (keeps the controller interface free of taint).

local ADDON, ns = ...

local WIDTH, HEIGHT, ROW, ROWS = 224, 424, 20, 13
local LEFT, RIGHT = 12, 10            -- from the panel's sides to the content
local HEAD, FOOT = 30, 117
local ROOM = HEIGHT - HEAD - FOOT - 12 -- for the rows
local GAP, HEAD_GAP = 3, 6            -- between buttons, and above a heading in a list
local TAB_W, TAB_H, TUCK = 45, 60, 8   -- folded: a side tab, partly behind the mail window
local GOLD, GREY = { 1, 0.82, 0 }, 0.6

ns.MAIN_H = 26

ns.SKINS = {
    { key = "game",   label = "Game style" },
    { key = "modern", label = "Modern" },
}

local panel
local rowFrames = {}
local skinned = {}                    -- functions that dress a widget: f(game)
local offset, page = 0, "list"      -- list, groups
ns.rowFrames = rowFrames

local function Game() return ns.db.skin ~= "modern" end

-- Run f now and every time the look changes
local function Skin(f)
    skinned[#skinned + 1] = f
    f(Game())
end

---------------------------------------------------------------------------
-- Pieces
---------------------------------------------------------------------------
local function HasAtlas(name)
    return C_Texture ~= nil and C_Texture.GetAtlasInfo ~= nil and C_Texture.GetAtlasInfo(name) ~= nil
end

local function Fill(f, r, g, b, a, layer)
    local t = f:CreateTexture(nil, layer or "BACKGROUND")
    t:SetAllPoints()
    t:SetColorTexture(r, g, b, a)
    return t
end

-- A 1-pixel border; returns a function that shows or hides it
local function Border(f, a)
    local all = {}
    for i, p in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" },
                         { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local t = f:CreateTexture(nil, "BORDER")
        t:SetPoint(p[1])
        t:SetPoint(p[2])
        if i > 2 then t:SetWidth(1) else t:SetHeight(1) end
        t:SetColorTexture(1, 1, 1, a)
        all[i] = t
    end
    return function(show)
        for _, t in ipairs(all) do t:SetShown(show) end
    end
end

-- A frame with one of the game's nine-piece borders, or nil if this client has none
local function NineSlice(parent, layout)
    if not (NineSliceUtil and NineSliceUtil.ApplyLayoutByName and NineSliceUtil.GetLayout
        and NineSliceUtil.GetLayout(layout)) then return nil end
    local f = CreateFrame("Frame", nil, parent)
    f:SetAllPoints()
    if not pcall(NineSliceUtil.ApplyLayoutByName, f, layout) then
        f:Hide()
        return nil
    end
    return f
end

local function Tiled(f, file, subLevel)
    local t = f:CreateTexture(nil, "BACKGROUND", nil, subLevel)
    t:SetTexture(file, "REPEAT", "REPEAT")
    t:SetHorizTile(true)
    t:SetVertTile(true)
    return t
end

local function Text(f, justify)
    local t = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    t:SetJustifyH(justify or "LEFT")
    t:SetWordWrap(false)
    return t
end

local Tip = ns.Tip

-- alwaysGame: red in both looks, for a button on one of the game's own windows
-- b.Main()        the button for what you do next: taller, bigger text, gold in the modern look
-- b.SetOn(on)     off looks grey, for a button with nothing to do. A click still works and says why.
-- b.SetPicked(on) the page or tab that is open: pressed down with white text, lighter in the modern look
local function Button(parent, label, onClick, alwaysGame)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(22)
    local flat, edge = Fill(b, 1, 1, 1, 0.08), Border(b, 0.12)
    local flatHL = Fill(b, 1, 1, 1, 0.1, "HIGHLIGHT")
    -- the game's red button: two ends and a middle
    local red = {}
    for i, c in ipairs({ { 0, 0.09375 }, { 0.53125, 0.625 }, { 0.09375, 0.53125 } }) do
        local t = b:CreateTexture(nil, "BACKGROUND")
        if i < 3 then
            t:SetWidth(12)
            t:SetPoint(i == 1 and "TOPLEFT" or "TOPRIGHT")
            t:SetPoint(i == 1 and "BOTTOMLEFT" or "BOTTOMRIGHT")
        else
            t:SetPoint("TOPLEFT", red[1], "TOPRIGHT")
            t:SetPoint("BOTTOMRIGHT", red[2], "BOTTOMLEFT")
        end
        t:SetTexCoord(c[1], c[2], 0, 0.6875)
        red[i] = t
    end
    local redHL = b:CreateTexture(nil, "HIGHLIGHT")
    redHL:SetAllPoints()
    redHL:SetTexture("Interface\\Buttons\\UI-Panel-Button-Highlight")
    redHL:SetTexCoord(0, 0.625, 0, 0.6875)
    redHL:SetBlendMode("ADD")
    local off, picked, main, game = false, false, false, true
    local function Art(state)
        state = off and "Disabled" or picked and "Down" or state
        for _, t in ipairs(red) do
            -- setting a file resets nothing but the picture: the coordinates above stay
            t:SetTexture("Interface\\Buttons\\UI-Panel-Button-" .. state)
        end
    end
    b:SetScript("OnMouseDown", function() Art("Down") end)
    b:SetScript("OnMouseUp", function() Art("Up") end)
    b:SetScript("OnHide", function() Art("Up") end)
    b:SetScript("OnClick", onClick)
    b.text = Text(b, "CENTER")
    b.text:SetPoint("LEFT", 4, 0)
    b.text:SetPoint("RIGHT", -4, 0)
    b.text:SetText(label)
    local function Draw()
        Art("Up")
        flat:SetShown(not game)
        if main and not off then
            flat:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.25)
        else
            flat:SetColorTexture(1, 1, 1, off and 0.03 or picked and 0.22 or 0.08)
        end
        edge(not game)
        flatHL:SetShown(not game)
        for _, t in ipairs(red) do t:SetShown(game) end
        redHL:SetShown(game)
        if main then
            b.text:SetFontObject(game and GameFontNormal or GameFontHighlight)
        else
            b.text:SetFontObject(game and GameFontNormalSmall or GameFontHighlightSmall)
        end
        if off then
            b.text:SetTextColor(GREY, GREY, GREY)
        elseif game and not picked then
            b.text:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
        else
            b.text:SetTextColor(1, 1, 1)
        end
    end
    b.Main = function()
        main = true
        b:SetHeight(ns.MAIN_H)
        Draw()
    end
    b.SetOn = function(on) off = not on b.off = off Draw() end
    b.SetPicked = function(on) picked = on and true or false b.picked = picked Draw() end
    Skin(function(v)
        game = v or alwaysGame or false
        b.red = game
        Draw()
    end)
    return b
end

-- b.Check(on) draws the state
local function CheckButton(parent, label, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(22)
    local box = CreateFrame("Frame", nil, b)
    box:SetPoint("LEFT", 1, 0)
    local flat, edge = Fill(box, 0, 0, 0, 0.5), Border(box, 0.3)
    local up = box:CreateTexture(nil, "BACKGROUND")
    up:SetAllPoints()
    up:SetTexture("Interface\\Buttons\\UI-CheckBox-Up")
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(box)
    hl:SetTexture("Interface\\Buttons\\UI-CheckBox-Highlight")
    hl:SetBlendMode("ADD")
    b.check = box:CreateTexture(nil, "OVERLAY")
    b.check:SetPoint("CENTER")
    b.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    b.text = Text(b)
    b.text:SetPoint("LEFT", 28, 0)
    b.text:SetPoint("RIGHT")
    b.text:SetText(label)
    b:SetScript("OnClick", onClick)
    Skin(function(game)
        box:SetSize(game and 24 or 14, game and 24 or 14)
        box:ClearAllPoints()
        box:SetPoint("LEFT", game and 0 or 4, 0)
        b.check:SetSize(game and 24 or 20, game and 24 or 20)
        flat:SetShown(not game)
        edge(not game)
        up:SetShown(game)
        hl:SetShown(game)
    end)
    b.Check = function(on) b.check:SetShown(on and true or false) end
    return b
end

---------------------------------------------------------------------------
-- Rows of names
---------------------------------------------------------------------------
-- The game's auction house star when it exists, else a plain one
local function SetStar(b, on)
    local atlas = on and "auctionhouse-icon-favorite" or "auctionhouse-icon-favorite-off"
    local has = HasAtlas(atlas)
    if has then b.icon:SetAtlas(atlas) end
    b.icon:SetShown(has)
    b.text:SetShown(not has)
    if on then b.text:SetTextColor(GOLD[1], GOLD[2], GOLD[3]) else b.text:SetTextColor(GREY, GREY, GREY) end
end

local function Bar(f, layer, r, g, b, a)
    local flat = Fill(f, r, g, b, a, layer)
    local art = f:CreateTexture(nil, layer)
    art:SetAllPoints()
    art:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
    art:SetBlendMode("ADD")
    local game, shown = true, true
    local function Draw()
        flat:SetShown(shown and not game)
        art:SetShown(shown and game)
    end
    Skin(function(v) game = v Draw() end)
    return function(v) shown = v Draw() end
end

-- The back of a heading: a dark band with a bronze line under it
local function HeadBand(f)
    local band = Fill(f, 1, 1, 1, 1)
    local line = f:CreateTexture(nil, "BORDER")
    line:SetPoint("BOTTOMLEFT")
    line:SetPoint("BOTTOMRIGHT")
    line:SetHeight(1)
    Skin(function(game)
        if game then
            band:SetColorTexture(0.12, 0.07, 0.03, 0.85)
            line:SetColorTexture(0.43, 0.33, 0.2, 1)
        else
            band:SetColorTexture(1, 1, 1, 0.05)
            line:SetColorTexture(1, 1, 1, 0.2)
        end
    end)
    return function(show)
        band:SetShown(show)
        line:SetShown(show)
    end
end

-- Puts a list in its rows, with a little space above each heading. room is the height there is, top where the
-- first row stands. Returns the offset, kept inside the list, and the height that was used.
function ns.LayRows(rows, list, offset, room, top)
    local used, first = 0, #list + 1
    for i = #list, 1, -1 do
        used = used + ROW + (list[i + 1] and list[i + 1].header and HEAD_GAP or 0)
        if used > room or #list - i + 1 > #rows then break end
        first = i
    end
    offset = math.max(0, math.min(offset, first - 1))
    local y, full = 0, false
    for i, r in ipairs(rows) do
        local row = list[i + offset]
        if row and row.header and i > 1 then y = y + HEAD_GAP end
        if full or y + ROW > room then row, full = nil, true end
        r.row = row
        if row then
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 4, -top - y)
            r:SetPoint("TOPRIGHT", -4, -top - y)
            y = y + ROW
        end
        r:SetShown(row ~= nil)
    end
    return offset, y
end

-- Button i of n in a row that is width wide: they are equally wide and fill the row from edge to edge
function ns.InRow(b, i, n, x, y, width)
    local w = (width - (n - 1) * GAP) / n
    b:SetWidth(w)
    b:SetPoint("BOTTOMLEFT", x + (i - 1) * (w + GAP), y)
    return b
end

-- The plus and minus in front of a group with subgroups
local function FoldButton(parent, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(14, 14)
    b:SetPoint("LEFT", 3, 0)
    b.art = b:CreateTexture(nil, "ARTWORK")
    b.art:SetAllPoints()
    -- modern: two thin lines
    b.across, b.down = b:CreateTexture(nil, "ARTWORK"), b:CreateTexture(nil, "ARTWORK")
    b.across:SetSize(9, 1)
    b.down:SetSize(1, 9)
    local shade = Fill(b, 1, 1, 1, 0.12, "HIGHLIGHT")
    for _, t in ipairs({ b.across, b.down }) do
        t:SetPoint("CENTER")
        t:SetColorTexture(0.8, 0.8, 0.8, 1)
    end
    b:SetScript("OnClick", onClick)
    b.Draw = function(folded)
        b.folded = folded and true or false
        local game = Game()
        b.art:SetTexture(folded and "Interface\\Buttons\\UI-PlusButton-Up" or "Interface\\Buttons\\UI-MinusButton-Up")
        b.art:SetShown(game)
        b.across:SetShown(not game)
        b.down:SetShown(not game and b.folded)
        shade:SetShown(not game)
    end
    Skin(function() b.Draw(b.folded) end)
    return b
end
ns.FoldButton = FoldButton

-- Gives a row a box to tick and a plus or minus, and r.DrawGroup(row) to draw a group in it.
-- row: { group =, ticked =, partly =, subs =, indent = }, or anything else for neither
local function TickBox(r)
    r.box = r:CreateTexture(nil, "BORDER")
    r.tick = r:CreateTexture(nil, "ARTWORK")
    r.tick:SetSize(20, 20)
    r.tick:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    local function Indent(x)
        local game = Game()
        r.box:SetSize(game and 20 or 14, game and 20 or 14)
        r.box:ClearAllPoints()
        r.box:SetPoint("LEFT", x + (game and 2 or 5), 0)
        r.tick:ClearAllPoints()
        r.tick:SetPoint("LEFT", x + 2, 0)
    end
    Skin(function(game)
        if game then r.box:SetTexture("Interface\\Buttons\\UI-CheckBox-Up") else r.box:SetColorTexture(1, 1, 1, 0.16) end
        Indent(0)
    end)
    r.fold = FoldButton(r, function()
        if not (r.row and r.row.group) then return end
        ns.Fold(r.row.group)
        ns.RefreshAll()
    end)
    r.DrawGroup = function(row)
        local is = row.group ~= nil
        r.text:SetPoint("LEFT", is and 26 + row.indent or 5, 0)
        r.box:SetShown(is)
        r.tick:SetShown(is and row.ticked == true)
        -- faint when only some of the subgroups are on
        r.tick:SetAlpha(row.partly and 0.35 or 1)
        Indent(row.indent or 0)
        r.fold:SetShown(is and row.subs == true)
        if row.subs then r.fold.Draw(row.group.folded) end
    end
end

-- Rows of groups to tick for a name
function ns.TickRows(name, found)
    local rows = {}
    local indent = ns.HasSubgroups() and 14 or 0
    for _, g in ipairs(ns.VisibleGroups()) do
        local state = ns.TickState(name, g)
        rows[#rows + 1] = {
            text = ("%s (%d)"):format(g.name, ns.TreeSize(g)),
            group = g,
            subs = not g.parent and #ns.Subgroups(g) > 0,
            indent = g.parent and indent * 2 or indent,
            ticked = state ~= "none",
            partly = state == "some",
            count = ns.GroupStacks(g, found),
            toggle = function() ns.Tick(name, g.id) end,
        }
    end
    return rows
end

function ns.RefreshAll()
    ns.RefreshPanel()
    ns.RefreshGroups()
    ns.RefreshSettings()
    ns.RefreshQueue()
end

-- One of our own windows: dragged by its background, closed by Esc
function ns.MakeWindow(name, text, width, height)
    local win = CreateFrame("Frame", name, UIParent)
    ns.CloseOnEsc(name)
    win:Hide()
    win:SetSize(width, height)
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
    ns.BuildBack(win)
    local top = CreateFrame("Frame", nil, win)
    top:SetAllPoints()
    top:SetFrameLevel(win:GetFrameLevel() + 30)
    win.title = Text(top, "CENTER")
    win.title:SetFontObject(GameFontNormal)
    win.title:SetText(text)
    win.close = ns.CornerButton(win, function() win:Hide() end)
    win.close:SetFrameLevel(win:GetFrameLevel() + 40)
    Skin(function(game)
        win.title:ClearAllPoints()
        if game then
            win.title:SetPoint("TOP", win, "TOP", 0, -6)
        else
            win.title:SetPoint("TOPLEFT", win, "TOPLEFT", 10, -7)
        end
        win.DrawBack(false)
        win.close.Draw("RedButton-Exit", "x")
    end)
    return win
end

-- for Inbox.lua, GroupsUI.lua and SettingsUI.lua
ns.Skin, ns.Text, ns.Button, ns.Bar, ns.GREY = Skin, Text, Button, Bar, GREY
ns.FillColor, ns.Border, ns.CheckButton, ns.TickBox, ns.HeadBand = Fill, Border, CheckButton, TickBox, HeadBand
ns.HasAtlas, ns.TAB_W, ns.TAB_H, ns.TUCK = HasAtlas, TAB_W, TAB_H, TUCK

local function MakeRow(parent)
    local r = CreateFrame("Button", nil, parent)
    r:SetHeight(ROW)
    r.ShowHead = HeadBand(r)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r.ShowHover = Bar(r, "HIGHLIGHT", 1, 1, 1, 0.1)
    r.ShowChosen = Bar(r, "BACKGROUND", 1, 0.82, 0, 0.18)
    r.text = Text(r)
    r.text:SetPoint("LEFT", 5, 0)
    r.text:SetPoint("RIGHT", -22, 0)
    r.count = Text(r, "RIGHT")
    r.count:SetTextColor(0.4, 0.9, 0.4)
    TickBox(r)
    r.star = CreateFrame("Button", nil, r)
    r.star:SetSize(18, 18)
    r.star:SetPoint("RIGHT", -2, 0)
    r.star.icon = r.star:CreateTexture(nil, "ARTWORK")
    r.star.icon:SetPoint("CENTER")
    r.star.icon:SetSize(13, 12)
    r.star.text = Text(r.star, "CENTER")
    r.star.text:SetPoint("CENTER")
    r.star.text:SetText("*")
    r.star:SetScript("OnClick", function()
        if not (r.row and r.row.name) then return end
        ns.ToggleFavorite(r.row.name)
        ns.RefreshPanel()
    end)
    r:SetScript("OnClick", function(_, button)
        local row = r.row
        if not row or row.header then return end
        if row.toggle then
            row.toggle()
            ns.RefreshSettings()
        elseif button == "RightButton" then
            ns.Remove(row.kind, row.name)
            ns.HideTip()
        elseif row.name then
            ns.SetRecipient(row.name)
        end
        ns.RefreshPanel()
    end)
    ns.TipOn(r, function() return r.row and not r.row.header end, function()
        local row = r.row
        if row.name then
            return ns.NameTip(row.name, { { "Click", "send to this character" }, { "Right-click", "take it off the list" } })
        end
        ns.TipTitle(row.text)
        ns.TipControls({ { "Click", row.subs and "turn it and its subgroups on or off" or "turn it on or off" } })
    end)
    return r
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
function ns.PlacePanel()
    if not panel then return end
    panel:ClearAllPoints()
    local p = ns.db.pos
    if ns.db.collapsed then
        -- a tab against the side of the mail window, wherever the list is when it is open
        panel:SetPoint("TOPLEFT", MailFrame, "TOPRIGHT", -TUCK, -30)
    elseif p then
        panel:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", p.x, p.y)
    else
        panel:SetPoint("TOPLEFT", MailFrame, "TOPRIGHT", Game() and 4 or 6, 0)
    end
end

-- The button in the top right corner: one of the game's small red ones, or a flat box
local function CornerButton(f, onClick)
    local b = CreateFrame("Button", nil, f)
    b.flat, b.edge = Fill(b, 1, 1, 1, 0.08), Border(b, 0.12)
    b.flatHL = Fill(b, 1, 1, 1, 0.1, "HIGHLIGHT")
    b.art = b:CreateTexture(nil, "ARTWORK")
    b.art:SetAllPoints()
    b.artHL = b:CreateTexture(nil, "HIGHLIGHT")
    b.artHL:SetAllPoints()
    b.artHL:SetBlendMode("ADD")
    b.text = Text(b, "CENTER")
    b.text:SetPoint("CENTER")
    b:SetScript("OnClick", onClick)
    b.Draw = function(atlas, letter)
        local art = Game() and HasAtlas(atlas) and HasAtlas("RedButton-Highlight")
        if art then
            b.art:SetAtlas(atlas)
            b.artHL:SetAtlas("RedButton-Highlight")
        end
        b.art:SetShown(art)
        b.artHL:SetShown(art)
        b.flat:SetShown(not art)
        b.flatHL:SetShown(not art)
        b.edge(not art)
        b.text:SetText(art and "" or letter)
        b:ClearAllPoints()
        if not art then
            b:SetSize(16, 16)
            b:SetPoint("TOPRIGHT", -6, -5)
        else
            b:SetSize(28, 28)
            b:SetPoint("TOPRIGHT", 0, 3)
        end
    end
    return b
end

-- The window's back, in both looks: f.DrawBack(folded)
local function BuildBack(f)
    -- modern
    local dark, edge = Fill(f, 0.07, 0.07, 0.08, 1), Border(f, 0.18)
    -- game: the same pieces the mail window is made of
    local rock = Tiled(f, "Interface\\FrameGeneral\\UI-Background-Rock", -6)
    rock:SetPoint("TOPLEFT", 6, -21)
    rock:SetPoint("BOTTOMRIGHT", -2, 2)
    local titleBack = f:CreateTexture(nil, "BACKGROUND", nil, -5)
    titleBack:SetPoint("TOPLEFT", 6, -3)
    titleBack:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", -2, -21)
    titleBack:SetColorTexture(0.08, 0.07, 0.06, 1)
    local streaks = f:CreateTexture(nil, "BORDER")
    streaks:SetPoint("TOPLEFT", 6, -21)
    streaks:SetPoint("TOPRIGHT", -2, -21)
    local hasStreaks = HasAtlas("_UI-Frame-TopTileStreaks")
    if hasStreaks then streaks:SetAtlas("_UI-Frame-TopTileStreaks", true) end
    local metal = NineSlice(f, "ButtonFrameTemplateNoPortrait")
    if metal then metal:SetFrameLevel(f:GetFrameLevel() + 20) end
    f.metal = metal
    -- without the game's side tab, a folded panel gets its plain border
    local bar = CreateFrame("Frame", nil, f, BackdropTemplateMixin and "BackdropTemplate" or nil)
    bar:SetAllPoints()
    local barFill = bar:CreateTexture(nil, "BACKGROUND")
    barFill:SetPoint("TOPLEFT", 3, -3)
    barFill:SetPoint("BOTTOMRIGHT", -3, 3)
    barFill:SetColorTexture(0.09, 0.07, 0.05, 1)
    if bar.SetBackdrop then
        bar:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14 })
        bar:SetBackdropBorderColor(0.7, 0.6, 0.4, 1)
    end

    f.DrawBack = function(folded)
        local game = Game()
        local full = game and not folded
        local sideTab = folded and f.tabArt ~= nil
        dark:SetShown(not game)
        edge(not game or (full and not metal))
        rock:SetShown(full)
        titleBack:SetShown(full)
        streaks:SetShown(full and hasStreaks)
        if metal then metal:SetShown(full) end
        bar:SetShown(game and folded and not sideTab)
    end
end

-- The sunken area behind the names
local function BuildInset(parent)
    local f = CreateFrame("Frame", nil, parent)
    local marble = Tiled(f, "Interface\\FrameGeneral\\UI-Background-Marble", -5)
    marble:SetAllPoints()
    local edges = NineSlice(f, "InsetFrameTemplate")
    local flat, line = Fill(f, 0, 0, 0, 0.3), Border(f, 0.1)
    Skin(function(game)
        marble:SetShown(game)
        flat:SetShown(not game)
        line(not game)
        if edges then edges:SetShown(game) end
    end)
    return f
end
ns.CornerButton, ns.BuildBack, ns.BuildInset = CornerButton, BuildBack, BuildInset

local function BuildList(inset)
    local f = CreateFrame("Frame", nil, inset)
    f:SetAllPoints()
    for i = 1, ROWS do rowFrames[i] = MakeRow(f) end
    panel.empty = Text(f)
    panel.empty:SetWidth(WIDTH - LEFT - RIGHT - 20)
    panel.empty:SetWordWrap(true)
    panel.empty:SetTextColor(GREY, GREY, GREY)
    return f
end

local function Build()
    panel = CreateFrame("Frame", "PostmannPanel", UIParent)
    ns.panel = panel
    panel:Hide()
    panel:SetSize(WIDTH, HEIGHT)
    panel:SetFrameStrata("MEDIUM")
    panel:SetToplevel(true)
    panel:SetClampedToScreen(true)
    panel:EnableMouse(true)
    panel:EnableMouseWheel(true)
    panel:SetMovable(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", function(self)
        if not ns.db.collapsed then self:StartMoving() end
    end)
    panel:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        if ns.db.collapsed then return end
        -- saved in our own settings, not by the game
        self:SetUserPlaced(false)
        ns.db.pos = { x = self:GetLeft(), y = self:GetTop() }
        ns.PlacePanel()
    end)
    panel:SetScript("OnMouseWheel", function(_, delta)
        offset = offset - delta * 2
        ns.RefreshPanel()
        ns.RetipRows(rowFrames)
    end)
    BuildBack(panel)

    -- above the metal border
    local top = CreateFrame("Frame", nil, panel)
    top:SetAllPoints()
    top:SetFrameLevel(panel:GetFrameLevel() + 30)
    local title = Text(top, "CENTER")
    title:SetText("Postmann")
    panel.DrawTitle = function(folded)
        local game = Game()
        title:SetFontObject(GameFontNormal)
        title:ClearAllPoints()
        title:SetShown(not folded)
        if game then
            title:SetPoint("TOP", panel, "TOP", -4, -6)
        else
            title:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, -7)
        end
    end
    local function Fold()
        ns.db.collapsed = not ns.db.collapsed or nil
        ns.HideTip()
        ns.PlacePanel()
        ns.RefreshPanel()
    end
    panel.fold = CornerButton(panel, Fold)
    -- folded, the whole panel is this
    local tab = CreateFrame("Button", nil, panel)
    panel.tab = tab
    tab:SetAllPoints()
    tab:SetFrameLevel(panel:GetFrameLevel() + 40)
    -- the game's own art for tabs on the side of a window
    local hover = tab:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    if HasAtlas("common-sidetab") and HasAtlas("common-sidetab-hover") then
        panel.tabArt = tab:CreateTexture(nil, "BACKGROUND")
        panel.tabArt:SetAllPoints()
        panel.tabArt:SetAtlas("common-sidetab")
        hover:SetAtlas("common-sidetab-hover")
    end
    local shine = Fill(tab, 1, 1, 1, 0.08, "HIGHLIGHT")
    local icon = tab:CreateTexture(nil, "ARTWORK")
    icon:SetTexture("Interface\\AddOns\\Postmann\\Media\\Letter")
    icon:SetSize(26, 26)
    Skin(function(game)
        local art = game and panel.tabArt ~= nil
        if panel.tabArt then panel.tabArt:SetShown(art) end
        hover:SetShown(art)
        shine:SetShown(not art)
        icon:ClearAllPoints()
        -- in the middle of what is seen; the game's art has some empty space on the right
        icon:SetPoint("CENTER", art and 0.75 or TUCK / 2, 0)
    end)
    tab:SetScript("OnClick", Fold)
    Tip(tab, "Postmann", "The list of names to mail to.", { { "Click", "open the list" } })
    panel.fold:SetFrameLevel(panel:GetFrameLevel() + 40)

    local body = CreateFrame("Frame", nil, panel)
    panel.body = body
    body:SetAllPoints()
    local inset = BuildInset(body)
    inset:SetPoint("TOPLEFT", LEFT - 2, -HEAD)
    inset:SetPoint("BOTTOMRIGHT", -RIGHT + 2, FOOT)
    panel.list = BuildList(inset)

    panel.keep = CheckButton(body, "Keep the recipient", function()
        ns.db.keep = not ns.db.keep
        ns.RefreshPanel()
        ns.RefreshSettings()
    end)
    panel.keep:SetPoint("BOTTOMLEFT", LEFT - 2, 90)
    panel.keep:SetPoint("BOTTOMRIGHT", -RIGHT + 2, 90)
    Tip(panel.keep, "Keep the recipient", "The name stays after you send, and comes back the next time you open Send Mail.")

    -- as wide as the list above them
    local x, width = LEFT - 2, WIDTH - LEFT - RIGHT + 4
    panel.fill = ns.InRow(Button(body, "Fill mail", function() ns.Fill() end), 1, 1, x, 60, width)
    panel.fill.Main()
    Tip(panel.fill, "Fill mail", function()
        return panel.fill.off and "Nothing in your bags is in the groups ticked for the name in the To field. Groups is where you tick them."
            or "Adds everything in your bags that is in the groups ticked for the name in the To field."
    end)

    panel.post = ns.InRow(Button(body, "Post queue", function() ns.PostQueue() end), 1, 2, x, 35, width)
    Tip(panel.post, "Post queue", "Fills the mail from your queue, for the name in the To field or the next name that has something. You press Send for each mail, and then the next one is filled.")

    panel.add = ns.InRow(Button(body, "Add favorite", function()
        if page == "groups" then return ns.ToggleGroups() end
        local name = ns.Recipient()
        if not name then return ns.Print("write a name in the To field first.") end
        if not ns.IsFavorite(name) then ns.ToggleFavorite(name) end
        offset, page = 0, "list"
        ns.RefreshPanel()
    end), 2, 2, x, 35, width)
    Tip(panel.add, function() return page == "groups" and "Edit groups" or "Add favorite" end, function()
        return page == "groups" and "Make, name and change your groups, and import or export them."
            or "Adds the name in the To field to your favorites."
    end)

    panel.groups = ns.InRow(Button(body, "Groups", function()
        page = page == "groups" and "list" or "groups"
        offset = 0
        ns.RefreshPanel()
    end), 1, 3, x, 10, width)
    Tip(panel.groups, "Groups", "Choose which of your groups go to the name in the To field.")

    panel.queue = ns.InRow(Button(body, "Queue", function() ns.ToggleQueue() end), 2, 3, x, 10, width)
    Tip(panel.queue, "Queue", "Things you have put together to mail later. /pm queue opens it anywhere.")

    panel.options = ns.InRow(Button(body, "Settings", function()
        if page == "list" then return ns.ToggleSettings() end
        page, offset = "list", 0
        ns.RefreshPanel()
    end), 3, 3, x, 10, width)
    ns.PlacePanel()
end

function ns.ApplySkin()
    for _, f in ipairs(skinned) do f(Game()) end
    ns.PlacePanel()
    ns.RefreshPanel()
    ns.RefreshSettings()
end

local function PageRows(to, found)
    if page == "groups" then
        local rows = { { header = to and "Groups for " .. to or "Groups" } }
        for _, row in ipairs(ns.TickRows(to, found)) do rows[#rows + 1] = row end
        return rows, #rows == 1 and "No groups yet. Press Edit groups to make one."
            or "Tick the groups you want. Fill mail adds everything in them. The ticks are remembered for each name. The green number is how many stacks you have."
    end
    local rows = ns.Rows()
    return rows, #rows == 0 and "No names yet. Write a name in the To field and press Add favorite, or send a mail." or nil
end

-- Red time left after a name with mail that runs out soon
function ns.SoonMark(name)
    local n, first = ns.MailSoon(name)
    if not n then return "" end
    return "  |cffff5a4d" .. ns.ShortLeft(first - (time and time() or GetTime())) .. "|r"
end

local function RefreshList()
    local to = ns.Recipient()
    local found = ns.BagItems()
    local rows, help = PageRows(to, found)
    local used
    offset, used = ns.LayRows(rowFrames, rows, offset, ROOM, 6)
    for _, f in ipairs(rowFrames) do
        local row = f.row
        if row then
            f.ShowHead(row.header ~= nil)
            local isName = row.name ~= nil
            f.text:SetText(row.header or (row.name and ns.Short(row.name) .. ns.SoonMark(row.name)) or row.text)
            f.DrawGroup(row)
            -- green: stacks in the bags for this group, or waiting for this name
            local n = row.count or (isName and ns.NameStacks(row.name, found)) or 0
            f.count:SetText(n > 0 and n or "")
            f.count:ClearAllPoints()
            f.count:SetPoint("RIGHT", isName and -22 or -5, 0)
            f.text:SetPoint("RIGHT", n > 0 and (isName and -44 or -26) or -22, 0)
            f.star:SetShown(isName)
            f.ShowHover(not row.header)
            f.ShowChosen(isName and ns.Same(row.name, to))
            local color = row.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[row.class]
            if row.header then
                f.text:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
            elseif color then
                f.text:SetTextColor(color.r, color.g, color.b)
            else
                f.text:SetTextColor(1, 1, 1)
            end
            if isName then SetStar(f.star, ns.IsFavorite(row.name)) end
        end
    end
    -- the help stands under the rows, when there is room for it
    local room = used <= ROOM - 5 * ROW
    panel.empty:SetShown(help ~= nil and room)
    if help and room then
        panel.empty:ClearAllPoints()
        panel.empty:SetPoint("TOPLEFT", 10, -12 - used)
        panel.empty:SetText(help)
    end
end

function ns.RefreshPanel()
    if not (panel and panel:IsShown()) then return end
    local folded = ns.db.collapsed and true or false
    local art = folded and Game() and panel.tabArt
    panel:SetSize(folded and TAB_W or WIDTH, folded and (art and TAB_H or 44) or HEIGHT)
    -- behind the mail window, so the edge of the tab is hidden by it
    panel:SetFrameStrata(folded and "LOW" or "MEDIUM")
    panel.DrawBack(folded)
    panel.DrawTitle(folded)
    panel.fold:SetShown(not folded)
    panel.tab:SetShown(folded)
    panel.fold.Draw("RedButton-MiniCondense", "-")
    panel.body:SetShown(not folded)
    if folded then return end

    panel.options.text:SetText(page == "list" and "Settings" or "Back")
    panel.add.text:SetText(page == "groups" and "Edit groups" or "Add favorite")
    local queued = ns.QueueTotal(ns.BagItems())
    -- a number over 99 would touch the sides of the button
    panel.post.text:SetText(queued > 0 and (queued > 99 and "Post (%d)" or "Post queue (%d)"):format(queued) or "Post queue")
    panel.post.SetOn(queued > 0)
    panel.fill.SetOn(ns.NameStacks(ns.Recipient(), ns.BagItems()) > 0)
    local to = ns.Recipient()
    panel.add.SetOn(page == "groups" or (to ~= nil and not ns.IsFavorite(to)))
    panel.groups.SetPicked(page == "groups")
    panel.keep.Check(ns.db.keep)
    RefreshList()
end

function ns.ShowPanel(show)
    if not show then
        page = "list"
        if panel then panel:Hide() end
        return
    end
    if not panel then Build() end
    panel:Show()
    ns.RefreshPanel()
end
