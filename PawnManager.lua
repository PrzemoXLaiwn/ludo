local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local SoundService = game:GetService("SoundService")

local ANIMATIONS = {
	MOVE = {
		UP_TIME = 0.3,
		MOVE_TIME = 0.5,
		DOWN_TIME = 0.3,
		HEIGHT = 3,
		STYLE = Enum.EasingStyle.Quad,
		DIRECTION = Enum.EasingDirection.Out
	}
}

local PAWN_CONFIG = {
	SCALE = 1.5,
	HEIGHT_OFFSET = 3,
	COLLISION_RADIUS = 2,
	MULTI_PAWN_SPACING = 2.5,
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
	}
}

local GAME_CONFIG = {
	PAWNS_PER_PLAYER = 4,
	MAX_PAWNS_PER_FIELD = 2,
	CONSECUTIVE_SIXES_LIMIT = 3
}

local PawnManager = {
	initialized = false
}

function PawnManager:getPawnsFolder(roomId)
	local roomMap = workspace:FindFirstChild("Room_" .. roomId)
	if not roomMap then
		warn("[PawnManager] No map found for room:", roomId)
		return nil
	end

	local pawnsFolder = roomMap:FindFirstChild("Pawns")
	if not pawnsFolder then
		pawnsFolder = Instance.new("Folder")
		pawnsFolder.Name = "Pawns"
		pawnsFolder.Parent = roomMap
	end
	return pawnsFolder
end

function PawnManager:getPlayerHomePawns(playerColor, roomId)
	local pawnsFolder = self:getPawnsFolder(roomId)
	if not pawnsFolder then return {} end

	local homePawns = {}
	for _, pawn in ipairs(pawnsFolder:GetChildren()) do
		if pawn:GetAttribute("PlayerColor") == playerColor and
			not pawn:GetAttribute("InPlay") then
			table.insert(homePawns, pawn)
		end
	end
	return homePawns
end

function PawnManager:getMovablePawns(playerColor, diceValue, roomId)
	local pawnsFolder = self:getPawnsFolder(roomId)
	if not pawnsFolder then return {} end

	local moveablePawns = {}
	local hasAnyPawnOnBoard = self:checkIfPlayerHasAnyPawnOnBoard(playerColor, roomId)

	-- Check each pawn
	for _, pawn in ipairs(pawnsFolder:GetChildren()) do
		if pawn:GetAttribute("PlayerColor") == playerColor then
			-- If rolled 6 and pawn is in home
			if diceValue == 6 and not pawn:GetAttribute("InPlay") then
				if self:canLeaveHome(pawn, roomId) then
					table.insert(moveablePawns, pawn)
				end
				-- If pawn is on board
			elseif pawn:GetAttribute("InPlay") then
				if self:canMovePawn(pawn, diceValue, hasAnyPawnOnBoard, roomId) then
					table.insert(moveablePawns, pawn)
				end
			end
		end
	end

	return moveablePawns
end

function PawnManager:findPawn(pawnId, roomId)
	local pawnsFolder = self:getPawnsFolder(roomId)
	if not pawnsFolder then return nil end
	return pawnsFolder:FindFirstChild(pawnId)
end

function PawnManager:initialize(multiplayerManager, fieldSetup)
	if self.initialized then return true end

	if not multiplayerManager then
		warn("[PawnManager] MultiplayerManager required for initialization!")
		return false
	end

	self.MultiplayerManager = multiplayerManager
	self.FieldSetup = fieldSetup

	-- Wait for GameState
	local gameState = ReplicatedStorage:WaitForChild("GameState")
	if not gameState then
		warn("[PawnManager] GameState not found!")
		return false
	end
	self.gameState = gameState

	-- Check pawn models
	if not ReplicatedStorage:FindFirstChild("PawnModels") then
		warn("[PawnManager] PawnModels folder not found in ReplicatedStorage!")
		return false
	end

	local requiredColors = {"Red", "Green", "Blue", "Yellow"}
	for _, color in ipairs(requiredColors) do
		if not ReplicatedStorage.PawnModels:FindFirstChild(color .. "Pawn") then
			warn(string.format("[PawnManager] Missing pawn model for color: %s", color))
		end
	end

	-- Connect pawn click event
	local pawnClickEvent = ReplicatedStorage:WaitForChild("PawnClickEvent")
	pawnClickEvent.OnServerEvent:Connect(function(player, pawnId)
		local roomId = self.gameState.RoomID.Value
		if not roomId or roomId == "" then 
			warn("[PawnManager] No roomId in gameState")
			return 
		end

		local pawn = self:findPawn(pawnId, roomId)
		if pawn then
			self:handlePawnClick(pawn, player)
		else
			warn(string.format("[PawnManager] Pawn %s not found in room %s", pawnId, roomId))
		end
	end)

	self.initialized = true
	print("[PawnManager] Initialization completed successfully")
	return true
