local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

-- Check if device is mobile
local function isMobile()
	return UserInputService.TouchEnabled and not UserInputService.MouseEnabled
end

-- Get proper sizes based on device
local function getDeviceSizes()
	if isMobile() then
		return {
			mainFrameSize = UDim2.new(0.9, 0, 0.7, 0),
			mainFramePos = UDim2.new(0.5, 0, 0.5, 0),
			titleSize = 18,
			textSize = 16,
			buttonSize = UDim2.new(0.4, 0, 0.07, 0),
			reportButtonSize = UDim2.new(0.2, 0, 0.06, 0),
			inputFieldHeight = 0.13
		}
	else
		return {
			mainFrameSize = UDim2.new(0.5, 0, 0.7, 0),
			mainFramePos = UDim2.new(0.5, 0, 0.5, 0),
			titleSize = 22,
			textSize = 18,
			buttonSize = UDim2.new(0.3, 0, 0.07, 0),
			reportButtonSize = UDim2.new(0.12, 0, 0.05, 0),
			inputFieldHeight = 0.15
		}
	end
end

-- Ensure RemoteEvent exists
local reportEvent = ReplicatedStorage:WaitForChild("ReportBugEvent")

local function createInputField(parent, placeholder, position)
	local sizes = getDeviceSizes()

	local container = Instance.new("Frame")
	container.Size = UDim2.new(0.9, 0, sizes.inputFieldHeight, 0)
	container.Position = position
	container.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
	container.BorderSizePixel = 0
	container.Parent = parent

	-- Add rounded corners
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = container

	-- Add scroll functionality with TextBox
	local scrollingFrame = Instance.new("ScrollingFrame")
	scrollingFrame.Size = UDim2.new(0.98, 0, 0.9, 0)
	scrollingFrame.Position = UDim2.new(0.01, 0, 0.05, 0)
	scrollingFrame.BackgroundTransparency = 1
	scrollingFrame.ScrollBarThickness = 4
	scrollingFrame.ScrollBarImageColor3 = Color3.fromRGB(200, 200, 200)
	scrollingFrame.Parent = container

	local textBox = Instance.new("TextBox")
	textBox.Size = UDim2.new(0.98, 0, 1, 0)
	textBox.BackgroundTransparency = 1
	textBox.TextColor3 = Color3.fromRGB(255, 255, 255)
	textBox.PlaceholderColor3 = Color3.fromRGB(180, 180, 180)
	textBox.PlaceholderText = placeholder
	textBox.Text = ""
	textBox.TextXAlignment = Enum.TextXAlignment.Left
	textBox.TextYAlignment = Enum.TextYAlignment.Top
	textBox.TextWrapped = true
	textBox.ClearTextOnFocus = false
	textBox.Font = Enum.Font.GothamMedium
	textBox.TextSize = sizes.textSize
	textBox.Parent = scrollingFrame

	-- Update canvas size when text changes
	textBox:GetPropertyChangedSignal("TextBounds"):Connect(function()
		scrollingFrame.CanvasSize = UDim2.new(0, 0, 0, textBox.TextBounds.Y + 20)
	end)

	return textBox
end

local function createLabel(parent, text, position)
	local sizes = getDeviceSizes()

	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(0.9, 0, 0.04, 0)
	label.Position = position
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextColor3 = Color3.fromRGB(255, 255, 255)
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Font = Enum.Font.GothamBold
	label.TextSize = sizes.textSize
	label.Parent = parent
	return label
end

