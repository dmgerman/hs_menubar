local obj = {}
obj.__index = obj

-- Metadata
obj.name = "menubar"
obj.version = "1.0"
obj.author = "Muescha, extracted into a spoon by dmgerman"
obj.license = "MIT"

-- Logger
obj.logger = hs.logger.new('hs_menubar', 'warning')

-- ============================================================================
-- Debug Mode
-- ============================================================================

function obj:setLogLevel(level)
  -- Set the logging level
  -- Levels: 'verbose', 'debug', 'info', 'warning', 'error'
  self.logger.setLogLevel(level)
end

-- ============================================================================
-- CORE: MenuBar Item Detection & Enumeration
-- ============================================================================

--- Print children of a menu bar element (for debugging).
-- @param application (hs.application): The application object
-- @param children (table): Array of AXUIElement children
-- @param recursive (boolean): Whether to recursively print children
local function printChildren(application, children, recursive)
    for _, child in ipairs(children) do
        debugElement(child,"child")
        print(application:name())
        print(child.AXRoleDescription)
        debugMenuItem(application, child, "child")
        local role = child:attributeValue("AXRole")
        local subrole = child:attributeValue("AXSubrole")

        if role == "AXMenuBarItem" and subrole == "AXMenuExtra" then
            print("Found NSAccessibilityMenuExtrasMenuBar for application:", application:name())
        end

        if recursive then
            local childs = child:attributeValue("AXChildren")
            debugTable(childs)
            if childs then
                printChildren(application, childs)
            end
        end
    end
end

--- Find the extras menu bar for a given application.
-- @param app (hs.application): The application object
-- @return (AXUIElement or nil): The menu bar children or nil if not found
local function findMenuExtrasMenuBarForApplication(app)
    if app:bundleID() == "com.apple.WebKit.WebContent" then
        return nil
    end

    local axuielement = require("hs.axuielement")
    local appElement = axuielement.applicationElement(app)
    if appElement then
        -- Get the menu bar element
        local menuBar = appElement:attributeValue("AXExtrasMenuBar")
        if menuBar then
            return menuBar
        end
    end

    return nil
end

--- Print all menu items (for debugging).
-- @param menuItems (table): Array of {app, children} tables
local function printMenuItems(menuItems)
    for _, menu in ipairs(menuItems) do
        for _, item in ipairs(menu.children) do
            debugMenuItem(menu.app, item)
        end
    end
end

--- Helper to return a value with leading space or empty string.
-- @param value (string or nil): The value to format
-- @return (string): " value" or ""
function defaultStr(value)
  return value and " " .. value or ""
end

--- Get menu bar items for all running applications.
-- @return (table): Array of {app = application, children = AXUIElement[]}
local function getMenuItemsForAllApps()
    local runningApplications = hs.application.runningApplications()
    local allMenuItems = {}

    for _, app in ipairs(runningApplications) do
        local children = findMenuExtrasMenuBarForApplication(app)
        if children then
            table.insert(allMenuItems, { app = app, children = children })
        end
    end
    return allMenuItems
end

--- Build chooser selection items from menu items.
-- @param appItems (table): Array of {app, children} from getMenuItemsForAllApps()
-- @return (table): {chooserItems = selection[], menuItems = {[key] = element}}
local function getSelection(appItems)
    local FuzzyMatcher = require("Helpers.FuzzyMatcher")
    local selection = {}
    local menuItemsCounter = 0
    local menuItems = {}

    local function addMenuItem(value)
        menuItemsCounter = menuItemsCounter + 1
        local key = tostring(menuItemsCounter)
        menuItems[key] = value
        return key
    end

    for _, menu in ipairs(appItems) do
        for _, item in ipairs(menu.children) do
            local names = item:actionNames()
            if names then
                for i, name in ipairs(names) do
                    if name == 'AXPress' then
                        local appText = defaultStr(menu.app:name())..":"..
                                defaultStr(item.AXTitle) ..
                                defaultStr(item.AXValue) ..
                                defaultStr(item.AXDescription)..
                                defaultStr(item.AXHelp)

                        local appSubText = defaultStr(item:actionDescription(name))

                        local appKey = addMenuItem(item)
                        local bundleID = menu.app:bundleID()
                        local appImage = nil
                        if bundleID then
                            appImage = hs.image.imageFromAppBundle(bundleID)
                        else
                            local path = menu.app:path()
                            if path then
                                appImage = hs.image.iconForFile(path)
                            end
                        end

                        table.insert(selection,
                                {
                                    text = appText,
                                    subText = appSubText,
                                    image = appImage,
                                    element = {
                                        key = appKey,
                                        action = name
                                    }
                                }
                        )
                    end
                end
            end
        end
    end
    return  { chooserItems = selection, menuItems = menuItems }
end

-- ============================================================================
-- PUBLIC API: Interactive MenuBar Chooser
-- ============================================================================

--- Display an interactive chooser for all macOS menu bar items.
-- User can select and activate any menu bar item from any running application.
function obj:show()
    local appItems = getMenuItemsForAllApps()
    local selectionMap = getSelection(appItems)

    local chooserCallback = function(selection)
        if selection then
            local menuItem = selectionMap.menuItems[selection.element.key]
            menuItem:doAXPress()
        end
    end

    local choices = selectionMap.chooserItems
    local chooser = hs.chooser.new(chooserCallback)

    local FuzzyMatcher = require("Helpers.FuzzyMatcher")
    FuzzyMatcher.setChoices(choices, chooser, false, FuzzyMatcher.Sorter.asc)

    chooser:queryChangedCallback(function()
        FuzzyMatcher.setChoices(choices, chooser, false, FuzzyMatcher.Sorter.asc)
    end)

    chooser:rows(20)
    chooser:width(60)
    chooser:show()
end

return obj