end

function PawnManager:setupGamePawns(room)
	print("[PawnManager] Setting up pawns for game start in room:", room.id)

	-- Initialize FieldSetup for room map
	if self.FieldSetup then
		self.FieldSetup:initialize(room.map)
	end

	-- Remove existing pawns
	local pawnsFolder = room.map:FindFirstChild("Pawns")
	if pawnsFolder then
		pawnsFolder:ClearAllChildren()
	else
		pawnsFolder = Instance.new("Folder")
		pawnsFolder.Name = "Pawns"
		pawnsFolder.Parent = room.map
	end

	-- Create pawns for each player
	for _, player in ipairs(room.players) do
		local color = player:GetAttribute("PlayerColor")
		if not color then
			warn("[PawnManager] Player has no color:", player.Name)
			continue
		end

		self:setupPawnsForPlayer(player, color, room)
	end

	return true
end

function PawnManager:setupPawnsForPlayer(player, color, room)
	print(string.format("[PawnManager] Setting up pawns for player %s with color %s", player.Name, color))

	local homeBase = room.map:WaitForChild("HomeBase")
	local homeFolder = homeBase:FindFirstChild(color .. "Home")

	if not homeFolder then
		warn(string.format("[PawnManager] Home folder not found for color: %s", color))
		return
	end

	-- Create pawns for the player
	for i = 1, 4 do
		local pawnModel = ReplicatedStorage.PawnModels:FindFirstChild(color .. "Pawn")
		if not pawnModel then
			warn(string.format("[PawnManager] Pawn model not found for color: %s", color))
			continue
		end

		local pawn = pawnModel:Clone()
		pawn.Name = color .. "Pawn" .. i

		-- Remove existing ClickDetectors
		for _, part in ipairs(pawn:GetDescendants()) do
			local existingDetector = part:FindFirstChild("ClickDetector")
			if existingDetector then
				existingDetector:Destroy()
			end
		end

		-- Setup attributes
		pawn:SetAttribute("PlayerColor", color)
		pawn:SetAttribute("PawnNumber", i)
		pawn:SetAttribute("InPlay", false)
		pawn:SetAttribute("CurrentField", nil)
		pawn:SetAttribute("InFinalStretch", false)
		pawn:SetAttribute("FinalFieldPosition", 0)
		pawn:SetAttribute("RoomId", room.id)
		pawn:SetAttribute("IsMoving", false)
		pawn:SetAttribute("Finished", false)

		-- Position pawn
		local startPos = homeFolder:FindFirstChild("Position" .. i)
		if startPos and pawn.PrimaryPart then
			pawn:SetPrimaryPartCFrame(CFrame.new(startPos.Position + Vector3.new(0, 2, 0)))
		end

		-- Add click detector
		if pawn.PrimaryPart then
			local clickDetector = Instance.new("ClickDetector")
			clickDetector.MaxActivationDistance = 100
			clickDetector.Parent = pawn.PrimaryPart

			clickDetector.MouseClick:Connect(function(plr)
				self:handlePawnClick(pawn, plr)
			end)
		end

		pawn.Parent = room.map.Pawns
		print(string.format("[PawnManager] Created pawn %s for player %s", pawn.Name, player.Name))
	end
end

function PawnManager:canLeaveHome(pawn, roomId)
	local color = pawn:GetAttribute("PlayerColor")
	local startFields = PAWN_CONFIG.START_FIELDS
	local startFieldId = startFields[color]

	local roomMap = workspace:FindFirstChild("Room_" .. roomId)
	if not roomMap then return false end

	local Fields = roomMap:FindFirstChild("Fields")
	if not Fields then return false end

	local startField = Fields:FindFirstChild("Field" .. startFieldId)
	if not startField then return false end

	-- Check if start field is blocked
	if self:isFieldBlockaded(startField, color, roomId) then
		return false
	end

	return true
