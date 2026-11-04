-- Gearhouse - Main addon file
local addonName, addon = ...
addon = addon or {}  -- Create addon namespace

-- Suppress ActionCam warning popup on login
-- As of 12.x the event is handled by Blizzard_Game's GameEvent router, not UIParent
if GameEvent and GameEvent.UnregisterInternalEvent then
    GameEvent.UnregisterInternalEvent("EXPERIMENTAL_CVAR_CONFIRMATION_NEEDED")
end

-- Custom Gearhouse Colors
local GH_COLORS = {
    GH_RED = {0.925, 0.341, 0.322},      -- #EC5752
    GH_BLOOD = {0.800, 0.000, 0.000},    -- #CC0000
    GH_BLUE = {0.200, 0.600, 0.800},     -- #3399CC
    GH_GREEN = {0.400, 0.800, 0.200},    -- #66CC33
    GH_YELLOW = {1.000, 0.800, 0.200},   -- #FFCC33
    GH_PURPLE = {0.600, 0.200, 0.600},   -- #993399
    GH_ICE = {0.400, 0.800, 1.000},      -- #66CCFF
    GH_EMERALD = {0.200, 0.800, 0.200},  -- #33CC33
    GH_JADE = {0.200, 0.600, 0.400},     -- #339966
    GH_OAK = {0.800, 0.600, 0.400},      -- #CC9966
    GH_WALNUT = {0.600, 0.400, 0.200},   -- #996633
    GH_GREY = {0.533, 0.533, 0.533},     -- #888888
    GH_GAPPLE = {0.200, 0.400, 0.200},   -- #336633
}
addon.GH_COLORS = GH_COLORS

-- Class colors - INTENTIONALLY UNUSED
-- This table is preserved for potential future features but is not currently used
-- The addon uses Blizzard's RAID_CLASS_COLORS directly, with black as fallback
local CLASS_COLORS = {
    WARRIOR = {0.78, 0.61, 0.43},
    PALADIN = {0.96, 0.55, 0.73},
    HUNTER = {0.67, 0.83, 0.45},
    ROGUE = {1.00, 0.96, 0.41},
    PRIEST = {1.00, 1.00, 1.00},
    DEATHKNIGHT = {0.77, 0.12, 0.23},
    SHAMAN = {0.00, 0.44, 0.87},
    MAGE = {0.25, 0.78, 0.92},
    WARLOCK = {0.53, 0.53, 0.93},
    MONK = {0.00, 1.00, 0.59},
    DRUID = {1.00, 0.49, 0.04},
    DEMONHUNTER = {0.64, 0.19, 0.79},
    EVOKER = {0.20, 0.58, 0.50}
}
-- addon.CLASS_COLORS = CLASS_COLORS  -- Intentionally not exposed to addon namespace

-- Available bar textures
local BAR_TEXTURES = {
    ["Blizzard"] = "Interface\\TargetingFrame\\UI-StatusBar",
    ["Solid"] = "Interface\\BUTTONS\\WHITE8X8",
    ["Smooth"] = "Interface\\RaidFrame\\Raid-Bar-Hp-Fill",
    ["Gloss"] = "Interface\\Tooltips\\UI-Tooltip-Background",
    ["Flat"] = "Interface\\ChatFrame\\ChatFrameBackground",
}
addon.BAR_TEXTURES = BAR_TEXTURES

-- Available fonts (WoW system fonts)
local TEXT_FONTS = {
    ["Friz Quadrata TT"] = "Fonts\\FRIZQT__.TTF",
    ["Arial Narrow"] = "Fonts\\ARIALN.TTF",
    ["Skurri"] = "Fonts\\SKURRI.TTF",
    ["Morpheus"] = "Fonts\\MORPHEUS.TTF",
}
addon.TEXT_FONTS = TEXT_FONTS

-- Camera offset easing system
local cameraEasing = {
    active = false,
    startValue = 0,
    endValue = 0,
    duration = 0,
    elapsed = 0,
}

