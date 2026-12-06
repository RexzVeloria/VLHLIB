-- The King
-- Rexz

-- Single selected-pet preview follows the dropdown; no picture pagination.
-- Inventory performance fix: no callback refresh loop; unchanged lists/images are reused.
-- Frost inventory picker: automatic owned-pet list and real game sprite thumbnails.
-- Strict silent shooting fix: Silent Snipe ON never auto-falls back to line/scope.
-- Veloria Hub Premium - Blizzard Event update; native VLHLIB configuration
-- All feature tabs are unlocked. Native library configuration only.
-- Farming and Kaitun support exact multi-rarity selections.
-- Remote library only; no embedded library and no local-library fallback.
-- ESP rarity selection is independent from snipe rarity selection.
-- Notifications and menu controls are supplied by the linked VLHLIB.
-- World ESP uses Roblox BillboardGui/Highlight; these are not notification popups.

-- 1. Services, executor capabilities, and runtime defaults
local players = game:GetService("Players")
local replicatedStorage = game:GetService("ReplicatedStorage")
local collectionService = game:GetService("CollectionService")
local runService = game:GetService("RunService")
local userInputService = game:GetService("UserInputService")
local tweenService = game:GetService("TweenService")
local httpService = game:GetService("HttpService")
local virtualInputManager = game:GetService("VirtualInputManager")
local guiService = game:GetService("GuiService")
local virtualUser = game:GetService("VirtualUser")
local statsService = game:GetService("Stats")
local EXPECTED_PLACE_ID = 134649509355224

local TIMING = {
    RetryGap = 0.5,
    ShotWait = 0.45,
    MaxLock = 13,
    ModeMisses = 5,
    EdgeX = 31,
    RangeMargin = 4,
    LaneOffset = 16,
    BagProbe = 60,
    FullMisses = 3,
    AimGap = 45,
    TapDelay = 0.35,
    ProbeEarly = 0.7,
    ScopeEarly = 1,
    LowerWait = 12,
    WatchEvery = 5,
    QuestWait = 8,
}

local environment = type(getgenv) == "function" and getgenv() or _G
local Features = {} -- Optional feature state; kept in one namespace to avoid excessive top-level locals.

-- Startup state is recorded in memory only. No console output.
-- Yielding between stages keeps startup cooperative.
Features.MaxLogEntries = 500
function Features.StartupCheckpoint(stage)
    Features.StartupStage = stage
    environment.ADONIS_SFA_STARTUP = stage
    task.wait()
end
Features.StartupCheckpoint("01 - script started")

local function firstAvailableFunction(...)
    for i = 1, select("#", ...) do
        local candidateFunction = select(i, ...)

        if type(candidateFunction) == "function" then
            return candidateFunction
        end
    end
end

local writeFile = firstAvailableFunction(writefile, environment.writefile)
local readFile = firstAvailableFunction(readfile, environment.readfile)
local isFile = firstAvailableFunction(isfile, environment.isfile)
local makeFolder = firstAvailableFunction(makefolder, environment.makefolder)
local isFolder = firstAvailableFunction(isfolder, environment.isfolder)
local asset = firstAvailableFunction(getcustomasset, getsynasset)
local requestFunction = request
local httpRequest = http_request

local Executor = {
    writefile = writeFile,
    readfile = readFile,
    isfile = isFile,
    makefolder = makeFolder,
    isfolder = isFolder,
    asset = asset,
    request = firstAvailableFunction(
        requestFunction,
        httpRequest,
        environment.request,
        type(syn) == "table" and syn.request or nil,
        type(http) == "table" and http.request or nil
    ),
    clipboard = firstAvailableFunction(setclipboard, toclipboard, set_clipboard),
    identify = firstAvailableFunction(identifyexecutor, getexecutorname),
    firesignal = firstAvailableFunction(firesignal, environment.firesignal),
    getconnections = firstAvailableFunction(getconnections, get_signal_cons),
    click = firstAvailableFunction(mouse1click, environment.mouse1click),
    identity = firstAvailableFunction(setthreadidentity, set_thread_identity, setidentity),
    getidentity = firstAvailableFunction(getthreadidentity, get_thread_identity, getidentity),
}

if type(environment.SFATestStop) == "function" then
    Features.StartupCheckpoint("02 - stopping previous script")
    pcall(environment.SFATestStop)
end
Features.StartupCheckpoint("03 - waiting for game remotes")

local localPlayer = players.LocalPlayer
local remotes = replicatedStorage:WaitForChild("Remotes", 15)

if not remotes then
    environment.ADONIS_SFA_ERROR = "ReplicatedStorage.Remotes was not found. Are you in the correct game?"
    return
end

local DEFAULT_SETTINGS = {
    AutoCycle = false,
    CycleTrain = 60,
    CycleSnipes = 5,
    AutoSnipe = false,
    SilentSnipe = true,
    AutoTrain = false,
    AutoTapBoost = true,
    AutoEquipBest = true,
    AutoSellAll = false,
    AutoSellIncome = false,
    SellIncome = 1000,
    SellIncomeEvery = 60,
    SellAllEvery = 60,
    Language = "English",
    AutoBuyGun = false,
    AutoUpTarget = false,
    AutoUpFarm = false,
    AutoIndex = false,
    AutoQuest = false,
    AutoReroll = false,
    AutoCollectIndex = false,
    HideOtherPets = false,
    AutoOffline = false,
    AntiAFK = true,
    PetPopup = true,
    AutoFrostMoths = false,
    FrostMothKind = "All",
    FrostShotInterval = 1,
    AutoFrostClaim = false,
    FrostPetId = "",
    FrostRollStep = "1000 shards (x1)",
    AutoFrostRoll = false,
    AutoKaitun = false,
    KaitunGoalStage = 0,
    KaitunTrainSeconds = 60,
    KaitunShots = 5,
    KaitunSellOverflow = true,
    KaitunQuests = false,
    TargetFilter = false,
    TargetRarities = {
        "Common",
        "Uncommon",
        "Rare",
        "Epic",
        "Legendary",
        "Mythic",
        "Humanoid",
        "Secret",
        "Ancient",
        "Divine",
        "Ethereal",
        "Cosmic",
        "Eternal",
        "Infinite",
        "Mystery",
        "Scaled",
        "Event",
    },
    KaitunRarities = {
        "Common",
        "Uncommon",
        "Rare",
        "Epic",
        "Legendary",
        "Mythic",
        "Humanoid",
        "Secret",
        "Ancient",
        "Divine",
        "Ethereal",
        "Cosmic",
        "Eternal",
        "Infinite",
        "Mystery",
        "Scaled",
        "Event",
    },
    KaitunPriority = "Rarest",
    TargetNames = "",
    TargetStage = "Highest reachable",
    TargetPriority = "Rarity",
    ProtectRarePets = true,
    ProtectTier = "Mythic",
    ProtectMutations = true,
    ESPAnimals = false,
    ESPUseFilter = false,
    ESPHighlight = true,
    ESPDistance = 1500,
    ESPLimit = 40,
    ESPRefresh = 0.5,
    -- Exact rarity selections for ESP, independent from the farming filter.
    -- Empty selection intentionally means no animal labels.
    ESPRarities = {
        "Common",
        "Uncommon",
        "Rare",
        "Epic",
        "Legendary",
        "Mythic",
        "Humanoid",
        "Secret",
        "Ancient",
        "Divine",
        "Ethereal",
        "Cosmic",
        "Eternal",
        "Infinite",
        "Mystery",
        "Scaled",
        "Event",
    },
    AutoFreeChest = false,
}

local State = {
    Running = true,
    MenuKey = "RightControl",
    status = "Idle",
    pets = {},
    kills = 0,
    shots = 0,
    mode = 1,
    miss = 0,
    lastKill = os.clock(),
    readyAt = 0,
    loaded = {},
}

for key, value in pairs(DEFAULT_SETTINGS) do
    State[key] = value
end

environment.ADONIS_SFA = State -- Legacy runtime compatibility.
environment.VELORIA_HUB = State
local connections = {}

