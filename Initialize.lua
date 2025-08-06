local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Wait for game to load
if not game:IsLoaded() then
	game.Loaded:Wait()
end

local player = Players.LocalPlayer or Players.PlayerAdded:Wait()

-- Constants
local REQUIRED_EVENTS = {
	-- Game events
	"GameStart",
	"GameEndEvent",
	"DiceRollEvent",
	"PawnClickEvent",
	"StartGameEvent",
	"DiceRollResult",
	"TimerUpdate",
	"TurnTimerWarning",

	-- Lobby events
	"CreateRoom",
	"JoinRoom",
	"UpdateRooms",
	"LeaveRoom",
	"SystemNotification"
}

local MODULE_NAMES = {
	"LoadingScreen",
	"NotificationService",
	"LobbyManagerClient"
}

local MAX_RETRIES = 3
local RETRY_DELAY = 1
local MODULE_LOAD_TIMEOUT = 5

-- Helper Functions
local function findModule(UIScripts, moduleName, attempt)
	local moduleScript = UIScripts:FindFirstChild(moduleName)
	if moduleScript then
		return moduleScript
	end

	if attempt < MAX_RETRIES then
		task.wait(RETRY_DELAY)
		return findModule(UIScripts, moduleName, attempt + 1)
	end

	return nil
end

local function loadModule(UIScripts, moduleName)
	local startTime = tick()
	local moduleScript = findModule(UIScripts, moduleName, 1)

	if not moduleScript then
		warn(string.format("[CLIENT] Module not found after %d attempts: %s", MAX_RETRIES, moduleName))
		return nil
	end

	local success, result = pcall(function()
		return require(moduleScript)
	end)

	if success then
		print(string.format("[CLIENT] Successfully loaded module: %s", moduleName))
		return result
	else
		warn(string.format("[CLIENT] Failed to require module %s: %s", moduleName, tostring(result)))
		return nil
	end
end

local function ensureRemoteEvent(name)
	local event = ReplicatedStorage:FindFirstChild(name)
	if not event then
		event = Instance.new("RemoteEvent")
		event.Name = name
		event.Parent = ReplicatedStorage
		print(string.format("[CLIENT] Created RemoteEvent: %s", name))
	else
		print(string.format("[CLIENT] Found existing event: %s", name))
	end
	return event
end

local function ensureRemoteEvents()
	print("[CLIENT] Creating RemoteEvents...")
	for _, eventName in ipairs(REQUIRED_EVENTS) do
		ensureRemoteEvent(eventName)
	end
end

local function verifyRequiredEvents()
	for _, eventName in ipairs(REQUIRED_EVENTS) do
		if not ReplicatedStorage:FindFirstChild(eventName) then
			warn(string.format("[CLIENT] Critical event missing: %s", eventName))
			return false
		end
	end
	print("[CLIENT] All required events verified")
	return true
end

local function initializeClient()
	print("[CLIENT] Starting initialization...")

	-- Step 1: Ensure and verify events
	ensureRemoteEvents()
	if not verifyRequiredEvents() then
		error("[CLIENT] Failed to verify required events")
	end

	-- Step 2: Find UIScripts folder with timeout
	local startTime = tick()
	local UIScripts

	repeat
		UIScripts = script.Parent:FindFirstChild("UIScripts")
		if not UIScripts then
			task.wait(0.1)
		end
	until UIScripts or (tick() - startTime > MODULE_LOAD_TIMEOUT)

	if not UIScripts then
		error("[CLIENT] Failed to find UIScripts folder")
	end

	-- Step 3: Load required modules
	local modules = {}
	for _, moduleName in ipairs(MODULE_NAMES) do
		modules[moduleName] = loadModule(UIScripts, moduleName)
		if not modules[moduleName] then
			error(string.format("[CLIENT] Failed to load critical module: %s", moduleName))
		end
	end

	-- Step 4: Create service instances
	local notificationService = modules.NotificationService.new()
	if not notificationService then
		error("[CLIENT] Failed to create NotificationService instance")
	end

	local success = pcall(function()
		notificationService:init(player)
	end)

	if not success then
		error("[CLIENT] Failed to initialize NotificationService")
	end

	-- Step 5: Initialize loading screen
	local loadingScreen = modules.LoadingScreen.new()
	if not loadingScreen then
		error("[CLIENT] Failed to create LoadingScreen instance")
	end

	loadingScreen:show()

	-- Step 6: Initialize lobby with loading progress
	task.spawn(function()
		local retryCount = 0
		local lobbyInitialized = false

		loadingScreen:updateProgress(0.2, "Initializing system...")
		task.wait(0.3)

		loadingScreen:updateProgress(0.4, "Loading resources...")
		task.wait(0.3)

		loadingScreen:updateProgress(0.6, "Preparing lobby...")

		-- Initialize lobby with retries
		repeat
			local initSuccess, initResult = pcall(function()
				return modules.LobbyManagerClient:Initialize()
			end)

			if initSuccess and initResult then
				lobbyInitialized = true
				print("[CLIENT] Lobby initialized successfully")
				break
			end

			retryCount += 1
			if retryCount < MAX_RETRIES then
				warn(string.format("[CLIENT] Lobby initialization attempt %d failed", retryCount))
				task.wait(RETRY_DELAY)
			end
		until retryCount >= MAX_RETRIES or lobbyInitialized

		if not lobbyInitialized then
			loadingScreen:hide()
			notificationService:show("Error", "Failed to initialize lobby", "error")
			error("[CLIENT] Failed to initialize lobby after maximum attempts")
			return
		end

		loadingScreen:updateProgress(0.8, "Finalizing...")
		task.wait(0.3)
		loadingScreen:updateProgress(1, "Ready!")
		task.wait(0.3)
		loadingScreen:hide()
	end)

	-- Step 7: Set up event connections
	local connections = {}

	-- Game start connection
	local gameStartSuccess, gameStartConnection = pcall(function()
		return ReplicatedStorage.GameStart.OnClientEvent:Connect(function(roomId)
			print("[CLIENT] Game start event received for room:", roomId)
			local gameLoadingScreen = modules.LoadingScreen.new()
			gameLoadingScreen:show()

			task.spawn(function()
				-- Loading sequence
				for i, msg in ipairs({
					{0.2, "Preparing game board..."},
					{0.4, "Loading pawns..."},
					{0.6, "Setting up game..."},
					{0.8, "Synchronizing..."},
					{1.0, "Ready!"}
					}) do
					gameLoadingScreen:updateProgress(msg[1], msg[2])
					task.wait(0.3)
				end
				gameLoadingScreen:hide()
			end)
		end)
	end)

	if gameStartSuccess then
		table.insert(connections, gameStartConnection)
	end

	-- Notification connection
	local notifySuccess, notifyConnection = pcall(function()
		return ReplicatedStorage.SystemNotification.OnClientEvent:Connect(function(title, message, type)
			notificationService:show(title, message, type)
		end)
	end)

	if notifySuccess then
		table.insert(connections, notifyConnection)
	end

	-- Cleanup on script destruction
	script.Destroying:Connect(function()
		print("[CLIENT] Cleaning up connections...")
		for _, connection in ipairs(connections) do
			if connection then
				connection:Disconnect()
			end
		end
	end)

	print("[CLIENT] Initialization completed successfully")
end

-- Start initialization with error handling
local success, err = pcall(initializeClient)
if not success then
	warn("[CLIENT] Initialization failed:", err)
end