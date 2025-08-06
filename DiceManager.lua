local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")

local DiceManager = {
	activeRolls = {},
	diceInstances = {},
	rollCooldowns = {},
	initialized = false,
	consecutiveSixes = {}
}

local DICE_CONFIG = {
	SPAWN_HEIGHT = 20,
	PHYSICS = {
		MASS = 8,
		FRICTION = 0.9,
		ELASTICITY = 0.2,
		DENSITY = 2.0
	},
	STABILITY = {
		VELOCITY_THRESHOLD = 0.02,
		ANGULAR_THRESHOLD = 0.02,
		CHECK_INTERVAL = 0.1,
		STABLE_COUNT_REQUIRED = 5,
		MAX_CHECK_TIME = 6
	},
	FACE_UP_THRESHOLD = 0.8,
	MAX_CONSECUTIVE_SIXES = 3,
	ROLL_COOLDOWN = 1,
	SAFE_FIELDS = {10, 20, 30, 40},
	HOME_ENTRIES = {
		Red = 39,
		Green = 9, 
		Blue = 19,
		Yellow = 29
	},
	START_FIELDS = {
		Red = 10,
		Green = 20,
		Blue = 30,
		Yellow = 40
	},
	BOARD_SIZE = 40,
	MAX_PAWNS_PER_FIELD = 2,
	FINAL_STRETCH_LENGTH = 4
}

function DiceManager:initialize()
	if self.initialized then return true end

	print("[DiceManager] Starting initialization...")

	-- Wait for GameState with timeout
	local gameState = ReplicatedStorage:WaitForChild("GameState", 10)
	if not gameState then
		warn("[DiceManager] GameState not found in ReplicatedStorage")
		return false
	end

	-- Wait for required events
	local diceRollEvent = ReplicatedStorage:WaitForChild("DiceRollEvent", 5)
	local systemNotification = ReplicatedStorage:WaitForChild("SystemNotification", 5)

	if not diceRollEvent or not systemNotification then
		warn("[DiceManager] Required events not found")
		return false
	end

	self.diceRollEvent = diceRollEvent
	self.gameState = gameState
	self.systemNotification = systemNotification
	self.consecutiveSixes = {}

	-- Create dice model if it doesn't exist
	self:createDiceModel()

	-- Connect to DiceRollEvent with better validation
	self.diceRollEvent.OnServerEvent:Connect(function(player)
		print("[DiceManager] Dice roll request received from:", player.Name)
		self:handleDiceRollRequest(player)
	end)

	-- Initialize physics
	pcall(function()
		PhysicsService:RegisterCollisionGroup("Dice")
		PhysicsService:CollisionGroupSetCollidable("Dice", "Dice", false)
	end)

	self.initialized = true
	print("[DiceManager] Initialized successfully")
	return true
end

function DiceManager:createDiceModel()
	-- Check if dice model exists in ServerStorage
	local diceModel = ServerStorage:FindFirstChild("Dice")
	if diceModel then
		print("[DiceManager] Dice model found in ServerStorage")
		return
	end

	print("[DiceManager] Creating dice model...")

	-- Create basic dice model
	local dice = Instance.new("Model")
	dice.Name = "Dice"

	local basePart = Instance.new("Part")
	basePart.Name = "BasePart"
	basePart.Size = Vector3.new(2, 2, 2)
	basePart.Material = Enum.Material.Plastic
	basePart.BrickColor = BrickColor.new("Institutional white")
	basePart.Shape = Enum.PartType.Block
	basePart.TopSurface = Enum.SurfaceType.Smooth
	basePart.BottomSurface = Enum.SurfaceType.Smooth
	basePart.CanCollide = true
	basePart.Parent = dice

	-- Set as primary part
	dice.PrimaryPart = basePart

	-- Create faces with decals (1-6)
	local faces = {
		{face = Enum.NormalId.Front, value = 1},
		{face = Enum.NormalId.Back, value = 6},
		{face = Enum.NormalId.Left, value = 3},
		{face = Enum.NormalId.Right, value = 4},
		{face = Enum.NormalId.Top, value = 2},
		{face = Enum.NormalId.Bottom, value = 5}
	}

	for _, faceData in ipairs(faces) do
		local decal = Instance.new("Decal")
		decal.Name = tostring(faceData.value)
		decal.Face = faceData.face
		decal.Texture = "rbxassetid://8560915132" -- Simple dot texture
		decal.Parent = basePart
	end

	dice.Parent = ServerStorage
	print("[DiceManager] Created basic dice model in ServerStorage")
