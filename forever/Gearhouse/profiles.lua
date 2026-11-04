-- Gearhouse Profile Management System
local addonName, addon = ...

-- Profile system configuration
local PROFILE_VERSION = 1  -- Version for future migration if needed
local DEFAULT_PROFILE_NAME = "Default"

-- Storage for profiles (will be loaded from saved variables)
local profiles = {}
local currentProfileName = DEFAULT_PROFILE_NAME

-- Get references from addon namespace
local saveBase = addon.saveBase
local saveHard = addon.saveHard
local deepCopy = addon.deepCopy

-- Forward declare functions
local LoadProfile, SaveProfile, DeleteProfile, GetProfileList, SetCurrentProfile
local InitializeProfiles, GetCurrentProfileName, CreateProfile, CopyProfile
local DoesProfileExist, GetProfileData, MigrateProfileData, SaveProfilesToGlobalDB
local deepMerge

-- Deep merge function that handles nested tables
-- Merges source into destination, overwriting existing values
deepMerge = function(destination, source)
    if not source then return destination end
    if not destination then destination = {} end

    for key, value in pairs(source) do
        if type(value) == "table" then
            -- Check if this is an array-like table (e.g., color values)
            -- Arrays have numeric keys starting at 1
            local isArray = false
            if #value > 0 then
                isArray = true
                for k, _ in pairs(value) do
                    if type(k) ~= "number" then
                        isArray = false
                        break
                    end
                end
            end

            if isArray then
                -- For arrays, replace the entire array
                destination[key] = {}
                for i, v in ipairs(value) do
                    destination[key][i] = v
                end
            else
                -- For regular tables, recurse
                if type(destination[key]) ~= "table" then
                    destination[key] = {}
                end
                deepMerge(destination[key], value)
            end
        else
            -- For primitive values, overwrite
            destination[key] = value
        end
    end

    return destination
end

-- Recursively removes keys from data that don't exist in template
-- This cleans up obsolete settings when the addon structure changes
local function deepPrune(data, template)
    if type(data) ~= "table" or type(template) ~= "table" then
        return data
    end

    for key, value in pairs(data) do
        if template[key] == nil then
            -- Key doesn't exist in template, remove it
            data[key] = nil
        elseif type(value) == "table" and type(template[key]) == "table" then
            -- Both are tables, recurse (but skip arrays like color values)
            local isArray = #template[key] > 0
            if not isArray then
                deepPrune(value, template[key])
            end
        end
    end

    return data
end

-- Helper function to generate default profile name for character
local function GetDefaultCharacterProfileName()
    local name = UnitName("player")
    local realm = GetRealmName()
    -- Remove spaces from realm name for cleaner display
    realm = realm:gsub(" ", "")
    return name .. "-" .. realm
end

