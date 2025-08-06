local LobbyManagerServer = {}

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")
local MultiplayerManager = require(ServerScriptService.MultiplayerManager)

-- Constants
local DEBOUNCE_TIME = 1
local UPDATE_INTERVAL = 5
local SPAWN_HEIGHT_OFFSET = 3

-- State
local creatingRoom = false
local debounce = {}


-- Na poczatku kodu LobbyManagerServer dodaj metode IsRoomNameUnique:

function LobbyManagerServer:IsRoomNameUnique(roomName: string): boolean
	if not MultiplayerManager then
		warn("[LobbyManagerServer] MultiplayerManager not available for room name check")
		return false
	end

	local rooms = MultiplayerManager:getPublicRoomData()
	print("[DEBUG] Checking room name uniqueness for:", roomName)

	if type(rooms) ~= "table" then
		warn("[DEBUG] getPublicRoomData did not return a table")
		return true
	end

	for _, room in ipairs(rooms) do
		print("[DEBUG] Comparing with room:", room.name)
		if room.name and type(room.name) == "string" and 
			room.name:lower() == roomName:lower() then
			print("[DEBUG] Found matching room name")
			return false
		end
	end

	print("[DEBUG] Room name is unique")
	return true
end

function LobbyManagerServer:CreateRemoteEvents()
	print("[LobbyManagerServer] Creating remote events...")

	local events = {
		"CreateRoom",
		"JoinRoom",
		"LeaveRoom",
		"UpdateRooms",
		"SystemNotification"
	}

	for _, eventName in ipairs(events) do
		local existing = ReplicatedStorage:FindFirstChild(eventName)
		if not existing then
			local event = Instance.new("RemoteEvent")
			event.Name = eventName
			event.Parent = ReplicatedStorage
			print("[LobbyManagerServer] Created event:", eventName)
		else
			print("[LobbyManagerServer] Event already exists:", eventName)
		end
	end

	-- Wait to ensure events are replicated
	task.wait(0.1)

	-- Verify all events exist
	for _, eventName in ipairs(events) do
		if not ReplicatedStorage:FindFirstChild(eventName) then
			warn("[LobbyManagerServer] Failed to verify event:", eventName)
			return false
		end
	end

	return true
end

local function isValidRoomName(name: string): boolean
	return typeof(name) == "string" and not name:match("^%s*$")
end


function LobbyManagerServer:Initialize()
	if self.initialized then return true end

	print("[LobbyManagerServer] Initializing...")

	-- Initialize required variables
	self.connections = {}

	-- Step 1: Create Board
	local boardSuccess, boardError = pcall(function()
		self:CreateBoard()
	end)

	if not boardSuccess then
		warn("[LobbyManagerServer] Failed to create board:", boardError)
		return false
	end

	-- Verify LobbyGry was created
	if not workspace:FindFirstChild("LobbyGry") then
		warn("[LobbyManagerServer] LobbyGry not found after creation")
		return false
	end

	-- Step 2: Create Remote Events
	local eventsSuccess, eventsError = pcall(function()
		self:CreateRemoteEvents()
	end)

	if not eventsSuccess then
		warn("[LobbyManagerServer] Failed to create remote events:", eventsError)
		return false
	end

	-- Verify critical events exist
	local requiredEvents = {"CreateRoom", "JoinRoom", "LeaveRoom", "UpdateRooms", "SystemNotification"}
	for _, eventName in ipairs(requiredEvents) do
		if not ReplicatedStorage:FindFirstChild(eventName) then
			warn("[LobbyManagerServer] Required event missing:", eventName)
			return false
		end
	end

	-- Step 3: Connect Events
	local connectSuccess, connectError = pcall(function()
		self:ConnectEvents()
	end)

	if not connectSuccess then
		warn("[LobbyManagerServer] Failed to connect events:", connectError)
		return false
	end

	-- Step 4: Start Update Loop
	local loopSuccess, loopError = pcall(function()
		self:StartUpdateLoop()
	end)

	if not loopSuccess then
		warn("[LobbyManagerServer] Failed to start update loop:", loopError)
		return false
	end

	-- Verify critical components
	local criticalComponents = {
		lobby = workspace:FindFirstChild("LobbyGry"),
		spawnPoint = workspace.LobbyGry:FindFirstChild("SpawnPoint"),
		gameBoard = workspace.LobbyGry:FindFirstChild("GameBoard"),
		createButton = workspace.LobbyGry:FindFirstChild("CreateGameButton")
	}

	for name, component in pairs(criticalComponents) do
		if not component then
			warn("[LobbyManagerServer] Critical component missing:", name)
			return false
		end
	end

	self.initialized = true
	print("[LobbyManagerServer] Initialization completed successfully")
	return true