end

function DiceManager:handleDiceRollRequest(player)
	-- Basic validation
	if not player or not player.Parent then
		warn("[DiceManager] Invalid player in dice roll request")
		return
	end

	print("[DiceManager] Processing dice roll for:", player.Name)

	-- Check cooldown
	local now = tick()
	if self.rollCooldowns[player.UserId] and (now - self.rollCooldowns[player.UserId]) < DICE_CONFIG.ROLL_COOLDOWN then
		self:notifyPlayer(player, "Poczekaj chwile przed kolejnym rzutem!")
		return
	end

	-- Get roomId
	local roomId = self.gameState.RoomID.Value
	if not roomId or roomId == "" then
		roomId = player:GetAttribute("RoomId")
		if not roomId or roomId == "" then
			self:notifyPlayer(player, "Nie znaleziono aktywnego pokoju!")
			return
		end
	end

	-- Validate turn
	if not self:validateTurn(player, roomId) then
		return
	end

	-- Check if player must make a move first
	if self.gameState.DiceRollValue.Value > 0 then
		local PawnManager = require(game.ServerScriptService.PawnManager)
		local playerColor = player:GetAttribute("PlayerColor")
		local moveablePawns = PawnManager:getMovablePawns(playerColor, self.gameState.DiceRollValue.Value, roomId)

		if #moveablePawns > 0 then
			self:notifyPlayer(player, "Musisz najpierw wykonac ruch dostepnym pionkiem!")
			return
		end
	end

	-- Set cooldown
	self.rollCooldowns[player.UserId] = now

	-- Execute dice roll
	self:handleDiceRoll(player, roomId)
end

function DiceManager:validateTurn(player, roomId)
	if not roomId then
		self:notifyPlayer(player, "Nie znaleziono aktywnego pokoju!")
		return false
	end

	if self.activeRolls[roomId] then
		self:notifyPlayer(player, "Kostka jest juz w ruchu!")
		return false
	end

	if not self.gameState.GameInProgress.Value then
		self:notifyPlayer(player, "Gra nie zostala jeszcze rozpoczeta!")
		return false
	end

	local playerColor = player:GetAttribute("PlayerColor")
	if playerColor ~= self.gameState.CurrentPlayer.Value then
		self:notifyPlayer(player, "To nie twoja tura!")
		return false
	end

	return true
end

function DiceManager:handleDiceRoll(player, roomId)
	if self.activeRolls[roomId] then
		self:notifyPlayer(player, "Kostka jest juz w ruchu!")
		return
	end

	print("[DiceManager] Starting dice roll for room:", roomId)

	-- Get room
	local MultiplayerManager = require(game.ServerScriptService.MultiplayerManager)
	local room = MultiplayerManager.Rooms[roomId]
	if not room then
		warn("[DiceManager] Room not found:", roomId)
		self:notifyPlayer(player, "Nie znaleziono pokoju!")
		return
	end

	self.activeRolls[roomId] = true

	-- Get dice model
	local diceModel = ServerStorage:FindFirstChild("Dice")
	if not diceModel or not diceModel:IsA("Model") then
		warn("[DiceManager] Invalid or missing dice model in ServerStorage")
		self:notifyPlayer(player, "Nie znaleziono modelu kostki!")
		self.activeRolls[roomId] = false
		return
	end

	-- Create and setup dice
	local diceClone = self:createDice(diceModel, room)
	if not diceClone then
		self:notifyPlayer(player, "Nie udalo sie utworzyc kostki!")
		self.activeRolls[roomId] = false
		return
	end

	print("[DiceManager] Dice created successfully, starting physics simulation")

	-- Store dice instance and start roll
	self.diceInstances[roomId] = diceClone
	self:applyInitialForces(diceClone)
	self:startStabilityCheck(diceClone:FindFirstChild("BasePart"), roomId)
