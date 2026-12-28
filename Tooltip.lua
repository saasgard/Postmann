-- Postmann - Tooltip.lua
-- One layout for every tooltip: a white title (characters in their class color), light grey text, then the
-- controls in two columns with the key or click in gold. Three or more controls wait behind "Hold Shift".

local ADDON, ns = ...

local PLAIN = 2                   -- this many controls are always shown
local owner, draw                 -- the last one opened, to draw it again when Shift changes
local extra, added                -- what goes under an item in it, and if that was added just now

function ns.TipTitle(text, class)
    local color = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if color then
        GameTooltip:SetText(text, color.r, color.g, color.b)
    else
        GameTooltip:SetText(text, 1, 1, 1)
    end
end

function ns.TipText(text) GameTooltip:AddLine(text, 0.8, 0.8, 0.8, true) end

-- controls: { { "Right-click", "take it off the list" }, ... }
function ns.TipControls(controls)
    if (GameTooltip:NumLines() or 0) > 1 then GameTooltip:AddLine(" ") end
    if #controls > PLAIN and not IsShiftKeyDown() then
        return GameTooltip:AddLine("Hold Shift for controls", 0.6, 0.6, 0.6)
    end
    for _, c in ipairs(controls) do
        GameTooltip:AddDoubleLine(c[1], c[2], 1, 0.82, 0, 0.8, 0.8, 0.8)
    end
end

-- An item with our own lines under it. The game builds an item's tooltip again when more is known about it, or
-- when an addon asks, and then lines that were added once are gone. So ours are added every time it is built.
local hooked
function ns.TipItem(itemID, f)
    if not hooked and TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall
        and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
        hooked = true
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip)
            if tooltip ~= GameTooltip or not extra or not GameTooltip:IsOwned(owner) then return end
            added = true
            extra()
        end)
    end
    extra, added = f, false
    GameTooltip:SetHyperlink("item:" .. itemID)
    if not added then f() end
end

-- f fills the tooltip. It runs again when Shift is pressed or let go.
function ns.OpenTip(frame, f)
    owner, draw, extra = frame, f, nil
    GameTooltip:SetOwner(frame, "ANCHOR_RIGHT")
    f()
    GameTooltip:Show()
end

function ns.HideTip()
    owner, draw, extra = nil, nil, nil
    GameTooltip:Hide()
end

-- f fills the tooltip of a frame while the mouse is on it. has() says if there is one now.
function ns.TipOn(frame, has, f)
    frame.ShowTip = function()
        if not has() then return false end
        ns.OpenTip(frame, f)
        return true
    end
    frame:SetScript("OnEnter", frame.ShowTip)
    frame:SetScript("OnLeave", ns.HideTip)
end

local function Always() return true end

-- body: a text, or a function that returns one
function ns.Tip(frame, title, body, controls)
    ns.TipOn(frame, Always, function()
        ns.TipTitle(type(title) == "function" and title() or title)
        ns.TipText(type(body) == "function" and body() or body)
        if controls then ns.TipControls(controls) end
    end)
end

-- A character: what is known about it, what waits for it, and the controls
function ns.NameTip(name, controls)
    ns.TipTitle(name, ns.ClassOf(name))
    local who = ns.WhoIs(name)
    if who then ns.TipText(who) end
    local waiting = ns.NameStacks(name, ns.BagItems())
    if waiting > 0 then
        GameTooltip:AddLine(("%d %s in your bags for this name."):format(waiting, waiting == 1 and "stack" or "stacks"), 0.4, 0.9, 0.4, true)
    end
    for _, line in ipairs(ns.MailSoonLines(name) or {}) do GameTooltip:AddLine(line, 1, 0.35, 0.3, true) end
    ns.TipControls(controls)
end

-- After a list was scrolled another row is under the mouse
function ns.RetipRows(rows)
    for _, r in ipairs(rows) do
        if r:IsShown() and r:IsMouseOver() then
            local f = r.amount and r.amount:IsMouseOver() and r.amount or r
            if not (f.ShowTip and f.ShowTip()) then ns.HideTip() end
            return
        end
    end
end

local shift = CreateFrame("Frame")
ns.shiftEvents = shift
shift:RegisterEvent("MODIFIER_STATE_CHANGED")
shift:SetScript("OnEvent", function(_, _, key)
    if not owner or (key ~= "LSHIFT" and key ~= "RSHIFT") then return end
    -- only while it is still ours: another addon may be using the tooltip now
    if GameTooltip:IsShown() and GameTooltip:IsOwned(owner) then ns.OpenTip(owner, draw) end
end)
