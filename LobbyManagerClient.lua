local LobbyManagerClient = {}
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local player = Players.LocalPlayer

local GUI_CONFIG = {
	COLORS = {
		BACKGROUND = Color3.fromRGB(45, 45, 45),
		BUTTON = Color3.fromRGB(65, 65, 65),
		BUTTON_HOVER = Color3.fromRGB(85, 85, 85),
		TEXT = Color3.fromRGB(255, 255, 255),
		ACCENT = Color3.fromRGB(0, 120, 255),
		SUCCESS = Color3.fromRGB(39, 174, 96),
		ERROR = Color3.fromRGB(231, 76, 60)
	},
	FONTS = {
		TITLE = Enum.Font.GothamBold,
		BUTTON = Enum.Font.Gotham,
		TEXT = Enum.Font.GothamMedium
	}
}

-- Add debounce for join button
local joinDebounce = false



local function getBoardPosition()
	print("[LobbyClient] Using default board position")
	return Vector3.new(14.095, 8, -10.656)
end




function LobbyManagerClient:EnsureBoard()
	-- Wait for LobbyGry with timeout and better debug info
	local startTime = tick()
	local timeout = 5 -- seconds
	local lobbyGry
	local attempts = 0

	repeat
		attempts += 1
		lobbyGry = workspace:FindFirstChild("LobbyGry")
		if not lobbyGry then
			print(string.format("[LobbyClient] Looking for LobbyGry (Attempt %d)", attempts))
			task.wait(0.1)
		end
	until lobbyGry or (tick() - startTime) >= timeout

	if not lobbyGry then
		warn("[LobbyClient] Failed to find LobbyGry after", timeout, "seconds")
		return false
	end

	print("[LobbyClient] Found LobbyGry")

	-- Find or create GameBoard
	local board = lobbyGry:FindFirstChild("GameBoard")
	if not board then
		print("[LobbyClient] GameBoard not found, attempting to find or recreate...")

		-- Try to find existing board in workspace with better search
		for _, obj in ipairs(workspace:GetDescendants()) do
			if obj.Name == "GameBoard" and obj:IsA("BasePart") then
				board = obj
				board.Parent = lobbyGry
				print("[LobbyClient] Found and reparented existing GameBoard from:", obj:GetFullName())
				break
			end
		end

		-- If still no board, wait shortly or create new one
		if not board then
			print("[LobbyClient] Waiting for server to create GameBoard...")
			board = lobbyGry:WaitForChild("GameBoard", 2)

			if not board then
				print("[LobbyClient] Creating new GameBoard...")
				board = Instance.new("Part")
				board.Name = "GameBoard"
				board.Size = Vector3.new(20, 15, 1)
				board.Anchored = true
				board.BrickColor = BrickColor.new("Dark gray")
				board.Material = Enum.Material.SmoothPlastic
			end
		end
	end

	-- Better SpawnPoint handling
	local spawnPoint
	if lobbyGry then
		spawnPoint = lobbyGry:FindFirstChild("SpawnPoint")
		if not spawnPoint then
			print("[LobbyClient] SpawnPoint not found in LobbyGry, waiting...")
			spawnPoint = lobbyGry:WaitForChild("SpawnPoint", 2)
			if spawnPoint then
				print("[LobbyClient] SpawnPoint found after waiting")
			else
				print("[LobbyClient] SpawnPoint not found after waiting, searching workspace...")
				-- Szukaj w calym workspace
				spawnPoint = workspace:FindFirstChild("SpawnPoint", true)
				if spawnPoint then
					print("[LobbyClient] Found SpawnPoint in workspace at:", spawnPoint:GetFullName())
				else
					print("[LobbyClient] No SpawnPoint found anywhere")
				end
			end
		else
			print("[LobbyClient] SpawnPoint found in LobbyGry")
		end
	end

	-- Position board with better fallback
	board.Position = getBoardPosition(spawnPoint)

	-- Store position for recovery
	self.lastKnownBoardPosition = board.Position

	-- Ensure board is properly parented
	if board.Parent ~= lobbyGry then
		board.Parent = lobbyGry
	end

	-- Ensure GUI exists and is properly connected
	local existingGui = board:FindFirstChild("BoardGui")
	if existingGui then
		-- Check if GUI is still functional
		local container = existingGui:FindFirstChild("Background")
		if not container or not container:FindFirstChild("RoomList") then
			print("[LobbyClient] Recreating BoardGui - container or RoomList missing")
			existingGui:Destroy()
			self:CreateInterface(board)
		else
			print("[LobbyClient] Existing BoardGui is valid")
		end
	else
		print("[LobbyClient] Creating new BoardGui")
		self:CreateInterface(board)
	end

	-- Store reference for recovery
	self.lastKnownBoard = board
	print("[LobbyClient] Board setup complete at position:", board.Position)

	return board