-- 2. Connections, logging, and config persistence
local function connectManaged(signal, callback)
    local ok, result = pcall(function()
        return signal:Connect(callback)
    end)

    if ok and result then
        connections[#connections + 1] = result
        return result
    end
end

local function formatInteger(value)
    return string.format("%.0f", tonumber(value) or 0)
end

local function ensureLogFolder()
    pcall(function()
        if Executor.makefolder and not (Executor.isfolder and Executor.isfolder("VeloriaHub-Logs")) then
            Executor.makefolder("VeloriaHub-Logs")
        end
    end)
end

local sessionStartedAt = os.clock()
local logEntries = {}
local logDirty = false
local logFileName = "test_v11_" .. formatInteger(os.time()) .. ".txt"

local function appendLog(message, ...)
    local formattedMessage = message
    local formatSucceeded = true

    if select("#", ...) > 0 then
        formatSucceeded, formattedMessage = pcall(string.format, message, ...)
    end

    local text = string.format(
        "[%7.2f] %s",
        os.clock() - sessionStartedAt,
        formatSucceeded and formattedMessage or tostring(message)
    )
    logEntries[#logEntries + 1] = text
    if #logEntries > Features.MaxLogEntries then
        table.remove(logEntries, 1)
    end
    logDirty = true
    -- Retain the bounded log for Save Log, without writing to the console.
end

local function saveLog()
    if not Executor.writefile then
        return false
    end

    ensureLogFolder()
    local joined = table.concat(logEntries, "\n")

    local logSaved = pcall(Executor.writefile, "VeloriaHub-Logs/" .. logFileName, joined)
        or pcall(Executor.writefile, "SFA_" .. logFileName, joined)

    if logSaved then
        logDirty = false
    end

    return logSaved
end

local function reportAction(title, content)
    if State.OnReport then
        pcall(State.OnReport, title, content)
    end
end

-- Configuration storage, selection, import/export, auto-load and auto-save
-- are supplied by VLHLIB. The script only keeps runtime feature state.
Features.StartupCheckpoint("04 - native library configuration selected")
Features.StartupCheckpoint("05 - defining game helpers")

-- 3. Player state and movement helpers
local function getPlayerAttribute(attribute)
    return localPlayer:GetAttribute(attribute)
end

local function getNumericAttribute(attributeName)
    local getAttribute = getPlayerAttribute(attributeName)
    return type(getAttribute) == "number" and getAttribute or 0
end

local function formatCompactNumber(value)
    local amount = tonumber(value) or 0
    local numberSuffixes = { "", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc" }
    local suffixIndex = 1

    while math.abs(amount) >= 1000 and suffixIndex < #numberSuffixes do
        amount = amount / 1000
        suffixIndex = suffixIndex + 1
    end

    return suffixIndex == 1 and tostring(math.floor(amount))
        or string.format("%.2f%s", amount, numberSuffixes[suffixIndex])
end

local numberMultipliers = {
    k = 1000,
    m = 1000000,
    b = 1000000000,
    t = 1000000000000,
    qa = 1000000000000000,
    qi = 1000000000000000000,
    sx = 1e+21,
    sp = 1e+24,
    oc = 1e+27,
}

local function parseCompactNumber(text2)
    local replaced = string.gsub(string.lower(tostring(text2)), "[%s,%$]", "")
    local replaced2 = string.gsub(replaced, "/s$", "")
    local numericText, numberSuffix = string.match(replaced2, "^([%d%.]+)(%a*)$")
    local parsedNumber = tonumber(numericText)

    if not parsedNumber or numberSuffix ~= "" and not numberMultipliers[numberSuffix] then
        return nil
    end

    return parsedNumber * (numberMultipliers[numberSuffix] or 1)
end

local function describePlayerStats()
    return string.format(
        "money=%s income=%s zoom=%.2f points=%s gun=%s bia=%s farm=%s stage=%s tap=%s line=%s pets=%d",
        formatCompactNumber(getNumericAttribute("Money")),
        formatCompactNumber(getNumericAttribute("PetIncome")),
        getNumericAttribute("ScopeZoom"),
        formatCompactNumber(getNumericAttribute("ScopePoints")),
        tostring(getPlayerAttribute("GunId")),
        tostring(getPlayerAttribute("AfkTargetLevel")),
        tostring(getPlayerAttribute("FarmLevel")),
        tostring(getPlayerAttribute("ReachStage")),
        tostring(getPlayerAttribute("AfkTraining")),
        tostring(getPlayerAttribute("OnScopeLine")),
        #State.pets
    )
end

local function fireRemote(remoteName, ...)
    local findFirstChild = remotes:FindFirstChild(remoteName)

    if not findFirstChild then
        appendLog("Remote not found: %s", remoteName)
        return false
    end

    local ok4, result4 = pcall(findFirstChild.FireServer, findFirstChild, ...)

    if not ok4 then
        appendLog("%s error: %s", remoteName, tostring(result4))
    end

    return ok4
end

local function waitUntil(predicate, shotWait, pollInterval)
    local now2 = os.clock()

    while State.Running and os.clock() - now2 < shotWait do
        local ok5, result5 = pcall(predicate)

        if ok5 and result5 then
            return true, os.clock() - now2
        end

        task.wait(pollInterval or 0.05)
    end

    return false
end

local function getCharacterParts()
    local character = localPlayer.Character

    local humanoid = character
    humanoid = character and character:FindFirstChildOfClass("Humanoid")

    local humanoidRootPart = character
    humanoidRootPart = character and character:FindFirstChild("HumanoidRootPart")

    if humanoid and humanoidRootPart and humanoid.Health > 0 then
        return humanoidRootPart, humanoid, character
    end
end

local function findTaggedPart(tagName)
    for _, value3 in ipairs(collectionService:GetTagged(tagName)) do
        if value3:IsA("BasePart") and value3:IsDescendantOf(workspace) then
            return value3
        end
    end
end

local function teleportCharacter(position)
    local humanoidRootPart2, _, character2 = getCharacterParts()

    if not humanoidRootPart2 then
        return false
    end

    character2:PivotTo(CFrame.new(position))
    humanoidRootPart2.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
    return true
end

local function getStandingPosition(part)
    local humanoidRootPart3, humanoid2 = getCharacterParts()

    if not humanoidRootPart3 then
        return nil
    end

    return part.Position
        + Vector3.new(0, part.Size.Y / 2 + humanoid2.HipHeight + humanoidRootPart3.Size.Y / 2, 0)
end

local function leaveTraining()
    if not getPlayerAttribute("AfkTraining") then
        return true
    end

    fireRemote("AfkLeave")
    local leftTraining = waitUntil(function()
        return not getPlayerAttribute("AfkTraining")
    end, 3)

    if not leftTraining then
        appendLog("AfkLeave: could not exit training")
    end

    return leftTraining
end

local function findPlayerGui(guiName)
    local playerGui = localPlayer:FindFirstChildOfClass("PlayerGui")
    return playerGui and playerGui:FindFirstChild(guiName)
end

-- 4. Game modules and input compatibility
local Modules = {}

local function loadGameModuleAsync(key6, findModule)
    task.spawn(function()
        local ok6, result6 = pcall(findModule)

        if not ok6 or not result6 then
            appendLog("Module %s: not found", key6)
            return
        end

        local previousThreadIdentity

        if Executor.getidentity then
            pcall(function()
                previousThreadIdentity = Executor.getidentity()
            end)
        end

        if Executor.identity then
            pcall(Executor.identity, 2)
        end

        Features.StartupCheckpoint("module require: " .. tostring(key6))
        local ok7, loadedModule = pcall(require, result6)

        if Executor.identity then
            pcall(Executor.identity, previousThreadIdentity or 8)
        end

        if ok7 and type(loadedModule) == "table" then
            Modules[key6] = loadedModule
            Features.StartupCheckpoint("module ready: " .. tostring(key6))
        else
            appendLog("Module %s: require failed: %s", key6, tostring(loadedModule))
        end
    end)
end

-- Do not require large game modules while the user is waiting for the menu.
function Features.StartGameModules()
    loadGameModuleAsync("Eggs", function()
        return replicatedStorage.Shared.Eggs
    end)
    loadGameModuleAsync("Herd", function()
        return replicatedStorage.Shared.Herd
    end)
    loadGameModuleAsync("AnimalIndex", function()
        return replicatedStorage.Shared.AnimalIndex
    end)
    loadGameModuleAsync("ShotCutscene", function()
        return localPlayer.PlayerScripts.Client.ShotCutscene
    end)
    loadGameModuleAsync("Icons", function()
        return localPlayer.PlayerScripts.Client.Icons
    end)
    loadGameModuleAsync("Scope", function()
        return localPlayer.PlayerScripts.Client.Scope
    end)

    loadGameModuleAsync("FrostConfig", function()
        return replicatedStorage.Shared.Events.FrostWeather.Config
    end)
    loadGameModuleAsync("FrostFlightPath", function()
        return replicatedStorage.Shared.Events.FrostWeather.FlightPath
    end)
    loadGameModuleAsync("FrostScopeReach", function()
        return replicatedStorage.Shared.ScopeReach
    end)

    waitUntil(function()
        return Modules.Eggs and Modules.ShotCutscene and Modules.Scope and Modules.AnimalIndex
    end, 4)
end

local function withMenuHidden(action)
    local window = State.window
    local visible = window and window.Visible

    if visible then
        window.Visible = false
    end

    local ok8 = pcall(action)

    if visible and State.menuOpen then
        window.Visible = true
    end

    return ok8
end

local function sendMouseClick(mouseX, mouseY)
    return withMenuHidden(function()
        local inputManager = virtualInputManager

        if State.window then
            task.wait()
        end

        inputManager:SendMouseButtonEvent(mouseX, mouseY, 0, true, game, 0)
        task.wait(0.05)
        inputManager:SendMouseButtonEvent(mouseX, mouseY, 0, false, game, 0)
    end)
end

local buttonActivationMethods = {
    {
        "firesignal",
        function(button)
            if not Executor.firesignal then
                return false
            end

            Executor.firesignal(button.Activated)
            return true
        end,
    },
    {
        "getconnections",
        function(button)
            if not Executor.getconnections then
                return false
            end

            local count = 0

            for _, value4 in ipairs(Executor.getconnections(button.Activated)) do
                if type(value4.Function) == "function" then
                    task.spawn(value4.Function)
                    count = count + 1
                elseif value4.Fire then
                    value4:Fire()
                    count = count + 1
                end
            end

            return count > 0
        end,
    },
    {
        "VirtualInput",
        function(button, centerClick)
            if centerClick and not (userInputService.TouchEnabled and button.Visible) then
                local viewportSize = workspace.CurrentCamera.ViewportSize
                return sendMouseClick(viewportSize.X / 2, viewportSize.Y / 2)
            end

            local getGuiInset = guiService:GetGuiInset()
            local absolutePosition = button.AbsolutePosition
            local absoluteSize = button.AbsoluteSize

            return sendMouseClick(
                absolutePosition.X + absoluteSize.X / 2 + getGuiInset.X,
                absolutePosition.Y + absoluteSize.Y / 2 + getGuiInset.Y
            )
        end,
    },
    {
        "mouse1click",
        function(_, isWorldClick)
            if not isWorldClick or not Executor.click then
                return false
            end

            return withMenuHidden(function()
                Executor.click()
            end)
        end,
    },
}

local function activateButton(button, preferredMethod, centerClick)
    for j = 0, #buttonActivationMethods - 1 do
        local methodIndex = (preferredMethod - 1 + j) % #buttonActivationMethods + 1
        local ok9, result7 = pcall(buttonActivationMethods[methodIndex][2], button, centerClick)

        if ok9 and result7 then
            return methodIndex
        end
    end
end

local caughtHerdIds = {}
local targetRetryAt = {}
-- The user's toggle is authoritative. Failed shots must not change modes.
local function getSilentSnipe()
    return State.SilentSnipe and "near" or "scope"
end

local function isCutsceneQuiet()
    return getPlayerAttribute("CutsceneQuiet") ~= nil
end

local function getScopeFacingZ(scopeZone)
    local scopeFacing = scopeZone:GetAttribute("ScopeFacing")
    return typeof(scopeFacing) == "Vector3" and scopeFacing.Z or scopeZone.CFrame.LookVector.Z
end

local function getReachableStage()
    local scopeZone2 = findTaggedPart("ScopeZone")
    local stages = workspace:FindFirstChild("Stages")

    if not scopeZone2 or not stages then
        return nil
    end

    local lowest = scopeZone2.Position.Z
        + getScopeFacingZ(scopeZone2) * (math.max(getNumericAttribute("ScopeZoom") - 1, 0) * 20 + 100)

    local reachableStages = {}
    local highest = 0

    for _, value5 in ipairs(stages:GetChildren()) do
        local startZ = value5:GetAttribute("StartZ")
        local endZ = value5:GetAttribute("EndZ")

        if type(startZ) == "number" and type(endZ) == "number" and value5:GetAttribute("Fogged") ~= true then
            reachableStages[#reachableStages + 1] = {
                name = value5.Name,
                i = tonumber(string.match(value5.Name, "^Stage(%d+)$")),
                from = math.min(startZ, endZ),
                to = math.max(startZ, endZ),
            }

            highest = math.max(highest, startZ, endZ)
        end
    end

    if highest > 0 then
        lowest = math.min(lowest, highest)
    end

    local furthestStage

    for _, value6 in ipairs(reachableStages) do
        if
            lowest - TIMING.RangeMargin > value6.from + TIMING.LaneOffset
            and (not furthestStage or value6.from > furthestStage.from)
        then
            furthestStage = value6
        end
    end

    return lowest, furthestStage
end

local function getAnimalInfo(animalName)
    local eggs = Modules.Eggs

    if not eggs then
        return 0, "?", 0
    end

    local ok10, tierOf = pcall(eggs.tierOf, animalName)

    if not ok10 then
        return 0, "?", 0
    end

    local ok11, petCash = pcall(eggs.petCash, animalName)
    return eggs.TierRank and eggs.TierRank[tierOf] or 0, tostring(tierOf), ok11 and tonumber(petCash) or 0
end

-- 5. Rarity filters and sell protection
Features.Tiers = {
    "Common",
    "Uncommon",
    "Rare",
    "Epic",
    "Legendary",
    "Mythic",
    "Humanoid",
    "Secret",
    "Ancient",
    "Divine",
    "Ethereal",
    "Cosmic",
    "Eternal",
    "Infinite",
    "Mystery",
    "Scaled",
    "Event",
}
function Features.TierRank(tier)
    for i, value in ipairs(Features.Tiers) do
        if value == tier then
            return i
        end
    end
    return 0
end
-- Canonicalize dropdown/config input: known rarities only, stable order, no duplicates.
-- VLHLIB's multi dropdown returns an array; boolean-keyed tables are accepted too.
function Features.NormalizeESPRarities(selected)
    if type(selected) ~= "table" then
        return {}
    end
    local selectedSet = {}
    for key, value in pairs(selected) do
        if type(key) == "number" and type(value) == "string" then
            selectedSet[value] = true
        elseif type(key) == "string" and value == true then
            selectedSet[key] = true
        end
    end
    local result = {}
    for _, rarity in ipairs(Features.Tiers) do
        if selectedSet[rarity] then
            result[#result + 1] = rarity
        end
    end
    return result
end
function Features.ESPRarityAllowed(animalName)
    local _, rarity = getAnimalInfo(animalName)
    for _, selected in ipairs(State.ESPRarities) do
        if selected == rarity then
            return true
        end
    end
    return false
end

function Features.NameMatches(name)
    local text = tostring(State.TargetNames or "")
    if text:match("^%s*$") then
        return true
    end
    name = string.lower(tostring(name))
    for word in text:gmatch("[^,;]+") do
        local token = word:match("^%s*(.-)%s*$"):lower()
        if token ~= "" and name:find(token, 1, true) then
            return true
        end
    end
    return false
end
function Features.RaritySelected(selected, animalName)
    local _, rarity = getAnimalInfo(animalName)
    for _, value in ipairs(Features.NormalizeESPRarities(selected)) do
        if value == rarity then
            return true
        end
    end
    return false
end
function Features.ActiveTargetPriority()
    if State.AutoKaitun then
        return State.KaitunPriority
    end
    if State.TargetFilter then
        return State.TargetPriority
    end
    return nil
end
function Features.TargetAllowed(name, position)
    if State.AutoKaitun and not Features.RaritySelected(State.KaitunRarities, name) then
        return false
    end
    if not State.TargetFilter then
        return true
    end
    if not Features.RaritySelected(State.TargetRarities, name) then
        return false
    end
    if not Features.NameMatches(name) then
        return false
    end
    -- Stage-specific selection still passes through the existing range checks.
    local wanted = tonumber(State.TargetStage)
    if wanted and position then
        local stages = workspace:FindFirstChild("Stages")
        for _, stage in ipairs(stages and stages:GetChildren() or {}) do
            if tonumber(stage:GetAttribute("StageIndex")) == wanted then
                local first, last = stage:GetAttribute("StartZ"), stage:GetAttribute("EndZ")
                return type(first) == "number"
                    and type(last) == "number"
                    and position.Z >= first
                    and position.Z < last
            end
        end
        return false
    end
    return true
end
function Features.SellAllowed(pet)
    if State.AutoFrostRoll and tostring(pet.Id) == tostring(State.FrostPetId) then
        return false -- Do not sell the pet selected for event mutation rolls.
    end
    if pet.Equipped or pet.NoSell then
        return false
    end
    if State.ProtectMutations and pet.Mutation and pet.Mutation ~= "" and pet.Mutation ~= "None" then
        return false
    end
    if State.ProtectRarePets then
        local _, tier = getAnimalInfo(tostring(pet.Animal or pet.Name or ""))
        -- Unknown rarity is protected, never assumed common.
        if tier == "?" or Features.TierRank(tier) == 0 then
            return false
        end
        if Features.TierRank(tier) >= Features.TierRank(State.ProtectTier) then
            return false
        end
    end
    return true
end

local cachedQuestJson
local cachedQuestData

-- 6. Quests, index collection, and stage discovery
local function getDailyQuests()
    local dailyQuests = getPlayerAttribute("DailyQuests")

    if type(dailyQuests) ~= "string" or dailyQuests == "" then
        return nil
    end

    if dailyQuests ~= cachedQuestJson then
        cachedQuestData = nil
        cachedQuestJson = dailyQuests
        local ok12, result8 = pcall(function()
            return httpService:JSONDecode(dailyQuests)
        end)

        if ok12 and type(result8) == "table" and type(result8.Slots) == "table" then
            cachedQuestData = result8
        end

        appendLog("Quest: %s", string.sub(dailyQuests, 1, 900))
    end

    return cachedQuestData
end

local function isQuestComplete(quest)
    return (tonumber(quest.Got) or 0) >= (tonumber(quest.Goal) or math.huge)
end

local function getLoadedStages()
    local stages2 = workspace:FindFirstChild("Stages")
    local loadedStages = {}
    local iterateStages = ipairs

    for _, stageModel in iterateStages(stages2 and stages2:GetChildren() or {}) do
        local startZ2 = stageModel:GetAttribute("StartZ")
        local endZ2 = stageModel:GetAttribute("EndZ")

        if type(startZ2) == "number" and type(endZ2) == "number" then
            loadedStages[#loadedStages + 1] = {
                name = stageModel:GetAttribute("StageName"),
                i = tonumber(stageModel:GetAttribute("StageIndex")) or 0,
                from = startZ2,
                to = endZ2,
            }
        end
    end

    return loadedStages
end

local function matchesQuestTarget(all, key7, z)
    if all.Id == "Target" then
        return key7 == all.Animal
    elseif all.Id == "Index" then
        if not all.names[key7] then
            return false
        end

        local any = all.any or all.mystery[key7] or z >= all.stage.from and z < all.stage.to
        return any
    elseif all.Id == "Kinds" then
        local iterateSeenKinds = ipairs

        for _, seenKindName in iterateSeenKinds(type(all.Seen) == "table" and all.Seen or {}) do
            if seenKindName == key7 then
                return false
            end
        end

        local i2
        local i3

        for _, value7 in ipairs(getLoadedStages()) do
            if value7.name == all.Stage then
                i2 = value7.i
            end

            if z >= value7.from and z < value7.to then
                i3 = value7.i
            end
        end

        return i2 ~= nil and i3 ~= nil and i3 >= i2
    end

    if all.Id == "Tier" then
        local eggs2 = Modules.Eggs

        local tierRank = eggs2
        tierRank = eggs2 and eggs2.TierRank and eggs2.TierRank[all.Tier]

        return tierRank ~= nil and getAnimalInfo(key7) >= tierRank
    end

    return true
end

local targetedQuestTypes = { Target = 1, Kinds = 2, Tier = 3 }

local questPriorities = {
    Target = 1,
    Kinds = 2,
    Tier = 3,
    Train = 4,
    Snipe = 5,
    Silver = 5,
    Gold = 5,
    Large = 5,
    Huge = 5,
    BigMutated = 5,
}

local function selectDailyQuest(trainingOnly)
    local autoQuest = State.AutoQuest and getNumericAttribute("ReachStage") >= 5 and getDailyQuests()

    if not autoQuest then
        return nil
    end

    local selectedQuest
    local selectedQuestPriority

    for _, value8 in pairs(autoQuest.Slots) do
        local candidateQuestPriority = type(value8) == "table"
            and not isQuestComplete(value8)
            and (not trainingOnly or value8.Id == "Train")
            and questPriorities[value8.Id]

        if
            candidateQuestPriority
            and (not selectedQuestPriority or candidateQuestPriority < selectedQuestPriority)
        then
            selectedQuestPriority = candidateQuestPriority
            selectedQuest = value8
        end
    end

    return selectedQuest
end

local indexRetryAt = {}
local completedIndexNames = {}
local cachedIndexTarget
local indexLastScannedAt
local indexLastUnlockedJson
local indexLastReachEdge

local function getMissingIndexTarget()
    local animalIndex = Modules.AnimalIndex

    if not State.AutoCollectIndex or not animalIndex then
        return nil
    end

    local lowest2 = getReachableStage()
    local unlockedAnimalsJson = tostring(getPlayerAttribute(animalIndex.Attribute or "UnlockedAnimals") or "")
    local lastIndexScan = indexLastScannedAt
    local canReuseIndexCache = lastIndexScan

    if lastIndexScan then
        local indexCacheFresh = unlockedAnimalsJson == indexLastUnlockedJson
            and lowest2 == indexLastReachEdge
            and os.clock() - indexLastScannedAt < 5
        canReuseIndexCache = indexCacheFresh
    end

    if canReuseIndexCache then
        return cachedIndexTarget
    end

    local now3 = os.clock()
    cachedIndexTarget = nil
    indexLastReachEdge = lowest2
    indexLastUnlockedJson = unlockedAnimalsJson
    indexLastScannedAt = now3

    if not lowest2 then
        return nil
    end

    local seen3 = {}

    for match in string.gmatch(unlockedAnimalsJson, "[^,]+") do
        seen3[match] = true
    end

    local stageByName = {}

    for _, value9 in ipairs(getLoadedStages()) do
        if value9.name then
            stageByName[value9.name] = value9
        end
    end

    local ok13, stages3 = pcall(animalIndex.stages)

    if not ok13 or type(stages3) ~= "table" then
        if not State.indexErr then
            State.indexErr = true
            appendLog("Collect Index: could not read the list (%s)", tostring(stages3))
        end

        return nil
    end

    local missingCount = 0
    local nextIndexTarget
    local mystery = {}
    local names = {}

    for _, value10 in pairs(stages3) do
        local indexStage = stageByName[value10.Name]
        local isMysteryTier = value10.Name == (animalIndex.MysteryTier or "Mystery")

        local indexStageReachable = type(value10.Animals) == "table"
            and (
                isMysteryTier
                or indexStage and lowest2 - TIMING.RangeMargin > indexStage.from + TIMING.LaneOffset
            )

        if indexStageReachable then
            local count2 = 0

            for _, value11 in pairs(value10.Animals) do
                local name = value11.name

                if name and not seen3[name] and not completedIndexNames[name] then
                    names[name] = true

                    if isMysteryTier then
                        mystery[name] = true
                    end

                    count2 = count2 + 1
                end
            end

            if not isMysteryTier and count2 > 0 then
                if not nextIndexTarget or indexStage.i < nextIndexTarget.i then
                    missingCount = count2
                    nextIndexTarget = indexStage
                end
            end
        end
    end

    if nextIndexTarget then
        cachedIndexTarget = {
            Id = "Index",
            stage = nextIndexTarget,
            names = names,
            mystery = mystery,
            left = missingCount,
            all = { Id = "Index", any = true, names = names, mystery = mystery },
        }

        if State.indexStage ~= nextIndexTarget.i or State.indexLeft ~= missingCount then
            local i4 = nextIndexTarget.i

            State.indexLeft = missingCount
            State.indexStage = i4

            local missingAnimalNames = {}

            for _, value12 in pairs(stages3) do
                if value12.Name == nextIndexTarget.name then
                    for _, value13 in pairs(value12.Animals) do
                        if names[value13.name] then
                            missingAnimalNames[#missingAnimalNames + 1] = value13.name
                        end
                    end
                end
            end

            local nameSeparator = ", "

            State.indexNames = table.concat(missingAnimalNames, nameSeparator)
            State.indexWaitLog = nil
            State.indexWait = nil

            appendLog(
                "Collect Index: stage %s is missing %d animals: %s",
                tostring(nextIndexTarget.name),
                missingCount,
                table.concat(missingAnimalNames, ", ")
            )
        end
    elseif State.indexStage then
        State.indexLeft = nil
        State.indexStage = nil
        appendLog("Collect Index: all reachable stages complete (edge=%.0f)", lowest2)
    end

    return cachedIndexTarget
end

local function invalidateCaughtIndexCache(key8)
    if not State.AutoCollectIndex then
        return
    end

    indexRetryAt[key8] = (indexRetryAt[key8] or 0) + 1

    task.spawn(function()
        task.wait(4)
        local unlockedAnimalsList = "," .. tostring(getPlayerAttribute("UnlockedAnimals") or "") .. ","
        local isAnimalUnlocked = string.find(unlockedAnimalsList, "," .. key8 .. ",", 1, true)

        if isAnimalUnlocked then
            indexRetryAt[key8] = nil
        elseif indexRetryAt[key8] and indexRetryAt[key8] >= 2 then
            completedIndexNames[key8] = true
            indexLastScannedAt = nil
            appendLog("Collect Index: caught %s twice without index progress; skipping", key8)
        end
    end)
end

local function processDailyQuestRewards()
    local questData = getDailyQuests()

    if not questData or getNumericAttribute("ReachStage") < 5 then
        return
    end

    local count3 = 0

    for _, value14 in pairs(questData.Slots) do
        if type(value14) == "table" and isQuestComplete(value14) then
            count3 = count3 + 1
        end
    end

    local claimedQuestCount = tonumber(questData.Claimed) or 0

    if claimedQuestCount < count3 then
        fireRemote("Bounty", "Reward", claimedQuestCount + 1)

        local questClaimConfirmed = waitUntil(function()
            local updatedQuests = getDailyQuests()
            return updatedQuests and (tonumber(updatedQuests.Claimed) or 0) > claimedQuestCount
        end, 3)

        appendLog(
            "Claim quest reward %d: %s",
            claimedQuestCount + 1,
            questClaimConfirmed and "OK" or "UNCHANGED"
        )

        if questClaimConfirmed then
            reportAction("Daily Quest", "reward " .. claimedQuestCount + 1 .. " claimed")
        end

        return questClaimConfirmed
    end

    local rerollRequested

    if State.AutoReroll and questData.FreeRoll == true then
        for _, value15 in ipairs({ "Gold", "Huge", "Large", "BigMutated", "Silver" }) do
            for key9, value16 in pairs(questData.Slots) do
                if
                    type(value16) == "table"
                    and value16.Id == value15
                    and (tonumber(value16.Got) or 0) == 0
                then
                    rerollRequested = cachedQuestJson
                    fireRemote("Bounty", "Reroll", tonumber(key9))

                    local rerollConfirmed = waitUntil(function()
                        getDailyQuests()
                        return cachedQuestJson ~= rerollRequested
                    end, 3)

                    appendLog("Reroll quest %s: %s", value15, rerollConfirmed and "OK" or "UNCHANGED")
                    return rerollConfirmed
                end
            end
        end
    end

    return true
end

local function getRecentWantedStage()
    local reachEdge, want = getReachableStage()

    if State.want and os.clock() - State.wantAt < 2 then
        want = State.want
    end

    return reachEdge, want
end

local herdEntries = {}

local function cacheHerdEntry(entry)
    if type(entry) == "table" and entry.Id and entry.Stage and entry.T0 and not caughtHerdIds[entry.Id] then
        herdEntries[entry.Id] = entry
    end
end

local function getHerdPosition(entry)
    local world = workspace
    local ok14, pose = pcall(Modules.Herd.pose, entry, world:GetServerTimeNow())
    return ok14 and pose and pose.Position or nil
end

local function getWatchedStageIds(reachEdge)
    local stageIdsToWatch = {}
    local seen4 = {}

    local function addWatchedStage(key10)
        if key10 and not seen4[key10] and #stageIdsToWatch < 6 then
            seen4[key10] = true
            stageIdsToWatch[#stageIdsToWatch + 1] = key10
        end
    end

    local loadedStages = getLoadedStages()

    local function findStageIndexAtZ(worldZ)
        for _, value17 in ipairs(loadedStages) do
            if worldZ >= value17.from and worldZ < value17.to then
                return value17.i
            end
        end
    end

    addWatchedStage(findStageIndexAtZ(reachEdge - 0.01))
    addWatchedStage(findStageIndexAtZ(reachEdge - 100))

    local currentCamera = workspace.CurrentCamera
    local z2 = currentCamera and currentCamera.CFrame.Position.Z or 24
    local nearbyStageDistances = {}

    for _, value18 in ipairs(loadedStages) do
        local stageCenterOffset = (value18.from + value18.to) / 2 - z2

        if stageCenterOffset > -120 and stageCenterOffset < 450 then
            nearbyStageDistances[#nearbyStageDistances + 1] = { value18.i, math.abs(stageCenterOffset) }
        end
    end

    table.sort(nearbyStageDistances, function(leftStage, rightStage)
        return leftStage[2] < rightStage[2]
    end)

    for _, value19 in ipairs(nearbyStageDistances) do
        addWatchedStage(value19[1])
    end

    return stageIdsToWatch
end

local function hasRenderedHerdInStage(stage)
    local herdView = workspace:FindFirstChild("HerdView")
    local iterateHerdModels = ipairs

    for _, herdModel in iterateHerdModels(herdView and herdView:GetChildren() or {}) do
        if herdModel:GetAttribute("HerdId") then
            local ok15, result9 = pcall(function()
                return herdModel:GetPivot().Position
            end)

            if ok15 and result9.Z >= stage.from and result9.Z < stage.to then
                return true
            end
        end
    end

    return false
end

-- 7. Target selection and shooting
local function selectBestTarget(all2, searchAllStages)
    if State.AutoKaitun or (State.TargetFilter and State.TargetStage ~= "Highest reachable") then
        searchAllStages = true
    end
    local herdView2 = workspace:FindFirstChild("HerdView")
    local reachEdge, reachableStage = getReachableStage()

    if not herdView2 or not reachEdge then
        return nil, "no herd"
    end

    local count4 = 0
    local seen5 = {}
    local count5 = 0
    local bestTarget
    local searchStages = searchAllStages and getLoadedStages() or {}

    local function considerTarget(herdId, name2, position, model, entry2)
        local matchesStage = false
        local i5 = 0

        if all2 then
            matchesStage = matchesQuestTarget(all2, name2, position.Z)
        elseif searchAllStages then
            for _, value20 in ipairs(searchStages) do
                if position.Z >= value20.from and position.Z < value20.to then
                    i5 = value20.i
                    matchesStage = true
                end
            end
        else
            matchesStage = reachableStage ~= nil
                and position.Z >= reachableStage.from
                and position.Z < reachableStage.to
        end

        local outsideShootingBounds = not matchesStage
            or math.abs(position.X) > TIMING.EdgeX
            or position.Z >= reachEdge - TIMING.RangeMargin

        if outsideShootingBounds then
            return
        end

        if not Features.TargetAllowed(name2, position) then
            return
        end
        local rarityRank, tier, cash = getAnimalInfo(name2)
        local isBetterTarget = not bestTarget or i5 > bestTarget.map

        if bestTarget and i5 == bestTarget.map then
            isBetterTarget = rarityRank > bestTarget.rank
                or rarityRank == bestTarget.rank and cash > bestTarget.cash
        end

        local priority = Features.ActiveTargetPriority()
        if priority and bestTarget then
            if priority == "Income" then
                isBetterTarget = cash > bestTarget.cash
                    or cash == bestTarget.cash and rarityRank > bestTarget.rank
            elseif priority == "Nearest" then
                local root = getCharacterParts()
                if root then
                    isBetterTarget = (position - root.Position).Magnitude
                        < (bestTarget.pos - root.Position).Magnitude
                end
            else
                isBetterTarget = rarityRank > bestTarget.rank
                    or rarityRank == bestTarget.rank and cash > bestTarget.cash
            end
        end
        if isBetterTarget then
            bestTarget = {
                id = herdId,
                model = model,
                entry = entry2,
                name = name2,
                rank = rarityRank,
                tier = tier,
                cash = cash,
                pos = position,
                map = i5,
            }
        end
    end

    for _, value21 in ipairs(herdView2:GetChildren()) do
        local herdId2 = value21:GetAttribute("HerdId")

        if herdId2 then
            seen5[herdId2] = true

            if not caughtHerdIds[herdId2] and (targetRetryAt[herdId2] or 0) <= os.clock() then
                local ok16, result10 = pcall(function()
                    return value21:GetPivot().Position
                end)

                if ok16 then
                    count4 = count4 + 1
                    considerTarget(herdId2, value21.Name, result10, value21)
                end
            end
        end
    end

    if Modules.Herd and getSilentSnipe() ~= "scope" then
        for key11, value22 in pairs(herdEntries) do
            if
                not seen5[key11]
                and not caughtHerdIds[key11]
                and (targetRetryAt[key11] or 0) <= os.clock()
            then
                local position = getHerdPosition(value22)

                if position then
                    count5 = count5 + 1
                    local stringifyName = tostring
                    considerTarget(key11, stringifyName(value22.Name), position, nil, value22)
                end
            end
        end
    end

    local selectedTarget = bestTarget
    local format = string.format
    local diagnosticReachEdge = reachEdge
    return selectedTarget,
        format(
            "seen %d+%d, edge=%.0f, map=%s",
            count4,
            count5,
            diagnosticReachEdge,
            reachableStage and reachableStage.name or "?"
        )
end

local function isHuntOpen()
    local hunt = findPlayerGui("Hunt")
    return hunt ~= nil and hunt.Enabled == true
end

local function exitScope(keepScopeActive)
    if not isHuntOpen() then
        return
    end

    if Modules.Scope then
        pcall(Modules.Scope.exit)
    end

    if waitUntil(function()
        return not isHuntOpen()
    end, 0.3) or keepScopeActive then
        return
    end

    local scopeZone3 = findTaggedPart("ScopeZone")
    local scopeStandingPosition = scopeZone3 and getStandingPosition(scopeZone3)

    if scopeStandingPosition then
        teleportCharacter(scopeStandingPosition - Vector3.new(0, 0, 20 * getScopeFacingZ(scopeZone3)))
        local leftScopeLine = waitUntil(function()
            return not isHuntOpen()
        end, 1.5)

        if not State.leashLog then
            State.leashLog = true
            appendLog("Exit scope by leaving the line: %s", leftScopeLine and "OK" or "NO")
        end
    end
end

local function ensureGunEquipped()
    if getPlayerAttribute("HeldPet") or getPlayerAttribute("HeldEgg") then
        fireRemote("EggAction", "Hold", nil)

        waitUntil(function()
            return not getPlayerAttribute("HeldPet") and not getPlayerAttribute("HeldEgg")
        end, 2)
    end

    local _, humanoid3, character3 = getCharacterParts()

    if not character3 then
        return false
    end

    local function isGunTool(instance)
        local tool = instance:IsA("Tool")
        local hasGunId = tool

        if tool then
            local gunAttributeName = "GunId"
            hasGunId = instance:GetAttribute(gunAttributeName) ~= nil
        end

        return hasGunId
    end

    for _, value23 in ipairs(character3:GetChildren()) do
        if isGunTool(value23) then
            return true
        end
    end

    local backpack = localPlayer:FindFirstChild("Backpack")
    local iterateBackpackTools = ipairs

    for _, backpackTool in iterateBackpackTools(backpack and backpack:GetChildren() or {}) do
        if isGunTool(backpackTool) then
            pcall(function()
                humanoid3:EquipTool(backpackTool)
            end)
            return true
        end
    end

    return false
end

local function getPositionBehindScope(scopeZone4)
    local scopeHalfDepth = math.abs(scopeZone4.CFrame.LookVector.Z) * scopeZone4.Size.Z / 2
        + math.abs(scopeZone4.CFrame.RightVector.Z) * scopeZone4.Size.X / 2

    local standingPosition = getStandingPosition(scopeZone4)
    return standingPosition
        and standingPosition - Vector3.new(0, 0, getScopeFacingZ(scopeZone4) * (scopeHalfDepth + 3))
end

local function enterScope()
    if not State.Running or State.SilentSnipe then
        return false
    end
    if isHuntOpen() and not isCutsceneQuiet() then
        return true
    end
    local zone = findTaggedPart("ScopeZone")
    if not zone then
        return false
    end
    for _ = 1, 3 do
        if not State.Running or State.SilentSnipe then
            return false
        end
        local position = getStandingPosition(zone)
        if position then
            if getPlayerAttribute("OnScopeLine") then
                teleportCharacter(position - Vector3.new(0, 0, 20 * getScopeFacingZ(zone)))
                waitUntil(function()
                    return not State.Running or State.SilentSnipe or getPlayerAttribute("OnScopeLine") ~= true
                end, 2)
                task.wait(0.3)
            end
            -- Recheck after every yield: a config or UI toggle may have enabled silent.
            if not State.Running or State.SilentSnipe then
                return false
            end
            teleportCharacter(position)
            waitUntil(function()
                return not State.Running or State.SilentSnipe or (isHuntOpen() and not isCutsceneQuiet())
            end, 12)
            if not State.Running or State.SilentSnipe then
                if State.SilentSnipe and isHuntOpen() then
                    exitScope()
                end
                return false
            end
            if isHuntOpen() and not isCutsceneQuiet() then
                task.wait(0.1)
                if not State.Running or State.SilentSnipe then
                    if State.SilentSnipe and isHuntOpen() then
                        exitScope()
                    end
                    return false
                end
                return isHuntOpen()
            end
        else
            task.wait(1)
        end
    end
    return false
end

local function prepareShootingPosition()
    if not State.Running or not leaveTraining() then
        return false
    end
    local zone = findTaggedPart("ScopeZone")
    local root = getCharacterParts()
    if not zone or not root then
        return false
    end
    if not ensureGunEquipped() and not State.noGun then
        State.noGun = true
        appendLog("No Tool with GunId found in character or Backpack")
    end
    if not State.Running then
        return false
    end
    if State.SilentSnipe then
        -- Never call enterScope in silent mode, not even for line registration.
        local behind = getPositionBehindScope(zone)
        if not behind then
            return false
        end
        if isHuntOpen() then
            exitScope()
        end
        if not State.Running or not State.SilentSnipe then
            return false
        end
        root = getCharacterParts()
        if not root then
            return false
        end
        if getPlayerAttribute("OnScopeLine") or (root.Position - behind).Magnitude > 2.5 then
            if not teleportCharacter(behind) then
                return false
            end
            task.wait(0.35)
        end
        if not State.Running or not State.SilentSnipe then
            return false
        end
        if isHuntOpen() then
            exitScope()
            return false -- Do not shoot until the unexpected scope is closed.
        end
        State.onLine = false
        return getPlayerAttribute("OnScopeLine") ~= true
    end
    return enterScope()
end

local sizeLockDurations =
    { { 1, 1.97 }, { 2, 3.75 }, { 3, 5.88 }, { 5, 7.89 }, { 10, 10.21 }, { 20, 12.45 }, { 30, 14.79 } }

local function estimateKillLock(scale, mutation, isMystery, bonusDrops, hasSpecialReveal, skipReveal)
    if isMystery then
        return 4
    end

    local extraRewardCount = type(bonusDrops) == "table" and #bonusDrops or 0
    local specialRevealSeconds = hasSpecialReveal and 2.4

    local baseRevealSeconds = specialRevealSeconds
    baseRevealSeconds = specialRevealSeconds
        or extraRewardCount >= 1 and 1.97 + 0.2 * extraRewardCount
        or 1.01

    local sizeRevealSeconds = 0
    local sizeTierIndex = 0

    for index, value24 in ipairs(sizeLockDurations) do
        if value24[1] <= (tonumber(scale) or 1) + 0.001 then
            sizeTierIndex = index
            sizeRevealSeconds = value24[2]
        end
    end

    local skipSizeReveal = skipReveal or mutation == "Rainbow" or mutation == "Ruby" and sizeTierIndex >= 4

    if skipSizeReveal then
        sizeRevealSeconds = 0
    end

    return math.min(12, math.max(4, 5.11 + baseRevealSeconds + sizeRevealSeconds - 1.5))
end

local id

local function getTargetHitPosition(model2)
    local hitbox = model2:FindFirstChild("Hitbox")
    return hitbox and hitbox.Position or model2:GetPivot().Position
end

local function isAimOnSelectedHerd()
    local currentCamera2 = workspace.CurrentCamera
    local herdView3 = workspace:FindFirstChild("HerdView")

    if not herdView3 then
        return false
    end

    local raycastParams = RaycastParams.new()
    raycastParams.FilterType = Enum.RaycastFilterType.Include
    raycastParams.FilterDescendantsInstances = { herdView3 }

    local raycast = workspace:Raycast(
        currentCamera2.CFrame.Position,
        currentCamera2.CFrame.LookVector * 4000,
        raycastParams
    )

    local model3 = raycast
    model3 = raycast and raycast.Instance:FindFirstAncestorWhichIsA("Model")

    while true do
        local needsAncestorSearch = model3

        if model3 then
            local herdAttributeName = "HerdId"
            needsAncestorSearch = model3:GetAttribute(herdAttributeName) == nil
        end

        if needsAncestorSearch then
            model3 = model3:FindFirstAncestorWhichIsA("Model")
        else
            break
        end
    end

    return model3 ~= nil and model3:GetAttribute("HerdId") == id
end

local function shootThroughHuntButton(target)
    if not State.Running or State.SilentSnipe or not isHuntOpen() then
        return false
    end
    id = target.id

    local function isTargetReadyToShoot()
        return caughtHerdIds[target.id] or isAimOnSelectedHerd()
    end

    if not waitUntil(isTargetReadyToShoot, 0.5, 0.02) then
        targetRetryAt[target.id] = os.clock() + 0.8
        appendLog("Aim missed %s Z=%.0f, scope=%s", target.name, target.pos.Z, tostring(isHuntOpen()))
        return false
    end

    local hunt2 = findPlayerGui("Hunt")

    local findFirstChild2 = hunt2
    findFirstChild2 = hunt2 and hunt2:FindFirstChild("Fire", true)

    if not findFirstChild2 then
        return false
    end

    State.press = State.press or 1
    if not State.Running or State.SilentSnipe or not isHuntOpen() then
        return false
    end
    State.shots = State.shots + 1

    local press = caughtHerdIds[target.id] and State.press
        or activateButton(findFirstChild2, State.press, true)

    local shotConfirmed = press
    shotConfirmed = press and waitUntil(function()
        return caughtHerdIds[target.id]
    end, 0.6, 0.02)

    local now4

    if shotConfirmed then
        State.pressMiss = 0
        State.press = press

        waitUntil(isCutsceneQuiet, 1)
        now4 = os.clock()

        local cutsceneFinished, cutsceneSeconds = waitUntil(function()
            if isCutsceneQuiet() or isHuntOpen() then
                now4 = os.clock()
            end

            return os.clock() - now4 > 0.6 and getPlayerAttribute("HeldPet") ~= nil or os.clock() - now4 > 2.5
        end, 60)

        appendLog("Cutscene and return to farm: %.1fs", cutsceneFinished and cutsceneSeconds or -1)
    elseif not press or os.clock() - State.lastKill > TIMING.MaxLock then
        State.pressMiss = (State.pressMiss or 0) + 1

        if State.pressMiss % 3 == 0 then
            local shotState = State
            shotState.press = (press or State.press) % #buttonActivationMethods + 1
        end
    end

    return shotConfirmed
end

local function shootThroughRemote(target)
    State.shots = State.shots + 1

    fireRemote(
        "ShotFx",
        target.model and getTargetHitPosition(target.model)
            or (getHerdPosition(target.entry) or target.pos) + Vector3.new(0, 2, 0)
    )

    fireRemote("HerdShoot", target.id)

    return (waitUntil(function()
        return caughtHerdIds[target.id]
    end, TIMING.ShotWait, 0.02))
end

local function isBagFull()
    return State.bagCap ~= nil and #State.pets >= State.bagCap
end

local function runSnipingStep(questTarget)
    State.wantAt = os.clock()
    State.want = nil

    if questTarget and questTarget.Id == "Index" then
        State.want = questTarget.stage
    elseif questTarget and questTarget.Id == "Target" then
        for _, value25 in ipairs(getLoadedStages()) do
            if value25.name == questTarget.Stage then
                State.want = value25
            end
        end
    end

    State.sniping = os.clock()

    if isBagFull() then
        State.status = "Bag full"
        task.wait(0.5)
        return
    end

    local lockRemaining = State.readyAt - os.clock()

    if getSilentSnipe() == "scope" and not isHuntOpen() and lockRemaining > TIMING.ScopeEarly then
        State.status = string.format("Reload %.0fs", math.ceil(lockRemaining))
        task.wait(0.1)
        return
    end

    if not prepareShootingPosition() then
        State.status = "Going to line"
        task.wait(0.5)
        return
    end

    local retryRemaining = State.readyAt - os.clock()

    if retryRemaining > 0 then
        State.status = string.format("Reload %.0fs", math.ceil(retryRemaining))

        if getSilentSnipe() == "scope" then
            local earlyCandidate = selectBestTarget(questTarget)
                or not (questTarget and questTarget.Id == "Index") and selectBestTarget()
                or nil
            id = earlyCandidate and earlyCandidate.id
        end

        task.wait(math.min(retryRemaining, 0.1))
        return
    end

    local shootingTarget, targetDiagnostics = selectBestTarget(questTarget)

    if questTarget and not shootingTarget then
        local aimState = State
        aimState.questSince = State.questSince or os.clock()

        if os.clock() - State.questSince >= TIMING.QuestWait then
            if questTarget.Id == "Index" then
                shootingTarget = selectBestTarget(questTarget.all)
            else
                shootingTarget = selectBestTarget() or selectBestTarget(nil, true)
            end
        end
    end

    local hasValidTarget = shootingTarget
        and not (questTarget and questTarget.Id == "Index" and shootingTarget.map == nil)

    if hasValidTarget then
        State.questSince = nil
    end

    if shootingTarget and not questTarget then
        State.noneSince = nil
    end

    if not shootingTarget and not questTarget then
        local shotAttemptState = State
        shotAttemptState.noneSince = State.noneSince or os.clock()

        if os.clock() - State.noneSince >= TIMING.LowerWait then
            shootingTarget = selectBestTarget(nil, true)

            if shootingTarget and os.clock() - (State.lowAt or -99) > 60 then
                State.lowAt = os.clock()
                appendLog(
                    "No animals in the furthest stage (%s): fallback target Z=%.0f",
                    targetDiagnostics,
                    shootingTarget.pos.Z
                )
            end
        end
    end

    if not shootingTarget then
        local missState = State

        missState.status = questTarget
                and (questTarget.Id == "Index" and "Index " .. tostring(questTarget.stage.name) or "Wait quest animal")
            or "Waiting target"

        if not (questTarget and questTarget.Id == "Index") and os.clock() - (State.whyAt or -99) > 15 then
            State.whyAt = os.clock()
            appendLog("No target available: %s", targetDiagnostics)
        end

        task.wait(0.1)
        return
    end

    local modeState = State
    modeState.status = (questTarget and (questTarget.Id == "Index" and "Index " or "Quest ") or "Snipe ")
        .. shootingTarget.name

    local silentSnipe2 = getSilentSnipe()
    local now5 = os.clock()
    local lastKill = State.lastKill
    local secondsSinceKill = now5 - lastKill
    local retryConfirmed

    if silentSnipe2 == "scope" then
        retryConfirmed = shootThroughHuntButton(shootingTarget)
    else
        retryConfirmed = shootThroughRemote(shootingTarget)
    end

    if retryConfirmed then
        State.fullMiss = 0
        State.miss = 0

        if State.bagCap and #State.pets >= State.bagCap then
            appendLog("Caught an animal with %d pets in the bag; bag is not full", #State.pets)
            State.bagCap = nil
        end

        local retryCandidates = { selectBestTarget() }

        appendLog(
            "SHOT OK [%s] %s [%s] cash=%s Z=%.0f | %.2fs since last kill | %s",
            silentSnipe2,
            shootingTarget.name,
            shootingTarget.tier,
            formatCompactNumber(shootingTarget.cash),
            shootingTarget.pos.Z,
            secondsSinceKill,
            retryCandidates[2]
        )

        State.sniped = (State.sniped or 0) + 1
        return
    end

    if silentSnipe2 ~= "scope" then
        if secondsSinceKill > TIMING.MaxLock then
            targetRetryAt[shootingTarget.id] = os.clock() + 0.8

            if #State.pets >= TIMING.BagProbe then
                State.fullMiss = (State.fullMiss or 0) + 1

                appendLog(
                    "No response [%s] %s, bag %d pets (%d/%d)",
                    silentSnipe2,
                    shootingTarget.name,
                    #State.pets,
                    State.fullMiss,
                    TIMING.FullMisses
                )

                if State.fullMiss >= TIMING.FullMisses then
                    State.bagCap = #State.pets
                    State.fullMiss = 0
                    appendLog("Treating bag as full at %d pets", State.bagCap)
                end

                task.wait(0.3)
                return
            end

            State.miss = State.miss + 1

            appendLog(
                "No response [%s] %s Z=%.0f X=%.0f, %.1fs since kill (%d/%d)",
                silentSnipe2,
                shootingTarget.name,
                shootingTarget.pos.Z,
                shootingTarget.pos.X,
                secondsSinceKill,
                State.miss,
                TIMING.ModeMisses
            )

            if State.miss >= TIMING.ModeMisses then
                targetRetryAt = {}

                State.onLine = false
                State.miss = 0
                -- Retry remotely from the safe position; never open scope as fallback.
                State.mode = 1
                appendLog("Silent shot unconfirmed; retrying without opening scope.")
            end
        end

        task.wait(math.max(TIMING.RetryGap - TIMING.ShotWait, 0.05))
    end
end

-- 8. Training and affordable upgrades
local function runTrainingStep()
    if getPlayerAttribute("AfkTraining") then
        State.status = "Training"
        task.wait(0.2)
        return
    end

    State.status = "Going to target"
    State.onLine = false

    exitScope()
    local afkStations = workspace:FindFirstChild("AfkStations")

    local findFirstChild3 = afkStations
    findFirstChild3 = afkStations and afkStations:FindFirstChild(formatInteger(localPlayer.UserId))

    local zone = findFirstChild3
    zone = findFirstChild3 and findFirstChild3:FindFirstChild("Zone")

    local humanoidRootPart6, humanoid4 = getCharacterParts()

    if zone and humanoidRootPart6 then
        teleportCharacter(
            zone:GetPivot().Position + Vector3.new(0, humanoid4.HipHeight + humanoidRootPart6.Size.Y / 2, 0)
        )

        local trainingEntered = waitUntil(function()
            return getPlayerAttribute("AfkTraining")
        end, 4)

        if not trainingEntered then
            local scopeZone7 = findTaggedPart("ScopeZone")
            local resetTrainingPosition = scopeZone7 and getPositionBehindScope(scopeZone7)

            if resetTrainingPosition then
                teleportCharacter(resetTrainingPosition)
                task.wait(0.7)

                teleportCharacter(
                    zone:GetPivot().Position
                        + Vector3.new(0, humanoid4.HipHeight + humanoidRootPart6.Size.Y / 2, 0)
                )

                trainingEntered = waitUntil(function()
                    return getPlayerAttribute("AfkTraining")
                end, 3)
            end

            appendLog("Enter training after resetting position: %s", trainingEntered and "OK" or "NO")
        else
            appendLog("Training entered: OK")
        end

        State.trained = trainingEntered
    end

    task.wait(0.2)
end

local handledTapPopups = {}

local gunUpgradePrices = {
    { 2, 30 },
    { 3, 2000 },
    { 4, 25000 },
    { 5, 300000 },
    { 6, 1500000 },
    { 7, 20000000 },
    { 8, 300000000 },
    { 9, 3000000000 },
    { 10, 40000000000 },
    { 11, 500000000000 },
    { 12, 6000000000000 },
    { 13, 75000000000000 },
    { 14, 750000000000000 },
    { 15, 6000000000000000 },
    { 16, 40000000000000000 },
    { 17, 300000000000000000 },
    { 18, 1500000000000000000 },
    { 19, 6000000000000000000 },
    { 20, 20000000000000000000 },
    { 24, 300000000000000000000 },
}

local targetUpgradePrices = {
    1,
    1500,
    5000,
    15000,
    60000,
    250000,
    1000000,
    4000000,
    15000000,
    60000000,
    250000000,
    1000000000,
    4000000000,
    15000000000,
    60000000000,
    250000000000,
    1000000000000,
    3000000000000,
    10000000000000,
    50000000000000,
    200000000000000,
    1000000000000000,
    4000000000000000,
    15000000000000000,
    50000000000000000,
    200000000000000000,
    750000000000000000,
    2500000000000000000,
    7500000000000000000,
    25000000000000000000,
    100000000000000000000,
    400000000000000000000,
}

local farmUpgradePrices = {
    [2] = 20000,
    [3] = 40000000,
    [4] = 50000000000,
    [5] = 30000000000000,
    [6] = 10000000000000000,
}

local actionCooldowns = {}

local function tryConfirmedUpgrade(key12, upgradeName, attributeName, fn)
    if os.clock() < (actionCooldowns[key12] or 0) then
        return false
    end

    local getAttribute2 = getPlayerAttribute(attributeName)
    fn()
    local upgradeConfirmed = waitUntil(function()
        return getPlayerAttribute(attributeName) ~= getAttribute2
    end, 2.5)

    appendLog(
        "%s: %s %s -> %s",
        upgradeName,
        upgradeConfirmed and "OK" or "UNCHANGED",
        tostring(getAttribute2),
        tostring(getPlayerAttribute(attributeName))
    )

    actionCooldowns[key12] = os.clock() + (upgradeConfirmed and 0.5 or 30)

    if upgradeConfirmed then
        reportAction(upgradeName, "done")
    end

    return upgradeConfirmed
end

local function getNextGunUpgrade()
    local highestOwnedGunIndex = 0
    local ownedGunIds = {}

    for match2 in string.gmatch(tostring(getPlayerAttribute("OwnedGuns") or ""), "%d+") do
        ownedGunIds[tonumber(match2)] = true
    end

    for index2, value26 in ipairs(gunUpgradePrices) do
        if ownedGunIds[value26[1]] then
            highestOwnedGunIndex = index2
        end
    end

    local nextGunUpgrade = gunUpgradePrices[highestOwnedGunIndex + 1]
    return nextGunUpgrade,
        gunUpgradePrices[highestOwnedGunIndex] and gunUpgradePrices[highestOwnedGunIndex][1]
end

local function processAffordableUpgrades()
    local ownedGuns = State.AutoBuyGun and getPlayerAttribute("OwnedGuns")
    local nextGun, bestOwnedGunId

    if ownedGuns then
        local nextGunCandidate
        nextGunCandidate, bestOwnedGunId = getNextGunUpgrade()
        nextGun = nextGunCandidate
    end

    local canBuyNextGun = nextGun
        and getNumericAttribute("Money") >= nextGun[2]
        and os.clock() >= (actionCooldowns.gun or 0)
    local cannotBuyGun = not canBuyNextGun
    local shouldEquipOwnedGun = cannotBuyGun

    if cannotBuyGun then
        local equipCandidate = bestOwnedGunId

        if bestOwnedGunId then
            local needsGunEquip = getNumericAttribute("GunId") > 0
                and getNumericAttribute("GunId") ~= bestOwnedGunId
                and os.clock() >= (actionCooldowns.equipGun or 0)

            equipCandidate = needsGunEquip
        end

        shouldEquipOwnedGun = equipCandidate
    end

    local gunShopPad = (canBuyNextGun or shouldEquipOwnedGun) and findTaggedPart("GunShopPad")

    if gunShopPad and leaveTraining() then
        State.status = canBuyNextGun and "Buying gun" or "Equipping gun"
        State.onLine = false

        exitScope()
        local gunShopStandingPosition = getStandingPosition(gunShopPad)

        if gunShopStandingPosition and teleportCharacter(gunShopStandingPosition) then
            task.wait(0.5)

            if canBuyNextGun then
                tryConfirmedUpgrade("gun", "Buy Gun " .. nextGun[1], "OwnedGuns", function()
                    fireRemote("GunShopBuy", nextGun[1])
                end)
            else
                tryConfirmedUpgrade("equipGun", "Equip Gun " .. bestOwnedGunId, "GunId", function()
                    fireRemote("GunShopEquip", bestOwnedGunId)
                end)
            end

            teleportCharacter(gunShopStandingPosition + Vector3.new(0, 0, -12))
            task.wait(0.2)
            return true
        end
    end

    local autoUpTarget = State.AutoUpTarget and targetUpgradePrices[getNumericAttribute("AfkTargetLevel") + 1]

    if autoUpTarget and getNumericAttribute("Money") >= autoUpTarget then
        tryConfirmedUpgrade("target", "Upgrade Target", "AfkTargetLevel", function()
            fireRemote("AfkUpgrade")
        end)
    end

    local autoUpFarm = State.AutoUpFarm
        and farmUpgradePrices[math.max(getNumericAttribute("FarmLevel"), 1) + 1]

    if autoUpFarm and getNumericAttribute("Money") >= autoUpFarm then
        tryConfirmedUpgrade("farm", "Upgrade Farm", "FarmLevel", function()
            fireRemote("FarmUpgrade")
        end)
    end
end

local function equipBestPets()
    local petIncome = getNumericAttribute("PetIncome")
    fireRemote("EggAction", "EquipBest")
    waitUntil(function()
        return getNumericAttribute("PetIncome") ~= petIncome
    end, 1.5)
    appendLog(
        "EquipBest: income %s -> %s",
        formatCompactNumber(petIncome),
        formatCompactNumber(getNumericAttribute("PetIncome"))
    )
end

-- 9. Inventory selling and rewards
local function getSellablePets(incomeLimit)
    local sellablePets = {}

    for _, value27 in ipairs(State.pets) do
        if value27.Id and Features.SellAllowed(value27) then
            local petIncome = tonumber(value27.Cash)

            if not incomeLimit or petIncome and petIncome < incomeLimit then
                sellablePets[#sellablePets + 1] = value27
            end
        end
    end

    return sellablePets
end

local function isPetSellable(petId, incomeLimit)
    for _, value28 in ipairs(getSellablePets(incomeLimit)) do
        if value28.Id == petId then
            return true
        end
    end

    return false
end

local function sellPetsBatch(incomeLimit)
    local initialSalePets = getSellablePets(incomeLimit)

    if #initialSalePets == 0 then
        return 0
    end

    if isPetSellable(getPlayerAttribute("HeldPet"), incomeLimit) then
        fireRemote("EggAction", "Hold", nil)
        waitUntil(function()
            return not getPlayerAttribute("HeldPet")
        end, 2)
    end

    local pendingSaleIds = {}

    for _, value29 in ipairs(initialSalePets) do
        pendingSaleIds[value29.Id] = true
    end

    local function getRemainingSaleCandidates()
        local remainingPets = {}

        for _, value30 in ipairs(getSellablePets(incomeLimit)) do
            if pendingSaleIds[value30.Id] then
                remainingPets[#remainingPets + 1] = value30
            end
        end

        return remainingPets
    end

    for m = 1, 3 do
        local remainingBatch = getRemainingSaleCandidates()

        if #remainingBatch == 0 or not State.Running then
            break
        end

        for _, value31 in ipairs(remainingBatch) do
            if State.Running and isPetSellable(value31.Id, incomeLimit) then
                fireRemote("EggAction", "Sell", value31.Id)
                task.wait(0.1)
            end
        end

        waitUntil(function()
            return #getRemainingSaleCandidates() == 0
        end, 1.5)
    end

    local unsoldPets = getRemainingSaleCandidates()
    local soldPetIds = {}
    local count6 = 0
    local count7 = 0
    local count8 = 0

    for _, value32 in ipairs(unsoldPets) do
        soldPetIds[value32.Id] = true
    end

    for _, value33 in ipairs(initialSalePets) do
        if not soldPetIds[value33.Id] then
            count6 = count6 + 1
        end
    end

    for _, value34 in ipairs(State.pets) do
        if value34.Equipped then
            count7 = count7 + 1
        elseif value34.NoSell then
            count8 = count8 + 1
        end
    end

    local saleDescription = incomeLimit and " below " .. formatCompactNumber(incomeLimit) .. "/s" or " all"
    local initialSaleCount = #initialSalePets
    local initialBagCount = #State.pets

    appendLog(
        "Sell%s: %d/%d pets, %d in bag (equipped %d, NoSell %d), unsold: %s",
        saleDescription,
        count6,
        initialSaleCount,
        initialBagCount,
        count7,
        count8,
        unsoldPets[1] and tostring(unsoldPets[1].Animal) or "none"
    )

    reportAction("Sell", count6 .. " animals sold")
    return count6
end

local function sellPetsSafely(incomeLimit)
    if State.selling then
        return 0
    end

    State.selling = true
    local ok17, result11 = pcall(sellPetsBatch, incomeLimit)
    State.selling = false

    if not ok17 then
        appendLog("Sell ERROR: %s", tostring(result11))
    end

    return ok17 and result11 or 0
end

local function processAutomaticSelling()
    if State.newPet and State.AutoEquipBest then
        return
    end

    local shouldSellFullBag = isBagFull() and os.clock() >= (actionCooldowns.sellFull or 0)

    local function processSellSchedule(key13, enabled, interval, sellIncome)
        if not enabled then
            actionCooldowns[key13] = nil
            return
        end

        if not shouldSellFullBag and os.clock() < (actionCooldowns[key13] or 0) then
            return
        end

        actionCooldowns[key13] = os.clock() + math.max(tonumber(interval) or 60, 5)

        if shouldSellFullBag then
            actionCooldowns.sellFull = os.clock() + 15
        end

        local eligiblePetCount = #getSellablePets(sellIncome)

        if eligiblePetCount > 0 and sellPetsSafely(sellIncome) < eligiblePetCount then
            actionCooldowns[key13] = math.min(actionCooldowns[key13], os.clock() + 8)
        end
    end

    processSellSchedule("sellAll", State.AutoSellAll, State.SellAllEvery, nil)

    processSellSchedule(
        "sellIncome",
        State.AutoSellIncome and State.SellIncome > 0,
        State.SellIncomeEvery,
        State.SellIncome
    )
end

local function claimCompletedIndexTrails()
    local animalIndex2 = Modules.AnimalIndex

    if not animalIndex2 then
        return
    end

    local ok18, claimable = pcall(animalIndex2.claimable, localPlayer)

    if not ok18 or type(claimable) ~= "table" then
        return
    end

    for key14 in pairs(claimable) do
        fireRemote("ClaimTrail", key14)
        appendLog("ClaimTrail %s", tostring(key14))
        task.wait(0.3)
    end
end

local intervalTimestamps = {}

local function hasIntervalElapsed(key15, interval)
    if os.clock() - (intervalTimestamps[key15] or -1000000000) < interval then
        return false
    end

    intervalTimestamps[key15] = os.clock()
    return true
end

local function stopActiveFarmJob()
    if State.working then
        State.onLine = false
        State.working = false

        exitScope()
        leaveTraining()
        appendLog("Stopped | %s", describePlayerStats())
    end

    State.status = "Idle"
    task.wait(0.2)
end

local function hasQuestTargetInReach(questTarget)
    local lowest3 = getReachableStage()

    if not lowest3 then
        return false
    end

    local function matchesReachableQuestTarget(name3, z3)
        return z3 < lowest3 - TIMING.RangeMargin and matchesQuestTarget(questTarget.all, name3, z3)
    end

    local herdView4 = workspace:FindFirstChild("HerdView")
    local iterateTrails = ipairs

    for _, questHerdModel in iterateTrails(herdView4 and herdView4:GetChildren() or {}) do
        local herdId3 = questHerdModel:GetAttribute("HerdId")

        if herdId3 and not caughtHerdIds[herdId3] and questTarget.names[questHerdModel.Name] then
            local ok19, result12 = pcall(function()
                return questHerdModel:GetPivot().Position
            end)

            if ok19 and matchesReachableQuestTarget(questHerdModel.Name, result12.Z) then
                return true
            end
        end
    end

    if Modules.Herd then
        for key16, value35 in pairs(herdEntries) do
            if not caughtHerdIds[key16] and questTarget.names[tostring(value35.Name)] then
                local position2 = getHerdPosition(value35)

                if position2 and matchesReachableQuestTarget(tostring(value35.Name), position2.Z) then
                    return true
                end
            end
        end
    end

    return false
end

local function setFarmJob(jobName, reason)
    if State.job ~= jobName then
        State.job = jobName

        appendLog(
            "Job: %s (%s) | bag %d pets, cap=%s, mode=%s, snipe=%s cycle=%s train=%s quest=%s index=%s",
            jobName,
            reason,
            #State.pets,
            tostring(State.bagCap),
            getSilentSnipe(),
            tostring(State.AutoSnipe),
            tostring(State.AutoCycle),
            tostring(State.AutoTrain),
            tostring(State.AutoQuest),
            tostring(State.AutoCollectIndex)
        )
    end
end

-- 10. Kaitun orchestration, travel, ESP, and diagnostics
Features.KaitunKeys = {
    "AutoCycle",
    "AutoSnipe",
    "AutoTrain",
    "AutoBuyGun",
    "AutoUpTarget",
    "AutoUpFarm",
    "AutoEquipBest",
    "AutoTapBoost",
    "AutoIndex",
    "AutoQuest",
    "AutoCollectIndex",
    "AutoOffline",
    "CycleTrain",
    "CycleSnipes",
}
function Features.EndKaitun()
    if not Features.KaitunSnapshot then
        return
    end
    for key, value in pairs(Features.KaitunSnapshot) do
        State[key] = value
    end
    Features.KaitunSnapshot = nil
    State.cycle = nil
    State.kaitunState = "Off"
end
function Features.UpdateKaitun()
    if not State.AutoKaitun then
        Features.EndKaitun()
        return
    end
    if State.KaitunGoalStage > 0 and getNumericAttribute("ReachStage") >= State.KaitunGoalStage then
        State.AutoKaitun = false
        Features.EndKaitun()
        reportAction("Kaitun", "Target stage reached; Kaitun stopped.")
        if Features.RequestUI then
            Features.RequestUI()
        end
        return
    end
    if not Features.KaitunSnapshot then
        Features.KaitunSnapshot = {}
        for _, key in ipairs(Features.KaitunKeys) do
            Features.KaitunSnapshot[key] = State[key]
        end
        State.cycle = nil
        reportAction("Kaitun", "Started: train, snipe, equip best, and buy affordable upgrades.")
    end
    State.AutoCycle = true
    State.AutoSnipe, State.AutoTrain, State.AutoCollectIndex = false, false, false
    State.AutoBuyGun, State.AutoUpTarget, State.AutoUpFarm = true, true, true
    State.AutoEquipBest, State.AutoTapBoost = true, true
    State.AutoIndex, State.AutoOffline = true, true
    State.AutoQuest = State.KaitunQuests
    State.CycleTrain = State.KaitunTrainSeconds
    State.CycleSnipes = State.KaitunShots
    State.kaitunState = "Stage "
        .. tostring(getNumericAttribute("ReachStage"))
        .. " | "
        .. (State.cycle and State.cycle.phase or "train")
end
function Features.Teleport(destination)
    if State.AutoFrostMoths then
        return false, "Turn off Auto Frost Moths before teleporting."
    end
    if State.AutoKaitun or State.working then
        return false, "Turn off Kaitun/farming before teleporting to prevent automation from moving you back."
    end
    if not leaveTraining() then
        return false, "Could not leave training."
    end
    exitScope()
    State.onLine = false
    local point
    if destination == "Shooting Line" then
        local zone = findTaggedPart("ScopeZone")
        point = zone and getStandingPosition(zone)
    elseif destination == "Gun Shop" then
        local pad = findTaggedPart("GunShopPad")
        point = pad and getStandingPosition(pad)
    elseif destination == "Training Target" then
        local stations = workspace:FindFirstChild("AfkStations")
        local own = stations and stations:FindFirstChild(formatInteger(localPlayer.UserId))
        local zone = own and own:FindFirstChild("Zone")
        point = zone and zone:GetPivot().Position + Vector3.new(0, 4, 0)
    elseif destination == "My Farm" then
        local farms = workspace:FindFirstChild("Farms")
        for _, farm in ipairs(farms and farms:GetChildren() or {}) do
            if farm:GetAttribute("Owner") == localPlayer.UserId then
                local area = farm:GetAttribute("Area")
                if typeof(area) == "CFrame" then
                    point = area.Position + Vector3.new(0, 4, 0)
                end
                break
            end
        end
    end
    return point and teleportCharacter(point) or false,
        point and "Teleported." or "Destination is not loaded or was not found."
end
Features.ESPObjects = {}
function Features.ClearESP()
    for model, item in pairs(Features.ESPObjects) do
        pcall(function()
            item.board:Destroy()
        end)
        pcall(function()
            item.highlight:Destroy()
        end)
        Features.ESPObjects[model] = nil
    end
end
function Features.RefreshESP()
    if not State.ESPAnimals then
        Features.ClearESP()
        return
    end
    local folder = workspace:FindFirstChild("HerdView")
    local gui = localPlayer:FindFirstChildOfClass("PlayerGui")
    local root = getCharacterParts()
    if not folder or not gui or not root then
        Features.ClearESP()
        return
    end
    local entries = {}
    for _, model in ipairs(folder:GetChildren()) do
        if model:IsA("Model") and model:GetAttribute("HerdId") then
            local part = model:FindFirstChild("Hitbox")
                or model.PrimaryPart
                or model:FindFirstChildWhichIsA("BasePart", true)
            if part and part:IsA("BasePart") then
                local distance = (part.Position - root.Position).Magnitude
                if
                    distance <= State.ESPDistance
                    and Features.ESPRarityAllowed(model.Name)
                    and (not State.ESPUseFilter or Features.TargetAllowed(model.Name, part.Position))
                then
                    entries[#entries + 1] = { model = model, part = part, distance = distance }
                end
            end
        end
    end
    table.sort(entries, function(a, b)
        return a.distance < b.distance
    end)
    local active = {}
    for i = 1, math.min(#entries, State.ESPLimit) do
        local entry = entries[i]
        local model = entry.model
        active[model] = true
        local item = Features.ESPObjects[model]
        if not item then
            local board = Instance.new("BillboardGui")
            board.Name = "VLH_AnimalESP"
            board.AlwaysOnTop = true
            board.LightInfluence = 0
            board.Size = UDim2.fromOffset(210, 46)
            board.StudsOffsetWorldSpace = Vector3.new(0, 4, 0)
            board.Parent = gui
            local text = Instance.new("TextLabel")
            text.Size = UDim2.fromScale(1, 1)
            text.BackgroundTransparency = 1
            text.Font = Enum.Font.GothamBold
            text.TextSize = 12
            text.TextStrokeTransparency = 0.2
            text.Parent = board
            local highlight = Instance.new("Highlight")
            highlight.Name = "VLH_AnimalHighlight"
            highlight.Adornee = model
            highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
            highlight.FillTransparency = 0.8
            highlight.OutlineTransparency = 0.15
            highlight.Parent = model
            item = { board = board, text = text, highlight = highlight }
            Features.ESPObjects[model] = item
        end
        local _, tier, cash = getAnimalInfo(model.Name)
        local rank = Features.TierRank(tier)
        local color = Color3.fromHSV((0.34 + rank * 0.075) % 1, 0.6, 1)
        item.board.Adornee = entry.part
        item.board.MaxDistance = State.ESPDistance
        item.text.TextColor3 = color
        item.text.Text = string.format(
            "%s [%s]\n%d studs | base $%s/s",
            model.Name,
            tier,
            math.floor(entry.distance),
            formatCompactNumber(cash)
        )
        item.highlight.Enabled = State.ESPHighlight and i <= 25
        item.highlight.FillColor, item.highlight.OutlineColor = color, color
    end
    for model, item in pairs(Features.ESPObjects) do
        if not active[model] then
            pcall(function()
                item.board:Destroy()
            end)
            pcall(function()
                item.highlight:Destroy()
            end)
            Features.ESPObjects[model] = nil
        end
    end
end
function Features.ClaimChest()
    if getPlayerAttribute("FreeChestClaimed") == true then
        return false, "The chest has already been claimed."
    end
    if not remotes:FindFirstChild("FreeChestClaim") then
        return false, "The FreeChestClaim remote is unavailable."
    end
    fireRemote("FreeChestClaim")
    return true, "Claim request sent; the server checks group requirements."
end
function Features.Diagnostics()
    local result = {}
    for _, name in ipairs({
        "HerdShoot",
        "HerdList",
        "EggAction",
        "GunShopBuy",
        "AfkUpgrade",
        "FarmUpgrade",
        "FreeChestClaim",
    }) do
        result[#result + 1] = name .. ": " .. (remotes:FindFirstChild(name) and "OK" or "MISSING")
    end
    result[#result + 1] = "Eggs module: " .. tostring(Modules.Eggs ~= nil)
    result[#result + 1] = "Herd module: " .. tostring(Modules.Herd ~= nil)
    return table.concat(result, "\n")
end

-- 11. Main farming state machine
-- Blizzard event integration, based on the supplied FrostWeather client/shared dump.
-- No developer remotes, paid products, fabricated rewards or forced weather.
Features.FrostStepOptions = { "1000 shards (x1)", "2000 shards (x2)", "5000 shards (x5)" }
function Features.FrostNow()
    return workspace:GetServerTimeNow()
end
function Features.FrostAvailable()
    local config = Modules.FrostConfig
    return config ~= nil and config.Enabled == true and Features.FrostNow() < config.Ends
end
function Features.FrostMachineNear()
    local machine = workspace:FindFirstChild("FrostWeatherMachine")
    local root = getCharacterParts()
    local config = Modules.FrostConfig
    if not machine or not root or not config then
        return false
    end
    local prompt = machine:FindFirstChild("Prompt", true)
    local point = prompt and prompt:IsA("BasePart") and prompt.Position or machine:GetPivot().Position
    return (root.Position - point).Magnitude <= (config.Machine.Reach or 12)
end
function Features.FrostInvoke(name, ...)
    if not State.Running or State.ConfigLoading then
        return nil, "Script paused."
    end
    if not Features.FrostAvailable() then
        return nil, "Blizzard event unavailable or ended."
    end
    if getNumericAttribute("ReachStage") < Modules.FrostConfig.Keeper.UnlockStage then
        return nil, "Reach the Snow stage to use the Frost Machine."
    end
    if not Features.FrostMachineNear() then
        return nil, "Move close to the Frost Machine first."
    end
    local folder = replicatedStorage:FindFirstChild("FrostWeatherRemotes")
    local remote = folder and folder:FindFirstChild(name)
    if not remote or not remote:IsA("RemoteFunction") then
        return nil, "Event remote unavailable."
    end
    local ok, response = pcall(remote.InvokeServer, remote, ...)
    if not ok then
        return nil, tostring(response)
    end
    if type(response) ~= "table" then
        return nil, "No valid response from the event server."
    end
    if not response.Ok then
        return nil, tostring(response.Text or "Event request rejected.")
    end
    return response, tostring(response.Text or "Completed.")
end
function Features.ClaimFrostReward()
    if Features.FrostRequestBusy then
        return false, "An event request is already running."
    end
    local config = Modules.FrostConfig
    if not config then
        return false, "Event modules are not ready."
    end
    local index = math.floor(getNumericAttribute("FrostClaimed")) + 1
    local reward = config.Track.Steps[index]
    if not reward then
        return false, "All Blizzard milestones have been claimed."
    end
    if getNumericAttribute("FrostTries") < reward.Tries then
        return false, "Next milestone is not ready."
    end
    Features.FrostRequestBusy = true
    local response, message = Features.FrostInvoke("Claim", index)
    Features.FrostRequestBusy = nil
    if response then
        reportAction("Blizzard Reward", message, "success")
    end
    return response ~= nil, message
end
-- Inventory labels are presentation only. Selection/config/remote calls keep
-- the exact owned pet ID internally, so duplicate names never select another pet.
function Features.MarkFrostInventory(pets)
    local previous = Features.FrostInventorySnapshot
    local snapshot, count, changed = {}, 0, previous == nil
    for _, pet in ipairs(pets) do
        if pet.Id ~= nil then
            local id = tostring(pet.Id)
            local entry = table.concat({
                tostring(pet.Animal or pet.Name),
                tostring(pet.Mutation),
                tostring(pet.Cash),
                tostring(pet.Equipped),
                tostring(pet.NoSell),
            }, "|")
            snapshot[id] = entry
            count = count + 1
            if not previous or previous[id] ~= entry then
                changed = true
            end
        end
    end
    if count ~= Features.FrostInventorySnapshotCount then
        changed = true
    end
    Features.FrostInventorySnapshot = snapshot
    Features.FrostInventorySnapshotCount = count
    State.FrostInventoryReady = true
    local selected = tostring(State.FrostPetId or "")
    if selected ~= "" and not snapshot[selected] then
        State.FrostPetId = ""
        State.AutoFrostRoll = false
        Features.FrostLastAction = "Selected pet is no longer owned. Auto roll stopped; select another pet."
        if Features.RequestUI then
            Features.RequestUI()
        end
    end
    if changed then
        Features.FrostInventoryVersion = (Features.FrostInventoryVersion or 0) + 1
    end
end
function Features.FrostInventoryPets()
    local pets = {}
    for _, pet in ipairs(State.pets) do
        if pet.Id ~= nil then
            pets[#pets + 1] = pet
        end
    end
    table.sort(pets, function(a, b)
        local cashA, cashB = tonumber(a.Cash) or 0, tonumber(b.Cash) or 0
        if cashA ~= cashB then
            return cashA > cashB
        end
        return tostring(a.Id) < tostring(b.Id)
    end)
    return pets
end
function Features.FrostInventoryLabel(pet, index)
    return string.format(
        "%s | %s | $%s/s | #%d",
        tostring(pet.Animal or pet.Name or "Animal"),
        tostring(pet.Mutation or "None"),
        formatCompactNumber(tonumber(pet.Cash) or 0),
        index
    )
end
function Features.FrostInventoryEligibility(pet)
    local config = Modules.FrostConfig
    if not config then
        return "Loading eligibility"
    end
    if pet.Mutation == config.Target then
        return "Already Frost"
    end
    if type(config.chance) ~= "function" then
        return "Eligibility unavailable"
    end
    local ok, chance = pcall(config.chance, pet.Animal, pet.Mutation, false, 1)
    return ok and type(chance) == "number" and chance > 0 and "Eligible" or "Not eligible"
end
function Features.FrostInventorySprite(pet)
    -- Same creature atlas/offset convention used by the game's Thumbs module.
    local icons = Modules.Icons
    if not icons or type(icons.Creatures) ~= "table" or type(icons.Sheets) ~= "table" then
        return nil
    end
    local tile = icons.Creatures[pet.Animal or pet.Name]
    local size = tonumber(icons.Size)
    if type(tile) ~= "table" or not size or size <= 0 then
        return nil
    end
    local sheets = icons.Sheets.Normal
    local image = type(sheets) == "table" and sheets[tile[1]] or nil
    if type(image) ~= "string" or type(tile[2]) ~= "number" or type(tile[3]) ~= "number" then
        return nil
    end
    return image, Vector2.new(tile[2] * size, tile[3] * size), Vector2.new(size, size)
end

function Features.FrostSelectedPet()
    for _, pet in ipairs(State.pets) do
        if tostring(pet.Id) == tostring(State.FrostPetId) then
            return pet
        end
    end
end
function Features.RollFrostMutation()
    if Features.FrostRequestBusy then
        return false, "An event request is already running."
    end
    local config = Modules.FrostConfig
    if not config then
        return false, "Event modules are not ready."
    end
    local pet = Features.FrostSelectedPet()
    if not pet then
        return false, "Choose an owned pet from the inventory first."
    end
    if pet.Mutation == config.Target then
        State.AutoFrostRoll = false
        if Features.RequestUI then
            Features.RequestUI()
        end
        return false, "Selected pet already has Frost; auto roll stopped."
    end
    local stepIndex = 1
    for index, label in ipairs(Features.FrostStepOptions) do
        if State.FrostRollStep == label then
            stepIndex = index
            break
        end
    end
    local cost = config.Steps[stepIndex].Shards
    if getNumericAttribute("FrostShards") < cost then
        return false, "Not enough Frost Shards."
    end
    if type(config.chance) == "function" then
        local ok, chance =
            pcall(config.chance, pet.Animal, pet.Mutation, getNumericAttribute("FrostBoosts") > 0, stepIndex)
        if not ok then
            return false, "Could not verify this pet's Frost eligibility."
        end
        if not chance or chance <= 0 then
            return false, "Selected pet is not eligible for Frost."
        end
    end
    Features.FrostRequestBusy = true
    local response, message = Features.FrostInvoke("Try", pet.Id, stepIndex)
    Features.FrostRequestBusy = nil
    if response then
        if response.Frost == true then
            State.AutoFrostRoll = false
            if Features.RequestUI then
                Features.RequestUI()
            end
            message = "Frost mutation applied; auto roll stopped."
        else
            message = "Frost roll completed without Frost."
        end
        reportAction("Frost Machine", message, response.Frost and "success" or "info")
    end
    return response ~= nil, message
end
function Features.FrostFlock()
    local raw = getPlayerAttribute("FrostFlock") or ""
    if Features.FrostFlockRaw ~= raw then
        Features.FrostFlockRaw = raw
        local ok, entries = pcall(httpService.JSONDecode, httpService, raw)
        Features.FrostFlockEntries = ok and type(entries) == "table" and entries or {}
    end
    return Features.FrostFlockEntries or {}
end
function Features.FrostTarget()
    local path, reach = Modules.FrostFlightPath, Modules.FrostScopeReach
    local folder = workspace:FindFirstChild("FrostFlyers")
    if not folder or not path or not reach then
        return nil
    end
    local entries = {}
    local now = Features.FrostNow()
    for _, entry in pairs(Features.FrostFlock()) do
        local flyer = path.read(entry)
        if
            flyer
            and flyer.Born <= now
            and (State.FrostMothKind == "All" or flyer.Kind == State.FrostMothKind)
        then
            entries[flyer.Id] = flyer
        end
    end
    local best, bestKind = nil, -1
    local kindRank = { Normal = 1, Gold = 2, Ruby = 3, Rainbow = 4 }
    for _, part in ipairs(folder:GetChildren()) do
        if part:IsA("BasePart") and part.Name == "FrostFlyerHit" then
            local flyer = entries[part:GetAttribute("FlyerId")]
            if flyer then
                local position = path.at(flyer, now)
                if reach.canShoot(localPlayer, position.Z) then
                    local rank = kindRank[flyer.Kind] or 0
                    if rank > bestKind then
                        bestKind = rank
                        best = { part = part, flyer = flyer }
                    end
                end
            end
        end
    end
    return best
end
function Features.RunFrostHunt()
    -- Main runs every 50 ms, but aiming/positioning is only needed when a shot
    -- can be attempted. Never repeat movement while the shot is on cooldown.
    if not State.Running or not State.AutoFrostMoths then
        return
    end
    local tick = os.clock()
    if tick < (Features.NextFrostShot or 0) or tick < (Features.NextFrostScan or 0) then
        return
    end
    Features.NextFrostScan = tick + 0.2
    -- Event hunt has movement/shooting priority over normal farming while enabled.
    State.status = "Blizzard: looking for reachable frost moths"
    if not Features.FrostAvailable() then
        State.status = "Blizzard: event unavailable or ended"
        return
    end
    if not Modules.FrostFlightPath or not Modules.FrostScopeReach then
        State.status = "Blizzard: loading event modules"
        return
    end
    if isCutsceneQuiet() then
        return
    end
    local target = Features.FrostTarget()
    if not target then
        return
    end
    if not prepareShootingPosition() then
        State.status = "Blizzard: enter shooting position"
        return
    end
    if not State.Running or not State.AutoFrostMoths or State.ConfigLoading or not target.part.Parent then
        return
    end
    if os.clock() < (Features.NextFrostShot or 0) then
        return
    end
    -- Recompute after positioning: moths move on a synchronized flight path.
    local now = Features.FrostNow()
    local position = Modules.FrostFlightPath.at(target.flyer, now)
    if not Modules.FrostScopeReach.canShoot(localPlayer, position.Z) then
        return
    end
    local gap = math.max(0.4, State.FrostShotInterval, tonumber(target.part:GetAttribute("ShotGap")) or 0)
    Features.NextFrostShot = os.clock() + gap
    fireRemote("ShotFx", position)
    local sent = fireRemote("ShotTarget", target.part, position)
    if sent then
        Features.FrostShotRequests = (Features.FrostShotRequests or 0) + 1
        State.status = "Blizzard: shooting " .. target.flyer.Kind .. " frost moth"
    end
end
function Features.FrostStatus()
    local config = Modules.FrostConfig
    if not config then
        return "Blizzard event modules are loading or unavailable on this server."
    end
    local nextReward = config.Track.Steps[math.floor(getNumericAttribute("FrostClaimed")) + 1]
    local plan = replicatedStorage:GetAttribute("FrostWeatherPlan") or ""
    local ok, data = pcall(httpService.JSONDecode, httpService, plan)
    local weather = ok
        and type(data) == "table"
        and type(data.Until) == "number"
        and data.Until > Features.FrostNow()
    return string.format(
        "Event: %s | Weather: %s\nFrost Shards: %s | Rolls: %s | Boosts: %s\nMilestones: %d/%d | Next: %s\nFrost moth catches confirmed: %d\nMachine: %s\n%s",
        Features.FrostAvailable() and "Available" or "Ended / disabled",
        weather and "Blizzard active" or "Waiting",
        formatInteger(getNumericAttribute("FrostShards")),
        formatInteger(getNumericAttribute("FrostTries")),
        formatInteger(getNumericAttribute("FrostBoosts")),
        math.floor(getNumericAttribute("FrostClaimed")),
        #config.Track.Steps,
        nextReward and (tostring(nextReward.Tries) .. " rolls") or "Complete",
        Features.FrostConfirmed or 0,
        Features.FrostMachineNear() and "In range" or "Move close to use / claim",
        tostring(Features.FrostLastAction or "Ready.")
    )
end
function Features.FrostMachineTeleport()
    if State.AutoFrostMoths then
        return false, "Turn off Auto Frost Moths before teleporting."
    end
    local machine = workspace:FindFirstChild("FrostWeatherMachine")
    if not machine then
        return false, "Frost Machine is not loaded."
    end
    if State.AutoKaitun or State.working then
        return false, "Turn off farming/Kaitun before teleporting."
    end
    if not leaveTraining() then
        return false, "Could not leave training."
    end
    exitScope()
    local prompt = machine:FindFirstChild("Prompt", true)
    local point = prompt and prompt:IsA("BasePart") and prompt.Position or machine:GetPivot().Position
    return teleportCharacter(point + Vector3.new(0, 3, 5)), "Teleport requested near the Frost Machine."
end

local function runFarmStep()
    if State.ConfigLoading then
        task.wait(0.1)
        return
    end
    if State.AutoFrostMoths then
        -- Restore Kaitun's temporary control overrides, but keep the user's
        -- Kaitun toggle so progression resumes when event hunting is disabled.
        Features.EndKaitun()
        Features.RunFrostHunt()
        return
    end
    Features.UpdateKaitun()
    if
        State.AutoKaitun
        and State.KaitunSellOverflow
        and isBagFull()
        and os.clock() >= (Features.NextOverflow or 0)
    then
        Features.NextOverflow = os.clock() + 20
        -- Equip first so sell protection always keeps the best deployed pets.
        equipBestPets()
        local count = sellPetsBatch(nil)
        if count == 0 then
            reportAction(
                "Kaitun",
                "Bag full: all remaining pets are protected. Adjust Sell Protection if needed."
            )
        end
    end
    if not State.AutoCollectIndex or not cachedIndexTarget then
        State.waitText = nil
    end

    if isCutsceneQuiet() and getSilentSnipe() ~= "scope" then
        task.wait(0.1)
        return
    end

    if processAffordableUpgrades() then
        return
    end

    local bagFull = isBagFull()

    if bagFull ~= (State.bagFull == true) then
        State.bagFull = bagFull

        if bagFull then
            appendLog(
                "Bag full: %d pets (Sell All %s, Sell Income %s); stop sniping, %s",
                #State.pets,
                State.AutoSellAll and "on" or "off",
                State.AutoSellIncome and "on" or "off",
                "train while waiting"
            )
        else
            appendLog("Bag space available again: %d pets", #State.pets)
        end
    end

    if bagFull then
        State.waitText = "Bag full"
    elseif State.waitText == "Bag full" then
        State.waitText = nil
    end

    local activeQuest = selectDailyQuest(bagFull)

    if activeQuest then
        State.cycle = nil
        State.working = true

        if State.questId ~= activeQuest.Id then
            local id2 = activeQuest.Id

            State.questSince = nil
            State.questId = id2

            appendLog(
                "Doing quest %s %s/%s",
                tostring(activeQuest.Id),
                tostring(activeQuest.Got),
                tostring(activeQuest.Goal)
            )
        end

        setFarmJob(
            "quest " .. tostring(activeQuest.Id),
            activeQuest.Id == "Train" and "training" or "sniping"
        )

        if activeQuest.Id == "Train" then
            runTrainingStep()
        else
            runSnipingStep(targetedQuestTypes[activeQuest.Id] and activeQuest or nil)
        end

        return
    end

    if State.questId then
        State.questSince = nil
        State.questId = nil
    end

    if
        bagFull
        and (
            State.AutoCycle
            or State.AutoTrain
            or State.AutoSnipe
            or State.AutoCollectIndex
            or selectDailyQuest()
        )
    then
        State.working = true
        setFarmJob("training", "bag full")
        runTrainingStep()
        return
    end

    local missingIndexTarget = getMissingIndexTarget()

    if missingIndexTarget then
        State.cycle = nil
        State.working = true

        if hasQuestTargetInReach(missingIndexTarget) then
            State.indexSeen = os.clock()
        end

        local indexSeen = State.indexSeen

        local recentIndexTargetSeen = indexSeen
        recentIndexTargetSeen = indexSeen and os.clock() - State.indexSeen < 2

        if recentIndexTargetSeen then
            State.indexWait = nil
        else
            State.indexWait = State.indexWait or os.clock()
        end

        local indexWait = State.indexWait and os.clock() - State.indexWait or 0

        if indexWait > 0 and os.clock() - (State.indexWaitLog or -99) > 60 then
            State.indexWaitLog = os.clock()

            appendLog(
                "Collect Index: waiting for %s (stage %s), waited %.0fs",
                tostring(State.indexNames),
                tostring(missingIndexTarget.stage.name),
                indexWait
            )
        end

        if
            not recentIndexTargetSeen
            and (State.AutoCycle or State.AutoTrain)
            and getSilentSnipe() ~= "scope"
        then
            local stage = missingIndexTarget.stage
            local now6 = os.clock()
            local clock = os.clock
            local sniping = clock()

            State.questSince = nil
            State.sniping = sniping
            State.wantAt = now6
            State.want = stage
            State.waitText = "Wait " .. tostring(State.indexNames)

            setFarmJob("index: training", "waiting for " .. tostring(State.indexNames))
            runTrainingStep()
        else
            State.waitText = not recentIndexTargetSeen and "Wait " .. tostring(State.indexNames) or nil
            setFarmJob("index: sniping", tostring(State.indexNames))
            runSnipingStep(missingIndexTarget)
        end

        return
    end

    if State.AutoCycle then
        State.working = true
        local cycle = State.cycle

        if not cycle then
            cycle = { phase = "train", at = os.clock(), n = State.sniped or 0 }
            State.cycle = cycle
        end

        if cycle.phase == "train" then
            if os.clock() - cycle.at >= State.CycleTrain then
                State.cycle = { phase = "snipe", at = os.clock(), n = State.sniped or 0 }
                appendLog("Cycle: switching to sniping | %s", describePlayerStats())
            else
                setFarmJob("cycle: training", "training phase")
                runTrainingStep()
            end
        elseif (State.sniped or 0) - cycle.n >= State.CycleSnipes then
            State.cycle = { phase = "train", at = os.clock(), n = State.sniped or 0 }
            appendLog("Cycle: switching to training | %s", describePlayerStats())
            task.wait(0.1)
        else
            setFarmJob("cycle: sniping", "sniping phase")
            runSnipingStep()
        end

        return
    end

    State.cycle = nil

    if State.AutoSnipe then
        State.working = true
        setFarmJob("sniping", "Auto Snipe")
        runSnipingStep()
    elseif State.AutoTrain then
        State.working = true
        setFarmJob("training", "Auto Training")
        runTrainingStep()
    else
        setFarmJob("idle", "no automation enabled")
        stopActiveFarmJob()
    end
end

-- 12. Pet visibility and game event subscriptions
local hiddenPetProperties = {}

local function rememberVisibilityProperty(key17)
    local visibilityCache = hiddenPetProperties

    if visibilityCache[key17] ~= nil then
        return
    end

    if key17:IsA("BasePart") then
        hiddenPetProperties[key17] = { "LocalTransparencyModifier", key17.LocalTransparencyModifier }
        key17.LocalTransparencyModifier = 1
    elseif key17:IsA("Decal") then
        hiddenPetProperties[key17] = { "Transparency", key17.Transparency }
        key17.Transparency = 1
    elseif
        key17:IsA("BillboardGui")
        or key17:IsA("ParticleEmitter")
        or key17:IsA("Beam")
        or key17:IsA("Trail")
        or key17:IsA("Highlight")
        or key17:IsA("Light")
    then
        hiddenPetProperties[key17] = { "Enabled", key17.Enabled }
        key17.Enabled = false
    end
end

local function restorePetVisibility()
    for key18, value36 in pairs(hiddenPetProperties) do
        pcall(function()
            key18[value36[1]] = value36[2]
        end)
    end

    hiddenPetProperties = {}
    local petsAttr

    if State.petsAttr ~= nil then
        petsAttr = State.petsAttr
        State.petsAttr = nil
        pcall(function()
            localPlayer:SetAttribute("ShowOtherPets", petsAttr[1])
        end)
    end
end

local function hideOtherPlayersPets()
    local visibilityState = State

    if visibilityState.petsAttr == nil then
        State.petsAttr = { getPlayerAttribute("ShowOtherPets") }
    end

    if getPlayerAttribute("ShowOtherPets") ~= false then
        localPlayer:SetAttribute("ShowOtherPets", false)
    end

    local function hidePetInstance(instance2)
        rememberVisibilityProperty(instance2)

        for _, value37 in ipairs(instance2:GetDescendants()) do
            rememberVisibilityProperty(value37)
        end
    end

    local petsView = workspace:FindFirstChild("PetsView")
    local iterateOtherPets = ipairs

    for _, otherPetModel in iterateOtherPets(petsView and petsView:GetChildren() or {}) do
        if otherPetModel:IsA("Model") and otherPetModel.Name ~= "MyPets" then
            hidePetInstance(otherPetModel)
        end
    end

    for _, value38 in ipairs(collectionService:GetTagged("HeldPetTool")) do
        local getPlayerFromCharacter = value38.Parent and players:GetPlayerFromCharacter(value38.Parent)

        if getPlayerFromCharacter and getPlayerFromCharacter ~= localPlayer then
            hidePetInstance(value38)
        end
    end

    for key19 in pairs(hiddenPetProperties) do
        if key19.Parent == nil then
            hiddenPetProperties[key19] = nil
        end
    end
end

local function connectRemoteEvent(remoteName, callback)
    local findFirstChild4 = remotes:FindFirstChild(remoteName)

    if findFirstChild4 and findFirstChild4:IsA("RemoteEvent") then
        connectManaged(findFirstChild4.OnClientEvent, callback)
    end
end

connectRemoteEvent("HerdSpawn", function(entry)
    if State.watchTop and type(entry) == "table" and entry.Stage == State.watchTop then
        cacheHerdEntry(entry)
    end
end)

connectRemoteEvent(
    "HerdKill",
    function(
        key20,
        shooterUserId,
        animalName,
        scale,
        mutation,
        isMystery,
        petId,
        bonusDrops,
        hasSpecialReveal,
        skipReveal
    )
        herdEntries[key20] = nil

        if shooterUserId ~= localPlayer.UserId then
            return
        end

        local killLockDuration = estimateKillLock(
            scale,
            mutation,
            isMystery,
            bonusDrops,
            hasSpecialReveal == true,
            skipReveal == true
        )

        appendLog(
            "KILL %s x%s %s mystery=%s pet=%s seen=%s | %.2fs since last kill, estimated lock %.1fs",
            tostring(animalName),
            tostring(scale),
            tostring(mutation),
            tostring(isMystery),
            tostring(petId),
            tostring(skipReveal),
            os.clock() - State.lastKill,
            killLockDuration
        )

        State.lastKill = os.clock()

        State.readyAt = os.clock()
            + killLockDuration
            - (
                getSilentSnipe() == "scope" and 0
                or skipReveal == true and math.max(killLockDuration - 4, 0)
                or TIMING.ProbeEarly
            )

        State.kills = State.kills + 1
        State.newPet = true

        caughtHerdIds[key20] = true
        local _, tier2, estimatedPetCash = getAnimalInfo(tostring(animalName))

        if State.PetPopup and State.OnCatch then
            task.spawn(function()
                local function findNewlyCaughtPet()
                    for _, value39 in ipairs(State.pets) do
                        if value39.Id == petId then
                            return value39
                        end
                    end
                end

                waitUntil(findNewlyCaughtPet, 1)
                local caughtPet = findNewlyCaughtPet()

                local ok20, result13 = pcall(State.OnCatch, {
                    name = tostring(animalName),
                    tier = tier2,
                    scale = tonumber(scale) or 1,
                    mutation = mutation,
                    cash = caughtPet and tonumber(caughtPet.Cash) or estimatedPetCash,
                })

                if not ok20 and not State.popErr then
                    State.popErr = true
                    appendLog("Catch notification ERROR: %s", tostring(result13))
                end
            end)
        end

        invalidateCaughtIndexCache(tostring(animalName))

        reportAction(
            "Caught",
            tostring(animalName)
                .. " ["
                .. tier2
                .. "] x"
                .. tostring(scale)
                .. (mutation and " " .. tostring(mutation) or "")
        )
    end
)

connectRemoteEvent("EggState", function(eggState)
    if type(eggState) ~= "table" then
        return
    end

    State.pets = type(eggState.Pets) == "table" and eggState.Pets or {}
    Features.MarkFrostInventory(State.pets)
end)

connectRemoteEvent("FrostFlyerCaught", function()
    Features.FrostConfirmed = (Features.FrostConfirmed or 0) + 1
end)

for _, value40 in ipairs({ "EggResult", "GunShopResult" }) do
    connectRemoteEvent(value40, function(response)
        if type(response) == "table" and response.Text then
            appendLog("S->C %s: %s %s", value40, tostring(response.Ok), tostring(response.Text))
            if State.OnReport then
                pcall(
                    State.OnReport,
                    value40,
                    tostring(response.Text),
                    response.Ok == false and "error" or "success"
                )
            end
        end
    end)
end

connectManaged(localPlayer.Idled, function()
    if not (State.Running and State.AntiAFK) then
        return
    end

    local antiAfkSucceeded = pcall(function()
        local idleVirtualUser = virtualUser
        idleVirtualUser:CaptureController()
        idleVirtualUser:ClickButton2(Vector2.new())
    end) or pcall(function()
        local idleInputManager = virtualInputManager
        idleInputManager:SendKeyEvent(true, Enum.KeyCode.F15, false, game)
        idleInputManager:SendKeyEvent(false, Enum.KeyCode.F15, false, game)
    end)

    if not antiAfkSucceeded and not State.afkErr then
        State.afkErr = true
        appendLog("Anti-AFK: no supported method is available in this executor")
    end
end)

local Library, Window

function environment.SFATestStop()
    if not State.Running then
        return
    end

    if State.working and isHuntOpen() and Modules.Scope then
        pcall(Modules.Scope.exit)
    end

    if Features.EndKaitun then
        Features.EndKaitun()
    end
    if Features.ClearESP then
        Features.ClearESP()
    end
    State.Running = false
    State.OnReport = nil
    State.OnCatch = nil
    if Window then
        pcall(function()
            Window:Destroy()
        end)
        Window = nil
    end
    pcall(function()
        runService:UnbindFromRenderStep("SFA_Aim")
    end)

    for _, value41 in ipairs(connections) do
        pcall(function()
            value41:Disconnect()
        end)
    end

    connections = {}

    if State.working then
        if getPlayerAttribute("AfkTraining") then
            fireRemote("AfkLeave")
        end
    end

    saveLog()
end

-- 13. Remote-only VLHLIB loader, native UI controls, and native notifications
local uiLoaded, uiLoadError = pcall(function()
    local LIBRARY_URL = "https://raw.githubusercontent.com/RexzVeloria/VLHLIB/refs/heads/main/VLHLIBLARY.lua"
    local function resolveLibrary(export)
        if type(export) ~= "table" then
            return nil
        end
        local library = type(export.Library) == "table" and export.Library or export
        if type(library.CreateWindow) ~= "function" then
            return nil
        end
        if type(library.SetNotification) ~= "function" then
            return nil
        end
        return library
    end
    local function executeLibrary(source)
        if type(source) ~= "string" or source == "" then
            error("The library response is empty")
        end
        local chunk, err = loadstring(source, "VLHLIB")
        if not chunk then
            error(tostring(err))
        end
        local library = resolveLibrary(chunk())
        if not library then
            error("Expected Library or {Library = Library}; incompatible API")
        end
        return library
    end
    Features.StartupCheckpoint("06 - downloading URL library")
    local loaded, remoteResult = pcall(function()
        local source = game:HttpGet(LIBRARY_URL)
        Features.StartupCheckpoint("07 - URL received; executing library")
        return executeLibrary(source)
    end)
    if not loaded then
        error("Could not load VLHLIB from the URL: " .. tostring(remoteResult))
    end
    Library = remoteResult
    Features.StartupCheckpoint("08 - library ready; preparing menu")
    Features.LibrarySource = "GitHub URL only"

    -- Script-owned text is English. Server-provided messages are left unchanged.
    local function translate(text)
        return tostring(text)
    end

    local tabDefinitions = {
        {
            id = "farm",
            label = "Main Farm",
            sections = {
                {
                    title = "TRAINING + SNIPE CYCLE",
                    items = {
                        {
                            t = "toggle",
                            id = "AutoCycle",
                            name = "Training + Snipe Cycle",
                            desc = "Alternate training and sniping",
                        },
                        {
                            t = "slider",
                            id = "CycleTrain",
                            name = "Training Time",
                            min = 5,
                            max = 600,
                            unit = " s",
                        },
                        {
                            t = "slider",
                            id = "CycleSnipes",
                            name = "Snipes per Cycle",
                            min = 1,
                            max = 30,
                            unit = " snipes",
                        },
                    },
                },
                {
                    title = "FARMING",
                    items = {
                        {
                            t = "toggle",
                            id = "AutoSnipe",
                            name = "Auto Snipe",
                            desc = "Shoot the best rarity nonstop",
                        },
                        {
                            t = "toggle",
                            id = "SilentSnipe",
                            name = "Silent Snipe",
                            desc = "Silent remote shots only. Never switches to scope after misses. Turn off to use scope.",
                        },
                        {
                            t = "toggle",
                            id = "AutoTrain",
                            name = "Auto Training",
                            desc = "Train at your own target",
                        },
                        {
                            t = "toggle",
                            id = "AutoTapBoost",
                            name = "Auto Tap x2",
                            desc = "Tap the x2 popup while training",
                        },
                        {
                            t = "toggle",
                            id = "AutoQuest",
                            name = "Auto Daily Quest / Bounty Hunter",
                            desc = "Do quests first, then claim rewards (stage 5+)",
                        },
                        {
                            t = "toggle",
                            id = "AutoCollectIndex",
                            name = "Auto Collect Index",
                            desc = "Catch every missing animal, lowest map first",
                        },
                    },
                },
                {
                    title = "ANIMALS",
                    items = {
                        {
                            t = "toggle",
                            id = "AutoEquipBest",
                            name = "Auto Equip Best",
                            desc = "After catching a new animal",
                        },
                    },
                },
            },
        },
        {
            id = "upg",
            label = "Upgrades",
            sections = {
                {
                    title = "AUTO BUY",
                    items = {
                        {
                            t = "toggle",
                            id = "AutoBuyGun",
                            name = "Auto Buy Gun",
                            desc = "Next gun in the shop (goes to the shop)",
                        },
                        {
                            t = "toggle",
                            id = "AutoUpTarget",
                            name = "Auto Upgrade Target",
                            desc = "Training target on your farm",
                        },
                        {
                            t = "toggle",
                            id = "AutoUpFarm",
                            name = "Auto Upgrade Farm",
                            desc = "More animal slots",
                        },
                    },
                },
            },
        },
        {
            id = "rew",
            label = "Rewards",
            sections = {
                {
                    title = "CLAIMS",
                    items = {
                        {
                            t = "toggle",
                            id = "AutoIndex",
                            name = "Auto Index",
                            desc = "Claim trails of completed maps",
                        },
                        {
                            t = "toggle",
                            id = "AutoReroll",
                            name = "Auto Free Reroll",
                            desc = "Free reroll only, for luck quests at 0",
                        },
                        {
                            t = "toggle",
                            id = "AutoOffline",
                            name = "Auto Offline",
                            desc = "Claim offline earnings",
                        },
                    },
                },
            },
        },
        {
            id = "sell",
            label = "Sell",
            sections = {
                {
                    title = "SELL WITH INCOME /S",
                    items = {
                        {
                            t = "toggle",
                            id = "AutoSellIncome",
                            name = "Sell with Income /s",
                            desc = "Auto sell animals below the income limit",
                        },
                        {
                            t = "num",
                            id = "SellIncome",
                            name = "Income Limit ($/s)",
                            desc = "Type a number: 500, 10K, 2.5M, 1B",
                        },
                        {
                            t = "slider",
                            id = "SellIncomeEvery",
                            name = "Sell Interval",
                            min = 5,
                            max = 600,
                            unit = " s",
                        },
                    },
                },
                {
                    title = "SELL ALL",
                    items = {
                        {
                            t = "toggle",
                            id = "AutoSellAll",
                            name = "Sell All",
                            desc = "Auto sell every animal not on your farm",
                        },
                        {
                            t = "slider",
                            id = "SellAllEvery",
                            name = "Sell All Interval",
                            min = 5,
                            max = 600,
                            unit = " s",
                        },
                    },
                },
            },
        },
        {
            id = "set",
            label = "Settings",
            sections = {
                {
                    title = "INTERFACE",
                    items = {
                        {
                            t = "toggle",
                            id = "PetPopup",
                            name = "Catch Popup",
                            desc = "Animal card in the bottom right",
                        },
                    },
                },
                {
                    title = "SYSTEM",
                    items = {
                        { t = "toggle", id = "AntiAFK", name = "Anti-AFK", desc = "Avoid idle kicks" },
                        {
                            t = "toggle",
                            id = "HideOtherPets",
                            name = "Hide Others Pets",
                            desc = "Hide animals of other players (client only)",
                        },
                    },
                },
            },
        },
    }

    function Features.StageOptions()
        local result = { "Highest reachable", "All reachable" }
        local stages = getLoadedStages()
        table.sort(stages, function(a, b)
            return a.i < b.i
        end)
        for _, stage in ipairs(stages) do
            result[#result + 1] = tostring(stage.i)
        end
        return result
    end

    table.insert(tabDefinitions, 2, {
        id = "kaitun",
        label = "Auto Kaitun",
        sections = {
            {
                title = "Kaitun Progression",
                items = {
                    {
                        t = "toggle",
                        id = "AutoKaitun",
                        name = "Auto Kaitun",
                        desc = "Train/snipe, buy gun, upgrade target & farm, equip best. Controls managed while active.",
                    },
                    {
                        t = "multichoice",
                        id = "KaitunRarities",
                        name = "Kaitun Target Rarities",
                        options = Features.Tiers,
                        desc = "Select multiple exact rarities. Empty = no targets. Snipe filters also apply when enabled.",
                    },
                    {
                        t = "choice",
                        id = "KaitunPriority",
                        name = "Kaitun Target Priority",
                        options = { "Rarest", "Income", "Nearest" },
                        desc = "Rarest prioritizes rarity across all loaded, reachable stages; income breaks ties.",
                    },
                    {
                        t = "slider",
                        id = "KaitunTrainSeconds",
                        name = "Kaitun Training Time",
                        min = 5,
                        max = 600,
                        unit = " s",
                    },
                    { t = "slider", id = "KaitunShots", name = "Kaitun Snipes per Cycle", min = 1, max = 30 },
                    {
                        t = "slider",
                        id = "KaitunGoalStage",
                        name = "Stop at Reach Stage (0 = nonstop)",
                        min = 0,
                        max = 60,
                    },
                    {
                        t = "toggle",
                        id = "KaitunQuests",
                        name = "Kaitun Daily Quests",
                        desc = "Off = prioritize progression; On = prioritize incomplete bounty quests.",
                    },
                    {
                        t = "toggle",
                        id = "KaitunSellOverflow",
                        name = "Kaitun Sell When Full",
                        desc = "Equip best first. Only sell unequipped pets allowed by Sell Protection.",
                    },
                },
            },
        },
    })
    table.insert(tabDefinitions, {
        id = "filter",
        label = "Filters",
        sections = {
            {
                title = "Snipe Filter",
                items = {
                    {
                        t = "toggle",
                        id = "TargetFilter",
                        name = "Enable Snipe Filter",
                        desc = "Filters apply to normal farming AND quests/index. Restrictive filters can block quests.",
                    },
                    {
                        t = "multichoice",
                        id = "TargetRarities",
                        name = "Target Rarities",
                        desc = "Select multiple exact rarities. Empty = no targets; not a minimum-rarity threshold.",
                        options = Features.Tiers,
                    },
                    {
                        t = "text",
                        id = "TargetNames",
                        name = "Animal Name Filter",
                        desc = "Comma-separated name fragments. Empty = all; example: dragon,tiger",
                    },
                    {
                        t = "choice",
                        id = "TargetStage",
                        name = "Target Stage",
                        options = Features.StageOptions(),
                    },
                    {
                        t = "choice",
                        id = "TargetPriority",
                        name = "Target Priority",
                        options = { "Rarity", "Income", "Nearest" },
                    },
                },
            },
            {
                title = "Sell Protection",
                items = {
                    {
                        t = "toggle",
                        id = "ProtectRarePets",
                        name = "Protect Rare Pets",
                        desc = "Applies to Sell All, Sell Income and Kaitun overflow.",
                    },
                    {
                        t = "choice",
                        id = "ProtectTier",
                        name = "Protect Rarity and Above",
                        options = Features.Tiers,
                    },
                    {
                        t = "toggle",
                        id = "ProtectMutations",
                        name = "Protect Mutated Pets",
                        desc = "Uses inventory Mutation field; does not guess pre-catch mutations.",
                    },
                },
            },
        },
    })
    table.insert(tabDefinitions, {
        id = "esp",
        label = "Animal ESP",
        sections = {
            {
                title = "ESP - Loaded Herd Models",
                items = {
                    {
                        t = "toggle",
                        id = "ESPAnimals",
                        name = "Animal ESP",
                        desc = "Loaded HerdView animals only. Shows name, rarity, distance and base income.",
                    },
                    {
                        t = "multichoice",
                        id = "ESPRarities",
                        name = "ESP Rarities",
                        options = Features.Tiers,
                        desc = "Select the exact rarities to display. Multiple selections allowed. Empty = no animals.",
                    },
                    {
                        t = "toggle",
                        id = "ESPUseFilter",
                        name = "ESP Also Apply Snipe Filter",
                        desc = "Optional: also apply the snipe filter. ESP rarity selections still apply.",
                    },
                    {
                        t = "toggle",
                        id = "ESPHighlight",
                        name = "ESP Highlight",
                        desc = "Nearest 25 highlights; label limit can be higher.",
                    },
                    {
                        t = "slider",
                        id = "ESPDistance",
                        name = "ESP Max Distance",
                        min = 100,
                        max = 5000,
                        unit = " studs",
                    },
                    { t = "slider", id = "ESPLimit", name = "ESP Label Limit", min = 5, max = 80 },
                },
            },
        },
    })
    table.insert(tabDefinitions, {
        id = "tools",
        label = "Tools",
        sections = {
            {
                title = "Extra Rewards",
                items = {
                    {
                        t = "toggle",
                        id = "AutoFreeChest",
                        name = "Auto Free Chest",
                        desc = "Checks every 120 seconds until claimed. Group requirements still apply.",
                    },
                },
            },
        },
    })

    table.insert(tabDefinitions, {
        id = "event",
        label = "Blizzard Event",
        sections = {
            {
                title = "Frost Moth Hunting",
                items = {
                    {
                        t = "toggle",
                        id = "AutoFrostMoths",
                        name = "Auto Frost Moths",
                        desc = "Prioritizes reachable moths over regular farming while enabled. No forced weather or range bypass.",
                    },
                    {
                        t = "choice",
                        id = "FrostMothKind",
                        name = "Frost Moth Type",
                        options = { "All", "Normal", "Gold", "Ruby", "Rainbow" },
                    },
                    {
                        t = "slider",
                        id = "FrostShotInterval",
                        name = "Frost Shot Interval",
                        min = 1,
                        max = 10,
                        unit = " s",
                    },
                },
            },
            {
                title = "Milestone Rewards",
                items = {
                    {
                        t = "toggle",
                        id = "AutoFrostClaim",
                        name = "Auto Claim Blizzard Rewards",
                        desc = "Claims earned milestones in order while near the Frost Machine. Does not unlock unearned rewards.",
                    },
                },
            },
            {
                title = "Frost Machine",
                items = {
                    {
                        t = "inventory",
                        id = "FrostPetId",
                        name = "Frost Inventory Pet",
                        desc = "Select an owned pet by name or picture. No ID entry needed.",
                    },
                    {
                        t = "choice",
                        id = "FrostRollStep",
                        name = "Frost Roll Cost",
                        options = Features.FrostStepOptions,
                    },
                    {
                        t = "toggle",
                        id = "AutoFrostRoll",
                        name = "Auto Roll Frost Mutation",
                        desc = "Spends Frost Shards on the selected pet every 8 seconds near the machine. Stops on Frost. No Robux purchases.",
                    },
                },
            },
        },
    })

    -- Predictable navigation; Settings stays last and there is no Home page.
    local tabOrder = {
        farm = 1,
        kaitun = 2,
        filter = 3,
        esp = 4,
        upg = 5,
        rew = 6,
        sell = 7,
        tools = 8,
        event = 9,
        set = 10,
    }
    table.sort(tabDefinitions, function(left, right)
        return (tabOrder[left.id] or 100) < (tabOrder[right.id] or 100)
    end)

    local controls = {}
    local statusLabel, sessionLabel, eventLabel
    local rebuilding = false
    local syncingControls = false
    local syncPending = false
    local buildWindow
    local itemDefinitions = {}
    for _, tab in ipairs(tabDefinitions) do
        for _, section in ipairs(tab.sections) do
            for _, item in ipairs(section.items) do
                itemDefinitions[item.id] = item
            end
        end
    end
    local lastNotifications = {}

    -- All visible notifications are rendered by the library itself.
    local function notify(title, content, kind, duration)
        title, content = translate(title), translate(content)
        local signature = title .. "\0" .. content
        local timestamp = os.clock()
        if lastNotifications[signature] and timestamp - lastNotifications[signature] < 0.8 then
            return
        end
        lastNotifications[signature] = timestamp
        for key, at in pairs(lastNotifications) do
            if timestamp - at > 15 then
                lastNotifications[key] = nil
            end
        end
        local ok, err = pcall(function()
            Library:SetNotification({
                Title = title,
                Content = content,
                Type = kind or "info",
                Delay = duration or 4,
            })
        end)
        if not ok then
            State.LastNotificationError = tostring(err)
        end
    end

    local function report(title, content, kind)
        if title ~= "Caught" then
            appendLog("MENU %s: %s", tostring(title), tostring(content))
        end
        notify(title, content, kind)
    end

    function State.OnReport(title, content, kind)
        -- Catch events have their own library notification; avoid duplicate cards.
        if title == "Caught" then
            return
        end
        report(title, content, kind or "success")
    end

    function State.OnCatch(pet)
        if not State.Running or not State.PetPopup then
            return
        end
        local content = string.format(
            "%s [%s] x%s\nMutation: %s | Income: $%s/s",
            tostring(pet.name or "Animal"),
            tostring(pet.tier or "Common"),
            tostring(pet.scale or 1),
            tostring(pet.mutation or "Normal"),
            formatCompactNumber(pet.cash or 0)
        )
        -- Even the catch card is a normal native notification, not a custom popup.
        notify("Caught", content, "success", 5)
    end

    -- VLHLIB returns arrays from ALL dropdowns, including single-choice ones.
    -- Its constructor and Set method can invoke callbacks too.
    local function normalizeControlValue(item, value)
        if item.t == "inventory" then
            if type(value) == "table" then
                value = value[1]
            end
            if type(value) ~= "string" and type(value) ~= "number" then
                return nil
            end
            return tostring(value)
        elseif item.t == "choice" then
            if type(value) == "table" then
                value = value[1]
            end
            if type(value) ~= "string" then
                return nil
            end
            for _, option in ipairs(item.options or {}) do
                if option == value then
                    return value
                end
            end
            return nil
        elseif item.t == "multichoice" then
            return Features.NormalizeESPRarities(value)
        elseif item.t == "toggle" then
            return value == true
        elseif item.t == "slider" then
            local number = tonumber(value)
            if not number or number ~= number or math.abs(number) == math.huge then
                return nil
            end
            return math.clamp(math.floor(number + 0.5), item.min, item.max)
        end
        return value
    end

    local function valuesEqual(item, first, second)
        if item.t == "multichoice" then
            return table.concat(Features.NormalizeESPRarities(first), ",")
                == table.concat(Features.NormalizeESPRarities(second), ",")
        end
        if item.t == "num" then
            return tostring(first) == tostring(second)
        end
        return normalizeControlValue(item, first) == normalizeControlValue(item, second)
    end

    local function syncControls()
        if not State.Running or rebuilding or syncingControls then
            return
        end
        syncingControls = true
        for id, control in pairs(controls) do
            local item = itemDefinitions[id]
            if item and type(control.Set) == "function" then
                local desired = State[id]
                local ok, current = false, nil
                if type(control.Get) == "function" then
                    ok, current = pcall(control.Get)
                end
                if not ok or not valuesEqual(item, current, desired) then
                    -- Setter callbacks are ignored during sync. Delayed callbacks
                    -- with the same canonical value are ignored by setValue too.
                    pcall(control.Set, desired)
                end
            end
        end
        syncingControls = false
    end

    local function requestControlSync()
        if syncPending or not State.Running then
            return
        end
        syncPending = true
        task.defer(function()
            syncPending = false
            syncControls()
        end)
    end
    Features.RequestUI = requestControlSync

    local function setValue(item, value)
        if not State.Running or rebuilding or syncingControls then
            return
        end
        local importingConfig = Library.Loading == true or Library.AutoLoading == true
        if importingConfig and not Features.NativeConfigImport then
            -- Restore manual values before applying the native config, regardless
            -- of the order in which the library imports feature flags.
            Features.EndKaitun()
            Features.NativeConfigImport = true
            State.ConfigLoading = true
        end
        value = normalizeControlValue(item, value)
        if value == nil then
            return
        end
        -- Equality MUST be checked before the Kaitun lock: constructor/setter
        -- callbacks are not user changes and must never trigger a rebuild loop.
        if valuesEqual(item, State[item.id], value) then
            return
        end
        if Features.KaitunSnapshot and Features.KaitunSnapshot[item.id] ~= nil then
            notify("Kaitun", "This control is managed by Kaitun. Turn Kaitun off to edit it.", "warning")
            requestControlSync()
            return
        end
        if
            item.id == "AutoFrostRoll"
            and value
            and not importingConfig
            and not Features.FrostSelectedPet()
        then
            notify("Frost Machine", "Choose an owned pet from the inventory first.", "warning")
            requestControlSync()
            return
        end
        if item.id == "FrostPetId" and not importingConfig then
            -- Changing a pet is a selection, never approval to spend on it.
            State.AutoFrostRoll = false
            requestControlSync()
        end
        State[item.id] = value
        if item.id == "AutoKaitun" and not importingConfig then
            Features.UpdateKaitun()
            requestControlSync()
        end
        if item.id == "ESPAnimals" and not value then
            Features.ClearESP()
        end
        if item.id == "SilentSnipe" then
            State.onLine = false
            State.miss = 0
            State.mode = 1
            if value then
                task.defer(function()
                    if State.Running and State.SilentSnipe then
                        exitScope()
                    end
                end)
            end
        end
        if importingConfig then
            return
        end
        if item.t == "toggle" then
            report(item.name, value and "enabled" or "disabled", "info")
            if
                (item.id == "AutoSnipe" or item.id == "AutoTrain")
                and State.AutoSnipe
                and State.AutoTrain
                and not State.AutoCycle
            then
                report("Heads up", "use Training + Snipe Cycle to do both", "warning")
            end
        else
            local displayValue = type(value) == "table"
                    and (#value > 0 and table.concat(value, ", ") or "None")
                or tostring(value)
            if item.id == "FrostPetId" then
                local pet = Features.FrostSelectedPet()
                displayValue = pet and tostring(pet.Animal or pet.Name or "Pet")
                    or "None / waiting for inventory"
            end
            report(item.name, "set to " .. displayValue, "info")
        end
    end

    local function buildFrostInventory(section, item, tabFrame)
        local ui = {
            tabFrame = tabFrame,
            labels = {},
            ids = {},
            pets = {},
            petsById = {},
            selectedId = "",
            busy = false,
            tokenById = {},
            nextToken = 0,
        }
        local selector
        selector = section:AddDropdown({
            Name = "Choose Frost Pet",
            Description = "Owned inventory pets, sorted by income. Search by name or mutation. No ID entry required.",
            Search = true,
            Options = {},
            Empty = "Waiting for inventory / no pets owned",
            Callback = function(value)
                if ui.busy or rebuilding or syncingControls or not State.Running then
                    return
                end
                local label = type(value) == "table" and value[1] or value
                if type(label) ~= "string" or not ui.ids[label] then
                    return
                end
                -- Ignore callbacks queued before a refresh or another selection.
                local current = selector and selector.Get()
                current = type(current) == "table" and current[1] or current
                if current ~= label then
                    return
                end
                -- Native Set schedules callbacks too: a programmatic refresh is
                -- not a new selection and must not schedule another refresh.
                if tostring(State.FrostPetId or "") == ui.ids[label] then
                    return
                end
                setValue(item, ui.ids[label])
                ui.Refresh(true)
            end,
        })
        ui.selector = selector
        ui.summary = section:AddLabel({
            Text = "Inventory is loading. Select a pet to preview it; selection does not spend shards.",
        })
        ui.preview = section:AddMedia({
            Name = "SelectedFrostPet",
            Shape = "square",
            Width = 160,
            Fit = "contain",
            Caption = "Selected pet",
            Image = "",
        })
        ui.preview:SetVisible(false)
        function ui.Render(force)
            if ui.busy or not State.Running then
                return
            end
            -- Leave inactive tabs alone; rebuild once when the event tab is opened.
            if not force and ui.tabFrame and ui.tabFrame.Visible == false then
                return
            end
            local key = tostring(Features.FrostInventoryVersion or 0)
                .. ":"
                .. tostring(State.FrostPetId)
                .. ":"
                .. tostring(Modules.Icons)
                .. ":"
                .. tostring(Modules.FrostConfig)
                .. ":"
                .. tostring(State.AutoFrostRoll)
            if not force and ui.lastKey == key then
                return
            end
            ui.busy = true
            local dataVersion = Features.FrostInventoryVersion or 0
            local optionsChanged = false
            if ui.lastDataVersion ~= dataVersion then
                ui.pets = Features.FrostInventoryPets()
                ui.labels, ui.ids, ui.petsById = {}, {}, {}
                local options = {}
                for _, pet in ipairs(ui.pets) do
                    local id = tostring(pet.Id)
                    if not ui.tokenById[id] then
                        ui.nextToken = ui.nextToken + 1
                        ui.tokenById[id] = ui.nextToken
                    end
                    ui.petsById[id] = pet
                    local label = Features.FrostInventoryLabel(pet, ui.tokenById[id])
                    ui.labels[id], ui.ids[label] = label, id
                    options[#options + 1] = label
                end
                optionsChanged = not ui.options or #options ~= #ui.options
                if not optionsChanged then
                    for index, label in ipairs(options) do
                        if label ~= ui.options[index] then
                            optionsChanged = true
                            break
                        end
                    end
                end
                ui.options = options
                ui.lastDataVersion = dataVersion
            end
            local selected = tostring(State.FrostPetId or "")
            if State.FrostInventoryReady and selected ~= "" and not ui.labels[selected] then
                -- A sold/removed pet must not silently become another pet.
                State.FrostPetId = ""
                State.AutoFrostRoll = false
                selected = ""
                Features.FrostLastAction =
                    "Selected pet is no longer owned. Auto roll stopped; select another pet."
                if Features.RequestUI then
                    Features.RequestUI()
                end
            end
            if State.FrostInventoryReady and selected == "" then
                State.AutoFrostRoll = false
            end
            ui.selectedId = selected
            if optionsChanged then
                selector.Refresh(ui.options, true)
            end
            local currentSelection = selector.Get()
            local currentLabel = type(currentSelection) == "table" and currentSelection[1] or currentSelection
            if ui.labels[selected] then
                if currentLabel ~= ui.labels[selected] then
                    selector.Set({ ui.labels[selected] })
                end
            elseif currentLabel ~= nil then
                selector.Clear()
            end
            ui.summary.Set(
                ui.labels[selected]
                        and ("Selected: " .. ui.labels[selected] .. "\nRolling may replace this pet's current mutation. Review the shard cost first.")
                    or (
                        selected ~= "" and "Restoring saved pet selection; waiting for inventory."
                        or "No pet selected. Choose from the dropdown to see its picture. Selection does not spend shards."
                    )
            )
            local pet = ui.petsById[selected]
            ui.previewPetId = pet and selected or nil
            ui.preview:SetVisible(pet ~= nil)
            if pet then
                local image, offset, size = Features.FrostInventorySprite(pet)
                local imageKey = tostring(image) .. ":" .. tostring(pet.Animal or pet.Name)
                if ui.imageKey ~= imageKey then
                    ui.preview:SetImage(image or "")
                    ui.preview.Image.ImageRectOffset = offset or Vector2.new(0, 0)
                    ui.preview.Image.ImageRectSize = size or Vector2.new(0, 0)
                    ui.imageKey = imageKey
                end
                local animal = tostring(pet.Animal or pet.Name or "Animal")
                ui.preview:SetCaption(
                    image and (animal .. " | " .. tostring(pet.Mutation or "None"))
                        or (animal .. " | Image unavailable")
                )
                ui.summary.Set(
                    "Selected: "
                        .. ui.labels[selected]
                        .. " | "
                        .. Features.FrostInventoryEligibility(pet)
                        .. "\nPicture uses the game's base creature sprite. Rolling may replace this pet's current mutation."
                )
            else
                -- Hide/clear the old preview; never show another pet as fallback.
                if ui.imageKey ~= nil then
                    ui.preview:SetImage("")
                    ui.preview.Image.ImageRectOffset = Vector2.new(0, 0)
                    ui.preview.Image.ImageRectSize = Vector2.new(0, 0)
                    ui.imageKey = nil
                end
                ui.preview:SetCaption("No pet selected")
            end
            ui.lastKey = key
            ui.busy = false
        end
        function ui.Refresh(force)
            local ok, err = pcall(ui.Render, force)
            if not ok then
                ui.busy = false
                ui.lastKey = nil
                State.LastInventoryError = tostring(err)
            end
        end
        section:AddButton({
            Name = "Clear Frost Pet Selection",
            Callback = function()
                setValue(item, "")
                ui.Refresh(true)
            end,
        })
        section:AddButton({
            Name = "Refresh Pet Inventory",
            Callback = function()
                Features.FrostInventoryVersion = (Features.FrostInventoryVersion or 0) + 1
                ui.Refresh(true)
                fireRemote("EggAction", "Sync")
            end,
        })
        -- Use VLHLIB's native config registry. Persist the stable ID, never a
        -- display label, row index, list ordering, or separate custom JSON file.
        Library.Elements["VeloriaHub.FrostPetId"] = {
            Owner = selector,
            Get = function()
                return tostring(State.FrostPetId or "")
            end,
            Set = function(value)
                if type(value) == "table" then
                    value = value[1]
                end
                setValue(item, tostring(value or ""))
                ui.Refresh(true)
            end,
            Encode = function(value)
                return tostring(value or "")
            end,
            Decode = function(value)
                return value
            end,
        }
        controls[item.id] = {
            Get = function()
                return ui.selectedId
            end,
            Set = function()
                ui.Refresh(true)
            end,
        }
        Features.RefreshFrostInventory = ui.Refresh
        Features.FrostInventoryController = ui
        ui.Refresh(true)
    end

    buildWindow = function()
        if Window then
            return
        end -- CreateWindow is called exactly once per execution.
        rebuilding = true
        Library.Unloaded = false
        controls = {}
        State.ESPRarities = Features.NormalizeESPRarities(State.ESPRarities)
        Features.StartupCheckpoint("09 - creating library window")
        Window = Library:CreateWindow({
            Title = "Snipe For Animal",
            Description = "https://discord.gg/GrWpVXbWfj",
            ["Tab Width"] = 160,
            SizeUi = UDim2.fromOffset(858, 560),
            VLHFooter = "Premium V1.1",
            Keybind = Enum.KeyCode.F12,
            FontMode = "Minecraft",
        })
        if type(Window.SetBubbleTitle) == "function" then
            Window:SetBubbleTitle("Veloria Hub")
        end
        State.menuOpen = true
        local icons = {
            farm = "crosshair",
            upg = "arrow-up",
            rew = "gift",
            sell = "dollar-sign",
            set = "settings",
            kaitun = "bot",
            filter = "filter",
            esp = "eye",
            tools = "wrench",
            event = "snowflake",
        }
        Features.StartupCheckpoint("10 - window ready; building controls in batches")
        local controlsBuilt = 0
        for _, tabInfo in ipairs(tabDefinitions) do
            Features.StartupCheckpoint("building tab: " .. tabInfo.id)
            local tab =
                Window:AddTab({ Name = translate(tabInfo.label), Icon = icons[tabInfo.id], Locked = false })
            for _, sectionInfo in ipairs(tabInfo.sections) do
                local section = tab:AddSection({ Name = translate(sectionInfo.title) })
                for _, item in ipairs(sectionInfo.items) do
                    controlsBuilt = controlsBuilt + 1
                    if controlsBuilt % 4 == 0 then
                        task.wait()
                    end
                    if not State.Running then
                        return
                    end
                    local config = {
                        Flag = "VeloriaHub." .. item.id,
                        Name = translate(item.name),
                        Description = item.desc and translate(item.desc) or nil,
                        Default = State[item.id],
                        Callback = function(value)
                            setValue(item, value)
                        end,
                    }
                    if item.t == "toggle" then
                        controls[item.id] = section:AddToggle(config)
                    elseif item.t == "slider" then
                        config.Min, config.Max, config.Increment = item.min, item.max, 1
                        config.Suffix = translate(item.unit or "")
                        controls[item.id] = section:AddSlider(config)
                    elseif item.t == "choice" then
                        config.Options = item.options
                        controls[item.id] = section:AddDropdown(config)
                    elseif item.t == "multichoice" then
                        config.Options = item.options
                        config.Multi = true
                        config.Default = Features.NormalizeESPRarities(State[item.id])
                        controls[item.id] = section:AddDropdown(config)
                    elseif item.t == "inventory" then
                        buildFrostInventory(section, item, tab.Frame)
                    elseif item.t == "text" then
                        config.Placeholder = "Empty = all"
                        controls[item.id] = section:AddInput(config)
                    elseif item.t == "num" then
                        local input
                        config.Default, config.Placeholder = tostring(State[item.id]), "500, 10K, 2.5M, 1B"
                        config.Callback = function(text)
                            local value = parseCompactNumber(text)
                            if not value or value < 0 or value ~= value or value == math.huge then
                                notify(item.name, "Enter a valid number: 500, 10K, 2.5M, 1B", "warning")
                                if input then
                                    input.Set(tostring(State[item.id]))
                                end
                                return
                            end
                            setValue(item, value)
                            if input then
                                input.Set(tostring(State[item.id]))
                            end
                        end
                        input = section:AddInput(config)
                        controls[item.id] = input
                    end
                end
            end
            if tabInfo.id == "esp" then
                local presets = tab:AddSection({ Name = "ESP Rarity Selection" })
                presets:AddButton({
                    Name = "Select All ESP Rarities",
                    Callback = function()
                        setValue(
                            { id = "ESPRarities", name = "ESP Rarities", t = "multichoice" },
                            Features.Tiers
                        )
                        requestControlSync()
                    end,
                })
                presets:AddButton({
                    Name = "Clear ESP Rarities",
                    Callback = function()
                        setValue({ id = "ESPRarities", name = "ESP Rarities", t = "multichoice" }, {})
                        Features.ClearESP()
                        requestControlSync()
                    end,
                })
            end
            if tabInfo.id == "event" then
                local info = tab:AddSection({ Name = "Blizzard Status" })
                eventLabel = info:AddParagraph({
                    Title = "Blizzard / FrostWeather",
                    Text = "Loading event information...",
                })
                info:AddParagraph({
                    Title = "How it works",
                    Text = "Shoot frost moths during Blizzard for Frost Shards. Reach Snow (stage 6) to use the Frost Machine. Milestones require 1, 3, 5, 10, 20 and 30 rolls. The supplied game config ends this event on December 19, 2026 at 13:00 UTC; the live config is authoritative. All hub users can access this tab.",
                })
                local actions = tab:AddSection({ Name = "Event Actions" })
                actions:AddButton({
                    Name = "Teleport to Frost Machine",
                    Callback = function()
                        local ok, text = Features.FrostMachineTeleport()
                        notify("Blizzard", text, ok and "success" or "warning")
                    end,
                })
                actions:AddButton({
                    Name = "Claim Next Blizzard Reward",
                    Callback = function()
                        local ok, text = Features.ClaimFrostReward()
                        Features.FrostLastAction = text
                        if not ok then
                            notify("Blizzard Reward", text, "warning")
                        end
                    end,
                })
                actions:AddButton({
                    Name = "Use Best Unequipped Eligible Pet",
                    Callback = function()
                        local config = Modules.FrostConfig
                        if not config or type(config.chance) ~= "function" then
                            notify("Frost Machine", "Event modules are not ready.", "warning")
                            return
                        end
                        local best
                        for _, pet in ipairs(State.pets) do
                            if
                                pet.Id
                                and not pet.Equipped
                                and not pet.NoSell
                                and pet.Mutation ~= config.Target
                            then
                                local ok, chance = pcall(config.chance, pet.Animal, pet.Mutation, false, 1)
                                if
                                    ok
                                    and chance
                                    and chance > 0
                                    and (not best or (tonumber(pet.Cash) or 0) > (tonumber(best.Cash) or 0))
                                then
                                    best = pet
                                end
                            end
                        end
                        if not best then
                            notify("Frost Machine", "No eligible unequipped pet found.", "warning")
                            return
                        end
                        setValue(itemDefinitions.FrostPetId, tostring(best.Id))
                        requestControlSync()
                        notify(
                            "Frost Machine",
                            "Selected "
                                .. tostring(best.Animal or best.Name or best.Id)
                                .. ". Review the pet and shard cost before rolling.",
                            "info"
                        )
                    end,
                })
                actions:AddButton({
                    Name = "Roll Frost Once (Spends Shards)",
                    Callback = function()
                        local ok, text = Features.RollFrostMutation()
                        Features.FrostLastAction = text
                        if not ok then
                            notify("Frost Machine", text, "warning")
                        end
                    end,
                })
                actions:AddButton({
                    Name = "Refresh Blizzard Status",
                    Callback = function()
                        notify("Blizzard", Features.FrostStatus(), "info", 10)
                    end,
                })
            end
            if tabInfo.id == "tools" then
                local travel = tab:AddSection({ Name = "Teleport" })
                for _, destination in ipairs({ "My Farm", "Training Target", "Shooting Line", "Gun Shop" }) do
                    travel:AddButton({
                        Name = destination,
                        Callback = function()
                            local ok, message = Features.Teleport(destination)
                            notify("Teleport", message, ok and "success" or "warning")
                        end,
                    })
                end
                local actions = tab:AddSection({ Name = "Actions & Diagnostics" })
                actions:AddButton({
                    Name = "Equip Best Now",
                    Callback = function()
                        equipBestPets()
                        notify("Pets", "EquipBest request completed.", "info")
                    end,
                })
                actions:AddButton({
                    Name = "Claim Free Chest Now",
                    Callback = function()
                        local ok, message = Features.ClaimChest()
                        notify("Free Chest", message, ok and "info" or "warning")
                    end,
                })
                actions:AddButton({
                    Name = "Check Game Compatibility",
                    Callback = function()
                        notify("Diagnostics", Features.Diagnostics(), "info", 10)
                    end,
                })
                actions:AddParagraph({
                    Title = "Dump limitations",
                    Text = "Catch mutation/size is not exposed on HerdView models before shooting. Mutation filtering only protects pets from selling. ESP only shows loaded animals.",
                })
            end
            if tabInfo.id == "set" then
                local session = tab:AddSection({ Name = "Session Statistics" })
                sessionLabel =
                    session:AddParagraph({ Title = "Session", Text = "Loading session statistics..." })
                statusLabel = session:AddLabel({ Text = "State: " .. tostring(State.status) })
                local interface = tab:AddSection({ Name = "Menu" })
                interface:AddKeybind({
                    Flag = "VeloriaHub.MenuKey",
                    Name = "Menu Key",
                    Default = Enum.KeyCode[State.MenuKey] or Enum.KeyCode.RightControl,
                    Callback = function(key)
                        if typeof(key) == "EnumItem" then
                            State.MenuKey = key.Name
                            report("Menu Key", key.Name, "info")
                        end
                    end,
                })
                local configSection = tab:AddSection({ Name = "Configuration" })
                -- This builds the library's own save/load, auto-load/auto-save,
                -- refresh, deletion and import/export UI.
                configSection:AddConfigManager({
                    Name = "Veloria Hub Configs",
                    AutoLoad = true,
                    AutoLoadDelay = 1.2,
                })
                local systemSection = tab:AddSection({ Name = "Script Controls" })
                systemSection:AddButton({
                    Name = "Save Log",
                    Callback = function()
                        local ok = saveLog()
                        notify(
                            "Log",
                            ok and "Log saved." or "Could not save the log.",
                            ok and "success" or "error"
                        )
                    end,
                })
                systemSection:AddButton({
                    Name = "Stop Script",
                    Callback = function()
                        notify("Veloria Hub", "Script stopped.", "info")
                        environment.SFATestStop()
                    end,
                })
            end
        end
        rebuilding = false
        Features.StartupCheckpoint("11 - menu controls ready")
    end

    buildWindow()
    connectManaged(userInputService.InputBegan, function(input, processed)
        if processed or input.UserInputType ~= Enum.UserInputType.Keyboard then
            return
        end
        if userInputService:GetFocusedTextBox() then
            return
        end
        -- If the selected shortcut is F12, let the native library handler do
        -- the toggle. Handling it twice would immediately close the window.
        if input.KeyCode == Enum.KeyCode.F12 then
            return
        end
        if State.Running and Window and input.KeyCode == Enum.KeyCode[State.MenuKey] then
            Window:Toggle()
        end
    end)

    local frames = 0
    connectManaged(runService.RenderStepped, function()
        frames = frames + 1
    end)
    task.spawn(function()
        local at = os.clock()
        while State.Running do
            task.wait(1)
            if not State.Running then
                break
            end
            if Features.NativeConfigImport and Library.Loading ~= true and Library.AutoLoading ~= true then
                Features.NativeConfigImport = nil
                State.ConfigLoading = false
                Features.UpdateKaitun()
                requestControlSync()
            end
            -- Library sets Unloaded when its built-in close dialog is confirmed.
            if Library.Unloaded and not rebuilding then
                environment.SFATestStop()
                break
            end
            if Features.RefreshFrostInventory then
                Features.RefreshFrostInventory(false)
            end
            if eventLabel then
                local ok, text = pcall(Features.FrostStatus)
                if ok then
                    pcall(eventLabel.Set, text)
                end
            end
            local elapsed = math.max(os.clock() - at, 0.001)
            local fps = math.floor(frames / elapsed + 0.5)
            frames, at = 0, os.clock()
            local ping = 0
            pcall(function()
                ping = math.floor(localPlayer:GetNetworkPing() * 1000)
            end)
            local seconds = math.floor(os.clock() - sessionStartedAt)
            if sessionLabel then
                pcall(
                    sessionLabel.Set,
                    string.format(
                        "Session: %02d:%02d | FPS: %d | Ping: %d ms\nMoney: $%s | Snipes: %d",
                        math.floor(seconds / 60),
                        seconds % 60,
                        fps,
                        ping,
                        formatCompactNumber(getNumericAttribute("Money")),
                        State.kills
                    )
                )
            end
            if statusLabel then
                pcall(
                    statusLabel.Set,
                    translate("State: ")
                        .. translate(State.waitText or State.status)
                        .. " | Kaitun: "
                        .. tostring(State.kaitunState or "Off")
                        .. " | Library: "
                        .. tostring(Features.LibrarySource)
                )
            end
        end
    end)
    report("Veloria Hub", "Script Loaded, Oh Hi Bru", "success")
    if game.PlaceId ~= EXPECTED_PLACE_ID then
        notify("Warning", "wrong game (PlaceId)", "warning", 7)
    end
end)

if not uiLoaded then
    appendLog("VLHLIB UI ERROR: %s", tostring(uiLoadError))
    State.LastError = tostring(uiLoadError)
    environment.ADONIS_SFA_ERROR = State.LastError
    environment.SFATestStop()
    return
end

Features.StartupCheckpoint("12 - UI ready; loading game modules")
Features.StartGameModules()
Features.StartupCheckpoint("13 - starting feature workers")
Features.StartupComplete = true

connectRemoteEvent("FreeChestClaim", function(result)
    if result == "claimed" then
        reportAction("Free Chest", "Reward claimed successfully.")
    elseif result == "join" and State.OnReport then
        State.OnReport("Free Chest", "Join the community through the game Free Chest menu first.", "warning")
    end
end)
task.spawn(function()
    while State.Running do
        local ok, err = pcall(Features.RefreshESP)
        if not ok then
            Features.ClearESP()
            if not Features.ESPErrorAt or os.clock() - Features.ESPErrorAt > 30 then
                Features.ESPErrorAt = os.clock()
                if State.OnReport then
                    State.OnReport("ESP", tostring(err), "error")
                end
            end
        end
        task.wait(math.max(0.25, State.ESPRefresh))
    end
    Features.ClearESP()
end)
task.spawn(function()
    while State.Running do
        if
            State.AutoFreeChest
            and not getPlayerAttribute("FreeChestClaimed")
            and os.clock() >= (Features.NextChest or 0)
        then
            Features.NextChest = os.clock() + 120
            pcall(Features.ClaimChest)
        end
        task.wait(2)
    end
end)

-- 14. Startup diagnostics and background workers
local executorName = "?"

if Executor.identify then
    local ok27, identify = pcall(Executor.identify)

    if ok27 then
        executorName = tostring(identify)
    end
end

appendLog(
    "test_v11 | PlaceId %s v%s | %s | %s",
    formatInteger(game.PlaceId),
    formatInteger(game.PlaceVersion),
    executorName,
    describePlayerStats()
)

local executorDiagnostics = {}

for _, value61 in ipairs({
    "writefile",
    "readfile",
    "isfile",
    "makefolder",
    "asset",
    "request",
    "clipboard",
    "firesignal",
    "getconnections",
    "click",
    "identity",
}) do
    executorDiagnostics[#executorDiagnostics + 1] = value61 .. "=" .. (Executor[value61] and "yes" or "NO")
end

appendLog(
    "API: %s | touch=%s keyboard=%s mouse=%s",
    table.concat(executorDiagnostics, " "),
    tostring(userInputService.TouchEnabled),
    tostring(userInputService.KeyboardEnabled),
    tostring(userInputService.MouseEnabled)
)

local viewportSize5 = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize

if viewportSize5 then
    appendLog("Screen %.0fx%.0f", viewportSize5.X, viewportSize5.Y)
end

appendLog(
    "Module: Eggs=%s ShotCutscene=%s Scope=%s AnimalIndex=%s",
    tostring(Modules.Eggs ~= nil),
    tostring(Modules.ShotCutscene ~= nil),
    tostring(Modules.Scope ~= nil),
    tostring(Modules.AnimalIndex ~= nil)
)

if game.PlaceId ~= EXPECTED_PLACE_ID then
    appendLog("WRONG GAME: expected PlaceId %s", formatInteger(134649509355224))
end

fireRemote("EggAction", "Sync")

pcall(function()
    runService:BindToRenderStep("SFA_Aim", Enum.RenderPriority.Camera.Value + 2, function() end)
end)

local function startWorker(workerName, worker)
    task.spawn(function()
        local ok28, result20 = pcall(worker)

        if not ok28 then
            appendLog("%s ERROR: %s", workerName, tostring(result20))
            if State.OnReport then
                pcall(State.OnReport, workerName, tostring(result20), "error")
            end
        end
    end)
end

startWorker("Herd", function()
    local now9

    while State.Running do
        local ok29, result21 = pcall(function()
            local watchReachEdge, want2 = getRecentWantedStage()
            local sniping2 = State.sniping
            local isRecentlySniping = sniping2

            if sniping2 then
                local snipeWasRecent = os.clock() - State.sniping < 2
                local shouldKeepWatch = snipeWasRecent

                if snipeWasRecent then
                    local usesSilentMode = getSilentSnipe() ~= "scope"
                    local canWatchRemoteHerds = usesSilentMode

                    if usesSilentMode then
                        local i8 = Modules.Herd and want2 and want2.i and not isCutsceneQuiet()
                        canWatchRemoteHerds = i8
                    end

                    shouldKeepWatch = canWatchRemoteHerds
                end

                isRecentlySniping = shouldKeepWatch
            end

            if isRecentlySniping and not hasRenderedHerdInStage(want2) then
                now9 = now9 or os.clock()

                if os.clock() - now9 >= 1.5 and os.clock() >= (State.watchAt or 0) then
                    State.watchAt = os.clock() + TIMING.WatchEvery
                    local watchedStageIds = { want2.i }

                    for _, value62 in ipairs(getWatchedStageIds(watchReachEdge)) do
                        if value62 ~= want2.i then
                            watchedStageIds[#watchedStageIds + 1] = value62
                        end
                    end

                    while #watchedStageIds > 6 do
                        table.remove(watchedStageIds)
                    end

                    fireRemote("HerdWatch", watchedStageIds)
                    local herdList = remotes:FindFirstChild("HerdList")
                    local count10 = 0

                    if herdList then
                        local ok30, result22 = pcall(herdList.InvokeServer, herdList, want2.i)

                        if ok30 and type(result22) == "table" then
                            for _, value63 in pairs(result22) do
                                cacheHerdEntry(value63)
                                count10 = count10 + 1
                            end
                        end
                    end

                    if State.watchTop ~= want2.i then
                        local i9 = want2.i

                        State.watched = true
                        State.watchTop = i9

                        appendLog(
                            "Stage %s not rendered (edge=%.0f): received %d herd entries from server",
                            tostring(want2.name),
                            watchReachEdge,
                            count10
                        )
                    end
                end
            elseif not isRecentlySniping or State.watchTop then
                now9 = nil

                if State.watchTop and (not want2 or hasRenderedHerdInStage(want2)) then
                    State.watchTop = nil
                end
            else
                now9 = nil
            end

            for key21, value64 in pairs(herdEntries) do
                if caughtHerdIds[key21] or not getHerdPosition(value64) then
                    herdEntries[key21] = nil
                end
            end
        end)

        if not ok29 and not State.herdErr then
            State.herdErr = true
            appendLog("Herd ERROR: %s", tostring(result21))
        end

        task.wait(0.5)
    end

    if State.watched then
        pcall(function()
            fireRemote("HerdWatch", getWatchedStageIds((getReachableStage())))
        end)
    end
end)

startWorker("Pets", function()
    local flag3 = false

    while State.Running do
        if State.HideOtherPets then
            flag3 = true
            local ok31, result23 = pcall(hideOtherPlayersPets)

            if not ok31 and not State.hideErr then
                State.hideErr = true
                appendLog("Hide Other Pets ERROR: %s", tostring(result23))
            end
        elseif flag3 then
            flag3 = false
            restorePetVisibility()
        end

        task.wait(0.5)
    end

    if flag3 then
        restorePetVisibility()
    end
end)

startWorker("Tap", function()
    while State.Running do
        local autoTapBoost = State.AutoTapBoost

        local afkStation = autoTapBoost

        afkStation = autoTapBoost and getPlayerAttribute("AfkTraining") and findPlayerGui("AfkStation")

        if afkStation and afkStation.Enabled then
            for _, value65 in ipairs(afkStation:GetChildren()) do
                local isTapPopup = value65.Name == "Tap"

                local button = isTapPopup
                button = isTapPopup and value65:FindFirstChild("Button")

                if button and not handledTapPopups[value65] then
                    handledTapPopups[value65] = true
                    task.wait(TIMING.TapDelay)

                    if value65.Parent then
                        local afkBoostUntil = getPlayerAttribute("AfkBoostUntil")
                        State.tapMethod = State.tapMethod or 1
                        local tapMethod = activateButton(button, State.tapMethod, false)

                        local tapConfirmed = tapMethod

                        tapConfirmed = tapMethod
                            and waitUntil(function()
                                return getPlayerAttribute("AfkBoostUntil") ~= afkBoostUntil
                            end, 1.5)

                        appendLog(
                            "TAP x2: %s, click=%s",
                            tapConfirmed and "OK" or "NOT CONFIRMED",
                            tapMethod and buttonActivationMethods[tapMethod][1] or "unavailable"
                        )

                        if tapMethod and not tapConfirmed then
                            State.tapMethod = tapMethod % 3 + 1
                        end
                    end
                end
            end
        end

        for key22 in pairs(handledTapPopups) do
            if key22.Parent == nil then
                handledTapPopups[key22] = nil
            end
        end

        task.wait(0.1)
    end
end)

startWorker("Skip", function()
    while State.Running do
        if State.SilentSnipe and isCutsceneQuiet() and Modules.ShotCutscene then
            local ok32, cancel = pcall(Modules.ShotCutscene.cancel)

            if not ok32 and not State.skipErr then
                State.skipErr = true
                appendLog("Skip cutscene ERROR: %s", tostring(cancel))
            end
        end

        task.wait(0.1)
    end
end)

startWorker("Side", function()
    while State.Running do
        local ok33, result24 = pcall(function()
            if State.AutoEquipBest and State.newPet then
                State.newPet = false
                equipBestPets()
            end

            processAutomaticSelling()

            if State.AutoIndex and hasIntervalElapsed("index", 20) then
                claimCompletedIndexTrails()
            end

            if State.AutoQuest and os.clock() >= (actionCooldowns.quest or 0) then
                actionCooldowns.quest = os.clock() + (processDailyQuestRewards() == false and 30 or 2)
            end

            if State.AutoOffline and hasIntervalElapsed("offline", 600) then
                fireRemote("OfflineEarnings", "claim")
            end
        end)

        if not ok33 then
            appendLog("Side worker ERROR: %s", tostring(result24))
            task.wait(2)
        end

        task.wait(0.25)
    end
end)

startWorker("Main", function()
    while State.Running do
        local ok34, result25 = pcall(runFarmStep)

        if not ok34 then
            appendLog("Main worker ERROR: %s", tostring(result25))
            task.wait(1)
        end
        -- Always give the scheduler a turn, including early-return success paths.
        task.wait(0.05)
    end
end)

startWorker("Blizzard", function()
    while State.Running do
        local ok, err = pcall(function()
            if State.ConfigLoading or not Features.FrostAvailable() then
                return
            end
            if State.AutoFrostClaim and os.clock() >= (Features.NextFrostClaim or 0) then
                Features.NextFrostClaim = os.clock() + 5
                local _, message = Features.ClaimFrostReward()
                Features.FrostLastAction = message
            end
            if
                State.AutoFrostRoll
                and not State.AutoFrostMoths
                and os.clock() >= (Features.NextFrostRoll or 0)
            then
                Features.NextFrostRoll = os.clock() + 8
                local _, message = Features.RollFrostMutation()
                Features.FrostLastAction = message
            end
        end)
        if not ok then
            Features.FrostRequestBusy = nil
            Features.FrostLastAction = "Event error: " .. tostring(err)
        end
        task.wait(1)
    end
end)

startWorker("Save", function()
    while State.Running do
        if logDirty and os.clock() >= (Features.NextLogSaveAt or 0) then
            Features.NextLogSaveAt = os.clock() + 10
            saveLog()
        end

        task.wait(2)
    end
end)
