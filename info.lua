-- Put this in ServerScriptService
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")

-- Create RemoteEvent if it doesn't exist
local reportEvent = Instance.new("RemoteEvent")
reportEvent.Name = "ReportBugEvent"
reportEvent.Parent = ReplicatedStorage

local DiscordReporter = {
	WEBHOOK_URL = "https://discord.com/api/webhooks/1312960697658773584/jiNVAULDVoAlDz6L5lnkrXNXeApKLaSl90Y39GqFijoC90A3vcNTe4FrgBfCMik_VMU8",
	RATE_LIMIT = 2, -- seconds between reports
	MAX_REPORT_LENGTH = 4000,
	COLORS = {
		RED = 16711680,
		ORANGE = 16744192,
		GREEN = 65280,
		BLUE = 255
	},
	lastReportTime = {},
	reportCounter = 0
}

-- Create RemoteEvent if it doesn't exist
local reportEvent = ReplicatedStorage:FindFirstChild("ReportBugEvent")
if not reportEvent then
	reportEvent = Instance.new("RemoteEvent")
	reportEvent.Name = "ReportBugEvent"
	reportEvent.Parent = ReplicatedStorage
end

-- Get device information
local function getDeviceInfo()
	local deviceInfo = {
		Platform = "",
		DeviceType = "",
		ScreenSize = "",
		TouchEnabled = false,
		KeyboardEnabled = false,
		MouseEnabled = false,
		GamepadEnabled = false
	}

	-- Determine platform and device type
	if GuiService:IsTenFootInterface() then
		deviceInfo.Platform = "Console"
		deviceInfo.DeviceType = "Console"
	elseif UserInputService.TouchEnabled and not UserInputService.MouseEnabled then
		deviceInfo.Platform = "Mobile"
		deviceInfo.DeviceType = "TouchScreen"
	else
		deviceInfo.Platform = "Computer"
		deviceInfo.DeviceType = "Desktop"
	end

	-- Input methods
	deviceInfo.TouchEnabled = UserInputService.TouchEnabled
	deviceInfo.KeyboardEnabled = UserInputService.KeyboardEnabled
	deviceInfo.MouseEnabled = UserInputService.MouseEnabled
	deviceInfo.GamepadEnabled = UserInputService.GamepadEnabled

	-- Screen resolution
	local viewportSize = workspace.CurrentCamera.ViewportSize
	deviceInfo.ScreenSize = string.format("%dx%d", viewportSize.X, viewportSize.Y)

	return deviceInfo
end

-- Format timestamp for Discord
local function getFormattedTime()
	local date = os.date("*t")
	return string.format("%d-%02d-%02d %02d:%02d:%02d", 
		date.year, date.month, date.day, 
		date.hour, date.min, date.sec)
end

-- Sanitize and format the report text
local function formatReportText(text)
	if not text then return "No report text provided" end

	-- Remove any Discord markdown exploits
	text = text:gsub("@everyone", "[everyone]")
		:gsub("@here", "[here]")
		:gsub("`", "'")
		:gsub("||", "")

	-- Limit length
	if #text > DiscordReporter.MAX_REPORT_LENGTH then
		text = text:sub(1, DiscordReporter.MAX_REPORT_LENGTH - 3) .. "..."
	end

	return text
end

-- Get player information
local function getPlayerInfo(player)
	local accountAge = player.AccountAge
	local premium = player.MembershipType == Enum.MembershipType.Premium
	local deviceInfo = getDeviceInfo()

	local playerInfo = {
		Name = player.Name,
		DisplayName = player.DisplayName,
		AccountAge = accountAge,
		Premium = premium,
		UserId = player.UserId,
		DeviceInfo = deviceInfo
	}
	return playerInfo
end

