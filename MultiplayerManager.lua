local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local ServerScriptService = game:GetService("ServerScriptService")

local MultiplayerManager = {
	Rooms = {},
	PlayerRooms = {},
	CreatingRoom = {},
	Events = {},
	joiningPlayers = {}
}

local COLORS = {"Red", "Green", "Blue", "Yellow"}

function MultiplayerManager:Initialize()
	-- Initialize state tables
	self.Events = {}
	self.Rooms = {}
	self.PlayerRooms = {}
	self.CreatingRoom = {}
	self.joiningPlayers = {}

	-- Wait for LobbyGry
	local maxAttempts = 10
	local attempts = 0
	while not workspace:FindFirstChild("LobbyGry") and attempts < maxAttempts do
		task.wait(0.1)
		attempts += 1
	end

	if not workspace:FindFirstChild("LobbyGry") then
		warn("[MultiplayerManager] LobbyGry not found in workspace after waiting")
		return false
	end

	-- Define events
	local EVENTS = {
		"CreateRoom",
		"JoinRoom",
		"LeaveRoom",
		"UpdateRooms",
		"StartGame", 
		"GameModeSelected",
		"StartGameEvent",
		"SystemNotification",
		"GameEndEvent"
	}

	-- Initialize events
	for _, name in ipairs(EVENTS) do
		local event = ReplicatedStorage:FindFirstChild(name)
		if not event then
			event = Instance.new("RemoteEvent")
			event.Name = name
			event.Parent = ReplicatedStorage
		end
		self.Events[name] = event
	end

	-- Set up event connections
	local success, err = pcall(function()
		-- Handle room creation
		self.Events.CreateRoom.OnServerEvent:Connect(function(player, roomData)
			if not player then return end

			if type(roomData) ~= "table" then
				warn("[MultiplayerManager] Invalid room data format received:", roomData)
				self.Events.SystemNotification:FireClient(
					player,
					"Error",
					"Invalid room data format",
					"error"
				)
				return
			end

			local roomId = self:createRoom(player, roomData)
			if roomId then 
				self:broadcastRoomsList() 
			end
		end)

		-- Handle room joining
		self.Events.JoinRoom.OnServerEvent:Connect(function(player, roomData)
			if not player or not roomData or not roomData.roomId then return end

			local success, message = self:joinRoom(player, roomData)
			if success then
				self.Events.JoinRoom:FireClient(player, {
					success = true, 
					roomId = roomData.roomId, 
					message = message
				})
				self:broadcastRoomsList()
			else
				self.Events.SystemNotification:FireClient(player, "Error", message, "error")
			end
		end)

		-- Handle room leaving
		self.Events.LeaveRoom.OnServerEvent:Connect(function(player, roomId)
			if not player then return end

			roomId = roomId or self.PlayerRooms[player.UserId]
			if roomId then
				self:leaveRoom(player, roomId)
				self:broadcastRoomsList()
			end
		end)

		-- Handle room updates
		self.Events.UpdateRooms.OnServerEvent:Connect(function(player)
			if not player then return end
			self:broadcastRoomsList()
		end)

		-- Handle game start
		self.Events.StartGameEvent.OnServerEvent:Connect(function(player, roomId)
			if not player then return end

			roomId = roomId or self.PlayerRooms[player.UserId]
			if not roomId then
				self.Events.SystemNotification:FireClient(player, "Error", "Not in a room", "error")
				return
			end

			local canStart, message = self:canStartGame(roomId)
			if not canStart then
				self.Events.SystemNotification:FireClient(player, "Error", message, "error")
				return
			end

			local room = self.Rooms[roomId]
			if not room or room.host ~= player then
				self.Events.SystemNotification:FireClient(player, "Error", "Only the host can start the game", "error")
				return
			end

			if self:startGame(roomId) then
				self:broadcastRoomsList()

				for _, p in ipairs(room.players) do
					if p and p.Parent then
						self.Events.SystemNotification:FireClient(
							p,
							"Success",
							"Game has started!",
							"success"
						)
					end
				end
			else
				self.Events.SystemNotification:FireClient(player, "Error", "Failed to start game", "error")
			end
		end)

		-- Handle player lifecycle
		Players.PlayerRemoving:Connect(function(player)
			if not player then return end
			self:handlePlayerLeaving(player)
			self:broadcastRoomsList()
		end)

		Players.PlayerAdded:Connect(function(player)
			if not player then return end

			task.wait(1)
			local roomData = self:getPublicRoomData()
			self.Events.UpdateRooms:FireClient(player, roomData)
		end)
	end)

	if not success then
		warn("[MultiplayerManager] Failed to set up event connections:", err)
		return false
	end

	-- Start maintenance tasks
	task.spawn(function()
		while true do
			task.wait(30)
			self:cleanupEmptyRooms()
			self:broadcastRoomsList()
		end
	end)

	task.spawn(function()
		while true do
			task.wait(5)
			self:broadcastRoomsList()
		end
	end)

	-- Initial cleanup and broadcast
	self:cleanupEmptyRooms()
	self:broadcastRoomsList()

	print("[MultiplayerManager] Initialized successfully")
	return true
