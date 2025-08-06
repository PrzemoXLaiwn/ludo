local GameManager = {}

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

function GameManager:initialize(gameState)
	if not gameState then
		warn("[GameManager] GameState not provided!")
		return false
	end

	self.gameState = gameState
	self.players = {"Red", "Green", "Blue", "Yellow"}
	self.currentPlayerIndex = 1
	self.isProcessingTurn = false
	self.isChangingTurn = false
	self.turnQueue = {}
	self.activeTurns = {}

	-- Initialize game state
	self:initializeGameState()

	-- Load required managers
	self.TimerManager = require(script.Parent.TimerManager)
	self.MultiplayerManager = require(script.Parent.MultiplayerManager)
	self.PawnManager = require(script.Parent.PawnManager)
	self.DiceManager = require(script.Parent.DiceManager)

	-- Initialize PawnManager with MultiplayerManager
	if not self.PawnManager:initialize(self.MultiplayerManager) then
		warn("[GameManager] Failed to initialize PawnManager!")
		return false
	end

	-- Connect events
	self:connectEvents()

	print("[GameManager] Initialized successfully")
	return true
end

function GameManager:initializeGameState()
	self.gameState.CurrentPlayer.Value = ""
	self.gameState.GameInProgress.Value = false
	self.gameState.Winner.Value = ""
	self.gameState.GameMode.Value = "Lobby"
	self.gameState.RoomID.Value = ""
	self.gameState.DiceRollValue.Value = 0
	self.gameState.AllowPawnSelection.Value = false
end

function GameManager:connectEvents()
	-- Main game events
	self.diceRollEvent = ReplicatedStorage:WaitForChild("DiceRollEvent")
	self.pawnClickEvent = ReplicatedStorage:WaitForChild("PawnClickEvent")
	self.systemNotification = ReplicatedStorage:WaitForChild("SystemNotification")
	self.startGameEvent = ReplicatedStorage:WaitForChild("StartGameEvent")

	-- Start game event
	self.startGameEvent.OnServerEvent:Connect(function(player, roomId)
		self:handleStartMultiplayer(player, roomId)
	end)

	-- Monitor dice value changes for automatic processing
	self.gameState.DiceRollValue.Changed:Connect(function(newValue)
		if newValue > 0 then
			local roomId = self.gameState.RoomID.Value
			if roomId and roomId ~= "" then
				-- Small delay to ensure dice logic completes
				task.wait(0.1)
				self:processDiceResult(newValue, roomId)
			end
		end
	end)

	-- Handle player lifecycle
	Players.PlayerAdded:Connect(function(player)
		self:handleNewPlayer(player)
	end)

	Players.PlayerRemoving:Connect(function(player)
		self:handlePlayerLeaving(player)
	end)
end

function GameManager:processDiceResult(diceValue, roomId)
	local currentPlayer = self.gameState.CurrentPlayer.Value
	if not currentPlayer or currentPlayer == "" then return end

	-- Get player
	local player = self:getPlayerByColor(currentPlayer)
	if not player then return end

	local hasAnyPawnOnBoard = self.PawnManager:checkIfPlayerHasAnyPawnOnBoard(currentPlayer, roomId)

	print(string.format("[GameManager] Processing dice result %d for player %s", diceValue, currentPlayer))

	-- Get available moves
	local moveablePawns = self.PawnManager:getMovablePawns(currentPlayer, diceValue, roomId)

	if #moveablePawns > 0 then
		-- Player has moves available
		self.PawnManager:highlightPawns(moveablePawns)
		self.gameState.AllowPawnSelection.Value = true

		if diceValue == 6 then
			if not hasAnyPawnOnBoard then
				self:notifyPlayer(player, "Wyrzuciles 6! Wybierz pionek do wyprowadzenia z bazy.")
			else
				self:notifyPlayer(player, "Wyrzuciles 6! Wybierz pionek do ruchu.")
			end
		else
			self:notifyPlayer(player, "Wybierz pionek do ruchu.")
		end
	else
		-- No moves available - change turn automatically
		if diceValue == 6 then
			self:notifyPlayer(player, "Brak mozliwych ruchów mimo wyrzucenia 6!")
		else
			if not hasAnyPawnOnBoard then
				self:notifyPlayer(player, "Nie mozesz wykonac ruchu bez pionków na planszy.")
			else
				self:notifyPlayer(player, "Brak mozliwych ruchów.")
			end
		end

		-- Auto-change turn after delay
		task.spawn(function()
			task.wait(2)
			self:changeTurn(roomId)
		end)
	end
