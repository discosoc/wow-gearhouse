-- Gearhouse Unit Frames Module
local addonName, addon = ...

-- Get custom colors from addon namespace
local GH_COLORS = addon.GH_COLORS

-- Default color constants using custom GH colors
local DEFAULT_COLORS = {
    BLUE_MANA = GH_COLORS.GH_BLUE,
    RED_HOSTILE = GH_COLORS.GH_RED,
    GREEN_FRIENDLY = GH_COLORS.GH_GREEN,
    YELLOW_NEUTRAL = GH_COLORS.GH_YELLOW
}

-- Expose colors to addon namespace
addon.DEFAULT_COLORS = DEFAULT_COLORS

-- Get config from main addon
-- IMPORTANT: We reference addon.saveHard dynamically to get current values after profile loads
-- This can be overridden temporarily when applying config from controls
local currentConfigOverride = nil
local function getCurrentConfig()
    return currentConfigOverride or addon.saveHard
end

-- Create the player frame (use Button with SecureUnitButtonTemplate for right-click menu)
local playerFrame = CreateFrame("Button", "GH_PlayerFrame", UIParent, "SecureUnitButtonTemplate")
playerFrame:SetSize(200, 60)
playerFrame:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 200)  -- Use bottom-center anchor
playerFrame:EnableMouse(true)

-- Set up secure attributes for right-click menu
playerFrame:SetAttribute("unit", "player")
playerFrame:SetAttribute("type1", "target")
playerFrame:SetAttribute("type2", "togglemenu")
playerFrame:RegisterForClicks("AnyUp")

-- Player frame background
playerFrame.bg = playerFrame:CreateTexture(nil, "BACKGROUND")
playerFrame.bg:SetAllPoints()
playerFrame.bg:SetColorTexture(0, 0, 0, 0.5)

-- Player health bar
playerFrame.healthBar = CreateFrame("StatusBar", nil, playerFrame)
playerFrame.healthBar:SetPoint("TOPLEFT", playerFrame, "TOPLEFT", 2, -2)
playerFrame.healthBar:SetPoint("TOPRIGHT", playerFrame, "TOPRIGHT", -2, -2)
playerFrame.healthBar:SetHeight(28)
playerFrame.healthBar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")

-- Add OnUpdate for smooth health animations (12.0.0 Secret Values compatible)
playerFrame.healthBar:SetScript("OnUpdate", function(self, elapsed)
	local healthPercent = UnitHealthPercent("player") or 0

	-- Check if we can perform arithmetic on the value (may be secret during combat)
	if not canaccessvalue(healthPercent) then
		-- Value is secret - just pass directly to SetValue (no smoothing this frame)
		self:SetValue(healthPercent)
		return
	end

	local currentValue = self:GetValue()
	-- Also check if currentValue is accessible (bar may have stored a secret value previously)
	if not canaccessvalue(currentValue) then
		self:SetValue(healthPercent)
		return
	end
	if healthPercent ~= currentValue then
		local difference = math.abs(healthPercent - currentValue)
		-- Skip smoothing for large jumps (>20%)
		if difference > 0.2 then
			self:SetValue(healthPercent)
		else
			-- Smooth interpolation: move 30% of distance per frame
			local newValue = currentValue + (healthPercent - currentValue) * 0.3
			self:SetValue(newValue)
		end
	end
end)

-- Player health text
playerFrame.healthText = playerFrame.healthBar:CreateFontString(nil, "OVERLAY")
playerFrame.healthText:SetPoint("CENTER", playerFrame.healthBar, "CENTER")
playerFrame.healthText:SetFont("Fonts\\FRIZQT__.TTF", 12)  -- Default font, no outline

-- Player resource bar (mana/energy/rage/etc)
playerFrame.resourceBar = CreateFrame("StatusBar", nil, playerFrame)
playerFrame.resourceBar:SetPoint("TOPLEFT", playerFrame.healthBar, "BOTTOMLEFT", 0, -2)
playerFrame.resourceBar:SetPoint("TOPRIGHT", playerFrame.healthBar, "BOTTOMRIGHT", 0, -2)
playerFrame.resourceBar:SetHeight(24)
playerFrame.resourceBar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")

-- Player resource text
playerFrame.resourceText = playerFrame.resourceBar:CreateFontString(nil, "OVERLAY")
playerFrame.resourceText:SetPoint("CENTER", playerFrame.resourceBar, "CENTER")
playerFrame.resourceText:SetFont("Fonts\\FRIZQT__.TTF", 12)  -- Default font, no outline

-- Add OnUpdate for smooth resource animations (12.0.0 Secret Values compatible)
playerFrame.resourceBar:SetScript("OnUpdate", function(self, elapsed)
	local resourcePercent = UnitPowerPercent("player") or 0

	-- Check if we can perform arithmetic on the value (may be secret during combat)
	if not canaccessvalue(resourcePercent) then
		-- Value is secret - just pass directly to SetValue (no smoothing this frame)
		self:SetValue(resourcePercent)
		return
	end

	local currentValue = self:GetValue()
	-- Also check if currentValue is accessible (bar may have stored a secret value previously)
	if not canaccessvalue(currentValue) then
		self:SetValue(resourcePercent)
		return
	end
	if resourcePercent ~= currentValue then
		local difference = math.abs(resourcePercent - currentValue)
		-- Skip smoothing for large jumps (mounting, drinking potions, etc.)
		if difference > 0.2 then
			self:SetValue(resourcePercent)
		else
			-- Smooth interpolation: move 30% of distance per frame
			local newValue = currentValue + (resourcePercent - currentValue) * 0.3
			self:SetValue(newValue)
		end
	end
end)

-- Create the target frame (use Button with SecureUnitButtonTemplate for right-click menu)
local targetFrame = CreateFrame("Button", "GH_TargetFrame", UIParent, "SecureUnitButtonTemplate")
targetFrame:SetSize(200, 60)
targetFrame:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 300)  -- Use bottom-center anchor
targetFrame:EnableMouse(true)

-- Set up secure attributes for right-click menu
targetFrame:SetAttribute("unit", "target")
targetFrame:SetAttribute("type1", "target")
targetFrame:SetAttribute("type2", "togglemenu")
targetFrame:RegisterForClicks("AnyUp")

-- Target frame background
targetFrame.bg = targetFrame:CreateTexture(nil, "BACKGROUND")
targetFrame.bg:SetAllPoints()
targetFrame.bg:SetColorTexture(0, 0, 0, 0.5)

-- Target health bar
targetFrame.healthBar = CreateFrame("StatusBar", nil, targetFrame)
targetFrame.healthBar:SetPoint("TOPLEFT", targetFrame, "TOPLEFT", 2, -2)
targetFrame.healthBar:SetPoint("TOPRIGHT", targetFrame, "TOPRIGHT", -2, -2)
targetFrame.healthBar:SetHeight(28)
targetFrame.healthBar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")