end

function PawnManager:canMovePawn(pawn, diceValue, hasAnyPawnOnBoard, roomId)
	if not pawn then return false end

	local isInPlay = pawn:GetAttribute("InPlay")
	local isInFinalStretch = pawn:GetAttribute("InFinalStretch")
	local currentField = pawn:GetAttribute("CurrentField")
	local color = pawn:GetAttribute("PlayerColor")

	-- Get room map and fields
	local roomMap = workspace:FindFirstChild("Room_" .. roomId)
	if not roomMap then return false end

	local Fields = roomMap:FindFirstChild("Fields")
	if not Fields then return false end

	-- Case 1: Pawn not in play - needs 6 to exit
	if not isInPlay then
		return false -- Should be handled by getMovablePawns
	end

	-- Case 2: Pawn in final stretch - needs exact number
	if isInFinalStretch then
		local finalPosition = pawn:GetAttribute("FinalFieldPosition") or 0
		local remainingSteps = 4 - finalPosition
		return diceValue <= remainingSteps
	end

	-- Case 3: Pawn on normal path
	if isInPlay and currentField then
		-- Check entry to final stretch
		local entryFields = PAWN_CONFIG.HOME_ENTRIES
		local homeEntry = entryFields[color]

		if currentField <= homeEntry and currentField + diceValue > homeEntry then
			-- Calculate remaining steps after entering final stretch
			local stepsToEntry = homeEntry - currentField
			local remainingSteps = diceValue - stepsToEntry

			-- Check if remaining steps don't exceed final field limit
			return remainingSteps <= 4
		end

		-- Check for blockades on path
		local nextFieldId = ((currentField + diceValue - 1) % 40) + 1
		if self:isPathBlockedByBlockade(currentField, nextFieldId, color, roomId) then
			return false
		end

		-- Check if target field is not occupied by own blockade
		local targetField = Fields:FindFirstChild("Field" .. nextFieldId)
		if targetField and self:isOwnBlockade(targetField, color, roomId) then
			return false
		end

		return true
	end

	return false
end

function PawnManager:isOwnBlockade(field, playerColor, roomId)
	local pawnsFolder = self:getPawnsFolder(roomId)
	if not pawnsFolder then return false end

	local fieldId = field:GetAttribute("FieldID")
	local ownPawnsCount = 0

	for _, pawn in ipairs(pawnsFolder:GetChildren()) do
		if pawn:GetAttribute("CurrentField") == fieldId and 
			pawn:GetAttribute("PlayerColor") == playerColor then
			ownPawnsCount += 1
			if ownPawnsCount >= 2 then
				return true
			end
		end
	end

	return false
end

function PawnManager:isPathBlockedByBlockade(startField, endField, playerColor, roomId)
	local pawnsFolder = self:getPawnsFolder(roomId)
	if not pawnsFolder then return false end

	-- Create a set of fields to check
	local fieldsToCheck = {}
	local currentField = startField
	while currentField ~= endField do
		currentField = (currentField % 40) + 1
		fieldsToCheck[currentField] = true
	end

	-- Check each field for blockades
	for fieldId in pairs(fieldsToCheck) do
		local blockingPawns = {}

		-- Count pawns of other colors on this field
		for _, pawn in ipairs(pawnsFolder:GetChildren()) do
			local pawnField = pawn:GetAttribute("CurrentField")
			local pawnColor = pawn:GetAttribute("PlayerColor")

			if pawnField == fieldId and pawnColor ~= playerColor then
				table.insert(blockingPawns, pawn)
				if #blockingPawns >= 2 then
					-- Found a blockade
					return true
				end
			end
		end
	end

	return false
end

