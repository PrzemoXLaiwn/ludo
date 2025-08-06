local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Player = Players.LocalPlayer
local PlayerGui = Player:WaitForChild("PlayerGui")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

local WAIT_FOR_EVENTS_TIMEOUT = 10

local function isMobile()
	return UserInputService.TouchEnabled and not UserInputService.MouseEnabled
end

local function getDeviceSizes()
	local viewportSize = workspace.CurrentCamera.ViewportSize
	local screenWidth = viewportSize.X
	local screenHeight = viewportSize.Y
	local aspectRatio = screenWidth/screenHeight

	local function calculateTextSize()
		local baseSize = math.min(screenWidth * 0.02, screenHeight * 0.03)
		return math.clamp(baseSize, 14, 24)
	end

	if isMobile() then
		if aspectRatio < 1 then
			return {
				frameWidth = 0.8,
				frameHeight = 0.08,
				textSize = calculateTextSize(),
				cornerRadius = math.min(screenWidth * 0.02, 16),
				positionY = 0.05
			}
		else
			return {
				frameWidth = 0.4,
				frameHeight = 0.12,
				textSize = calculateTextSize(),
				cornerRadius = math.min(screenWidth * 0.015, 12),
				positionY = 0.02
			}
		end
	else
		return {
			frameWidth = math.clamp(0.25 * (1920/screenWidth), 0.2, 0.35),
			frameHeight = math.clamp(0.08 * (1080/screenHeight), 0.07, 0.12),
			textSize = calculateTextSize(),
			cornerRadius = math.min(screenWidth * 0.01, 10),
			positionY = 0.02
		}
	end
end

local TimerUI = {}

function TimerUI.new()
	local sizes = getDeviceSizes()

	local existingUI = PlayerGui:FindFirstChild("TimerGUI")
	if existingUI then
		existingUI:Destroy()
	end

	-- Create ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = "TimerGUI"
	gui.ResetOnSpawn = false
	gui.Parent = PlayerGui

	-- Container frame with shadow
	local containerFrame = Instance.new("Frame")
	containerFrame.Name = "ContainerFrame"
	containerFrame.Size = UDim2.new(sizes.frameWidth, 0, sizes.frameHeight, 0)
	containerFrame.Position = UDim2.new(0.5, 0, sizes.positionY, 0)
	containerFrame.AnchorPoint = Vector2.new(0.5, 0)
	containerFrame.BackgroundTransparency = 1
	containerFrame.Visible = false -- Start hidden
	containerFrame.Parent = gui

	-- Shadow effect
	local shadow = Instance.new("ImageLabel")
	shadow.Name = "Shadow"
	shadow.AnchorPoint = Vector2.new(0.5, 0.5)
	shadow.BackgroundTransparency = 1
	shadow.Position = UDim2.new(0.5, 0, 0.5, 0)
	shadow.Size = UDim2.new(1, 20, 1, 20)
	shadow.ZIndex = 1
	shadow.Image = "rbxassetid://1316045217"
	shadow.ImageColor3 = Color3.fromRGB(0, 0, 0)
	shadow.ImageTransparency = 0.6
	shadow.Parent = containerFrame

	-- Main frame
	local frame = Instance.new("Frame")
	frame.Name = "TimerFrame"
	frame.Size = UDim2.new(1, 0, 1, 0)
	frame.BackgroundColor3 = Color3.fromRGB(35, 35, 35)
	frame.ZIndex = 2
	frame.Parent = containerFrame

	-- Gradient effect
	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(45, 45, 45)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(35, 35, 35))
	})
	gradient.Rotation = 45
	gradient.Parent = frame

	-- Rounded corners
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, sizes.cornerRadius)
	corner.Parent = frame

	-- Inner container for padding
	local innerContainer = Instance.new("Frame")
	innerContainer.Name = "InnerContainer"
	innerContainer.Size = UDim2.new(1, -20, 1, -10)
	innerContainer.Position = UDim2.new(0, 10, 0, 5)
	innerContainer.BackgroundTransparency = 1
	innerContainer.ZIndex = 3
	innerContainer.Parent = frame

	-- Game Timer label
	local gameTimer = Instance.new("TextLabel")
	gameTimer.Name = "GameTimer"
	gameTimer.Size = UDim2.new(1, 0, 0.5, 0)
	gameTimer.BackgroundTransparency = 1
	gameTimer.TextColor3 = Color3.fromRGB(255, 255, 255)
	gameTimer.Font = Enum.Font.GothamBold
	gameTimer.TextSize = sizes.textSize
	gameTimer.Text = "Game Time: --:--"
	gameTimer.ZIndex = 3
	gameTimer.Parent = innerContainer

	-- Turn Timer label
	local turnTimer = Instance.new("TextLabel")
	turnTimer.Name = "TurnTimer"
	turnTimer.Size = UDim2.new(1, 0, 0.5, 0)
	turnTimer.Position = UDim2.new(0, 0, 0.5, 0)
	turnTimer.BackgroundTransparency = 1
	turnTimer.TextColor3 = Color3.fromRGB(255, 255, 255)
	turnTimer.Font = Enum.Font.GothamBold
	turnTimer.TextSize = sizes.textSize
	turnTimer.Text = "Turn Time: --"
	turnTimer.ZIndex = 3
	turnTimer.Parent = innerContainer

	local timerUI = {
		ScreenGui = gui,
		Frame = containerFrame,
		GameTimer = gameTimer,
		TurnTimer = turnTimer,
		WarningGlow = nil
	}

	-- Connect to room events
	local function handleRoomJoin()
		local tweenInfo = TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		containerFrame.Position = UDim2.new(0.5, 0, sizes.positionY - 0.1, 0)
		containerFrame.Visible = true

		local tween = TweenService:Create(containerFrame, tweenInfo, {
			Position = UDim2.new(0.5, 0, sizes.positionY, 0)
		})
		tween:Play()
	end

	local function handleRoomLeave()
		local tweenInfo = TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		local tween = TweenService:Create(containerFrame, tweenInfo, {
			Position = UDim2.new(0.5, 0, sizes.positionY - 0.1, 0)
		})
		tween:Play()

		tween.Completed:Connect(function()
			containerFrame.Visible = false
		end)
	end

	-- Connect to RoomID attribute changes
	Player:GetAttributeChangedSignal("RoomId"):Connect(function()
		local roomId = Player:GetAttribute("RoomId")
		if roomId and roomId ~= "" then
			handleRoomJoin()
		else
			handleRoomLeave()
		end
	end)

	-- Connect to leave room event
	ReplicatedStorage:WaitForChild("LeaveRoom").OnClientEvent:Connect(function()
		handleRoomLeave()
	end)

	return timerUI
