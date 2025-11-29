-- Client-Side Security Configuration
local SecurityConfig = {
    maxNameLength = 50,
    maxHeightValue = 250,
    minHeightValue = 140,
    allowedCharacters = "^[a-zA-Z%s%-']+$",
    requestCooldowns = {},
    lastActionTime = 0,
    minActionDelay = 1000 -- 1 second between actions
}

-- Client-Side Validation Functions
local function validateInput(input, inputType)
    if not input or input == "" then return false end
    
    if inputType == "name" then
        if type(input) ~= "string" then return false end
        if #input > SecurityConfig.maxNameLength then return false end
        if not input:match(SecurityConfig.allowedCharacters) then return false end
        return true
    elseif inputType == "height" then
        local num = tonumber(input)
        if not num then return false end
        if num < SecurityConfig.minHeightValue or num > SecurityConfig.maxHeightValue then return false end
        return true
    elseif inputType == "date" then
        if type(input) ~= "string" then return false end
        if input:match("^%d%d%d%d%-%d%d%-%d%d$") or input:match("^%d%d/%d%d/%d%d%d%d$") then
            return true
        end
        return false
    elseif inputType == "gender" then
        if input == "male" or input == "female" or input == 0 or input == 1 then
            return true
        end
        return false
    end
    
    return false
end

local function canPerformAction()
    local currentTime = GetGameTimer()
    if currentTime - SecurityConfig.lastActionTime < SecurityConfig.minActionDelay then
        return false
    end
    SecurityConfig.lastActionTime = currentTime
    return true
end

PlayerCharacters = {}
local spawnedPed = nil
local playerSkinData = {}
local cam = nil
local pedCamera = nil
local lastLocation = nil
local spawnCamera = nil
local camZPlus1 = 1500
local camZPlus2 = 50
local pointCamCoords = 75
local pointCamCoords2 = 0
local cam1Time = 500
local cam2Time = 1000
local choosingSpawn = false
local Houses = {}
local cam2 = nil

CreateThread(function()
    Wait(1000)
    SendNUIMessage({
        action = "loadLocale",
        data = Locales,
    })
    while true do
        Wait(0)
        if NetworkIsSessionStarted() then
            TriggerServerEvent("player:join")
            return
        end
    end
end)

local function SetCam(campos)
    if not campos then return end
    if not campos.z then campos = json.decode(campos) end
    
    SetEntityCoords(PlayerPedId(), campos.x, campos.y, campos.z)
    cam2 = CreateCamWithParams("DEFAULT_SCRIPTED_CAMERA", campos.x, campos.y, campos.z + camZPlus1, 300.00, 0.00, 0.00, 110.00, false, 0)
    PointCamAtCoord(cam2, campos.x, campos.y, campos.z + pointCamCoords)
    SetCamActiveWithInterp(cam2, cam, cam1Time, true, true)
    
    if DoesCamExist(cam) then
        DestroyCam(cam, true)
    end
    Wait(cam1Time)

    cam = CreateCamWithParams("DEFAULT_SCRIPTED_CAMERA", campos.x, campos.y, campos.z + camZPlus2, 300.00, 0.00, 0.00, 110.00, false, 0)
    PointCamAtCoord(cam, campos.x, campos.y, campos.z + pointCamCoords2)
    SetCamActiveWithInterp(cam, cam2, cam2Time, true, true)
end

local function TriggerCallback(name, ...)
    local id = GetRandomIntInRange(0, 999999)
    local eventName = "0r-multichar:triggerCallback:" .. id
    local promise = promise:new()
    
    RegisterNetEvent(eventName)
    local eventHandler = AddEventHandler(eventName, function(...)
        promise:resolve(...)
    end)
    
    SetTimeout(15000, function()
        promise:resolve("timeout")
        RemoveEventHandler(eventHandler)
    end)
    
    local args = { ... }
    TriggerServerEvent(name, id, args)
    local result = Citizen.Await(promise)
    RemoveEventHandler(eventHandler)
    return result
end

local skin = {}

ApplySkinToPed = function(ped, skn)
    if not ped or not skn then return end
    
    if Config.skin == 'skinchanger' then
        TriggerEvent('skinchanger:loadSkin', skn)
    elseif Config.skin == 'fivem-appearance' then
        exports['fivem-appearance']:setPedAppearance(ped, skn)
    elseif Config.skin == 'illenium-appearance' then
        exports['illenium-appearance']:setPedAppearance(ped, skn)
    elseif Config.skin == 'qb-clothing' then
        TriggerEvent('qb-clothing:client:loadPlayerClothing', skn, ped)
    end
end