-- Create Discord embed
function DiscordReporter:createEmbed(player, reportText, reportType)
	local playerInfo = getPlayerInfo(player)
	local formattedText = formatReportText(reportText)

	return {
		["username"] = "Ludo Bug Reporter",
		["avatar_url"] = "https://www.roblox.com/asset-thumbnail/image?assetId=13768122596&width=420&height=420",
		["embeds"] = {{
			["title"] = string.format("Bug Report #%d", self.reportCounter),
			["description"] = formattedText,
			["color"] = self.COLORS.RED,
			["timestamp"] = DateTime.now():ToIsoDate(),
			["fields"] = {
				{
					["name"] = "Player Information",
					["value"] = string.format(
						"**Name:** %s\n**Display Name:** %s\n**Account Age:** %d days\n**Premium:** %s\n**UserID:** %d",
						playerInfo.Name,
						playerInfo.DisplayName,
						playerInfo.AccountAge,
						playerInfo.Premium and "Yes" or "No",
						playerInfo.UserId
					),
					["inline"] = true
				},
				{
					["name"] = "Device Information",
					["value"] = string.format(
						"**Platform:** %s\n**Device Type:** %s\n**Screen Size:** %s\n**Touch:** %s\n**Keyboard:** %s\n**Mouse:** %s\n**Gamepad:** %s",
						playerInfo.DeviceInfo.Platform,
						playerInfo.DeviceInfo.DeviceType,
						playerInfo.DeviceInfo.ScreenSize,
						playerInfo.DeviceInfo.TouchEnabled and "Yes" or "No",
						playerInfo.DeviceInfo.KeyboardEnabled and "Yes" or "No",
						playerInfo.DeviceInfo.MouseEnabled and "Yes" or "No",
						playerInfo.DeviceInfo.GamepadEnabled and "Yes" or "No"
					),
					["inline"] = true
				},
				{
					["name"] = "Game Information",
					["value"] = string.format(
						"**Place ID:** %d\n**Server Job ID:** %s\n**Time:** %s",
						game.PlaceId,
						game.JobId,
						getFormattedTime()
					),
					["inline"] = true
				}
			},
			["footer"] = {
				["text"] = "Ludo Bug Reporter | Created by Anthropic"
			}
		}}
	}
end

-- Send report to Discord
function DiscordReporter:sendToDiscord(player, reportText)
	-- Check rate limit
	local now = tick()
	if self.lastReportTime[player.UserId] and 
		(now - self.lastReportTime[player.UserId]) < self.RATE_LIMIT then
		return false, "Please wait before sending another report"
	end

	-- Increment counter and update last report time
	self.reportCounter += 1
	self.lastReportTime[player.UserId] = now

	-- Create and encode embed data
	local data = self:createEmbed(player, reportText)
	local jsonData = HttpService:JSONEncode(data)

	-- Send HTTP request
	local success, response = pcall(function()
		return HttpService:PostAsync(self.WEBHOOK_URL, jsonData, Enum.HttpContentType.ApplicationJson)
	end)

	if success then
		print(string.format("[Discord] Bug report #%d sent successfully from %s", 
			self.reportCounter, player.Name))
		return true, "Report sent successfully"
	else
		warn("[Discord] Failed to send bug report:", response)
		return false, "Failed to send report"
	end
end

-- Handle incoming reports
reportEvent.OnServerEvent:Connect(function(player, reportText)
	if not player or not reportText or reportText == "" then return end

	-- Log the report attempt
	print(string.format("[Bug Report] Attempt from %s: %s", player.Name, reportText))

	-- Send to Discord
	local success, message = DiscordReporter:sendToDiscord(player, reportText)

	-- Notify player of the result
	if ReplicatedStorage:FindFirstChild("SystemNotification") then
		ReplicatedStorage.SystemNotification:FireClient(
			player,
			success and "Success" or "Error",
			message,
			success and "success" or "error"
		)
	end
end)

-- Cleanup on server shutdown
game:BindToClose(function()
	if RunService:IsStudio() then return end

	local shutdownData = DiscordReporter:createEmbed(
		{Name = "System", DisplayName = "System"}, 
		"Server shutting down - Bug reporting system terminated"
	)

	pcall(function()
		HttpService:PostAsync(
			DiscordReporter.WEBHOOK_URL, 
			HttpService:JSONEncode(shutdownData)
		)
	end)
end)

return DiscordReporter