-- Add OnUpdate for smooth health animations (12.0.0 Secret Values compatible)
targetFrame.healthBar:SetScript("OnUpdate", function(self, elapsed)
	if UnitExists("target") then
		local healthPercent = UnitHealthPercent("target") or 0

		-- Check if we can perform arithmetic on the value (may be secret during combat)
		if not canaccessvalue(healthPercent) then
			-- Value is secret - just pass directly to SetValue (no smoothing this frame)
			self:SetValue(healthPercent)
			return
		end

		local currentValue = self:GetValue()
		-- Also check if currentValue is accessible (bar may have stored a secret value previously)
		if not canaccessvalue(currentValue) then
			self:SetValue(healthPercent)
			return
		end
		if healthPercent ~= currentValue then
			local difference = math.abs(healthPercent - currentValue)
			-- Skip smoothing for large jumps (>20%)
			if difference > 0.2 then
				self:SetValue(healthPercent)
			else
				-- Smooth interpolation: move 30% of distance per frame
				local newValue = currentValue + (healthPercent - currentValue) * 0.3
				self:SetValue(newValue)
			end
		end
	end
end)

-- Target health text
targetFrame.healthText = targetFrame.healthBar:CreateFontString(nil, "OVERLAY")
targetFrame.healthText:SetPoint("CENTER", targetFrame.healthBar, "CENTER")
targetFrame.healthText:SetFont("Fonts\\FRIZQT__.TTF", 12)  -- Default font, no outline

-- Target resource bar
targetFrame.resourceBar = CreateFrame("StatusBar", nil, targetFrame)
targetFrame.resourceBar:SetPoint("TOPLEFT", targetFrame.healthBar, "BOTTOMLEFT", 0, -2)
targetFrame.resourceBar:SetPoint("TOPRIGHT", targetFrame.healthBar, "BOTTOMRIGHT", 0, -2)
targetFrame.resourceBar:SetHeight(24)
targetFrame.resourceBar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")

-- Target resource text
targetFrame.resourceText = targetFrame.resourceBar:CreateFontString(nil, "OVERLAY")
targetFrame.resourceText:SetPoint("CENTER", targetFrame.resourceBar, "CENTER")
targetFrame.resourceText:SetFont("Fonts\\FRIZQT__.TTF", 12)  -- Default font, no outline

-- Add OnUpdate for smooth resource animations (12.0.0 Secret Values compatible)
targetFrame.resourceBar:SetScript("OnUpdate", function(self, elapsed)
	-- Only update if showing normal target resource, not alternative resources
	local config = getCurrentConfig()
	if UnitExists("target") and not (config.target and config.target.showAltResource) then
		local resourcePercent = UnitPowerPercent("target") or 0

		-- Check if we can perform arithmetic on the value (may be secret during combat)
		if not canaccessvalue(resourcePercent) then
			-- Value is secret - just pass directly to SetValue (no smoothing this frame)
			self:SetValue(resourcePercent)
			return
		end

		local currentValue = self:GetValue()
		-- Also check if currentValue is accessible (bar may have stored a secret value previously)
		if not canaccessvalue(currentValue) then
			self:SetValue(resourcePercent)
			return
		end
		if resourcePercent ~= currentValue then
			local difference = math.abs(resourcePercent - currentValue)
			-- Skip smoothing for large jumps
			if difference > 0.2 then
				self:SetValue(resourcePercent)
			else
				-- Smooth interpolation: move 30% of distance per frame
				local newValue = currentValue + (resourcePercent - currentValue) * 0.3
				self:SetValue(newValue)
			end
		end
	end
end)

-- Range finder border: shown over the target frame edges when an attackable target is out of range
local RANGE_BORDER_SIZE = 4
local RANGE_CHECK_INTERVAL = 0.1

-- Non-secure child frame so it layers above the bars without touching the secure parent
targetFrame.rangeBorder = CreateFrame("Frame", nil, targetFrame)
targetFrame.rangeBorder:SetAllPoints()
targetFrame.rangeBorder:SetFrameLevel(targetFrame:GetFrameLevel() + 10)
targetFrame.rangeBorder:SetAlpha(0)
targetFrame.rangeBorder.edges = {}

local function createRangeEdge(point1, point2, isHorizontal)
	local edge = targetFrame.rangeBorder:CreateTexture(nil, "OVERLAY")
	edge:SetPoint(point1)
	edge:SetPoint(point2)
	if isHorizontal then
		edge:SetHeight(RANGE_BORDER_SIZE)
	else
		edge:SetWidth(RANGE_BORDER_SIZE)
	end
	table.insert(targetFrame.rangeBorder.edges, edge)
end

createRangeEdge("TOPLEFT", "TOPRIGHT", true)
createRangeEdge("BOTTOMLEFT", "BOTTOMRIGHT", true)
createRangeEdge("TOPLEFT", "BOTTOMLEFT", false)
createRangeEdge("TOPRIGHT", "BOTTOMRIGHT", false)

local function isTargetOutOfRange(spell)
	if not spell or spell == "" then return false end
	if not UnitExists("target") or UnitIsDead("target") or not UnitCanAttack("player", "target") then
		return false
	end
	local inRange = C_Spell.IsSpellInRange(tonumber(spell) or spell, "target")
	if inRange == nil or not canaccessvalue(inRange) then return false end
	return inRange == false
end

targetFrame.rangeBorder.elapsed = 0
targetFrame.rangeBorder:SetScript("OnUpdate", function(self, elapsed)
	self.elapsed = self.elapsed + elapsed
	if self.elapsed < RANGE_CHECK_INTERVAL then return end
	self.elapsed = 0
	self:SetAlpha((self.enabled and isTargetOutOfRange(self.spell)) and 1 or 0)
end)

-- Create the pet frame (use Button with SecureUnitButtonTemplate for right-click menu)
local petFrame = CreateFrame("Button", "GH_PetFrame", UIParent, "SecureUnitButtonTemplate")
petFrame:SetSize(150, 40)
petFrame:SetPoint("BOTTOM", UIParent, "BOTTOM", -200, 200)  -- Use bottom-center anchor
petFrame:EnableMouse(true)

-- Set up secure attributes for right-click menu
petFrame:SetAttribute("unit", "pet")
petFrame:SetAttribute("type1", "target")
petFrame:SetAttribute("type2", "togglemenu")
petFrame:RegisterForClicks("AnyUp")

-- Pet frame background
petFrame.bg = petFrame:CreateTexture(nil, "BACKGROUND")
petFrame.bg:SetAllPoints()
petFrame.bg:SetColorTexture(0, 0, 0, 0.5)

-- Pet health bar
petFrame.healthBar = CreateFrame("StatusBar", nil, petFrame)
petFrame.healthBar:SetPoint("TOPLEFT", petFrame, "TOPLEFT", 2, -2)
petFrame.healthBar:SetPoint("TOPRIGHT", petFrame, "TOPRIGHT", -2, -2)
petFrame.healthBar:SetHeight(20)
petFrame.healthBar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")