RegisterNUICallback('setCam', function(data, cb)
    if not canPerformAction() then
        cb('cooldown')
        return
    end
    
    local location = data.location
    local type = data.type
    
    DoScreenFadeOut(200)
    Wait(500)
    DoScreenFadeIn(200)
    
    if DoesCamExist(cam) then DestroyCam(cam, true) end
    if DoesCamExist(cam2) then DestroyCam(cam2, true) end
    
    if type == "current" then
        for k, v in pairs(Config.SpawnLocations) do
            if v.lastLoc then
                SetCam(v.coords)
                break
            end
        end
    elseif type == "house" then
        if Houses[location] and Houses[location].coords and Houses[location].coords.enter then
            SetCam(Houses[location].coords.enter)
        end
    elseif type == "location" then
        if Config.SpawnLocations[location] and Config.SpawnLocations[location].coords then
            SetCam(Config.SpawnLocations[location].coords)
        end
    elseif type == "appartement" then
        if Apartments and Apartments.Locations and Apartments.Locations[location] then
            SetCam(Apartments.Locations[location].coords.enter)
        end
    end
    cb('ok')
end)

local function PreSpawnPlayer()
    DoScreenFadeOut(500)
    Wait(2000)
end

local function PostSpawnPlayer(ped)
    if not ped then ped = PlayerPedId() end
    
    FreezeEntityPosition(ped, false)
    RenderScriptCams(false, true, 500, true, true)
    
    if DoesCamExist(cam) then
        SetCamActive(cam, false)
        DestroyCam(cam, true)
    end
    
    if DoesCamExist(cam2) then
        SetCamActive(cam2, false)
        DestroyCam(cam2, true)
    end
    
    SetEntityVisible(PlayerPedId(), true)
    Wait(500)
    DoScreenFadeIn(250)
end

RegisterNetEvent('spawnplayer', function(data)
    local location = tostring(data.spawnloc)
    local type = tostring(data.type)
    local ped = PlayerPedId()
    local PlayerData = QBCore.Functions.GetPlayerData()
    local insideMeta = PlayerData.metadata["inside"]
    
    if type == "current" then
        PreSpawnPlayer()
        QBCore.Functions.GetPlayerData(function(pd)
            ped = PlayerPedId()
            SetEntityCoords(ped, pd.position.x, pd.position.y, pd.position.z)
            SetEntityHeading(ped, pd.position.a)
            FreezeEntityPosition(ped, false)
        end)

        if insideMeta.house ~= nil then
            local houseId = insideMeta.house
            TriggerEvent('qb-houses:client:LastLocationHouse', houseId)
        elseif insideMeta.apartment.apartmentType ~= nil or insideMeta.apartment.apartmentId ~= nil then
            local apartmentType = insideMeta.apartment.apartmentType
            local apartmentId = insideMeta.apartment.apartmentId
            TriggerEvent('qb-apartments:client:LastLocationHouse', apartmentType, apartmentId)
        end
        
        TriggerServerEvent('QBCore:Server:OnPlayerLoaded')
        TriggerEvent('QBCore:Client:OnPlayerLoaded')
        PostSpawnPlayer()
    elseif type == "house" then
        PreSpawnPlayer()
        TriggerEvent('qb-houses:client:enterOwnedHouse', location)
        TriggerServerEvent('QBCore:Server:OnPlayerLoaded')
        TriggerEvent('QBCore:Client:OnPlayerLoaded')
        TriggerServerEvent('qb-houses:server:SetInsideMeta', 0, false)
        TriggerServerEvent('qb-apartments:server:SetInsideMeta', 0, 0, false)
        PostSpawnPlayer()
    elseif type == "normal" then
        local pos = QB.Spawns[location].coords
        PreSpawnPlayer()
        SetEntityCoords(ped, pos.x, pos.y, pos.z)
        TriggerServerEvent('QBCore:Server:OnPlayerLoaded')
        TriggerEvent('QBCore:Client:OnPlayerLoaded')
        TriggerServerEvent('qb-houses:server:SetInsideMeta', 0, false)
        TriggerServerEvent('qb-apartments:server:SetInsideMeta', 0, 0, false)
        Wait(500)
        SetEntityCoords(ped, pos.x, pos.y, pos.z)
        SetEntityHeading(ped, pos.w)
        PostSpawnPlayer()
    end
end)

finished = false

