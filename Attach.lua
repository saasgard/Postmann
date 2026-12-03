-- Postmann - Attach.lua
-- Adds every stack of an item, a category or a group to the mail, and the next 12 after you press Send.

local ADDON, ns = ...

local STEP = 0.1          -- seconds between stacks
local AFTER_SEND = 0.5    -- the sent items need a moment to leave the bags
local MAX_WAITS = 10

local wants = {}          -- what is still to be added, in order: { item = itemID }, { kind = "7:5" } or { group = }, with a label
                          -- and for the queue limit = { [itemID] = how many are still to be added }
local tried = {}          -- ["bag:slot"] = true, in this run
local run                 -- the run going on: { start =, refill =, retried =, waits =, label =, first =, split = }
local mailTo              -- who the first mail of a longer row of mails went to
ns.wants = wants

local function MaxAttach() return ATTACHMENTS_MAX_SEND or 12 end
local function LastBag() return NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4 end

local function Attached()
    local n = 0
    for i = 1, MaxAttach() do
        if HasSendMailItem(i) then n = n + 1 end
    end
    return n
end

local function Matches(want, itemID)
    if want.item then return want.item == itemID end
    if want.group then return ns.InGroup(want.group, itemID) end
    return ns.KindOf(itemID) == want.kind
end

-- Attached stacks are locked in the bags, so they are never counted twice
local function CanAttach(bag, slot, want)
    local info = C_Container.GetContainerItemInfo(bag, slot)
    if not info or not info.itemID or info.isLocked or info.isBound then return false end
    if want.limit and want.limit[info.itemID] and want.limit[info.itemID] <= 0 then return false end
    return not ns.IsNever(info.itemID) and Matches(want, info.itemID)
end

-- Splitting a stack needs both of these
local function CanSplit() return C_Container.SplitContainerItem ~= nil and C_Container.PickupContainerItem ~= nil end

-- An empty slot in a plain bag (not a herb or soul bag) for a split stack
local function EmptySlot()
    for bag = 0, LastBag() do
        local _, family = 0, 0
        if C_Container.GetContainerNumFreeSlots then _, family = C_Container.GetContainerNumFreeSlots(bag) end
        if (family or 0) == 0 then
            for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
                if not C_Container.GetContainerItemInfo(bag, slot) then return bag, slot end
            end
        end
    end
end

local function FindNext(want, first)
    if first and not tried[first.bag .. ":" .. first.slot] and CanAttach(first.bag, first.slot, want) then
        return first.bag, first.slot
    end
    for bag = 0, LastBag() do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            if not tried[bag .. ":" .. slot] and CanAttach(bag, slot, want) then return bag, slot end
        end
    end
end

-- Stacks of the wanted items that are still in the bags; with a limit only the stacks it takes
local function Left()
    local n, rest = 0, {}
    for bag = 0, LastBag() do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            for w, want in ipairs(wants) do
                if CanAttach(bag, slot, want) then
                    local info = C_Container.GetContainerItemInfo(bag, slot)
                    local limit = want.limit and want.limit[info.itemID]
                    if limit then
                        local k = w .. ":" .. info.itemID
                        rest[k] = rest[k] or limit
                        if rest[k] > 0 then n = n + 1 end
                        rest[k] = rest[k] - (info.stackCount or 1)
                    else
                        n = n + 1
                    end
                    break
                end
            end
        end
    end
    return n
end

local function Stacks(n) return n == 1 and "1 stack" or n .. " stacks" end

local function Clear()
    wipe(wants)
    wipe(tried)
    mailTo = nil
end

function ns.AttachStop()
    run = nil
    Clear()
end

local Step

local function Again(r, delay)
    C_Timer.After(delay, function()
        if run == r then Step() end
    end)
end

local function Finish()
    local r = run
    local now = Attached()
    local added = now - r.start
    local full = now >= MaxAttach()
    local left = Left()
    if left > 0 and not full and r.refill and not r.retried then
        -- right after a send the bags can still be behind: look once more
        r.retried = true
        wipe(tried)
        return Again(r, AFTER_SEND)
    end
    run = nil
    wipe(tried)
    if r.unsplit then ns.Print(r.unsplit) end
    if left > 0 and full then
        if added > 0 then
            ns.Print(("added %s, %d left. Press Send and the next ones are added."):format(Stacks(added), left))
        else
            ns.Print(("the mail is full, %s left. Press Send and they are added."):format(Stacks(left)))
        end
        return
    end
    if left > 0 then
        ns.Print(("added %s, %s could not be mailed."):format(Stacks(added), Stacks(left)))
    elseif added > 0 then
        ns.Print(("added %s."):format(Stacks(added)))
    elseif not r.refill then
        ns.Print(("nothing more to add%s. Soulbound items can't be mailed."):format(r.label and " of " .. r.label or ""))
    end
    Clear()
end

local function Holding() return CursorHasItem and CursorHasItem() end

-- Part of a stack. A split stack can't go from the cursor into the mail, so it goes into an empty bag slot
-- first, and is attached from there when it has landed: { bag =, slot =, id =, n =, placed = }
local SPLIT_WAITS = 30    -- steps of 0.1 s

local function Split(bag, slot, id, n)
    local eb, es = EmptySlot()
    if not eb then
        run.unsplit = "your bags have no empty slot, so the last part of an amount was left out."
        return
    end
    C_Container.SplitContainerItem(bag, slot, n)
    run.split = { bag = eb, slot = es, id = id, n = n, waits = 0 }
end

