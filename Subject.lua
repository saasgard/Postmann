-- Postmann - Subject.lua
-- A mail with only gold gets the amount as its subject, like "12g 50s". Only a subject Postmann wrote itself
-- is ever changed: anything you type stays.

local ADDON, ns = ...

local auto                -- the subject Postmann wrote

-- 125003 -> "12g 50s 3c"
function ns.GoldText(copper)
    local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    local parts = {}
    if g > 0 then parts[#parts + 1] = g .. "g" end
    if s > 0 then parts[#parts + 1] = s .. "s" end
    if c > 0 then parts[#parts + 1] = c .. "c" end
    return table.concat(parts, " ")
end

local function FirstAttachment()
    for i = 1, ATTACHMENTS_MAX_SEND or 12 do
        if HasSendMailItem(i) then
            local name = GetSendMailItem(i)
            return not ns.IsSecret(name) and type(name) == "string" and name or ""
        end
    end
end

function ns.FillSubject()
    local box = SendMailSubjectEditBox
    if not (ns.db and ns.db.goldSubject and box and SendMailMoney and MoneyInputFrame_GetCopper and ns.OnSendTab()) then
        return
    end
    local subject = box:GetText()
    if ns.IsSecret(subject) or subject ~= "" and subject ~= auto then return end
    local text = ""
    local item = FirstAttachment()
    if item then
        -- items came after the gold: the subject the game would have written
        if subject == "" then return end
        text = item
    elseif not (SendMailCODButton and SendMailCODButton:GetChecked()) then
        local copper = tonumber(MoneyInputFrame_GetCopper(SendMailMoney)) or 0
        if copper > 0 then text = ns.GoldText(copper) end
    end
    auto = not item and text ~= "" and text or nil
    if text ~= subject then box:SetText(text) end
end

function ns.HookSubject()
    for _, name in ipairs({ "SendMailMoneyGold", "SendMailMoneySilver", "SendMailMoneyCopper" }) do
        local box = _G[name]
        if box then box:HookScript("OnTextChanged", ns.FillSubject) end
    end
    for _, name in ipairs({ "SendMailSendMoneyButton", "SendMailCODButton" }) do
        local b = _G[name]
        if b then b:HookScript("OnClick", ns.FillSubject) end
    end
    local events = CreateFrame("Frame")
    events:RegisterEvent("MAIL_SEND_INFO_UPDATE")
    events:SetScript("OnEvent", ns.FillSubject)
    ns.subjectEvents = events
end

function ns.SubjectReset() auto = nil end