end

function LobbyManagerServer:CreateBoard()
	-- Clean up existing lobby
	local existingLobby = workspace:FindFirstChild("LobbyGry")
	if existingLobby then
		local success, err = pcall(function()
			existingLobby:Destroy()
		end)
		if not success then
			warn("[LobbyManagerServer] Failed to remove existing lobby:", err)
			return false
		else
			print("[LobbyManagerServer] Existing lobby removed successfully")
		end
	end

	-- Create or clone lobby
	local lobby
	local lobbyTemplate = game.ServerStorage:FindFirstChild("LobbyGry")

	if lobbyTemplate then
		local success, result = pcall(function()
			return lobbyTemplate:Clone()
		end)

		if success and result then
			lobby = result
			print("[LobbyManagerServer] Cloned LobbyGry from ServerStorage")
		else
			warn("[LobbyManagerServer] Failed to clone LobbyGry:", result)
			return false
		end
	else
		lobby = Instance.new("Folder")
		lobby.Name = "LobbyGry"
		print("[LobbyManagerServer] Created new LobbyGry folder")
	end

	-- Parent the lobby
	local success, err = pcall(function()
		lobby.Parent = workspace
	end)

	if not success then
		warn("[LobbyManagerServer] Failed to parent lobby to workspace:", err)
		return false
	else
		print("[LobbyManagerServer] LobbyGry parented to workspace")
	end

	-- Create components with error handling
	local components = {
		{
			name = "CreateGameButton",
			creator = function()
				local part = Instance.new("Part")
				part.Name = "CreateGameButton"
				part.Size = Vector3.new(4, 1, 4)
				part.Position = Vector3.new(13.711, 2.365, 1.337)
				part.Anchored = true
				part.BrickColor = BrickColor.new("Bright blue")
				part.Material = Enum.Material.Neon
				part.Transparency = 0.05
				part.Orientation = Vector3.new(0, 180, -90)

				-- Add SurfaceGui for button text
				local surfaceGui = Instance.new("SurfaceGui", part)
				surfaceGui.Face = Enum.NormalId.Top
				surfaceGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud

				local textLabel = Instance.new("TextLabel", surfaceGui)
				textLabel.Size = UDim2.new(1, 0, 1, 0)
				textLabel.BackgroundTransparency = 1
				textLabel.Text = "Create Room"
				textLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
				textLabel.Font = Enum.Font.GothamBold
				textLabel.TextScaled = true
				textLabel.TextStrokeTransparency = 0.5
				textLabel.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)

				-- Add light effect
				local surfaceLight = Instance.new("SurfaceLight", part)
				surfaceLight.Face = Enum.NormalId.Top
				surfaceLight.Brightness = 2
				surfaceLight.Color = Color3.fromRGB(0, 170, 255)

				-- Add ClickDetector for interactions
				local clickDetector = Instance.new("ClickDetector", part)
				clickDetector.MaxActivationDistance = 32

				return part
			end
		},
		{
			name = "GameBoard",
			creator = function()
				local part = Instance.new("Part")
				part.Name = "GameBoard"
				part.Size = Vector3.new(20, 15, 1)
				part.Position = Vector3.new(13.973, 7.865, -14.417)
				part.Anchored = true
				part.BrickColor = BrickColor.new("Dark gray")
				part.Material = Enum.Material.SmoothPlastic
				part.Orientation = Vector3.new(0, 87.907, 0)

				-- Add grid pattern using decals
				local decal = Instance.new("Decal", part)
				decal.Texture = "rbxassetid://7032300543" -- Grid texture
				decal.Face = Enum.NormalId.Top

				-- Add light effect
				local pointLight = Instance.new("PointLight", part)
				pointLight.Brightness = 1.5
				pointLight.Range = 25
				pointLight.Color = Color3.fromRGB(150, 150, 150)

				return part
			end
		},
		{
			name = "SpawnPoint",
			creator = function()
				local part = Instance.new("Part")
				part.Name = "SpawnPoint"
				part.Size = Vector3.new(5, 1, 5)
				part.Position = Vector3.new(-3.737, 0.365, -25.636)
				part.Anchored = true
				part.BrickColor = BrickColor.new("Bright green")
				part.Material = Enum.Material.SmoothPlastic
				part.Orientation = Vector3.new(0, 0, 0)

				-- Add UI display for spawn indication
				local billboardGui = Instance.new("BillboardGui", part)
				billboardGui.Size = UDim2.new(4, 0, 1, 0)
				billboardGui.AlwaysOnTop = true

				local textLabel = Instance.new("TextLabel", billboardGui)
				textLabel.Size = UDim2.new(1, 0, 1, 0)
				textLabel.BackgroundTransparency = 1
				textLabel.Text = "Spawn Here"
				textLabel.TextColor3 = Color3.fromRGB(0, 255, 0)
				textLabel.Font = Enum.Font.GothamBold
				textLabel.TextScaled = true

				-- Add sparkles for effect
				local sparkles = Instance.new("Sparkles", part)
				sparkles.SparkleColor = Color3.fromRGB(0, 255, 0)

				return part
			end
		}
	}


	for _, component in ipairs(components) do
		local existing = lobby:FindFirstChild(component.name)
		if not existing then
			local success, result = pcall(component.creator)
			if success then
				result.Parent = lobby
				print("[LobbyManagerServer] Created component:", component.name, "at position:", result.Position)
			else
				warn("[LobbyManagerServer] Failed to create component:", component.name, "Error:", result)
				return false
			end
		else
			print("[LobbyManagerServer] Component already exists:", component.name)
		end
	end

	-- Verify the critical SpawnPoint
	local spawnPoint = lobby:FindFirstChild("SpawnPoint")
	if spawnPoint then
		print("[LobbyManagerServer] SpawnPoint created successfully at:", spawnPoint.Position)
	else
		warn("[LobbyManagerServer] SpawnPoint creation failed")
		return false
	end

	-- Connect button events at the end
	local buttonSuccess, buttonError = pcall(function()
		self:ConnectButtonEvents()
	end)

	if not buttonSuccess then
		warn("[LobbyManagerServer] Failed to connect button events:", buttonError)
		return false
	else
		print("[LobbyManagerServer] Button events connected successfully")
	end

	return true