end


function LobbyManagerClient:RecoverBoard()
	if self.lastKnownBoard and self.lastKnownBoard.Parent then
		print("[LobbyClient] Using existing board reference")
		return self.lastKnownBoard
	end

	-- Try to find board in workspace
	local board = workspace:FindFirstChild("GameBoard", true)
	if board then
		print("[LobbyClient] Found board in workspace:", board:GetFullName())
		if self.lastKnownBoardPosition then
			board.Position = self.lastKnownBoardPosition
			print("[LobbyClient] Restored board position:", self.lastKnownBoardPosition)
		end
		self.lastKnownBoard = board
		return board
	end

	print("[LobbyClient] No existing board found, creating new one")
	return self:EnsureBoard()
end


function LobbyManagerClient:Initialize()
	print("[LobbyClient] Starting initialization...")

	self.joiningRoom = false
	local success, result = pcall(function()
		-- Upewnij sie, ze mamy wszystko, czego potrzebujemy
		if not self:EnsureBoard() then
			error("Failed to ensure GameBoard availability")
		end
		self:ConnectEvents()
	end)

	if not success then
		warn("[LobbyClient] Initialization failed:", result)
		return false
	end

	print("[LobbyClient] Initialization completed successfully")
	return true
end

function LobbyManagerClient:WaitForBoard()
	local board = workspace:WaitForChild("LobbyGry"):WaitForChild("GameBoard", 10)
	if not board then
		warn("[LobbyClient] GameBoard not found!")
		return
	end
	self:CreateInterface(board)
end

function LobbyManagerClient:CreateInterface(board)
	local existingGui = board:FindFirstChild("BoardGui")
	if existingGui then
		existingGui:Destroy()
	end

	local surfaceGui = Instance.new("SurfaceGui")
	surfaceGui.Name = "BoardGui"
	surfaceGui.Face = Enum.NormalId.Front
	surfaceGui.LightInfluence = 0
	surfaceGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	surfaceGui.PixelsPerStud = 50
	surfaceGui.AlwaysOnTop = false
	surfaceGui.Adornee = board
	surfaceGui.Parent = board

	local background = Instance.new("Frame")
	background.Name = "Background"
	background.Size = UDim2.new(1, 0, 1, 0)
	background.BackgroundColor3 = GUI_CONFIG.COLORS.BACKGROUND
	background.BackgroundTransparency = 0.1
	background.BorderSizePixel = 0
	background.Parent = surfaceGui

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.Size = UDim2.new(1, 0, 0.1, 0)
	title.BackgroundColor3 = GUI_CONFIG.COLORS.ACCENT
	title.BackgroundTransparency = 0
	title.TextColor3 = GUI_CONFIG.COLORS.TEXT
	title.Font = GUI_CONFIG.FONTS.TITLE
	title.Text = "DOSTEPNE POKOJE"
	title.TextSize = 40
	title.TextWrapped = true
	title.Parent = background

	local container = Instance.new("ScrollingFrame")
	container.Name = "RoomList"
	container.Size = UDim2.new(1, -20, 0.9, -10)
	container.Position = UDim2.new(0, 10, 0.1, 5)
	container.BackgroundTransparency = 0.2
	container.BackgroundColor3 = GUI_CONFIG.COLORS.BACKGROUND
	container.BorderSizePixel = 0
	container.ScrollBarThickness = 6
	container.ScrollBarImageColor3 = GUI_CONFIG.COLORS.ACCENT
	container.Parent = background

	local listLayout = Instance.new("UIListLayout")
	listLayout.Padding = UDim.new(0, 10)
	listLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	listLayout.Parent = container

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 5)
	padding.PaddingBottom = UDim.new(0, 5)
	padding.PaddingLeft = UDim.new(0, 5)
	padding.PaddingRight = UDim.new(0, 5)
	padding.Parent = container

	self.roomContainer = container
	print("[LobbyClient] Interface created successfully")
end