end

function MultiplayerManager:cleanupRoomPlayers(room)
	if not room or not room.players then return end

	-- Remove null/invalid players
	local cleanPlayers = {}
	for _, player in ipairs(room.players) do
		if player and player.Parent then
			table.insert(cleanPlayers, player)
		end
	end
	room.players = cleanPlayers

	-- Ensure host is valid
	if not room.host or not room.host.Parent then
		if #cleanPlayers > 0 then
			room.host = cleanPlayers[1]
		else
			room.host = nil
		end
	end
end

function MultiplayerManager:assignPlayerColor(room)
	if not room or not room.players then
		warn("[MultiplayerManager] Invalid room provided for color assignment")
		return nil
	end

	-- Get used colors
	local usedColors = {}
	for _, player in ipairs(room.players) do
		local color = player:GetAttribute("PlayerColor")
		if color then
			usedColors[color] = true
		end
	end

	-- Find first available color
	for _, color in ipairs(COLORS) do
		if not usedColors[color] then
			return color
		end
	end

	warn("[MultiplayerManager] No available colors found")
	return nil
end

function MultiplayerManager:getAvailableColors(room)
	local availableColors = {}

	-- Create copy of COLORS array
	for _, color in ipairs(COLORS) do
		table.insert(availableColors, color)
	end

	-- Remove used colors
	if room and room.players then
		for _, player in ipairs(room.players) do
			local playerColor = player:GetAttribute("PlayerColor")
			if playerColor then
				for i, color in ipairs(availableColors) do
					if color == playerColor then
						table.remove(availableColors, i)
						break
					end
				end
			end
		end
	end

	return availableColors
end

function MultiplayerManager:waitForCharacter(player, timeout)
	timeout = timeout or 10
	local startTime = tick()

	-- Handle already loaded character
	if player.Character and player.Character:FindFirstChild("HumanoidRootPart") then
		return player.Character, player.Character.HumanoidRootPart
	end

	-- Wait for character to load
	local connection
	local characterLoaded = false

	connection = player.CharacterAdded:Connect(function(character)
		if characterLoaded then return end
		local humanoidRootPart = character:WaitForChild("HumanoidRootPart", 5)
		if humanoidRootPart then
			characterLoaded = true
		end
	end)

	-- Wait with timeout
	while not characterLoaded and (tick() - startTime < timeout) do
		task.wait(0.1)
		if player.Character and player.Character:FindFirstChild("HumanoidRootPart") then
			characterLoaded = true
			break
		end
	end

	if connection then
		connection:Disconnect()
	end

	if characterLoaded and player.Character then
		return player.Character, player.Character:FindFirstChild("HumanoidRootPart")
	end

	return nil, nil
end