-- Ease-in-out quadratic function for smooth transitions
local function EaseInOutQuad(t)
    if t < 0.5 then
        return 2 * t * t
    else
        return 1 - ((-2 * t + 2) ^ 2) / 2
    end
end

-- Create the easing frame
local cameraEaseFrame = CreateFrame("Frame")
cameraEaseFrame:Hide()

cameraEaseFrame:SetScript("OnUpdate", function(self, elapsed)
    if not cameraEasing.active then
        self:Hide()
        return
    end

    cameraEasing.elapsed = cameraEasing.elapsed + elapsed

    if cameraEasing.elapsed >= cameraEasing.duration then
        -- Easing complete
        SetCVar("test_cameraOverShoulder", cameraEasing.endValue)
        cameraEasing.active = false
        self:Hide()
    else
        -- Calculate interpolated value using easing function
        local progress = cameraEasing.elapsed / cameraEasing.duration
        local easedProgress = EaseInOutQuad(progress)
        local currentValue = cameraEasing.startValue + (cameraEasing.endValue - cameraEasing.startValue) * easedProgress
        SetCVar("test_cameraOverShoulder", currentValue)
    end
end)

-- Function to start easing the camera offset
local function EaseCameraOffset(targetValue, duration)
    if duration <= 0 then
        -- Instant change
        SetCVar("test_cameraOverShoulder", targetValue)
        cameraEasing.active = false
        cameraEaseFrame:Hide()
        return
    end

    -- Get current value
    local currentValue = tonumber(GetCVar("test_cameraOverShoulder")) or 0

    -- Don't ease if already at target
    if math.abs(currentValue - targetValue) < 0.001 then
        return
    end

    -- Setup easing
    cameraEasing.active = true
    cameraEasing.startValue = currentValue
    cameraEasing.endValue = targetValue
    cameraEasing.duration = duration
    cameraEasing.elapsed = 0

    cameraEaseFrame:Show()
end

-- Expose for use in controls.lua
addon.EaseCameraOffset = EaseCameraOffset

-- Helper: returns true if player is mounted or in a vehicle
local function IsPlayerMountedOrInVehicle()
    return IsMounted() or UnitInVehicle("player")
end

-- Helper: returns the camera offset value that should currently be active
-- (0 if disabled, mounted/vehicle, or combat-only and out of combat)
local function GetDesiredCameraOffset(config)
    if not config or not config.camera or not config.camera.overShoulderEnabled then
        return 0
    end
    if IsPlayerMountedOrInVehicle() then
        return 0
    end
    if config.camera.overShoulderCombatOnly and not UnitAffectingCombat("player") then
        return 0
    end
    return config.camera.overShoulderValue or 1.0
end

-- Function to get appropriate resource color based on power type
local function GetResourceColorForPowerType(powerType)
    if powerType == 0 then  -- Mana
        return GH_COLORS.GH_BLUE
    elseif powerType == 1 then  -- Rage
        return GH_COLORS.GH_BLOOD
    elseif powerType == 2 or powerType == 3 then  -- Focus or Energy
        return GH_COLORS.GH_YELLOW
    elseif powerType == 6 then  -- Runic Power
        return GH_COLORS.GH_ICE
    else
        -- Default to blue for any other resource types
        return GH_COLORS.GH_BLUE
    end
end