end




function LobbyManagerServer:ConnectButtonEvents()
	local button = workspace.LobbyGry:FindFirstChild("CreateGameButton")
	if button and button:FindFirstChild("ClickDetector") then
		button.ClickDetector.MouseClick:Connect(function(player)
			if not debounce[player.UserId] then
				self:HandleCreateRoomClick(player)
			end
		end)
	else
		warn("[LobbyManagerServer] ClickDetector not found on CreateGameButton")
	end
end


function LobbyManagerServer:ConnectEvents()
	-- Clear existing connections
	for _, connection in pairs(self.connections) do
		connection:Disconnect()
	end
	table.clear(self.connections)

	-- Player events
	self:AddConnection(Players.PlayerAdded, function(player)
		self:HandleNewPlayer(player)
	end)

	self:AddConnection(Players.PlayerRemoving, function(player)
		self:HandlePlayerLeaving(player)
	end)

	-- Room events
	self:AddConnection(ReplicatedStorage.CreateRoom.OnServerEvent, function(player, roomData)
		if not creatingRoom and not debounce[player.UserId] then
			self:CreateRoom(player, roomData)
		end
	end)

	self:AddConnection(ReplicatedStorage.JoinRoom.OnServerEvent, function(player, roomData)
		if not debounce[player.UserId] then
			self:JoinRoom(player, roomData)
		end
	end)

	self:AddConnection(ReplicatedStorage.LeaveRoom.OnServerEvent, function(player)
		if not debounce[player.UserId] then
			self:LeaveRoom(player)
		end
	end)
end

function LobbyManagerServer:AddConnection(event, callback)
    table.insert(self.connections, event:Connect(callback))
end

function LobbyManagerServer:HandleNewPlayer(player)
	local lobby = workspace:FindFirstChild("LobbyGry")
	if not lobby then
		warn("[LobbyManagerServer] LobbyGry not found in workspace!")
		return
	end

	local spawnPoint = lobby:FindFirstChild("SpawnPoint")
	if not spawnPoint then
		warn("[LobbyManagerServer] SpawnPoint not found in LobbyGry!")
		return
	end

	local function teleportToSpawn(character)
		if not character then return end

		local humanoidRootPart = character:WaitForChild("HumanoidRootPart", 5)
		if humanoidRootPart then
			humanoidRootPart.CFrame = spawnPoint.CFrame + Vector3.new(0, 3, 0) -- Slight offset to prevent clipping
			print("[LobbyManagerServer] Teleported", player.Name, "to SpawnPoint at", spawnPoint.Position)
		else
			warn("[LobbyManagerServer] HumanoidRootPart not found for player:", player.Name)
		end
	end

	-- Connect to CharacterAdded to handle respawns
	player.CharacterAdded:Connect(function(character)
		teleportToSpawn(character)
	end)

	-- Handle already loaded character
	if player.Character then
		teleportToSpawn(player.Character)
	end