function MultiplayerManager:teleportPlayerToRoom(player, room)
	-- Basic checks
	if not player or not room then
		warn("[MultiplayerManager] Invalid player or room for teleportation")
		return false, "Invalid player or room"
	end

	-- Ensure map exists
	if not room.map then
		warn("[MultiplayerManager] Room map not found, creating...")
		local success = self:createRoomMap(room)
		if not success then
			return false, "Failed to create room map"
		end
	end

	local homeBase = room.map:FindFirstChild("HomeBase")
	if not homeBase then
		warn("[MultiplayerManager] HomeBase not found in map")
		return false, "HomeBase not found in map"
	end

	local playerColor = player:GetAttribute("PlayerColor")
	if not playerColor then
		warn("[MultiplayerManager] Player color not set for:", player.Name)
		return false, "Player color not set"
	end

	-- Find spawn point
	local homeFolder = homeBase:FindFirstChild(playerColor .. "Home")
	if not homeFolder then
		warn("[MultiplayerManager] Home folder not found for color:", playerColor)
		return false, "Home folder not found for color: " .. playerColor
	end

	local spawnPoint = homeFolder:FindFirstChild("Position1")
	if not spawnPoint then
		warn("[MultiplayerManager] Spawn position not found")
		return false, "Spawn position not found"
	end

	-- Wait for character
	local character, rootPart = self:waitForCharacter(player, 15)
	if not character or not rootPart then
		warn("[MultiplayerManager] Failed to load character for:", player.Name)
		return false, "Failed to load character"
	end

	-- Perform teleportation
	local success, err = pcall(function()
		rootPart.CFrame = spawnPoint.CFrame + Vector3.new(0, 3, 0)
		rootPart.Anchored = true

		-- Brief anchoring for stability
		task.spawn(function()
			task.wait(0.5)
			if rootPart and rootPart.Parent then
				rootPart.Anchored = false
			end
		end)
	end)

	if not success then
		warn("[MultiplayerManager] Teleportation failed:", err)
		return false, "Teleportation failed"
	end

	return true, "Teleported successfully"
end

function MultiplayerManager:startGame(roomId)
	local room = self.Rooms[roomId]
	if not room then
		warn("[MultiplayerManager] Room not found:", roomId)
		return false
	end

	-- Check minimum player requirement
	if #room.players < 2 then
		self.Events.SystemNotification:FireClient(
			room.host,
			"Cannot Start",
			"At least 2 players are needed to start the game",
			"error"
		)
		return false
	end

	-- Initialize game components
	local success, errorMessage = pcall(function()
		-- 1. Verify and setup map
		if not room.map then
			warn("[MultiplayerManager] Room map not found, attempting to create...")
			if not self:createRoomMap(room) then
				error("Failed to create room map")
			end
		end

		-- 2. Initialize FieldSetup for this room
		local FieldSetup = require(game.ServerScriptService.FieldSetup)
		if not FieldSetup:initialize(room.map) then
			error("Failed to initialize FieldSetup")
		end

		-- 3. Initialize DiceManager
		local DiceManager = require(game.ServerScriptService.DiceManager)
		if not DiceManager:initialize() then
			error("Failed to initialize DiceManager")
		end

		-- 4. Setup pawns on the board
		local PawnManager = require(game.ServerScriptService.PawnManager)
		if not PawnManager:setupGamePawns(room) then
			error("Failed to setup pawns")
		end

		-- 5. Set up game state
		local gameState = ReplicatedStorage:WaitForChild("GameState")
		room.gameInProgress = true
		gameState.GameInProgress.Value = true
		gameState.RoomID.Value = roomId
		gameState.Winner.Value = ""

		-- 6. Set first player
		if #room.players > 0 then
			local firstPlayer = room.players[1]
			if firstPlayer then
				local color = firstPlayer:GetAttribute("PlayerColor")
				if color then
					gameState.CurrentPlayer.Value = color
				end
			end
		end

		-- 7. Initialize timers
		local TimerManager = require(game.ServerScriptService.TimerManager)
		TimerManager:CreateRoomTimer(roomId)
		TimerManager:StartGameTimer(roomId)
		TimerManager:StartTurnTimer(roomId)

		-- 8. Notify all players
		for _, player in ipairs(room.players) do
			if player and player.Parent then
				self.Events.StartGame:FireClient(player)
				self.Events.SystemNotification:FireClient(
					player,
					"Game Started",
					"The game has begun! First player's turn.",
					"success"
				)
			end
		end
	end)

	-- Handle any errors during initialization
	if not success then
		warn("[MultiplayerManager] Failed to start game:", errorMessage)

		-- Clean up if initialization failed
		room.gameInProgress = false
		local gameState = ReplicatedStorage:FindFirstChild("GameState")
		if gameState then
			gameState.GameInProgress.Value = false
			gameState.RoomID.Value = ""
		end

		-- Notify players about failure
		for _, player in ipairs(room.players) do
			if player and player.Parent then
				self.Events.SystemNotification:FireClient(
					player,
					"Error",
					"Failed to start the game. Please try again.",
					"error"
				)
			end
		end

		return false
	end

	print("[MultiplayerManager] Game started successfully in room:", roomId)
	return true
