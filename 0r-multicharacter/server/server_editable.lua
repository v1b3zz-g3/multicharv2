ESX, QBCore = nil, nil

-- Security: Rate limiting for logout commands
local logoutCooldowns = {}
local LOGOUT_COOLDOWN = 30000 -- 30 seconds

local function canLogout(source)
    local currentTime = GetGameTimer()
    if logoutCooldowns[source] and (currentTime - logoutCooldowns[source]) < LOGOUT_COOLDOWN then
        return false
    end
    logoutCooldowns[source] = currentTime
    return true
end

local function initializeFrameworkDependentComponents()
    if Config.Framework == "esx" then
        ESX = exports["es_extended"]:getSharedObject()
    elseif Config.Framework == "qb" then
        QBCore = exports["qb-core"]:GetCoreObject()
    end
end

CreateThread(function()
    Wait(1000) -- Wait for resources to load
    
    local resourceState = GetResourceState("qb-spawn")
    if Config.useQBSpawn then
        if resourceState ~= "started" then
            print("^1[0r-multicharacter]^7 qb-spawn resource is not started. Attempting to start...")
            if GetResourceState("qb-spawn") == "stopped" then
                StartResource("qb-spawn")
                print("^2[0r-multicharacter]^7 qb-spawn has been started")
            else
                print("^1[0r-multicharacter]^7 qb-spawn resource does not exist")
            end
        end
    else
        if resourceState == "started" then
            print("^3[0r-multicharacter]^7 qb-spawn resource is started but useQBSpawn is false. Stopping qb-spawn...")
            StopResource("qb-spawn")
            print("^2[0r-multicharacter]^7 qb-spawn has been stopped")
        end
    end
    
    local qbResourceState = GetResourceState("qb-core")
    if qbResourceState == "started" then
        Config.Framework = "qb"
        print("^2[0r-multicharacter]^7 Using QBCore Framework")
    else
        Config.Framework = "esx"
        print("^2[0r-multicharacter]^7 Using ESX Framework")
    end

    initializeFrameworkDependentComponents()
end)

function getPlayerIdentifier(src)
    if not src or src == 0 then return nil end
    
    if Config.Framework == "esx" then
        local identifier = ESX.GetIdentifier(src)
        if not identifier then
            print("^1[Security]^7 Failed to get identifier for player " .. src)
        end
        return identifier
    else
        local identifier = QBCore.Functions.GetIdentifier(src, 'license')
        if not identifier then
            print("^1[Security]^7 Failed to get identifier for player " .. src)
        end
        return identifier
    end
end

-- Security: Clean up cooldowns on player drop
AddEventHandler('playerDropped', function()
    local src = source
    if logoutCooldowns[src] then
        logoutCooldowns[src] = nil
    end
end)

AddEventHandler("onResourceStop", function(resource)
    if resource == GetCurrentResourceName() then
        if Config.Framework == "esx" then
            for k, v in pairs(GetPlayers()) do
                v = tonumber(v)
                TriggerEvent("esx:playerLogout", v)
                if ESX.Players and ESX.Players[v] then
                    ESX.Players[v] = nil
                end
            end
        else
            for k, v in pairs(GetPlayers()) do
                v = tonumber(v)
                local player = QBCore.Functions.GetPlayer(v)
                if player then
                    QBCore.Player.Logout(player)
                end
            end
        end
    end
end)

