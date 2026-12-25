-- Gearhouse Control Panel - Pure Lua implementation with section containers
local addonName, addon = ...

-- Get references from addon namespace
local saveHard = addon.saveHard
local saveBase = addon.saveBase
local globalConfig = addon.globalConfig

-- UI Constants (from style guide)
local UI_CONSTANTS = {
    -- Spacing
    SPACING_TINY = 5,
    SPACING_SMALL = 10,
    SPACING_MEDIUM = 20,
    SPACING_LARGE = 30,
    SPACING_SECTION = 40,
    
    -- Layout
    CONTENT_PADDING = 10,
    INDENT_WIDTH = 10,
    ROW_HEIGHT = 30,
    COLUMN_GAP = 20,
    
    -- Window dimensions
    CONTROL_PANEL_WIDTH = 620,  -- Extended for tab panel
    CONTROL_PANEL_HEIGHT = 690,
    TAB_PANEL_WIDTH = 120,
    CONTENT_WIDTH = 500,
    COLUMN_LEFT_X = 10,
    COLUMN_RIGHT_X = 250,
    
    -- Colors
    COLOR_DIVIDER = {0.4, 0.4, 0.4, 0.8},
    COLOR_BACKGROUND = {0, 0, 0, 0.5},
    
    -- Sizes
    BUTTON_HEIGHT = 25,
    EDITBOX_WIDTH = 60,
    CHECKBOX_SIZE = 20
}

-- Staging config for cancel/revert functionality (saveSoft)
local saveSoft = {}

-- Forward declare controls table
local controls

-- Control Registration System for automatic refresh
local registeredControls = {}
local currentRegistrationTab = nil  -- Track which tab we're registering controls for

-- Register a control for automatic refresh
local function RegisterControl(control, configPath, controlType, metadata)
    metadata = metadata or {}
    table.insert(registeredControls, {
        control = control,
        configPath = configPath,  -- e.g., "target.showAltResource"
        controlType = controlType,  -- "checkbox", "dropdown", "editbox", "colorbutton"
        metadata = metadata,  -- Additional info like dependsOn, affects, etc.
        updateFunc = metadata.updateFunc,  -- Optional custom update function
        tab = currentRegistrationTab  -- Track which tab this control belongs to
    })
end

-- Get value from config using path like "target.showAltResource"
local function GetConfigValue(config, path)
    local keys = {}
    for key in string.gmatch(path, "([^.]+)") do
        table.insert(keys, key)
    end

    local value = config
    for _, key in ipairs(keys) do
        if not value then return nil end
        value = value[key]
    end
    return value
end

-- Forward declare UpdateOptionRowStates
local UpdateOptionRowStates

-- Refresh all registered controls from current config (optionally for a specific tab)
local function RefreshAllControls(tabFilter)
    for _, entry in ipairs(registeredControls) do
        -- Skip controls from other tabs if a filter is specified
        if not (tabFilter and entry.tab and entry.tab ~= tabFilter) then
            local value = GetConfigValue(saveSoft, entry.configPath)

            -- Update control even if value is nil/false (checkboxes need false values)
            if value ~= nil or entry.controlType == "checkbox" then
                -- Update control based on type
                if entry.controlType == "checkbox" then
                    entry.control:SetChecked(value)
                elseif entry.controlType == "dropdown" then
                    UIDropDownMenu_SetText(entry.control, value)
                elseif entry.controlType == "editbox" then
                    entry.control:SetText(tostring(value))
                elseif entry.controlType == "colorbutton" then
                    entry.control:UpdateColor(value)
                elseif entry.updateFunc then
                    entry.updateFunc(entry.control, value)
                end

                -- Handle dependencies - gray out controls that depend on unchecked checkboxes
                if entry.metadata.dependsOn then
                    local dependValue = GetConfigValue(saveSoft, entry.metadata.dependsOn)
                    local shouldEnable = dependValue == true

                    -- Apply enable/disable visual state
                    if entry.control.SetAlpha then
                        entry.control:SetAlpha(shouldEnable and 1 or 0.5)
                    end
                    if entry.control.SetEnabled then
                        entry.control:SetEnabled(shouldEnable)
                    end
                end
            end
        end
    end

    -- Update special compound controls (like option rows with checkboxes)
    if UpdateOptionRowStates then
        UpdateOptionRowStates()
    end
end

-- Update the visual state of option rows (for width/height/color options with "use global" checkboxes)
UpdateOptionRowStates = function()
    -- This handles the special case of option rows that have a checkbox controlling their state
    local frameTypes = {"player", "target", "pet"}
    local optionTypes = {
        {key = "width", useGlobal = "useGlobalWidth"},
        {key = "height", useGlobal = "useGlobalHeight"},
        {key = "healthColor", useGlobal = "useGlobalHealthColor"},
        {key = "resourceColor", useGlobal = "useGlobalResourceColor"}
    }

    for _, frameType in ipairs(frameTypes) do
        if controls[frameType] then
            for _, option in ipairs(optionTypes) do
                local row = controls[frameType][option.key]
                if row and row.checkbox then
                    local useGlobal = saveSoft[frameType] and saveSoft[frameType][option.useGlobal]
                    local isCustom = not useGlobal

                    -- Update checkbox
                    row.checkbox:SetChecked(isCustom)

                    -- Update label
                    if row.label then
                        row.label:SetAlpha(isCustom and 1 or 0.8)
                        if isCustom then
                            row.label:SetTextColor(1, 0.82, 0)
                        else
                            row.label:SetTextColor(0.5, 0.5, 0.5)
                        end
                    end

                    -- Update input/colorBtn
                    local control = row.input or row.colorBtn
                    if control then
                        control:SetAlpha(isCustom and 1 or 0.8)
                    end
                end
            end
        end
    end
end

-- Clear all registered controls (useful when switching tabs)
local function ClearRegisteredControls()
    registeredControls = {}
end

-- Expose saveSoft to addon namespace for frame position updates
addon.getSaveSoft = function()
    if GH_ControlFrame and GH_ControlFrame:IsShown() then
        return saveSoft
    end
    return nil
end

-- Position display update function removed - frames are no longer draggable

-- Initialize controls table
controls = {
    global = {},
    player = {},
    target = {},
    pet = {}
}

-- Helper to create a section container that holds header and all option rows
local function CreateSectionContainer(parent, x, y)
    local section = CreateFrame("Frame", nil, parent)
    section:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    section:SetPoint("RIGHT", parent, "RIGHT", -x, 0)
    section.isExpanded = true  -- Default to expanded
    section.rows = {}  -- Store child rows for show/hide
    -- Height will be set after adding children
    return section
end

-- Helper to make a header row collapsible
local function MakeHeaderCollapsible(headerRow, section, sectionName)
    -- Make the header row clickable
    headerRow:EnableMouse(true)
    
    -- Add background texture with Gloss bar texture
    local bg = headerRow:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(headerRow)
    bg:SetTexture(addon.BAR_TEXTURES["Gloss"])
    bg:SetVertexColor(0.176, 0.176, 0.176, 1)  -- #2D2D2D in RGB
    
    -- Add highlight texture for hover
    local highlight = headerRow:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints(headerRow)
    highlight:SetColorTexture(1, 1, 1, 0.1)
    
    -- Toggle function
    local function ToggleSection()
        section.isExpanded = not section.isExpanded
        
        if section.isExpanded then
            -- Show all child rows
            for _, row in ipairs(section.rows) do
                row:Show()
            end
        else
            -- Hide all child rows
            for _, row in ipairs(section.rows) do
                row:Hide()
            end
        end
        
        -- Recalculate section height
        if section.isExpanded then
            section:SetHeight(section.expandedHeight or 100)
        else
            section:SetHeight(UI_CONSTANTS.ROW_HEIGHT)  -- Just header height when collapsed
        end
        
        -- Recalculate all section positions
        local content = section:GetParent()
        if content then
            local currentY = -10  -- Start position
            local sections = {}
            
            -- Collect all sections
            for i = 1, content:GetNumChildren() do
                local child = select(i, content:GetChildren())
                if child.expandedHeight then  -- It's a section
                    table.insert(sections, child)
                end
            end
            
            -- Sort sections by their original position (top to bottom)
            table.sort(sections, function(a, b)
                local _, _, _, _, aY = a:GetPoint(1)
                local _, _, _, _, bY = b:GetPoint(1)
                return aY > bY  -- More negative Y means lower on screen
            end)
            
            -- Reposition all sections
            for _, sec in ipairs(sections) do
                sec:ClearAllPoints()
                sec:SetPoint("TOPLEFT", content, "TOPLEFT", 0, currentY)
                sec:SetPoint("RIGHT", content, "RIGHT", 0, 0)
                currentY = currentY - sec:GetHeight() - UI_CONSTANTS.CONTENT_PADDING
                
                -- Handle divider if this is after global section
                local parent = sec:GetParent()
                if sec == sections[1] and parent.divider1 then
                    parent.divider1:ClearAllPoints()
                    parent.divider1:SetPoint("LEFT", parent, "LEFT", 10, 0)
                    parent.divider1:SetPoint("RIGHT", parent, "RIGHT", -10, 0)
                    parent.divider1:SetPoint("TOP", sec, "BOTTOM", 0, -UI_CONSTANTS.CONTENT_PADDING)
                    currentY = currentY - UI_CONSTANTS.CONTENT_PADDING  -- Extra space for divider
                end
            end
            
            -- Update scroll frame height
            local totalHeight = math.abs(currentY) + UI_CONSTANTS.CONTENT_PADDING
            content:SetHeight(totalHeight)
        end
    end
    
    -- Click handler
    headerRow:SetScript("OnMouseDown", ToggleSection)
    
    -- Store toggle function for external use
    section.Toggle = ToggleSection
end

-- Helper to create a row within a section
local function CreateRowInSection(parent, y, width)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(width or 480, UI_CONSTANTS.ROW_HEIGHT)
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
    return row
end

-- Create color picker button with preset dropdown
local function CreateColorButton(parent, colorTable, onChange)
    -- Create container frame for both buttons
    local container = CreateFrame("Frame", nil, parent)
    container:SetSize(45, 20)  -- Width for swatch + dropdown arrow

    -- Main color swatch button
    local button = CreateFrame("Button", nil, container)
    button:SetSize(20, 20)
    button:SetPoint("LEFT", container, "LEFT", 0, 0)

    -- Create border
    button.border = button:CreateTexture(nil, "BACKGROUND")
    button.border:SetPoint("TOPLEFT", -1, 1)
    button.border:SetPoint("BOTTOMRIGHT", 1, -1)
    button.border:SetColorTexture(0, 0, 0, 1)

    -- Create color swatch
    button.tex = button:CreateTexture(nil, "ARTWORK")
    button.tex:SetPoint("TOPLEFT", 1, -1)
    button.tex:SetPoint("BOTTOMRIGHT", -1, 1)
    button.tex:SetColorTexture(unpack(colorTable))

    -- Store reference to color table
    container.colorTable = colorTable
    button.colorTable = colorTable
    
    -- Dropdown arrow button
    local dropdown = CreateFrame("Button", nil, container)
    dropdown:SetSize(20, 20)
    dropdown:SetPoint("LEFT", button, "RIGHT", 2, 0)
    dropdown:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up")
    dropdown:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Down")
    dropdown:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    
    -- Update function
    container.UpdateColor = function(self, newColorTable)
        if newColorTable then
            self.colorTable = newColorTable
            button.colorTable = newColorTable
        end
        button.tex:SetColorTexture(unpack(self.colorTable))
    end
    
    -- Helper function to check if colors match
    local function ColorsMatch(c1, c2)
        return math.abs(c1[1] - c2[1]) < 0.01 and 
               math.abs(c1[2] - c2[2]) < 0.01 and 
               math.abs(c1[3] - c2[3]) < 0.01
    end
    
    -- Dropdown menu for preset colors
    dropdown:SetScript("OnClick", function(self)
        local menu = CreateFrame("Frame", "GH_ColorPresetMenu", UIParent, "UIDropDownMenuTemplate")
        
        UIDropDownMenu_Initialize(menu, function(_, level)
            -- Add preset colors
            local presets = {}
            for key, color in pairs(addon.GH_COLORS) do
                local name = "GH " .. key:sub(4):gsub("(%a)([%w]*)", function(a, b) return a:upper() .. b:lower() end)
                table.insert(presets, {name = name, color = color})
            end
            table.sort(presets, function(a, b) return a.name < b.name end)
            
            for _, preset in ipairs(presets) do
                local info = UIDropDownMenu_CreateInfo()
                info.text = preset.name
                info.colorCode = string.format("|cFF%02X%02X%02X", 
                    preset.color[1] * 255, 
                    preset.color[2] * 255, 
                    preset.color[3] * 255)
                info.func = function()
                    container.colorTable[1] = preset.color[1]
                    container.colorTable[2] = preset.color[2]
                    container.colorTable[3] = preset.color[3]
                    button.tex:SetColorTexture(unpack(preset.color))
                    if onChange then
                        onChange(unpack(preset.color))
                    end
                    CloseDropDownMenus()
                end
                -- Add checkmark if this is the current color
                if ColorsMatch(container.colorTable, preset.color) then
                    info.checked = true
                end
                UIDropDownMenu_AddButton(info, level)
            end
            
            -- Add separator
            UIDropDownMenu_AddSeparator(level)
            
            -- Add custom color option
            local info = UIDropDownMenu_CreateInfo()
            info.text = "Custom..."
            info.func = function()
                CloseDropDownMenus()
                -- Trigger the color picker
                button:Click()
            end
            info.notCheckable = true
            UIDropDownMenu_AddButton(info, level)
        end, "MENU")
        
        ToggleDropDownMenu(1, nil, menu, dropdown, 0, 0)
    end)
    
    -- Original color picker on swatch click
    button:SetScript("OnClick", function()
        local r, g, b = unpack(container.colorTable)
        
        local info = {
            r = r,
            g = g,
            b = b,
            hasOpacity = false,
            swatchFunc = function()
                local newR, newG, newB
                
                if ColorPickerFrame.Content and ColorPickerFrame.Content.ColorPicker then
                    newR, newG, newB = ColorPickerFrame.Content.ColorPicker:GetColorRGB()
                end
                
                if not newR then
                    newR, newG, newB = ColorPickerFrame:GetColorRGB()
                end
                
                if newR and newG and newB then
                    container.colorTable[1], container.colorTable[2], container.colorTable[3] = newR, newG, newB
                    button.tex:SetColorTexture(newR, newG, newB)
                    if onChange then
                        onChange(newR, newG, newB)
                    end
                end
            end,
            cancelFunc = function()
                container.colorTable[1], container.colorTable[2], container.colorTable[3] = r, g, b
                button.tex:SetColorTexture(r, g, b)
                if onChange then
                    onChange(r, g, b)
                end
            end
        }
        
        ColorPickerFrame:SetupColorPickerAndShow(info)
    end)

    -- Add UpdateColor method to the container for refresh functionality
    container.UpdateColor = function(self, newColorTable)
        if newColorTable and type(newColorTable) == "table" then
            -- Update the reference to point to the new color table
            container.colorTable = newColorTable
            button.colorTable = newColorTable
            button.tex:SetColorTexture(newColorTable[1] or 1, newColorTable[2] or 1, newColorTable[3] or 1)
        end
    end

    return container
