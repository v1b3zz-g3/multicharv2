-- Security Configuration
local SecurityConfig = {
    maxNameLength = 50,
    maxHeightValue = 250,
    minHeightValue = 140,
    allowedCharacters = "^[a-zA-Z%s%-']+$", -- Only letters, spaces, hyphens, apostrophes
    maxTransactionLength = 100,
    rateLimits = {},
    bucketRange = {min = 100, max = 9999}
}

-- Rate Limiting Function
local function checkRateLimit(source, action, maxAttempts, timeWindow)
    local identifier = getPlayerIdentifier(source)
    local key = identifier .. "_" .. action
    local currentTime = os.time()
    
    if not SecurityConfig.rateLimits[key] then
        SecurityConfig.rateLimits[key] = {count = 1, firstAttempt = currentTime}
        return true
    end
    
    local data = SecurityConfig.rateLimits[key]
    if currentTime - data.firstAttempt > timeWindow then
        SecurityConfig.rateLimits[key] = {count = 1, firstAttempt = currentTime}
        return true
    end
    
    if data.count >= maxAttempts then
        return false
    end
    
    data.count = data.count + 1
    return true
end

-- Input Validation Functions
local function sanitizeString(input, maxLength)
    if type(input) ~= "string" then return nil end
    input = input:gsub("^%s+", ""):gsub("%s+$", "") -- Trim whitespace
    if #input > maxLength then return nil end
    if not input:match(SecurityConfig.allowedCharacters) then return nil end
    return input
end

local function validateNumber(input, min, max)
    local num = tonumber(input)
    if not num then return nil end
    if num < min or num > max then return nil end
    return num
end

local function validateDate(dateStr)
    if type(dateStr) ~= "string" then return nil end
    -- Basic date format validation (YYYY-MM-DD or DD/MM/YYYY)
    if dateStr:match("^%d%d%d%d%-%d%d%-%d%d$") or dateStr:match("^%d%d/%d%d/%d%d%d%d$") then
        return dateStr
    end
    return nil
end

local function validateGender(gender)
    if gender ~= "male" and gender ~= "female" and gender ~= 0 and gender ~= 1 then
        return nil
    end
    return gender
end

local function generateSecureBucket()
    math.randomseed(os.time() + math.random(1, 10000))
    return math.random(SecurityConfig.bucketRange.min, SecurityConfig.bucketRange.max)
end

-- Database Tables
local DB_TABLES = { users = "identifier" }
local hasDonePreloading = {}

-- Callback System
local function RegisterCallback(name, cb)
    RegisterNetEvent(name, function(id, args)
        local src = source
        local eventName = "0r-multichar:triggerCallback:" .. id
        CreateThread(function()
            local result = cb(src, table.unpack(args))
            TriggerClientEvent(eventName, src, result)
        end)
    end)
end

-- Secure Bucket Setting
RegisterServerEvent("setplayerbucket", function(bucket)
    local src = source
    
    -- Validate bucket is a number and within range
    bucket = tonumber(bucket)
    if not bucket or bucket < 0 or bucket > 9999 then
        print("^1[Security]^7 Invalid bucket attempt from player " .. src)
        return
    end
    
    SetPlayerRoutingBucket(src, bucket)
end)

-- Secure Appearance Saving
RegisterServerEvent("0r-multicharacter:saveappearance", function(skin)
    local src = source
    
    -- Validate skin data exists
    if type(skin) ~= "table" then
        print("^1[Security]^7 Invalid skin data from player " .. src)
        return
    end
    
    if Config.Framework == 'esx' then
        local xPlayer = ESX.GetPlayerFromId(src)
        if not xPlayer then return end
        MySQL.query.await('UPDATE users SET skin = ? WHERE identifier = ?', {json.encode(skin), xPlayer.identifier})
    else
        local Player = QBCore.Functions.GetPlayer(src)
        if not Player then return end
        if skin.model ~= nil and skin ~= nil then
            MySQL.query('DELETE FROM playerskins WHERE citizenid = ?', { Player.PlayerData.citizenid }, function()
                MySQL.insert('INSERT INTO playerskins (citizenid, model, skin, active) VALUES (?, ?, ?, ?)', {
                    Player.PlayerData.citizenid,
                    skin.model,
                    json.encode(skin),
                    1
                })
            end)
        end
    end
end)