SkinMenu = function()
    local bucketId = math.random(1, 9999)
    
    if Config.skin == 'skinchanger' then
        TriggerEvent('skinchanger:loadSkin', skin, function()
            local playerPed = PlayerPedId()
            SetPedAoBlobRendering(playerPed, true)
            ResetEntityAlpha(playerPed)
            SetEntityVisible(playerPed, true)
            if Config.SkinMenu[Config.skin].event then
                TriggerEvent(Config.SkinMenu[Config.skin].event)
            elseif Config.SkinMenu[Config.skin].exports then
                Config.SkinMenu[Config.skin].exports()
            end
        end)
    elseif Config.skin == 'fivem-appearance' then
        local config = Config.fivemappearanceConfig
        local playerPed = PlayerPedId()
        SetPedAoBlobRendering(playerPed, true)
        ResetEntityAlpha(playerPed)
        SetEntityVisible(playerPed, true)
        TriggerServerEvent("setplayerbucket", bucketId)
        
        exports['fivem-appearance']:startPlayerCustomization(function(appearance)
            if appearance then
                TriggerServerEvent('0r-multicharacter:saveappearance', appearance)
                finished = true
            else
                local appearance = exports['fivem-appearance']:getPedAppearance(playerPed)
                TriggerServerEvent('0r-multicharacter:saveappearance', appearance)
                finished = true
            end
            TriggerServerEvent("setplayerbucket", 0)
        end, config)
    elseif Config.skin == 'illenium-appearance' then
        local config = Config.fivemappearanceConfig
        local playerPed = PlayerPedId()
        SetPedAoBlobRendering(playerPed, true)
        ResetEntityAlpha(playerPed)
        SetEntityVisible(playerPed, true)
        TriggerServerEvent("setplayerbucket", bucketId)
        
        exports['illenium-appearance']:startPlayerCustomization(function(appearance)
            if appearance then
                TriggerServerEvent('0r-multicharacter:saveappearance', appearance)
                finished = true
            else
                local appearance = exports['illenium-appearance']:getPedAppearance(playerPed)
                TriggerServerEvent('0r-multicharacter:saveappearance', appearance)
                finished = true
            end
            TriggerServerEvent("setplayerbucket", 0)
        end, config)
    elseif Config.skin == 'qb-clothing' then
        if Config.SkinMenu[Config.skin].event then
            TriggerEvent(Config.SkinMenu[Config.skin].event)
        elseif Config.SkinMenu[Config.skin].exports then
            Config.SkinMenu[Config.skin].exports()
        end
    end
end

LoadSkin = function(skin)
    if Config.skin == 'skinchanger' then
        TriggerEvent('skinchanger:loadSkin', skin)
    elseif Config.skin == 'fivem-appearance' then
        exports['fivem-appearance']:setPlayerAppearance(skin)
    elseif Config.skin == 'illenium-appearance' then
        exports['illenium-appearance']:setPlayerAppearance(skin)
    elseif Config.skin == 'qb-clothing' then
        TriggerEvent('qb-clothing:client:loadPlayerClothing', skin, PlayerPedId())
    end
end

GetModel = function(str, othermodel)
    if Config.skin == 'skinchanger' then
        skin = Config.Default[Config.skin][str or 'm']
        skin.sex = str == "m" and 0 or 1
        local model = skin.sex == 0 and `mp_m_freemode_01` or `mp_f_freemode_01`
        return model
    elseif Config.skin == 'fivem-appearance' or Config.skin == 'illenium-appearance' then
        skin.sex = str == "m" and 0 or 1
        local model = othermodel or skin.sex == 0 and `mp_m_freemode_01` or `mp_f_freemode_01`
        return model
    elseif Config.skin == 'qb-clothing' then
        local model = othermodel or str == 'm' and `mp_m_freemode_01` or `mp_f_freemode_01`
        return model
    end
end

SetSkin = function(ped, skn)
    if Config.skin == 'skinchanger' then
        TriggerEvent('skinchanger:loadSkin', skn)
    elseif Config.skin == 'fivem-appearance' then
        exports['fivem-appearance']:setPedAppearance(PlayerPedId(), skn)
    elseif Config.skin == 'illenium-appearance' then
        exports['illenium-appearance']:setPedAppearance(PlayerPedId(), skn)
    elseif Config.skin == 'qb-clothing' then
        TriggerEvent('qb-clothing:client:loadPlayerClothing', skn, PlayerPedId())
    end
end

SetModel = function(model)
    RequestModel(model)
    while not HasModelLoaded(model) do Wait(0) end
    SetPlayerModel(PlayerId(), model)
    SetModelAsNoLongerNeeded(model)
end