end

function GameManager:getPlayerByColor(color)
	for _, player in ipairs(Players:GetPlayers()) do
		if player:GetAttribute("PlayerColor") == color then
			return player
		end
	end
	return nil
end

function GameManager:handleNewPlayer(player)
	print("[GameManager] New player joined:", player.Name)
	player:SetAttribute("InLobby", true)
	player:SetAttribute("RoomId", "")
	player:SetAttribute("PlayerColor", nil)

	-- Send initial room data
	task.wait(1) -- Give time for client to load
	self.MultiplayerManager:broadcastRoomsList()
end

function GameManager:handlePlayerLeaving(player)
	local roomId = player:GetAttribute("RoomId")
	if roomId and roomId ~= "" then
		self:handleHostLeaving(player)
	end

	player:SetAttribute("InLobby", nil)
	player:SetAttribute("RoomId", nil)
	player:SetAttribute("PlayerColor", nil)

	self.MultiplayerManager:handlePlayerLeaving(player)
end

function GameManager:handleHostLeaving(player)
	local roomId = player:GetAttribute("RoomId")
	local room = self.MultiplayerManager.Rooms[roomId]

	if not room or room.host ~= player then return end

	print("[GameManager] Host left the game. Ending game in room:", roomId)

	for _, p in ipairs(room.players) do
		if ReplicatedStorage:FindFirstChild("LeaveRoom") then
			ReplicatedStorage.LeaveRoom:FireClient(p, {
				message = "Host left the game. Room closed. Returning to lobby."
			})
		end
	end

	self:handleGameEnd("")
	self.MultiplayerManager:leaveRoom(player, roomId)
end

function GameManager:handleStartMultiplayer(player, roomId)
	-- Get room ID from parameter or player attribute
	roomId = roomId or player:GetAttribute("RoomId")

	if not roomId or roomId == "" then
		return self:notifyError(player, "You are not in any room")
	end

	-- Check if room exists
	local room = self.MultiplayerManager.Rooms[roomId]
	if not room then
		warn("[GameManager] Room not found:", roomId)
		player:SetAttribute("RoomId", "")
		return self:notifyError(player, "Room not found - please rejoin")
	end

	-- Check if player is host
	if room.host ~= player then
		return self:notifyError(player, "Only the host can start the game")
	end

	-- Check minimum players
	if #room.players < 2 then
		return self:notifyError(player, "Need at least 2 players to start")
	end

	-- Check if game already in progress
	if room.gameInProgress then
		return self:notifyError(player, "Game is already in progress")
	end

	-- Start the game
	self.gameState.GameInProgress.Value = true
	self.gameState.GameMode.Value = "Multiplayer"
	self.gameState.RoomID.Value = roomId
	room.gameInProgress = true

	-- Setup turn queue based on player colors
	self.turnQueue = {}
	for _, p in ipairs(room.players) do
		local color = p:GetAttribute("PlayerColor")
		if color then
			table.insert(self.turnQueue, {
				player = p,
				color = color
			})
		end
	end

	-- Sort turn queue by color (Red -> Green -> Blue -> Yellow)
	local colorOrder = {Red = 1, Green = 2, Blue = 3, Yellow = 4}
	table.sort(self.turnQueue, function(a, b)
		return colorOrder[a.color] < colorOrder[b.color]
	end)

	-- Set initial state
	if #self.turnQueue > 0 then
		self.gameState.CurrentPlayer.Value = self.turnQueue[1].color
	else
		return self:notifyError(player, "No players with colors assigned")
	end

	self.gameState.DiceRollValue.Value = 0
	self.gameState.AllowPawnSelection.Value = false

	-- Initialize pawns for all players
	local success = self.PawnManager:setupGamePawns(room)
	if not success then
		return self:notifyError(player, "Failed to setup game pawns")
	end

	-- Start timers
	self.TimerManager:CreateRoomTimer(roomId)
	self.TimerManager:StartGameTimer(roomId)
	self.TimerManager:StartTurnTimer(roomId)

	-- Notify all players
	for _, p in ipairs(room.players) do
		if p and p.Parent then
			if ReplicatedStorage:FindFirstChild("StartGame") then
				ReplicatedStorage.StartGame:FireClient(p, roomId)
			end
			self:notifyPlayer(p, "The game has begun! " .. self.turnQueue[1].color .. "'s turn.")
		end
	end

	print("[GameManager] Game started successfully in room:", roomId)
	return true
end