end

function MultiplayerManager:canStartGame(roomId)
	local room = self.Rooms[roomId]
	if not room then
		return false, "Room does not exist"
	end

	if room.gameInProgress then
		return false, "Game is already in progress"
	end

	if #room.players < 2 then
		return false, "Need at least 2 players to start"
	end

	return true, "Ready to start"
end

function MultiplayerManager:createRoomMap(room)
	if not room then return false end

	print("[MultiplayerManager] Creating map for room:", room.id)

	local mapTemplate = game.ServerStorage:FindFirstChild("MapTemplate")
	if not mapTemplate then
		warn("[MultiplayerManager] MapTemplate not found in ServerStorage")
		return false
	end

	-- Calculate map position
	local roomCount = self:getRoomCount()
	local basePosition = Vector3.new(2000, 0, 2000)
	local offset = Vector3.new(1000 * roomCount, 0, 0)
	local mapPosition = basePosition + offset

	-- Clone and position the map
	local mapInstance = mapTemplate:Clone()
	mapInstance.Name = "Room_" .. room.id

	if not mapInstance.PrimaryPart then
		warn("[MultiplayerManager] MapTemplate missing PrimaryPart")
		mapInstance:Destroy()
		return false
	end

	mapInstance:SetPrimaryPartCFrame(CFrame.new(mapPosition))
	mapInstance:SetAttribute("RoomId", room.id)

	-- Initialize FieldSetup for the map
	local FieldSetup = require(game.ServerScriptService.FieldSetup)
	local success = FieldSetup:initialize(mapInstance)
	if not success then
		warn("[MultiplayerManager] Failed to initialize fields for map")
		mapInstance:Destroy()
		return false
	end

	-- Parent map to workspace
	mapInstance.Parent = workspace
	room.map = mapInstance

	print("[MultiplayerManager] Map created and initialized successfully for room:", room.id)
	return true
end

function MultiplayerManager:cleanupEmptyRooms()
	for roomId, room in pairs(self.Rooms) do
		-- Clean up room players first
		self:cleanupRoomPlayers(room)

		-- Remove empty rooms if no players and room is older than 60 seconds
		local isNewRoom = tick() - (room.created or 0) < 60
		if #room.players == 0 and not isNewRoom then
			if room.map and room.map.Parent == workspace then
				pcall(function()
					room.map:Destroy()
				end)
			end
			self.Rooms[roomId] = nil
			print("[MultiplayerManager] Removed empty room:", roomId)
		end
	end
end

function MultiplayerManager:createRoom(player, roomData)
	if self.CreatingRoom[player.UserId] then
		warn("[MultiplayerManager] Player is already creating a room:", player.Name)
		self.Events.SystemNotification:FireClient(player, "Error", "Room creation already in progress", "error")
		return nil
	end

	if type(roomData) ~= "table" or not roomData.name or roomData.name:match("^%s*$") then
		self.Events.SystemNotification:FireClient(player, "Error", "Invalid room data or name", "error")
		return nil
	end

	self.CreatingRoom[player.UserId] = true
	local roomId = HttpService:GenerateGUID(false)

	print("[MultiplayerManager] Creating new room:", roomId, "Name:", roomData.name)

	local success, result = pcall(function()
		local room = {
			id = roomId,
			name = roomData.name,
			host = player,
			players = {},
			maxPlayers = 4,
			hasPassword = roomData.password and roomData.password ~= "",
			password = roomData.password,
			gameInProgress = false,
			created = tick(),
			map = nil -- Will be created when game starts
		}

		self.Rooms[roomId] = room
		print("[MultiplayerManager] Room created successfully:", roomId)

		self.Events.SystemNotification:FireClient(
			player,
			"Success",
			"Room created successfully! You can now join it from the lobby board.",
			"success"
		)
	end)

	self.CreatingRoom[player.UserId] = nil

	if not success then
		warn("[MultiplayerManager] Room creation failed:", result)
		self.Events.SystemNotification:FireClient(player, "Error", "Failed to create room", "error")
		return nil
	end

	return roomId