-- Function to determine player's secondary resource type based on class/spec
-- Returns powerType index or nil if no secondary resource exists
local function GetPlayerSecondaryPowerType()
    local _, class = UnitClass("player")
    local spec = C_SpecializationInfo.GetSpecialization()  -- nil before level 10

    if not class then
        return nil
    end

    -- Class-wide secondary resources (available regardless of spec)

    -- Rogues: Combo Points (all specs, available before level 10)
    if class == "ROGUE" then
        return 4  -- COMBO_POINTS
    end

    -- Druids: Combo Points (only in Cat Form)
    -- Bear Form uses Rage as primary with no secondary resource
    if class == "DRUID" then
        local formID = GetShapeshiftFormID()
        -- Cat Form spell ID is 1
        if formID == 1 then
            return 4  -- COMBO_POINTS
        end
        -- No secondary resource in other forms (Bear=5, Moonkin=31-35, Caster, Travel, etc.)
        return nil
    end

    -- Monks: Chi (all specs, available before level 10)
    if class == "MONK" then
        return 12  -- CHI
    end

    -- Warlocks: Soul Shards (all specs, available before level 10)
    if class == "WARLOCK" then
        return 7  -- SOUL_SHARDS
    end

    -- Death Knights: Runes (all specs, available immediately)
    if class == "DEATHKNIGHT" then
        return 5  -- RUNES
    end

    -- Demon Hunters: Fury (both specs, available immediately)
    if class == "DEMONHUNTER" then
        return 17  -- FURY
    end

    -- Evokers: Essence (both specs, available immediately)
    if class == "EVOKER" then
        return 19  -- ESSENCE
    end

    -- Spec-dependent secondary resources (require spec to be chosen)
    if spec then
        -- Paladins: Holy Power (Ret=3, Prot=2 only)
        if class == "PALADIN" then
            if spec == 2 or spec == 3 then
                return 9  -- HOLY_POWER
            end
        end

        -- Mages: Arcane Charges (Arcane=1 only)
        if class == "MAGE" then
            if spec == 1 then
                return 16  -- ARCANE_CHARGES
            end
        end

        -- Priests: Insanity (Shadow=3 only)
        if class == "PRIEST" then
            if spec == 3 then
                return 13  -- INSANITY
            end
        end
    end

    -- No secondary resource
    return nil
end

-- Cache player's secondary power type (updated on load and spec changes)
addon.playerSecondaryPowerType = nil
addon.playerSecondaryPowerMax = 0

-- Function to update cached secondary power type
local function UpdatePlayerSecondaryPower()
    addon.playerSecondaryPowerType = GetPlayerSecondaryPowerType()
    if addon.playerSecondaryPowerType then
        addon.playerSecondaryPowerMax = UnitPowerMax("player", addon.playerSecondaryPowerType)
    else
        addon.playerSecondaryPowerMax = 0
    end
end

-- Account-wide configuration defaults (sounds, profiles, etc)
local defaultGlobalConfig = {
    sounds = {
        mutedIDs = {}
    },
    frames = {
        moveableFrames = {}  -- List of frame names to make moveable
    },
    profiles = {},
    profileVersion = 1
}

-- Character-specific configuration defaults (saveBase)
local saveBase = {
    global = {
        width = 150,
        height = 36,
        healthBarPercent = 0.75,    -- Health bar takes 75% of frame height
        healthColor = GH_COLORS.GH_RED,    -- Custom red for health
        resourceColor = GH_COLORS.GH_BLUE,  -- Will be set based on class (default to blue)
        barTexture = "Solid",        -- Default texture
        numberFormat = "Short",      -- Default number format
        textFont = "Friz Quadrata TT", -- Default font
        textColor = {1, 1, 1},       -- White text by default
    },
    player = {
        enabled = true,              -- Enable/disable frame
        useGlobalWidth = true,
        useGlobalHeight = true,
        useGlobalHealthColor = true,
        useGlobalResourceColor = true,
        useClassColor = false,       -- Use class color for health
        hideWithoutTarget = false,   -- Hide player frame when no target selected (out of combat)
        width = 200,
        height = 60,
        healthColor = GH_COLORS.GH_GREEN,    -- Custom green
        resourceColor = GH_COLORS.GH_BLUE,   -- Custom blue
        positionX = -150,               -- Position from bottom-center
        positionY = 100,
    },
    target = {
        enabled = true,              -- Enable/disable frame
        useGlobalWidth = true,
        useGlobalHeight = true,
        useGlobalHealthColor = true,
        useGlobalResourceColor = true,
        useThreatColor = false,
        showAltResource = false,     -- Show alternative resource
        altResourceType = "Target of Target",  -- "Target of Target" or "Pet"
        width = 200,
        height = 60,
        healthColor = GH_COLORS.GH_RED,     -- Custom red
        resourceColor = GH_COLORS.GH_BLUE,   -- Custom blue
        positionX = 150,             -- Position from bottom-center
        positionY = 100,             -- Same Y as player
    },
    pet = {
        enabled = true,              -- Enabled by default
        useGlobalWidth = true,
        useGlobalHeight = true,
        useGlobalHealthColor = true,
        useGlobalResourceColor = true,
        width = 200,
        height = 60,
        healthColor = GH_COLORS.GH_GREEN,     -- Custom green
        resourceColor = GH_COLORS.GH_YELLOW,   -- Yellow for pet energy/focus
        positionX = -300,            -- Position from bottom-center
        positionY = 100,             -- Same Y as player and target
    },
    camera = {
        overShoulderEnabled = false, -- Whether to enable horizontal camera offset
        overShoulderValue = 1.0,     -- Horizontal offset value (-2 to +2)
        overShoulderCombatOnly = false, -- Only apply offset during combat
        overShoulderTransition = 0.5, -- Transition duration in seconds (0 = instant)
    },
    misc = {
        hideStatusBar = false,       -- Whether to hide the status tracking bar
        hidePetBar = false,          -- Whether to hide the pet action bar
        hideQuickJoin = false,       -- Whether to hide the quick join toast button
        enableChatFade = false,      -- Whether to enable custom chat fade delay (5 seconds when enabled)
        hideBagSlotCount = false,    -- Whether to hide the bag slot count on the backpack button
    }
}

