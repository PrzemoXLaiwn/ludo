local LoadingScreen = {}

-- Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")

-- Constants
local LOADING_TIPS = {
	"Roll a six to get an extra turn!",
	"Knock out opponent's pawns to send them back.",
	"Plan your moves strategically.",
	"Safe zones protect your pawns.",
	"First to get all pawns home wins!",
	"Team up with other players!",
	"Use shortcuts to advance quickly!",
	"Watch out for opponent's strategies!",
	"Form alliances with other players!",
	"Defense is sometimes better than offense."
}

local GUI_CONFIG = {
	COLORS = {
		BACKGROUND = Color3.fromRGB(20, 20, 30),
		PROGRESS_BG = Color3.fromRGB(40, 40, 50),
		PROGRESS_FILL = Color3.fromRGB(0, 120, 255),
		PROGRESS_GLOW = Color3.fromRGB(0, 150, 255),
		TEXT = Color3.fromRGB(255, 255, 255),
		TEXT_SECONDARY = Color3.fromRGB(180, 180, 180),
		LOGO_ACCENT = Color3.fromRGB(0, 200, 255)
	},
	ANIMATION = {
		PROGRESS_TWEEN = TweenInfo.new(5.0, Enum.EasingStyle.Quad), -- Increased from 0.5 to 2.0
		FADE_TWEEN = TweenInfo.new(1.5, Enum.EasingStyle.Sine), -- Increased from 0.5 to 1.5
		TIP_CHANGE_INTERVAL = 3 -- Increased from 3 to 5
	},
	UI = {
		CORNER_RADIUS = UDim.new(0.5, 0),
		PROGRESS_BAR_HEIGHT = 0.03,
		PROGRESS_BAR_WIDTH = 0.7
	}
}

-- Private functions remain the same
local function createCorner(parent, radius)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = radius or GUI_CONFIG.UI.CORNER_RADIUS
	corner.Parent = parent
	return corner
end

local function createGlow(parent)
	local glow = Instance.new("ImageLabel")
	glow.BackgroundTransparency = 1
	glow.Image = "rbxassetid://7911983770"
	glow.ImageColor3 = GUI_CONFIG.COLORS.PROGRESS_GLOW
	glow.ImageTransparency = 0.8
	glow.Size = UDim2.fromScale(1.2, 2)
	glow.Position = UDim2.fromScale(-0.1, -0.5)
	glow.Parent = parent
	return glow
end

-- Helper function to safely tween transparency
local function tweenTransparency(instance, tweenInfo)
	if instance:IsA("GuiObject") then
		local properties = {}

		if instance.BackgroundTransparency ~= nil then
			properties.BackgroundTransparency = 1
		end

		if instance:IsA("TextLabel") and instance.TextTransparency ~= nil then
			properties.TextTransparency = 1
		end

		if instance:IsA("ImageLabel") and instance.ImageTransparency ~= nil then
			properties.ImageTransparency = 1
		end

		if next(properties) then
			TweenService:Create(
				instance,
				tweenInfo,
				properties
			):Play()
		end
	end
end