RegisterNetEvent('esx:playerLoaded', function(playerData, isNew, skin)
    loaded = true
    local spawn = playerData.coords
    skin = skin
    logout = false
    
    if not isNew then
        if string.find(tostring(playerData.sex):lower(), 'mal') then 
            playerData.sex = 'm' 
        elseif string.find(tostring(playerData.sex):lower(), 'fem') then 
            playerData.sex = 'f' 
        end
        skin.sex = playerData.sex == "m" and 0 or 1
    end
    
    if isNew or not skin or #skin == 1 then
        playerData.sex = 0 and "m" or "f"
        finished = false
        local model = GetModel(playerData.sex or 'm')
        SetModel(model)
        skin = Config.Default[Config.skin][playerData.sex or 'm']
        skin.sex = playerData.sex == 'm' and 0 or 1
        SetSkin(PlayerPedId(), skin)
        SkinMenu()
        Wait(100)
    end

    if not isNew then LoadSkin() end
    Wait(400)
    repeat Wait(200) until not IsScreenFadedOut()
    
    TriggerServerEvent('esx:onPlayerSpawn')
    TriggerEvent('esx:onPlayerSpawn')
    TriggerEvent('playerSpawned')
    TriggerEvent('esx:restoreLoadout')
    FreezeEntityPosition(PlayerPedId(), false)
    ClearPedTasks(PlayerPedId())
    stateactive = false
end)

local function setUPCharUI(bool)
    NetworkOverrideClockTime(22, 30, 0)
    SetNuiFocus(bool, bool)
    SendNUIMessage({
        action = (bool and "showCHARNUI" or "hideUI"),
        delchar = Config.CanDeleteCharacters,
        playerCharacters = PlayerCharacters,
        configData = Config
    })
    Wait(2000)
    DoScreenFadeIn(1000)
end

local function loadModel(model)
    RequestModel(model)
    while not HasModelLoaded(model) do
        Wait(0)
    end
end

local function setPedCamera(ped)
    if ped then
        if pedCamera then
            SetCamActive(pedCamera, false)
            DestroyCam(pedCamera, true)
            RenderScriptCams(0, 1, 1000, 1, 1)
        end
        local offset = GetOffsetFromEntityInWorldCoords(ped, -1.0, 4.0, 1.0)
        pedCamera = CreateCam("DEFAULT_SCRIPTED_CAMERA", true)
        SetCamCoord(pedCamera, offset.x, offset.y, offset.z)
        PointCamAtEntity(pedCamera, ped, 0.0, 0.0, 0.6, true)
        RenderScriptCams(1, 1, 1000, 1, 1)
        SetCamFov(pedCamera, 25.0)
    else
        if pedCamera then
            SetCamActive(pedCamera, false)
            DestroyCam(pedCamera, true)
            RenderScriptCams(0, 1, 1000, 1, 1)
            pedCamera = nil
        end
    end
end