local function createBugReportGui()
	local sizes = getDeviceSizes()

	-- Create ScreenGui
	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "BugReportGui"
	screenGui.ResetOnSpawn = false

	-- Create blur effect
	local blur = Instance.new("BlurEffect")
	blur.Size = 24
	blur.Enabled = false
	blur.Parent = game:GetService("Lighting")

	-- Main frame
	local mainFrame = Instance.new("Frame")
	mainFrame.Name = "MainFrame"
	mainFrame.Size = sizes.mainFrameSize
	mainFrame.Position = sizes.mainFramePos
	mainFrame.AnchorPoint = Vector2.new(0.5, 0.5)
	mainFrame.BackgroundColor3 = Color3.fromRGB(35, 35, 35)
	mainFrame.BorderSizePixel = 0
	mainFrame.Visible = false
	mainFrame.Parent = screenGui

	-- Add rounded corners and shadow
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = mainFrame

	-- Title bar
	local titleBar = Instance.new("Frame")
	titleBar.Size = UDim2.new(1, 0, 0.08, 0)
	titleBar.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
	titleBar.BorderSizePixel = 0
	titleBar.Parent = mainFrame

	local titleCorner = Instance.new("UICorner")
	titleCorner.CornerRadius = UDim.new(0, 10)
	titleCorner.Parent = titleBar

	-- Title
	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(0.9, 0, 1, 0)
	title.Position = UDim2.new(0.05, 0, 0, 0)
	title.BackgroundTransparency = 1
	title.Text = "Report Bug"
	title.TextColor3 = Color3.fromRGB(255, 255, 255)
	title.TextSize = sizes.titleSize
	title.Font = Enum.Font.GothamBold
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Parent = titleBar

	-- Close button
	local closeButton = Instance.new("TextButton")
	closeButton.Size = UDim2.new(0.06, 0, 0.7, 0)
	closeButton.Position = UDim2.new(0.92, 0, 0.15, 0)
	closeButton.BackgroundColor3 = Color3.fromRGB(255, 95, 95)
	closeButton.Text = "×"
	closeButton.TextColor3 = Color3.fromRGB(255, 255, 255)
	closeButton.TextSize = sizes.titleSize
	closeButton.Font = Enum.Font.GothamBold
	closeButton.Parent = titleBar

	local closeCorner = Instance.new("UICorner")
	closeCorner.CornerRadius = UDim.new(0, 6)
	closeCorner.Parent = closeButton

	-- Form fields
	local currentY = 0.1

	-- What happened field
	createLabel(mainFrame, "What happened? (Describe the issue)", UDim2.new(0.05, 0, currentY, 0))
	currentY = currentY + 0.05
	local whatHappenedBox = createInputField(mainFrame, "E.g., I couldn't move my pawn...", UDim2.new(0.05, 0, currentY, 0))
	currentY = currentY + sizes.inputFieldHeight + 0.03

	-- Steps field
	createLabel(mainFrame, "How can we reproduce this issue?", UDim2.new(0.05, 0, currentY, 0))
	currentY = currentY + 0.05
	local stepsBox = createInputField(mainFrame, "1. I joined the game\n2. I rolled the dice\n3. ...", UDim2.new(0.05, 0, currentY, 0))
	currentY = currentY + sizes.inputFieldHeight + 0.03

	-- Expected behavior field
	createLabel(mainFrame, "What should have happened?", UDim2.new(0.05, 0, currentY, 0))
	currentY = currentY + 0.05
	local expectedBox = createInputField(mainFrame, "E.g., The pawn should have moved...", UDim2.new(0.05, 0, currentY, 0))

	-- Submit button
	local submitButton = Instance.new("TextButton")
	submitButton.Size = sizes.buttonSize
	submitButton.Position = UDim2.new(0.5, 0, 0.92, 0)
	submitButton.AnchorPoint = Vector2.new(0.5, 0)
	submitButton.BackgroundColor3 = Color3.fromRGB(0, 120, 255)
	submitButton.Text = "Submit Report"
	submitButton.TextColor3 = Color3.fromRGB(255, 255, 255)
	submitButton.TextSize = sizes.textSize
	submitButton.Font = Enum.Font.GothamBold
	submitButton.Parent = mainFrame

	local submitCorner = Instance.new("UICorner")
	submitCorner.CornerRadius = UDim.new(0, 8)
	submitCorner.Parent = submitButton

	-- Report button (always visible)
	local reportButton = Instance.new("TextButton")
	reportButton.Size = sizes.reportButtonSize
	reportButton.Position = UDim2.new(0.02, 0, 0.93, 0)
	reportButton.BackgroundColor3 = Color3.fromRGB(0, 120, 255)
	reportButton.Text = "Report Bug"
	reportButton.TextColor3 = Color3.fromRGB(255, 255, 255)
	reportButton.TextSize = sizes.textSize
	reportButton.Font = Enum.Font.GothamBold
	reportButton.Parent = screenGui

	local reportCorner = Instance.new("UICorner")
	reportCorner.CornerRadius = UDim.new(0, 8)
	reportCorner.Parent = reportButton

	-- Functions to handle window visibility with animation
	local function showWindow()
		blur.Enabled = true
		mainFrame.Position = UDim2.new(0.5, 0, 0.45, 0)
		mainFrame.Visible = true

		local goal = {}
		goal.Position = sizes.mainFramePos

		local tween = TweenService:Create(mainFrame, TweenInfo.new(0.3, Enum.EasingStyle.Quad), goal)
		tween:Play()
	end

	local function hideWindow()
		blur.Enabled = false
		local goal = {}
		goal.Position = UDim2.new(0.5, 0, 0.45, 0)

		local tween = TweenService:Create(mainFrame, TweenInfo.new(0.3, Enum.EasingStyle.Quad), goal)
		tween:Play()

		task.wait(0.3)
		mainFrame.Visible = false
	end

	-- Button handlers
	reportButton.MouseButton1Click:Connect(showWindow)
	closeButton.MouseButton1Click:Connect(hideWindow)

	-- Submit handler
	submitButton.MouseButton1Click:Connect(function()
		if whatHappenedBox.Text ~= "" and stepsBox.Text ~= "" and expectedBox.Text ~= "" then
			local report = string.format(
				"?? Bug Report Details:\n\n?? Issue Description:\n%s\n\n?? Steps to Reproduce:\n%s\n\n? Expected Behavior:\n%s",
				whatHappenedBox.Text,
				stepsBox.Text,
				expectedBox.Text
			)

			reportEvent:FireServer(report)

			-- Reset fields
			whatHappenedBox.Text = ""
			stepsBox.Text = ""
			expectedBox.Text = ""

			-- Success notification
			local notification = Instance.new("TextLabel")
			notification.Size = UDim2.new(0.9, 0, 0.06, 0)
			notification.Position = UDim2.new(0.05, 0, 0.85, 0)
			notification.BackgroundColor3 = Color3.fromRGB(40, 180, 40)
			notification.Text = "Thank you for your report!"
			notification.TextColor3 = Color3.fromRGB(255, 255, 255)
			notification.TextSize = sizes.textSize
			notification.Font = Enum.Font.GothamBold
			notification.Parent = mainFrame

			local notifCorner = Instance.new("UICorner")
			notifCorner.CornerRadius = UDim.new(0, 6)
			notifCorner.Parent = notification

			task.wait(2)
			notification:Destroy()
			hideWindow()
		else
			-- Error notification
			local notification = Instance.new("TextLabel")
			notification.Size = UDim2.new(0.9, 0, 0.06, 0)
			notification.Position = UDim2.new(0.05, 0, 0.85, 0)
			notification.BackgroundColor3 = Color3.fromRGB(180, 40, 40)
			notification.Text = "Please fill in all fields"
			notification.TextColor3 = Color3.fromRGB(255, 255, 255)
			notification.TextSize = sizes.textSize
			notification.Font = Enum.Font.GothamBold
			notification.Parent = mainFrame

			local notifCorner = Instance.new("UICorner")
			notifCorner.CornerRadius = UDim.new(0, 6)
			notifCorner.Parent = notification

			task.wait(2)
			notification:Destroy()
		end
	end)

	-- Keyboard shortcut
	UserInputService.InputBegan:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.F8 then
			if mainFrame.Visible then
				hideWindow()
			else
				showWindow()
			end
		end
	end)

	-- Handle window resizing
	UserInputService.WindowFocused:Connect(function()
		if mainFrame.Visible then
			local newSizes = getDeviceSizes()
			mainFrame.Size = newSizes.mainFrameSize
			mainFrame.Position = newSizes.mainFramePos
		end
	end)

	screenGui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
end

createBugReportGui()