end

function MultiplayerManager:getRoomCount()
	local count = 0
	for _ in pairs(self.Rooms) do
		count = count + 1
	end
	return count
end

function MultiplayerManager:joinRoom(player, roomData)
	print("[MultiplayerManager] Join request received from", player.Name, "Data:", roomData)

	-- Check if player is already joining
	if self.joiningPlayers and self.joiningPlayers[player.UserId] then
		return false, "Join already in progress"
	end

	-- Basic validation
	if not player or not roomData or not roomData.roomId then
		return false, "Invalid join request data"
	end

	if self.PlayerRooms[player.UserId] then
		return false, "Already in a room"
	end

	-- Find room
	local room = self.Rooms[roomData.roomId]
	if not room then
		return false, "Room does not exist"
	end

	-- Check password before attempting to join
	if room.hasPassword then
		if not roomData.password then
			return false, "Password required"
		end

		if room.password ~= roomData.password then
			print("[MultiplayerManager] Incorrect password attempt by", player.Name)
			return false, "Incorrect password"
		end
	end

	-- Mark player as joining
	if not self.joiningPlayers then
		self.joiningPlayers = {}
	end
	self.joiningPlayers[player.UserId] = true

	-- Clean room players
	self:cleanupRoomPlayers(room)

	-- Check if can join
	if room.gameInProgress then
		self.joiningPlayers[player.UserId] = nil
		return false, "Game is already in progress"
	end

	if #room.players >= room.maxPlayers then
		self.joiningPlayers[player.UserId] = nil
		return false, "Room is full"
	end

	-- Create room map if it doesn't exist
	if not room.map then
		local success = self:createRoomMap(room)
		if not success then
			self.joiningPlayers[player.UserId] = nil
			return false, "Failed to create room map"
		end
	end

	-- Assign color
	local playerColor = self:assignPlayerColor(room)
	if not playerColor then
		self.joiningPlayers[player.UserId] = nil
		return false, "No colors available"
	end

	-- Set player attributes
	player:SetAttribute("PlayerColor", playerColor)
	player:SetAttribute("RoomId", roomData.roomId)

	-- Add player to room
	table.insert(room.players, player)
	self.PlayerRooms[player.UserId] = roomData.roomId

	-- Set host if none exists
	if not room.host or not room.host.Parent then
		room.host = player
		print("[MultiplayerManager] Set new host:", player.Name)
	end

	-- Try to teleport player
	local success, teleportMessage = self:teleportPlayerToRoom(player, room)
	if not success then
		-- Rollback changes on teleport failure
		warn("[MultiplayerManager] Teleport failed:", teleportMessage)
		for i, p in ipairs(room.players) do
			if p == player then
				table.remove(room.players, i)
				break
			end
		end
		self.PlayerRooms[player.UserId] = nil
		player:SetAttribute("PlayerColor", nil)
		player:SetAttribute("RoomId", nil)
		self.joiningPlayers[player.UserId] = nil
		return false, teleportMessage
	end

	-- Notify other players
	for _, p in ipairs(room.players) do
		if p ~= player and p.Parent then
			self.Events.SystemNotification:FireClient(
				p, 
				"Info", 
				player.Name .. " joined the room!", 
				"info"
			)
		end
	end

	-- Notify joining player
	self.Events.SystemNotification:FireClient(
		player, 
		"Success", 
		"Joined room successfully!", 
		"success"
	)

	-- Send success response
	self.Events.JoinRoom:FireClient(player, {
		success = true,
		roomId = roomData.roomId,
		message = "Joined successfully"
	})

	-- Remove joining flag
	self.joiningPlayers[player.UserId] = nil

	-- Update rooms list
	self:broadcastRoomsList()

	print("[MultiplayerManager] Player successfully joined room:", player.Name)
	return true, "Joined successfully"