-- Starter Items with Anti-Exploit
local givenStarterItems = {}

local function GiveStarterItems(source)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return end
    
    local cid = Player.PlayerData.citizenid
    if givenStarterItems[cid] then
        print("^1[Security]^7 Duplicate starter items attempt for CID: " .. cid)
        return
    end
    
    for _, v in pairs(QBCore.Shared.StarterItems) do
        local info = {}
        if v.item == "id_card" then
            info.citizenid = Player.PlayerData.citizenid
            info.firstname = Player.PlayerData.charinfo.firstname
            info.lastname = Player.PlayerData.charinfo.lastname
            info.birthdate = Player.PlayerData.charinfo.birthdate
            info.gender = Player.PlayerData.charinfo.gender
            info.nationality = Player.PlayerData.charinfo.nationality
        elseif v.item == "driver_license" then
            info.firstname = Player.PlayerData.charinfo.firstname
            info.lastname = Player.PlayerData.charinfo.lastname
            info.birthdate = Player.PlayerData.charinfo.birthdate
            info.type = "Class C Driver License"
        end
        Player.Functions.AddItem(v.item, v.amount, false, info)
    end
    
    givenStarterItems[cid] = true
end

local function loadHouseData(src)
    local HouseGarages = {}
    local Houses = {}
    local result = MySQL.query.await('SELECT * FROM houselocations', {})
    if result[1] ~= nil then
        for _, v in pairs(result) do
            local owned = false
            if tonumber(v.owned) == 1 then
                owned = true
            end
            local garage = v.garage ~= nil and json.decode(v.garage) or {}
            Houses[v.name] = {
                coords = json.decode(v.coords),
                owned = owned,
                price = v.price,
                locked = true,
                adress = v.label,
                tier = v.tier,
                garage = garage,
                decorations = {},
            }
            HouseGarages[v.name] = {
                label = v.label,
                takeVehicle = garage,
            }
        end
    end
    TriggerClientEvent("qb-garages:client:houseGarageConfig", src, HouseGarages)
    TriggerClientEvent("qb-houses:client:setHouseConfig", src, Houses)
end

-- Player Loading Events
AddEventHandler('QBCore:Server:PlayerLoaded', function(Player)
    Wait(1000)
    hasDonePreloading[Player.PlayerData.source] = true
end)

AddEventHandler('esx:playerLoaded', function(source)
    Wait(1000)
    hasDonePreloading[source] = true
end)

AddEventHandler('QBCore:Server:OnPlayerUnload', function(src)
    hasDonePreloading[src] = false
end)

