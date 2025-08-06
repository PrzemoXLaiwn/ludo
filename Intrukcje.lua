local Players = game:GetService("Players")
local player = Players.LocalPlayer
local UserInputService = game:GetService("UserInputService")
local ViewportSize = workspace.CurrentCamera.ViewportSize

-- Create ScreenGui
local gui = Instance.new("ScreenGui")
gui.Name = "InstructionGui"
gui.ResetOnSpawn = false
gui.DisplayOrder = 10
gui.Parent = player:WaitForChild("PlayerGui")

-- Function to check if device is mobile
local function isMobile()
	return UserInputService.TouchEnabled and not UserInputService.MouseEnabled
end

-- Function to get dynamic scale based on screen size
local function getDynamicScale()
	local viewportSize = workspace.CurrentCamera.ViewportSize
	local baseSize = 1920 -- Base resolution width
	return math.clamp(viewportSize.X / baseSize, 0.5, 1.5)
end

-- Utility function to create responsive button
local function createInstructionButton(parent)
	if parent:FindFirstChild("OpenButton") then
		return parent:FindFirstChild("OpenButton")
	end

	local scale = getDynamicScale()
	local openButton = Instance.new("TextButton")
	openButton.Name = "OpenButton"

	-- Adjust size based on device and screen size
	if isMobile() then
		openButton.Size = UDim2.new(0.12 * scale, 0, 0.08 * scale, 0)
		openButton.Position = UDim2.new(0.98, 0, 0.02, 0)
		openButton.TextSize = math.floor(24 * scale)
	else
		openButton.Size = UDim2.new(0.06 * scale, 0, 0.06 * scale, 0)
		openButton.Position = UDim2.new(0.98, 0, 0.02, 0)
		openButton.TextSize = math.floor(24 * scale)
	end

	openButton.AnchorPoint = Vector2.new(1, 0)
	openButton.BackgroundColor3 = Color3.fromRGB(70, 130, 180)
	openButton.Text = "?"
	openButton.Font = Enum.Font.GothamBold
	openButton.TextColor3 = Color3.new(1, 1, 1)
	openButton.ZIndex = 50
	openButton.Parent = parent

	local openCorner = Instance.new("UICorner")
	openCorner.CornerRadius = UDim.new(0.5, 0)
	openCorner.Parent = openButton

	return openButton
end

-- Create MainFrame with responsive design
local mainFrame = Instance.new("Frame")
mainFrame.Name = "MainFrame"
mainFrame.Position = UDim2.new(0.5, 0, 0.5, 0)
mainFrame.AnchorPoint = Vector2.new(0.5, 0.5)
mainFrame.BackgroundColor3 = Color3.fromRGB(40, 40, 40)
mainFrame.Visible = false
mainFrame.ZIndex = 100
mainFrame.Parent = gui

-- Add background blur effect
local blur = Instance.new("BlurEffect")
blur.Size = 24
blur.Enabled = false
blur.Parent = game:GetService("Lighting")

-- Add rounded corners
local uiCorner = Instance.new("UICorner")
uiCorner.CornerRadius = UDim.new(0.02, 0)
uiCorner.Parent = mainFrame

-- Create TitleBar
local titleBar = Instance.new("Frame")
titleBar.Name = "TitleBar"
titleBar.Size = UDim2.new(1, 0, 0.1, 0)
titleBar.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
titleBar.ZIndex = 101
titleBar.Parent = mainFrame

local titleCorner = Instance.new("UICorner")
titleCorner.CornerRadius = UDim.new(0.02, 0)
titleCorner.Parent = titleBar

-- Create TitleLabel
local titleLabel = Instance.new("TextLabel")
titleLabel.Name = "TitleLabel"
titleLabel.Size = UDim2.new(0.9, 0, 1, 0)
titleLabel.Position = UDim2.new(0.05, 0, 0, 0)
titleLabel.BackgroundTransparency = 1
titleLabel.TextColor3 = Color3.new(1, 1, 1)
titleLabel.Font = Enum.Font.GothamBold
titleLabel.Text = "Instructions"
titleLabel.TextXAlignment = Enum.TextXAlignment.Left
titleLabel.ZIndex = 102
titleLabel.Parent = titleBar

-- Create ScrollingFrame for text
local scrollFrame = Instance.new("ScrollingFrame")
scrollFrame.BackgroundTransparency = 1
scrollFrame.ScrollBarThickness = 4
scrollFrame.ScrollBarImageColor3 = Color3.fromRGB(200, 200, 200)
scrollFrame.ZIndex = 101
scrollFrame.Parent = mainFrame