-- Add OnUpdate for smooth health animations (12.0.0 Secret Values compatible)
petFrame.healthBar:SetScript("OnUpdate", function(self, elapsed)
	if UnitExists("pet") then
		local healthPercent = UnitHealthPercent("pet") or 0

		-- Check if we can perform arithmetic on the value (may be secret during combat)
		if not canaccessvalue(healthPercent) then
			-- Value is secret - just pass directly to SetValue (no smoothing this frame)
			self:SetValue(healthPercent)
			return
		end

		local currentValue = self:GetValue()
		-- Also check if currentValue is accessible (bar may have stored a secret value previously)
		if not canaccessvalue(currentValue) then
			self:SetValue(healthPercent)
			return
		end
		if healthPercent ~= currentValue then
			local difference = math.abs(healthPercent - currentValue)
			-- Skip smoothing for large jumps (>20%)
			if difference > 0.2 then
				self:SetValue(healthPercent)
			else
				-- Smooth interpolation: move 30% of distance per frame
				local newValue = currentValue + (healthPercent - currentValue) * 0.3
				self:SetValue(newValue)
			end
		end
	end
end)

-- Pet health text
petFrame.healthText = petFrame.healthBar:CreateFontString(nil, "OVERLAY")
petFrame.healthText:SetPoint("CENTER", petFrame.healthBar, "CENTER")
petFrame.healthText:SetFont("Fonts\\FRIZQT__.TTF", 12)  -- Default font, no outline

-- Pet resource bar (energy/focus)
petFrame.resourceBar = CreateFrame("StatusBar", nil, petFrame)
petFrame.resourceBar:SetPoint("TOPLEFT", petFrame.healthBar, "BOTTOMLEFT", 0, -2)
petFrame.resourceBar:SetPoint("TOPRIGHT", petFrame.healthBar, "BOTTOMRIGHT", 0, -2)
petFrame.resourceBar:SetHeight(14)
petFrame.resourceBar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")

-- Pet resource text
petFrame.resourceText = petFrame.resourceBar:CreateFontString(nil, "OVERLAY")
petFrame.resourceText:SetPoint("CENTER", petFrame.resourceBar, "CENTER")
petFrame.resourceText:SetFont("Fonts\\FRIZQT__.TTF", 12)  -- Default font, no outline

-- Add OnUpdate for smooth resource animations (12.0.0 Secret Values compatible)
petFrame.resourceBar:SetScript("OnUpdate", function(self, elapsed)
	if UnitExists("pet") then
		local resourcePercent = UnitPowerPercent("pet") or 0

		-- Check if we can perform arithmetic on the value (may be secret during combat)
		if not canaccessvalue(resourcePercent) then
			-- Value is secret - just pass directly to SetValue (no smoothing this frame)
			self:SetValue(resourcePercent)
			return
		end

		local currentValue = self:GetValue()
		-- Also check if currentValue is accessible (bar may have stored a secret value previously)
		if not canaccessvalue(currentValue) then
			self:SetValue(resourcePercent)
			return
		end
		if resourcePercent ~= currentValue then
			local difference = math.abs(resourcePercent - currentValue)
			-- Skip smoothing for large jumps
			if difference > 0.2 then
				self:SetValue(resourcePercent)
			else
				-- Smooth interpolation: move 30% of distance per frame
				local newValue = currentValue + (resourcePercent - currentValue) * 0.3
				self:SetValue(newValue)
			end
		end
	end
end)

-- Expose frames to addon namespace
addon.playerFrame = playerFrame
addon.targetFrame = targetFrame
addon.petFrame = petFrame

-- Forward declare update functions
local UpdatePlayerFrame, UpdateTargetFrame, UpdatePetFrame

-- Helper function to calculate bar heights based on frame height and configuration
local function CalculateBarHeights(frameHeight, config, barCount)
    -- Default to 2 bars if not specified
    barCount = barCount or 2
    
    -- Calculate padding: 2 top, 2 bottom, 2 between each bar
    local totalPadding = 4 + (2 * (barCount - 1))
    local availableHeight = frameHeight - totalPadding
    
    -- Get health bar percentage from config (default to 0.54 if not set)
    local healthPercent = (config and config.global and config.global.healthBarPercent) or 0.54
    
    -- Ensure healthPercent is within valid range
    if healthPercent < 0.1 then healthPercent = 0.1 end
    if healthPercent > 1.0 then healthPercent = 1.0 end
    
    local healthHeight = math.floor(availableHeight * healthPercent)
    
    if barCount == 2 then
        -- Simple case: health and one other bar
        local resourceHeight = availableHeight - healthHeight
        return healthHeight, resourceHeight
    elseif barCount == 3 then
        -- Future case: health and two other bars split evenly
        local remainingHeight = availableHeight - healthHeight
        local secondBarHeight = math.floor(remainingHeight / 2)
        local thirdBarHeight = remainingHeight - secondBarHeight
        return healthHeight, secondBarHeight, thirdBarHeight
    else
        -- Just return health height for single bar or unknown cases
        return healthHeight
    end
end

-- Helper function to format numbers based on selected format (12.0.0 Secret Values compatible)
local function FormatNumber(current, max, format)
    if not current or not max then return "" end

    format = format or "Short"  -- Default to Short if not specified

    if format == "None" then
        return ""
    end

    -- Check if values are accessible (not secret) for arithmetic/comparisons
    local canAccess = canaccessvalue(current) and canaccessvalue(max)

    if format == "Percent" then
        if canAccess and max > 0 then
            local percent = (current / max) * 100
            return string.format("%.0f%%", percent)
        else
            -- Can't do arithmetic - use AbbreviateNumbers as fallback (accepts secrets)
            return AbbreviateNumbers(current)
        end
    elseif format == "Long" then
        if canAccess then
            -- Add comma separators for thousands
            local formatted = tostring(current)
            local k
            while true do
                formatted, k = string.gsub(formatted, "^(-?%d+)(%d%d%d)", '%1,%2')
                if k == 0 then break end
            end
            return formatted
        else
            -- Use AbbreviateLargeNumbers for secret values (uses string operations internally)
            return AbbreviateLargeNumbers(current)
        end
    elseif format == "Short" then
        if canAccess then
            -- Display full number up to 999, abbreviate larger numbers
            if current < 1000 then
                return tostring(current)
            elseif current < 1000000 then
                -- Thousands (K)
                local thousands = current / 1000
                if thousands < 10 then
                    return string.format("%.1f K", thousands)  -- Show 1 decimal for < 10K
                else
                    return string.format("%.0f K", thousands)  -- No decimals for >= 10K
                end
            elseif current < 1000000000 then
                -- Millions (M)
                local millions = current / 1000000
                if millions < 10 then
                    return string.format("%.1f M", millions)
                else
                    return string.format("%.0f M", millions)
                end
            elseif current < 1000000000000 then
                -- Billions (B)
                local billions = current / 1000000000
                if billions < 10 then
                    return string.format("%.1f B", billions)
                else
                    return string.format("%.0f B", billions)
                end
            else
                -- Trillions (T)
                local trillions = current / 1000000000000
                if trillions < 10 then
                    return string.format("%.1f T", trillions)
                else
                    return string.format("%.0f T", trillions)
                end
            end
        else
            -- Use AbbreviateNumbers API for secret values (12.0.0 native API that accepts secrets)
            return AbbreviateNumbers(current)
        end
    end

    return tostring(current)  -- Fallback
