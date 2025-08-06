local NotificationService = {}

local TweenService = game:GetService("TweenService")
local Players = game:GetService("Players")

local NOTIFICATION_CONFIG = {
	COLORS = {
		SUCCESS = Color3.fromRGB(39, 174, 96),
		ERROR = Color3.fromRGB(231, 76, 60),
		INFO = Color3.fromRGB(52, 152, 219),
		WARNING = Color3.fromRGB(241, 196, 15)
	},
	DURATION = 3
}

function NotificationService.new()
	local service = {}
	local notifications = {}

	-- Create container
	local container = Instance.new("ScreenGui")
	container.Name = "NotificationContainer"
	container.ResetOnSpawn = false

	function service:show(title, message, type)
		-- Create notification frame
		local notification = Instance.new("Frame")
		notification.Size = UDim2.new(0.3, 0, 0, 80)
		notification.Position = UDim2.new(0.35, 0, -0.1, 0)
		notification.BackgroundColor3 = NOTIFICATION_CONFIG.COLORS[string.upper(type or "INFO")]
		notification.BackgroundTransparency = 0.1
		notification.Parent = container

		-- Add corner radius
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.1, 0)
		corner.Parent = notification

		-- Add title
		local titleLabel = Instance.new("TextLabel")
		titleLabel.Size = UDim2.new(1, -20, 0.4, 0)
		titleLabel.Position = UDim2.new(0, 10, 0, 5)
		titleLabel.BackgroundTransparency = 1
		titleLabel.Font = Enum.Font.GothamBold
		titleLabel.TextColor3 = Color3.new(1, 1, 1)
		titleLabel.TextSize = 18
		titleLabel.TextXAlignment = Enum.TextXAlignment.Left
		titleLabel.Text = title
		titleLabel.Parent = notification

		-- Add message
		local messageLabel = Instance.new("TextLabel")
		messageLabel.Size = UDim2.new(1, -20, 0.6, -10)
		messageLabel.Position = UDim2.new(0, 10, 0.4, 0)
		messageLabel.BackgroundTransparency = 1
		messageLabel.Font = Enum.Font.GothamMedium
		messageLabel.TextColor3 = Color3.new(1, 1, 1)
		messageLabel.TextSize = 16
		messageLabel.TextWrapped = true
		messageLabel.TextXAlignment = Enum.TextXAlignment.Left
		messageLabel.Text = message
		messageLabel.Parent = notification

		-- Slide in animation
		table.insert(notifications, notification)
		self:updatePositions()

		-- Remove after duration
		task.delay(NOTIFICATION_CONFIG.DURATION, function()
			local index = table.find(notifications, notification)
			if index then
				table.remove(notifications, index)
			end

			TweenService:Create(
				notification,
				TweenInfo.new(0.5),
				{Position = UDim2.new(0.35, 0, -0.1, 0)}
			):Play()

			task.delay(0.5, function()
				notification:Destroy()
				self:updatePositions()
			end)
		end)
	end

	function service:updatePositions()
		for i, notification in ipairs(notifications) do
			TweenService:Create(
				notification,
				TweenInfo.new(0.3),
				{Position = UDim2.new(0.35, 0, 0.1 + (i-1) * 0.12, 0)}
			):Play()
		end
	end

	function service:init(player)
		container.Parent = player:WaitForChild("PlayerGui")
	end

	return service
end

return NotificationService