-- Secure Player Join
RegisterServerEvent("player:join", function()
    local src = source
    local license = getPlayerIdentifier(src)
    
    if not license then
        print("^1[Security]^7 No license found for player " .. src)
        return
    end
    
    SetPlayerRoutingBucket(src, generateSecureBucket())
    local plyChars = {}
    local availableSlots = {}

    if Config.LockedSlotsIsPaid and not Config.LockedSlotsAllowedPlayers[license] then
        local unlockedSlots = MySQL.query.await("SELECT * FROM 0r_unlockedslots WHERE license = ?", { license })
        if unlockedSlots[1] ~= nil then
            availableSlots = json.decode(unlockedSlots[1].slots)
        end
    end
    
    if Config.Framework == "esx" then
        -- Secure ESX query - escape the license properly
        local escapedLicense = MySQL.Sync.escape(license)
        MySQL.query('SELECT * FROM users WHERE identifier LIKE ?', { "%" .. Config.Prefix .. "%:" .. license }, function(result)
            for i = 1, (#result), 1 do
                local accounts = json.decode(result[i].accounts)
                local job, grade = result[i].job or "unemployed", tostring(result[i].job_grade)
                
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
                result[i].money = {cash = accounts.money, bank = accounts.bank}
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
    else
        MySQL.query('SELECT * FROM players WHERE license = ?', { license }, function(result)
            for i = 1, (#result), 1 do
                result[i].charinfo = json.decode(result[i].charinfo)
                result[i].money = json.decode(result[i].money)
                result[i].job = json.decode(result[i].job)
                plyChars[#plyChars + 1] = result[i]
            end
            TriggerClientEvent("0r-multicharacter:client:setChars", src, plyChars, availableSlots)
        end)
    end
end)

-- Secure Character Deletion
RegisterNetEvent("0r-multicharacter:server:deleteCharacter", function(data)
    local src = source
    
    -- Rate limiting
    if not checkRateLimit(src, "delete_char", 3, 60) then
        print("^1[Security]^7 Rate limit exceeded for character deletion from player " .. src)
        return
    end
    
    local cid = data.citizenid
    if not cid then return end
    
    -- Validate cid is owned by this player
    local license = getPlayerIdentifier(src)
    
    if Config.Framework == "esx" then
        local formatData = ("%s:"):format(Config.Prefix..cid)
        local identifier = formatData..license
        local data = MySQL.query.await('SELECT * FROM users WHERE identifier = ?', {identifier})
        
        if data[1] then
            MySQL.query.await('DELETE FROM users WHERE identifier = ?', {identifier})
        else
            print("^1[Security]^7 Unauthorized deletion attempt from player " .. src)
        end
    else
        local result = MySQL.query.await('SELECT * FROM players WHERE license = ? AND citizenid = ?', {license, cid})
        
        if result[1] then
            QBCore.Player.DeleteCharacter(src, cid)
            TriggerClientEvent('QBCore:Notify', src, 'Character Deleted', "success")
        else
            print("^1[Security]^7 Unauthorized deletion attempt from player " .. src)
        end
    end
end)

-- Secure Character Creation
RegisterNetEvent('0resmon-multicharacter:createCharacter', function(data)
    local src = source
    
    -- Rate limiting
    if not checkRateLimit(src, "create_char", 5, 300) then
        TriggerClientEvent('QBCore:Notify', src, 'Too many attempts. Please wait.', "error")
        return
    end
    
    -- Validate all input data
    local firstname = sanitizeString(data.firstname, SecurityConfig.maxNameLength)
    local lastname = sanitizeString(data.lastname, SecurityConfig.maxNameLength)
    local birthdate = validateDate(data.birthdate)
    local height = validateNumber(data.height, SecurityConfig.minHeightValue, SecurityConfig.maxHeightValue)
    local nationality = sanitizeString(data.nationality, 50)
    local gender = validateGender(data.gender)
    local cid = tonumber(data.cid)
    
    if not firstname or not lastname or not birthdate or not height or not nationality or not gender or not cid then
        print("^1[Security]^7 Invalid character creation data from player " .. src)
        TriggerClientEvent('QBCore:Notify', src, 'Invalid character data', "error")
        return
    end
    
    -- Validate CID is within allowed range
    if cid < 1 or cid > Config.MaxCharacters then
        print("^1[Security]^7 Invalid CID attempt from player " .. src)
        return
    end
    
    local newData = {}
    newData.cid = cid
    newData.charinfo = {
        firstname = firstname,
        lastname = lastname,
        birthdate = birthdate,
        height = height,
        nationality = nationality,
        gender = gender
    }
    
    SetPlayerRoutingBucket(src, 0)
    
    if Config.Framework == "qb" then
        if QBCore.Player.Login(src, false, newData) then
            repeat Wait(10) until hasDonePreloading[src]
            QBCore.Commands.Refresh(src)
            loadHouseData(src)
            GiveStarterItems(src)
            
            if GetResourceState('qb-apartments') == 'started' and Config.UseApartment then
                local randbucket = generateSecureBucket()
                SetPlayerRoutingBucket(src, randbucket)
                TriggerClientEvent("0r-multicharacter:client:closeNUI", src)
                TriggerClientEvent('apartments:client:setupSpawnUI', src, newData)
            else
                TriggerClientEvent("0r-multicharacter:client:closeNUIdefault", src)
            end
        end
    else
        local identifier = getPlayerIdentifier(src)
        local esxData = {
            firstname = firstname,
            lastname = lastname,
            dateofbirth = birthdate,
            height = height,
            sex = gender
        }
        
        ESX.Players[identifier] = true
        TriggerClientEvent("0r-multicharacter:esx:setPlayerData", src, esxData)
        TriggerEvent('esx:onPlayerJoined', src, Config.Prefix..newData.cid, esxData)
        SetPlayerRoutingBucket(src, 0)
    end
end)

-- Secure Load User Data
RegisterNetEvent("0r-multicharacter:server:loadUserData", function(cData)
    local src = source
    
    -- Rate limiting
    if not checkRateLimit(src, "load_char", 10, 60) then
        print("^1[Security]^7 Rate limit exceeded for character loading from player " .. src)
        return
    end
    
    if not cData or not cData.citizenid then
        print("^1[Security]^7 Invalid character data from player " .. src)
        return
    end
    
    -- Verify player owns this character
    local license = getPlayerIdentifier(src)
    local verified = false
    
    if Config.Framework == "esx" then
        local result = MySQL.query.await('SELECT identifier FROM users WHERE identifier = ?', 
            {Config.Prefix .. cData.citizenid .. ":" .. license})
        verified = result[1] ~= nil
    else
        local result = MySQL.query.await('SELECT citizenid FROM players WHERE citizenid = ? AND license = ?', 
            {cData.citizenid, license})
        verified = result[1] ~= nil
    end
    
    if not verified then
        print("^1[Security]^7 Unauthorized character load attempt from player " .. src)
        return
    end
    
    SetPlayerRoutingBucket(src, 0)
    
    if Config.Framework == "esx" then
        ESX.Players[src] = true
        TriggerEvent('esx:onPlayerJoined', src, ("%s%s"):format(Config.Prefix, cData.citizenid))
        Wait(500)
        
        if Config.SkipSelection then
            local coords = json.decode(cData.position)
            TriggerClientEvent('0r-multicharacter:client:spawnLastLocation', src, coords, cData)
        else
            TriggerClientEvent("qb-spawn:client:openUI", src, true, json.decode(cData.position))
            TriggerClientEvent('qb-spawn:client:setupSpawns', src, cData, false, nil)
        end
    else
        if QBCore.Player.Login(src, cData.citizenid) then
            repeat Wait(10) until hasDonePreloading[src]
            QBCore.Commands.Refresh(src)
            loadHouseData(src)
            
            if Config.SkipSelection then
                local coords = json.decode(cData.position)
                TriggerClientEvent('0r-multicharacter:client:spawnLastLocation', src, coords, cData)
            else
                if GetResourceState('qb-apartments') == 'started' then
                    TriggerClientEvent('apartments:client:setupSpawnUI', src, cData)
                else
                    TriggerClientEvent('qb-spawn:client:setupSpawns', src, cData, false, nil)
                    TriggerClientEvent('qb-spawn:client:openUI', src, true, json.decode(cData.position))
                end
            end
        end
    end
end)

-- Secure Callbacks
CreateThread(function()
    Wait(1000)
    if Config.Framework == "esx" then
        ESX.RegisterServerCallback('0r-multicharacter:server:getSkin', function(source, cb, cid)
            local identifier = ESX.GetIdentifier(source)
            local id = ("%s%s:%s"):format(Config.Prefix, cid, identifier)
            
            local result = MySQL.query.await("SELECT sex, skin FROM users WHERE identifier = ?", { id })
            if result[1] ~= nil then
                local skin = result[1].skin and json.decode(result[1].skin) or {}
                local sex = tonumber(result[1].sex)
                cb(sex, skin)
            else
                cb(nil, nil)
            end
        end)
    
        ESX.RegisterServerCallback('0r-multicharacter:server:checkCode', function(source, cb, data)
            if not checkRateLimit(source, "check_code", 5, 60) then
                cb(false)
                return
            end
            
            local code = sanitizeString(data[1], SecurityConfig.maxTransactionLength)
            local cid = tonumber(data[2])
            
            if not code or not cid then
                cb(false)
                return
            end
            
            local license = ESX.GetIdentifier(source)
            local result = MySQL.query.await('SELECT * FROM auth_codes WHERE transaction = ?', { code })
            
            if result[1] ~= nil then
                MySQL.query.await('DELETE FROM auth_codes WHERE transaction = ?', { code })
                
                local slots = {}
                local unlockedSlots = MySQL.query.await("SELECT * FROM 0r_unlockedslots WHERE license = ?", { license })
                
                if unlockedSlots[1] ~= nil then
                    slots = json.decode(unlockedSlots[1].slots)
                    table.insert(slots, cid)
                    MySQL.query.await("UPDATE 0r_unlockedslots SET slots = ? WHERE license = ?", 
                        { json.encode(slots), license })
                else
                    MySQL.query.await("INSERT INTO 0r_unlockedslots (license, slots) VALUES (?, ?)",
                        { license, json.encode({ cid }) })
                end
                cb(true)
            else
                cb(false)
            end
        end)
    
    elseif Config.Framework == "qb" then
        QBCore.Functions.CreateCallback("0r-multicharacter:server:getSkin", function(source, cb, cid)
            local result = MySQL.query.await('SELECT * FROM playerskins WHERE citizenid = ? AND active = ?', { cid, 1 })
            if result[1] ~= nil then
                cb(result[1].model, json.decode(result[1].skin))
            else
                cb(nil)
            end
        end)
        
        QBCore.Functions.CreateCallback('qb-spawn:server:getOwnedHouses', function(source, cb, cid)
            if cid ~= nil then
                local houses = MySQL.query.await('SELECT * FROM player_houses WHERE citizenid = ?', { cid })
                cb(houses or {})
            else
                cb({})
            end
        end)
        
        QBCore.Functions.CreateCallback("0r-multicharacter:server:checkCode", function(source, cb, data)
            if not checkRateLimit(source, "check_code", 5, 60) then
                cb(false)
                return
            end
            
            local code = sanitizeString(data[1], SecurityConfig.maxTransactionLength)
            local cid = tonumber(data[2])
            
            if not code or not cid then
                cb(false)
                return
            end
            
            local license = QBCore.Functions.GetIdentifier(source, 'license')
            local result = MySQL.query.await('SELECT * FROM auth_codes WHERE transaction = ?', { code })
            
            if result[1] ~= nil then
                MySQL.query.await('DELETE FROM auth_codes WHERE transaction = ?', { code })
                
                local slots = {}
                local unlockedSlots = MySQL.query.await("SELECT * FROM 0r_unlockedslots WHERE license = ?", { license })
                
                if unlockedSlots[1] ~= nil then
                    slots = json.decode(unlockedSlots[1].slots)
                    table.insert(slots, cid)
                    MySQL.query.await("UPDATE 0r_unlockedslots SET slots = ? WHERE license = ?", 
                        { json.encode(slots), license })
                else
                    MySQL.query.await("INSERT INTO 0r_unlockedslots (license, slots) VALUES (?, ?)",
                        { license, json.encode({ cid }) })
                end
                cb(true)
            else
                cb(false)
            end
        end)
    end
end)

-- Secure Admin Command for Transaction Codes
RegisterCommand("buylockedslot", function(source, args)
    -- Only allow from server console
    if source ~= 0 then
        print("^1[Security]^7 Unauthorized command attempt from player " .. source)
        return
    end
    
    local transactionId = args[1]
    if not transactionId or transactionId == "" then
        print("^1[Error]^7 Transaction ID is required")
        return
    end
    
    -- Validate transaction ID format
    transactionId = sanitizeString(transactionId, SecurityConfig.maxTransactionLength)
    if not transactionId then
        print("^1[Error]^7 Invalid transaction ID format")
        return
    end
    
    MySQL.Async.execute("INSERT INTO auth_codes (transaction) VALUES (?)", { transactionId })
    print("^2[Success]^7 Transaction code added: " .. transactionId)
end, true) -- Restrict to console/admin

-- Resource Cleanup
AddEventHandler('onResourceStop', function(name)
    if name == GetCurrentResourceName() then
        if Config.Framework == "esx" then
            for k, v in pairs(GetPlayers()) do
                v = tonumber(v)
                TriggerEvent("esx:playerLogout", v)
                ESX.Players[v] = nil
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