-- Helper function to deep copy configuration
-- Recursively copies tables to any depth, handling all key types
local function deepCopy(source)
    -- If it's not a table, return the value directly
    if type(source) ~= "table" then
        return source
    end

    -- Create a new table and recursively copy all key-value pairs
    local copy = {}
    for k, v in pairs(source) do
        copy[k] = deepCopy(v)  -- Recursive call handles tables at any depth
    end
    return copy
end

-- Current configuration (will be loaded from saved variables)
local saveHard = deepCopy(saveBase)  -- Persisted configuration
local globalConfig = deepCopy(defaultGlobalConfig)

-- Expose configs to addon namespace for other modules
addon.saveHard = saveHard
addon.saveBase = saveBase
addon.globalConfig = globalConfig
addon.deepCopy = deepCopy

-- Function to handle protected frame visibility
-- Usage: ProtectedFrameDisplay(PetActionBar, "hide") or ProtectedFrameDisplay(PetActionBar, "show")
local function ProtectedFrameDisplay(frame, state)
    if not frame then return end

    state = string.lower(state or "")

    if state == "hide" then
        -- Always hide regardless of conditions
        RegisterStateDriver(frame, "visibility", "hide")
    elseif state == "show" then
        -- For PetActionBar, show only when player has a pet
        if frame == PetActionBar then
            RegisterStateDriver(frame, "visibility", "[pet] show; hide")
        else
            -- For other frames, just show
            RegisterStateDriver(frame, "visibility", "show")
        end
    else
        -- Default/reset to normal behavior
        if frame == PetActionBar then
            RegisterStateDriver(frame, "visibility", "[pet] show; hide")
        else
            UnregisterStateDriver(frame, "visibility")
        end
    end
end

-- Expose function to addon namespace
addon.ProtectedFrameDisplay = ProtectedFrameDisplay

-- Setup moveable frame functionality (drag via title bar only, can move off screen)
-- Tracks which frames have been hooked to avoid duplicate hooks
local moveableFramesHooked = {}

