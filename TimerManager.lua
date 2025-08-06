local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local TimerManager = {
	RoomTimers = {},
	DEFAULT_TURN_TIME = 30,
	WARNING_THRESHOLD = 10,
	initialized = false
}

function TimerManager:Initialize()
	if self.initialized then
		return true
	end

	print("[TimerManager] Initializing...")

	local success = pcall(function()
		-- Clean up existing events
		local existingTimerUpdate = ReplicatedStorage:FindFirstChild("TimerUpdate")
		local existingTimerWarning = ReplicatedStorage:FindFirstChild("TurnTimerWarning")

		if existingTimerUpdate then existingTimerUpdate:Destroy() end
		if existingTimerWarning then existingTimerWarning:Destroy() end

		-- Create new events
		local timerUpdate = Instance.new("RemoteEvent")
		timerUpdate.Name = "TimerUpdate"
		timerUpdate.Parent = ReplicatedStorage

		local turnTimerWarning = Instance.new("RemoteEvent")
		turnTimerWarning.Name = "TurnTimerWarning"
		turnTimerWarning.Parent = ReplicatedStorage

		-- Store references
		self.timerUpdate = timerUpdate
		self.turnTimerWarning = turnTimerWarning

		-- Clear existing timers
		self.RoomTimers = {}
	end)

	if not success then
		warn("[TimerManager] Failed to initialize RemoteEvents")
		return false
	end

	self.initialized = true
	print("[TimerManager] Initialization completed successfully")
	return true
end

function TimerManager:CreateRoomTimer(roomId)
	if not roomId or not self.initialized then
		warn("[TimerManager] Cannot create timer: Manager not initialized or invalid room ID")
		return false
	end

	-- Clean up existing timer if exists
	if self.RoomTimers[roomId] then
		self:CleanupRoom(roomId)
	end

	self.RoomTimers[roomId] = {
		gameTime = 0,
		turnTime = self.DEFAULT_TURN_TIME,
		gameConnection = nil,
		turnConnection = nil,
		isRunning = false
	}

	print(string.format("[TimerManager] Created timer for room: %s", roomId))
	return true
end

function TimerManager:StartGameTimer(roomId)
	if not roomId or not self.RoomTimers[roomId] then
		warn("[TimerManager] Cannot start game timer: Invalid room ID or timer not initialized")
		return false
	end

	local timerData = self.RoomTimers[roomId]
	if timerData.gameConnection then
		timerData.gameConnection:Disconnect()
	end

	timerData.gameConnection = game:GetService("RunService").Heartbeat:Connect(function(deltaTime)
		timerData.gameTime += deltaTime
		self.timerUpdate:FireAllClients("game", math.floor(timerData.gameTime))
	end)

	print(string.format("[TimerManager] Started game timer for room: %s", roomId))
	return true
end

function TimerManager:StartTurnTimer(roomId)
	if not roomId or not self.RoomTimers[roomId] then
		warn("[TimerManager] Cannot start turn timer: Invalid room ID or timer not initialized")
		return false
	end

	local timerData = self.RoomTimers[roomId]
	timerData.turnTime = self.DEFAULT_TURN_TIME

	if timerData.turnConnection then
		timerData.turnConnection:Disconnect()
	end

	timerData.turnConnection = game:GetService("RunService").Heartbeat:Connect(function(deltaTime)
		timerData.turnTime = math.max(0, timerData.turnTime - deltaTime)

		-- Send timer update
		self.timerUpdate:FireAllClients("turn", math.floor(timerData.turnTime))

		-- Check for warning threshold
		if math.floor(timerData.turnTime) == self.WARNING_THRESHOLD then
			self.turnTimerWarning:FireAllClients()
		end

		-- Auto-end turn if time runs out
		if timerData.turnTime <= 0 then
			self:EndTurnTimer(roomId)
			local GameManager = require(game.ServerScriptService.GameManager)
			if GameManager then
				GameManager:changeTurn(roomId)
			end
		end
	end)

	print(string.format("[TimerManager] Started turn timer for room: %s", roomId))
	return true
end

function TimerManager:ResetTurnTimer(roomId)
	if not roomId or not self.RoomTimers[roomId] then
		warn("[TimerManager] Cannot reset turn timer: Invalid room ID or timer not initialized")
		return false
	end

	local timerData = self.RoomTimers[roomId]
	timerData.turnTime = self.DEFAULT_TURN_TIME
	return true
end

function TimerManager:EndTurnTimer(roomId)
	if not roomId or not self.RoomTimers[roomId] then return false end

	local timerData = self.RoomTimers[roomId]
	if timerData.turnConnection then
		timerData.turnConnection:Disconnect()
		timerData.turnConnection = nil
	end

	return true
end


function TimerManager:StopGameTimer(roomId)
	if not roomId or not self.RoomTimers[roomId] then
		print(string.format("[TimerManager] No active Game Timer for room ID: %s. Skipping stop.", tostring(roomId)))
		return false
	end

	local timerData = self.RoomTimers[roomId]
	if timerData.gameConnection then
		timerData.gameConnection:Disconnect()
		timerData.gameConnection = nil
	end
	timerData.isRunning = false

	print(string.format("[TimerManager] Stopped game timer for room: %s", roomId))
	return true
end

function TimerManager:StopTurnTimer(roomId)
	if not roomId or not self.RoomTimers[roomId] then
		print(string.format("[TimerManager] No active Turn Timer for room ID: %s. Skipping stop.", tostring(roomId)))
		return false
	end

	local timerData = self.RoomTimers[roomId]
	if timerData.turnConnection then
		timerData.turnConnection:Disconnect()
		timerData.turnConnection = nil
	end
	timerData.isRunning = false

	print(string.format("[TimerManager] Stopped turn timer for room: %s", roomId))
	return true
end

function TimerManager:CleanupRoom(roomId)
	if not roomId then
		warn("[TimerManager] Cannot cleanup room: Invalid room ID provided")
		return false
	end

	if not self.RoomTimers[roomId] then
		print(string.format("[TimerManager] No timer to clean up for room ID: %s. Skipping cleanup.", tostring(roomId)))
		return false
	end

	local timerData = self.RoomTimers[roomId]
	if timerData.gameConnection then
		timerData.gameConnection:Disconnect()
		timerData.gameConnection = nil
	end
	if timerData.turnConnection then
		timerData.turnConnection:Disconnect()
		timerData.turnConnection = nil
	end

	self.RoomTimers[roomId] = nil
	print(string.format("[TimerManager] Cleaned up timer for room: %s", roomId))
	return true
end

function TimerManager:Cleanup()
	if not self.initialized then return end

	-- Stop all timers
	for roomId, _ in pairs(self.RoomTimers) do
		self:CleanupRoom(roomId)
	end

	-- Clear all tables
	self.RoomTimers = {}
	self.initialized = false

	print("[TimerManager] Cleanup completed")
end

return TimerManager