end

function DiceManager:createDice(diceModel, room)
	local diceClone = diceModel:Clone()
	local basePart = diceClone:FindFirstChild("BasePart")
	if not basePart then
		warn("[DiceManager] BasePart not found in dice model")
		diceClone:Destroy()
		return nil
	end

	-- Setup physics properties
	basePart.CustomPhysicalProperties = PhysicalProperties.new(
		DICE_CONFIG.PHYSICS.DENSITY,
		DICE_CONFIG.PHYSICS.FRICTION,
		DICE_CONFIG.PHYSICS.ELASTICITY,
		1.0,
		1.0
	)
	basePart.CollisionGroup = "Dice"

	-- Position dice above the map
	diceClone.Parent = room.map
	local roomPosition = room.map.PrimaryPart and room.map.PrimaryPart.Position or Vector3.new(0, 0, 0)
	local spawnPosition = roomPosition + Vector3.new(0, DICE_CONFIG.SPAWN_HEIGHT, 0)

	diceClone:SetPrimaryPartCFrame(CFrame.new(spawnPosition))

	print("[DiceManager] Dice positioned at:", spawnPosition)

	-- Set network owner
	task.spawn(function()
		task.wait(0.1)
		if basePart and basePart.Parent then
			pcall(function()
				basePart:SetNetworkOwner(nil)
			end)
		end
	end)

	return diceClone
end

function DiceManager:applyInitialForces(dice)
	local basePart = dice:FindFirstChild("BasePart")
	if not basePart then return end

	-- Apply random angular and linear velocity
	basePart.AssemblyAngularVelocity = Vector3.new(
		math.random(-15, 15),
		math.random(-15, 15),
		math.random(-15, 15)
	)

	basePart.AssemblyLinearVelocity = Vector3.new(
		math.random(-8, 8),
		-3,
		math.random(-8, 8)
	)

	print("[DiceManager] Applied initial forces to dice")
end

function DiceManager:startStabilityCheck(basePart, roomId)
	local startTime = tick()
	local stableCount = 0

	print("[DiceManager] Starting stability check for room:", roomId)

	task.spawn(function()
		while self.activeRolls[roomId] do
			if not basePart or not basePart.Parent then
				print("[DiceManager] BasePart destroyed, ending stability check")
				self:cleanup(roomId)
				break
			end

			local isStable = self:checkStability(basePart)
			stableCount = isStable and stableCount + 1 or 0

			if stableCount >= DICE_CONFIG.STABILITY.STABLE_COUNT_REQUIRED then
				print("[DiceManager] Dice stable, finalizing roll")
				self:finalizeDiceRoll(roomId)
				break
			elseif tick() - startTime > DICE_CONFIG.STABILITY.MAX_CHECK_TIME then
				warn("[DiceManager] Dice stabilization timed out for room:", roomId)
				-- Force a result
				self:finalizeDiceRoll(roomId)
				break
			end

			task.wait(DICE_CONFIG.STABILITY.CHECK_INTERVAL)
		end
	end)
end

function DiceManager:checkStability(basePart)
	local linearVel = basePart.AssemblyLinearVelocity.Magnitude
	local angularVel = basePart.AssemblyAngularVelocity.Magnitude

	return linearVel < DICE_CONFIG.STABILITY.VELOCITY_THRESHOLD and 
		angularVel < DICE_CONFIG.STABILITY.ANGULAR_THRESHOLD
end