end

function MultiplayerManager:leaveRoom(player, roomId)
	-- Retrieve roomId from player if not provided
	roomId = roomId or self.PlayerRooms[player.UserId]
	if not roomId then
		warn("[MultiplayerManager] No roomId provided or found for player:", player.Name)
		return
	end

	-- Verify room existence
	local room = self.Rooms[roomId]
	if not room then
		warn("[MultiplayerManager] Room not found during leave operation:", roomId)
		return
	end

	-- Remove player from room
	self.PlayerRooms[player.UserId] = nil
	player:SetAttribute("PlayerColor", nil)
	player:SetAttribute("RoomId", nil)

	for i, p in ipairs(room.players) do
		if p == player then
			table.remove(room.players, i)
			break
		end
	end

	-- If host leaves, handle host transfer or room removal
	if player == room.host then
		-- Notify remaining players
		for _, p in ipairs(room.players) do
			if p and p.Parent then
				self.PlayerRooms[p.UserId] = nil
				p:SetAttribute("PlayerColor", nil)
				p:SetAttribute("RoomId", nil)

				self.Events.SystemNotification:FireClient(
					p,
					"Room Closed",
					"Host left the game. Returning to lobby.",
					"warning"
				)

				-- Teleport back to lobby
				local lobbySpawn = workspace:FindFirstChild("LobbyGry") and workspace.LobbyGry:FindFirstChild("SpawnPoint")
				if lobbySpawn and p.Character and p.Character:FindFirstChild("HumanoidRootPart") then
					pcall(function()
						p.Character.HumanoidRootPart.CFrame = CFrame.new(lobbySpawn.Position + Vector3.new(0, 3, 0))
					end)
				end
			end
		end

		-- Remove room map
		if room.map and room.map.Parent == workspace then
			pcall(function()
				room.map:Destroy()
			end)
		end

		-- Remove room
		self.Rooms[roomId] = nil
		print("[MultiplayerManager] Room removed due to host leaving:", roomId)
	else
		-- Transfer host if needed
		if #room.players > 0 then
			room.host = room.players[1]
			self:notifyNewHost(room.host)
		else
			-- Room empty, remove it
			if room.map and room.map.Parent == workspace then
				pcall(function()
					room.map:Destroy()
				end)
			end
			self.Rooms[roomId] = nil
			print("[MultiplayerManager] Empty room removed:", roomId)
		end
	end

	-- Update rooms list
	self:broadcastRoomsList()
end

function MultiplayerManager:notifyNewHost(player)
	if not player or not player.Parent then
		warn("[MultiplayerManager] New host is not valid:", player)
		return
	end

	self.Events.SystemNotification:FireClient(player, 
		"New Host",
		"You are now the host of the room.",
		"info"
	)
end

function MultiplayerManager:handleGameEnd(roomId, winnerColor)
	local room = self.Rooms[roomId]
	if not room then return end

	room.gameInProgress = false

	-- Reset game state
	local gameState = ReplicatedStorage:FindFirstChild("GameState")
	if gameState then
		gameState.GameInProgress.Value = false
		gameState.Winner.Value = winnerColor
		gameState.RoomID.Value = ""
	end

	-- Notify all players in room
	for _, player in ipairs(room.players) do
		if player and player.Parent then
			if player:GetAttribute("PlayerColor") == winnerColor then
				self.Events.GameEndEvent:FireClient(player, true) -- Winner
				self.Events.SystemNotification:FireClient(player, 
					"Victory!", 
					"Congratulations! You won the game!", 
					"success"
				)
			else
				self.Events.GameEndEvent:FireClient(player, false) -- Loser
				self.Events.SystemNotification:FireClient(player, 
					"Game Over", 
					winnerColor .. " player won the game!", 
					"info"
				)
			end
		end
	end

	-- Clean up timers
	local TimerManager = require(game.ServerScriptService.TimerManager)
	TimerManager:CleanupRoom(roomId)

	self:broadcastRoomsList()
	print("[MultiplayerManager] Game ended in room:", roomId, "Winner:", winnerColor)