function LobbyManagerClient:AddRoomEntry(room)
	-- Upewnij sie, ze mamy GameBoard przed dodaniem wpisu
	local board = self:EnsureBoard()
	if not board then
		warn("[LobbyClient] Cannot add room entry - GameBoard not available")
		return
	end

	local entry = Instance.new("Frame")
	entry.Size = UDim2.new(1, -10, 0, 80)
	entry.BackgroundColor3 = GUI_CONFIG.COLORS.BUTTON
	entry.BackgroundTransparency = 0.1
	entry.BorderSizePixel = 0

	local name = Instance.new("TextLabel")
	name.Size = UDim2.new(0.6, -10, 0.5, 0)
	name.Position = UDim2.new(0, 10, 0, 5)
	name.BackgroundTransparency = 1
	name.Font = GUI_CONFIG.FONTS.TEXT
	name.TextColor3 = GUI_CONFIG.COLORS.TEXT
	name.TextSize = 24
	name.Text = (room.hasPassword and "?? " or "") .. (room.name or "Unnamed Room")
	name.Parent = entry

	local playerInfo = Instance.new("TextLabel")
	playerInfo.Size = UDim2.new(0.6, -10, 0.4, 0)
	playerInfo.Position = UDim2.new(0, 10, 0.5, 5)
	playerInfo.BackgroundTransparency = 1
	playerInfo.Font = GUI_CONFIG.FONTS.TEXT
	playerInfo.TextColor3 = GUI_CONFIG.COLORS.TEXT
	playerInfo.TextSize = 20
	playerInfo.Text = string.format("Gracze: %d/%d", room.playerCount or 0, room.maxPlayers or 4)
	playerInfo.Parent = entry

	if not room.inProgress and (room.playerCount or 0) < (room.maxPlayers or 4) then
		print("[DEBUG] Room available for joining:", room.id)

		-- Create visual button
		local visualButton = Instance.new("TextButton")
		visualButton.Name = "JoinButton"
		visualButton.Size = UDim2.new(0.3, -20, 0.7, 0)
		visualButton.Position = UDim2.new(0.7, 10, 0.15, 0)
		visualButton.BackgroundColor3 = GUI_CONFIG.COLORS.SUCCESS
		visualButton.Font = GUI_CONFIG.FONTS.BUTTON
		visualButton.TextColor3 = GUI_CONFIG.COLORS.TEXT
		visualButton.TextSize = 22
		visualButton.Text = "DOLACZ"
		visualButton.ZIndex = 100
		visualButton.AutoButtonColor = true

		local buttonCorner = Instance.new("UICorner")
		buttonCorner.CornerRadius = UDim.new(0.2, 0)
		buttonCorner.Parent = visualButton

		-- Wspólna funkcja dla obslugi dolaczania do pokoju
		local function handleJoinClick()
			if self.joiningRoom or joinDebounce then
				print("[DEBUG] Join button blocked - already processing or debounced")
				return
			end

			self.joiningRoom = true
			joinDebounce = true
			print("[DEBUG] Join button clicked for room:", room.id)

			visualButton.BackgroundColor3 = GUI_CONFIG.COLORS.BUTTON_HOVER
			visualButton.Text = "..."

			if room.hasPassword then
				self:ShowPasswordPrompt(room.id, visualButton)
				return
			end

			local roomData = {
				roomId = room.id
			}

			print("[DEBUG] Sending join request with data:", game:GetService("HttpService"):JSONEncode(roomData))
			ReplicatedStorage.JoinRoom:FireServer(roomData)

			-- Reset button state after timeout
			task.spawn(function()
				task.wait(5)
				if self.joiningRoom then
					self.joiningRoom = false
					joinDebounce = false
					visualButton.BackgroundColor3 = GUI_CONFIG.COLORS.SUCCESS
					visualButton.Text = "DOLACZ"
					print("[DEBUG] Join request timed out")
				end
			end)
		end

		-- Button hover effects
		visualButton.MouseEnter:Connect(function()
			if not self.joiningRoom then
				visualButton.BackgroundColor3 = GUI_CONFIG.COLORS.BUTTON_HOVER
			end
		end)

		visualButton.MouseLeave:Connect(function()
			if not self.joiningRoom then
				visualButton.BackgroundColor3 = GUI_CONFIG.COLORS.SUCCESS
			end
		end)

		-- Connect visual button click
		visualButton.MouseButton1Click:Connect(handleJoinClick)
		visualButton.Parent = entry

		-- Create physical button
		local physicalButton = Instance.new("Part")
		physicalButton.Name = "JoinButtonPart_" .. (room.id or "unknown")
		physicalButton.Size = Vector3.new(5.5, 1.1, 0.5)
		physicalButton.Transparency = 1
		physicalButton.CanCollide = false
		physicalButton.Anchored = true

		-- Calculate button position
		local board = workspace.LobbyGry.GameBoard
		local roomIndex = 0
		for _, child in ipairs(self.roomContainer:GetChildren()) do
			if child:IsA("Frame") then
				roomIndex = roomIndex + 1
			end
		end

		local titleHeight = 40
		local titleSpacing = 50
		local entryHeight = 80
		local padding = 10
		local additionalOffset = 30

		local totalPixelOffset = titleHeight + titleSpacing + additionalOffset + (entryHeight + padding) * roomIndex
		local surfaceGui = board:FindFirstChild("BoardGui")
		local pixelsPerStud = surfaceGui.PixelsPerStud
		local studOffset = totalPixelOffset / pixelsPerStud
		local boardHeight = board.Size.Y
		local yPosition = (boardHeight / 2) - studOffset + -0.1

		physicalButton.CFrame = board.CFrame * CFrame.new(-6.7, yPosition, -0.1) * CFrame.Angles(0, math.rad(180), 0)

		-- Add click detector
		local clickDetector = Instance.new("ClickDetector")
		clickDetector.MaxActivationDistance = 32
		clickDetector.Parent = physicalButton

		-- Connect physical button click
		clickDetector.MouseClick:Connect(handleJoinClick)

		-- Add debug visualization
		local selectionBox = Instance.new("SelectionBox")
		selectionBox.Parent = physicalButton
		selectionBox.Adornee = physicalButton
		selectionBox.LineThickness = 0.05
		selectionBox.Color3 = Color3.new(0, 1, 0)

		physicalButton.Parent = workspace.LobbyGry

		-- Store button reference
		if not self.physicalButtons then
			self.physicalButtons = {}
		end
		table.insert(self.physicalButtons, physicalButton)

		-- Handle join responses
		ReplicatedStorage.JoinRoom.OnClientEvent:Connect(function(response)
			print("[DEBUG] Received join response:", game:GetService("HttpService"):JSONEncode(response))
			if response.success then
				print("[DEBUG] Successfully joined room:", response.roomId)
			else
				self.joiningRoom = false
				joinDebounce = false
				visualButton.BackgroundColor3 = GUI_CONFIG.COLORS.SUCCESS
				visualButton.Text = "DOLACZ"
			end
		end)

	else
		print("[DEBUG] Room not available for joining. Status:", room.inProgress and "In Progress" or "Full")

		local status = Instance.new("TextLabel")
		status.Size = UDim2.new(0.3, -20, 0.7, 0)
		status.Position = UDim2.new(0.7, 10, 0.15, 0)
		status.BackgroundColor3 = GUI_CONFIG.COLORS.ERROR
		status.Font = GUI_CONFIG.FONTS.BUTTON
		status.TextColor3 = GUI_CONFIG.COLORS.TEXT
		status.TextSize = 22
		status.Text = room.inProgress and "W GRZE" or "PELNY"
		status.ZIndex = 2

		local statusCorner = Instance.new("UICorner")
		statusCorner.CornerRadius = UDim.new(0.2, 0)
		statusCorner.Parent = status
		status.Parent = entry
	end

	entry.Parent = self.roomContainer
	print("[DEBUG] Room entry added successfully")