function LoadingScreen.new()
	local self = {}
	local isDestroyed = false

	-- Create main GUI
	local screen = Instance.new("ScreenGui")
	screen.Name = "LoadingScreen"
	screen.IgnoreGuiInset = true

	-- Background with animated gradient
	local background = Instance.new("Frame")
	background.Size = UDim2.fromScale(1, 1)
	background.BackgroundColor3 = GUI_CONFIG.COLORS.BACKGROUND
	background.BackgroundTransparency = 0
	background.Parent = screen

	-- Create animated gradient
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 45
	gradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(45, 0, 180)),
		ColorSequenceKeypoint.new(0.3, Color3.fromRGB(0, 120, 255)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(130, 0, 255)),
		ColorSequenceKeypoint.new(0.7, Color3.fromRGB(0, 120, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(45, 0, 180))
	})
	gradient.Parent = background

	-- Slower gradient animation
	local gradientTween = TweenService:Create(
		gradient,
		TweenInfo.new(15, Enum.EasingStyle.Linear, Enum.EasingDirection.In, -1), -- Increased from 8 to 15
		{Offset = Vector2.new(1, 0)}
	)

	local crossGradient = Instance.new("UIGradient")
	crossGradient.Rotation = -45
	crossGradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.4),
		NumberSequenceKeypoint.new(0.5, 0.2),
		NumberSequenceKeypoint.new(1, 0.4)
	})
	crossGradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(60, 140, 255)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(200, 0, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(60, 140, 255))
	})
	crossGradient.Parent = background

	-- Slower cross gradient animation
	local crossGradientTween = TweenService:Create(
		crossGradient,
		TweenInfo.new(20, Enum.EasingStyle.Linear, Enum.EasingDirection.In, -1), -- Increased from 12 to 20
		{Offset = Vector2.new(-1, 0)}
	)

	gradientTween:Play()
	crossGradientTween:Play()

	-- Rest of the code remains the same
	-- Logo
	local logo = Instance.new("ImageLabel")
	logo.Size = UDim2.fromScale(0.3, 0.3)
	logo.Position = UDim2.fromScale(0.35, 0.2)
	logo.BackgroundTransparency = 1
	logo.Image = "rbxassetid://YOUR_LOGO_ID"
	logo.ImageTransparency = 0
	logo.Parent = background

	-- Loading bar container
	local progressBG = Instance.new("Frame")
	progressBG.Name = "ProgressBG"
	progressBG.Size = UDim2.fromScale(GUI_CONFIG.UI.PROGRESS_BAR_WIDTH, GUI_CONFIG.UI.PROGRESS_BAR_HEIGHT)
	progressBG.Position = UDim2.fromScale(0.15, 0.6)
	progressBG.BackgroundColor3 = GUI_CONFIG.COLORS.PROGRESS_BG
	progressBG.Parent = background
	createCorner(progressBG)

	-- Loading bar fill
	local progressFill = Instance.new("Frame")
	progressFill.Name = "ProgressFill"
	progressFill.Size = UDim2.fromScale(0, 1)
	progressFill.BackgroundColor3 = GUI_CONFIG.COLORS.PROGRESS_FILL
	progressFill.Parent = progressBG
	createCorner(progressFill)
	createGlow(progressFill)

	-- Status text
	local statusText = Instance.new("TextLabel")
	statusText.Size = UDim2.fromScale(0.7, 0.05)
	statusText.Position = UDim2.fromScale(0.15, 0.65)
	statusText.BackgroundTransparency = 1
	statusText.Font = Enum.Font.GothamBold
	statusText.TextColor3 = GUI_CONFIG.COLORS.TEXT
	statusText.TextScaled = true
	statusText.Text = "Loading..."
	statusText.Parent = background

	-- Tips
	local tipText = Instance.new("TextLabel")
	tipText.Size = UDim2.fromScale(0.7, 0.05)
	tipText.Position = UDim2.fromScale(0.15, 0.75)
	tipText.BackgroundTransparency = 1
	tipText.Font = Enum.Font.GothamMedium
	tipText.TextColor3 = GUI_CONFIG.COLORS.TEXT_SECONDARY
	tipText.TextScaled = true
	tipText.Text = LOADING_TIPS[math.random(1, #LOADING_TIPS)]
	tipText.Parent = background

	local tipConnection
	local tipUpdateCoroutine

	function self:show()
		if isDestroyed then
			warn("Attempted to show a destroyed LoadingScreen")
			return
		end

		screen.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

		local lastTipIndex = 1

		tipUpdateCoroutine = coroutine.create(function()
			while true do
				task.wait(GUI_CONFIG.ANIMATION.TIP_CHANGE_INTERVAL)
				if isDestroyed then break end

				local newIndex
				repeat
					newIndex = math.random(1, #LOADING_TIPS)
				until newIndex ~= lastTipIndex

				lastTipIndex = newIndex

				TweenService:Create(tipText, GUI_CONFIG.ANIMATION.FADE_TWEEN, {TextTransparency = 1}):Play()
				task.wait(1.5) -- Increased from 0.5 to 1.5

				if isDestroyed then break end

				tipText.Text = LOADING_TIPS[newIndex]
				TweenService:Create(tipText, GUI_CONFIG.ANIMATION.FADE_TWEEN, {TextTransparency = 0}):Play()
			end
		end)

		coroutine.resume(tipUpdateCoroutine)
	end

	function self:updateProgress(progress, status)
		if isDestroyed then
			warn("Attempted to update progress on a destroyed LoadingScreen")
			return
		end

		progress = math.clamp(progress, 0, 1)

		TweenService:Create(
			progressFill,
			GUI_CONFIG.ANIMATION.PROGRESS_TWEEN,
			{Size = UDim2.fromScale(progress, 1)}
		):Play()

		if status then
			statusText.Text = status
		end
	end

	function self:hide()
		if isDestroyed then
			warn("Attempted to hide an already destroyed LoadingScreen")
			return
		end

		isDestroyed = true

		if tipUpdateCoroutine then
			coroutine.close(tipUpdateCoroutine)
		end

		for _, instance in ipairs(background:GetDescendants()) do
			tweenTransparency(instance, GUI_CONFIG.ANIMATION.FADE_TWEEN)
		end

		tweenTransparency(background, GUI_CONFIG.ANIMATION.FADE_TWEEN)

		task.delay(GUI_CONFIG.ANIMATION.FADE_TWEEN.Time + 0.5, function()
			screen:Destroy()
		end)
	end

	function self:error(message)
		if isDestroyed then
			warn("Attempted to show error on a destroyed LoadingScreen")
			return
		end

		statusText.TextColor3 = Color3.fromRGB(255, 75, 75)
		statusText.Text = "Error: " .. message
		progressFill.BackgroundColor3 = Color3.fromRGB(255, 75, 75)
	end

	return self
end

return LoadingScreen