end

-- Apply unit frame configuration
local function ApplyUnitFrameConfig(configToUse)
    configToUse = configToUse or addon.saveHard

    -- Temporarily override the config for the update functions
    currentConfigOverride = configToUse
    
    -- Get the texture path for the selected texture
    local texturePath = addon.BAR_TEXTURES and configToUse.global and addon.BAR_TEXTURES[configToUse.global.barTexture]
    if not texturePath then
        texturePath = "Interface\\TargetingFrame\\UI-StatusBar"  -- fallback
    end

    -- Get the font path for the selected font
    local fontPath = addon.TEXT_FONTS and configToUse.global and addon.TEXT_FONTS[configToUse.global.textFont]
    if not fontPath then
        fontPath = "Fonts\\FRIZQT__.TTF"  -- fallback to default
    end

    -- Get text color
    local textColor = (configToUse.global and configToUse.global.textColor) or {1, 1, 1}
    
    -- Player frame
    if configToUse.player and configToUse.player.enabled then
        -- Don't show here - let UpdatePlayerFrame handle visibility

        local pWidth = (configToUse.player.useGlobalWidth and configToUse.global and configToUse.global.width) or configToUse.player.width
        local pHeight = (configToUse.player.useGlobalHeight and configToUse.global and configToUse.global.height) or configToUse.player.height
        
        playerFrame:SetSize(pWidth, pHeight)
        
        -- Calculate and apply dynamic bar heights
        local healthHeight, resourceHeight = CalculateBarHeights(pHeight, configToUse)
        playerFrame.healthBar:SetHeight(healthHeight)
        playerFrame.resourceBar:SetHeight(resourceHeight)
        
        -- Apply texture
        playerFrame.healthBar:SetStatusBarTexture(texturePath)
        playerFrame.resourceBar:SetStatusBarTexture(texturePath)
        
        -- Apply text font and color
        playerFrame.healthText:SetFont(fontPath, 12)
        playerFrame.healthText:SetTextColor(textColor[1], textColor[2], textColor[3], 1)
        playerFrame.resourceText:SetFont(fontPath, 12)
        playerFrame.resourceText:SetTextColor(textColor[1], textColor[2], textColor[3], 1)
        
        -- Check if bars are too small for text (text height is ~12px, need 14px minimum)
        if healthHeight < 14 then
            playerFrame.healthText:Hide()
        else
            playerFrame.healthText:Show()
        end
        
        if resourceHeight < 14 then
            playerFrame.resourceText:Hide()
        else
            playerFrame.resourceText:Show()
        end
        
        -- Apply position
        playerFrame:ClearAllPoints()
        playerFrame:SetPoint("BOTTOM", UIParent, "BOTTOM", configToUse.player.positionX or 0, configToUse.player.positionY or 200)
        
        -- Store class color setting (removed - now read directly from config)
        
        -- Apply health color based on priority: 1. Class, 2. Custom, 3. Global
        if not configToUse.player.useClassColor then
            local pHealthColor
            if not configToUse.player.useGlobalHealthColor then
                -- Use custom color
                pHealthColor = configToUse.player.healthColor
            else
                -- Use global color (default)
                pHealthColor = configToUse.global.healthColor
            end
            playerFrame.healthBar:SetStatusBarColor(pHealthColor[1], pHealthColor[2], pHealthColor[3], 1)
        end
        
        -- Store configured resource color for use in update functions
        local pResourceColor
        if not configToUse.player.useGlobalResourceColor then
            -- Use custom resource color
            pResourceColor = configToUse.player.resourceColor
        else
            -- Use global resource color (default)
            pResourceColor = configToUse.global.resourceColor
        end
        playerFrame.configuredResourceColor = pResourceColor
        
        -- Apply resource color immediately regardless of resource type
        playerFrame.resourceBar:SetStatusBarColor(pResourceColor[1], pResourceColor[2], pResourceColor[3], 1)

        -- Set up visibility state driver
        if configToUse.player.hideWithoutTarget then
            -- Hide when no target and not in combat, show in combat or with target
            RegisterStateDriver(playerFrame, "visibility", "[combat] show; [@target,exists] show; hide")
        else
            -- Always show when enabled
            RegisterStateDriver(playerFrame, "visibility", "show")
        end
    else
        -- Frame is disabled - always hide
        RegisterStateDriver(playerFrame, "visibility", "hide")
    end
    
    -- Target frame
    if configToUse.target and configToUse.target.enabled then
        local tWidth = (configToUse.target.useGlobalWidth and configToUse.global and configToUse.global.width) or configToUse.target.width
        local tHeight = (configToUse.target.useGlobalHeight and configToUse.global and configToUse.global.height) or configToUse.target.height
        local tResourceColor = (configToUse.target.useGlobalResourceColor and configToUse.global and configToUse.global.resourceColor) or configToUse.target.resourceColor
        
        targetFrame:SetSize(tWidth, tHeight)
        
        -- Calculate and apply dynamic bar heights
        local healthHeight, resourceHeight = CalculateBarHeights(tHeight, configToUse)
        targetFrame.healthBar:SetHeight(healthHeight)
        targetFrame.resourceBar:SetHeight(resourceHeight)
        
        -- Apply texture
        targetFrame.healthBar:SetStatusBarTexture(texturePath)
        targetFrame.resourceBar:SetStatusBarTexture(texturePath)
        
        -- Apply text font and color
        targetFrame.healthText:SetFont(fontPath, 12)
        targetFrame.healthText:SetTextColor(textColor[1], textColor[2], textColor[3], 1)
        targetFrame.resourceText:SetFont(fontPath, 12)
        targetFrame.resourceText:SetTextColor(textColor[1], textColor[2], textColor[3], 1)
        
        -- Check if bars are too small for text (text height is ~12px, need 14px minimum)
        if healthHeight < 14 then
            targetFrame.healthText:Hide()
        else
            targetFrame.healthText:Show()
        end
        
        if resourceHeight < 14 then
            targetFrame.resourceText:Hide()
        else
            targetFrame.resourceText:Show()
        end
        
        -- Apply position
        targetFrame:ClearAllPoints()
        targetFrame:SetPoint("BOTTOM", UIParent, "BOTTOM", configToUse.target.positionX or 0, configToUse.target.positionY or 300)
        
        -- Store threat color setting for use in update functions
        targetFrame.useThreatColor = configToUse.target.useThreatColor

        -- Range finder settings (read by the border's OnUpdate)
        local rangeBorder = targetFrame.rangeBorder
        rangeBorder.enabled = configToUse.target.rangeFinder
        rangeBorder.spell = strtrim(configToUse.target.rangeFinderSpell or "")
        local rangeColor = configToUse.target.rangeFinderColor or GH_COLORS.GH_RED
        for _, edge in ipairs(rangeBorder.edges) do
            edge:SetColorTexture(rangeColor[1], rangeColor[2], rangeColor[3], 1)
        end
        if not rangeBorder.enabled then
            rangeBorder:SetAlpha(0)
        end
        
        -- Apply health color only if not using threat-based coloring
        if not configToUse.target.useThreatColor then
            local tHealthColor
            if not configToUse.target.useGlobalHealthColor then
                -- Use custom color
                tHealthColor = configToUse.target.healthColor
            else
                -- Use global color (default)
                tHealthColor = configToUse.global.healthColor
            end
            targetFrame.healthBar:SetStatusBarColor(tHealthColor[1], tHealthColor[2], tHealthColor[3], 1)
        else
            -- If threat-based coloring is enabled and target exists, apply threat color
            if UnitExists("target") then
                local reaction = UnitReaction("target", "player")
                -- Guard against secret values (12.0.0 compatible)
                if reaction and canaccessvalue(reaction) then
                    local threatColor
                    if reaction <= 3 then  -- Hostile (1-3)
                        threatColor = DEFAULT_COLORS.RED_HOSTILE
                    elseif reaction == 4 then  -- Neutral
                        threatColor = DEFAULT_COLORS.YELLOW_NEUTRAL
                    else  -- Friendly (5+)
                        threatColor = DEFAULT_COLORS.GREEN_FRIENDLY
                    end
                    targetFrame.healthBar:SetStatusBarColor(threatColor[1], threatColor[2], threatColor[3], 1)
                end
            end
        end
        
        -- Store configured resource color for use in update functions
        targetFrame.configuredResourceColor = tResourceColor
        
        -- Apply resource color immediately if target exists
        if UnitExists("target") then
            targetFrame.resourceBar:SetStatusBarColor(tResourceColor[1], tResourceColor[2], tResourceColor[3], 1)
        end

        -- Set up visibility state driver - show when target exists
        RegisterStateDriver(targetFrame, "visibility", "[@target,exists] show; hide")
    else
        -- Frame is disabled - always hide
        RegisterStateDriver(targetFrame, "visibility", "hide")
    end

    -- Pet frame
    if configToUse.pet and configToUse.pet.enabled then
        local petWidth = (configToUse.pet.useGlobalWidth and configToUse.global and configToUse.global.width) or configToUse.pet.width
        local petHeight = (configToUse.pet.useGlobalHeight and configToUse.global and configToUse.global.height) or configToUse.pet.height
        local petHealthColor
        if not configToUse.pet.useGlobalHealthColor then
            -- Use custom color
            petHealthColor = configToUse.pet.healthColor
        else
            -- Use global color (default)
            petHealthColor = configToUse.global.healthColor
        end
        
        local petResourceColor
        if not configToUse.pet.useGlobalResourceColor then
            -- Use custom resource color
            petResourceColor = configToUse.pet.resourceColor
        else
            -- Use global resource color (default)
            petResourceColor = configToUse.global.resourceColor
        end
        
        petFrame:SetSize(petWidth, petHeight)
        
        -- Calculate and apply dynamic bar heights
        local healthHeight, resourceHeight = CalculateBarHeights(petHeight, configToUse)
        petFrame.healthBar:SetHeight(healthHeight)
        petFrame.resourceBar:SetHeight(resourceHeight)
        
        -- Apply texture
        petFrame.healthBar:SetStatusBarTexture(texturePath)
        petFrame.resourceBar:SetStatusBarTexture(texturePath)
        
        -- Apply text font and color
        petFrame.healthText:SetFont(fontPath, 12)
        petFrame.healthText:SetTextColor(textColor[1], textColor[2], textColor[3], 1)
        petFrame.resourceText:SetFont(fontPath, 12)
        petFrame.resourceText:SetTextColor(textColor[1], textColor[2], textColor[3], 1)
        
        -- Check if bars are too small for text (text height is ~12px, need 14px minimum)
        if healthHeight < 14 then
            petFrame.healthText:Hide()
        else
            petFrame.healthText:Show()
        end
        
        if resourceHeight < 14 then
            petFrame.resourceText:Hide()
        else
            petFrame.resourceText:Show()
        end
        
        -- Apply position
        petFrame:ClearAllPoints()
        petFrame:SetPoint("BOTTOM", UIParent, "BOTTOM", configToUse.pet.positionX or -200, configToUse.pet.positionY or 200)
        
        -- Apply colors
        petFrame.healthBar:SetStatusBarColor(petHealthColor[1], petHealthColor[2], petHealthColor[3], 1)
        petFrame.configuredResourceColor = petResourceColor

        -- Set up visibility state driver - show when pet exists
        RegisterStateDriver(petFrame, "visibility", "[@pet,exists] show; hide")
    else
        -- Frame is disabled - always hide
        RegisterStateDriver(petFrame, "visibility", "hide")
    end

    -- Trigger frame updates to apply visibility changes
    UpdatePlayerFrame()
    UpdateTargetFrame()
    UpdatePetFrame()

    -- Clear the config override after applying
    currentConfigOverride = nil
end

-- Expose to addon namespace
addon.ApplyUnitFrameConfig = ApplyUnitFrameConfig

-- Update player frame (12.0.0 Secret Values compatible)
UpdatePlayerFrame = function()
    -- Note: Visibility is now controlled by RegisterStateDriver in ApplyUnitFrameConfig
    -- This function only updates bar values, colors, and text

    -- Get percentage values for StatusBar (these work with secret values system)
    local healthPercent = UnitHealthPercent("player") or 0
    local resourcePercent = UnitPowerPercent("player") or 0

    -- Get absolute values for text display (may be secret during combat)
    local health = UnitHealth("player")
    local maxHealth = UnitHealthMax("player")
    local resource = UnitPower("player")
    local maxResource = UnitPowerMax("player")
    local powerType = UnitPowerType("player")

    -- Update health bar using percentage (0-100 range)
    playerFrame.healthBar:SetMinMaxValues(0, 1)
    playerFrame.healthBar:SetValue(healthPercent)

    -- Format health text based on global setting
    local numberFormat = (getCurrentConfig().global and getCurrentConfig().global.numberFormat) or "Short"
    local healthText = FormatNumber(health, maxHealth, numberFormat)
    playerFrame.healthText:SetText(healthText)
    
    -- Only show health text if format isn't "None" and bar is tall enough
    if numberFormat ~= "None" and playerFrame.healthBar:GetHeight() >= 14 then
        playerFrame.healthText:Show()
    else
        playerFrame.healthText:Hide()
    end
    
    -- Color priority: 1. Class color, 2. Custom color, 3. Global color
    local healthColor
    if getCurrentConfig().player and getCurrentConfig().player.useClassColor then
        -- Priority 1: Use class color
        local _, classToken = UnitClass("player")
        if classToken and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classToken] then
            local classColor = RAID_CLASS_COLORS[classToken]
            playerFrame.healthBar:SetStatusBarColor(classColor.r, classColor.g, classColor.b, 1)
        else
            -- Fallback to black if RAID_CLASS_COLORS is unavailable
            playerFrame.healthBar:SetStatusBarColor(0, 0, 0, 1)
        end
    elseif getCurrentConfig().player and not getCurrentConfig().player.useGlobalHealthColor then
        -- Priority 2: Use custom health color (when NOT using global)
        healthColor = getCurrentConfig().player.healthColor
        playerFrame.healthBar:SetStatusBarColor(healthColor[1], healthColor[2], healthColor[3], 1)
    else
        -- Priority 3: Use global health color (default)
        healthColor = (getCurrentConfig().global and getCurrentConfig().global.healthColor) or DEFAULT_COLORS.GREEN_FRIENDLY
        playerFrame.healthBar:SetStatusBarColor(healthColor[1], healthColor[2], healthColor[3], 1)
    end
    
    -- Update resource bar using percentage (0-100 range)
    playerFrame.resourceBar:SetMinMaxValues(0, 1)
    playerFrame.resourceBar:SetValue(resourcePercent)

    -- Get resource color - always use configured color regardless of resource type
    local resourceColor
    if getCurrentConfig().player and not getCurrentConfig().player.useGlobalResourceColor then
        -- Use custom resource color
        resourceColor = getCurrentConfig().player.resourceColor
    else
        -- Use global resource color (default)
        resourceColor = (getCurrentConfig().global and getCurrentConfig().global.resourceColor) or DEFAULT_COLORS.BLUE_MANA
    end

    playerFrame.resourceBar:SetStatusBarColor(resourceColor[1], resourceColor[2], resourceColor[3], 1)

    -- Check if we have resources - must check canaccessvalue BEFORE any comparison on potentially secret values
    local hasResource = (not canaccessvalue(resourcePercent)) or resourcePercent > 0 or (canaccessvalue(maxResource) and maxResource > 0)
    if hasResource then
        local resourceText = FormatNumber(resource, maxResource, numberFormat)
        playerFrame.resourceText:SetText(resourceText)
        playerFrame.resourceBar:Show()
        -- Only show text if format isn't "None" and bar is tall enough
        if numberFormat ~= "None" and playerFrame.resourceBar:GetHeight() >= 14 then
            playerFrame.resourceText:Show()
        else
            playerFrame.resourceText:Hide()
        end
    else
        playerFrame.resourceBar:Hide()
        playerFrame.resourceText:Hide()
    end