end


function LobbyManagerClient:ShowPasswordPrompt(roomId, visualButton)
	local gui = Instance.new("ScreenGui")
	gui.Name = "PasswordPrompt"
	gui.ResetOnSpawn = false

	local background = Instance.new("Frame")
	background.Size = UDim2.fromScale(1, 1)
	background.BackgroundColor3 = Color3.new(0, 0, 0)
	background.BackgroundTransparency = 0.5
	background.BorderSizePixel = 0
	background.Parent = gui

	local panel = Instance.new("Frame")
	panel.Size = UDim2.fromScale(0.3, 0.25)
	panel.Position = UDim2.fromScale(0.35, 0.375)
	panel.BackgroundColor3 = GUI_CONFIG.COLORS.BACKGROUND
	panel.BorderSizePixel = 0
	panel.Parent = gui

	-- Add gradient effect
	local uiGradient = Instance.new("UIGradient")
	uiGradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(40, 40, 45)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(25, 25, 30))
	})
	uiGradient.Rotation = 45
	uiGradient.Parent = panel

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.02, 0)
	corner.Parent = panel

	local title = Instance.new("TextLabel")
	title.Size = UDim2.fromScale(0.8, 0.2)
	title.Position = UDim2.fromScale(0.1, 0.1)
	title.BackgroundTransparency = 1
	title.Font = GUI_CONFIG.FONTS.TITLE
	title.TextColor3 = GUI_CONFIG.COLORS.TEXT
	title.TextSize = 24
	title.Text = "ENTER ROOM PASSWORD"
	title.Parent = panel

	local passwordInput = Instance.new("TextBox")
	passwordInput.Size = UDim2.fromScale(0.8, 0.25)
	passwordInput.Position = UDim2.fromScale(0.1, 0.35)
	passwordInput.BackgroundColor3 = Color3.fromRGB(30, 30, 35)
	passwordInput.BorderSizePixel = 0
	passwordInput.Font = GUI_CONFIG.FONTS.TEXT
	passwordInput.TextColor3 = GUI_CONFIG.COLORS.TEXT
	passwordInput.TextSize = 20
	passwordInput.PlaceholderText = "PASSWORD"
	passwordInput.Text = ""
	passwordInput.Parent = panel

	local joinButton = Instance.new("TextButton")
	joinButton.Size = UDim2.fromScale(0.35, 0.2)
	joinButton.Position = UDim2.fromScale(0.1, 0.7)
	joinButton.BackgroundColor3 = GUI_CONFIG.COLORS.SUCCESS
	joinButton.Text = "JOIN"
	joinButton.TextColor3 = GUI_CONFIG.COLORS.TEXT
	joinButton.Font = GUI_CONFIG.FONTS.BUTTON
	joinButton.TextSize = 20
	joinButton.Parent = panel

	local cancelButton = Instance.new("TextButton")
	cancelButton.Size = UDim2.fromScale(0.35, 0.2)
	cancelButton.Position = UDim2.fromScale(0.55, 0.7)
	cancelButton.BackgroundColor3 = GUI_CONFIG.COLORS.ERROR
	cancelButton.Text = "CANCEL"
	cancelButton.TextColor3 = GUI_CONFIG.COLORS.TEXT
	cancelButton.Font = GUI_CONFIG.FONTS.BUTTON
	cancelButton.TextSize = 20
	cancelButton.Parent = panel

	joinButton.MouseButton1Click:Connect(function()
		print("[DEBUG] Join button clicked for room:", roomId)
		local roomData = {
			roomId = roomId,
			password = passwordInput.Text
		}

		visualButton.BackgroundColor3 = GUI_CONFIG.COLORS.BUTTON_HOVER
		visualButton.Text = "..."

		print("[DEBUG] Sending join request with data:", game:GetService("HttpService"):JSONEncode(roomData))
		ReplicatedStorage.JoinRoom:FireServer(roomData)

		gui:Destroy()

		task.delay(2, function()
			visualButton.BackgroundColor3 = GUI_CONFIG.COLORS.SUCCESS
			visualButton.Text = "JOIN"
			self.joiningRoom = false
			joinDebounce = false
		end)
	end)


	cancelButton.MouseButton1Click:Connect(function()
		gui:Destroy()
		self.joiningRoom = false
		joinDebounce = false
		visualButton.BackgroundColor3 = GUI_CONFIG.COLORS.SUCCESS
		visualButton.Text = "JOIN"
	end)

	gui.Parent = player.PlayerGui