-- Initialize the profile system
InitializeProfiles = function()
    -- Load profiles from saved variables or create new
    -- IMPORTANT: Use globalConfig which has the loaded data, not GearhouseGlobalDB
    local globalConfig = addon.globalConfig

    if globalConfig and globalConfig.profiles then
        profiles = globalConfig.profiles

        -- Migrate if needed
        MigrateProfileData()
    else
        profiles = {}
    end

    -- Ensure Default profile exists (it's virtual, points to saveHard)
    -- We don't actually store Default in the profiles table

    -- Load current profile preference for this character
    if GearhouseDB and GearhouseDB.currentProfile then
        currentProfileName = GearhouseDB.currentProfile

        -- Validate that the profile still exists
        if currentProfileName ~= DEFAULT_PROFILE_NAME and not profiles[currentProfileName] then
            print("Gearhouse: Profile '" .. currentProfileName .. "' not found, switching to Default")
            currentProfileName = DEFAULT_PROFILE_NAME
        end
    else
        currentProfileName = DEFAULT_PROFILE_NAME
    end
end

-- Get list of all available profiles
GetProfileList = function()
    local list = {DEFAULT_PROFILE_NAME}  -- Always include Default first

    -- Add all saved profiles
    for name, _ in pairs(profiles) do
        table.insert(list, name)
    end

    -- Sort alphabetically (but keep Default first)
    table.sort(list, function(a, b)
        if a == DEFAULT_PROFILE_NAME then return true end
        if b == DEFAULT_PROFILE_NAME then return false end
        return a < b
    end)

    return list
end

-- Get current profile name
GetCurrentProfileName = function()
    return currentProfileName
end

-- Check if a profile exists
DoesProfileExist = function(profileName)
    if profileName == DEFAULT_PROFILE_NAME then
        return true
    end
    return profiles[profileName] ~= nil
end

-- Get profile data (returns a copy)
GetProfileData = function(profileName)
    if profileName == DEFAULT_PROFILE_NAME then
        -- Default profile always returns saveBase (the unchangeable defaults)
        return deepCopy(saveBase)
    elseif profiles[profileName] then
        return deepCopy(profiles[profileName])
    end
    return nil
end

-- Create a new profile
CreateProfile = function(profileName, sourceData)
    if not profileName or profileName == "" then
        return false, "Profile name cannot be empty"
    end

    if profileName == DEFAULT_PROFILE_NAME then
        return false, "Cannot create a profile named 'Default'"
    end

    if profiles[profileName] then
        return false, "Profile '" .. profileName .. "' already exists"
    end

    -- Use provided source data or saveBase
    local dataToSave = sourceData and deepCopy(sourceData) or deepCopy(saveBase)

    -- Store the profile
    profiles[profileName] = dataToSave

    -- Save to disk immediately
    SaveProfilesToGlobalDB()

    return true
end

-- Copy settings from one profile to another (or current)
CopyProfile = function(sourceProfileName, targetProfileName)
    targetProfileName = targetProfileName or currentProfileName

    if not DoesProfileExist(sourceProfileName) then
        return false, "Source profile does not exist"
    end

    if sourceProfileName == targetProfileName then
        return false, "Cannot copy profile to itself"
    end

    local sourceData = GetProfileData(sourceProfileName)
    if not sourceData then
        return false, "Could not load source profile data"
    end

    if targetProfileName == currentProfileName then
        -- Copying to current profile - properly merge with base
        local newSaveHard = deepCopy(saveBase)
        deepMerge(newSaveHard, sourceData)
        deepPrune(newSaveHard, saveBase)  -- Clean up obsolete keys

        -- Replace saveHard completely
        for k in pairs(saveHard) do
            saveHard[k] = nil
        end
        for k, v in pairs(newSaveHard) do
            saveHard[k] = v
        end
        -- Update the addon namespace reference
        addon.saveHard = saveHard

        -- Apply the configuration
        if addon.ApplyConfig then
            addon.ApplyConfig(saveHard)
        end

        print("Gearhouse: Copied settings from '" .. sourceProfileName .. "'")
        return true
    else
        -- Copying to another profile
        if targetProfileName == DEFAULT_PROFILE_NAME then
            return false, "Cannot overwrite Default profile"
        end

        if not profiles[targetProfileName] then
            return false, "Target profile does not exist"
        end

        profiles[targetProfileName] = deepCopy(sourceData)
        SaveProfilesToGlobalDB()

        return true
    end
end

-- Load a profile (switch to it)
LoadProfile = function(profileName, isInitialLoad)
    if not DoesProfileExist(profileName) then
        return false, "Profile does not exist"
    end

    -- Save current settings to current profile first (unless switching to/from Default)
    -- BUT NOT if this is the initial load at startup!
    if not isInitialLoad and currentProfileName ~= DEFAULT_PROFILE_NAME then
        SaveProfile(currentProfileName)
    end

    -- Load the new profile data
    local profileData = GetProfileData(profileName)

    -- IMPORTANT: Start with a fresh copy of saveBase as foundation
    -- This ensures all defaults are present and properly structured
    local newSaveHard = deepCopy(saveBase)

    -- Then merge the profile data on top
    -- This overwrites defaults with saved values while maintaining structure
    -- BUT skip merge for Default profile - it should use pure saveBase
    if profileData and profileName ~= DEFAULT_PROFILE_NAME then
        deepMerge(newSaveHard, profileData)
        deepPrune(newSaveHard, saveBase)  -- Clean up obsolete keys
    end

    -- Now completely replace saveHard with the merged result
    -- Clear the existing table
    for k in pairs(saveHard) do
        saveHard[k] = nil
    end
    -- Copy in the new values
    for k, v in pairs(newSaveHard) do
        saveHard[k] = v
    end
    -- Update the addon namespace reference to ensure it's current
    addon.saveHard = saveHard

    -- Update current profile
    currentProfileName = profileName

    -- Save profile preference for this character
    if not GearhouseDB then
        GearhouseDB = {}
    end
    GearhouseDB.currentProfile = currentProfileName

    -- Apply the configuration
    if addon.ApplyConfig then
        addon.ApplyConfig(saveHard)
    end

    return true
end

-- Save current settings to a profile
SaveProfile = function(profileName)
    profileName = profileName or currentProfileName

    if profileName == DEFAULT_PROFILE_NAME then
        -- Default profile cannot be modified - it always represents saveBase
        -- Don't save anything
        return true
    end

    -- Store current saveHard to the profile (pruned of obsolete keys)
    local cleanData = deepCopy(saveHard)
    deepPrune(cleanData, saveBase)
    profiles[profileName] = cleanData

    -- Save to disk
    SaveProfilesToGlobalDB()

    return true
end

-- Delete a profile
DeleteProfile = function(profileName)
    if profileName == DEFAULT_PROFILE_NAME then
        return false, "Cannot delete Default profile"
    end

    if profileName == currentProfileName then
        return false, "Cannot delete the currently active profile"
    end

    if not profiles[profileName] then
        return false, "Profile does not exist"
    end

    profiles[profileName] = nil

    -- Save to disk
    SaveProfilesToGlobalDB()

    print("Gearhouse: Deleted profile '" .. profileName .. "'")
    return true
end

-- Save profiles to global saved variables
SaveProfilesToGlobalDB = function()
    if not GearhouseGlobalDB then
        GearhouseGlobalDB = {}
    end

    GearhouseGlobalDB.profiles = profiles
    GearhouseGlobalDB.profileVersion = PROFILE_VERSION

    -- Also update globalConfig to keep it in sync
    local globalConfig = addon.globalConfig
    if globalConfig then
        globalConfig.profiles = profiles
        globalConfig.profileVersion = PROFILE_VERSION
    end
end

-- Set current profile (for UI to update when switching)
SetCurrentProfile = function(profileName)
    if DoesProfileExist(profileName) then
        return LoadProfile(profileName)
    end
    return false, "Profile does not exist"
end

-- Migrate profile data if needed (for future versions)
MigrateProfileData = function()
    local version = GearhouseGlobalDB.profileVersion or 0

    if version < PROFILE_VERSION then
        -- Perform any needed migrations here

        -- Update version
        GearhouseGlobalDB.profileVersion = PROFILE_VERSION
    end
end

-- Helper function to show the new profile dialog
local function ShowNewProfileDialog(customText, customData, onSuccessCallback)
    StaticPopupDialogs["GEARHOUSE_NEW_PROFILE"] = {
        text = customText or "Enter a name for the new profile:",
        button1 = customData and "Create & Save" or "Create",
        button2 = "Cancel",
        hasEditBox = true,
        editBoxWidth = 200,
        OnAccept = function(self, data)
            local editBox = self.editBox or self.editBox1 or _G[self:GetName().."EditBox"]
            if editBox then
                local profileName = editBox:GetText()
                if profileName and profileName ~= "" then
                    -- Use provided data or default to saveBase
                    local sourceData = data or nil
                    local success, error = CreateProfile(profileName, sourceData)
                    if success then
                        -- Switch to the new profile
                        LoadProfile(profileName)

                        -- Call custom callback if provided
                        if onSuccessCallback then
                            onSuccessCallback(profileName)
                        else
                            -- Default behavior
                            if addon.RefreshProfilesUI then
                                addon.RefreshProfilesUI()
                            end
                            print("Gearhouse: Created and loaded profile '" .. profileName .. "'")
                        end
                    else
                        print("Gearhouse: Failed to create profile - " .. (error or "Unknown error"))
                    end
                end
            end
        end,
        OnShow = function(self)
            -- Pre-fill with character-realm name
            local editBox = self.editBox or self.editBox1 or _G[self:GetName().."EditBox"]
            if editBox then
                editBox:SetText(GetDefaultCharacterProfileName())
                editBox:HighlightText()
                editBox:SetFocus()
            end
        end,
        EditBoxOnEnterPressed = function(self)
            local parent = self:GetParent()
            local button = parent.button1 or _G[parent:GetName().."Button1"]
            if button then
                button:Click()
            end
        end,
        EditBoxOnEscapePressed = function(self)
            self:GetParent():Hide()
        end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        preferredIndex = 3,
    }

    StaticPopup_Show("GEARHOUSE_NEW_PROFILE", nil, nil, customData)
end

-- Expose the dialog helper to addon namespace
addon.ShowNewProfileDialog = ShowNewProfileDialog

-- Create a static dialog for delete confirmation
StaticPopupDialogs["GEARHOUSE_DELETE_PROFILE"] = {
    text = "Are you sure you want to delete the profile '%s'?\n\nThis action cannot be undone.",
    button1 = "Delete",
    button2 = "Cancel",
    OnAccept = function(self, profileName)
        local success, error = DeleteProfile(profileName)
        if success then
            -- Refresh the profiles UI if it's open
            if addon.RefreshProfilesUI then
                addon.RefreshProfilesUI()
            end
        else
            print("Gearhouse: Failed to delete profile - " .. (error or "Unknown error"))
        end
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
}

-- Expose functions to addon namespace
addon.InitializeProfiles = InitializeProfiles
addon.GetProfileList = GetProfileList
addon.GetCurrentProfileName = GetCurrentProfileName
addon.LoadProfile = LoadProfile
addon.SaveProfile = SaveProfile
addon.DeleteProfile = DeleteProfile
addon.CreateProfile = CreateProfile
addon.CopyProfile = CopyProfile
addon.SetCurrentProfile = SetCurrentProfile
addon.DoesProfileExist = DoesProfileExist
addon.GetProfileData = GetProfileData

-- Profile system ready message (optional, can be removed in production)
-- print("Gearhouse: Profile system loaded")