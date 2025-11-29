ESX, QBCore = nil, nil

-- Security: Framework initialization with validation
local frameworkInitialized = false
local initializationAttempts = 0
local MAX_INIT_ATTEMPTS = 10

local function initializeFrameworkDependentComponents()
    if frameworkInitialized then
        return true
    end
    
    initializationAttempts = initializationAttempts + 1
    
    if initializationAttempts > MAX_INIT_ATTEMPTS then
        print("^1[0r-multicharacter]^7 Failed to initialize framework after " .. MAX_INIT_ATTEMPTS .. " attempts")
        return false
    end
    
    if Config.Framework == "esx" then
        local success, result = pcall(function()
            return exports["es_extended"]:getSharedObject()
        end)
        
        if success and result then
            ESX = result
            frameworkInitialized = true
            print("^2[0r-multicharacter]^7 ESX Framework initialized successfully")
            return true
        else
            print("^3[0r-multicharacter]^7 ESX not ready yet, attempt " .. initializationAttempts)
            return false
        end
        
    elseif Config.Framework == "qb" then
        local success, result = pcall(function()
            return exports["qb-core"]:GetCoreObject()
        end)
        
        if success and result then
            QBCore = result
            frameworkInitialized = true
            print("^2[0r-multicharacter]^7 QBCore Framework initialized successfully")
            return true
        else
            print("^3[0r-multicharacter]^7 QBCore not ready yet, attempt " .. initializationAttempts)
            return false
        end
    end
    
    return false
end

-- Security: Detect framework safely with retries
CreateThread(function()
    -- Wait for game to be fully loaded
    while not NetworkIsSessionStarted() do
        Wait(100)
    end
    
    Wait(1000) -- Additional wait for resources
    
    local qbResourceState = GetResourceState("qb-core")
    local esxResourceState = GetResourceState("es_extended")
    
    if qbResourceState == "started" then
        Config.Framework = "qb"
        print("^2[0r-multicharacter]^7 Detected QBCore Framework")
    elseif esxResourceState == "started" then
        Config.Framework = "esx"
        print("^2[0r-multicharacter]^7 Detected ESX Framework")
    else
        print("^1[0r-multicharacter]^7 No supported framework detected!")
        print("^3[0r-multicharacter]^7 Looking for: qb-core or es_extended")
        return
    end
    
    -- Try to initialize framework with retries
    while not frameworkInitialized do
        if initializeFrameworkDependentComponents() then
            break
        end
        Wait(1000)
    end
    
    if not frameworkInitialized then
        print("^1[0r-multicharacter]^7 Critical: Framework failed to initialize")
        print("^3[0r-multicharacter]^7 Multicharacter may not work correctly")
    end
end)

-- Security: Validate framework is loaded before use
function IsFrameworkReady()
    if not Config.Framework then
        print("^1[0r-multicharacter]^7 Framework not detected")
        return false
    end
    
    if Config.Framework == "esx" and not ESX then
        print("^1[0r-multicharacter]^7 ESX not initialized")
        return false
    end
    
    if Config.Framework == "qb" and not QBCore then
        print("^1[0r-multicharacter]^7 QBCore not initialized")
        return false
    end
    
    return true
end

-- Export the framework ready check for other scripts
exports('IsFrameworkReady', IsFrameworkReady)
exports('GetFramework', function()
    return Config.Framework
end)