-- Create InstructionText
local instructionText = Instance.new("TextLabel")
instructionText.Name = "InstructionText"
instructionText.Size = UDim2.new(0.95, 0, 0.95, 0)
instructionText.BackgroundTransparency = 1
instructionText.TextColor3 = Color3.new(1, 1, 1)
instructionText.Font = Enum.Font.Gotham
instructionText.TextWrapped = true
instructionText.TextXAlignment = Enum.TextXAlignment.Left
instructionText.TextYAlignment = Enum.TextYAlignment.Top
instructionText.ZIndex = 101
instructionText.Parent = scrollFrame

-- Create CloseButton
local closeButton = Instance.new("TextButton")
closeButton.Name = "CloseButton"
closeButton.AnchorPoint = Vector2.new(0.5, 0)
closeButton.BackgroundColor3 = Color3.fromRGB(70, 130, 180)
closeButton.Text = "Close"
closeButton.Font = Enum.Font.GothamBold
closeButton.TextColor3 = Color3.new(1, 1, 1)
closeButton.ZIndex = 101
closeButton.Parent = mainFrame

local closeCorner = Instance.new("UICorner")
closeCorner.CornerRadius = UDim.new(0.2, 0)
closeCorner.Parent = closeButton

-- Function to update UI scaling
local function updateUIScale()
	local scale = getDynamicScale()
	local viewportSize = workspace.CurrentCamera.ViewportSize
	local aspectRatio = viewportSize.X / viewportSize.Y

	-- Update MainFrame
	if isMobile() then
		mainFrame.Size = UDim2.new(0.95, 0, aspectRatio < 1 and 0.7 or 0.8, 0)
	else
		mainFrame.Size = UDim2.new(math.min(0.7 * scale, 0.9), 0, math.min(0.8 * scale, 0.9), 0)
	end

	-- Update text sizes
	titleLabel.TextSize = math.floor((isMobile() and 24 or 28) * scale)
	instructionText.TextSize = math.floor((isMobile() and 16 or 20) * scale)
	closeButton.TextSize = math.floor((isMobile() and 16 or 18) * scale)

	-- Update close button
	closeButton.Size = UDim2.new(0.15 * scale, 0, 0.06 * scale, 0)
	closeButton.Position = UDim2.new(0.5, 0, 0.92, 0)

	-- Update ScrollFrame position and size
	scrollFrame.Size = UDim2.new(0.95, 0, 0.75, 0)
	scrollFrame.Position = UDim2.new(0.025, 0, 0.15, 0)

	-- Update instruction text position
	local textPadding = isMobile() and 0.02 or 0.03
	instructionText.Position = UDim2.new(textPadding, 0, textPadding, 0)
end

-- Function to update text
local function updateInstructionText()
	local isHost = player:GetAttribute("PlayerColor") == "Red"
	local textContent = isHost and [[
**Instructions for Hosts:**
1. **Create a Room**:
   - Click "Create Room" on the main menu
   - Choose game mode and room name
   - Wait for players to join

2. **Start the Game**:
   - Once all players are ready, click "Start Game"
   - Ensure all players know the rules

3. **Gameplay**:
   - Follow standard player rules
   - Monitor for fair play
   - Use chat for communication

**Game Rules:**
1. Roll dice on your turn
2. Need **6** to exit base
3. **6** grants extra turn
4. Landing on opponent returns their pawn
5. Get all pawns to home to win
]] or [[
**Instructions for Players:**
1. **Join Game**:
   - Select a room from the list
   - Click "Join Room"
   - Wait for host to start

2. **Gameplay Rules**:
   - Roll dice on your turn
   - Need **6** to exit base
   - **6** grants extra turn
   - Land on opponents to send them back

3. **Win Condition**:
   - Move all pawns to home area
   - Play strategically
   - Watch for opponent moves
]]
	instructionText.Text = textContent

	-- Adjust ScrollingFrame canvas size
	local textHeight = instructionText.TextBounds.Y
	scrollFrame.CanvasSize = UDim2.new(0, 0, 0, textHeight * 1.1)
end

-- Functions to handle visibility
local function openInstructions()
	blur.Enabled = true
	mainFrame.Visible = true
	updateUIScale() -- Update scaling when opening
	updateInstructionText()
end

local function closeInstructions()
	blur.Enabled = false
	mainFrame.Visible = false
end

-- Add button to the main screen
local screenButton = createInstructionButton(gui)
screenButton.MouseButton1Click:Connect(openInstructions)
closeButton.MouseButton1Click:Connect(closeInstructions)

-- Handle window resizing
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
	if mainFrame.Visible then
		updateUIScale()
	end
end)

-- Handle orientation changes for mobile
UserInputService.WindowFocused:Connect(function()
	if mainFrame.Visible then
		updateUIScale()
	end
end)

-- Update when PlayerColor attribute changes
player:GetAttributeChangedSignal("PlayerColor"):Connect(function()
	if mainFrame.Visible then
		updateInstructionText()
		updateUIScale()
	end
end)

-- Initial setup
updateUIScale()