end

function LobbyManagerClient:ShowCreateRoomWindow()
	if self.isProcessingAction then return end
	self.isProcessingAction = true

	local existingGui = player.PlayerGui:FindFirstChild("CreateRoomGui")
	if existingGui then
		existingGui:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "CreateRoomGui"
	gui.DisplayOrder = 10
	gui.ResetOnSpawn = false

	local background = Instance.new("Frame")
	background.Size = UDim2.fromScale(1, 1)
	background.BackgroundColor3 = Color3.new(0, 0, 0)
	background.BackgroundTransparency = 1
	background.BorderSizePixel = 0
	background.Parent = gui

	local panel = Instance.new("Frame")
	panel.Size = UDim2.fromScale(0, 0.6)  -- Start size for animation
	panel.Position = UDim2.fromScale(0.5, 0.2)  -- Start position for animation
	panel.BackgroundColor3 = GUI_CONFIG.COLORS.BACKGROUND
	panel.BorderSizePixel = 0
	panel.Parent = gui

	local uiGradient = Instance.new("UIGradient")
	uiGradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(40, 40, 45)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(25, 25, 30))
	})
	uiGradient.Rotation = 45
	uiGradient.Parent = panel

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.02, 0)
	corner.Parent = panel

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(80, 80, 85)
	stroke.Thickness = 2
	stroke.Parent = panel

	local titleContainer = Instance.new("Frame")
	titleContainer.Size = UDim2.fromScale(0.8, 0.15)
	titleContainer.Position = UDim2.fromScale(0.1, 0.05)
	titleContainer.BackgroundTransparency = 1
	titleContainer.Parent = panel

	local title = Instance.new("TextLabel")
	title.Size = UDim2.fromScale(1, 1)
	title.BackgroundTransparency = 1
	title.Font = GUI_CONFIG.FONTS.TITLE
	title.TextColor3 = GUI_CONFIG.COLORS.TEXT
	title.TextSize = 36
	title.Text = "CREATE NEW ROOM"
	title.Parent = titleContainer

	local inputContainer = Instance.new("Frame")
	inputContainer.Size = UDim2.fromScale(0.8, 0.15)
	inputContainer.Position = UDim2.fromScale(0.1, 0.25)
	inputContainer.BackgroundColor3 = Color3.fromRGB(30, 30, 35)
	inputContainer.BorderSizePixel = 0
	inputContainer.Parent = panel

	local inputCorner = Instance.new("UICorner")
	inputCorner.CornerRadius = UDim.new(0.2, 0)
	inputCorner.Parent = inputContainer

	local inputStroke = Instance.new("UIStroke")
	inputStroke.Color = Color3.fromRGB(60, 60, 65)
	inputStroke.Thickness = 2
	inputStroke.Parent = inputContainer

	local input = Instance.new("TextBox")
	input.Size = UDim2.fromScale(0.9, 0.9)
	input.Position = UDim2.fromScale(0.05, 0.05)
	input.BackgroundTransparency = 1
	input.Font = GUI_CONFIG.FONTS.TEXT
	input.TextColor3 = GUI_CONFIG.COLORS.TEXT
	input.TextSize = 28
	input.Text = ""
	input.PlaceholderText = "YOUR ROOM NAME"
	input.PlaceholderColor3 = Color3.fromRGB(120, 120, 125)
	input.ClearTextOnFocus = false
	input.Parent = inputContainer

	local passwordCheckbox = Instance.new("TextButton")
	passwordCheckbox.Size = UDim2.fromScale(0.8, 0.1)
	passwordCheckbox.Position = UDim2.fromScale(0.1, 0.45)
	passwordCheckbox.BackgroundColor3 = Color3.fromRGB(30, 30, 35)
	passwordCheckbox.Text = "?? ADD PASSWORD"
	passwordCheckbox.Font = GUI_CONFIG.FONTS.BUTTON
	passwordCheckbox.TextColor3 = GUI_CONFIG.COLORS.TEXT
	passwordCheckbox.TextSize = 24
	passwordCheckbox.AutoButtonColor = false
	passwordCheckbox.Parent = panel

	local passwordContainer = Instance.new("Frame")
	passwordContainer.Size = UDim2.fromScale(0.8, 0.15)
	passwordContainer.Position = UDim2.fromScale(0.1, 0.6)
	passwordContainer.BackgroundColor3 = Color3.fromRGB(30, 30, 35)
	passwordContainer.BorderSizePixel = 0
	passwordContainer.Visible = false
	passwordContainer.Parent = panel

	local passwordCorner = Instance.new("UICorner")
	passwordCorner.CornerRadius = UDim.new(0.2, 0)
	passwordCorner.Parent = passwordContainer

	local passwordInput = Instance.new("TextBox")
	passwordInput.Size = UDim2.fromScale(0.9, 0.9)
	passwordInput.Position = UDim2.fromScale(0.05, 0.05)
	passwordInput.BackgroundTransparency = 1
	passwordInput.Font = GUI_CONFIG.FONTS.TEXT
	passwordInput.TextColor3 = GUI_CONFIG.COLORS.TEXT
	passwordInput.TextSize = 28
	passwordInput.Text = ""
	passwordInput.PlaceholderText = "ROOM PASSWORD"
	passwordInput.PlaceholderColor3 = Color3.fromRGB(120, 120, 125)
	passwordInput.Parent = passwordContainer

	local createButton = Instance.new("TextButton")
	createButton.Size = UDim2.fromScale(0.35, 0.12)
	createButton.Position = UDim2.fromScale(0.1, 0.8)
	createButton.BackgroundColor3 = GUI_CONFIG.COLORS.ACCENT
	createButton.Font = GUI_CONFIG.FONTS.BUTTON
	createButton.TextColor3 = GUI_CONFIG.COLORS.TEXT
	createButton.TextSize = 24
	createButton.Text = "CREATE"
	createButton.BorderSizePixel = 0
	createButton.AutoButtonColor = false
	createButton.Parent = panel

	local cancelButton = Instance.new("TextButton")
	cancelButton.Size = UDim2.fromScale(0.35, 0.12)
	cancelButton.Position = UDim2.fromScale(0.55, 0.8)
	cancelButton.BackgroundColor3 = GUI_CONFIG.COLORS.ERROR
	cancelButton.Font = GUI_CONFIG.FONTS.BUTTON
	cancelButton.TextColor3 = GUI_CONFIG.COLORS.TEXT
	cancelButton.TextSize = 24
	cancelButton.Text = "CANCEL"
	cancelButton.BorderSizePixel = 0
	cancelButton.AutoButtonColor = false
	cancelButton.Parent = panel

	local isPasswordEnabled = false

	local function addButtonCorner(button)
		local btnCorner = Instance.new("UICorner")
		btnCorner.CornerRadius = UDim.new(0.2, 0)
		btnCorner.Parent = button
	end

	addButtonCorner(createButton)
	addButtonCorner(cancelButton)
	addButtonCorner(passwordCheckbox)

	local function addButtonHoverEffect(button, baseColor)
		local buttonStroke = Instance.new("UIStroke")
		buttonStroke.Color = Color3.fromRGB(255, 255, 255)
		buttonStroke.Transparency = 1
		buttonStroke.Thickness = 2
		buttonStroke.Parent = button

		button.MouseEnter:Connect(function()
			game:GetService("TweenService"):Create(button, 
				TweenInfo.new(0.2), 
				{BackgroundColor3 = baseColor:Lerp(Color3.new(1, 1, 1), 0.2)}
			):Play()
			game:GetService("TweenService"):Create(buttonStroke, 
				TweenInfo.new(0.2), 
				{Transparency = 0.7}
			):Play()
		end)

		button.MouseLeave:Connect(function()
			game:GetService("TweenService"):Create(button, 
				TweenInfo.new(0.2), 
				{BackgroundColor3 = baseColor}
			):Play()
			game:GetService("TweenService"):Create(buttonStroke, 
				TweenInfo.new(0.2), 
				{Transparency = 1}
			):Play()
		end)
	end

	addButtonHoverEffect(createButton, GUI_CONFIG.COLORS.ACCENT)
	addButtonHoverEffect(cancelButton, GUI_CONFIG.COLORS.ERROR)
	addButtonHoverEffect(passwordCheckbox, Color3.fromRGB(30, 30, 35))

	passwordCheckbox.MouseButton1Click:Connect(function()
		isPasswordEnabled = not isPasswordEnabled
		passwordContainer.Visible = isPasswordEnabled
		if isPasswordEnabled then
			passwordCheckbox.Text = "?? REMOVE PASSWORD"
		else
			passwordCheckbox.Text = "?? ADD PASSWORD"
			passwordInput.Text = ""
		end
	end)

	-- Initial animation
	game:GetService("TweenService"):Create(background, 
		TweenInfo.new(0.3), 
		{BackgroundTransparency = 0.5}
	):Play()

	game:GetService("TweenService"):Create(panel, 
		TweenInfo.new(0.3, Enum.EasingStyle.Back), 
		{Size = UDim2.fromScale(0.5, 0.6), Position = UDim2.fromScale(0.25, 0.2)}
	):Play()

	createButton.MouseButton1Click:Connect(function()
		if input.Text ~= "" and input.Text:match("%S") then
			local roomData = {
				name = input.Text,
				password = isPasswordEnabled and passwordInput.Text or nil
			}

			if isPasswordEnabled and (not passwordInput.Text or passwordInput.Text == "") then
				passwordInput.PlaceholderColor3 = GUI_CONFIG.COLORS.ERROR
				passwordInput.PlaceholderText = "PASSWORD REQUIRED!"
				local shake = game:GetService("TweenService"):Create(passwordInput, 
					TweenInfo.new(0.1, Enum.EasingStyle.Bounce, Enum.EasingDirection.Out, 2, true), 
					{Position = passwordInput.Position + UDim2.fromScale(0.01, 0)}
				)
				shake:Play()
				return
			end

			createButton.Text = "CREATING..."
			game:GetService("TweenService"):Create(createButton, 
				TweenInfo.new(0.2), 
				{BackgroundColor3 = GUI_CONFIG.COLORS.BUTTON_HOVER}
			):Play()

			ReplicatedStorage.CreateRoom:FireServer(roomData)


			-- Close animation
			game:GetService("TweenService"):Create(background, 
				TweenInfo.new(0.2), 
				{BackgroundTransparency = 1}
			):Play()

			game:GetService("TweenService"):Create(panel, 
				TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.In), 
				{Size = UDim2.fromScale(0, 0.6), Position = UDim2.fromScale(0.5, 0.2)}
			):Play()

			task.delay(0.3, function()
				gui:Destroy()
				self.isProcessingAction = false
			end)
		else
			local shake = game:GetService("TweenService"):Create(input, 
				TweenInfo.new(0.1, Enum.EasingStyle.Bounce, Enum.EasingDirection.Out, 2, true), 
				{Position = input.Position + UDim2.fromScale(0.01, 0)}
			)
			shake:Play()

			input.PlaceholderColor3 = GUI_CONFIG.COLORS.ERROR
			input.PlaceholderText = "PLEASE ENTER A VALID NAME!"
			input.Text = ""

			task.delay(2, function()
				input.PlaceholderColor3 = Color3.fromRGB(120, 120, 125)
				input.PlaceholderText = "YOUR ROOM NAME"
			end)
		end
	end)

	cancelButton.MouseButton1Click:Connect(function()
		game:GetService("TweenService"):Create(background, 
			TweenInfo.new(0.2), 
			{BackgroundTransparency = 1}
		):Play()

		game:GetService("TweenService"):Create(panel, 
			TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.In), 
			{Size = UDim2.fromScale(0, 0.6), Position = UDim2.fromScale(0.5, 0.2)}
		):Play()

		task.delay(0.3, function()
			gui:Destroy()
			self.isProcessingAction = false
		end)
	end)

	gui.Parent = player.PlayerGui