function PawnManager:highlightPawns(pawns)
	if not pawns or #pawns == 0 then
		warn("[PawnManager] No pawns to highlight!")
		return
	end

	for _, pawn in ipairs(pawns) do
		if pawn and pawn.PrimaryPart then
			-- Highlight pawn
			pawn.PrimaryPart.Material = Enum.Material.Neon
			local highlightEffect = pawn.PrimaryPart:FindFirstChild("HighlightEffect")

			if not highlightEffect then
				highlightEffect = Instance.new("PointLight")
				highlightEffect.Name = "HighlightEffect"
				highlightEffect.Range = 5
				highlightEffect.Brightness = 2
				highlightEffect.Color = Color3.fromRGB(255, 255, 0)
				highlightEffect.Parent = pawn.PrimaryPart
			end
		else
			warn("[PawnManager] Invalid or missing PrimaryPart for pawn:", pawn and pawn.Name or "Unknown")
		end
	end

	print(string.format("[PawnManager] Highlighted %d pawns.", #pawns))
end

function PawnManager:handlePawnClick(pawn, player)
	if not pawn or not player then 
		warn("[PawnManager] Invalid pawn or player")
		return 
	end

	local roomId = self.gameState.RoomID.Value
	if not roomId or roomId == "" then 
		warn("[PawnManager] No active room ID")
		return 
	end

	-- Validate turn
	if player:GetAttribute("PlayerColor") ~= self.gameState.CurrentPlayer.Value then
		self:notifyPlayer(player, "To nie twoja tura!")
		return
	end

	if pawn:GetAttribute("PlayerColor") ~= player:GetAttribute("PlayerColor") then
		self:notifyPlayer(player, "To nie twój pionek!")
		return
	end

	local diceValue = self.gameState.DiceRollValue.Value
	if diceValue == 0 then 
		self:notifyPlayer(player, "Najpierw rzuc kostka!")
		return 
	end

	-- Check if pawn is highlighted (selectable)
	if not pawn.PrimaryPart or pawn.PrimaryPart.Material ~= Enum.Material.Neon then
		self:notifyPlayer(player, "Nie mozesz ruszyc tym pionkiem!")
		return
	end

	-- Prevent multiple moves
	if pawn:GetAttribute("IsMoving") then
		return
	end

	-- Perform move
	local moved = false
	local playerColor = player:GetAttribute("PlayerColor")

	pawn:SetAttribute("IsMoving", true)

	if not pawn:GetAttribute("InPlay") then
		-- Pawn in home base
		if diceValue == 6 then
			moved = self:movePawnToStart(pawn, roomId)
			if moved then
				self:notifyPlayer(player, "Pionek wyszedl z bazy!")
			else
				self:notifyPlayer(player, "Pole startowe jest zablokowane!")
			end
		else
			self:notifyPlayer(player, "Potrzebujesz 6, aby wyjsc z bazy!")
		end
	else
		-- Pawn on board
		moved = self:movePawnForward(pawn, diceValue, roomId)
		if not moved then
			self:notifyPlayer(player, "Nie mozna wykonac tego ruchu!")
		end
	end

	-- Handle post-move logic
	if moved then
		self.gameState.DiceRollValue.Value = 0
		self:unhighlightAllPawns(roomId)
		self.gameState.AllowPawnSelection.Value = false

		-- Check for extra roll (only for 6)
		if diceValue == 6 then
			task.wait(0.5)
			-- Player gets another turn
			local player = self:getPlayerByColor(playerColor)
			if player then
				self:notifyPlayer(player, "Wyrzuciles 6! Mozesz rzucic ponownie.")
			end
		else
			-- Change turn
			local DiceManager = require(game.ServerScriptService.DiceManager)
			if DiceManager then
				DiceManager:changeTurn(roomId)
			end
		end
	end

	pawn:SetAttribute("IsMoving", false)
end

function PawnManager:getPlayerByColor(color)
	for _, player in ipairs(Players:GetPlayers()) do
		if player:GetAttribute("PlayerColor") == color then
			return player
		end
	end
	return nil
end

function PawnManager:movePawnToStart(pawn, roomId)
	if not self:canLeaveHome(pawn, roomId) then
		return false
	end

	local color = pawn:GetAttribute("PlayerColor")
	local startFields = PAWN_CONFIG.START_FIELDS
	local startFieldId = startFields[color]

	local roomMap = workspace:FindFirstChild("Room_" .. roomId)
	if not roomMap then return false end

	local Fields = roomMap:FindFirstChild("Fields")
	if not Fields then return false end

	local startField = Fields:FindFirstChild("Field" .. startFieldId)
	if not startField then return false end

	-- Perform move
	local success = pcall(function()
		local targetPosition = startField.Position + Vector3.new(0, PAWN_CONFIG.HEIGHT_OFFSET, 0)
		self:playMoveAnimation(pawn, targetPosition)

		-- Update attributes
		pawn:SetAttribute("InPlay", true)
		pawn:SetAttribute("CurrentField", startFieldId)
		pawn:SetAttribute("InFinalStretch", false)
		pawn:SetAttribute("FinalFieldPosition", 0)

		-- Handle captures and collisions
		self:checkForCaptures(pawn, startField, roomId)
		self:resolveFieldCollision(pawn, startField, roomId)
	end)

	return success
end

function PawnManager:isFieldBlockaded(field, playerColor, roomId)
	local pawnsFolder = self:getPawnsFolder(roomId)
	if not pawnsFolder then return false end

	local fieldId = field:GetAttribute("FieldID")
	local enemyPawns = 0

	for _, pawn in ipairs(pawnsFolder:GetChildren()) do
		if pawn:GetAttribute("CurrentField") == fieldId and 
			pawn:GetAttribute("PlayerColor") ~= playerColor then
			enemyPawns += 1
			if enemyPawns >= 2 then
				return true -- Blockade found
			end
		end
	end

	return false
end

function PawnManager:movePawnForward(pawn, steps, roomId)
	local currentFieldId = pawn:GetAttribute("CurrentField")
	if not currentFieldId then
		warn("[PawnManager] No current field ID for pawn:", pawn.Name)
		return false
	end

	local color = pawn:GetAttribute("PlayerColor")
	if not color then
		warn("[PawnManager] No color for pawn:", pawn.Name)
		return false
	end

	-- Find room map and Fields folder
	local roomMap = workspace:FindFirstChild("Room_" .. roomId)
	if not roomMap then
		warn("[PawnManager] Room map not found:", roomId)
		return false
	end

	local Fields = roomMap:FindFirstChild("Fields")
	if not Fields then
		warn("[PawnManager] Fields folder not found in room:", roomId)
		return false
	end

	local entryFields = PAWN_CONFIG.HOME_ENTRIES
	local nextFieldId = ((currentFieldId + steps - 1) % 40) + 1

	print(string.format("[PawnManager] Moving pawn: Color=%s, From=%d, To=%d", color, currentFieldId, nextFieldId))

	-- Check entry to final stretch
	if currentFieldId <= entryFields[color] and currentFieldId + steps > entryFields[color] then
		local stepsToEntry = entryFields[color] - currentFieldId
		local remainingSteps = steps - stepsToEntry

		print(string.format("[PawnManager] Entering final stretch: Total=%d, ToEntry=%d, Remaining=%d", steps, stepsToEntry, remainingSteps))

		if remainingSteps > 0 and remainingSteps <= 4 then
			pawn:SetAttribute("InFinalStretch", true)
			return self:movePawnInFinalStretch(pawn, remainingSteps, roomId)
		else
			return false -- Invalid move
		end
	end

	-- Find target field
	local targetField = Fields:FindFirstChild("Field" .. nextFieldId)
	if not targetField then
		warn(string.format("[PawnManager] Target field Field%d not found", nextFieldId))
		return false
	end

	-- Check collisions on target field
	if self:isFieldOccupiedBySameColor(targetField, color, roomId) then
		print("[PawnManager] Target field occupied by own pawn")
		return false
	end

	-- Perform move
	local targetPos = targetField.Position + Vector3.new(0, PAWN_CONFIG.HEIGHT_OFFSET, 0)
	self:playMoveAnimation(pawn, targetPos)
	pawn:SetAttribute("CurrentField", nextFieldId)

	-- Handle captures and collisions
	self:checkForCaptures(pawn, targetField, roomId)
	self:resolveFieldCollision(pawn, targetField, roomId)

	print(string.format("[PawnManager] Pawn successfully moved to field %d", nextFieldId))
	return true
end

function PawnManager:movePawnInFinalStretch(pawn, steps, roomId)
	if steps <= 0 then return false end

	local currentPosition = pawn:GetAttribute("FinalFieldPosition") or 0
	local targetPosition = currentPosition + steps

	-- Check if exact steps needed
	if targetPosition > 4 then
		local player = self:getPlayerByColor(pawn:GetAttribute("PlayerColor"))
		if player then
			self:notifyPlayer(player, "Potrzebujesz dokladnej liczby kroków, aby wejsc do domu!")
		end
		return false
	end

	local color = pawn:GetAttribute("PlayerColor")
	local roomMap = workspace:FindFirstChild("Room_" .. roomId)
	if not roomMap then return false end

	-- Try to find FinalFields or create home positions
	local homeBase = roomMap:FindFirstChild("HomeBase")
	if not homeBase then return false end

	local homeFolder = homeBase:FindFirstChild(color .. "Home")
	if not homeFolder then return false end

	-- Use home positions for final stretch (simplified)
	local finalPosition = homeFolder:FindFirstChild("Position" .. (targetPosition % 4 + 1))
	if not finalPosition then return false end

	-- Perform move
	local targetPos = finalPosition.Position + Vector3.new(0, PAWN_CONFIG.HEIGHT_OFFSET * 2, 0)
	self:playMoveAnimation(pawn, targetPos)

	-- Update attributes
	pawn:SetAttribute("FinalFieldPosition", targetPosition)
	pawn:SetAttribute("InFinalStretch", true)
	pawn:SetAttribute("CurrentField", nil)

	-- Check win condition
	if targetPosition == 4 then
		pawn:SetAttribute("Finished", true)
		self:checkWinCondition(color, roomId)
	end

	return true
end

function PawnManager:playMoveAnimation(pawn, targetPosition)
	if not pawn.PrimaryPart then
		warn("[PawnManager] No PrimaryPart for pawn:", pawn.Name)
		return
	end

	local startPos = pawn.PrimaryPart.Position
	local midPos = startPos + Vector3.new(0, PAWN_CONFIG.HEIGHT_OFFSET * 1.5, 0)
	local endPos = targetPosition
	local movementComplete = false

	-- Animation up
	local upTween = TweenService:Create(pawn.PrimaryPart, 
		TweenInfo.new(ANIMATIONS.MOVE.UP_TIME, ANIMATIONS.MOVE.STYLE, ANIMATIONS.MOVE.DIRECTION),
		{Position = midPos}
	)

	-- Animation horizontal
	local moveTween = TweenService:Create(pawn.PrimaryPart,
		TweenInfo.new(ANIMATIONS.MOVE.MOVE_TIME, ANIMATIONS.MOVE.STYLE, ANIMATIONS.MOVE.DIRECTION),
		{Position = Vector3.new(endPos.X, midPos.Y, endPos.Z)}
	)

	-- Animation down
	local downTween = TweenService:Create(pawn.PrimaryPart,
		TweenInfo.new(ANIMATIONS.MOVE.DOWN_TIME, ANIMATIONS.MOVE.STYLE, ANIMATIONS.MOVE.DIRECTION),
		{Position = endPos}
	)

	upTween.Completed:Connect(function()
		moveTween:Play()
	end)

	moveTween.Completed:Connect(function()
		downTween:Play()
	end)

	downTween.Completed:Connect(function()
		movementComplete = true
	end)

	upTween:Play()

	-- Wait for animation to complete
	repeat task.wait() until movementComplete
end

function PawnManager:checkForCaptures(pawn, field, roomId)
	-- Check if field is safe
	if field:GetAttribute("Safe") then return false end

	if table.find(PAWN_CONFIG.SAFE_FIELDS, field:GetAttribute("FieldID")) then
		return false
	end

	local pawnsFolder = self:getPawnsFolder(roomId)
	if not pawnsFolder then return false end

	local captured = false
	local enemyPawns = {}

	-- Collect enemy pawns on field
	for _, otherPawn in ipairs(pawnsFolder:GetChildren()) do
		if otherPawn ~= pawn and
			otherPawn:GetAttribute("CurrentField") == field:GetAttribute("FieldID") and
			otherPawn:GetAttribute("PlayerColor") ~= pawn:GetAttribute("PlayerColor") then
			table.insert(enemyPawns, otherPawn)
		end
	end

	-- Can only capture if exactly one enemy pawn (no blockade)
	if #enemyPawns == 1 then
		self:returnPawnToHome(enemyPawns[1])
		captured = true

		-- Notify about capture
		local capturedColor = enemyPawns[1]:GetAttribute("PlayerColor")
		local capturingColor = pawn:GetAttribute("PlayerColor")

		for _, player in ipairs(Players:GetPlayers()) do
			if player:GetAttribute("PlayerColor") == capturingColor then
				self:notifyPlayer(player, "Zbiles pionek przeciwnika!")
			elseif player:GetAttribute("PlayerColor") == capturedColor then
				self:notifyPlayer(player, "Twój pionek zostal zbity!")
			end
		end
	end

	return captured
end

function PawnManager:returnPawnToHome(pawn)
	local color = pawn:GetAttribute("PlayerColor")
	local pawnNumber = pawn:GetAttribute("PawnNumber")
	local roomId = pawn:GetAttribute("RoomId")

	if not color or not pawnNumber or not roomId then
		warn("[PawnManager] Missing required attributes for pawn:", 
			"color=", tostring(color), 
			"number=", tostring(pawnNumber), 
			"roomId=", tostring(roomId))
		return
	end

	-- Find room map
	local roomMap = workspace:FindFirstChild("Room_" .. roomId)
	if not roomMap then
		warn("[PawnManager] Room map not found:", roomId)
		return
	end

	-- Find HomeBase in room map
	local homeBase = roomMap:FindFirstChild("HomeBase")
	if not homeBase then
		warn("[PawnManager] HomeBase not found in room:", roomId)
		return
	end

	-- Find home folder for color
	local homeFolder = homeBase:FindFirstChild(color .. "Home")
	if not homeFolder then
		warn("[PawnManager] Home base not found for color:", color)
		return
	end

	-- Find home position
	local homePosition = homeFolder:FindFirstChild("Position" .. pawnNumber)
	if not homePosition then
		warn(string.format("[PawnManager] Position%d not found for color %s", pawnNumber, color))
		return
	end

	-- Calculate target position and perform move
	local targetPos = homePosition.Position + Vector3.new(0, PAWN_CONFIG.HEIGHT_OFFSET, 0)
	self:playMoveAnimation(pawn, targetPos)

	-- Reset pawn attributes
	pawn:SetAttribute("InPlay", false)
	pawn:SetAttribute("CurrentField", nil)
	pawn:SetAttribute("InFinalStretch", false)
	pawn:SetAttribute("FinalFieldPosition", 0)
	pawn:SetAttribute("Finished", false)

	print(string.format("[PawnManager] Pawn %s returned to position %d in home", pawn.Name, pawnNumber))
end

function PawnManager:resolveFieldCollision(pawn, field, roomId)
	local fieldId = field:GetAttribute("FieldID")
	local pawnsFolder = self:getPawnsFolder(roomId)
	if not pawnsFolder then return end

	local pawnsOnField = {}
	for _, otherPawn in ipairs(pawnsFolder:GetChildren()) do
		if otherPawn:GetAttribute("CurrentField") == fieldId then
			table.insert(pawnsOnField, otherPawn)
		end
	end

	local basePosition = field.Position + Vector3.new(0, PAWN_CONFIG.HEIGHT_OFFSET, 0)

	-- Arrange pawns on field in circle formation
	if #pawnsOnField <= 1 then
		-- Single pawn - center position
		if pawnsOnField[1] and pawnsOnField[1].PrimaryPart then
			pawnsOnField[1]:SetPrimaryPartCFrame(CFrame.new(basePosition))
		end
	else
		-- Multiple pawns - circle arrangement
		local radius = PAWN_CONFIG.MULTI_PAWN_SPACING
		local angleStep = (2 * math.pi) / #pawnsOnField

		for i, currentPawn in ipairs(pawnsOnField) do
			if currentPawn.PrimaryPart then
				local angle = angleStep * (i - 1)
				local offsetX = math.cos(angle) * radius
				local offsetZ = math.sin(angle) * radius
				local newPosition = basePosition + Vector3.new(offsetX, 0, offsetZ)

				currentPawn:SetPrimaryPartCFrame(CFrame.new(newPosition))
			end
		end
	end
end

function PawnManager:checkWinCondition(color, roomId)
	local pawnsFolder = self:getPawnsFolder(roomId)
	if not pawnsFolder then return end

	local finishedPawns = 0
	for _, pawn in ipairs(pawnsFolder:GetChildren()) do
		if pawn:GetAttribute("PlayerColor") == color and
			pawn:GetAttribute("Finished") then
			finishedPawns += 1
		end
	end

	-- Check if all pawns reached home
	if finishedPawns == 4 then
		print("[PawnManager] Player", color, "has won the game in room", roomId)

		-- Set winner
		self.gameState.Winner.Value = color

		-- Notify players
		for _, player in ipairs(Players:GetPlayers()) do
			if player:GetAttribute("RoomId") == roomId then
				if player:GetAttribute("PlayerColor") == color then
					self:notifyPlayer(player, "GRATULACJE! Wygrales gre!")
				else
					self:notifyPlayer(player, string.format("Gracz %s wygral gre!", color))
				end
			end
		end

		-- End game
		local MultiplayerManager = require(game.ServerScriptService.MultiplayerManager)
		MultiplayerManager:handleGameEnd(roomId, color)
	end
end

function PawnManager:checkIfPlayerHasAnyPawnOnBoard(playerColor, roomId)
	local pawnsFolder = self:getPawnsFolder(roomId)
	if not pawnsFolder then return false end

	for _, pawn in ipairs(pawnsFolder:GetChildren()) do
		if pawn:GetAttribute("PlayerColor") == playerColor and 
			pawn:GetAttribute("InPlay") then
			return true
		end
	end
	return false
end

function PawnManager:highlightPawn(pawn, highlight)
	if not pawn.PrimaryPart then return end

	if highlight then
		-- Highlight pawn
		pawn.PrimaryPart.Material = Enum.Material.Neon
		local highlightEffect = Instance.new("PointLight")
		highlightEffect.Name = "HighlightEffect"
		highlightEffect.Range = 5
		highlightEffect.Brightness = 2
		highlightEffect.Color = Color3.fromRGB(255, 255, 0)
		highlightEffect.Parent = pawn.PrimaryPart
	else
		-- Remove highlight
		pawn.PrimaryPart.Material = Enum.Material.Plastic
		local highlightEffect = pawn.PrimaryPart:FindFirstChild("HighlightEffect")
		if highlightEffect then
			highlightEffect:Destroy()
		end
	end
end

function PawnManager:unhighlightAllPawns(roomId)
	local pawnsFolder = self:getPawnsFolder(roomId)
	if not pawnsFolder then 
		warn("[PawnManager] No pawns folder found for room:", roomId)
		return 
	end

	-- Iterate through all pawns in the room
	for _, pawn in ipairs(pawnsFolder:GetChildren()) do
		if pawn and pawn.PrimaryPart then
			-- Reset material to default
			pawn.PrimaryPart.Material = Enum.Material.Plastic

			-- Remove highlight effect if it exists
			local highlightEffect = pawn.PrimaryPart:FindFirstChild("HighlightEffect")
			if highlightEffect then
				highlightEffect:Destroy()
			end
		end
	end

	-- Reset game state flags
	if self.gameState then
		self.gameState.AllowPawnSelection.Value = false
	end

	print("[PawnManager] All pawns unhighlighted for room:", roomId)
end

function PawnManager:isFieldOccupiedBySameColor(field, color, roomId)
	if field:GetAttribute("Safe") then return false end

	local pawnsFolder = self:getPawnsFolder(roomId)
	if not pawnsFolder then return false end

	local sameColorCount = 0
	for _, pawn in ipairs(pawnsFolder:GetChildren()) do
		if pawn:GetAttribute("CurrentField") == field:GetAttribute("FieldID") and
			pawn:GetAttribute("PlayerColor") == color then
			sameColorCount += 1
			if sameColorCount >= GAME_CONFIG.MAX_PAWNS_PER_FIELD then
				return true
			end
		end
	end

	return false
end

function PawnManager:notifyPlayer(player, message)
	local SystemNotification = ReplicatedStorage:FindFirstChild("SystemNotification")
	if SystemNotification and player and player.Parent then
		pcall(function()
			SystemNotification:FireClient(player, "Info", message, "info")
		end)
	end
end

return PawnManager