function addon.SetupMoveableFrame(frameName)
    if not frameName or frameName == "" then return end

    -- Skip if already hooked
    if moveableFramesHooked[frameName] then return end

    local frame = _G[frameName]

    if not frame then
        -- Frame not loaded yet - hook into addon load events
        local hookFrame = CreateFrame("Frame")
        hookFrame:RegisterEvent("ADDON_LOADED")
        hookFrame:SetScript("OnEvent", function(self, event, loadedAddon)
            local f = _G[frameName]
            if f then
                addon.SetupMoveableFrame(frameName)
                self:UnregisterAllEvents()
            end
        end)
        return
    end

    -- Mark as hooked
    moveableFramesHooked[frameName] = true

    -- Find a title bar element if available
    local titleBar = frame.TitleContainer or (frame.Inset and frame.Inset.TitleBg)

    frame:SetMovable(true)
    frame:SetClampedToScreen(false)

    -- If we found a title bar element, use it for dragging
    if titleBar then
        titleBar:EnableMouse(true)
        titleBar:RegisterForDrag("LeftButton")
        titleBar:HookScript("OnDragStart", function()
            frame:StartMoving()
        end)
        titleBar:HookScript("OnDragStop", function()
            frame:StopMovingOrSizing()
        end)
    else
        -- Fallback: make the whole frame draggable
        frame:EnableMouse(true)
        frame:RegisterForDrag("LeftButton")
        frame:HookScript("OnDragStart", function(self)
            self:StartMoving()
        end)
        frame:HookScript("OnDragStop", function(self)
            self:StopMovingOrSizing()
        end)
    end
end

-- Apply moveable frames from global config
function addon.ApplyMoveableFrames()
    if globalConfig and globalConfig.frames and globalConfig.frames.moveableFrames then
        for _, frameName in ipairs(globalConfig.frames.moveableFrames) do
            addon.SetupMoveableFrame(frameName)
        end
    end
end

-- Unified function to apply any configuration
function addon.ApplyConfig(configToApply)
    configToApply = configToApply or saveHard

    -- Apply misc UI settings with complete show/hide logic
    if configToApply.misc then
        if configToApply.misc.hideStatusBar then
            ProtectedFrameDisplay(StatusTrackingBarManager, "hide")
        else
            ProtectedFrameDisplay(StatusTrackingBarManager, "show")
        end
        if configToApply.misc.hidePetBar then
            ProtectedFrameDisplay(PetActionBar, "hide")
        else
            ProtectedFrameDisplay(PetActionBar, "show")
        end
        if configToApply.misc.hideQuickJoin then
            ProtectedFrameDisplay(QuickJoinToastButton, "hide")
        else
            ProtectedFrameDisplay(QuickJoinToastButton, "show")
        end
        -- Apply chat fade delay
        if configToApply.misc.enableChatFade then
            DEFAULT_CHAT_FRAME:SetTimeVisible(5)  -- 5 seconds when enabled
        else
            -- Reset to WoW default (120 seconds) if disabled
            DEFAULT_CHAT_FRAME:SetTimeVisible(120)
        end
        -- Hide bag slot count
        if configToApply.misc.hideBagSlotCount then
            if MainMenuBarBackpackButton then
                MainMenuBarBackpackButton:SetCountShown(false)
            end
        else
            if MainMenuBarBackpackButton then
                MainMenuBarBackpackButton:SetCountShown(true)
            end
        end
    end

    -- Apply camera settings
    SetCVar("test_cameraOverShoulder", GetDesiredCameraOffset(configToApply))

    -- Apply moveable frames from global config
    addon.ApplyMoveableFrames()

    -- Apply unit frame settings (will be handled by unitframes module)
    if addon.ApplyUnitFrameConfig then
        addon.ApplyUnitFrameConfig(configToApply)
    end
end

-- Event handler for addon initialization
local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
eventFrame:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED")
eventFrame:RegisterEvent("UPDATE_SHAPESHIFT_FORM")  -- For Druid form changes
eventFrame:RegisterEvent("PLAYER_REGEN_DISABLED")  -- Entering combat
eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")   -- Leaving combat
eventFrame:RegisterEvent("PLAYER_MOUNT_DISPLAY_CHANGED")  -- Mount state changes
eventFrame:RegisterEvent("UNIT_ENTERED_VEHICLE")   -- Entering a vehicle
eventFrame:RegisterEvent("UNIT_EXITED_VEHICLE")    -- Exiting a vehicle