local function initializePedModel(model, data)
    CreateThread(function()
        if not model then
            model = Config.RandomPeds[math.random(#Config.RandomPeds)]
        end
        
        loadModel(model)
        spawnedPed = CreatePed(2, model, Config.PedCoords.x, Config.PedCoords.y, Config.PedCoords.z - 0.98, Config.PedCoords.w, false, true)
        SetPedComponentVariation(spawnedPed, 0, 0, 0, 2)
        FreezeEntityPosition(spawnedPed, false)
        SetEntityInvincible(spawnedPed, true)
        PlaceObjectOnGroundProperly(spawnedPed)
        SetBlockingOfNonTemporaryEvents(spawnedPed, true)

        local anim = Config.randomPedAnimations[math.random(#Config.randomPedAnimations)]
        if anim.type == "sceneario" then
            TaskStartScenarioInPlace(spawnedPed, anim.anim, 0, true)
        else
            local tryCount = 5
            RequestAnimDict(anim.anim)
            while not HasAnimDictLoaded(anim.anim) do
                tryCount = tryCount - 1
                if tryCount == 0 then break end
                Wait(500)
            end
            TaskPlayAnim(spawnedPed, anim.anim, anim.dict, 8.0, 8.0, -1, 1, 0, false, false, false)
        end
        
        setPedCamera(spawnedPed)
        Wait(1000)
        DoScreenFadeIn(500)
        
        if data then
            ApplySkinToPed(spawnedPed, data)
        end
    end)
end

RegisterNetEvent('esx:onPlayerLogout', function()
    DoScreenFadeOut(500)
    Wait(1000)
    TriggerEvent('esx_skin:resetFirstSpawn')
end)

RegisterNUICallback("DeleteCharacter", function(data, cb)
    if not canPerformAction() then
        cb('cooldown')
        return
    end
    
    local cData = data
    TriggerServerEvent('0r-multicharacter:server:deleteCharacter', cData)
    
    if spawnedPed then
        SetEntityAsMissionEntity(spawnedPed, false)
        DeleteEntity(spawnedPed)
    end
    cb("ok")
end)

RegisterNetEvent("0r-multicharacter:client:setChars")
AddEventHandler("0r-multicharacter:client:setChars", function(plyChars, slots)
    PlayerCharacters = {}
    
    if Config.Framework == "esx" then
        ESX.PlayerLoaded = false
        ESX.PlayerData = {}
    end
    
    PlayerCharacters = plyChars
    
    for k = #Config.LockedSlots, 1, -1 do
        local v = Config.LockedSlots[k]
        for i, j in pairs(slots) do
            v = tonumber(v)
            j = tonumber(j)
            if v == j then
                table.remove(Config.LockedSlots, k)
            end
        end
    end
    
    SetNuiFocus(false, false)
    DoScreenFadeOut(10)
    Wait(1000)
    FreezeEntityPosition(PlayerPedId(), true)
    SetEntityVisible(PlayerPedId(), false)
    SetEntityCoords(PlayerPedId(), Config.HiddenCoords.x, Config.HiddenCoords.y, Config.HiddenCoords.z)
    Wait(1500)
    ShutdownLoadingScreen()
    ShutdownLoadingScreenNui()
    setUPCharUI(true)
end)

RegisterNetEvent('0r-multicharacter:client:closeNUI', function()
    if spawnedPed then
        DeleteEntity(spawnedPed)
    end
    SetNuiFocus(false, false)
end)

RegisterNetEvent('0r-multicharacter:client:closeNUIdefault', function()
    if spawnedPed then
        DeleteEntity(spawnedPed)
    end
    SetNuiFocus(false, false)
    DoScreenFadeOut(500)
    Wait(2000)
    SetEntityCoords(PlayerPedId(), Config.DefaultSpawn.x, Config.DefaultSpawn.y, Config.DefaultSpawn.z)
    
    if Config.Framework == "qb" then
        TriggerServerEvent('QBCore:Server:OnPlayerLoaded')
        TriggerEvent('QBCore:Client:OnPlayerLoaded')
        TriggerServerEvent('qb-houses:server:SetInsideMeta', 0, false)
        TriggerServerEvent('qb-apartments:server:SetInsideMeta', 0, 0, false)
    end
    
    Wait(500)
    SetEntityVisible(PlayerPedId(), true)
    Wait(500)
    DoScreenFadeIn(250)
    TriggerEvent('qb-weathersync:client:EnableSync')
    TriggerEvent('qb-clothes:client:CreateFirstCharacter')
end)

RegisterNUICallback("SpawnPed", function(data, cb)
    if not canPerformAction() then
        cb('cooldown')
        return
    end
    
    setUPCharUI(false)
    local ped = PlayerPedId()
    
    if spawnedPed then
        SetEntityAsMissionEntity(spawnedPed, true, true)
        DeleteEntity(spawnedPed)
    end
    
    if data.type == "appartement" then
        local appaYeet = data.location
        DoScreenFadeOut(500)
        Wait(5000)
        TriggerServerEvent("apartments:server:CreateApartment", appaYeet, Apartments.Locations[appaYeet].label)
        TriggerServerEvent('QBCore:Server:OnPlayerLoaded')
        TriggerEvent('QBCore:Client:OnPlayerLoaded')
        FreezeEntityPosition(ped, false)
        RenderScriptCams(false, true, 500, true, true)
        
        if DoesCamExist(cam) then
            SetCamActive(cam, false)
            DestroyCam(cam, true)
        end
        if DoesCamExist(cam2) then
            SetCamActive(cam2, false)
            DestroyCam(cam2, true)
        end
        
        SetEntityVisible(ped, true)
        cb('ok')
    elseif data.type == "current" or data.type == nil then
        if Config.Framework == "esx" then
            PreSpawnPlayer()
            local pd = ESX.GetPlayerData()
            ped = PlayerPedId()
            SetEntityCoords(ped, pd.coords.x, pd.coords.y, pd.coords.z)
            SetEntityHeading(ped, 100.00)
            FreezeEntityPosition(ped, false)
            DoScreenFadeIn(500)
            PostSpawnPlayer()
            
            for k, v in pairs(Config.SpawnLocations) do
                if v.lastLoc then
                    table.remove(Config.SpawnLocations, k)
                    break
                end
            end
            return
        end
        
        local PlayerData = QBCore.Functions.GetPlayerData()
        local insideMeta = PlayerData.metadata["inside"]
        PreSpawnPlayer()
        
        QBCore.Functions.GetPlayerData(function(pd)
            ped = PlayerPedId()
            SetEntityCoords(ped, pd.position.x, pd.position.y, pd.position.z)
            SetEntityHeading(ped, pd.position.a)
            FreezeEntityPosition(ped, false)
        end)

        if insideMeta.house ~= nil then
            local houseId = insideMeta.house
            TriggerEvent('qb-houses:client:LastLocationHouse', houseId)
        elseif insideMeta.apartment.apartmentType ~= nil or insideMeta.apartment.apartmentId ~= nil then
            local apartmentType = insideMeta.apartment.apartmentType
            local apartmentId = insideMeta.apartment.apartmentId
            TriggerEvent('qb-apartments:client:LastLocationHouse', apartmentType, apartmentId)
        end
        
        TriggerServerEvent('QBCore:Server:OnPlayerLoaded')
        TriggerEvent('QBCore:Client:OnPlayerLoaded')
        PostSpawnPlayer()
    elseif data.type == "house" then
        PreSpawnPlayer()
        TriggerEvent('qb-houses:client:enterOwnedHouse', data.location)
        TriggerServerEvent('QBCore:Server:OnPlayerLoaded')
        TriggerEvent('QBCore:Client:OnPlayerLoaded')
        TriggerServerEvent('qb-houses:server:SetInsideMeta', 0, false)
        TriggerServerEvent('qb-apartments:server:SetInsideMeta', 0, 0, false)
    elseif data.type == "location" then
        if not Config.SpawnLocations[data.location] then
            cb('error')
            return
        end
        
        local pos = Config.SpawnLocations[data.location].coords
        PreSpawnPlayer()
        SetEntityCoords(ped, pos.x, pos.y, pos.z)
        TriggerServerEvent('QBCore:Server:OnPlayerLoaded')
        TriggerEvent('QBCore:Client:OnPlayerLoaded')
        TriggerServerEvent('qb-houses:server:SetInsideMeta', 0, false)
        TriggerServerEvent('qb-apartments:server:SetInsideMeta', 0, 0, false)
        Wait(500)
        SetEntityCoords(ped, pos.x, pos.y, pos.z)
        SetEntityHeading(ped, pos.w)
        PostSpawnPlayer()
    end
    
    if DoesCamExist(spawnCamera) then
        DestroyCam(spawnCamera, false)
    end
    
    RenderScriptCams(false, true, 1000, false, false)
    FreezeEntityPosition(PlayerPedId(), false)
    SetEntityVisible(PlayerPedId(), true)
    SetEntityCollision(PlayerPedId(), true, true)
    NetworkSetEntityInvisibleToNetwork(PlayerPedId(), false)
    SetEveryoneIgnorePlayer(PlayerPedId(), false)
    SetNuiFocus(false, false)
    
    for k, v in pairs(Config.SpawnLocations) do
        if v.lastLoc then
            table.remove(Config.SpawnLocations, k)
            break
        end
    end
    cb("ok")
end)

RegisterNUICallback("CreateCharacter", function(data, cb)
    if not canPerformAction() then
        cb('cooldown')
        return
    end
    
    -- Validate all inputs client-side before sending to server
    if not validateInput(data.firstname, "name") then
        cb('invalid_firstname')
        return
    end
    
    if not validateInput(data.lastname, "name") then
        cb('invalid_lastname')
        return
    end
    
    if not validateInput(data.birthdate, "date") then
        cb('invalid_birthdate')
        return
    end
    
    if not validateInput(data.height, "height") then
        cb('invalid_height')
        return
    end
    
    if not validateInput(data.gender, "gender") then
        cb('invalid_gender')
        return
    end
    
    if not data.nationality or data.nationality == "" or data.nationality == "Nationality" then
        cb('invalid_nationality')
        return
    end
    
    local cData = data
    DoScreenFadeOut(150)
    
    if cData.gender == "male" then
        cData.gender = 0
    elseif cData.gender == "female" then
        cData.gender = 1
    end
    
    setPedCamera(nil)
    TriggerServerEvent('0resmon-multicharacter:createCharacter', cData)
    
    local spawnCoords = lastLocation ~= nil and lastLocation or Config.DefaultSpawn
    setUPCharUI(false)
    
    if spawnedPed then
        SetEntityAsMissionEntity(spawnedPed, true, true)
        DeleteEntity(spawnedPed)
    end
    
    SetEntityCoords(PlayerPedId(), spawnCoords.x, spawnCoords.y, spawnCoords.z - 0.9)
    SetEntityHeading(PlayerPedId(), spawnCoords.w)
    FreezeEntityPosition(PlayerPedId(), false)
    SetEntityVisible(PlayerPedId(), true)
    SetEntityCollision(PlayerPedId(), true, true)
    NetworkSetEntityInvisibleToNetwork(PlayerPedId(), false)
    SetEveryoneIgnorePlayer(PlayerPedId(), false)
    
    cb("ok")
end)

RegisterNetEvent("0r-multicharacter:esx:setPlayerData", function(data)
    Wait(100)
    ESX.SetPlayerData("name", ("%s %s"):format(data.firstname, data.lastname))
    ESX.SetPlayerData("firstName", data.firstname)
    ESX.SetPlayerData("lastName", data.lastname)
    ESX.SetPlayerData("dateofbirth", data.birthdate)
    ESX.SetPlayerData("sex", data.gender)
    ESX.SetPlayerData("height", data.height)
end)

RegisterNUICallback("PlayGame", function(data, cb)
    if not canPerformAction() then
        cb('cooldown')
        return
    end
    
    local cData = data.data
    if not cData or not cData.citizenid then
        cb('error')
        return
    end
    
    DoScreenFadeOut(10)
    TriggerServerEvent('0r-multicharacter:server:loadUserData', cData)

    setPedCamera(nil)
    
    if spawnedPed then
        SetEntityAsMissionEntity(spawnedPed, true, true)
        DeleteEntity(spawnedPed)
    end
    
    SetEntityVisible(PlayerPedId(), true)
    
    if not Config.UseSpawnSelector then
        local spawnCoords = lastLocation ~= nil and lastLocation or Config.DefaultSpawn
        SetEntityCoords(PlayerPedId(), spawnCoords.x, spawnCoords.y, spawnCoords.z - 0.9)
        SetEntityHeading(PlayerPedId(), spawnCoords.w)
        FreezeEntityPosition(PlayerPedId(), false)
        SetEntityVisible(PlayerPedId(), true)
        SetEntityCollision(PlayerPedId(), true, true)
        NetworkSetEntityInvisibleToNetwork(PlayerPedId(), false)
        SetEveryoneIgnorePlayer(PlayerPedId(), false)
        SetNuiFocus(false, false)
    end
    cb("ok")
end)

RegisterNUICallback("CheckCode", function(data, cb)
    if not canPerformAction() then
        cb('cooldown')
        return
    end
    
    local code = data.code
    if not code or code == "" then
        cb(false)
        return
    end
    
    local retval = nil
    
    if Config.Framework == "esx" then
        ESX.TriggerServerCallback("0r-multicharacter:server:checkCode", function(result)
            retval = result
        end, { code, data.cid })
    elseif Config.Framework == "qb" then
        QBCore.Functions.TriggerCallback("0r-multicharacter:server:checkCode", function(result)
            retval = result
        end, { code, data.cid })
    end
    
    local timeout = 0
    while retval == nil and timeout < 100 do
        Wait(100)
        timeout = timeout + 1
    end
    
    cb(retval or false)
end)

RegisterNUICallback("ChangeGender", function(data, cb)
    if not canPerformAction() then
        cb('cooldown')
        return
    end
    
    local gender = data.gender
    if not validateInput(gender, "gender") then
        cb(false)
        return
    end
    
    if spawnedPed ~= nil then
        local pedCoords = GetEntityCoords(spawnedPed)
        local pedHeading = GetEntityHeading(spawnedPed)
        SetEntityAsMissionEntity(spawnedPed, true, true)
        DeleteEntity(spawnedPed)

        local model = gender == "female" and ("mp_f_freemode_01") or ("mp_m_freemode_01")
        RequestModel(model)
        
        local timeout = 0
        while not HasModelLoaded(model) and timeout < 100 do
            Wait(10)
            timeout = timeout + 1
        end

        spawnedPed = CreatePed(2, model, pedCoords.x, pedCoords.y, pedCoords.z - 0.98, pedHeading, false, true)
        SetModelAsNoLongerNeeded(model)
        setPedCamera(spawnedPed)
    end
    cb(true)
end)

RegisterNUICallback("SetPedAction", function(data, cb)
    if not canPerformAction() then
        cb('cooldown')
        return
    end
    
    local currentCharData = data.data
    
    if spawnedPed ~= nil then
        DoScreenFadeOut(500)
        Wait(500)
        SetEntityAsMissionEntity(spawnedPed, true, true)
        DeleteEntity(spawnedPed)
    end
    
    if currentCharData ~= nil then
        if not playerSkinData[currentCharData.citizenid] then
            local temp_model = promise.new()
            local temp_data = promise.new()
            
            if Config.Framework == "esx" then
                ESX.TriggerServerCallback("0r-multicharacter:server:getSkin", function(sex, data)
                    temp_model:resolve(tonumber(sex) == 1 and `mp_f_freemode_01` or `mp_m_freemode_01`)
                    temp_data:resolve(data)
                end, currentCharData.citizenid)
            elseif Config.Framework == "qb" then
                QBCore.Functions.TriggerCallback("0r-multicharacter:server:getSkin", function(model, data)
                    temp_model:resolve(model)
                    temp_data:resolve(data)
                end, currentCharData.citizenid)
            end
            
            local resolved_model = Citizen.Await(temp_model)
            local resolved_data = Citizen.Await(temp_data)
            playerSkinData[currentCharData.citizenid] = { model = resolved_model, data = resolved_data }
        end
        
        local model = playerSkinData[currentCharData.citizenid].model
        local data = playerSkinData[currentCharData.citizenid].data
        model = model ~= nil and tonumber(model) or false

        if model ~= nil then
            initializePedModel(model, data)
        else
            initializePedModel()
        end
        cb("ok")
    else
        initializePedModel()
        cb("ok")
    end
end)

RegisterNetEvent('0r-multicharacter:client:spawnLastLocation', function(coords, cData)
    if not coords then return end
    
    if Config.Framework == "esx" then
        local ped = PlayerPedId()
        SetEntityCoords(ped, coords.x, coords.y, coords.z)
        SetEntityHeading(ped, coords.w or 0)
        FreezeEntityPosition(ped, false)
        SetEntityVisible(ped, true)
        DoScreenFadeOut(500)
        SetEntityCoords(ped, coords.x, coords.y, coords.z)
        SetEntityHeading(ped, coords.w or 0)
        FreezeEntityPosition(ped, false)
        SetEntityVisible(ped, true)
        Wait(2000)
        DoScreenFadeIn(250)
    else
        QBCore.Functions.TriggerCallback('apartments:GetOwnedApartment', function(result)
            if result then
                TriggerEvent("apartments:client:SetHomeBlip", result.type)
                local ped = PlayerPedId()
                SetEntityCoords(ped, coords.x, coords.y, coords.z)
                SetEntityHeading(ped, coords.w or 0)
                FreezeEntityPosition(ped, false)
                SetEntityVisible(ped, true)
                local PlayerData = QBCore.Functions.GetPlayerData()
                local insideMeta = PlayerData.metadata["inside"]
                DoScreenFadeOut(500)
    
                if insideMeta.house then
                    TriggerEvent('qb-houses:client:LastLocationHouse', insideMeta.house)
                elseif insideMeta.apartment.apartmentType and insideMeta.apartment.apartmentId then
                    TriggerEvent('qb-apartments:client:LastLocationHouse', insideMeta.apartment.apartmentType, insideMeta.apartment.apartmentId)
                else
                    SetEntityCoords(ped, coords.x, coords.y, coords.z)
                    SetEntityHeading(ped, coords.w or 0)
                    FreezeEntityPosition(ped, false)
                    SetEntityVisible(ped, true)
                end
    
                TriggerServerEvent('QBCore:Server:OnPlayerLoaded')
                TriggerEvent('QBCore:Client:OnPlayerLoaded')
                Wait(2000)
                DoScreenFadeIn(250)
            end
        end, cData.citizenid)
    end
end)

local function setUPSpawnUI(bool, lastLoc)
    if lastLoc then 
        Config.SpawnLocations[#Config.SpawnLocations + 1] = {
            title = "Last Location",
            description = "Last location lorem ipsum simply dummy text.",
            coords = lastLoc,
            lastLoc = true
        }
    end

    local ped = PlayerPedId()
    SetEntityVisible(ped, false)
    RenderScriptCams(false, false, 0, true, false)
    
    if DoesCamExist(spawnCamera) then
        DestroyCam(spawnCamera, false)
    end
    
    local coords = Config.SpawnLocations[1].coords

    local camX, camY, camZ = coords.x, coords.y, coords.z + 100
    spawnCamera = CreateCam("DEFAULT_SCRIPTED_CAMERA", true)
    SetCamCoord(spawnCamera, camX, camY, camZ)
    PointCamAtCoord(spawnCamera, coords.x, coords.y, coords.z)
    RenderScriptCams(true, false, 1500, true, false)
    SetEntityCoords(ped, coords.x, coords.y, coords.z - 0.98)
    SendNUIMessage({
        action = (bool and "openSPAWNUI" or "hideUI"),
    })
    DoScreenFadeIn(1000)
    SetNuiFocus(bool, bool)
end

if not Config.useQBSpawn then
    RegisterNetEvent('qb-spawn:client:openUI', function(value, lastLoc)
        setUPSpawnUI(value, lastLoc)
    end)

    RegisterNetEvent('qb-spawn:client:setupSpawns', function(cData, new, apps)
        if not new then
            if Config.Framework == "qb" then
                QBCore.Functions.TriggerCallback('qb-spawn:server:getOwnedHouses', function(houses)
                    local myHouses = {}
                    if houses ~= nil then
                        for i = 1, (#houses), 1 do
                            myHouses[#myHouses + 1] = {
                                house = houses[i].house,
                                label = Houses[houses[i].house].adress,
                            }
                        end
                    end
                
                    Wait(500)
                    SendNUIMessage({
                        action = "setupLocations",
                        locations = Config.SpawnLocations,
                        houses = myHouses,
                        isNew = new
                    })
                end, cData.citizenid)
            else
                SendNUIMessage({
                    action = "setupLocations",
                    locations = Config.SpawnLocations,
                    houses = {},
                    isNew = false
                })
            end
        elseif new then
            SendNUIMessage({
                action = "setupAppartements",
                locations = apps,
                isNew = new
            })
        end
    end)
end