function DiceManager:finalizeDiceRoll(roomId)
	local diceInstance = self.diceInstances[roomId]
	if not diceInstance then
		print("[DiceManager] No dice instance found for room:", roomId)
		self:cleanup(roomId)
		return
	end

	-- Get and validate result
	local rollResult = self:getDiceResult(diceInstance)

	-- If we can't get a valid result, generate a random one
	if not rollResult or rollResult < 1 or rollResult > 6 then
		rollResult = math.random(1, 6)
		warn("[DiceManager] Using random result:", rollResult)
	end

	print("[DiceManager] Dice result for room", roomId, ":", rollResult)

	-- Set the dice value
	local success, err = pcall(function()
		self.gameState.DiceRollValue.Value = rollResult
	end)

	if not success then
		warn("[DiceManager] Failed to set DiceRollValue:", err)
		self:handleFailedRoll(roomId)
		return
	end

	-- Process the result
	self:processDiceResult(rollResult, roomId)

	-- Cleanup after a delay
	task.spawn(function()
		task.wait(3) -- Let players see the dice result
		self:cleanup(roomId)
	end)
end

function DiceManager:getDiceResult(dice)
	if not dice then return nil end

	local basePart = dice:FindFirstChild("BasePart")
	if not basePart then return nil end

	local faceValues = {}
	for _, decal in ipairs(basePart:GetChildren()) do
		if decal:IsA("Decal") then
			local faceNormal = Vector3.FromNormalId(decal.Face)
			local worldNormal = basePart.CFrame:VectorToWorldSpace(faceNormal)
			local upDot = worldNormal:Dot(Vector3.new(0, 1, 0))

			local value = tonumber(decal.Name)
			if value and value >= 1 and value <= 6 then
				table.insert(faceValues, {
					value = math.floor(value),
					upDot = upDot
				})
			end
		end
	end

	table.sort(faceValues, function(a, b)
		return a.upDot > b.upDot
	end)

	if #faceValues > 0 and faceValues[1].upDot >= DICE_CONFIG.FACE_UP_THRESHOLD then
		return faceValues[1].value
	end

	return nil
end

function DiceManager:processDiceResult(result, roomId)
	local currentPlayer = self.gameState.CurrentPlayer.Value
	if not currentPlayer or currentPlayer == "" then return end

	-- Initialize consecutive sixes for player if needed
	if not self.consecutiveSixes[currentPlayer] then
		self.consecutiveSixes[currentPlayer] = 0
	end

	local PawnManager = require(game.ServerScriptService.PawnManager)
	local hasAnyPawnOnBoard = PawnManager:checkIfPlayerHasAnyPawnOnBoard(currentPlayer, roomId)

	print(string.format("[DiceManager] Processing dice result %d for player %s", result, currentPlayer))

	if result == 6 then
		-- Increment consecutive sixes
		self.consecutiveSixes[currentPlayer] = self.consecutiveSixes[currentPlayer] + 1

		-- Check for max consecutive sixes
		if self.consecutiveSixes[currentPlayer] >= DICE_CONFIG.MAX_CONSECUTIVE_SIXES then
			self:handleMaxConsecutiveSixes(roomId, currentPlayer)
			return
		end

		-- Handle six logic
		if not hasAnyPawnOnBoard then
			-- Can bring pawn from home
			local homePawns = PawnManager:getPlayerHomePawns(currentPlayer, roomId)
			if #homePawns > 0 then
				PawnManager:highlightPawns(homePawns)
				self.gameState.AllowPawnSelection.Value = true
				local player = self:getPlayerByColor(currentPlayer)
				if player then
					self:notifyPlayer(player, "Wyrzuciles 6! Wybierz pionek do wyprowadzenia z bazy.")
				end
				return
			end
		end

		-- Check moveable pawns on board
		local moveablePawns = PawnManager:getMovablePawns(currentPlayer, result, roomId)
		if #moveablePawns > 0 then
			PawnManager:highlightPawns(moveablePawns)
			self.gameState.AllowPawnSelection.Value = true
			local player = self:getPlayerByColor(currentPlayer)
			if player then
				self:notifyPlayer(player, "Wyrzuciles 6! Wybierz pionek do ruchu.")
			end
			return
		else
			-- No possible moves with 6
			self.consecutiveSixes[currentPlayer] = 0
			self:changeTurn(roomId)
		end
	else
		-- Reset consecutive sixes
		self.consecutiveSixes[currentPlayer] = 0

		if not hasAnyPawnOnBoard then
			-- No pawns on board, skip turn
			local player = self:getPlayerByColor(currentPlayer)
			if player then
				self:notifyPlayer(player, "Nie masz pionków na planszy. Tura przechodzi dalej.")
			end
			self:changeTurn(roomId)
			return
		end

		-- Check for possible moves
		local moveablePawns = PawnManager:getMovablePawns(currentPlayer, result, roomId)
		if #moveablePawns > 0 then
			PawnManager:highlightPawns(moveablePawns)
			self.gameState.AllowPawnSelection.Value = true
			local player = self:getPlayerByColor(currentPlayer)
			if player then
				self:notifyPlayer(player, "Wybierz pionek do ruchu.")
			end
		else
			-- No possible moves
			local player = self:getPlayerByColor(currentPlayer)
			if player then
				self:notifyPlayer(player, "Brak mozliwych ruchów. Tura przechodzi dalej.")
			end
			self:changeTurn(roomId)
		end
	end
