std = "lua51"
max_line_length = false
exclude_files = { ".luacheckrc", "tests" }
ignore = { "212", "43.", "211/ADDON", "211/_.*" }
globals = { "PostmannDB", "SLASH_POSTMANN1", "SLASH_POSTMANN2", "SlashCmdList", "UISpecialFrames" }
read_globals = {
    "issecretvalue", "UnitName", "UnitClass", "UnitFactionGroup", "SendMailFrame", "SendMailNameEditBox", "MailFrame",
    "C_Timer", "C_Container", "C_Texture", "CreateFrame", "hooksecurefunc", "HasSendMailItem", "ATTACHMENTS_MAX_SEND",
    "NUM_TOTAL_EQUIPPED_BAG_SLOTS", "NUM_BAG_SLOTS", "InCombatLockdown", "CursorHasItem", "GetMouseButtonClicked",
    "IsControlKeyDown", "IsAltKeyDown", "IsShiftKeyDown", "UIParent", "GameTooltip", "RAID_CLASS_COLORS", "LOCALIZED_CLASS_NAMES_MALE", "TooltipDataProcessor", "Enum", "wipe",
    "NineSliceUtil", "C_Item", "GetCursorInfo", "GetCursorPosition", "IsMouseButtonDown", "C_Item", "SendMailMailButton", "IsInGuild", "GetNumGuildMembers", "GetGuildRosterInfo", "PlaySound", "SOUNDKIT", "C_Mail", "InboxFrame", "OpenAllMail", "GetSendMailItem", "InboxTooMuchMail", "GetMoneyString", "GetMoney", "GetInboxHeaderInfo", "GetInboxInvoiceInfo", "GetInboxNumItems",
    "GetInboxItem", "HasInboxItem", "TakeInboxItem", "TakeInboxMoney", "ATTACHMENTS_MAX_RECEIVE", "GetTime", "CheckInbox", "WOW_PROJECT_ID", "WOW_PROJECT_MAINLINE", "WOW_PROJECT_CAMELOT", "GetRealmName", "GetNormalizedRealmName", "GetAutoCompleteRealms", "C_AutoComplete", "NumberFontNormalHuge", "MailFramePortrait", "BackdropTemplateMixin", "GameFontNormal", "GameFontNormalSmall", "GameFontHighlight",
    "GameFontHighlightSmall", "time", "InboxItemCanDelete", "ReturnInboxItem", "INBOXITEMS_TO_DISPLAY", "InboxFrame_Update", "SendMailSubjectEditBox", "SendMailMoney",
    "SendMailCODButton", "MoneyInputFrame_GetCopper", "ClearCursor", "_G",
}