end

function LobbyManagerClient:UpdateRoomsList(rooms)
	if not self.roomContainer then 
		-- Try to recover board and GUI first
		local board = self:RecoverBoard()
		if not board then
			warn("[LobbyClient] Cannot update rooms list - Unable to recover GameBoard")
			return
		end
	end

	-- Usun stare fizyczne przyciski
	if self.physicalButtons then
		for _, button in ipairs(self.physicalButtons) do
			button:Destroy()
		end
		self.physicalButtons = {}
	end

	-- Usun stare wpisy z tablicy
	for _, entry in ipairs(self.roomContainer:GetChildren()) do
		if entry:IsA("Frame") then
			entry:Destroy()
		end
	end

	-- Dodaj nowe pokoje
	if type(rooms) == "table" then
		for _, room in ipairs(rooms) do
			self:AddRoomEntry(room)
		end
	end

	-- Aktualizuj rozmiar kontenera
	local listLayout = self.roomContainer:FindFirstChild("UIListLayout")
	if listLayout then
		self.roomContainer.CanvasSize = UDim2.new(0, 0, 0, listLayout.AbsoluteContentSize.Y + 20)
	end
end

function LobbyManagerClient:ConnectEvents()
	local success, result = pcall(function()
		-- Room updates
		ReplicatedStorage.UpdateRooms.OnClientEvent:Connect(function(rooms)
			print("[DEBUG] Room update received")
			self:UpdateRoomsList(rooms)
		end)

		-- Start game event
		ReplicatedStorage.StartGameEvent.OnClientEvent:Connect(function(success, message)
			if not success then
				if message then
					ReplicatedStorage.SystemNotification:FireClient(
						Players.LocalPlayer,
						"Cannot Start Game",
						message,
						"error"
					)
				end
			end
		end)

		-- Join room response
		ReplicatedStorage.JoinRoom.OnClientEvent:Connect(function(response)
			if response and response.success then
				print("[DEBUG] Successfully joined room:", response.roomId)
			else
				print("[DEBUG] Failed to join room:", response.message)
			end
			self.joiningRoom = false
			joinDebounce = false
		end)

		-- Create room button
		local maxAttempts = 10
		local attempts = 0
		local createButton

		-- Wait for CreateGameButton with timeout
		while attempts < maxAttempts do
			createButton = workspace.LobbyGry and workspace.LobbyGry:FindFirstChild("CreateGameButton")
			if createButton and createButton:FindFirstChild("ClickDetector") then
				break
			end
			attempts += 1
			task.wait(0.5)
		end

		if createButton and createButton:FindFirstChild("ClickDetector") then
			createButton.ClickDetector.MouseClick:Connect(function()
				if not self.isProcessingAction then
					self:ShowCreateRoomWindow()
				end
			end)
			print("[DEBUG] Create button connected successfully")
		else
			warn("[DEBUG] Failed to find CreateGameButton after", attempts, "attempts")
		end

		print("[DEBUG] Events connected successfully")
		return true
	end)

	if not success then
		warn("[DEBUG] Failed to connect events:", result)
		return false
	end

	return true
end


function LobbyManagerClient:HandleJoinButton(button, roomId)
	if not self.joiningRoom and roomId then
		print("[DEBUG] Processing join request for room:", roomId)
		self.joiningRoom = true

		local originalColor = button.BackgroundColor3
		local originalText = button.Text
		button.BackgroundColor3 = GUI_CONFIG.COLORS.BUTTON_HOVER
		button.Text = "..."

		-- Changed from LobbyJoinRoom to JoinRoom
		ReplicatedStorage.JoinRoom:FireServer({roomId = roomId})

		task.delay(2, function()
			if button and button.Parent then
				self.joiningRoom = false
				button.BackgroundColor3 = originalColor
				button.Text = originalText
			end
		end)
	else
		print("[DEBUG] Join button blocked - already processing or invalid roomId")
	end
end


function LobbyManagerClient:JoinRoom(roomData)
	if not roomData or not roomData.roomId then return end
	print("[DEBUG] Attempting to join room:", roomData.roomId)
	-- Changed from LobbyJoinRoom to JoinRoom
	ReplicatedStorage.JoinRoom:FireServer(roomData)
end

return LobbyManagerClient