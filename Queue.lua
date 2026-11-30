-- Postmann - Queue.lua
-- Things to mail, put together away from a mailbox. Each of your characters has its own queue, since the items are
-- in its bags. An entry means all stacks of the item, and it leaves the queue when the last of them is sent.
-- db.queue[character][key of the recipient] = { name =, items = { [itemID] = name or true } }

local ADDON, ns = ...

local NEXT_AFTER = 0.8    -- after a send the bags need a moment

local clearing            -- { key =, items = { itemID, ... } }: what leaves the queue when the mail being sent is sent
local posting             -- the key of the recipient whose queue is being posted

---------------------------------------------------------------------------
-- The queue
---------------------------------------------------------------------------
local function Mine(make)
    local me = ns.me
    if not me then return {} end
    local all = ns.db.queue
    if type(all[me]) ~= "table" then
        if not make then return {} end
        all[me] = {}
    end
    return all[me]
end

function ns.RepairQueue()
    local good = {}
    for me, queue in pairs(ns.db.queue) do
        for _, q in pairs(type(queue) == "table" and queue or {}) do
            local items = {}
            for id, name in pairs(type(q) == "table" and type(q.items) == "table" and q.items or {}) do
                id = tonumber(id)
                if id and id > 0 then items[id] = type(name) == "string" and name or true end
            end
            local name = type(q) == "table" and ns.Clean(q.name)
            if name and type(me) == "string" and next(items) ~= nil then
                good[me] = good[me] or {}
                good[me][ns.Key(name)] = { name = name, items = items }
            end
        end
    end
    ns.db.queue = good
end

-- The queue for a name: { name =, items = }, or nil
function ns.QueueFor(name)
    local key = ns.Key(name)
    return key and Mine()[key] or nil
end

-- All of them, by name
function ns.Queues()
    local list = {}
    for _, q in pairs(Mine()) do list[#list + 1] = q end
    table.sort(list, function(a, b) return ns.Key(a.name) < ns.Key(b.name) end)
    return list
end

local function Prune(key)
    local q = Mine()[key]
    if q and next(q.items) == nil then Mine()[key] = nil end
end

-- Returns true when it was new
function ns.QueueAdd(name, itemID, link)
    name = ns.Known(name)
    if not name or not ns.me then return false end
    local mine, key = Mine(true), ns.Key(name)
    local q = mine[key] or { name = name, items = {} }
    if q.items[itemID] then return false end
    q.items[itemID] = link and link:match("%[(.-)%]") or true
    mine[key] = q
    return true
end

function ns.QueueRemove(name, itemID)
    local q = ns.QueueFor(name)
    if not q then return end
    q.items[itemID] = nil
    Prune(ns.Key(name))
end

function ns.QueueClear(name)
    local key = ns.Key(name)
    if key then Mine()[key] = nil end
end

-- Everything in the bags of one category, or of the groups ticked for the name. Returns how many were new.
local function AddFromBags(name, wanted)
    local n = 0
    for id in pairs(ns.BagItems()) do
        if wanted(id) and ns.QueueAdd(name, id) then n = n + 1 end
    end
    return n
end

function ns.QueueKind(name, kind)
    return AddFromBags(name, function(id) return ns.KindOf(id) == kind end)
end

function ns.QueueGroups(name)
    local ticked = {}
    for _, g in ipairs(ns.Groups()) do
        if ns.IsTicked(name, g.id) then ticked[#ticked + 1] = g end
    end
    return AddFromBags(name, function(id)
        for _, g in ipairs(ticked) do
            if g.items[id] then return true end
        end
        return false
    end), #ticked
end

-- Stacks of a queue that are in the bags
function ns.QueueStacks(q, found)
    local n = 0
    for id in pairs(q.items) do
        if found[id] then n = n + found[id].stacks end
    end
    return n
end

function ns.QueueTotal(found)
    local n = 0
    for _, q in ipairs(ns.Queues()) do n = n + ns.QueueStacks(q, found) end
    return n
end

---------------------------------------------------------------------------
-- Posting. You press Send for every mail; the next one is filled when the last one is gone.
---------------------------------------------------------------------------
local function HasAttachments()
    for i = 1, ATTACHMENTS_MAX_SEND or 12 do
        if HasSendMailItem(i) then return true end
    end
    return false
end

-- auto: it goes on by itself after a send
function ns.PostQueue(auto)
    posting = nil
    if not ns.OnSendTab() then return ns.Print("open Send Mail at a mailbox first.") end
    if InCombatLockdown() then return ns.Print("can't add items in combat.") end
    local found = ns.BagItems()
    local q = ns.QueueFor(ns.Recipient())
    if not (q and ns.QueueStacks(q, found) > 0) then
        q = nil
        for _, other in ipairs(ns.Queues()) do
            if ns.QueueStacks(other, found) > 0 then
                q = other
                break
            end
        end
        if not q then
            if #ns.Queues() == 0 then
                return ns.Print(auto and "the queue is posted." or "the queue is empty. /pm queue opens it.")
            end
            return ns.Print("nothing more of the queue is in your bags.")
        end
        -- never send what is attached already to someone else
        if HasAttachments() then
            return ns.Print("this mail has items already. Send it or empty it first.")
        end
        ns.SetRecipient(q.name)
    end
    posting = ns.Key(q.name)
    ns.Attach({ { group = q, label = "the queue" } }, "the queue")
end

-- The mail is on its way: what is attached, and has no more stacks in the bags, is done when it arrives
function ns.QueueSending(name)
    clearing = nil
    local q = ns.QueueFor(name)
    if not q then return end
    local found, items = ns.BagItems(), {}
    for i = 1, ATTACHMENTS_MAX_SEND or 12 do
        if HasSendMailItem(i) then
            local _, id = GetSendMailItem(i)
            if not ns.IsSecret(id) and id and q.items[id] and not found[id] then items[#items + 1] = id end
        end
    end
    clearing = { key = ns.Key(name), items = items }
end

function ns.QueueFailed() clearing = nil end

function ns.QueueSent(name)
    local c = clearing
    clearing = nil
    local key = ns.Key(name)
    if c and c.key == key then
        local q = Mine()[key]
        for _, id in ipairs(c.items) do
            if q then q.items[id] = nil end
        end
        Prune(key)
    end
    if posting and posting ~= key then posting = nil end
end

-- more: the next mail to the same name is being filled already
function ns.QueueGoOn(name, more)
    if not posting or more then return end
    local key = posting
    C_Timer.After(NEXT_AFTER, function()
        if posting ~= key or not ns.OnSendTab() or HasAttachments() then return end
        local to = ns.Recipient()
        -- you have written another name meanwhile
        if to and not ns.Same(to, name) then
            posting = nil
            return
        end
        ns.PostQueue(true)
    end)
end

function ns.QueueStop() posting, clearing = nil, nil end