end

-- Create a row with checkbox and optional controls (now relative to section parent)
local function CreateOptionRow(parent, xOffset, yOffset, frameType, optionType)
    local row = CreateRowInSection(parent, yOffset, 480)
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", xOffset, yOffset)
    
    -- Checkbox for using custom vs global (not needed for position fields)
    local checkbox
    if optionType ~= "positionX" and optionType ~= "positionY" then
        checkbox = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
        checkbox:SetSize(UI_CONSTANTS.CHECKBOX_SIZE, UI_CONSTANTS.CHECKBOX_SIZE)
        checkbox:SetPoint("LEFT", row, "LEFT", 0, 0)
    end
    
    -- Label
    local label = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    if checkbox then
        label:SetPoint("LEFT", checkbox, "RIGHT", 5, 0)
    else
        label:SetPoint("LEFT", row, "LEFT", 0, 0)
    end
    
    -- Create label text
    local labelText = ""
    if optionType == "width" then
        labelText = "Width:"
    elseif optionType == "height" then
        labelText = "Height:"
    elseif optionType == "healthColor" then
        labelText = "Health color:"
    elseif optionType == "resourceColor" then
        labelText = "Resource color:"
    elseif optionType == "positionX" then
        labelText = "Position X:"
    elseif optionType == "positionY" then
        labelText = "Position Y:"
    end
    label:SetText(labelText)
    
    if optionType == "width" or optionType == "height" then
        local configKey = optionType == "width" and "useGlobalWidth" or "useGlobalHeight"
        checkbox:SetChecked(not saveSoft[frameType][configKey])
        
        local input = CreateFrame("EditBox", nil, row, "InputBoxTemplate")
        input:SetSize(UI_CONSTANTS.EDITBOX_WIDTH, 20)
        -- Right-align based on column position
        local rightEdge = isRightColumn and 430 or 200
        input:SetPoint("RIGHT", row, "LEFT", rightEdge, 0)
        input:SetAutoFocus(false)
        input:SetText(tostring(saveSoft[frameType][optionType]))
        
        local isCustom = not saveSoft[frameType][configKey]
        label:SetAlpha(isCustom and 1 or 0.8)
        input:SetAlpha(isCustom and 1 or 0.8)
        if not isCustom then
            label:SetTextColor(0.5, 0.5, 0.5)
        end
        
        checkbox:SetScript("OnClick", function(self)
            saveSoft[frameType][configKey] = not self:GetChecked()
            label:SetAlpha(self:GetChecked() and 1 or 0.8)
            input:SetAlpha(self:GetChecked() and 1 or 0.8)
            if self:GetChecked() then
                label:SetTextColor(1, 0.82, 0)
            else
                label:SetTextColor(0.5, 0.5, 0.5)
            end
            addon.ApplyConfig(saveSoft)
        end)
        
        local function SaveInputValue(self)
            saveSoft[frameType][optionType] = tonumber(self:GetText()) or (optionType == "width" and 200 or 60)
            addon.ApplyConfig(saveSoft)
        end
        input:SetScript("OnEnterPressed", function(self)
            SaveInputValue(self)
            self:ClearFocus()
        end)
        input:SetScript("OnEditFocusLost", function(self)
            SaveInputValue(self)
        end)
        input:SetScript("OnEscapePressed", function(self)
            self:ClearFocus()
            if GH_ControlFrame then
                GH_ControlFrame:Hide()
            end
        end)
        
        row.checkbox = checkbox
        row.input = input
        
    elseif optionType == "healthColor" or optionType == "resourceColor" then
        local configKey = optionType == "healthColor" and "useGlobalHealthColor" or "useGlobalResourceColor"
        checkbox:SetChecked(not saveSoft[frameType][configKey])
        
        local colorBtn = CreateColorButton(row, saveSoft[frameType][optionType], function(r, g, b)
            -- Update saveSoft directly when color changes
            saveSoft[frameType][optionType][1] = r
            saveSoft[frameType][optionType][2] = g
            saveSoft[frameType][optionType][3] = b
            -- Apply changes immediately
            addon.ApplyConfig(saveSoft)
        end)
        -- Right-align based on column position
        local rightEdge = isRightColumn and 430 or 200
        colorBtn:SetPoint("RIGHT", row, "LEFT", rightEdge, 0)
        
        local isCustom = not saveSoft[frameType][configKey]
        label:SetAlpha(isCustom and 1 or 0.8)
        colorBtn:SetAlpha(isCustom and 1 or 0.8)
        if not isCustom then
            label:SetTextColor(0.5, 0.5, 0.5)
        end
        
        checkbox:SetScript("OnClick", function(self)
            saveSoft[frameType][configKey] = not self:GetChecked()
            label:SetAlpha(self:GetChecked() and 1 or 0.8)
            colorBtn:SetAlpha(self:GetChecked() and 1 or 0.8)
            if self:GetChecked() then
                label:SetTextColor(1, 0.82, 0)
            else
                label:SetTextColor(0.5, 0.5, 0.5)
            end
            addon.ApplyConfig(saveSoft)
        end)
        
        row.checkbox = checkbox
        row.colorBtn = colorBtn
        
    elseif optionType == "positionX" or optionType == "positionY" then
        local input = CreateFrame("EditBox", nil, row, "InputBoxTemplate")
        input:SetSize(UI_CONSTANTS.EDITBOX_WIDTH, 20)
        -- Right-align based on column position  
        local rightEdge = isRightColumn and 430 or 200
        input:SetPoint("RIGHT", row, "LEFT", rightEdge, 0)
        input:SetAutoFocus(false)
        input:SetNumeric(false)
        
        local fieldName = optionType
        
        input.UpdateValue = function(self, value)
            self:SetText("")
            self:SetCursorPosition(0)
            self:Insert(tostring(value or 0))
        end
        
        input:UpdateValue(saveSoft[frameType][fieldName] or 0)
        
        local function SaveFieldValue(self)
            saveSoft[frameType][fieldName] = tonumber(self:GetText()) or 0
            addon.ApplyConfig(saveSoft)
        end
        input:SetScript("OnEnterPressed", function(self)
            SaveFieldValue(self)
            self:ClearFocus()
        end)
        input:SetScript("OnEscapePressed", function(self)
            self:ClearFocus()
            if GH_ControlFrame then
                GH_ControlFrame:Hide()
            end
        end)
        input:SetScript("OnEditFocusGained", function(self)
            self:HighlightText()
        end)
        input:SetScript("OnEditFocusLost", function(self)
            self:HighlightText(0, 0)
            SaveFieldValue(self)
        end)
        
        row.input = input
    end
    
    row.label = label
    return row
end

-- ApplyConfig is now in gearhouse.lua as addon.ApplyConfig

