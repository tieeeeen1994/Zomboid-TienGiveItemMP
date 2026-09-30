require "TienGiveItemMP_Core"

TienGiveItemMP.Options = {}

local Options = TienGiveItemMP.Options
local OPTIONS_ID = "TienGiveItemMP"

Options.MENU_LAYOUT = "menuLayout"
Options.NOTIFY_RECEIVED = "notifyReceived"
Options.NOTIFY_GIVEN = "notifyGiven"
Options.LAYOUT_SUBMENU = 1
Options.LAYOUT_ROOT = 2

local function getOption(id)
    if not PZAPI or not PZAPI.ModOptions then
        return nil
    end
    local options = PZAPI.ModOptions:getOptions(OPTIONS_ID)
    return options and options:getOption(id)
end

function Options.IsRootLayout()
    local option = getOption(Options.MENU_LAYOUT)
    return option ~= nil and option:getValue() == Options.LAYOUT_ROOT
end

function Options.IsEnabled(id)
    local option = getOption(id)
    if not option then
        return true
    end
    return option:getValue() ~= false
end

if PZAPI and PZAPI.ModOptions then
    local options = PZAPI.ModOptions:create(OPTIONS_ID, getText("UI_TienGiveItemMP_Title"))

    options:addTitle(getText("UI_TienGiveItemMP_MenuTitle"))
    options:addDescription("UI_TienGiveItemMP_Description")
    options:addSeparator()

    local layout = options:addComboBox(Options.MENU_LAYOUT, getText("UI_TienGiveItemMP_MenuLayout"),
        getText("UI_TienGiveItemMP_MenuLayout_tooltip"))
    layout:addItem("UI_TienGiveItemMP_MenuLayout_Submenu", true)
    layout:addItem("UI_TienGiveItemMP_MenuLayout_Root", false)

    options:addTickBox(Options.NOTIFY_RECEIVED, getText("UI_TienGiveItemMP_NotifyReceived"), true,
        getText("UI_TienGiveItemMP_NotifyReceived_tooltip"))
    options:addTickBox(Options.NOTIFY_GIVEN, getText("UI_TienGiveItemMP_NotifyGiven"), true,
        getText("UI_TienGiveItemMP_NotifyGiven_tooltip"))
end