function GameManager:changeTurn(roomId)
	if not roomId or self.isChangingTurn then return end
	self.isChangingTurn = true

	local room = self.MultiplayerManager.Rooms[roomId]
	if not room then 
		self.isChangingTurn = false
		return 
	end

	-- Reset game states
	self.gameState.DiceRollValue.Value = 0
	self.gameState.AllowPawnSelection.Value = false

	-- Clear pawn highlights
	self.PawnManager:unhighlightAllPawns(roomId)

	-- Safety check for turnQueue
	if not self.turnQueue or #self.turnQueue == 0 then
		warn("[GameManager] Turn queue is empty. Reinitializing...")
		self:initializeTurnQueue(room)
		if #self.turnQueue == 0 then
			warn("[GameManager] Failed to initialize turn queue")
			self.isChangingTurn = false
			return
		end
	end

	-- Find next player
	local currentColor = self.gameState.CurrentPlayer.Value
	local currentIndex = 0

	for i, turnData in ipairs(self.turnQueue) do
		if turnData and turnData.color == currentColor then
			currentIndex = i
			break
		end
	end

	-- Get next player with safety checks
	local nextIndex = currentIndex > 0 and ((currentIndex % #self.turnQueue) + 1) or 1
	local nextPlayer = self.turnQueue[nextIndex]

	if not nextPlayer or not nextPlayer.color then
		warn("[GameManager] Invalid next player in turn queue")
		self.isChangingTurn = false
		return
	end

	-- Update current player
	self.gameState.CurrentPlayer.Value = nextPlayer.color

	-- Reset and start timers
	self.TimerManager:StopTurnTimer(roomId)
	task.wait(0.5)
	self.TimerManager:StartTurnTimer(roomId)

	-- Notify players
	for _, p in ipairs(room.players) do
		if p and p.Parent then
			self:notifyPlayer(p, "Tura gracza " .. nextPlayer.color)
		end
	end

	print("[GameManager] Turn changed to:", nextPlayer.color)
	self.isChangingTurn = false
end

function GameManager:initializeTurnQueue(room)
	self.turnQueue = {}
	if not room or not room.players then
		warn("[GameManager] No room or players found for turn queue initialization")
		return
	end

	for _, p in ipairs(room.players) do
		if p and p.Parent then
			local color = p:GetAttribute("PlayerColor")
			if color then
				table.insert(self.turnQueue, { player = p, color = color })
			end
		end
	end

	local colorOrder = { Red = 1, Green = 2, Blue = 3, Yellow = 4 }
	table.sort(self.turnQueue, function(a, b)
		return colorOrder[a.color] < colorOrder[b.color]
	end)

	print("[GameManager] Turn queue initialized with", #self.turnQueue, "players")
end

function GameManager:handleGameEnd(winnerColor)
	local roomId = self.gameState.RoomID.Value
	if not roomId then
		warn("[GameManager] No room ID provided for handleGameEnd")
		return
	end

	self.gameState.Winner.Value = winnerColor
	self.gameState.GameInProgress.Value = false

	-- Safely stop timers
	local success, err = pcall(function()
		self.TimerManager:StopGameTimer(roomId)
		self.TimerManager:StopTurnTimer(roomId)
		self.TimerManager:CleanupRoom(roomId)
	end)

	if not success then
		warn("[GameManager] Failed to stop timers during game end:", err)
	end

	-- Clean up turn processing state
	self.activeTurns[roomId] = false

	-- Handle game end via MultiplayerManager
	self.MultiplayerManager:handleGameEnd(roomId, winnerColor)

	print("[GameManager] Game ended. Winner:", winnerColor)
end

function GameManager:notifyPlayer(player, message)
	if not player or not player.Parent or not message then return end

	local success, err = pcall(function()
		self.systemNotification:FireClient(player, "Info", message, "info")
	end)

	if not success then
		warn("[GameManager] Failed to notify player:", player.Name, err)
	end
end

function GameManager:notifyError(player, message)
	if not player or not player.Parent or not message then return false end

	local success, err = pcall(function()
		self.systemNotification:FireClient(player, "Error", message, "error")
	end)

	if not success then
		warn("[GameManager] Failed to send error notification:", player.Name, err)
	end

	return false
end

-- Helper method to clean up when shutting down
function GameManager:cleanup()
	-- Clear turn queue
	self.turnQueue = {}

	-- Reset flags
	self.isChangingTurn = false
	self.isProcessingTurn = false

	-- Clear active turns
	self.activeTurns = {}

	print("[GameManager] Cleanup completed")
end

print("[GameManager] Module loaded successfully")
return GameManager