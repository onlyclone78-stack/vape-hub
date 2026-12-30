do
	local env = getgenv()
	if env.__VapeHubReporter then
		env.__VapeHubReporter.Active = false
	end
	local player = game:GetService("Players").LocalPlayer
	local httpService = game:GetService("HttpService")
	local run = env.Get6V3Run
	local started = os.clock()
	local runId = httpService:GenerateGUID(false)
	local state = { Active = true, Sequence = 0, Failures = 0, Pending = {}, Status = "Waiting for Web config" }
	env.__VapeHubReporter = state
	local names = { "Human", "Mink", "Fishman", "Skypiea", "Ghoul", "Cyborg", "Draco" }
	local queueFile = "VapeHub_V3_Notifications_" .. player.UserId .. ".json"
	local function savePending()
		if writefile then
			pcall(function()
				local namesToSave = {}
				for name in pairs(state.Pending) do
					table.insert(namesToSave, name)
				end
				writefile(queueFile, httpService:JSONEncode(namesToSave))
			end)
		end
	end
	if readfile then
		pcall(function()
			local saved = httpService:JSONDecode(readfile(queueFile))
			if type(saved) == "table" then
				for _, name in ipairs(saved) do
					if table.find(names, name) then
						state.Pending[name] = { NextAt = 0 }
					end
				end
			end
		end)
	end
	local function value(parent, name)
		local object = parent and parent:FindFirstChild(name)
		if not object then
			return nil
		end
		if object:IsA("ValueBase") then
			return object.Value
		end
		local level = object:FindFirstChild("Level")
		return level and level:IsA("ValueBase") and level.Value or nil
	end
	local function snapshot()
		local flow = env.Get6V3Progress
		if type(flow) ~= "table" then
			return nil
		end
		local data = player:FindFirstChild("Data")
		if not data then
			return nil
		end
		local current = flow.Normalize(value(data, "Race"))
		local configured, seen = {}, {}
		for _, name in ipairs((env.Kurinian and env.Kurinian.RaceList) or {}) do
			name = flow.Normalize(name)
			if name and not seen[name] then
				seen[name] = true
				table.insert(configured, name)
			end
		end
		local races = {}
		for _, name in ipairs(names) do
			local verified = flow.Owned[name] == true
			local level = verified and 3 or flow.Levels[name]
			if name == current and not level then
				local raceValue = data:FindFirstChild("Race")
				local evolved = raceValue and raceValue:FindFirstChild("Evolved")
				level = evolved and 2 or 1
				if evolved and evolved:IsA("BoolValue") and not evolved.Value then
					level = 1
				end
			end
			if not verified and level and level >= 3 then
				level = nil
			end
			races[name] = { verified = verified, level = level }
		end
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		local stats = data:FindFirstChild("Stats")
		local ping
		pcall(function()
			ping = math.floor(player:GetNetworkPing() * 1000)
		end)
		local flowers = {}
		if flow.HasFlower then
			for index = 1, 3 do
				flowers[tostring(index)] = flow.HasFlower(index) == true
			end
		end
		state.Sequence += 1
		return {
			account = { userId = player.UserId, username = player.Name, displayName = player.DisplayName },
			configuredRaces = configured,
			races = races,
			currentRace = current,
			activeRace = flow.Locked or flow.Acquiring,
			state = env.StopV3 and "stopped" or flow.Complete and "completed" or flow.Locked and "running" or "waiting",
			phase = flow.Phase or "",
			status = flow.Status or "",
			sea = ({
				[2753915549] = 1,
				[85211729168715] = 1,
				[4442272183] = 2,
				[79091703265657] = 2,
				[7449423635] = 3,
				[100117331123089] = 3,
			})[game.PlaceId],
			jobId = game.JobId,
			placeId = game.PlaceId,
			session = { runId = runId, sequence = state.Sequence, elapsed = math.floor(os.clock() - started) },
			stats = {
				beli = value(data, "Beli"),
				fragments = value(data, "Fragments"),
				level = value(data, "Level"),
				bounty = value(data, "Bounty"),
				honor = value(data, "Honor"),
				health = hum and hum.Health,
				maxHealth = hum and hum.MaxHealth,
				energy = value(data, "Energy"),
				maxEnergy = value(data, "MaxEnergy"),
				exp = value(data, "Exp"),
				fruit = value(data, "DevilFruit"),
				ping = ping,
				build = {
					melee = value(stats, "Melee"),
					defense = value(stats, "Defense"),
					sword = value(stats, "Sword"),
					gun = value(stats, "Gun"),
					fruit = value(stats, "Demon Fruit") or value(stats, "DemonFruit"),
				},
			},
			flowers = flowers,
			errors = flow.Errors or 0,
			targetBeli = flow.TargetBeli or 0,
			targetFragments = flow.TargetFragments or 0,
		}
	end
	local function responseBody(response)
		local ok, body = pcall(function()
			return httpService:JSONDecode(response.Body or response.body or "")
		end)
		return ok and type(body) == "table" and body or nil
	end
	local function post()
		local config = env.Kurinian and env.Kurinian.Web
		if type(config) ~= "table" or config.Enabled == false or type(config.Url) ~= "string" or config.Url == "" then
			state.Status = "Waiting for Web config"
			return false
		end
		local transport = env.request
			or env.http_request
			or (syn and syn.request)
			or http_request
			or request
			or (http and http.request)
		if not transport then
			state.Status = "HTTP request unavailable"
			return false
		end
		local payload = snapshot()
		if not payload or env.Get6V3Run ~= run or not state.Active then
			return false
		end
		local baseline = state.Seen == nil
		state.Seen = state.Seen or {}
		for _, name in ipairs(payload.configuredRaces) do
			if payload.races[name].verified then
				if not baseline and not state.Seen[name] and config.NotifyV3 ~= false then
					state.Pending[name] = state.Pending[name] or { NextAt = 0 }
				end
				state.Seen[name] = true
			end
		end
		savePending()
		local base = config.Url:gsub("/+$", ""):gsub("/api/telemetry$", "")
		if not base:match("^https://[%w%.%-]+$") then
			state.Status = "Use an HTTPS Web URL"
			return false
		end
		local headers =
			{ ["Content-Type"] = "application/json", Authorization = "Bearer " .. tostring(config.Key or "") }
		local response = transport({
			Url = base .. "/api/telemetry",
			Method = "POST",
			Headers = headers,
			Body = httpService:JSONEncode(payload),
		})
		local status = tonumber(response and (response.StatusCode or response.status)) or 0
		state.LastHttpStatus = status
		local result = response and responseBody(response)
		if status < 200 or status >= 300 or not result or result.ok ~= true then
			state.Status, state.LastError = "Retrying", "HTTP " .. status
			return false
		end
		state.Failures, state.Status, state.LastError = 0, "Connected", nil
		state.LastSuccess = os.time()
		if config.NotifyV3 ~= false then
			if type(result.pendingRaces) == "table" then
				for _, name in ipairs(result.pendingRaces) do
					if table.find(payload.configuredRaces, name) and payload.races[name].verified then
						state.Pending[name] = state.Pending[name] or { NextAt = 0 }
					end
				end
			end
			for _, name in ipairs(payload.configuredRaces) do
				local pending = state.Pending[name]
				if pending and payload.races[name].verified and os.time() >= pending.NextAt then
					local ok, notification = pcall(transport, {
						Url = base .. "/api/webhook",
						Method = "POST",
						Headers = headers,
						Body = httpService:JSONEncode({ userId = player.UserId, race = name }),
					})
					local code = ok and tonumber(notification and (notification.StatusCode or notification.status)) or 0
					local body = ok and notification and responseBody(notification)
					if
						code
						and code >= 200
						and code < 300
						and body
						and body.ok
						and (body.status == "sent" or body.status == "disabled")
					then
						state.Pending[name] = nil
						state.NotificationStatus = body.status
						savePending()
					else
						local retry = tonumber(body and body.retryAfter) or 30
						pending.NextAt = os.time() + math.clamp(retry, 5, 3600)
						state.NotificationStatus = "Retrying V3 notification"
					end
				end
			end
		end
		return true
	end
	function state.PostOnce()
		if state.Busy then
			return false
		end
		state.Busy = true
		local ok, result = pcall(post)
		state.Busy = false
		if not ok then
			state.Status, state.LastError = "Retrying", "Request failed"
			return false
		end
		return result
	end
	function state.NotifyRace(name)
		local flow = env.Get6V3Progress
		name = flow and flow.Normalize(name)
		local config = env.Kurinian and env.Kurinian.Web
		if not name or type(config) ~= "table" or config.NotifyV3 == false or not flow.Owned[name] then
			return false
		end
		state.Pending[name] = state.Pending[name] or { NextAt = 0 }
		savePending()
		return state.PostOnce()
	end

	task.spawn(function()
		while state.Active and env.__VapeHubReporter == state and env.Get6V3Run == run do
			local config = env.Kurinian and env.Kurinian.Web
			local enabled = type(config) == "table"
				and config.Enabled ~= false
				and type(config.Url) == "string"
				and config.Url ~= ""
			local interval = type(config) == "table" and tonumber(config.Interval) or 10
			if not interval or interval ~= interval then
				interval = 10
			end
			interval = math.clamp(interval, 5, 120)
			if enabled then
				local ok, result = pcall(state.PostOnce)
				if not ok or not result then
					state.Failures += 1
					if not ok then
						state.LastError = "Request failed"
						state.Status = "Retrying"
					end
					interval = math.min(120, interval * 2 ^ math.min(state.Failures, 4))
				end
				if env.StopV3 then
					break
				end
			elseif env.StopV3 then
				break
			end
			local deadline = os.clock() + (enabled and interval or 3)
			repeat
				task.wait(0.25)
			until os.clock() >= deadline or not state.Active or env.Get6V3Run ~= run or env.StopV3
		end
		state.Active = false
	end)
end