eventFrame:SetScript("OnEvent", function(self, event, ...)
    if event == "ADDON_LOADED" then
        local loadedAddon = ...
        if loadedAddon == addonName then
            -- Load account-wide saved variables first
            if GearhouseGlobalDB then
                -- Deep merge the saved data into globalConfig (preserving defaults for missing keys)
                local function deepMerge(destination, source)
                    for key, value in pairs(source) do
                        if type(value) == "table" then
                            if type(destination[key]) ~= "table" then
                                destination[key] = {}
                            end
                            deepMerge(destination[key], value)
                        else
                            destination[key] = value
                        end
                    end
                end

                deepMerge(globalConfig, GearhouseGlobalDB)
            else
                -- First time running - save defaults
                GearhouseGlobalDB = deepCopy(globalConfig)
            end

            -- Initialize player secondary power type
            UpdatePlayerSecondaryPower()

            -- Initialize profile system (must be before loading character settings)
            if addon.InitializeProfiles then
                addon.InitializeProfiles()
            end

            -- Load character-specific saved variables
            local isNewCharacter = not GearhouseDB
            if GearhouseDB then
                -- Check if we're using a profile
                local profileName = GearhouseDB.currentProfile
                if profileName and profileName ~= "Default" and addon.DoesProfileExist and addon.DoesProfileExist(profileName) then
                    -- Load the profile
                    if addon.LoadProfile then
                        addon.LoadProfile(profileName, true)  -- true = isInitialLoad
                    end
                else
                    -- Using Default profile or profile doesn't exist
                    if not profileName or (profileName ~= "Default" and addon.DoesProfileExist and not addon.DoesProfileExist(profileName)) then
                        -- Profile doesn't exist or no profile set - use Default
                        GearhouseDB.currentProfile = "Default"
                    end

                    -- For Default profile, ensure saveHard has the base defaults
                    if GearhouseDB.currentProfile == "Default" then
                        -- Clear saveHard in place
                        for k in pairs(saveHard) do
                            saveHard[k] = nil
                        end
                        -- Copy base defaults into saveHard
                        local baseDefaults = deepCopy(saveBase)
                        for k, v in pairs(baseDefaults) do
                            saveHard[k] = v
                        end
                        local powerType = UnitPowerType("player")
                        saveHard.global.resourceColor = GetResourceColorForPowerType(powerType)
                        -- addon.saveHard already points to the same table, no need to reassign
                    end
                end
            else
                -- First time loading - create character-specific profile
                local powerType = UnitPowerType("player")
                saveHard.global.resourceColor = GetResourceColorForPowerType(powerType)
                GearhouseDB = {}

                -- Generate character-specific profile name
                local name = UnitName("player")
                local realm = GetRealmName()
                realm = realm:gsub(" ", "")
                local charProfileName = name .. "-" .. realm

                -- Create and load the character profile
                if addon.CreateProfile then
                    local success = addon.CreateProfile(charProfileName, saveHard)
                    if success then
                        GearhouseDB.currentProfile = charProfileName
                        -- Load the newly created profile
                        if addon.LoadProfile then
                            addon.LoadProfile(charProfileName, true)  -- true = isInitialLoad
                        end
                    else
                        -- Fallback to Default if profile creation fails
                        GearhouseDB.currentProfile = "Default"
                    end
                else
                    GearhouseDB.currentProfile = "Default"
                end
            end

            -- Apply saved sound mutes from GLOBAL config (account-wide)
            if globalConfig.sounds and globalConfig.sounds.mutedIDs then
                for _, soundID in ipairs(globalConfig.sounds.mutedIDs) do
                    MuteSoundFile(soundID)
                end
            end

            -- Apply all settings using unified function
            addon.ApplyConfig(saveHard)
        end
    elseif event == "PLAYER_ENTERING_WORLD" then
        -- Re-apply bag slot count setting after UI is fully loaded
        -- This ensures MainMenuBarBackpackButton exists
        if saveHard.misc and saveHard.misc.hideBagSlotCount then
            if MainMenuBarBackpackButton then
                MainMenuBarBackpackButton:SetCountShown(false)
            end
        end
    elseif event == "PLAYER_SPECIALIZATION_CHANGED" then
        -- Update player secondary power type when spec changes
        UpdatePlayerSecondaryPower()
        -- Update target frame if it's showing player resource
        if addon.UpdateTargetFrame and saveHard.target and saveHard.target.showAltResource and saveHard.target.altResourceType == "Player Resource" then
            addon.UpdateTargetFrame()
        end
    elseif event == "UPDATE_SHAPESHIFT_FORM" then
        -- Update player secondary power type when Druid changes forms (Cat/Bear/etc.)
        UpdatePlayerSecondaryPower()
        -- Update target frame if it's showing player resource
        if addon.UpdateTargetFrame and saveHard.target and saveHard.target.showAltResource and saveHard.target.altResourceType == "Player Resource" then
            addon.UpdateTargetFrame()
        end
    elseif event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED"
        or event == "PLAYER_MOUNT_DISPLAY_CHANGED"
        or event == "UNIT_ENTERED_VEHICLE" or event == "UNIT_EXITED_VEHICLE" then
        -- For vehicle events, only react to player
        if (event == "UNIT_ENTERED_VEHICLE" or event == "UNIT_EXITED_VEHICLE") then
            local unit = ...
            if unit ~= "player" then return end
        end
        -- Re-evaluate camera offset on combat/mount/vehicle state changes
        if saveHard.camera and saveHard.camera.overShoulderEnabled then
            local targetValue = GetDesiredCameraOffset(saveHard)
            local duration = saveHard.camera.overShoulderTransition or 0.5
            EaseCameraOffset(targetValue, duration)
        end
    end
end)