end

function DiceManager:getPlayerByColor(color)
	for _, player in ipairs(Players:GetPlayers()) do
		if player:GetAttribute("PlayerColor") == color then
			return player
		end
	end
	return nil
end

function DiceManager:handleMaxConsecutiveSixes(roomId, playerColor)
	-- Reset flags
	self.consecutiveSixes[playerColor] = 0
	self.gameState.DiceRollValue.Value = 0
	self.gameState.AllowPawnSelection.Value = false

	-- Notify all players
	self:notifyAllPlayers(string.format(
		"Gracz %s wyrzucil 6 trzy razy z rzedu i traci ture!",
		playerColor
		))

	-- Change turn after a delay
	task.spawn(function()
		task.wait(2)
		self:changeTurn(roomId)
	end)
end

function DiceManager:changeTurn(roomId)
	if not roomId then return end

	print("[DiceManager] Changing turn for room:", roomId)

	-- Reset game state
	self.gameState.DiceRollValue.Value = 0
	self.gameState.AllowPawnSelection.Value = false

	-- Clear pawn highlights
	local PawnManager = require(game.ServerScriptService.PawnManager)
	PawnManager:unhighlightAllPawns(roomId)

	-- Stop turn timer
	local TimerManager = require(game.ServerScriptService.TimerManager)
	TimerManager:StopTurnTimer(roomId)

	-- Change turn via GameManager
	local GameManager = require(game.ServerScriptService.GameManager)
	if GameManager then
		GameManager:changeTurn(roomId)
		-- Start new timer after change
		task.wait(0.5)
		TimerManager:StartTurnTimer(roomId)
	else
		warn("[DiceManager] GameManager not found")
	end
end

function DiceManager:cleanup(roomId)
	if self.diceInstances[roomId] then
		pcall(function()
			self.diceInstances[roomId]:Destroy()
		end)
		self.diceInstances[roomId] = nil
	end
	self.activeRolls[roomId] = false
	print("[DiceManager] Cleaned up dice for room:", roomId)
end

function DiceManager:handleFailedRoll(roomId)
	self:notifyAllPlayers("Blad podczas rzutu kostka. Spróbuj ponownie.")
	self.gameState.DiceRollValue.Value = 0
	self:cleanup(roomId)
end

function DiceManager:notifyPlayer(player, message)
	if not self.systemNotification or not player or not player.Parent then
		return
	end

	local success, err = pcall(function()
		self.systemNotification:FireClient(player, "Info", message, "info")
	end)

	if not success then
		warn("[DiceManager] Failed to send notification to player:", err)
	end
end

function DiceManager:notifyAllPlayers(message)
	if not self.systemNotification then
		return
	end

	for _, player in ipairs(Players:GetPlayers()) do
		if player and player.Parent then
			local success, err = pcall(function()
				self.systemNotification:FireClient(player, "Info", message, "info")
			end)
			if not success then
				warn("[DiceManager] Failed to send notification to player:", player.Name, err)
			end
		end
	end
end

return DiceManager