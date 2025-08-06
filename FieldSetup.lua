local CollectionService = game:GetService("CollectionService")
local FieldSetup = {}

function FieldSetup:initialize(mapInstance)
	if not mapInstance then
		warn("[FieldSetup] No map instance provided!")
		return false
	end

	if not mapInstance:IsA("Model") then
		warn("[FieldSetup] Map instance must be a Model!")
		return false
	end

	print("[FieldSetup] Initializing fields and bases for map:", mapInstance.Name)

	-- Create Fields folder if it doesn't exist
	local fieldsFolder = mapInstance:FindFirstChild("Fields")
	if not fieldsFolder then
		fieldsFolder = Instance.new("Folder")
		fieldsFolder.Name = "Fields"
		fieldsFolder.Parent = mapInstance
	end

	-- Create HomeBase folder if it doesn't exist
	local homeBase = mapInstance:FindFirstChild("HomeBase")
	if not homeBase then
		homeBase = Instance.new("Folder")
		homeBase.Name = "HomeBase"
		homeBase.Parent = mapInstance
	end

	-- Set up fields and bases
	local successFields, fieldsError = pcall(function()
		self:configureFields(mapInstance)
	end)
	if not successFields then
		warn("[FieldSetup] Error while configuring fields:", fieldsError)
		return false
	end

	local successBases, basesError = pcall(function()
		self:setupExistingBases(mapInstance)
	end)
	if not successBases then
		warn("[FieldSetup] Error while setting up bases:", basesError)
		return false
	end

	-- Verify critical components
	local criticalComponents = {
		fields = fieldsFolder:GetChildren(),
		homeBase = homeBase:GetChildren()
	}

	if #criticalComponents.fields == 0 then
		warn("[FieldSetup] No fields were created!")
		return false
	end

	if #criticalComponents.homeBase == 0 then
		warn("[FieldSetup] No home bases were created!")
		return false
	end

	print("[FieldSetup] Successfully initialized map:", mapInstance.Name)
	return true
end



function FieldSetup:configureFields(mapInstance)
	local fieldsFolder = mapInstance:FindFirstChild("Fields")
	if not fieldsFolder then
		warn("[FieldSetup] No 'Fields' folder found in the map instance!")
		return
	end

	local fields = fieldsFolder:GetChildren()

	-- Sort fields numerically based on their names (e.g., Field1, Field2, ...)
	table.sort(fields, function(a, b)
		local aNumber = tonumber(a.Name:match("%d+"))
		local bNumber = tonumber(b.Name:match("%d+"))
		return aNumber and bNumber and aNumber < bNumber
	end)

	for i, field in ipairs(fields) do
		if not field:IsA("BasePart") then
			warn("[FieldSetup] Skipping non-part object in Fields:", field.Name)
			continue
		end

		-- Basic attributes
		field:SetAttribute("FieldID", i)
		field:SetAttribute("Type", "Normal")
		field:SetAttribute("NextField", (i % #fields) + 1)

		-- Add a border to the field for visual indication
		local border = Instance.new("SelectionBox")
		border.Name = "Border"
		border.Color3 = Color3.fromRGB(0, 0, 0) -- Default black border
		border.LineThickness = 0.05
		border.Adornee = field
		border.Parent = field

		-- Configure special fields (start fields)
		if i == 10 then
			self:configureSpecialField(field, "Red")
		elseif i == 20 then
			self:configureSpecialField(field, "Green")
		elseif i == 30 then
			self:configureSpecialField(field, "Blue")
		elseif i == 40 then
			self:configureSpecialField(field, "Yellow")
		end

		-- Configure safe fields
		if i == 8 or i == 18 or i == 28 or i == 38 then
			field:SetAttribute("Safe", true)
			field.BrickColor = BrickColor.new("Institutional white")
			field.Material = Enum.Material.Granite
			border.Color3 = Color3.fromRGB(255, 215, 0) -- Gold border for safe fields
		else
			field.BrickColor = BrickColor.new("Medium stone grey")
			field.Material = Enum.Material.Plastic
		end

		CollectionService:AddTag(field, "GameField")
	end
end


function FieldSetup:configureSpecialField(field, color)
	field:SetAttribute("Type", "StartField")
	field:SetAttribute("PlayerColor", color)
	field:SetAttribute("Safe", true)

	local colorMap = {
		Red = BrickColor.new("Really red"),
		Green = BrickColor.new("Forest green"),
		Blue = BrickColor.new("Really blue"),
		Yellow = BrickColor.new("New Yeller")
	}

	field.BrickColor = colorMap[color]
	field.Material = Enum.Material.Neon
end

-- Nowa funkcja do konfiguracji istniejacych baz
function FieldSetup:setupExistingBases(mapInstance)
	local homeBase = mapInstance:FindFirstChild("HomeBase")
	if not homeBase then
		warn("[FieldSetup] No 'HomeBase' folder found in the map instance!")
		return
	end

	local colors = {"Red", "Green", "Blue", "Yellow"}

	for _, color in ipairs(colors) do
		local homeFolder = homeBase:FindFirstChild(color .. "Home")
		if homeFolder then
			for i = 1, 4 do
				local position = homeFolder:FindFirstChild("Position" .. i)
				if position and position:IsA("BasePart") then
					-- Configure attributes
					position:SetAttribute("Type", "HomePlatform")
					position:SetAttribute("Position", i)
					position:SetAttribute("PlayerColor", color)

					-- Add tags for identification
					CollectionService:AddTag(position, "HomePlatform")
					CollectionService:AddTag(position, color .. "Home")

					-- Set properties
					position.Anchored = true
					position.CanCollide = false

					-- Assign color
					local colorMap = {
						Red = BrickColor.new("Really red"),
						Green = BrickColor.new("Forest green"),
						Blue = BrickColor.new("Really blue"),
						Yellow = BrickColor.new("New Yeller")
					}
					position.BrickColor = colorMap[color]
					position.Material = Enum.Material.Plastic
					position.Transparency = 0.2
				else
					warn("[FieldSetup] Position" .. i .. " not found or invalid for home base:", color)
				end
			end
			print("[FieldSetup] Configured home base for color:", color)
		else
			warn("[FieldSetup] Home base folder not found for color:", color)
		end
	end
end

return FieldSetup