end




function LobbyManagerServer:HandlePlayerLeaving(player: Player)
    debounce[player.UserId] = nil
    self:LeaveRoom(player)
end

function LobbyManagerServer:StartUpdateLoop()
    task.spawn(function()
        while true do
            task.wait(UPDATE_INTERVAL)
            self:SendRoomUpdate()
        end
    end)
end

function LobbyManagerServer:NotifyPlayer(player: Player, title: string, message: string, notificationType: string)
    ReplicatedStorage.SystemNotification:FireClient(player, title, message, notificationType)
end

function LobbyManagerServer:HandleCreateRoomClick(player: Player)
	self:SetDebounce(player, true)
	-- Use CreateRoom instead of LobbyCreateRoom
	ReplicatedStorage.CreateRoom:FireClient(player)
	print("[LobbyManagerServer] Fired CreateRoom event to player:", player.Name)
end

function LobbyManagerServer:CreateRoom(player: Player, roomData: table)
	if creatingRoom then
		warn("[LobbyManager] Room creation already in progress")
		return
	end

	if not isValidRoomName(roomData.name) then
		self:NotifyPlayer(player, "Error", "Please enter a valid room name!", "error")
		return
	end

	-- Dodajmy logowanie przed sprawdzeniem unikalnosci
	print("[DEBUG] Attempting to create room with name:", roomData.name)

	if not self:IsRoomNameUnique(roomData.name) then
		print("[DEBUG] Room name already exists:", roomData.name)
		self:NotifyPlayer(player, "Error", "A room with this name already exists!", "error")
		return
	end

	creatingRoom = true
	self:SetDebounce(player, true)

	-- Przekaz dane do MultiplayerManager
	local success = MultiplayerManager:createRoom(player, roomData)

	if success then
		task.spawn(function()
			self:SendRoomUpdate()
			self:NotifyPlayer(player, "Success", 
				"Room created successfully. You can now join it from the board.", 
				"success")
		end)
	else
		self:NotifyPlayer(player, "Error", "Failed to create room!", "error")
	end

	task.delay(DEBOUNCE_TIME, function()
		creatingRoom = false
		self:SetDebounce(player, false)
	end)
end

function LobbyManagerServer:SetDebounce(player: Player, value: boolean)
    debounce[player.UserId] = value
    if value then
        task.delay(DEBOUNCE_TIME, function()
            debounce[player.UserId] = false
        end)
    end
end

function LobbyManagerServer:JoinRoom(player: Player, roomData: table)
	if not player or not roomData or not roomData.roomId then 
		self:NotifyPlayer(player, "Error", "Invalid room data", "error")
		return 
	end

	self:SetDebounce(player, true)

	local room = MultiplayerManager.Rooms[roomData.roomId]
	if not room then
		self:NotifyPlayer(player, "Error", "This room no longer exists", "error")
		self:SetDebounce(player, false)
		return
	end

	-- Check if room has password
	if room.hasPassword then
		if not roomData.password then
			self:NotifyPlayer(player, "Error", "Password required", "error")
			self:SetDebounce(player, false)
			return
		end

		if room.password ~= roomData.password then
			self:NotifyPlayer(player, "Error", "Incorrect password!", "error")
			self:SetDebounce(player, false)
			return
		end
	end

	local success = MultiplayerManager:joinRoom(player, roomData)
	if success then
		self:SendRoomUpdate()
		self:NotifyPlayer(player, "Success", "Successfully joined the room", "success")
	else
		self:NotifyPlayer(player, "Error", "Failed to join the room", "error")
	end

	self:SetDebounce(player, false)
end

function LobbyManagerServer:LeaveRoom(player: Player)
    if not player then return end

    self:SetDebounce(player, true)

    local roomId = player:GetAttribute("RoomId")
    if roomId then
        MultiplayerManager:leaveRoom(player, roomId)
        self:SendRoomUpdate()
    end
end

function LobbyManagerServer:SendRoomUpdate(specificPlayer: Player?)
	local rooms = MultiplayerManager:getPublicRoomData()

	if specificPlayer then
		task.spawn(function()
			ReplicatedStorage.UpdateRooms:FireClient(specificPlayer, rooms) -- Zmienione z LobbyUpdateRooms
		end)
	else
		task.spawn(function()
			for _, player in ipairs(Players:GetPlayers()) do
				ReplicatedStorage.UpdateRooms:FireClient(player, rooms) -- Zmienione z LobbyUpdateRooms
			end
		end)
	end
end

return LobbyManagerServer