end

-- Update target frame (12.0.0 Secret Values compatible)
UpdateTargetFrame = function()
    -- Note: Visibility is now controlled by RegisterStateDriver in ApplyUnitFrameConfig
    -- This function only updates bar values, colors, and text

    -- Only update if target exists
    if not UnitExists("target") then
        return
    end

    -- Get percentage values for StatusBar (these work with secret values system)
    local healthPercent = UnitHealthPercent("target") or 0
    local resourcePercent = UnitPowerPercent("target") or 0

    -- Get absolute values for text display (may be secret during combat)
    local health = UnitHealth("target")
    local maxHealth = UnitHealthMax("target")
    local resource = UnitPower("target")
    local maxResource = UnitPowerMax("target")
    local powerType = UnitPowerType("target")

    -- Update health bar using percentage (0-100 range)
    targetFrame.healthBar:SetMinMaxValues(0, 1)
    targetFrame.healthBar:SetValue(healthPercent)

    -- Format health text based on global setting
    local numberFormat = (getCurrentConfig().global and getCurrentConfig().global.numberFormat) or "Short"
    local healthText = FormatNumber(health, maxHealth, numberFormat)
    targetFrame.healthText:SetText(healthText)

    -- Only show health text if format isn't "None" and bar is tall enough
    if numberFormat ~= "None" and targetFrame.healthBar:GetHeight() >= 14 then
        targetFrame.healthText:Show()
    else
        targetFrame.healthText:Hide()
    end

    -- Determine health bar color
    local healthColor
    if getCurrentConfig().target and targetFrame.useThreatColor then
        -- Use threat-based coloring
        local reaction = UnitReaction("target", "player")
        -- Guard against secret values (12.0.0 compatible)
        if reaction and canaccessvalue(reaction) then
            if reaction <= 3 then  -- Hostile (1-3)
                healthColor = DEFAULT_COLORS.RED_HOSTILE
            elseif reaction == 4 then  -- Neutral
                healthColor = DEFAULT_COLORS.YELLOW_NEUTRAL
            else  -- Friendly (5+)
                healthColor = DEFAULT_COLORS.GREEN_FRIENDLY
            end
        else
            -- Fallback to configured color if reaction can't be determined or is secret
            healthColor = (getCurrentConfig().target.useGlobalHealthColor and getCurrentConfig().global and getCurrentConfig().global.healthColor) or getCurrentConfig().target.healthColor
        end
    else
        -- Use configured color with proper priority
        if getCurrentConfig().target and not getCurrentConfig().target.useGlobalHealthColor then
            -- Use custom color
            healthColor = getCurrentConfig().target.healthColor
        else
            -- Use global color (default)
            healthColor = (getCurrentConfig().global and getCurrentConfig().global.healthColor) or DEFAULT_COLORS.RED_HOSTILE
        end
    end

    -- Apply health bar color
    targetFrame.healthBar:SetStatusBarColor(healthColor[1], healthColor[2], healthColor[3], 1)

    -- Update resource or alternative health bar
    if getCurrentConfig().target and getCurrentConfig().target.showAltResource then
        -- Show alternative resource (health of targettarget or pet, or player secondary resource)
        local altUnit, altHealth, altMaxHealth
        local altColor

        if getCurrentConfig().target.altResourceType == "Player Resource" then
            -- Show player's secondary resource (combo points are the only one in Forever)
            if addon.playerSecondaryPowerType and addon.playerSecondaryPowerMax > 0 then
                -- Combo points are stored on the target, so read them via GetComboPoints
                local playerSecondary = GetComboPoints("player", "target")

                targetFrame.resourceBar:SetMinMaxValues(0, addon.playerSecondaryPowerMax)
                targetFrame.resourceBar:SetValue(playerSecondary)

                local altText = FormatNumber(playerSecondary, addon.playerSecondaryPowerMax, numberFormat)
                targetFrame.resourceText:SetText(altText)

                -- Use target frame's resource color
                local resourceColor
                if getCurrentConfig().target and not getCurrentConfig().target.useGlobalResourceColor then
                    resourceColor = getCurrentConfig().target.resourceColor
                else
                    resourceColor = (getCurrentConfig().global and getCurrentConfig().global.resourceColor) or DEFAULT_COLORS.BLUE_MANA
                end

                targetFrame.resourceBar:SetStatusBarColor(resourceColor[1], resourceColor[2], resourceColor[3], 1)

                targetFrame.resourceBar:Show()
                if numberFormat ~= "None" and targetFrame.resourceBar:GetHeight() >= 14 then
                    targetFrame.resourceText:Show()
                else
                    targetFrame.resourceText:Hide()
                end
            else
                -- No secondary resource for current class/form, hide the bar
                targetFrame.resourceBar:Hide()
                targetFrame.resourceText:Hide()
            end
        elseif getCurrentConfig().target.altResourceType == "Pet" then
            altUnit = "pet"

            -- Use pet frame's color configuration regardless of whether pet frame is enabled
            if getCurrentConfig().pet then
                if not getCurrentConfig().pet.useGlobalHealthColor then
                    -- Pet has custom color configured
                    altColor = getCurrentConfig().pet.healthColor
                else
                    -- Pet is set to use global color
                    altColor = (getCurrentConfig().global and getCurrentConfig().global.healthColor) or DEFAULT_COLORS.GREEN_FRIENDLY
                end
            else
                -- No pet configuration at all, use global
                altColor = (getCurrentConfig().global and getCurrentConfig().global.healthColor) or DEFAULT_COLORS.GREEN_FRIENDLY
            end

            if UnitExists(altUnit) then
                -- Use percentage for pet health (12.0.0 compatible)
                local altHealthPercent = UnitHealthPercent(altUnit) or 0
                altHealth = UnitHealth(altUnit)
                altMaxHealth = UnitHealthMax(altUnit)

                targetFrame.resourceBar:SetMinMaxValues(0, 1)
                targetFrame.resourceBar:SetValue(altHealthPercent)

                local altText = FormatNumber(altHealth, altMaxHealth, numberFormat)
                targetFrame.resourceText:SetText(altText)

                -- Apply the determined color
                targetFrame.resourceBar:SetStatusBarColor(altColor[1], altColor[2], altColor[3], 1)

                targetFrame.resourceBar:Show()
                if numberFormat ~= "None" and targetFrame.resourceBar:GetHeight() >= 14 then
                    targetFrame.resourceText:Show()
                else
                    targetFrame.resourceText:Hide()
                end
            else
                -- Alt unit doesn't exist, hide the bar
                targetFrame.resourceBar:Hide()
                targetFrame.resourceText:Hide()
            end
        else -- "Target of Target"
            altUnit = "targettarget"

            -- No targettarget config, use global health color
            altColor = (getCurrentConfig().global and getCurrentConfig().global.healthColor) or DEFAULT_COLORS.GREEN_FRIENDLY

            if UnitExists(altUnit) then
                -- Use percentage for targettarget health (12.0.0 compatible)
                local altHealthPercent = UnitHealthPercent(altUnit) or 0
                altHealth = UnitHealth(altUnit)
                altMaxHealth = UnitHealthMax(altUnit)

                targetFrame.resourceBar:SetMinMaxValues(0, 1)
                targetFrame.resourceBar:SetValue(altHealthPercent)

                local altText = FormatNumber(altHealth, altMaxHealth, numberFormat)
                targetFrame.resourceText:SetText(altText)

                -- Apply the determined color
                targetFrame.resourceBar:SetStatusBarColor(altColor[1], altColor[2], altColor[3], 1)

                targetFrame.resourceBar:Show()
                if numberFormat ~= "None" and targetFrame.resourceBar:GetHeight() >= 14 then
                    targetFrame.resourceText:Show()
                else
                    targetFrame.resourceText:Hide()
                end
            else
                -- Alt unit doesn't exist, hide the bar
                targetFrame.resourceBar:Hide()
                targetFrame.resourceText:Hide()
            end
        end
    else
        -- Normal resource bar - check if target has resource using percentage or accessible max
        -- Must check canaccessvalue BEFORE any comparison on potentially secret values
        local hasResource = (not canaccessvalue(resourcePercent)) or resourcePercent > 0 or (canaccessvalue(maxResource) and maxResource > 0)
        if hasResource then
            -- Use percentage (0-100 range)
            targetFrame.resourceBar:SetMinMaxValues(0, 1)
            targetFrame.resourceBar:SetValue(resourcePercent)

            local resourceText = FormatNumber(resource, maxResource, numberFormat)
            targetFrame.resourceText:SetText(resourceText)

            -- Get resource color - always use configured color regardless of resource type
            local resourceColor
            if getCurrentConfig().target and not getCurrentConfig().target.useGlobalResourceColor then
                -- Use custom resource color
                resourceColor = getCurrentConfig().target.resourceColor
            else
                -- Use global resource color (default)
                resourceColor = (getCurrentConfig().global and getCurrentConfig().global.resourceColor) or DEFAULT_COLORS.BLUE_MANA
            end

            targetFrame.resourceBar:SetStatusBarColor(resourceColor[1], resourceColor[2], resourceColor[3], 1)

            targetFrame.resourceBar:Show()
            -- Only show text if format isn't "None" and bar is tall enough
            if numberFormat ~= "None" and targetFrame.resourceBar:GetHeight() >= 14 then
                targetFrame.resourceText:Show()
            else
                targetFrame.resourceText:Hide()
            end
        else
            targetFrame.resourceBar:Hide()
            targetFrame.resourceText:Hide()
        end
    end
