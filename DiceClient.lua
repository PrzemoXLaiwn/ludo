local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local ServerStorage = game:GetService("ServerStorage")

local DiceClient = {}

local DICE_CONFIG = {
	ANIMATION = {
		ROLL_DURATION = 1,
		FADE_DURATION = 0.5,
		HEIGHT_OFFSET = 5,
		ROTATIONS = 3
	},
	RESULT_DISPLAY_TIME = 2
}

function DiceClient.new()
	local self = {}
	self.diceModel = nil
	self.isRolling = false
	self.gameState = ReplicatedStorage:WaitForChild("GameState")

	-- Initialize events
	self.rollEvent = ReplicatedStorage:WaitForChild("DiceRollEvent")
	self.resultEvent = ReplicatedStorage:WaitForChild("DiceRollResult")

	-- Set up result handling
	self.resultEvent.OnClientEvent:Connect(function(result)
		self:handleDiceResult(result)
	end)

	return setmetatable(self, {__index = DiceClient})
end

function DiceClient:createDiceModel()
	local diceTemplate = ServerStorage:WaitForChild("Dice")
	if not diceTemplate then
		warn("[DiceClient] Dice model not found")
		return nil
	end

	local newDice = diceTemplate:Clone()
	if not newDice.PrimaryPart then
		warn("[DiceClient] Dice model has no PrimaryPart")
		newDice:Destroy()
		return nil
	end

	for _, part in ipairs(newDice:GetDescendants()) do
		if part:IsA("BasePart") then
			part.Transparency = 0
		end
	end

	return newDice
end

function DiceClient:createAndPositionDice()
	if self.isRolling then return false end
	self.isRolling = true

	self.diceModel = self:createDiceModel()
	if not self.diceModel then
		self.isRolling = false
		return false
	end

	local roomId = self.gameState.RoomID.Value
	local room = workspace:FindFirstChild("Room_" .. roomId)
	if not room or not room.PrimaryPart then
		self.diceModel:Destroy()
		self.isRolling = false
		return false
	end

	local roomCenter = room.PrimaryPart.Position
	self.diceModel:SetPrimaryPartCFrame(CFrame.new(roomCenter + Vector3.new(0, 10, 0)))
	self.diceModel.Parent = room

	return true
end

function DiceClient:throwDice()
	local player = Players.LocalPlayer
	if not player then return end

	if self.gameState.CurrentPlayer.Value ~= player:GetAttribute("PlayerColor") then
		self:notifyPlayer("To nie twoja tura!")
		return
	end

	if self.gameState.DiceRollValue.Value > 0 and self.gameState.MustMove.Value then
		self:notifyPlayer("Musisz najpierw wykonac ruch!")
		return
	end

	if not self:createAndPositionDice() then return end
	self:playDiceAnimation()
	self.rollEvent:FireServer()
end

function DiceClient:playDiceAnimation()
	if not self.diceModel or not self.diceModel.PrimaryPart then return end

	local startPos = self.diceModel.PrimaryPart.Position
	local endPos = startPos + Vector3.new(0, DICE_CONFIG.ANIMATION.HEIGHT_OFFSET, 0)

	local rollInfo = TweenInfo.new(
		DICE_CONFIG.ANIMATION.ROLL_DURATION,
		Enum.EasingStyle.Cubic,
		Enum.EasingDirection.Out
	)

	local rollTween = TweenService:Create(self.diceModel.PrimaryPart, rollInfo, {
		CFrame = CFrame.new(endPos) * 
			CFrame.Angles(
				math.rad(360 * DICE_CONFIG.ANIMATION.ROTATIONS),
				math.rad(360 * DICE_CONFIG.ANIMATION.ROTATIONS),
				math.rad(360 * DICE_CONFIG.ANIMATION.ROTATIONS)
			)
	})

	rollTween:Play()
end

function DiceClient:handleDiceResult(result)
	if not self.diceModel then return end

	-- Update server state
	if self.gameState then
		self.gameState.DiceRollValue.Value = result
	end

	-- Update GUI
	local player = Players.LocalPlayer
	if player then
		local gui = player.PlayerGui:FindFirstChild("GameGUI")
		if gui and gui.MainFrame and gui.MainFrame:FindFirstChild("DiceLabel") then
			gui.MainFrame.DiceLabel.Text = "Result: " .. tostring(result)
		end
	end

	-- Notify result to client
	self.resultEvent:FireClient(Players.LocalPlayer, result)

	-- Clean up with fade animation
	self:fadeOutDice()

	-- Play success effects
	self:playEffects(result)
end

function DiceClient:fadeOutDice()
	if not self.diceModel then return end

	local fadeInfo = TweenInfo.new(DICE_CONFIG.ANIMATION.FADE_DURATION, Enum.EasingStyle.Linear)

	for _, part in ipairs(self.diceModel:GetDescendants()) do
		if part:IsA("BasePart") then
			TweenService:Create(part, fadeInfo, {Transparency = 1}):Play()
		end
	end

	task.delay(DICE_CONFIG.ANIMATION.FADE_DURATION, function()
		if self.diceModel then
			self.diceModel:Destroy()
			self.diceModel = nil
		end
		self.isRolling = false
	end)
end

function DiceClient:playEffects(result)
	-- Play dice roll sound if exists
	local sound = self.diceModel:FindFirstChild("RollSound")
	if sound then sound:Play() end

	-- Add additional effects based on result
	if result == 6 then
		local specialEffect = self.diceModel:FindFirstChild("SpecialEffect")
		if specialEffect then specialEffect:Emit() end
	end
end

function DiceClient:notifyPlayer(message)
	local notification = ReplicatedStorage:WaitForChild("SystemNotification")
	if notification then
		notification:FireClient(Players.LocalPlayer, "Info", message, "info")
	end
end

function DiceClient:cleanup()
	if self.diceModel then
		self.diceModel:Destroy()
		self.diceModel = nil
	end
	self.isRolling = false
end

return DiceClient