-- Returns true while the split stack is still on its way
local function SplitStep()
    local sp = run.split
    sp.waits = sp.waits + 1
    if not sp.placed then
        if Holding() then
            C_Container.PickupContainerItem(sp.bag, sp.slot)
            sp.placed = true
        elseif sp.waits > SPLIT_WAITS then
            run.split, run.unsplit = nil, "the stack could not be split, so the last part of an amount was left out."
        end
        return
    end
    local info = C_Container.GetContainerItemInfo(sp.bag, sp.slot)
    if info and info.itemID == sp.id and not info.isLocked then
        run.split = nil
        tried[sp.bag .. ":" .. sp.slot] = true
        C_Container.UseContainerItem(sp.bag, sp.slot)
    elseif sp.waits > SPLIT_WAITS then
        if Holding() and ClearCursor then ClearCursor() end
        run.split, run.unsplit = nil, "the split stack did not show up in your bags, so it was not added."
    end
end

-- One stack at a time. Everything is checked again before each one: with the Send tab closed the same call
-- would use the item.
function Step()
    if not ns.OnSendTab() then
        if run and run.split and not run.split.placed and Holding() and ClearCursor then ClearCursor() end
        return ns.AttachStop()
    end
    if InCombatLockdown() then
        if run.split and not run.split.placed and Holding() and ClearCursor then ClearCursor() end
        ns.AttachStop()
        return ns.Print("stopped, you are in combat.")
    end
    if run.split then
        SplitStep()
    elseif Holding() then
        run.waits = run.waits + 1
        if run.waits > MAX_WAITS then
            ns.AttachStop()
            return ns.Print("stopped, you are holding an item.")
        end
    elseif Attached() >= MaxAttach() then
        return Finish()
    else
        local bag, slot, from
        for _, want in ipairs(wants) do
            bag, slot = FindNext(want, run.first)
            if bag then
                from = want
                break
            end
        end
        if not bag then return Finish() end
        tried[bag .. ":" .. slot] = true
        local info = C_Container.GetContainerItemInfo(bag, slot)
        local id, size = info.itemID, info.stackCount or 1
        local limit = from.limit and from.limit[id]
        if limit and size > limit then
            from.limit[id] = 0
            if CanSplit() then
                Split(bag, slot, id, limit)
            else
                run.unsplit = "this client can't split a stack, so the last part of an amount was left out."
            end
        else
            if limit then from.limit[id] = limit - size end
            C_Container.UseContainerItem(bag, slot)
        end
    end
    if run then Again(run, STEP) end
end

local function Start(refill, label, first)
    run = { start = Attached(), waits = 0, refill = refill, label = label, first = first }
    Step()
end

-- Add everything in the list: { { item = itemID }, { kind = "7:5" } or { group = }, ... }, each with a label.
-- first is the stack that was clicked: { bag =, slot = }
function ns.Attach(list, label, first)
    if not ns.OnSendTab() then return end
    if InCombatLockdown() then return ns.Print("can't add items in combat.") end
    for _, w in ipairs(list) do
        local known
        for _, old in ipairs(wants) do
            known = known or (old.item == w.item and old.kind == w.kind and old.group == w.group)
        end
        if not known then wants[#wants + 1] = w end
    end
    if not run then Start(false, label, first) end
end

-- A click on an item in the bags. The game sends clicks with a modifier here and does not use the item.
function ns.OnItemClick(link, location)
    local editing = ns.EditedGroup()
    local queue = ns.QueueTarget()
    if not editing and not queue and not ns.OnSendTab() and not ns.SettingsShown() then return end
    if ns.IsSecret(link) or type(link) ~= "string" then return end
    if GetMouseButtonClicked() ~= "RightButton" then return end
    local function Held(fn) return fn() and true or false end
    if Held(IsShiftKeyDown) then return end
    local action
    for _, a in ipairs({ "item", "kind", "never" }) do
        local c = ns.ClickFor(a)
        if Held(IsControlKeyDown) == (c.ctrl or false) and Held(IsAltKeyDown) == (c.alt or false) then action = a end
    end
    if not action then return end
    -- only real slots in your own bags: links in chat and cached bags come here too
    if type(location) ~= "table" or not location.IsBagAndSlot or not location:IsBagAndSlot() then return end
    local bag, slot = location:GetBagAndSlot()
    if not bag or bag < 0 or bag > LastBag() then return end
    local info = C_Container.GetContainerItemInfo(bag, slot)
    local itemID = info and info.itemID
    if not itemID then return end
    if action == "never" then return ns.ToggleNever(itemID, link) end
    -- with the groups window open the same clicks add to the chosen group
    if editing then return ns.BagClickToGroup(action, itemID, link) end
    if queue then return ns.BagClickToQueue(action, itemID, link) end
    if not ns.OnSendTab() then return end
    if ns.IsNever(itemID) then
        return ns.Print(("%s is on your never-mail list. %s takes it off."):format(link, ns.ClickFor("never").label))
    end
    local first = { bag = bag, slot = slot }
    if action == "item" then return ns.Attach({ { item = itemID, label = link } }, link, first) end
    local kind = ns.KindOf(itemID)
    if not kind then return end
    local label = ns.KindName(kind)
    ns.Attach({ { kind = kind, label = label } }, label, first)
end

-- A mail went out. Returns true when there is more to add for the same recipient.
function ns.AttachSent(name)
    if #wants == 0 then return false end
    run = nil
    wipe(tried)
    if mailTo and not ns.Same(mailTo, name) then
        ns.Print("that mail went to someone else, so the rest is not added.")
        Clear()
        return false
    end
    if Left() == 0 then
        Clear()
        return false
    end
    mailTo = name
    -- the waiting run holds the place, so a click meanwhile only adds to the list
    local waiting = { waits = 0 }
    run = waiting
    C_Timer.After(AFTER_SEND, function()
        if run == waiting then Start(true) end
    end)
    return true
end