end

-- Update pet frame (12.0.0 Secret Values compatible)
UpdatePetFrame = function()
    -- Note: Visibility is now controlled by RegisterStateDriver in ApplyUnitFrameConfig
    -- This function only updates bar values, colors, and text

    -- Only update if pet exists
    if not UnitExists("pet") then
        return
    end

    -- Get percentage values for StatusBar (these work with secret values system)
    local healthPercent = UnitHealthPercent("pet") or 0
    local resourcePercent = UnitPowerPercent("pet") or 0

    -- Get absolute values for text display (may be secret during combat)
    local health = UnitHealth("pet")
    local maxHealth = UnitHealthMax("pet")
    local resource = UnitPower("pet")
    local maxResource = UnitPowerMax("pet")

    -- Update health bar using percentage (0-100 range)
    petFrame.healthBar:SetMinMaxValues(0, 1)
    petFrame.healthBar:SetValue(healthPercent)

    -- Format health text based on global setting
    local numberFormat = (getCurrentConfig().global and getCurrentConfig().global.numberFormat) or "Short"
    local healthText = FormatNumber(health, maxHealth, numberFormat)
    petFrame.healthText:SetText(healthText)
    
    -- Only show health text if format isn't "None" and bar is tall enough
    if numberFormat ~= "None" and petFrame.healthBar:GetHeight() >= 14 then
        petFrame.healthText:Show()
    else
        petFrame.healthText:Hide()
    end
    
    -- Apply health color with proper priority
    local healthColor
    if getCurrentConfig().pet and not getCurrentConfig().pet.useGlobalHealthColor then
        -- Use custom color
        healthColor = getCurrentConfig().pet.healthColor
    else
        -- Use global color (default)
        healthColor = getCurrentConfig().global.healthColor
    end
    petFrame.healthBar:SetStatusBarColor(healthColor[1], healthColor[2], healthColor[3], 1)
    
    -- Update resource (energy/focus) using percentage (0-100 range)
    -- Must check canaccessvalue BEFORE any comparison on potentially secret values
    local hasResource = (not canaccessvalue(resourcePercent)) or resourcePercent > 0 or (canaccessvalue(maxResource) and maxResource > 0)
    if hasResource then
        petFrame.resourceBar:SetMinMaxValues(0, 1)
        petFrame.resourceBar:SetValue(resourcePercent)

        local resourceText = FormatNumber(resource, maxResource, numberFormat)
        petFrame.resourceText:SetText(resourceText)

        -- Apply the configured resource color (typically yellow for energy) with proper priority
        local resourceColor
        if getCurrentConfig().pet and not getCurrentConfig().pet.useGlobalResourceColor then
            -- Use custom resource color
            resourceColor = getCurrentConfig().pet.resourceColor
        else
            -- Use global resource color (default)
            resourceColor = (getCurrentConfig().global and getCurrentConfig().global.resourceColor) or DEFAULT_COLORS.BLUE_MANA
        end
        petFrame.resourceBar:SetStatusBarColor(resourceColor[1], resourceColor[2], resourceColor[3], 1)

        petFrame.resourceBar:Show()
        -- Only show text if format isn't "None" and bar is tall enough
        if numberFormat ~= "None" and petFrame.resourceBar:GetHeight() >= 14 then
            petFrame.resourceText:Show()
        else
            petFrame.resourceText:Hide()
        end
    else
        petFrame.resourceBar:Hide()
        petFrame.resourceText:Hide()
    end