-- Slash commands
SLASH_GEARHOUSE1 = "/gearhouse"
SLASH_GH1 = "/gh"
SlashCmdList["GEARHOUSE"] = function(msg)
    if msg == "reset" then
        -- Reset to base defaults - update saveHard in place
        for k in pairs(saveHard) do
            saveHard[k] = nil
        end
        local baseDefaults = deepCopy(saveBase)
        for k, v in pairs(baseDefaults) do
            saveHard[k] = v
        end

        -- Set resource color based on player's resource type
        local powerType = UnitPowerType("player")
        saveHard.global.resourceColor = GetResourceColorForPowerType(powerType)

        -- Reset to Default profile
        if not GearhouseDB then
            GearhouseDB = {}
        end
        GearhouseDB.currentProfile = "Default"

        -- Apply the configuration to update the frames
        addon.ApplyConfig(saveHard)
        
        print("Gearhouse: Positions and colors reset")
        
    elseif msg == "control" or msg == "options" then
        if addon.CreateControlWindow then
            local controlPanel = addon.CreateControlWindow()
            if controlPanel then
                if controlPanel:IsShown() then
                    controlPanel:Hide()
                else
                    controlPanel:Show()
                end
            else
                print("Gearhouse: Control panel is loading, please try again.")
            end
        end

    elseif msg == "restricted" or msg:match("^restricted%s+") then
        -- Testing command for secret value restrictions
        local cvarName = "secretCombatRestrictionsForced"
        local currentValue = GetCVar(cvarName)
        local newValue
        local arg = msg:match("^restricted%s+(.+)$")

        if arg then
            arg = string.lower(arg)
            if arg == "on" or arg == "1" or arg == "true" then
                newValue = "1"
            elseif arg == "off" or arg == "0" or arg == "false" then
                newValue = "0"
            else
                print("Gearhouse: Usage: /gearhouse restricted [on|off]")
                return
            end
        else
            -- Toggle
            newValue = (currentValue == "1") and "0" or "1"
        end

        SetCVar(cvarName, newValue)

        if newValue == "1" then
            print("Gearhouse: Combat restrictions ENABLED (APIs will return secret values)")
        else
            print("Gearhouse: Combat restrictions DISABLED (normal API behavior)")
        end

    else
        print("Gearhouse commands:")
        print("/gearhouse reset - Reset frame positions and global colors")
        print("/gearhouse control - Open control panel")
        print("/gearhouse restricted [on|off] - Toggle secret value testing mode")
    end
end

print("Gearhouse loaded - Use /gearhouse or /gh for commands")