end

local function formatTime(seconds)
	local minutes = math.floor(seconds / 60)
	local remainingSeconds = seconds % 60
	return string.format("%02d:%02d", minutes, remainingSeconds)
end

local function waitForEvent(eventName)
	local startTime = tick()
	local event

	repeat
		event = ReplicatedStorage:FindFirstChild(eventName)
		if not event then
			task.wait(0.1)
		end
	until event or (tick() - startTime) >= WAIT_FOR_EVENTS_TIMEOUT

	if not event then
		warn(string.format("[TimerUI] Could not find event %s after %d seconds", eventName, WAIT_FOR_EVENTS_TIMEOUT))
	end

	return event
end

local function initializeTimerSystem()
	local gameState = ReplicatedStorage:WaitForChild("GameState", WAIT_FOR_EVENTS_TIMEOUT)
	if not gameState then
		error("[TimerUI] GameState not found")
		return
	end

	local timerUI = TimerUI.new()

	-- Check initial room state
	local roomId = Player:GetAttribute("RoomId")
	if roomId and roomId ~= "" then
		timerUI.Frame.Visible = true
	end

	local timerUpdate = waitForEvent("TimerUpdate")
	local turnTimerWarning = waitForEvent("TurnTimerWarning")

	if timerUpdate then
		timerUpdate.OnClientEvent:Connect(function(timerType, value)
			if not timerUI.ScreenGui.Parent then return end

			if timerType == "game" then
				timerUI.GameTimer.Text = "Game Time: " .. formatTime(value)
			elseif timerType == "turn" then
				timerUI.TurnTimer.Text = "Turn Time: " .. value
				if value <= 10 then
					timerUI.TurnTimer.TextColor3 = Color3.fromRGB(255, 50, 50)
				else
					timerUI.TurnTimer.TextColor3 = Color3.fromRGB(255, 255, 255)
				end
			end
		end)
	end

	gameState.GameInProgress.Changed:Connect(function(inProgress)
		if not inProgress and timerUI.ScreenGui.Parent then
			timerUI.TurnTimer.Text = "Turn Time: --"
			timerUI.GameTimer.Text = "Game Time: --:--"
			timerUI.TurnTimer.TextColor3 = Color3.fromRGB(255, 255, 255)
		end
	end)

	-- Handle window resizing and orientation changes
	local function updateUIScale()
		if timerUI.ScreenGui.Parent then
			local sizes = getDeviceSizes()

			timerUI.Frame.Size = UDim2.new(sizes.frameWidth, 0, sizes.frameHeight, 0)
			if timerUI.Frame.Visible then
				timerUI.Frame.Position = UDim2.new(0.5, 0, sizes.positionY, 0)
			end

			timerUI.GameTimer.TextSize = sizes.textSize
			timerUI.TurnTimer.TextSize = sizes.textSize
		end
	end

	UserInputService.WindowFocused:Connect(updateUIScale)
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(updateUIScale)

	if isMobile() then
		UserInputService.LastInputTypeChanged:Connect(function()
			task.wait(0.1)
			updateUIScale()
		end)
	end
end

task.spawn(function()
	task.wait(1)
	local success, result = pcall(initializeTimerSystem)
	if not success then
		warn("[TimerUI] Failed to initialize TimerManager:", result)
	end
end)