CreateThread(function()
    Wait(2000) -- Wait for framework to fully load
    
    if Config.Framework == "esx" then
        ESX.RegisterCommand("logout", "admin", function(xPlayer, args, _)
            local src = xPlayer.source
            
            -- Rate limiting
            if not canLogout(src) then
                TriggerClientEvent('esx:showNotification', src, 'Please wait before logging out again.')
                return
            end
            
            TriggerEvent("esx:playerLogout", src)
            if ESX.Players then
                ESX.Players[src] = nil
            end
            
            local license = getPlayerIdentifier(src)
            if not license then
                print("^1[Security]^7 Failed to get license for logout - Player " .. src)
                return
            end
            
            SetPlayerRoutingBucket(src, math.random(100, 9999))
            local plyChars = {}
            local availableSlots = {}
        
            if Config.LockedSlotsIsPaid and not Config.LockedSlotsAllowedPlayers[license] then
                local unlockedSlots = MySQL.query.await("SELECT * FROM 0r_unlockedslots WHERE license = ?", { license })
                if unlockedSlots[1] ~= nil then
                    availableSlots = json.decode(unlockedSlots[1].slots)
                end
            end
            
            MySQL.query('SELECT * FROM users WHERE identifier LIKE ?', { "%" .. license }, function(result)
                if not result then
                    print("^1[Error]^7 Failed to fetch characters for player " .. src)
                    return
                end
                
                for i = 1, (#result), 1 do
                    local accounts = json.decode(result[i].accounts or '{}')
                    local job, grade = result[i].job or "unemployed", tostring(result[i].job_grade)
                    
                    if ESX.DoesJobExist(job, grade) then
                        grade = job ~= "unemployed" and ESX.Jobs[job].grades[grade].label or ""
                        job = ESX.Jobs[job].label
                    else
                        job = ESX.Jobs["unemployed"].label
                        grade = ""
                    end
                    
                    local num = string.match(result[i].identifier, Config.Prefix.."(%d+)")
                    if num then
                        result[i].cid = tonumber(num)
                    end
                    
                    result[i].citizenid = result[i].cid
                    result[i].charinfo = {
                        citizenid = i,
                        firstname = result[i].firstname,
                        lastname = result[i].lastname,
                        birthdate = result[i].dateofbirth,
                        sex = result[i].sex,
                        nationality = "N/A",
                    }
                    result[i].money = {cash = accounts.money or 0, bank = accounts.bank or 0}
                    result[i].job = {
                        label = job,
                        grade = {
                            name = grade,
                        },
                    }
                    plyChars[#plyChars + 1] = result[i]
                end
                
                TriggerClientEvent("0r-multicharacter:client:setChars", src, plyChars, availableSlots)
            end)
        end, true, {})
        
        ESX.RegisterCommand("closeNUI", "user", function(xPlayer, args, _)
            TriggerClientEvent('0r-multicharacter:client:closeNUI', xPlayer.source)
        end, true, {})
        
    elseif Config.Framework == "qb" then
        QBCore.Commands.Add("logout", "Logout to character screen.", {}, false, function(source)
            local src = source
            
            -- Rate limiting
            if not canLogout(src) then
                TriggerClientEvent('QBCore:Notify', src, 'Please wait before logging out again.', 'error')
                return
            end
            
            local player = QBCore.Functions.GetPlayer(src)
            if not player then
                print("^1[Error]^7 Player not found for logout - Source: " .. src)
                return
            end
            
            local license = getPlayerIdentifier(src)
            if not license then
                print("^1[Security]^7 Failed to get license for logout - Player " .. src)
                return
            end
            
            QBCore.Player.Logout(player)
            SetPlayerRoutingBucket(src, math.random(100, 9999))
            
            local plyChars = {}
            local availableSlots = {}
        
            if Config.LockedSlotsIsPaid and not Config.LockedSlotsAllowedPlayers[license] then
                local unlockedSlots = MySQL.query.await("SELECT * FROM 0r_unlockedslots WHERE license = ?", { license })
                if unlockedSlots[1] ~= nil then
                    availableSlots = json.decode(unlockedSlots[1].slots)
                end
            end
            
            MySQL.query('SELECT * FROM players WHERE license = ?', { license }, function(result)
                if not result then
                    print("^1[Error]^7 Failed to fetch characters for player " .. src)
                    return
                end
                
                for i = 1, (#result), 1 do
                    result[i].charinfo = json.decode(result[i].charinfo or '{}')
                    result[i].money = json.decode(result[i].money or '{}')
                    result[i].job = json.decode(result[i].job or '{}')
                    plyChars[#plyChars + 1] = result[i]
                end
                
                TriggerClientEvent("0r-multicharacter:client:setChars", src, plyChars, availableSlots)
            end)
        end, "admin")
    
        QBCore.Commands.Add("closeNUI", "Close Multichar UI", {}, false, function(source)
            TriggerClientEvent('0r-multicharacter:client:closeNUI', source)
        end)
    end
end)