end

function MultiplayerManager:broadcastRoomsList()
	local publicRooms = self:getPublicRoomData()

	for _, player in ipairs(Players:GetPlayers()) do
		if player and player.Parent then
			pcall(function()
				self.Events.UpdateRooms:FireClient(player, publicRooms)
			end)
		end
	end
end

function MultiplayerManager:getPublicRoomData()
	local publicData = {}

	for id, room in pairs(self.Rooms) do
		if not room.isPrivate then
			-- Clean room players before getting data
			self:cleanupRoomPlayers(room)

			local roomData = {
				id = id,
				name = room.name or "Unnamed Room",
				playerCount = #room.players,
				maxPlayers = room.maxPlayers,
				inProgress = room.gameInProgress,
				host = room.host and room.host.Name or "No Host",
				hasPassword = room.hasPassword,
				players = {}
			}

			for _, player in ipairs(room.players) do
				if player and player.Parent then
					table.insert(roomData.players, {
						name = player.Name,
						color = player:GetAttribute("PlayerColor") or "None"
					})
				end
			end

			table.insert(publicData, roomData)
		end
	end

	return publicData
end

function MultiplayerManager:handlePlayerLeaving(player)
	-- Remove player from room creation process
	if self.CreatingRoom[player.UserId] then
		self.CreatingRoom[player.UserId] = nil
	end

	-- Remove from joining process
	if self.joiningPlayers and self.joiningPlayers[player.UserId] then
		self.joiningPlayers[player.UserId] = nil
	end

	-- Find and leave room
	local roomId = self.PlayerRooms[player.UserId]
	if roomId then
		local room = self.Rooms[roomId]
		if room then
			-- Check if player is host
			if room.host == player then
				-- Notify and relocate other players to lobby
				for _, p in ipairs(room.players) do
					if p ~= player and p.Parent then
						-- Teleport player to lobby
						local lobbySpawn = workspace:FindFirstChild("LobbyGry") and workspace.LobbyGry:FindFirstChild("SpawnPoint")
						if lobbySpawn and p.Character and p.Character:FindFirstChild("HumanoidRootPart") then
							pcall(function()
								p.Character.HumanoidRootPart.CFrame = CFrame.new(lobbySpawn.Position + Vector3.new(0, 3, 0))
							end)
						end

						-- Clear player attributes
						self.PlayerRooms[p.UserId] = nil
						p:SetAttribute("RoomId", nil)
						p:SetAttribute("PlayerColor", nil)

						-- Notify player about room closure
						self.Events.SystemNotification:FireClient(
							p,
							"Room Closed",
							"Host left the game. Returning to lobby.",
							"warning"
						)
					end
				end

				-- Remove room map
				if room.map and room.map.Parent == workspace then
					pcall(function()
						room.map:Destroy()
					end)
					print("[MultiplayerManager] Map destroyed for room:", roomId)
				end

				-- Remove room
				self.Rooms[roomId] = nil
			else
				-- Player is not host, just remove them
				self:leaveRoom(player, roomId)
			end
		else
			warn("[MultiplayerManager] Attempted to handle player leaving non-existent room:", roomId)
		end
	end

	-- Clear player attributes
	self.PlayerRooms[player.UserId] = nil
	player:SetAttribute("RoomId", nil)
	player:SetAttribute("PlayerColor", nil)

	-- Update rooms list
	self:broadcastRoomsList()
end

function MultiplayerManager:cleanup()
	-- Clean up all rooms
	for roomId, room in pairs(self.Rooms) do
		if room.map and room.map.Parent == workspace then
			pcall(function()
				room.map:Destroy()
			end)
		end
	end

	-- Clear all tables
	self.Rooms = {}
	self.PlayerRooms = {}
	self.CreatingRoom = {}
	self.joiningPlayers = {}

	-- Clear events
	for _, event in pairs(self.Events) do
		if event then
			pcall(function()
				event:Destroy()
			end)
		end
	end
	self.Events = {}

	print("[MultiplayerManager] Cleanup completed")
end

return MultiplayerManager