end

-- Expose update functions to addon namespace for options window
addon.UpdateTargetFrame = UpdateTargetFrame
addon.UpdatePetFrame = UpdatePetFrame

-- Event handler for unit frames
local unitEventFrame = CreateFrame("Frame")
unitEventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
unitEventFrame:RegisterEvent("UNIT_HEALTH")
unitEventFrame:RegisterEvent("UNIT_POWER_UPDATE")
unitEventFrame:RegisterEvent("UNIT_POWER_FREQUENT")  -- For combo points and other frequently updating resources
unitEventFrame:RegisterEvent("PLAYER_TARGET_CHANGED")
unitEventFrame:RegisterEvent("UNIT_MAXHEALTH")
unitEventFrame:RegisterEvent("UNIT_MAXPOWER")
unitEventFrame:RegisterEvent("UNIT_PET")
unitEventFrame:RegisterEvent("UNIT_TARGET")  -- For target of target updates
unitEventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")  -- Combat ended
unitEventFrame:RegisterEvent("COMBO_TARGET_CHANGED")  -- Combo points moved to a new target

unitEventFrame:SetScript("OnEvent", function(self, event, ...)
    if event == "PLAYER_ENTERING_WORLD" then
        -- Hide default frames
        RegisterStateDriver(PlayerFrame, "visibility", "hide")
        PlayerFrame:UnregisterAllEvents()
        RegisterStateDriver(TargetFrame, "visibility", "hide")
        TargetFrame:UnregisterAllEvents()
        RegisterStateDriver(PetFrame, "visibility", "hide")
        PetFrame:UnregisterAllEvents()

        -- Apply configuration to set colors and text properties
        if addon.ApplyUnitFrameConfig then
            addon.ApplyUnitFrameConfig(getCurrentConfig())
        end

        -- Initial update
        UpdatePlayerFrame()
        UpdateTargetFrame()
        UpdatePetFrame()
        
    elseif event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" then
        local unit = ...
        if unit == "player" then
            UpdatePlayerFrame()
        elseif unit == "target" then
            UpdateTargetFrame()
        elseif unit == "pet" then
            UpdatePetFrame()
        end
        
    elseif event == "UNIT_POWER_UPDATE" or event == "UNIT_MAXPOWER" then
        local unit = ...
        if unit == "player" then
            UpdatePlayerFrame()
            -- Also update target frame if showing player resource
            if getCurrentConfig().target and getCurrentConfig().target.showAltResource and getCurrentConfig().target.altResourceType == "Player Resource" then
                UpdateTargetFrame()
            end
        elseif unit == "target" then
            UpdateTargetFrame()
        elseif unit == "pet" then
            UpdatePetFrame()
        end

    elseif event == "UNIT_POWER_FREQUENT" then
        local unit = ...
        -- Update target frame if showing player's secondary resource (combo points, etc.)
        if unit == "player" and getCurrentConfig().target and getCurrentConfig().target.showAltResource and getCurrentConfig().target.altResourceType == "Player Resource" then
            UpdateTargetFrame()
        end

    elseif event == "PLAYER_TARGET_CHANGED" then
        UpdateTargetFrame()
        UpdatePlayerFrame()  -- Also update player frame for "hide without target" feature

    elseif event == "COMBO_TARGET_CHANGED" then
        -- Combo points transferred without a power event firing
        if getCurrentConfig().target and getCurrentConfig().target.showAltResource and getCurrentConfig().target.altResourceType == "Player Resource" then
            UpdateTargetFrame()
        end
        
    elseif event == "UNIT_PET" then
        UpdatePetFrame()
        -- Also update target frame if showing pet as alt resource
        if getCurrentConfig().target and getCurrentConfig().target.showAltResource and getCurrentConfig().target.altResourceType == "Pet" then
            UpdateTargetFrame()
        end

    elseif event == "UNIT_TARGET" then
        local unit = ...
        -- Update target frame when target's target changes (for alt resource)
        if unit == "target" and getCurrentConfig().target and getCurrentConfig().target.showAltResource and getCurrentConfig().target.altResourceType == "Target of Target" then
            UpdateTargetFrame()
        end

    elseif event == "PLAYER_REGEN_ENABLED" then
        -- Combat ended - apply any pending visibility changes
        -- Re-apply the current configuration to properly hide/show frames
        if addon.ApplyUnitFrameConfig then
            addon.ApplyUnitFrameConfig(getCurrentConfig())
        end
    end
end)