-- Create the main control panel
local function CreateControlPanel()
    -- Main frame (extended width for tab panel)
    local frame = CreateFrame("Frame", "GH_ControlFrame", UIParent, "BasicFrameTemplateWithInset")
    frame:SetSize(UI_CONSTANTS.CONTROL_PANEL_WIDTH, 600)
    frame:SetPoint("CENTER")
    frame:EnableMouse(true)
    frame:EnableKeyboard(true)
    frame:SetFrameStrata("HIGH")
    frame:SetFrameLevel(100)
    frame:Hide()

    -- Make frame movable
    frame:SetMovable(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:SetClampedToScreen(true)

    -- OnHide handler - no need to clear registered controls
    -- The controls persist anyway and we need the registry for RefreshAllControls to work
    frame:SetScript("OnHide", function()
        -- Nothing needed here currently
    end)

    -- Title
    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
    title:SetPoint("TOP", frame, "TOP", 0, -5)  -- Center across entire frame
    title:SetText("Gearhouse Control")
    
    -- Create tab panel
    local tabPanel = CreateFrame("Frame", "$parentTabPanel", frame)
    tabPanel:SetPoint("TOPLEFT", frame, "TOPLEFT", UI_CONSTANTS.CONTENT_PADDING, -30)  -- Same vertical position as scrollFrame
    tabPanel:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", UI_CONSTANTS.CONTENT_PADDING, 10)  -- Extended down to frame bottom padding
    tabPanel:SetWidth(UI_CONSTANTS.TAB_PANEL_WIDTH - UI_CONSTANTS.CONTENT_PADDING * 2)  -- Account for padding
    
    -- Tab panel (no background color)
    
    -- Vertical border between tab panel and content
    local vertBorder = frame:CreateTexture(nil, "ARTWORK", nil, -1)  -- ARTWORK layer, sublevel -1 (below other artwork)
    vertBorder:SetWidth(2)  -- Slightly thicker for border appearance
    vertBorder:SetColorTexture(0.25, 0.25, 0.25, 1)  -- Darker grey
    vertBorder:SetPoint("TOP", frame, "TOPLEFT", UI_CONSTANTS.TAB_PANEL_WIDTH, -31)  -- 5px more padding from top
    vertBorder:SetPoint("BOTTOM", frame, "BOTTOMLEFT", UI_CONSTANTS.TAB_PANEL_WIDTH, 10)  -- 5px more padding from bottom
    
    -- Forward declare BuildTabContent function
    local BuildTabContent
    
    -- Create content containers storage
    local tabContents = {}
    
    -- Tab data structure
    local tabs = {
        {name = "Units", active = true},
        {name = "Sounds", active = false},
        {name = "Frames", active = false},
        {name = "Camera", active = false},
        {name = "Misc", active = false},
        {name = "Profiles", active = false}
        -- Future tabs can be added here: {name = "Bars"}, {name = "Auras"}, etc.
    }
    
    local tabButtons = {}
    local activeTab = "Units"
    
    -- Create tab buttons
    local tabY = -10
    for i, tabData in ipairs(tabs) do
        local tabButton = CreateFrame("Button", nil, tabPanel)
        tabButton:SetSize(100, 20)  -- Reduced height from 30 to 20
        tabButton:SetPoint("TOP", tabPanel, "TOP", 0, tabY)
        
        -- Tab background (grey like section headers when active)
        local tabBg = tabButton:CreateTexture(nil, "BACKGROUND")
        tabBg:SetAllPoints()
        tabBg:SetTexture(addon.BAR_TEXTURES["Gloss"])
        if tabData.active then
            tabBg:SetVertexColor(0.176, 0.176, 0.176, 1)  -- Active tab color
        else
            tabBg:SetVertexColor(0.1, 0.1, 0.1, 0.5)  -- Inactive tab color
        end
        tabButton.bg = tabBg
        
        -- Tab text (left-justified)
        local tabText = tabButton:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        tabText:SetPoint("LEFT", tabButton, "LEFT", 10, 0)  -- Left-justified with 10px padding
        tabText:SetText(tabData.name)
        if tabData.active then
            tabText:SetTextColor(1, 0.82, 0, 1)  -- System default yellow (like quest titles)
        else
            tabText:SetTextColor(0.7, 0.7, 0.7, 1)  -- Grey for inactive
        end
        tabButton.text = tabText
        
        -- Highlight on hover
        local highlight = tabButton:CreateTexture(nil, "HIGHLIGHT")
        highlight:SetAllPoints()
        highlight:SetColorTexture(1, 1, 1, 0.1)
        
        tabButton.tabName = tabData.name
        tabButtons[tabData.name] = tabButton
        
        -- Tab switching logic
        tabButton:SetScript("OnClick", function(self)
            -- Skip if already showing this tab's content
            if tabContents[self.tabName] and tabContents[self.tabName]:IsShown() then 
                return 
            end
            
            -- Update visual state of tabs
            for name, btn in pairs(tabButtons) do
                if name == self.tabName then
                    btn.bg:SetVertexColor(0.176, 0.176, 0.176, 1)  -- Active
                    btn.text:SetTextColor(1, 0.82, 0, 1)  -- System yellow
                else
                    btn.bg:SetVertexColor(0.1, 0.1, 0.1, 0.5)  -- Inactive
                    btn.text:SetTextColor(0.7, 0.7, 0.7, 1)  -- Grey
                end
            end
            
            -- Switching tabs discards unsaved changes (reverts to saved values)
            saveSoft = addon.deepCopy(saveHard)
            addon.ApplyConfig(saveHard)  -- Apply saved settings

            -- Clear registered controls to prevent memory leak
            ClearRegisteredControls()

            -- Update active tab and rebuild content
            activeTab = self.tabName
            BuildTabContent(activeTab)
        end)
        
        tabY = tabY - 25  -- Space for next tab (reduced from 35 to 25)
    end
    
    -- Create ScrollFrame (shifted right for tab panel)
    local scrollFrame = CreateFrame("ScrollFrame", "$parentScrollFrame", frame, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", frame, "TOPLEFT", UI_CONSTANTS.TAB_PANEL_WIDTH + UI_CONSTANTS.CONTENT_PADDING, -30)
    scrollFrame:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -UI_CONSTANTS.CONTENT_PADDING - 26, 10) -- Extended down, -26 for scrollbar width
    
    -- Create the scrollable content frame
    local content = CreateFrame("Frame", "$parentContent", scrollFrame)
    content:SetWidth(UI_CONSTANTS.CONTENT_WIDTH - 40)  -- Account for padding and scrollbar
    scrollFrame:SetScrollChild(content)
    
    -- Initialize staging config from saved values
    saveSoft = addon.deepCopy(addon.saveHard)  -- Initialize saveSoft with current config
    
    -- Store references for content rebuilding
    local globalSection, playerSection, targetSection, petSection
    
    -- Define BuildTabContent function
    BuildTabContent = function(tabName)
        -- Hide all tab contents
        for name, container in pairs(tabContents) do
            if container then
                container:Hide()
            end
        end

        -- Create the requested tab content if it doesn't exist
        if not tabContents[tabName] then
            tabContents[tabName] = CreateFrame("Frame", nil, content)
            tabContents[tabName]:SetAllPoints(content)
            
            if tabName == "Units" then
                currentRegistrationTab = "Units"  -- Set the tab we're registering for
                local container = tabContents[tabName]
                local currentY = -10
                -- GLOBAL SETTINGS SECTION
                globalSection = CreateSectionContainer(container, 0, currentY)
            local sectionY = 0
    
            -- Global Settings header row
            local globalHeaderRow = CreateRowInSection(globalSection, sectionY)
            local globalHeader = globalHeaderRow:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
            globalHeader:SetPoint("LEFT", globalHeaderRow, "LEFT", 10, 0)
            globalHeader:SetText("Global Settings")
            MakeHeaderCollapsible(globalHeaderRow, globalSection, "global")
            sectionY = sectionY - UI_CONSTANTS.SPACING_LARGE
    
            -- Global Settings Row 1: Width and Height
            local globalRow1 = CreateRowInSection(globalSection, sectionY)
            globalRow1:SetPoint("TOPLEFT", globalSection, "TOPLEFT", 20, sectionY)
            table.insert(globalSection.rows, globalRow1)
            
            local widthLabel = globalRow1:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            widthLabel:SetPoint("LEFT", globalRow1, "LEFT", 0, 0)
            widthLabel:SetText("Width:")
            
            local widthInput = CreateFrame("EditBox", nil, globalRow1, "InputBoxTemplate")
            widthInput:SetSize(UI_CONSTANTS.EDITBOX_WIDTH, 20)
            widthInput:SetPoint("RIGHT", globalRow1, "LEFT", 200, 0)  -- Right-align at 200px from left edge
            widthInput:SetText(tostring(saveSoft.global.width))
            widthInput:SetAutoFocus(false)
            local function SaveWidthValue(self)
                saveSoft.global.width = tonumber(self:GetText()) or 200
                addon.ApplyConfig(saveSoft)
            end
            widthInput:SetScript("OnEnterPressed", function(self)
                SaveWidthValue(self)
                self:ClearFocus()
            end)
            widthInput:SetScript("OnEditFocusLost", function(self)
                SaveWidthValue(self)
            end)
            widthInput:SetScript("OnEscapePressed", function(self)
                self:ClearFocus()
                frame:Hide()
            end)
            controls.global.width = widthInput
            RegisterControl(widthInput, "global.width", "editbox")

            local heightLabel = globalRow1:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            heightLabel:SetPoint("LEFT", globalRow1, "LEFT", 230, 0)
            heightLabel:SetText("Height:")
            
            local heightInput = CreateFrame("EditBox", nil, globalRow1, "InputBoxTemplate")
            heightInput:SetSize(UI_CONSTANTS.EDITBOX_WIDTH, 20)
            heightInput:SetPoint("RIGHT", globalRow1, "LEFT", 430, 0)  -- Right-align at 430px from left edge
            heightInput:SetText(tostring(saveSoft.global.height))
            heightInput:SetAutoFocus(false)
            local function SaveHeightValue(self)
                saveSoft.global.height = tonumber(self:GetText()) or 60
                addon.ApplyConfig(saveSoft)
            end
            heightInput:SetScript("OnEnterPressed", function(self)
                SaveHeightValue(self)
                self:ClearFocus()
            end)
            heightInput:SetScript("OnEditFocusLost", function(self)
                SaveHeightValue(self)
            end)
            heightInput:SetScript("OnEscapePressed", function(self)
                self:ClearFocus()
                frame:Hide()
            end)
            controls.global.height = heightInput
            RegisterControl(heightInput, "global.height", "editbox")
            sectionY = sectionY - UI_CONSTANTS.ROW_HEIGHT
            
            -- Global Settings Row 2: Health bar percentage
            local globalRow2 = CreateRowInSection(globalSection, sectionY)
            globalRow2:SetPoint("TOPLEFT", globalSection, "TOPLEFT", 20, sectionY)
            table.insert(globalSection.rows, globalRow2)
            
            local healthPercentLabel = globalRow2:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            healthPercentLabel:SetPoint("LEFT", globalRow2, "LEFT", 0, 0)
            healthPercentLabel:SetText("Health bar %:")
            
            local healthPercentInput = CreateFrame("EditBox", nil, globalRow2, "InputBoxTemplate")
            healthPercentInput:SetSize(UI_CONSTANTS.EDITBOX_WIDTH, 20)
            healthPercentInput:SetPoint("RIGHT", globalRow2, "LEFT", 200, 0)  -- Right-align at 200px from left edge
            healthPercentInput:SetText(string.format("%.2f", saveSoft.global.healthBarPercent or 0.54))
            healthPercentInput:SetAutoFocus(false)
            local function SaveHealthPercentValue(self)
                local value = tonumber(self:GetText()) or 0.54
                -- Clamp value between 0.1 and 1.0
                if value < 0.1 then value = 0.1 end
                if value > 1.0 then value = 1.0 end
                saveSoft.global.healthBarPercent = value
                self:SetText(string.format("%.2f", value))
                addon.ApplyConfig(saveSoft)
            end
            healthPercentInput:SetScript("OnEnterPressed", function(self)
                SaveHealthPercentValue(self)
                self:ClearFocus()
            end)
            healthPercentInput:SetScript("OnEditFocusLost", function(self)
                SaveHealthPercentValue(self)
            end)
            healthPercentInput:SetScript("OnEscapePressed", function(self)
                self:ClearFocus()
                frame:Hide()
            end)
            controls.global.healthBarPercent = healthPercentInput
            RegisterControl(healthPercentInput, "global.healthBarPercent", "editbox")
            sectionY = sectionY - UI_CONSTANTS.ROW_HEIGHT
            
            -- Global Settings Row 3: Health and Resource colors (was Row 2)
            local globalRow3 = CreateRowInSection(globalSection, sectionY)
            globalRow3:SetPoint("TOPLEFT", globalSection, "TOPLEFT", 20, sectionY)
            table.insert(globalSection.rows, globalRow3)
            
            local healthLabel = globalRow3:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            healthLabel:SetPoint("LEFT", globalRow3, "LEFT", 0, 0)
            healthLabel:SetText("Health color:")
            
            controls.global.healthColor = CreateColorButton(globalRow3, saveSoft.global.healthColor, function(r, g, b)
                saveSoft.global.healthColor[1] = r
                saveSoft.global.healthColor[2] = g
                saveSoft.global.healthColor[3] = b
                addon.ApplyConfig(saveSoft)
            end)
            controls.global.healthColor:SetPoint("RIGHT", globalRow3, "LEFT", 200, 0)
            RegisterControl(controls.global.healthColor, "global.healthColor", "colorbutton")  -- Right-align at 200px from left edge
            
            local resourceLabel = globalRow3:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            resourceLabel:SetPoint("LEFT", globalRow3, "LEFT", 230, 0)
            resourceLabel:SetText("Resource color:")
            
            controls.global.resourceColor = CreateColorButton(globalRow3, saveSoft.global.resourceColor, function(r, g, b)
                saveSoft.global.resourceColor[1] = r
                saveSoft.global.resourceColor[2] = g
                saveSoft.global.resourceColor[3] = b
                addon.ApplyConfig(saveSoft)
            end)
            controls.global.resourceColor:SetPoint("RIGHT", globalRow3, "LEFT", 430, 0)
            RegisterControl(controls.global.resourceColor, "global.resourceColor", "colorbutton")  -- Right-align at 430px from left edge
            sectionY = sectionY - UI_CONSTANTS.ROW_HEIGHT
            
            -- Global Settings Row 4: Text font dropdown and Text color (was Row 3)
            local globalRow4 = CreateRowInSection(globalSection, sectionY)
            globalRow4:SetPoint("TOPLEFT", globalSection, "TOPLEFT", 20, sectionY)
            table.insert(globalSection.rows, globalRow4)
            
            local fontLabel = globalRow4:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            fontLabel:SetPoint("LEFT", globalRow4, "LEFT", 0, 0)
            fontLabel:SetText("Text font:")
            
            local fontDropdown = CreateFrame("Frame", "GH_FontDropdown", globalRow4, "UIDropDownMenuTemplate")
            fontDropdown:SetPoint("RIGHT", globalRow4, "LEFT", 215, -2)  -- Right-align dropdown (wider than inputs)
            UIDropDownMenu_SetWidth(fontDropdown, 100)
            
            UIDropDownMenu_Initialize(fontDropdown, function(self, level)
                for name, _ in pairs(addon.TEXT_FONTS) do
                    local info = UIDropDownMenu_CreateInfo()
                    info.text = name
                    info.value = name
                    info.func = function()
                        saveSoft.global.textFont = name
                        UIDropDownMenu_SetText(fontDropdown, name)
                        addon.ApplyConfig(saveSoft)
                    end
                    UIDropDownMenu_AddButton(info, level)
                end
            end)
            UIDropDownMenu_SetText(fontDropdown, saveSoft.global.textFont or "Friz Quadrata TT")
            controls.global.fontDropdown = fontDropdown
            RegisterControl(fontDropdown, "global.textFont", "dropdown")
            
            -- Text color (right column)
            local textColorLabel = globalRow4:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            textColorLabel:SetPoint("LEFT", globalRow4, "LEFT", 230, 0)
            textColorLabel:SetText("Text color:")
            
            controls.global.textColor = CreateColorButton(globalRow4, saveSoft.global.textColor, function(r, g, b)
                saveSoft.global.textColor[1] = r
                saveSoft.global.textColor[2] = g
                saveSoft.global.textColor[3] = b
                addon.ApplyConfig(saveSoft)
            end)
            controls.global.textColor:SetPoint("RIGHT", globalRow4, "LEFT", 430, 0)
            RegisterControl(controls.global.textColor, "global.textColor", "colorbutton")  -- Right-align at 430px from left edge
            sectionY = sectionY - UI_CONSTANTS.ROW_HEIGHT
            
            -- Global Settings Row 5: Bar texture dropdown and Numbers dropdown (was Row 4)
            local globalRow5 = CreateRowInSection(globalSection, sectionY)
            globalRow5:SetPoint("TOPLEFT", globalSection, "TOPLEFT", 20, sectionY)
            table.insert(globalSection.rows, globalRow5)
            
            local textureLabel = globalRow5:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            textureLabel:SetPoint("LEFT", globalRow5, "LEFT", 0, 0)
            textureLabel:SetText("Bar texture:")
            
            local textureDropdown = CreateFrame("Frame", "GH_TextureDropdown", globalRow5, "UIDropDownMenuTemplate")
            textureDropdown:SetPoint("RIGHT", globalRow5, "LEFT", 215, -2)  -- Right-align dropdown (wider than inputs)
            UIDropDownMenu_SetWidth(textureDropdown, 100)
            
            UIDropDownMenu_Initialize(textureDropdown, function(self, level)
                for name, _ in pairs(addon.BAR_TEXTURES) do
                    local info = UIDropDownMenu_CreateInfo()
                    info.text = name
                    info.value = name
                    info.func = function()
                        saveSoft.global.barTexture = name
                        UIDropDownMenu_SetText(textureDropdown, name)
                        addon.ApplyConfig(saveSoft)
                    end
                    UIDropDownMenu_AddButton(info, level)
                end
            end)
            UIDropDownMenu_SetText(textureDropdown, saveSoft.global.barTexture or "Solid")
            controls.global.textureDropdown = textureDropdown
            RegisterControl(textureDropdown, "global.barTexture", "dropdown")
            
            -- Numbers dropdown (right column)
            local numbersLabel = globalRow5:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            numbersLabel:SetPoint("LEFT", globalRow5, "LEFT", 230, 0)
            numbersLabel:SetText("Numbers:")
            
            local numbersDropdown = CreateFrame("Frame", "GH_NumbersDropdown", globalRow5, "UIDropDownMenuTemplate")
            numbersDropdown:SetPoint("RIGHT", globalRow5, "LEFT", 445, -2)  -- Right-align dropdown (wider than inputs)
            UIDropDownMenu_SetWidth(numbersDropdown, 100)
            
            local numberFormats = {"None", "Short", "Long", "Percent"}
            UIDropDownMenu_Initialize(numbersDropdown, function(self, level)
                for _, format in ipairs(numberFormats) do
                    local info = UIDropDownMenu_CreateInfo()
                    info.text = format
                    info.value = format
                    info.func = function()
                        saveSoft.global.numberFormat = format
                        UIDropDownMenu_SetText(numbersDropdown, format)
                        addon.ApplyConfig(saveSoft)
                    end
                    UIDropDownMenu_AddButton(info, level)
                end
            end)
            UIDropDownMenu_SetText(numbersDropdown, saveSoft.global.numberFormat or "Short")
            controls.global.numbersDropdown = numbersDropdown
            RegisterControl(numbersDropdown, "global.numberFormat", "dropdown")
            
            -- Set section height
            globalSection.expandedHeight = math.abs(sectionY) + UI_CONSTANTS.ROW_HEIGHT
            globalSection:SetHeight(globalSection.expandedHeight)
            currentY = currentY - globalSection:GetHeight() - UI_CONSTANTS.CONTENT_PADDING
            
                -- Divider between Global and Player sections
                local divider1 = container:CreateTexture(nil, "ARTWORK")
            divider1:SetHeight(1)
            divider1:SetColorTexture(unpack(UI_CONSTANTS.COLOR_DIVIDER))
                divider1:SetPoint("LEFT", container, "LEFT", 10, 0)
                divider1:SetPoint("RIGHT", container, "RIGHT", -10, 0)
            divider1:SetPoint("TOP", globalSection, "BOTTOM", 0, -UI_CONSTANTS.CONTENT_PADDING)
                container.divider1 = divider1  -- Store reference for repositioning
            currentY = currentY - UI_CONSTANTS.CONTENT_PADDING  -- Another 10px for total of 20px with divider
            
            -- PLAYER FRAME SECTION
                playerSection = CreateSectionContainer(container, 0, currentY)
            sectionY = 0
            
            -- Player header row with enable checkbox
            local playerHeaderRow = CreateRowInSection(playerSection, sectionY)
            
            local playerEnable = CreateFrame("CheckButton", nil, playerHeaderRow, "UICheckButtonTemplate")
            playerEnable:SetSize(UI_CONSTANTS.CHECKBOX_SIZE, UI_CONSTANTS.CHECKBOX_SIZE)
            playerEnable:SetPoint("LEFT", playerHeaderRow, "LEFT", 10, 0)
            playerEnable:SetChecked(saveSoft.player.enabled)
            playerEnable:SetScript("OnClick", function(self)
                saveSoft.player.enabled = self:GetChecked()
                addon.ApplyConfig(saveSoft)
            end)
            controls.player.enableCheck = playerEnable
            RegisterControl(playerEnable, "player.enabled", "checkbox")
            
            local playerHeader = playerHeaderRow:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
            playerHeader:SetPoint("LEFT", playerEnable, "RIGHT", 5, 0)
            playerHeader:SetText("Player Frame")
            MakeHeaderCollapsible(playerHeaderRow, playerSection, "player")
            sectionY = sectionY - UI_CONSTANTS.SPACING_LARGE
            
            -- Player controls (all as children of playerSection)
            controls.player.posX = CreateOptionRow(playerSection, 20, sectionY, "player", "positionX")
            controls.player.posY = CreateOptionRow(playerSection, 250, sectionY, "player", "positionY")
            table.insert(playerSection.rows, controls.player.posX)
            table.insert(playerSection.rows, controls.player.posY)
            sectionY = sectionY - UI_CONSTANTS.ROW_HEIGHT
            
            controls.player.width = CreateOptionRow(playerSection, 20, sectionY, "player", "width")
            controls.player.height = CreateOptionRow(playerSection, 250, sectionY, "player", "height")
            table.insert(playerSection.rows, controls.player.width)
            table.insert(playerSection.rows, controls.player.height)
            sectionY = sectionY - UI_CONSTANTS.ROW_HEIGHT
            
            controls.player.healthColor = CreateOptionRow(playerSection, 20, sectionY, "player", "healthColor")
            controls.player.resourceColor = CreateOptionRow(playerSection, 250, sectionY, "player", "resourceColor")
            table.insert(playerSection.rows, controls.player.healthColor)
            table.insert(playerSection.rows, controls.player.resourceColor)
            sectionY = sectionY - UI_CONSTANTS.ROW_HEIGHT
            
            -- Class color checkbox
            local classColorRow = CreateRowInSection(playerSection, sectionY)
            classColorRow:SetPoint("TOPLEFT", playerSection, "TOPLEFT", 20, sectionY)
            table.insert(playerSection.rows, classColorRow)
            
            local classColorCheck = CreateFrame("CheckButton", nil, classColorRow, "UICheckButtonTemplate")
            classColorCheck:SetSize(UI_CONSTANTS.CHECKBOX_SIZE, UI_CONSTANTS.CHECKBOX_SIZE)
            classColorCheck:SetPoint("LEFT", classColorRow, "LEFT", 0, 0)
            classColorCheck:SetChecked(saveSoft.player.useClassColor)
            classColorCheck:SetScript("OnClick", function(self)
                saveSoft.player.useClassColor = self:GetChecked()
                addon.ApplyConfig(saveSoft)
            end)
            
            local classColorLabel = classColorRow:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            classColorLabel:SetText("Class-based health color")
            classColorLabel:SetPoint("LEFT", classColorCheck, "RIGHT", 5, 0)
            controls.player.classColorCheck = classColorCheck
            RegisterControl(classColorCheck, "player.useClassColor", "checkbox")
            
            -- Hide without target checkbox (positioned to the right of class color)
            local hideWithoutTargetCheck = CreateFrame("CheckButton", nil, classColorRow, "UICheckButtonTemplate")
            hideWithoutTargetCheck:SetSize(UI_CONSTANTS.CHECKBOX_SIZE, UI_CONSTANTS.CHECKBOX_SIZE)
            hideWithoutTargetCheck:SetPoint("LEFT", classColorRow, "LEFT", 230, 0)
            hideWithoutTargetCheck:SetChecked(saveSoft.player.hideWithoutTarget)
            hideWithoutTargetCheck:SetScript("OnClick", function(self)
                saveSoft.player.hideWithoutTarget = self:GetChecked()
                addon.ApplyConfig(saveSoft)
            end)
            
            local hideWithoutTargetLabel = classColorRow:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            hideWithoutTargetLabel:SetText("Hide without target")
            hideWithoutTargetLabel:SetPoint("LEFT", hideWithoutTargetCheck, "RIGHT", 5, 0)
            controls.player.hideWithoutTargetCheck = hideWithoutTargetCheck
            RegisterControl(hideWithoutTargetCheck, "player.hideWithoutTarget", "checkbox")
            
            -- Set section height
            playerSection.expandedHeight = math.abs(sectionY) + UI_CONSTANTS.ROW_HEIGHT
            playerSection:SetHeight(playerSection.expandedHeight)
            -- Start expanded for initial display
            -- playerSection.Toggle()  -- Commented out - start expanded
            currentY = currentY - playerSection:GetHeight() - UI_CONSTANTS.CONTENT_PADDING
            
            -- TARGET FRAME SECTION
                targetSection = CreateSectionContainer(container, 0, currentY)
            sectionY = 0
            
            -- Target header row with enable checkbox
            local targetHeaderRow = CreateRowInSection(targetSection, sectionY)
            
            local targetEnable = CreateFrame("CheckButton", nil, targetHeaderRow, "UICheckButtonTemplate")
            targetEnable:SetSize(UI_CONSTANTS.CHECKBOX_SIZE, UI_CONSTANTS.CHECKBOX_SIZE)
            targetEnable:SetPoint("LEFT", targetHeaderRow, "LEFT", 10, 0)
            targetEnable:SetChecked(saveSoft.target.enabled)
            targetEnable:SetScript("OnClick", function(self)
                saveSoft.target.enabled = self:GetChecked()
                addon.ApplyConfig(saveSoft)
            end)
            controls.target.enableCheck = targetEnable
            RegisterControl(targetEnable, "target.enabled", "checkbox")
            
            local targetHeader = targetHeaderRow:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
            targetHeader:SetPoint("LEFT", targetEnable, "RIGHT", 5, 0)
            targetHeader:SetText("Target Frame")
            MakeHeaderCollapsible(targetHeaderRow, targetSection, "target")
            sectionY = sectionY - UI_CONSTANTS.SPACING_LARGE
            
            -- Target controls
            controls.target.posX = CreateOptionRow(targetSection, 20, sectionY, "target", "positionX")
            controls.target.posY = CreateOptionRow(targetSection, 250, sectionY, "target", "positionY")
            table.insert(targetSection.rows, controls.target.posX)
            table.insert(targetSection.rows, controls.target.posY)
            sectionY = sectionY - UI_CONSTANTS.ROW_HEIGHT
            
            controls.target.width = CreateOptionRow(targetSection, 20, sectionY, "target", "width")
            controls.target.height = CreateOptionRow(targetSection, 250, sectionY, "target", "height")
            table.insert(targetSection.rows, controls.target.width)
            table.insert(targetSection.rows, controls.target.height)
            sectionY = sectionY - UI_CONSTANTS.ROW_HEIGHT
            
            controls.target.healthColor = CreateOptionRow(targetSection, 20, sectionY, "target", "healthColor")
            controls.target.resourceColor = CreateOptionRow(targetSection, 250, sectionY, "target", "resourceColor")
            table.insert(targetSection.rows, controls.target.healthColor)
            table.insert(targetSection.rows, controls.target.resourceColor)
            sectionY = sectionY - UI_CONSTANTS.ROW_HEIGHT
            
            -- Threat checkbox
            local threatRow = CreateRowInSection(targetSection, sectionY)
            threatRow:SetPoint("TOPLEFT", targetSection, "TOPLEFT", 20, sectionY)
            table.insert(targetSection.rows, threatRow)

            local threatCheck = CreateFrame("CheckButton", nil, threatRow, "UICheckButtonTemplate")
            threatCheck:SetSize(UI_CONSTANTS.CHECKBOX_SIZE, UI_CONSTANTS.CHECKBOX_SIZE)
            threatCheck:SetPoint("LEFT", threatRow, "LEFT", 0, 0)
            threatCheck:SetChecked(saveSoft.target.useThreatColor)
            threatCheck:SetScript("OnClick", function(self)
                saveSoft.target.useThreatColor = self:GetChecked()
                addon.ApplyConfig(saveSoft)
                -- ApplyConfig already calls UpdateTargetFrame with correct config
            end)
            controls.target.threatCheck = threatCheck
            RegisterControl(threatCheck, "target.useThreatColor", "checkbox")

            local threatLabel = threatRow:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            threatLabel:SetText("Threat-based health color")
            threatLabel:SetPoint("LEFT", threatCheck, "RIGHT", 5, 0)
            sectionY = sectionY - UI_CONSTANTS.ROW_HEIGHT

            -- Alt Resource checkbox and dropdown row
            local altResourceRow = CreateRowInSection(targetSection, sectionY)
            altResourceRow:SetPoint("TOPLEFT", targetSection, "TOPLEFT", 20, sectionY)
            table.insert(targetSection.rows, altResourceRow)

            local altResourceCheck = CreateFrame("CheckButton", nil, altResourceRow, "UICheckButtonTemplate")
            altResourceCheck:SetSize(UI_CONSTANTS.CHECKBOX_SIZE, UI_CONSTANTS.CHECKBOX_SIZE)
            altResourceCheck:SetPoint("LEFT", altResourceRow, "LEFT", 0, 0)
            altResourceCheck:SetChecked(saveSoft.target.showAltResource)

            local altResourceLabel = altResourceRow:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            altResourceLabel:SetText("Show alt resource:")
            altResourceLabel:SetPoint("LEFT", altResourceCheck, "RIGHT", 5, 0)

            -- Dropdown for alt resource type
            local altResourceDropdown = CreateFrame("Frame", "GH_AltResourceDropdown", altResourceRow, "UIDropDownMenuTemplate")
            altResourceDropdown:SetPoint("LEFT", altResourceLabel, "RIGHT", 10, -2)
            UIDropDownMenu_SetWidth(altResourceDropdown, 120)

            local altResourceOptions = {"Target of Target", "Pet", "Player Resource"}
            UIDropDownMenu_Initialize(altResourceDropdown, function(self, level)
                for _, option in ipairs(altResourceOptions) do
                    local info = UIDropDownMenu_CreateInfo()
                    info.text = option
                    info.value = option
                    info.func = function()
                        saveSoft.target.altResourceType = option
                        UIDropDownMenu_SetText(altResourceDropdown, option)
                        addon.ApplyConfig(saveSoft)
                        -- ApplyConfig already calls UpdateTargetFrame with correct config
                    end
                    UIDropDownMenu_AddButton(info, level)
                end
            end)
            UIDropDownMenu_SetText(altResourceDropdown, saveSoft.target.altResourceType or "Target of Target")

            -- Enable/disable dropdown based on checkbox
            altResourceDropdown:SetAlpha(saveSoft.target.showAltResource and 1 or 0.5)

            altResourceCheck:SetScript("OnClick", function(self)
                saveSoft.target.showAltResource = self:GetChecked()
                altResourceDropdown:SetAlpha(self:GetChecked() and 1 or 0.5)
                addon.ApplyConfig(saveSoft)
                -- ApplyConfig already calls UpdateTargetFrame with correct config
            end)

            controls.target.altResourceCheck = altResourceCheck
            controls.target.altResourceDropdown = altResourceDropdown
            RegisterControl(altResourceCheck, "target.showAltResource", "checkbox")
            RegisterControl(altResourceDropdown, "target.altResourceType", "dropdown", {dependsOn = "target.showAltResource"})
            sectionY = sectionY - UI_CONSTANTS.ROW_HEIGHT

            -- Range finder checkbox, spell input and border color row
            local rangeRow = CreateRowInSection(targetSection, sectionY)
            rangeRow:SetPoint("TOPLEFT", targetSection, "TOPLEFT", 20, sectionY)
            table.insert(targetSection.rows, rangeRow)

            local rangeCheck = CreateFrame("CheckButton", nil, rangeRow, "UICheckButtonTemplate")
            rangeCheck:SetSize(UI_CONSTANTS.CHECKBOX_SIZE, UI_CONSTANTS.CHECKBOX_SIZE)
            rangeCheck:SetPoint("LEFT", rangeRow, "LEFT", 0, 0)
            rangeCheck:SetChecked(saveSoft.target.rangeFinder)

            local rangeLabel = rangeRow:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            rangeLabel:SetText("Range finder")
            rangeLabel:SetPoint("LEFT", rangeCheck, "RIGHT", 5, 0)

            local rangeInput = CreateFrame("EditBox", nil, rangeRow, "InputBoxTemplate")
            rangeInput:SetSize(120, 20)
            rangeInput:SetPoint("LEFT", rangeLabel, "RIGHT", 15, 0)
            rangeInput:SetAutoFocus(false)
            rangeInput:SetText(saveSoft.target.rangeFinderSpell or "")

            local function SaveRangeSpell(self)
                saveSoft.target.rangeFinderSpell = strtrim(self:GetText())
                addon.ApplyConfig(saveSoft)
            end
            rangeInput:SetScript("OnEnterPressed", function(self)
                SaveRangeSpell(self)
                self:ClearFocus()
            end)
            rangeInput:SetScript("OnEditFocusLost", SaveRangeSpell)
            rangeInput:SetScript("OnEscapePressed", function(self)
                self:ClearFocus()
                if GH_ControlFrame then
                    GH_ControlFrame:Hide()
                end
            end)

            local rangeColorBtn = CreateColorButton(rangeRow, saveSoft.target.rangeFinderColor, function(r, g, b)
                saveSoft.target.rangeFinderColor[1] = r
                saveSoft.target.rangeFinderColor[2] = g
                saveSoft.target.rangeFinderColor[3] = b
                addon.ApplyConfig(saveSoft)
            end)
            rangeColorBtn:SetPoint("RIGHT", rangeRow, "LEFT", 430, 0)

            local rangeEnabled = saveSoft.target.rangeFinder
            rangeInput:SetAlpha(rangeEnabled and 1 or 0.5)
            rangeInput:SetEnabled(rangeEnabled and true or false)
            rangeColorBtn:SetAlpha(rangeEnabled and 1 or 0.5)

            rangeCheck:SetScript("OnClick", function(self)
                saveSoft.target.rangeFinder = self:GetChecked()
                rangeInput:SetAlpha(self:GetChecked() and 1 or 0.5)
                rangeInput:SetEnabled(self:GetChecked())
                rangeColorBtn:SetAlpha(self:GetChecked() and 1 or 0.5)
                addon.ApplyConfig(saveSoft)
            end)

            controls.target.rangeCheck = rangeCheck
            controls.target.rangeInput = rangeInput
            controls.target.rangeColorBtn = rangeColorBtn
            RegisterControl(rangeCheck, "target.rangeFinder", "checkbox")
            RegisterControl(rangeInput, "target.rangeFinderSpell", "editbox", {dependsOn = "target.rangeFinder"})
            RegisterControl(rangeColorBtn, "target.rangeFinderColor", "colorbutton", {dependsOn = "target.rangeFinder"})

            -- Set section height
            targetSection.expandedHeight = math.abs(sectionY) + UI_CONSTANTS.ROW_HEIGHT
            targetSection:SetHeight(targetSection.expandedHeight)
            -- targetSection.Toggle()  -- Start expanded
            currentY = currentY - targetSection:GetHeight() - UI_CONSTANTS.CONTENT_PADDING
            
            -- PET FRAME SECTION
                petSection = CreateSectionContainer(container, 0, currentY)
            sectionY = 0
            
            -- Pet header row with enable checkbox
            local petHeaderRow = CreateRowInSection(petSection, sectionY)
            
            local petEnable = CreateFrame("CheckButton", nil, petHeaderRow, "UICheckButtonTemplate")
            petEnable:SetSize(UI_CONSTANTS.CHECKBOX_SIZE, UI_CONSTANTS.CHECKBOX_SIZE)
            petEnable:SetPoint("LEFT", petHeaderRow, "LEFT", 10, 0)
            if saveSoft.pet then
                petEnable:SetChecked(saveSoft.pet.enabled)
            end
            petEnable:SetScript("OnClick", function(self)
                if not saveSoft.pet then
                    saveSoft.pet = {}
                end
                saveSoft.pet.enabled = self:GetChecked()
                addon.ApplyConfig(saveSoft)
            end)
            controls.pet.enableCheck = petEnable
            RegisterControl(petEnable, "pet.enabled", "checkbox")
            
            local petHeader = petHeaderRow:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
            petHeader:SetPoint("LEFT", petEnable, "RIGHT", 5, 0)
            petHeader:SetText("Pet Frame")
            MakeHeaderCollapsible(petHeaderRow, petSection, "pet")
            sectionY = sectionY - UI_CONSTANTS.SPACING_LARGE
            
            -- Pet controls
            controls.pet.posX = CreateOptionRow(petSection, 20, sectionY, "pet", "positionX")
            controls.pet.posY = CreateOptionRow(petSection, 250, sectionY, "pet", "positionY")
            table.insert(petSection.rows, controls.pet.posX)
            table.insert(petSection.rows, controls.pet.posY)
            sectionY = sectionY - UI_CONSTANTS.ROW_HEIGHT
            
            controls.pet.width = CreateOptionRow(petSection, 20, sectionY, "pet", "width")
            controls.pet.height = CreateOptionRow(petSection, 250, sectionY, "pet", "height")
            table.insert(petSection.rows, controls.pet.width)
            table.insert(petSection.rows, controls.pet.height)
            sectionY = sectionY - UI_CONSTANTS.ROW_HEIGHT
            
            controls.pet.healthColor = CreateOptionRow(petSection, 20, sectionY, "pet", "healthColor")
            controls.pet.resourceColor = CreateOptionRow(petSection, 250, sectionY, "pet", "resourceColor")
            table.insert(petSection.rows, controls.pet.healthColor)
            table.insert(petSection.rows, controls.pet.resourceColor)
            
            -- Set section height
                    petSection.expandedHeight = math.abs(sectionY) + UI_CONSTANTS.ROW_HEIGHT
                    petSection:SetHeight(petSection.expandedHeight)
                    -- petSection.Toggle()  -- Start expanded
                    
                        -- Set the total content height for scrolling
                local totalHeight = math.abs(currentY) + petSection:GetHeight() + UI_CONSTANTS.CONTENT_PADDING
                content:SetHeight(totalHeight)
            elseif tabName == "Sounds" then
                currentRegistrationTab = "Sounds"  -- Set the tab we're registering for
                local container = tabContents[tabName]
                
                -- Title
                local soundsTitle = container:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
                soundsTitle:SetPoint("TOPLEFT", container, "TOPLEFT", 20, -20)
                soundsTitle:SetText("Muted Sound IDs")
                
                -- Instructions
                local instructions = container:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                instructions:SetPoint("TOPLEFT", soundsTitle, "BOTTOMLEFT", 0, -10)
                instructions:SetText("Enter sound file IDs to mute (one per line or comma-separated):")
                instructions:SetTextColor(0.8, 0.8, 0.8)
                
                -- Create a simpler multi-line edit box setup
                local scrollBg = CreateFrame("Frame", nil, container)
                scrollBg:SetSize(420, 200)
                scrollBg:SetPoint("TOPLEFT", instructions, "BOTTOMLEFT", 0, -10)  -- Position below instructions
                
                -- Create a simple border
                local border = scrollBg:CreateTexture(nil, "BACKGROUND")
                border:SetAllPoints()
                border:SetColorTexture(0.2, 0.2, 0.2, 1)
                
                local bg = scrollBg:CreateTexture(nil, "BORDER")
                bg:SetPoint("TOPLEFT", border, "TOPLEFT", 1, -1)
                bg:SetPoint("BOTTOMRIGHT", border, "BOTTOMRIGHT", -1, 1)
                bg:SetColorTexture(0, 0, 0, 0.8)
                
                -- Create ScrollFrame
                local scrollFrame = CreateFrame("ScrollFrame", nil, scrollBg, "UIPanelScrollFrameTemplate")
                scrollFrame:SetPoint("TOPLEFT", scrollBg, "TOPLEFT", 8, -8)
                scrollFrame:SetPoint("BOTTOMRIGHT", scrollBg, "BOTTOMRIGHT", -26, 8)
                
                -- Create the EditBox - KEY CHANGE: Parent to ScrollFrame, not container
                local editBox = CreateFrame("EditBox", nil, scrollFrame)
                scrollFrame:SetScrollChild(editBox)  -- Set scroll child immediately
                
                editBox:SetMultiLine(true)
                editBox:SetMaxLetters(0)
                editBox:SetAutoFocus(false)
                editBox:SetWidth(scrollFrame:GetWidth())
                editBox:SetHeight(1000)
                editBox:SetFont("Fonts\\ARIALN.TTF", 12, "OUTLINE")
                editBox:SetTextInsets(5, 5, 5, 5)
                
                -- Enable interaction
                editBox:EnableMouse(true)
                editBox:EnableKeyboard(true)
                
                -- Focus handling - click anywhere in the scroll area
                scrollBg:EnableMouse(true)
                scrollBg:SetScript("OnMouseDown", function()
                    editBox:SetFocus()
                end)
                
                -- Also allow clicking directly on the editbox
                editBox:SetScript("OnMouseDown", function(self)
                    self:SetFocus()
                end)
                
                -- Clear focus on escape
                editBox:SetScript("OnEscapePressed", function(self)
                    self:ClearFocus()
                end)
                
                -- Auto-scroll with cursor
                editBox:SetScript("OnCursorChanged", function(self, x, y, w, h)
                    local offset = scrollFrame:GetVerticalScroll()
                    local height = scrollFrame:GetHeight()
                    
                    if y and offset and height then
                        local cursorHeight = -y
                        if cursorHeight < offset then
                            scrollFrame:SetVerticalScroll(max(0, cursorHeight))
                        elseif cursorHeight + h > offset + height then
                            scrollFrame:SetVerticalScroll(cursorHeight + h - height + 5)
                        end
                    end
                end)
                
                -- Store reference for later use
                if not controls.sounds then
                    controls.sounds = {}
                end
                controls.sounds.editBox = editBox
                
                -- Clear button
                local clearBtn = CreateFrame("Button", nil, container, "GameMenuButtonTemplate")
                clearBtn:SetSize(80, 25)
                clearBtn:SetPoint("TOPLEFT", scrollBg, "BOTTOMLEFT", 0, -10)
                clearBtn:SetText("Clear")
                clearBtn:SetScript("OnClick", function()
                    editBox:SetText("")
                    editBox:ClearFocus()
                end)
                
                -- Apply button for sounds (separate from main Apply)
                local applySoundsBtn = CreateFrame("Button", nil, container, "GameMenuButtonTemplate")
                applySoundsBtn:SetSize(80, 25)
                applySoundsBtn:SetPoint("LEFT", clearBtn, "RIGHT", 10, 0)
                applySoundsBtn:SetText("Apply")
                applySoundsBtn:SetScript("OnClick", function()
                    -- Parse and apply sound mutes
                    local text = editBox:GetText()
                    local soundIDs = {}
                    
                    -- Parse the text (handles both newlines and commas)
                    for id in string.gmatch(text, "[^,\n]+") do
                        id = string.trim(id) or id:match("^%s*(.-)%s*$")  -- Trim whitespace
                        local numID = tonumber(id)
                        if numID then
                            table.insert(soundIDs, numID)
                            MuteSoundFile(numID)  -- Apply mute immediately
                        end
                    end
                    
                    -- Save to GLOBAL config (account-wide)
                    if not globalConfig.sounds then
                        globalConfig.sounds = {}
                    end
                    globalConfig.sounds.mutedIDs = soundIDs
                    
                    -- Save immediately to account-wide storage
                    GearhouseGlobalDB = globalConfig
                    
                    print("Gearhouse: Applied " .. #soundIDs .. " sound mutes")
                end)
                
                -- Info text
                local infoText = container:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                infoText:SetPoint("TOPLEFT", clearBtn, "BOTTOMLEFT", 0, -20)
                infoText:SetText("Note: Sound mutes take effect immediately and are saved between sessions.")
                infoText:SetTextColor(0.7, 0.7, 0.7)
                infoText:SetWidth(400)
                infoText:SetJustifyH("LEFT")
                
                -- Load saved sound IDs from GLOBAL config if they exist
                if globalConfig and globalConfig.sounds and globalConfig.sounds.mutedIDs then
                    local idStrings = {}
                    for _, id in ipairs(globalConfig.sounds.mutedIDs) do
                        table.insert(idStrings, tostring(id))
                    end
                    editBox:SetText(table.concat(idStrings, "\n"))
                end
                
                -- Set content height
                content:SetHeight(400)
            elseif tabName == "Frames" then
                currentRegistrationTab = "Frames"  -- Set the tab we're registering for
                local container = tabContents[tabName]

                -- Title
                local framesTitle = container:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
                framesTitle:SetPoint("TOPLEFT", container, "TOPLEFT", 20, -20)
                framesTitle:SetText("Frames to Make Moveable")

                -- Instructions
                local instructions = container:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                instructions:SetPoint("TOPLEFT", framesTitle, "BOTTOMLEFT", 0, -10)
                instructions:SetText("Enter frame names to make moveable (one per line or comma-separated):")
                instructions:SetTextColor(0.8, 0.8, 0.8)

                -- Create a simpler multi-line edit box setup
                local scrollBg = CreateFrame("Frame", nil, container)
                scrollBg:SetSize(420, 200)
                scrollBg:SetPoint("TOPLEFT", instructions, "BOTTOMLEFT", 0, -10)

                -- Create a simple border
                local border = scrollBg:CreateTexture(nil, "BACKGROUND")
                border:SetAllPoints()
                border:SetColorTexture(0.2, 0.2, 0.2, 1)

                local bg = scrollBg:CreateTexture(nil, "BORDER")
                bg:SetPoint("TOPLEFT", border, "TOPLEFT", 1, -1)
                bg:SetPoint("BOTTOMRIGHT", border, "BOTTOMRIGHT", -1, 1)
                bg:SetColorTexture(0, 0, 0, 0.8)

                -- Create ScrollFrame
                local scrollFrame = CreateFrame("ScrollFrame", nil, scrollBg, "UIPanelScrollFrameTemplate")
                scrollFrame:SetPoint("TOPLEFT", scrollBg, "TOPLEFT", 8, -8)
                scrollFrame:SetPoint("BOTTOMRIGHT", scrollBg, "BOTTOMRIGHT", -26, 8)

                -- Create the EditBox
                local editBox = CreateFrame("EditBox", nil, scrollFrame)
                scrollFrame:SetScrollChild(editBox)

                editBox:SetMultiLine(true)
                editBox:SetMaxLetters(0)
                editBox:SetAutoFocus(false)
                editBox:SetWidth(scrollFrame:GetWidth())
                editBox:SetHeight(1000)
                editBox:SetFont("Fonts\\ARIALN.TTF", 12, "OUTLINE")
                editBox:SetTextInsets(5, 5, 5, 5)

                -- Enable interaction
                editBox:EnableMouse(true)
                editBox:EnableKeyboard(true)

                -- Focus handling - click anywhere in the scroll area
                scrollBg:EnableMouse(true)
                scrollBg:SetScript("OnMouseDown", function()
                    editBox:SetFocus()
                end)

                -- Also allow clicking directly on the editbox
                editBox:SetScript("OnMouseDown", function(self)
                    self:SetFocus()
                end)

                -- Clear focus on escape
                editBox:SetScript("OnEscapePressed", function(self)
                    self:ClearFocus()
                end)

                -- Auto-scroll with cursor
                editBox:SetScript("OnCursorChanged", function(self, x, y, w, h)
                    local offset = scrollFrame:GetVerticalScroll()
                    local height = scrollFrame:GetHeight()

                    if y and offset and height then
                        local cursorHeight = -y
                        if cursorHeight < offset then
                            scrollFrame:SetVerticalScroll(max(0, cursorHeight))
                        elseif cursorHeight + h > offset + height then
                            scrollFrame:SetVerticalScroll(cursorHeight + h - height + 5)
                        end
                    end
                end)

                -- Store reference for later use
                if not controls.frames then
                    controls.frames = {}
                end
                controls.frames.editBox = editBox

                -- Clear button
                local clearBtn = CreateFrame("Button", nil, container, "GameMenuButtonTemplate")
                clearBtn:SetSize(80, 25)
                clearBtn:SetPoint("TOPLEFT", scrollBg, "BOTTOMLEFT", 0, -10)
                clearBtn:SetText("Clear")
                clearBtn:SetScript("OnClick", function()
                    editBox:SetText("")
                    editBox:ClearFocus()
                end)

                -- Apply button for frames
                local applyFramesBtn = CreateFrame("Button", nil, container, "GameMenuButtonTemplate")
                applyFramesBtn:SetSize(80, 25)
                applyFramesBtn:SetPoint("LEFT", clearBtn, "RIGHT", 10, 0)
                applyFramesBtn:SetText("Apply")
                applyFramesBtn:SetScript("OnClick", function()
                    -- Parse frame names
                    local text = editBox:GetText()
                    local frameNames = {}

                    -- Parse the text (handles both newlines and commas)
                    for name in string.gmatch(text, "[^,\n]+") do
                        name = string.trim(name) or name:match("^%s*(.-)%s*$")  -- Trim whitespace
                        if name and name ~= "" then
                            table.insert(frameNames, name)
                            -- Apply immediately
                            addon.SetupMoveableFrame(name)
                        end
                    end

                    -- Save to GLOBAL config (account-wide)
                    if not globalConfig.frames then
                        globalConfig.frames = {}
                    end
                    globalConfig.frames.moveableFrames = frameNames

                    -- Save immediately to account-wide storage
                    GearhouseGlobalDB = globalConfig

                    print("Gearhouse: Applied " .. #frameNames .. " moveable frames")
                end)

                -- Info text
                local infoText = container:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                infoText:SetPoint("TOPLEFT", clearBtn, "BOTTOMLEFT", 0, -20)
                infoText:SetText("Use /fstack in-game to find frame names. Frames are draggable by title bar.")
                infoText:SetTextColor(0.7, 0.7, 0.7)
                infoText:SetWidth(400)
                infoText:SetJustifyH("LEFT")

                -- Load saved frame names from GLOBAL config if they exist
                if globalConfig and globalConfig.frames and globalConfig.frames.moveableFrames then
                    local nameStrings = {}
                    for _, name in ipairs(globalConfig.frames.moveableFrames) do
                        table.insert(nameStrings, name)
                    end
                    editBox:SetText(table.concat(nameStrings, "\n"))
                end

                -- Set content height
                content:SetHeight(400)
            elseif tabName == "Camera" then
                currentRegistrationTab = "Camera"
                local container = tabContents[tabName]

                -- ActionCam heading
                local camTitle = container:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
                camTitle:SetPoint("TOPLEFT", container, "TOPLEFT", 20, -20)
                camTitle:SetText("ActionCam")

                local currentY = -60  -- Start below title

                -- Horizontal offset checkbox
                local overShoulderCheck = CreateFrame("CheckButton", nil, container, "UICheckButtonTemplate")
                overShoulderCheck:SetSize(20, 20)
                overShoulderCheck:SetPoint("TOPLEFT", container, "TOPLEFT", 20, currentY)

                local overShoulderLabel = container:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                overShoulderLabel:SetPoint("LEFT", overShoulderCheck, "RIGHT", 5, 0)
                overShoulderLabel:SetText("Horizontal offset")

                -- Store reference for updating
                if not controls.camera then
                    controls.camera = {}
                end
                controls.camera.overShoulderCheck = overShoulderCheck
                RegisterControl(overShoulderCheck, "camera.overShoulderEnabled", "checkbox")

                -- Value editbox (right-aligned)
                local overShoulderInput = CreateFrame("EditBox", nil, container, "InputBoxTemplate")
                overShoulderInput:SetSize(60, 20)
                overShoulderInput:SetPoint("RIGHT", container, "RIGHT", -20, 0)
                overShoulderInput:SetPoint("TOP", overShoulderCheck, "TOP", 0, 0)
                overShoulderInput:SetAutoFocus(false)
                overShoulderInput:SetJustifyH("CENTER")

                controls.camera.overShoulderInput = overShoulderInput
                RegisterControl(overShoulderInput, "camera.overShoulderValue", "editbox")

                -- Initialize states
                if saveSoft.camera then
                    if saveSoft.camera.overShoulderEnabled then
                        overShoulderCheck:SetChecked(true)
                    end
                    overShoulderInput:SetText(tostring(saveSoft.camera.overShoulderValue or 1.0))
                else
                    overShoulderInput:SetText("1.0")
                end

                -- Combat-only checkbox (indented sub-option)
                local combatOnlyCheck = CreateFrame("CheckButton", nil, container, "UICheckButtonTemplate")
                combatOnlyCheck:SetSize(20, 20)
                combatOnlyCheck:SetPoint("TOPLEFT", container, "TOPLEFT", 40, currentY - 30)

                local combatOnlyLabel = container:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                combatOnlyLabel:SetPoint("LEFT", combatOnlyCheck, "RIGHT", 5, 0)
                combatOnlyLabel:SetText("Only during combat")

                controls.camera.combatOnlyCheck = combatOnlyCheck
                RegisterControl(combatOnlyCheck, "camera.overShoulderCombatOnly", "checkbox")

                -- Initialize combat-only state
                if saveSoft.camera and saveSoft.camera.overShoulderCombatOnly then
                    combatOnlyCheck:SetChecked(true)
                end

                -- Update input and combat-only enabled state based on main checkbox
                local function UpdateInputState()
                    if overShoulderCheck:GetChecked() then
                        overShoulderInput:SetAlpha(1.0)
                        overShoulderInput:Enable()
                        combatOnlyCheck:SetAlpha(1.0)
                        combatOnlyCheck:Enable()
                        combatOnlyLabel:SetAlpha(1.0)
                    else
                        overShoulderInput:SetAlpha(0.5)
                        overShoulderInput:Disable()
                        combatOnlyCheck:SetAlpha(0.5)
                        combatOnlyCheck:Disable()
                        combatOnlyLabel:SetAlpha(0.5)
                    end
                end
                UpdateInputState()

                overShoulderCheck:SetScript("OnClick", function(self)
                    if not saveSoft.camera then
                        saveSoft.camera = {}
                    end
                    saveSoft.camera.overShoulderEnabled = self:GetChecked()
                    UpdateInputState()

                    -- Apply immediately (respecting combat-only and mount/vehicle state)
                    if self:GetChecked() and not IsMounted() and not UnitInVehicle("player") then
                        if saveSoft.camera.overShoulderCombatOnly then
                            if UnitAffectingCombat("player") then
                                SetCVar("test_cameraOverShoulder", saveSoft.camera.overShoulderValue or 1.0)
                            else
                                SetCVar("test_cameraOverShoulder", 0)
                            end
                        else
                            SetCVar("test_cameraOverShoulder", saveSoft.camera.overShoulderValue or 1.0)
                        end
                    else
                        SetCVar("test_cameraOverShoulder", 0)
                    end
                end)

                -- Function to save offset value
                local function SaveOffsetValue(self)
                    local val = tonumber(self:GetText())
                    if val then
                        -- Clamp to -2 to +2
                        val = math.max(-2, math.min(2, val))
                        self:SetText(tostring(val))
                        if not saveSoft.camera then
                            saveSoft.camera = {}
                        end
                        saveSoft.camera.overShoulderValue = val
                        -- Apply immediately if enabled (respecting combat-only and mount/vehicle state)
                        if overShoulderCheck:GetChecked() and not IsMounted() and not UnitInVehicle("player") then
                            if saveSoft.camera.overShoulderCombatOnly then
                                if UnitAffectingCombat("player") then
                                    SetCVar("test_cameraOverShoulder", val)
                                end
                            else
                                SetCVar("test_cameraOverShoulder", val)
                            end
                        end
                    else
                        -- Invalid input, revert
                        self:SetText(tostring(saveSoft.camera and saveSoft.camera.overShoulderValue or 1.0))
                    end
                end

                overShoulderInput:SetScript("OnEnterPressed", function(self)
                    SaveOffsetValue(self)
                    self:ClearFocus()
                end)

                overShoulderInput:SetScript("OnEditFocusLost", function(self)
                    SaveOffsetValue(self)
                end)

                overShoulderInput:SetScript("OnEscapePressed", function(self)
                    self:SetText(tostring(saveSoft.camera and saveSoft.camera.overShoulderValue or 1.0))
                    self:ClearFocus()
                end)

                combatOnlyCheck:SetScript("OnClick", function(self)
                    if not saveSoft.camera then
                        saveSoft.camera = {}
                    end
                    saveSoft.camera.overShoulderCombatOnly = self:GetChecked()

                    -- Apply immediately if main checkbox is enabled (respecting mount/vehicle state)
                    if overShoulderCheck:GetChecked() and not IsMounted() and not UnitInVehicle("player") then
                        if self:GetChecked() then
                            -- Combat-only enabled: apply offset only if in combat
                            if UnitAffectingCombat("player") then
                                SetCVar("test_cameraOverShoulder", saveSoft.camera.overShoulderValue or 1.0)
                            else
                                SetCVar("test_cameraOverShoulder", 0)
                            end
                        else
                            -- Combat-only disabled: always apply offset
                            SetCVar("test_cameraOverShoulder", saveSoft.camera.overShoulderValue or 1.0)
                        end
                    end
                end)

                -- Transition time input (indented, right-aligned like offset value)
                local transitionLabel = container:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                transitionLabel:SetPoint("TOPLEFT", container, "TOPLEFT", 60, currentY - 60)
                transitionLabel:SetText("Transition (sec)")

                local transitionInput = CreateFrame("EditBox", nil, container, "InputBoxTemplate")
                transitionInput:SetSize(60, 20)
                transitionInput:SetPoint("RIGHT", container, "RIGHT", -20, 0)
                transitionInput:SetPoint("TOP", combatOnlyCheck, "TOP", 0, -30)
                transitionInput:SetAutoFocus(false)
                transitionInput:SetJustifyH("CENTER")

                controls.camera.transitionInput = transitionInput
                RegisterControl(transitionInput, "camera.overShoulderTransition", "editbox")

                -- Initialize value
                local initTransition = (saveSoft.camera and saveSoft.camera.overShoulderTransition) or 0.5
                transitionInput:SetText(tostring(initTransition))

                -- Update function for enabling/disabling transition input (based on combat-only checkbox)
                local function UpdateTransitionState()
                    if combatOnlyCheck:GetChecked() then
                        transitionInput:SetAlpha(1.0)
                        transitionInput:Enable()
                        transitionLabel:SetAlpha(1.0)
                    else
                        transitionInput:SetAlpha(0.5)
                        transitionInput:Disable()
                        transitionLabel:SetAlpha(0.5)
                    end
                end
                UpdateTransitionState()

                -- Hook combat-only checkbox to update transition state
                local originalCombatOnlyClick = combatOnlyCheck:GetScript("OnClick")
                combatOnlyCheck:SetScript("OnClick", function(self)
                    if originalCombatOnlyClick then
                        originalCombatOnlyClick(self)
                    end
                    UpdateTransitionState()
                end)

                -- Also hook main checkbox update for full disable chain
                local originalUpdateInputState = UpdateInputState
                UpdateInputState = function()
                    originalUpdateInputState()
                    UpdateTransitionState()
                end
                UpdateInputState()

                -- Function to save transition value
                local function SaveTransitionValue(self)
                    local val = tonumber(self:GetText())
                    if val and val >= 0 then
                        self:SetText(tostring(val))
                        if not saveSoft.camera then
                            saveSoft.camera = {}
                        end
                        saveSoft.camera.overShoulderTransition = val
                    else
                        -- Invalid input, revert
                        self:SetText(tostring(saveSoft.camera and saveSoft.camera.overShoulderTransition or 0.5))
                    end
                end

                transitionInput:SetScript("OnEnterPressed", function(self)
                    SaveTransitionValue(self)
                    self:ClearFocus()
                end)

                transitionInput:SetScript("OnEditFocusLost", function(self)
                    SaveTransitionValue(self)
                end)

                transitionInput:SetScript("OnEscapePressed", function(self)
                    self:SetText(tostring(saveSoft.camera and saveSoft.camera.overShoulderTransition or 0.5))
                    self:ClearFocus()
                end)

                -- Set content height
                content:SetHeight(300)

            elseif tabName == "Misc" then
                currentRegistrationTab = "Misc"  -- Set the tab we're registering for
                local container = tabContents[tabName]
                
                -- Title
                local miscTitle = container:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
                miscTitle:SetPoint("TOPLEFT", container, "TOPLEFT", 20, -20)
                miscTitle:SetText("Miscellaneous Settings")
                
                local currentY = -60  -- Start below title
                
                -- Hide Status Bar checkbox
                local hideStatusBarCheck = CreateFrame("CheckButton", nil, container, "UICheckButtonTemplate")
                hideStatusBarCheck:SetSize(20, 20)
                hideStatusBarCheck:SetPoint("TOPLEFT", container, "TOPLEFT", 20, currentY)
                
                local hideStatusBarLabel = container:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                hideStatusBarLabel:SetPoint("LEFT", hideStatusBarCheck, "RIGHT", 5, 0)
                hideStatusBarLabel:SetText("Hide Status Bar")
                
                -- Store reference for updating
                if not controls.misc then
                    controls.misc = {}
                end
                controls.misc.hideStatusBarCheck = hideStatusBarCheck
                RegisterControl(hideStatusBarCheck, "misc.hideStatusBar", "checkbox")
                
                -- Initialize checkbox state
                if saveSoft.misc and saveSoft.misc.hideStatusBar then
                    hideStatusBarCheck:SetChecked(true)
                end
                
                hideStatusBarCheck:SetScript("OnClick", function(self)
                    if not saveSoft.misc then
                        saveSoft.misc = {}
                    end
                    saveSoft.misc.hideStatusBar = self:GetChecked()

                    -- Apply immediately using protected frame handling
                    if self:GetChecked() then
                        addon.ProtectedFrameDisplay(StatusTrackingBarManager, "hide")
                    else
                        addon.ProtectedFrameDisplay(StatusTrackingBarManager, "show")
                    end
                end)
                
                currentY = currentY - 30  -- Space for next option
                
                -- Hide Pet Bar checkbox
                local hidePetBarCheck = CreateFrame("CheckButton", nil, container, "UICheckButtonTemplate")
                hidePetBarCheck:SetSize(20, 20)
                hidePetBarCheck:SetPoint("TOPLEFT", container, "TOPLEFT", 20, currentY)
                
                local hidePetBarLabel = container:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                hidePetBarLabel:SetPoint("LEFT", hidePetBarCheck, "RIGHT", 5, 0)
                hidePetBarLabel:SetText("Hide Pet Bar")
                
                -- Store reference for updating
                controls.misc.hidePetBarCheck = hidePetBarCheck
                RegisterControl(hidePetBarCheck, "misc.hidePetBar", "checkbox")
                
                -- Initialize checkbox state
                if saveSoft.misc and saveSoft.misc.hidePetBar then
                    hidePetBarCheck:SetChecked(true)
                end
                
                hidePetBarCheck:SetScript("OnClick", function(self)
                    if not saveSoft.misc then
                        saveSoft.misc = {}
                    end
                    saveSoft.misc.hidePetBar = self:GetChecked()

                    -- Apply immediately using protected frame handling
                    if self:GetChecked() then
                        addon.ProtectedFrameDisplay(PetActionBar, "hide")
                    else
                        addon.ProtectedFrameDisplay(PetActionBar, "show")
                    end
                end)
                
                currentY = currentY - 30  -- Space for next option
                
                -- Hide Quick Join Toast Button checkbox
                local hideQuickJoinCheck = CreateFrame("CheckButton", nil, container, "UICheckButtonTemplate")
                hideQuickJoinCheck:SetSize(20, 20)
                hideQuickJoinCheck:SetPoint("TOPLEFT", container, "TOPLEFT", 20, currentY)
                
                local hideQuickJoinLabel = container:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                hideQuickJoinLabel:SetPoint("LEFT", hideQuickJoinCheck, "RIGHT", 5, 0)
                hideQuickJoinLabel:SetText("Hide Quick Join Toast Button")
                
                -- Store reference for updating
                controls.misc.hideQuickJoinCheck = hideQuickJoinCheck
                RegisterControl(hideQuickJoinCheck, "misc.hideQuickJoin", "checkbox")
                
                -- Initialize checkbox state
                if saveSoft.misc and saveSoft.misc.hideQuickJoin then
                    hideQuickJoinCheck:SetChecked(true)
                end
                
                hideQuickJoinCheck:SetScript("OnClick", function(self)
                    if not saveSoft.misc then
                        saveSoft.misc = {}
                    end
                    saveSoft.misc.hideQuickJoin = self:GetChecked()

                    -- Apply immediately using protected frame handling
                    if self:GetChecked() then
                        addon.ProtectedFrameDisplay(QuickJoinToastButton, "hide")
                    else
                        addon.ProtectedFrameDisplay(QuickJoinToastButton, "show")
                    end
                end)

                currentY = currentY - 30  -- Space for next option

                -- Chat Fade Delay checkbox
                local chatFadeCheck = CreateFrame("CheckButton", nil, container, "UICheckButtonTemplate")
                chatFadeCheck:SetSize(20, 20)
                chatFadeCheck:SetPoint("TOPLEFT", container, "TOPLEFT", 20, currentY)

                local chatFadeLabel = container:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                chatFadeLabel:SetPoint("LEFT", chatFadeCheck, "RIGHT", 5, 0)
                chatFadeLabel:SetText("Chat fade delay:")

                -- Store reference for updating
                controls.misc.chatFadeCheck = chatFadeCheck
                RegisterControl(chatFadeCheck, "misc.enableChatFade", "checkbox")

                -- Initialize checkbox state
                if saveSoft.misc and saveSoft.misc.enableChatFade then
                    chatFadeCheck:SetChecked(true)
                end

                chatFadeCheck:SetScript("OnClick", function(self)
                    if not saveSoft.misc then
                        saveSoft.misc = {}
                    end
                    saveSoft.misc.enableChatFade = self:GetChecked()

                    -- Apply immediately
                    if self:GetChecked() then
                        DEFAULT_CHAT_FRAME:SetTimeVisible(5)  -- 5 seconds when enabled
                    else
                        DEFAULT_CHAT_FRAME:SetTimeVisible(120)  -- Reset to WoW default (120 seconds)
                    end
                end)

                currentY = currentY - 30

                -- Hide Bag Slot Count checkbox
                local hideBagSlotCountCheck = CreateFrame("CheckButton", nil, container, "UICheckButtonTemplate")
                hideBagSlotCountCheck:SetSize(20, 20)
                hideBagSlotCountCheck:SetPoint("TOPLEFT", container, "TOPLEFT", 20, currentY)

                local hideBagSlotCountLabel = container:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                hideBagSlotCountLabel:SetPoint("LEFT", hideBagSlotCountCheck, "RIGHT", 5, 0)
                hideBagSlotCountLabel:SetText("Hide bag slot count")

                -- Store reference for updating
                controls.misc.hideBagSlotCountCheck = hideBagSlotCountCheck
                RegisterControl(hideBagSlotCountCheck, "misc.hideBagSlotCount", "checkbox")

                -- Initialize checkbox state
                if saveSoft.misc and saveSoft.misc.hideBagSlotCount then
                    hideBagSlotCountCheck:SetChecked(true)
                end

                hideBagSlotCountCheck:SetScript("OnClick", function(self)
                    if not saveSoft.misc then
                        saveSoft.misc = {}
                    end
                    saveSoft.misc.hideBagSlotCount = self:GetChecked()

                    -- Apply immediately
                    if MainMenuBarBackpackButton then
                        MainMenuBarBackpackButton:SetCountShown(not self:GetChecked())
                    end
                end)

                -- Info text at bottom
                local infoText = container:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                infoText:SetPoint("TOPLEFT", container, "TOPLEFT", 20, currentY - 40)
                infoText:SetText("Note: These settings take effect immediately.")
                infoText:SetTextColor(0.7, 0.7, 0.7)
                infoText:SetWidth(400)
                infoText:SetJustifyH("LEFT")

                -- Set content height
                content:SetHeight(300)
            elseif tabName == "Profiles" then
                currentRegistrationTab = "Profiles"  -- Set the tab we're registering for
                local container = tabContents[tabName]

                -- Title
                local profilesTitle = container:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
                profilesTitle:SetPoint("TOPLEFT", container, "TOPLEFT", 20, -20)
                profilesTitle:SetText("Profile Management")

                local currentY = -60

                -- Current Profile Display
                local currentProfileLabel = container:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                currentProfileLabel:SetPoint("TOPLEFT", container, "TOPLEFT", 20, currentY)
                currentProfileLabel:SetText("Current Profile:")

                local currentProfileText = container:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
                currentProfileText:SetPoint("TOPLEFT", container, "TOPLEFT", 130, currentY)  -- Aligned with labels
                currentProfileText:SetText(addon.GetCurrentProfileName and addon.GetCurrentProfileName() or "Default")

                currentY = currentY - 40

                -- Load Profile Section
                local loadProfileLabel = container:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                loadProfileLabel:SetPoint("TOPLEFT", container, "TOPLEFT", 20, currentY)
                loadProfileLabel:SetText("Load Profile:")

                local loadProfileDropdown = CreateFrame("Frame", "GH_LoadProfileDropdown", container, "UIDropDownMenuTemplate")
                loadProfileDropdown:SetPoint("TOPLEFT", container, "TOPLEFT", 110, currentY - 2)  -- Positioned to right of labels
                UIDropDownMenu_SetWidth(loadProfileDropdown, 150)

                -- Initialize immediately like Units tab does
                UIDropDownMenu_Initialize(loadProfileDropdown, function(self, level)
                    local profiles = addon.GetProfileList and addon.GetProfileList() or {"Default"}
                    local currentProfile = addon.GetCurrentProfileName and addon.GetCurrentProfileName() or "Default"

                    for _, profileName in ipairs(profiles) do
                            local info = UIDropDownMenu_CreateInfo()
                            info.text = profileName
                            info.value = profileName
                            info.checked = (profileName == currentProfile)
                            info.func = function()
                                if profileName ~= currentProfile then
                                    -- Save current changes to staging first
                                    local shouldSwitch = true

                                    -- Show confirmation if there are unsaved changes
                                    local hasChanges = false
                                    -- Simple check: compare a few key values between saveSoft and saveHard
                                    if saveSoft.global.width ~= saveHard.global.width or
                                       saveSoft.global.height ~= saveHard.global.height then
                                        hasChanges = true
                                    end

                                    if hasChanges then
                                        StaticPopupDialogs["GEARHOUSE_SWITCH_PROFILE_CONFIRM"] = {
                                            text = "You have unsaved changes. Switching profiles will discard them. Continue?",
                                            button1 = "Switch",
                                            button2 = "Cancel",
                                            OnAccept = function()
                                                addon.LoadProfile(profileName)
                                                currentProfileText:SetText(profileName)
                                                UIDropDownMenu_SetText(loadProfileDropdown, profileName)

                                                -- Update the title
                                                if GH_ControlFrame and GH_ControlFrame.UpdateProfileTitle then
                                                    GH_ControlFrame.UpdateProfileTitle()
                                                end

                                                -- Reset saveSoft to match the loaded profile
                                                saveSoft = addon.deepCopy(addon.saveHard)  -- Refresh from newly loaded profile

                                                -- Refresh UI controls
                                                RefreshAllControls()

                                                -- Rebuild the Units tab if it's active
                                                if activeTab == "Units" then
                                                    BuildTabContent("Units")
                                                end
                                            end,
                                            timeout = 0,
                                            whileDead = true,
                                            hideOnEscape = true,
                                        }
                                        StaticPopup_Show("GEARHOUSE_SWITCH_PROFILE_CONFIRM")
                                    else
                                        -- No unsaved changes, switch immediately
                                        addon.LoadProfile(profileName)
                                        currentProfileText:SetText(profileName)
                                        UIDropDownMenu_SetText(loadProfileDropdown, profileName)

                                        -- Update the title
                                        if GH_ControlFrame and GH_ControlFrame.UpdateProfileTitle then
                                            GH_ControlFrame.UpdateProfileTitle()
                                        end

                                        -- Reset saveSoft to match the loaded profile
                                        saveSoft = addon.deepCopy(saveHard)

                                        -- Refresh UI controls
                                        RefreshAllControls()

                                        -- Rebuild the Units tab if it's active
                                        if activeTab == "Units" then
                                            BuildTabContent("Units")
                                        end
                                    end
                                end
                            end
                            UIDropDownMenu_AddButton(info, level)
                        end
                    end)

                    UIDropDownMenu_SetText(loadProfileDropdown, addon.GetCurrentProfileName and addon.GetCurrentProfileName() or "Default")

                currentY = currentY - 40

                -- New Profile Button
                local newProfileBtn = CreateFrame("Button", nil, container, "GameMenuButtonTemplate")
                newProfileBtn:SetSize(120, 25)
                newProfileBtn:SetPoint("TOPLEFT", container, "TOPLEFT", 20, currentY)
                newProfileBtn:SetText("New Profile")
                newProfileBtn:SetScript("OnClick", function()
                    if addon.ShowNewProfileDialog then
                        addon.ShowNewProfileDialog()
                    end
                end)

                currentY = currentY - 40

                -- Copy from Profile Section
                local copyProfileLabel = container:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                copyProfileLabel:SetPoint("TOPLEFT", container, "TOPLEFT", 20, currentY)
                copyProfileLabel:SetText("Copy from:")

                local copyProfileDropdown = CreateFrame("Frame", "GH_CopyProfileDropdown", container, "UIDropDownMenuTemplate")
                copyProfileDropdown:SetPoint("TOPLEFT", container, "TOPLEFT", 110, currentY - 2)  -- Positioned to right of labels
                UIDropDownMenu_SetWidth(copyProfileDropdown, 150)

                -- Initialize immediately
                UIDropDownMenu_Initialize(copyProfileDropdown, function(self, level)
                        local profiles = addon.GetProfileList and addon.GetProfileList() or {"Default"}
                        local currentProfile = addon.GetCurrentProfileName and addon.GetCurrentProfileName() or "Default"

                        for _, profileName in ipairs(profiles) do
                            if profileName ~= currentProfile then  -- Exclude current profile
                                local info = UIDropDownMenu_CreateInfo()
                                info.text = profileName
                                info.value = profileName
                                info.func = function()
                                    -- Confirmation dialog
                                    StaticPopupDialogs["GEARHOUSE_COPY_PROFILE_CONFIRM"] = {
                                        text = string.format("Copy all settings from '%s' to current profile?", profileName),
                                        button1 = "Copy",
                                        button2 = "Cancel",
                                        OnAccept = function()
                                            local success = addon.CopyProfile(profileName)
                                            if success then
                                                -- Update saveSoft to match new saveHard
                                                saveSoft = addon.deepCopy(saveHard)

                                                -- Refresh all UI controls
                                                RefreshAllControls()

                                                -- Rebuild the Units tab if it's active
                                                if activeTab == "Units" then
                                                    BuildTabContent("Units")
                                                end

                                                print("Gearhouse: Settings copied from '" .. profileName .. "'")
                                            end
                                            CloseDropDownMenus()
                                        end,
                                        timeout = 0,
                                        whileDead = true,
                                        hideOnEscape = true,
                                    }
                                    StaticPopup_Show("GEARHOUSE_COPY_PROFILE_CONFIRM")
                                end
                                UIDropDownMenu_AddButton(info, level)
                            end
                        end

                        if #profiles <= 1 then
                            -- Only current profile exists
                            local info = UIDropDownMenu_CreateInfo()
                            info.text = "(No other profiles)"
                            info.disabled = true
                            info.notCheckable = true
                            UIDropDownMenu_AddButton(info, level)
                        end
                    end)
                UIDropDownMenu_SetText(copyProfileDropdown, "Select profile...")

                currentY = currentY - 40

                -- Delete Profile Section
                local deleteProfileLabel = container:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                deleteProfileLabel:SetPoint("TOPLEFT", container, "TOPLEFT", 20, currentY)
                deleteProfileLabel:SetText("Delete Profile:")

                local deleteProfileDropdown = CreateFrame("Frame", "GH_DeleteProfileDropdown", container, "UIDropDownMenuTemplate")
                deleteProfileDropdown:SetPoint("TOPLEFT", container, "TOPLEFT", 110, currentY - 2)  -- Positioned to right of labels
                UIDropDownMenu_SetWidth(deleteProfileDropdown, 150)

                -- Initialize immediately
                UIDropDownMenu_Initialize(deleteProfileDropdown, function(self, level)
                        local profiles = addon.GetProfileList and addon.GetProfileList() or {"Default"}
                        local currentProfile = addon.GetCurrentProfileName and addon.GetCurrentProfileName() or "Default"
                        local hasProfiles = false

                        for _, profileName in ipairs(profiles) do
                            -- Can't delete Default or current profile
                            if profileName ~= "Default" and profileName ~= currentProfile then
                                hasProfiles = true
                                local info = UIDropDownMenu_CreateInfo()
                                info.text = profileName
                                info.value = profileName
                                info.func = function()
                                    StaticPopup_Show("GEARHOUSE_DELETE_PROFILE", profileName, nil, profileName)
                                    CloseDropDownMenus()
                                end
                                UIDropDownMenu_AddButton(info, level)
                            end
                        end

                        if not hasProfiles then
                            local info = UIDropDownMenu_CreateInfo()
                            info.text = "(No deletable profiles)"
                            info.disabled = true
                            info.notCheckable = true
                            UIDropDownMenu_AddButton(info, level)
                        end
                    end)
                UIDropDownMenu_SetText(deleteProfileDropdown, "Select profile...")

                currentY = currentY - 50

                -- Info text
                local infoText = container:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                infoText:SetPoint("TOPLEFT", container, "TOPLEFT", 20, currentY)
                infoText:SetText("Notes:\n• The 'Default' profile contains base settings and cannot be modified\n• Custom profiles are shared across all characters\n• Switching profiles will discard any unsaved changes\n• Changes are saved to your current profile when you click Apply")
                infoText:SetTextColor(0.7, 0.7, 0.7)
                infoText:SetWidth(400)
                infoText:SetJustifyH("LEFT")

                -- Function to refresh the profiles UI (called from profile system)
                addon.RefreshProfilesUI = function()
                    if tabContents["Profiles"] and tabContents["Profiles"]:IsShown() then
                        currentProfileText:SetText(addon.GetCurrentProfileName and addon.GetCurrentProfileName() or "Default")
                        -- Since dropdowns are initialized inline, we need to rebuild the tab to refresh them
                        BuildTabContent("Profiles")
                    end
                end

                -- Set content height
                content:SetHeight(400)
            end
        end  -- End of content creation
        
        -- Always show the requested tab content after creating/hiding others
        if tabContents[tabName] then
            tabContents[tabName]:Show()

            -- Refresh all controls when showing any tab
            RefreshAllControls()

            -- Refresh position values when showing Units tab
            if tabName == "Units" then
                -- Update player position from actual frame position
                if addon.playerFrame then
                    local frameX, frameY = addon.playerFrame:GetCenter()
                    if frameX and frameY then
                        local frameHeight = addon.playerFrame:GetHeight()
                        local parentWidth = UIParent:GetSize()
                        local bottomCenterX = parentWidth / 2
                        local x = math.floor((frameX - bottomCenterX) + 0.5)
                        local y = math.floor((frameY - (frameHeight / 2)) + 0.5)
                        
                        -- Update staging config with actual position
                        saveSoft.player.positionX = x
                        saveSoft.player.positionY = y
                        
                        -- Update UI if controls exist
                        if controls.player.posX and controls.player.posX.input then
                            controls.player.posX.input:SetText(tostring(x))
                        end
                        if controls.player.posY and controls.player.posY.input then
                            controls.player.posY.input:SetText(tostring(y))
                        end
                    end
                end
                
                -- Update target position from actual frame position
                if addon.targetFrame then
                    local frameX, frameY = addon.targetFrame:GetCenter()
                    if frameX and frameY then
                        local frameHeight = addon.targetFrame:GetHeight()
                        local parentWidth = UIParent:GetSize()
                        local bottomCenterX = parentWidth / 2
                        local x = math.floor((frameX - bottomCenterX) + 0.5)
                        local y = math.floor((frameY - (frameHeight / 2)) + 0.5)
                        
                        -- Update staging config with actual position
                        saveSoft.target.positionX = x
                        saveSoft.target.positionY = y
                        
                        -- Update UI if controls exist
                        if controls.target.posX and controls.target.posX.input then
                            controls.target.posX.input:SetText(tostring(x))
                        end
                        if controls.target.posY and controls.target.posY.input then
                            controls.target.posY.input:SetText(tostring(y))
                        end
                    end
                end
                
                -- Update pet position from actual frame position
                if addon.petFrame then
                    local frameX, frameY = addon.petFrame:GetCenter()
                    if frameX and frameY then
                        local frameHeight = addon.petFrame:GetHeight()
                        local parentWidth = UIParent:GetSize()
                        local bottomCenterX = parentWidth / 2
                        local x = math.floor((frameX - bottomCenterX) + 0.5)
                        local y = math.floor((frameY - (frameHeight / 2)) + 0.5)
                        
                        -- Update staging config with actual position
                        if not saveSoft.pet then
                            saveSoft.pet = {}
                        end
                        saveSoft.pet.positionX = x
                        saveSoft.pet.positionY = y
                        
                        -- Update UI if controls exist
                        if controls.pet.posX and controls.pet.posX.input then
                            controls.pet.posX.input:SetText(tostring(x))
                        end
                        if controls.pet.posY and controls.pet.posY.input then
                            controls.pet.posY.input:SetText(tostring(y))
                        end
                    end
                end
            end
        end
        -- Future tabs would have their content creation here
    end  -- End of BuildTabContent function
    
    -- Build initial content for the active tab
    BuildTabContent(activeTab)
    
    -- Profile indicator above buttons
    local profileTitle = tabPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    profileTitle:SetPoint("BOTTOM", tabPanel, "BOTTOM", 0, 70)
    profileTitle:SetJustifyH("CENTER")

    -- Function to update the profile title text
    local function UpdateProfileTitle()
        local currentProfile = addon.GetCurrentProfileName and addon.GetCurrentProfileName() or "Default"
        profileTitle:SetText("|cFF999999" .. currentProfile .. "|r")  -- Grey color, just the name

        -- Set to a fixed smaller size (75% of the original GameFontNormalSmall)
        local font, _, flags = GameFontNormalSmall:GetFont()
        if font then
            local baseSize = select(2, GameFontNormalSmall:GetFont())
            profileTitle:SetFont(font, baseSize * 0.75, "OUTLINE")  -- Fixed 75% of base size
        end
    end

    -- Store reference for updates
    frame.UpdateProfileTitle = UpdateProfileTitle

    -- Cancel button (moved to tab panel)
    local cancelBtn = CreateFrame("Button", "$parentCancel", tabPanel, "GameMenuButtonTemplate")
    cancelBtn:SetSize(80, UI_CONSTANTS.BUTTON_HEIGHT)
    cancelBtn:SetPoint("BOTTOM", tabPanel, "BOTTOM", 0, 40)
    cancelBtn:SetText("Cancel")
    cancelBtn:SetScript("OnClick", function()
        -- Simply revert to saved settings and close
        addon.ApplyConfig(saveHard)
        frame:Hide()
    end)
    
    -- Apply button (moved to tab panel)
    local applyBtn = CreateFrame("Button", "$parentApply", tabPanel, "GameMenuButtonTemplate")
    applyBtn:SetSize(80, UI_CONSTANTS.BUTTON_HEIGHT)
    applyBtn:SetPoint("BOTTOM", tabPanel, "BOTTOM", 0, 10)
    applyBtn:SetText("Apply")
    applyBtn:SetScript("OnClick", function()
        local currentProfile = addon.GetCurrentProfileName and addon.GetCurrentProfileName() or "Default"

        -- Function to save the settings
        local function SaveSettings(profileName)
            -- Copy saveSoft to saveHard
            for k, v in pairs(saveSoft) do
                if type(v) == "table" then
                    if not addon.saveHard[k] then
                        addon.saveHard[k] = {}  -- Create section if it doesn't exist
                    end
                    for k2, v2 in pairs(v) do
                        if type(v2) == "table" then
                            addon.saveHard[k][k2] = {}
                            for i, val in pairs(v2) do
                                addon.saveHard[k][k2][i] = val
                            end
                        else
                            addon.saveHard[k][k2] = v2
                        end
                    end
                else
                    addon.saveHard[k] = v
                end
            end

            -- Save to current profile
            if addon.SaveProfile then
                addon.SaveProfile(profileName)
            end

            -- Save profile preference for this character
            if not GearhouseDB then
                GearhouseDB = {}
            end
            GearhouseDB.currentProfile = profileName

            -- Apply all settings using unified function
            addon.ApplyConfig(saveHard)

            print("Gearhouse: Settings saved to profile '" .. profileName .. "'")

            -- Update the current profile display if on Profiles tab
            if addon.RefreshProfilesUI then
                addon.RefreshProfilesUI()
            end

            -- Update the title
            if GH_ControlFrame and GH_ControlFrame.UpdateProfileTitle then
                GH_ControlFrame.UpdateProfileTitle()
            end
        end

        if currentProfile == "Default" then
            -- Use the shared dialog function with custom text and callback
            if addon.ShowNewProfileDialog then
                local customText = "You cannot modify the Default profile. Please enter a name for a new profile to save your changes:"
                local customCallback = function(profileName)
                    -- Save the settings to the newly created profile
                    SaveSettings(profileName)
                end

                -- Pass saveSoft as the data to use for the new profile
                addon.ShowNewProfileDialog(customText, saveSoft, customCallback)
            end
        else
            -- Save to existing profile
            SaveSettings(currentProfile)
        end
    end)
    
    -- OnShow - refresh all values
    frame:HookScript("OnShow", function(self)
        self:EnableKeyboard(true)
        if GetCurrentKeyBoardFocus() then
            GetCurrentKeyBoardFocus():ClearFocus()
        end
        saveSoft = addon.deepCopy(saveHard)

        -- Update the profile name in the title
        if self.UpdateProfileTitle then
            self.UpdateProfileTitle()
        end

        -- Reset to Units tab and rebuild content
        activeTab = "Units"
        for name, btn in pairs(tabButtons) do
            if name == activeTab then
                btn.bg:SetVertexColor(0.176, 0.176, 0.176, 1)  -- Active
                btn.text:SetTextColor(1, 0.82, 0, 1)  -- System yellow
            else
                btn.bg:SetVertexColor(0.1, 0.1, 0.1, 0.5)  -- Inactive
                btn.text:SetTextColor(0.7, 0.7, 0.7, 1)  -- Grey
            end
        end
        BuildTabContent(activeTab)

        -- Use the automatic refresh system to update ALL controls (not just active tab)
        -- since the config may have changed while the panel was closed
        RefreshAllControls()
        
        -- Reset section collapse states: Global expanded, all others collapsed
        if globalSection and globalSection.isExpanded == false then
            globalSection.Toggle()  -- Expand if collapsed
        end
        if playerSection and playerSection.isExpanded == true then
            playerSection.Toggle()  -- Collapse if expanded
        end
        if targetSection and targetSection.isExpanded == true then
            targetSection.Toggle()  -- Collapse if expanded
        end
        if petSection and petSection.isExpanded == true then
            petSection.Toggle()  -- Collapse if expanded
        end
    end)
    
    -- ESC handler
    frame:SetScript("OnKeyDown", function(self, key)
        if key == "ESCAPE" then
            self:SetPropagateKeyboardInput(false)
            -- Same as cancel - revert and close
            addon.ApplyConfig(saveHard)
            self:Hide()
        else
            self:SetPropagateKeyboardInput(true)
        end
    end)
    
    -- Store controls reference
    frame.controls = controls
    
    return frame
end

-- Export function for opening the window
function addon.CreateControlWindow()
    if not GH_ControlFrame then
        CreateControlPanel()
    end
    return GH_ControlFrame
end

-- Maintain compatibility with old name temporarily
addon.CreateOptionsWindow = addon.CreateControlWindow