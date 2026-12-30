do
	local env = (getgenv and getgenv()) or _G
	local module = env.VapePortalTween or {}
	env.VapePortalTween = module
	if type(module.TryTravel) ~= "function" then
		local points = {
			["Cake Land"] = Vector3.new(-2099, 76, -12128),
			["Chocolate Land"] = Vector3.new(379, 130, -12721),
			["Great Tree"] = Vector3.new(4345, 575, -6159),
			["Haunted Castle"] = Vector3.new(-9515, 149, 5534),
			["Hydra Arena"] = Vector3.new(5021, 174, -2011),
			["Hydra Town"] = Vector3.new(5289, 1012, 392),
			["Ice Cream Land"] = Vector3.new(-918, 63, -10859),
			["Peanut Land"] = Vector3.new(-2038, 14, -9948),
			Port = Vector3.new(-342, 24, 5547),
			["Sea Castle"] = Vector3.new(-5502, 324, -2863),
			["Tiki Outpost"] = Vector3.new(-16456, 530, 436),
			["Turtle Center"] = Vector3.new(-12008, 339, -9179),
			["Turtle Entrance"] = Vector3.new(-10164, 340, -8321),
			["Turtle Mansion"] = Vector3.new(-12538, 339, -7817),
			["Turtle Mountain"] = Vector3.new(-12857, 853, -10715),
		}
		module.Busy = false
		module.NextTry = 0
		module.LastResult = nil
		function module.TryTravel(target, onBoat)
			if onBoat then
				return false
			end
			if module.Busy then
				return true
			end
			if os.clock() < module.NextTry or type(getconnections) ~= "function" then
				return false
			end
			local targetPosition = typeof(target) == "CFrame" and target.Position or target
			if typeof(targetPosition) ~= "Vector3" then
				return false
			end
			local player = game:GetService("Players").LocalPlayer
			if not player or player:GetAttribute("ExactLocation") == "Submerged Island" then
				return false
			end
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			local portal = character and character:FindFirstChild("Portal-Portal")
				or player.Backpack:FindFirstChild("Portal-Portal")
			local level = portal
				and (portal:GetAttribute("Level") or (portal:FindFirstChild("Level") and portal.Level.Value))
			if not root or not humanoid or humanoid.Health <= 0 or not portal or (tonumber(level) or 0) < 200 then
				return false
			end
			local distance = (root.Position - targetPosition).Magnitude
			if distance < 3000 then
				return false
			end
			local bestName, bestPoint, remaining = nil, nil, math.huge
			for name, point in pairs(points) do
				local left = (point - targetPosition).Magnitude
				if left < remaining and left <= 3000 and distance - left >= 2500 then
					bestName, bestPoint, remaining = name, point, left
				end
			end
			if not bestName then
				return false
			end
			local main = player.PlayerGui:FindFirstChild("Main")
			if not main then
				return false
			end
			module.Busy = true
			module.NextTry = os.clock() + 12
			module.LastResult = "Opening " .. bestName
			task.spawn(function()
				local ok, err = pcall(function()
					if portal.Parent ~= character then
						humanoid:EquipTool(portal)
					end
					local cooldown
					local skillDeadline = os.clock() + 1
					repeat
						task.wait(0.1)
						local skills = main:FindFirstChild("Skills")
						local skill = skills and skills:FindFirstChild("Portal-Portal")
						local c = skill and skill:FindFirstChild("C")
						cooldown = c and c:FindFirstChild("Cooldown")
					until cooldown or os.clock() > skillDeadline
					local gateway = main:FindFirstChild("Gateway")
					if not gateway or not gateway.Visible then
						if not cooldown or cooldown.Size.X.Scale > 0.02 then
							error("Portal C on cooldown")
						end
						local input = game:GetService("VirtualInputManager")
						input:SendKeyEvent(true, "C", false, game)
						task.wait(0.1)
						input:SendKeyEvent(false, "C", false, game)
					end
					local deadline = os.clock() + 3
					repeat
						task.wait(0.1)
					until (gateway and gateway.Visible) or os.clock() > deadline
					if not gateway or not gateway.Visible then
						error("Gateway did not open")
					end
					local content = gateway:FindFirstChild("MainContent")
					local list = content and content:FindFirstChild("ScrollingFrame")
					local button = list and list:FindFirstChild(bestName)
					if not button or not button:IsA("GuiButton") then
						error("Gateway destination missing: " .. bestName)
					end
					local clicked = false
					for _, connection in ipairs(getconnections(button.MouseButton1Click)) do
						connection.Function()
						clicked = true
					end
					if not clicked then
						error("Gateway click handler missing")
					end
					module.LastResult = "Selected " .. bestName
					local arrivalDeadline = os.clock() + 7
					repeat
						task.wait(0.2)
						local current = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
						if current and (current.Position - bestPoint).Magnitude < 500 then
							break
						end
					until os.clock() > arrivalDeadline
					local arrived = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
					if not arrived or (arrived.Position - bestPoint).Magnitude >= 500 then
						error("Portal arrival not confirmed")
					end
					module.LastResult = "Arrived at " .. bestName
				end)
				if not ok then
					module.LastResult = tostring(err)
					warn("[Portal Tween] " .. tostring(err))
				end
				module.Busy = false
			end)
			return true
		end
	end
end

do
	local env = (getgenv and getgenv()) or _G
	env.HopApiBaseUrl = env.HopApiBaseUrl or "https://deobffngu.kurinian-hub.xyz"
	env.HopCredential = env.HopCredential or "hc2.vape-get6v3-reader.MYbVJxOrV-pAaHoEEZgjMG1KNHYhwpRPTkobworWKGA"
	env.HopReportCredential = env.HopReportCredential
		or "hc2.vape-get6v3-reporter.qHt9x7uiMvS_-GIvicV4-ssYKDX396SYzanNI2Icq2w"
	local function createHopApiCodec()
		local HttpService = game:GetService("HttpService")
		local config = (getgenv and getgenv()) or _G
		local Codec = { Version = 3, retryAt = 0, lastStatus = 0, clockOffset = 0 }
		local sessions, tokenSessions, resolved = {}, {}, {}
		local function now()
			return (tick or os.clock)()
		end
		local function unixNow()
			return math.floor((os.time and os.time() or now()) + Codec.clockOffset)
		end
		local function validJobId(value)
			return type(value) == "string"
				and #value == 36
				and value:match("^%x%x%x%x%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%x%x%x%x%x%x%x%x$") ~= nil
		end

		local M32 = 4294967296
		local bxor2, band2, rshift, rrotate, bnot32
		if type(bit32) == "table" then
			bxor2, band2, rshift, rrotate, bnot32 = bit32.bxor, bit32.band, bit32.rshift, bit32.rrotate, bit32.bnot
		else
			local floor = math.floor
			band2 = function(a, b)
				local r, p = 0, 1
				a, b = a % M32, b % M32
				for _ = 1, 32 do
					local aa, bb = a % 2, b % 2
					if aa == 1 and bb == 1 then
						r = r + p
					end
					a, b, p = floor(a / 2), floor(b / 2), p * 2
				end
				return r
			end
			bxor2 = function(a, b)
				local r, p = 0, 1
				a, b = a % M32, b % M32
				for _ = 1, 32 do
					if (a % 2) ~= (b % 2) then
						r = r + p
					end
					a, b, p = floor(a / 2), floor(b / 2), p * 2
				end
				return r
			end
			rshift = function(a, n)
				return floor((a % M32) / (2 ^ n))
			end
			rrotate = function(a, n)
				a = a % M32
				local lo = a % (2 ^ n)
				return floor(a / (2 ^ n)) + lo * (2 ^ (32 - n))
			end
			bnot32 = function(a)
				return (M32 - 1) - (a % M32)
			end
		end
		local function bxor3(a, b, c)
			return bxor2(bxor2(a, b), c)
		end
		local K256 = {
			0x428a2f98,
			0x71374491,
			0xb5c0fbcf,
			0xe9b5dba5,
			0x3956c25b,
			0x59f111f1,
			0x923f82a4,
			0xab1c5ed5,
			0xd807aa98,
			0x12835b01,
			0x243185be,
			0x550c7dc3,
			0x72be5d74,
			0x80deb1fe,
			0x9bdc06a7,
			0xc19bf174,
			0xe49b69c1,
			0xefbe4786,
			0x0fc19dc6,
			0x240ca1cc,
			0x2de92c6f,
			0x4a7484aa,
			0x5cb0a9dc,
			0x76f988da,
			0x983e5152,
			0xa831c66d,
			0xb00327c8,
			0xbf597fc7,
			0xc6e00bf3,
			0xd5a79147,
			0x06ca6351,
			0x14292967,
			0x27b70a85,
			0x2e1b2138,
			0x4d2c6dfc,
			0x53380d13,
			0x650a7354,
			0x766a0abb,
			0x81c2c92e,
			0x92722c85,
			0xa2bfe8a1,
			0xa81a664b,
			0xc24b8b70,
			0xc76c51a3,
			0xd192e819,
			0xd6990624,
			0xf40e3585,
			0x106aa070,
			0x19a4c116,
			0x1e376c08,
			0x2748774c,
			0x34b0bcb5,
			0x391c0cb3,
			0x4ed8aa4a,
			0x5b9cca4f,
			0x682e6ff3,
			0x748f82ee,
			0x78a5636f,
			0x84c87814,
			0x8cc70208,
			0x90befffa,
			0xa4506ceb,
			0xbef9a3f7,
			0xc67178f2,
		}
		local function u32be(s, i)
			local b1, b2, b3, b4 = string.byte(s, i, i + 3)
			return ((b1 * 256 + b2) * 256 + b3) * 256 + b4
		end
		local function pack32be(v)
			v = v % M32
			local b4 = v % 256
			v = math.floor(v / 256)
			local b3 = v % 256
			v = math.floor(v / 256)
			local b2 = v % 256
			local b1 = math.floor(v / 256)
			return string.char(b1, b2, b3, b4)
		end
		local function sha256Raw(msg)
			local len = #msg
			local bitLen = len * 8
			local padLen = (55 - len) % 64
			local padded = msg
				.. "\128"
				.. string.rep("\0", padLen)
				.. pack32be(math.floor(bitLen / M32))
				.. pack32be(bitLen % M32)
			local h1, h2, h3, h4 = 0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a
			local h5, h6, h7, h8 = 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19
			local w = {}
			for off = 1, #padded, 64 do
				for i = 0, 15 do
					w[i] = u32be(padded, off + i * 4)
				end
				for i = 16, 63 do
					local v0, v1 = w[i - 15], w[i - 2]
					local s0 = bxor3(rrotate(v0, 7), rrotate(v0, 18), rshift(v0, 3))
					local s1 = bxor3(rrotate(v1, 17), rrotate(v1, 19), rshift(v1, 10))
					w[i] = (w[i - 16] + s0 + w[i - 7] + s1) % M32
				end
				local a, b, c, d, e, f, g, h = h1, h2, h3, h4, h5, h6, h7, h8
				for i = 0, 63 do
					local S1 = bxor3(rrotate(e, 6), rrotate(e, 11), rrotate(e, 25))
					local ch = bxor2(band2(e, f), band2(bnot32(e), g))
					local t1 = (h + S1 + ch + K256[i + 1] + w[i]) % M32
					local S0 = bxor3(rrotate(a, 2), rrotate(a, 13), rrotate(a, 22))
					local maj = bxor3(band2(a, b), band2(a, c), band2(b, c))
					local t2 = (S0 + maj) % M32
					h, g, f, e = g, f, e, (d + t1) % M32
					d, c, b, a = c, b, a, (t1 + t2) % M32
				end
				h1, h2, h3, h4 = (h1 + a) % M32, (h2 + b) % M32, (h3 + c) % M32, (h4 + d) % M32
				h5, h6, h7, h8 = (h5 + e) % M32, (h6 + f) % M32, (h7 + g) % M32, (h8 + h) % M32
			end
			return pack32be(h1)
				.. pack32be(h2)
				.. pack32be(h3)
				.. pack32be(h4)
				.. pack32be(h5)
				.. pack32be(h6)
				.. pack32be(h7)
				.. pack32be(h8)
		end
		local function toHex(raw)
			return (raw:gsub(".", function(ch)
				return string.format("%02x", string.byte(ch))
			end))
		end
		local function sha256Hex(msg)
			return toHex(sha256Raw(msg))
		end
		local function hmacSha256Hex(key, msg)
			if #key > 64 then
				key = sha256Raw(key)
			end
			key = key .. string.rep("\0", 64 - #key)
			local ipad, opad = {}, {}
			for i = 1, 64 do
				local b = string.byte(key, i)
				ipad[i] = string.char(bxor2(b, 0x36))
				opad[i] = string.char(bxor2(b, 0x5c))
			end
			return toHex(sha256Raw(table.concat(opad) .. sha256Raw(table.concat(ipad) .. msg)))
		end

		local function transport(base, method, route, payload, slot)
			if now() < Codec.retryAt then
				return nil, "API rate limited; waiting"
			end
			Codec.lastStatus = 0
			Codec.lastBody = nil
			local send = (syn and syn.request) or http_request or request or (http and http.request)
			if type(send) ~= "function" then
				return nil, "HTTP request unavailable"
			end
			local bodyStr = payload and HttpService:JSONEncode(payload) or nil
			local headers = { ["Content-Type"] = "application/json" }
			if slot and slot.token then
				headers.Authorization = "Bearer " .. slot.token
				if type(slot.sessionKey) == "string" and #slot.sessionKey > 0 then
					slot.seq = (slot.seq or 0) + 1
					local ts = tostring(unixNow())
					local seq = tostring(slot.seq)
					local canonical = string.upper(method)
						.. "|"
						.. route
						.. "|"
						.. ts
						.. "|"
						.. seq
						.. "|"
						.. sha256Hex(bodyStr or "")
					headers["X-Ts"] = ts
					headers["X-Seq"] = seq
					headers["X-Sig"] = hmacSha256Hex(slot.sessionKey, canonical)
				end
			end
			local options = { Url = base .. route, Method = method, Timeout = 10, Headers = headers }
			if bodyStr then
				options.Body = bodyStr
			end
			local done, ok, response = false, false, nil
			local worker = task.spawn(function()
				ok, response = pcall(send, options)
				done = true
			end)
			local started = now()
			while not done and now() - started < 10 do
				task.wait(0.05)
			end
			if not done then
				if type(task.cancel) == "function" then
					pcall(task.cancel, worker)
				end
				return nil, "API request timed out after 10s"
			end
			if not ok or type(response) ~= "table" then
				return nil, "API request failed"
			end
			local status = tonumber(response.StatusCode or response.status or response.Status) or 0
			Codec.lastStatus = status
			local valid, data = pcall(HttpService.JSONDecode, HttpService, response.Body or response.body)
			if valid and type(data) == "table" then
				Codec.lastBody = data
			end
			if status == 429 then
				local rh = response.Headers or response.headers or {}
				Codec.retryAt = now() + math.max(3, tonumber(rh["Retry-After"] or rh["retry-after"]) or 60)
			end
			if status ~= 200 then
				return nil, "API HTTP " .. tostring(status)
			end
			if not valid or type(data) ~= "table" then
				return nil, "Invalid API response"
			end
			return data
		end

		local function openSession(base, credential, sessionKeyId)
			local data, err = transport(base, "POST", "/api/auth/session", { credential = credential }, nil)
			if not data then
				return nil, err
			end
			if
				type(data.accessToken) ~= "string"
				or not data.accessToken:match("^HS2%.")
				or tonumber(data.expiresIn) ~= 300
			then
				return nil, "Invalid session response"
			end
			if tonumber(data.serverTime) and os.time then
				Codec.clockOffset = tonumber(data.serverTime) - os.time()
			end
			local slot = {
				token = data.accessToken,
				sessionKey = type(data.sessionKey) == "string" and data.sessionKey or nil,
				seq = 0,
				untilAt = now() + 300,
			}
			sessions[sessionKeyId] = slot
			return slot
		end

		function Codec.Request(baseUrl, method, route, payload, _retried)
			if type(baseUrl) ~= "string" or not baseUrl:match("^https://") or baseUrl:find("[%s#?@]") then
				return nil, "HTTPS API URL required"
			end
			local base = baseUrl:gsub("/+$", "")
			if type(route) ~= "string" or route:sub(1, 1) ~= "/" then
				return nil, "Invalid API route"
			end
			local isReport = method == "POST" and route:match("^/api/bloxfruit/")
			local credential = isReport and (config.HopReportCredential or config.HopCredential) or config.HopCredential
			if type(credential) ~= "string" or not credential:match("^hc2%.[%w_-]+%.[%w_-]+$") then
				return nil, "Set a v2 HopCredential (and HopReportCredential for posting)"
			end
			local sessionKeyId = base .. "|" .. credential
			local slot = sessions[sessionKeyId]
			local bound = payload and payload.ticket and tokenSessions[payload.ticket]
			if bound and bound.base == base then
				slot = bound.slot
				if now() >= slot.untilAt then
					return nil, "Session expired; fetch a new server list"
				end
			elseif not slot or now() >= slot.untilAt - 15 then
				local err
				slot, err = openSession(base, credential, sessionKeyId)
				if not slot then
					return nil, err
				end
			end
			local data, err = transport(base, method, route, payload, slot)
			if not data then
				if Codec.lastStatus == 401 then
					local code = type(Codec.lastBody) == "table" and Codec.lastBody.code or nil
					if code == "clock" and tonumber(Codec.lastBody.t) and os.time and not _retried then
						Codec.clockOffset = tonumber(Codec.lastBody.t) - os.time()
						return Codec.Request(baseUrl, method, route, payload, true)
					end
					slot.untilAt = 0
					if (code == "seq" or code == "hash" or code == "token") and not bound and not _retried then
						return Codec.Request(baseUrl, method, route, payload, true)
					end
				end
				return nil, err
			end
			local list = data.data or data.servers
			if type(list) == "table" then
				local count = 0
				for token, old in pairs(tokenSessions) do
					if now() >= old.untilAt then
						tokenSessions[token] = nil
					else
						count = count + 1
					end
				end
				if count > 512 then
					tokenSessions = {}
				end
				for _, entry in ipairs(list) do
					if type(entry) == "table" then
						local token = entry.jobid or entry.jobId or entry.JobId or entry.joinId
						if type(token) == "string" and #token == 48 and token:match("^HOP3%.[%w_-]+$") then
							tokenSessions[token] = {
								base = base,
								slot = slot,
								placeId = tonumber(entry.placeid or entry.placeId),
								untilAt = now() + 30,
							}
						end
					end
				end
			end
			return data
		end
		function Codec.Decode(baseUrl, token)
			if type(token) ~= "string" or #token ~= 48 or not token:match("^HOP3%.[%w_-]+$") then
				return nil, "Invalid v3 hop ticket; fetch a new server list"
			end
			if type(baseUrl) ~= "string" then
				return nil, "HTTPS API URL required"
			end
			local cached = resolved[baseUrl .. "|" .. token]
			if cached and now() < cached.untilAt then
				return cached.job
			end
			local bound = tokenSessions[token]
			if bound and now() >= bound.untilAt then
				return nil, "Hop ticket expired; fetch a new server list"
			end
			local placeId = bound and bound.placeId or tonumber(game.PlaceId)
			if not placeId or placeId <= 0 or placeId % 1 ~= 0 then
				return nil, "Missing PlaceId; fetch a server list first"
			end
			local data, err = Codec.Request(baseUrl, "POST", "/api/hop/redeem", { ticket = token, placeId = placeId })
			if not data then
				return nil, err
			end
			if not validJobId(data.jobId) or data.placeId ~= placeId then
				return nil, "Invalid hop response"
			end
			local count = 0
			for id, old in pairs(resolved) do
				if now() >= old.untilAt then
					resolved[id] = nil
				else
					count = count + 1
				end
			end
			if count > 512 then
				resolved = {}
			end
			resolved[baseUrl .. "|" .. token] = { job = data.jobId, untilAt = now() + 30 }
			return data.jobId
		end
		function Codec.Resolve(token)
			if validJobId(token) then
				return token
			end
			local base = config.HopApiBaseUrl
				or tostring((config.Config or {})["Full Moon API"] or "https://deobffngu.kurinian-hub.xyz"):match(
					"^(https://[^/]+)"
				)
			return Codec.Decode(base, token)
		end
		function Codec.Encode(baseUrl, jobId)
			return nil, "Encode retired; fetch hop tickets from the server list"
		end

		return Codec
	end
	if type(env.JobIdCodec) ~= "table" or env.JobIdCodec.Version ~= 3 then
		env.JobIdCodec = createHopApiCodec()
	end

	if type(env.HopApiReporter) ~= "table" or env.HopApiReporter.Version ~= 3 then
		local codec = createHopApiCodec()
		local state = { Version = 3, LastPosted = 0 }
		env.HopApiReporter = state
		local Players = game:GetService("Players")
		local storage = game:GetService("ReplicatedStorage")
		local lighting = game:GetService("Lighting")
		local function cleanName(name)
			return (tostring(name):gsub("%s*%[.-%]", ""))
		end
		local function collect()
			local found, raid = {}, false
			local bossTypes = {
				["rip_indra True Form"] = "ripindra",
				["Dough King"] = "doughking",
				["Cake Prince"] = "cakeprince",
				["Soul Reaper"] = "soulreaper",
				["Cursed Captain"] = "cursedcaptain",
				["Darkbeard"] = "darkbeard",
				["Cake Queen"] = "cakequeen",
				["Greybeard"] = "greybeard",
				["Tyrant of the Skies"] = "tyrantoftheskies",
			}
			local elites = { Diablo = true, Urban = true, Deandre = true }
			local castle = Vector3.new(-5545.9873, 314.0802, -2964.3491)
			for _, folder in pairs({ workspace:FindFirstChild("Enemies"), storage }) do
				if folder then
					for _, mob in ipairs(folder:GetChildren()) do
						local hum = mob:FindFirstChildOfClass("Humanoid")
						if hum and hum.Health > 0 then
							local name = cleanName(mob.Name)
							if bossTypes[name] then
								found[bossTypes[name]] = true
							end
							if elites[name] then
								found.elite = true
							end
							local root = mob:FindFirstChild("HumanoidRootPart")
							if
								root
								and not mob:GetAttribute("IsBoss")
								and (root.Position - castle).Magnitude <= 1000
							then
								raid = true
							end
						end
					end
				end
			end
			if raid then
				found.raidcastle = true
			end
			local map = workspace:FindFirstChild("Map")
			if map then
				if map:FindFirstChild("MysticIsland") then
					found.mirage = true
				end
				if map:FindFirstChild("KitsuneIsland") then
					found.kitsune = true
				end
				if map:FindFirstChild("PrehistoricIsland") then
					found.prehistoric = true
				end
			end
			for _, item in ipairs(workspace:GetChildren()) do
				if item:IsA("Tool") and item:FindFirstChild("Handle") and item.Name:find("Fruit", 1, true) then
					found.fruit = true
					break
				end
			end
			local sea = tonumber(tostring(workspace:GetAttribute("MAP") or ""):match("(%d+)"))
			if not sea then
				local place = tonumber(game.PlaceId)
				if place == 7449423635 or place == 100117331123089 then
					sea = 3
				elseif place == 4442272183 or place == 79091703265657 then
					sea = 2
				elseif place == 2753915549 or place == 85211729168715 then
					sea = 1
				end
			end
			if sea ~= 1 and sea ~= 2 and sea ~= 3 then
				sea = nil
			end
			local phase = tonumber(lighting:GetAttribute("MoonPhase"))
			local sky = lighting:FindFirstChild("Sky") or lighting:FindFirstChild("Space_Skybox")
			local texture = sky and tostring(sky.MoonTextureId) or ""
			if sea == 3 then
				if phase == 5 and texture:find("9709149431", 1, true) then
					found.fullmoon = true
				elseif phase == 4 and texture:find("9709149052", 1, true) then
					found.nearmoon = true
				end
			end
			return found, sea
		end
		function state.PostOnce()
			if
				env.HopPostEnabled == false
				or type(env.HopReportCredential) ~= "string"
				or env.HopReportCredential == ""
			then
				state.Status = "disabled (set HopReportCredential to enable posting)"
				return 0
			end
			if not game:IsLoaded() or not Players.LocalPlayer then
				return 0
			end
			if (tick or os.clock)() < codec.retryAt then
				return 0
			end
			local found, sea = collect()
			local count = 0
			state.LastError = nil
			local types = {}
			for name in pairs(found) do
				types[#types + 1] = name
			end
			table.sort(types)
			local currentPlayers = #Players:GetPlayers()
			local maxPlayers = tonumber(Players.MaxPlayers) or 12
			if maxPlayers < 1 or maxPlayers > 100 then
				maxPlayers = 12
			end
			if currentPlayers > maxPlayers then
				currentPlayers = maxPlayers
			end
			for _, name in ipairs(types) do
				local payload = {
					jobid = game.JobId,
					placeid = tonumber(game.PlaceId),
					players = currentPlayers,
					maxplayers = maxPlayers,
				}
				if sea then
					payload.sea = sea
				end
				if name == "fullmoon" or name == "nearmoon" then
					payload.moon = name == "fullmoon" and "Full Moon" or "Near Moon"
					local ct = tonumber(lighting.ClockTime)
					if ct and ct >= 0 and ct < 24 then
						payload.clockTime = ct
						payload.isNight = ct >= 18 or ct < 6
					end
				end
				local data, err = codec.Request(env.HopApiBaseUrl, "POST", "/api/bloxfruit/" .. name, payload)
				if data then
					count = count + 1
				else
					state.LastError = err
					if codec.lastStatus == 401 or codec.lastStatus == 403 or codec.lastStatus == 429 then
						break
					end
				end
			end
			state.LastPosted = count
			state.Status = state.LastError or "ok"
			return count, state.LastError
		end
		task.spawn(function()
			local lastWarning
			while env.HopApiReporter == state do
				local ok, err = pcall(state.PostOnce)
				if not ok then
					state.LastError = tostring(err)
					state.Status = state.LastError
				end
				if state.LastError and state.LastError ~= lastWarning then
					warn("[Hop API post] " .. tostring(state.LastError))
				end
				lastWarning = state.LastError
				task.wait(30)
			end
		end)
	end
end

getgenv().Get6V3PvPActive = false
if getgenv().__Get6V3SeaCombat and getgenv().__Get6V3SeaCombat.Stop then
	pcall(getgenv().__Get6V3SeaCombat.Stop)
end
if getgenv().__Get6V3GhoulCombat then
	getgenv().__Get6V3GhoulCombat.Active = false
end
local __v3Run = {}
getgenv().Get6V3Run = __v3Run
local function V3RunAlive()
	return getgenv().Get6V3Run == __v3Run
end
do
	local env = getgenv()
	local version = 4
	local current = env.VapeHunterCapeController
	if not current or current.Version ~= version then
		if current then
			current.equipped = false
		end
		local state = { Version = version, equipped = false, nextInventory = 0, nextEquip = 0 }

		local bonuses = {
			["Pilot Helmet"] = 130,
			["Hunter Cape (Black)"] = 80,
			["Hunter Cape (Green)"] = 80,
			["Hunter Cape (Red)"] = 80,
			["Bandanna (Black)"] = 80,
			["Bandanna (Green)"] = 80,
			["Bandanna (Red)"] = 80,
			["Dojo Belt (Black)"] = 80,
			["Headband (Black)"] = 70,
			["Dojo Belt (Red)"] = 60,
			["Headband (Red)"] = 60,
			["Jaw Shield"] = 50,
			["Pretty Helmet"] = 50,
			["Shark Tooth Necklace"] = 50,
			["Tooth Necklace"] = 50,
			["Dino Hood"] = 50,
			["Easter Bunny Cape"] = 50,
			["Frosty Helmet"] = 50,
			["Dojo Belt (Purple)"] = 40,
			["Headband (Purple)"] = 40,
			["Ghoul Mask"] = 35,
			["Dojo Belt (Blue)"] = 30,
			["Headband (Blue)"] = 30,
			["Santa Hat"] = 30,
			["Kitsune Ribbon"] = 30,
			["Divine Cloak"] = 30,
			["Oni Helmet"] = 30,
			["Swan Glasses"] = 25,
			["Feathered Visage"] = 25,
			["Dojo Belt (Green)"] = 20,
			["Headband (Green)"] = 20,
			["Elf Hat"] = 20,
			["Peppermint Helmet"] = 20,
			["Pumpkin Mask"] = 20,
			["Red Ribbon"] = 20,
			["Cool Shades"] = 17.5,
			["Dojo Belt (Yellow)"] = 15,
			["Dojo Belt (Orange)"] = 15,
			["Headband (Yellow)"] = 15,
			["Headband (Orange)"] = 15,
			["Cupid's Top Hat"] = 14,
			["Romantic Bouquet"] = 14,
			["Dojo Belt (White)"] = 10,
			["Headband (White)"] = 10,
		}
		local names, allowed = {}, bonuses
		for name in pairs(bonuses) do
			table.insert(names, name)
		end
		table.sort(names, function(left, right)
			if bonuses[left] == bonuses[right] then
				local lh, rh = left:find("Hunter Cape", 1, true), right:find("Hunter Cape", 1, true)
				if (lh ~= nil) ~= (rh ~= nil) then
					return lh ~= nil
				end
				return left < right
			end
			return bonuses[left] > bonuses[right]
		end)
		state.Bonuses = bonuses
		local inventoryModule, keys, itemConfig
		env.VapeHunterCapeController = state
		env.VapeHunterTweenSpeed = function(fallback)
			return state.equipped and 325 or fallback
		end
		local function ownedCape(player)
			local storage = game:GetService("ReplicatedStorage")
			local service = storage:FindFirstChild("ItemReplicationService")
			local configModule = storage:FindFirstChild("ItemConfig")
			if not service or not configModule or not service:FindFirstChild("KEYS") then
				return nil
			end
			inventoryModule = inventoryModule or require(service)
			keys = keys or require(service.KEYS)
			itemConfig = itemConfig or require(configModule)
			if inventoryModule.IsInitialized == false then
				return nil
			end
			local ok, items = pcall(function()
				return inventoryModule:GetItems(keys.QUANTITY)
			end)
			if not ok or type(items) ~= "table" or next(items) == nil then
				local cache = inventoryModule._UserCache or inventoryModule.UserCache
				local user = cache and cache[player.UserId]
				if user then
					items = user:GetItems(keys.QUANTITY)
				end
			end
			if type(items) ~= "table" then
				return nil
			end
			local owned = {}
			for _, entry in pairs(items) do
				if entry.ItemId and (tonumber(entry.Value) or 0) > 0 then
					local valid, info = pcall(function()
						return itemConfig.match(entry.ItemId):unwrap()
					end)
					if valid and info then
						local index, display = info.Index or {}, info.Display or {}
						for _, label in pairs({ index.DebugLabel, index.StorageKey, display.Name }) do
							if type(label) == "string" then
								local name = label:gsub("%s*%[.-%]%s*$", "")
								if allowed[name] then
									owned[name] = entry
								end
							end
						end
					end
				end
			end
			for _, name in ipairs(names) do
				if owned[name] then
					return name, owned[name]
				end
			end
		end
		local function step()
			local player = game:GetService("Players").LocalPlayer
			local character = player and player.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			state.equipped = false
			if not humanoid or humanoid.Health <= 0 then
				return
			end
			local wornName
			for _, object in ipairs(character:GetChildren()) do
				if
					(allowed[object.Name] and not object:IsA("Tool"))
					or (object:IsA("StringValue") and allowed[object.Value])
				then
					local name = allowed[object.Name] and object.Name or object.Value
					if not wornName or bonuses[name] > bonuses[wornName] then
						wornName = name
					end
				end
			end
			local data = player:FindFirstChild("Data")
			local accessory = data and data:FindFirstChild("Accessory")
			if accessory and accessory:IsA("StringValue") and allowed[accessory.Value] then
				wornName = accessory.Value
			end

			local storage = game:GetService("ReplicatedStorage")
			local service = storage:FindFirstChild("ItemReplicationService")
			local configModule = storage:FindFirstChild("ItemConfig")
			if service and configModule and service:FindFirstChild("KEYS") then
				inventoryModule = inventoryModule or require(service)
				keys = keys or require(service.KEYS)
				itemConfig = itemConfig or require(configModule)
				if inventoryModule.IsInitialized ~= false then
					local cache = inventoryModule._UserCache or inventoryModule.UserCache
					local user = cache and cache[player.UserId]
					local equippedItems = user and user:GetItems(keys.IS_EQUIPPED)
						or inventoryModule:GetItems(keys.IS_EQUIPPED)
					for _, entry in pairs(equippedItems or {}) do
						if entry.Value == true then
							local valid, info = pcall(function()
								return itemConfig.match(entry.ItemId):unwrap()
							end)
							local name = valid and info and info.Index and info.Index.StorageKey
							if name and allowed[name] and (not wornName or bonuses[name] > bonuses[wornName]) then
								wornName = name
							end
						end
					end
				end
			end
			state.equipped = wornName ~= nil
			state.Accessory = wornName
			state.MovementBonus = wornName and bonuses[wornName] or 0
			state.LastError = nil
			if os.clock() < state.nextEquip then
				return
			end
			local backpack = player:FindFirstChild("Backpack")
			for _, name in ipairs(names) do
				local tool = (backpack and backpack:FindFirstChild(name)) or character:FindFirstChild(name)
				if tool and tool:IsA("Tool") and (not wornName or bonuses[name] > bonuses[wornName]) then
					state.nextEquip = os.clock() + 3
					humanoid:EquipTool(tool)
					return
				end
			end
			if os.clock() < state.nextInventory then
				return
			end
			state.nextInventory = os.clock() + 5
			local name, entry = ownedCape(player)
			if env.VapeHunterCapeController ~= state or player.Character ~= character then
				return
			end
			state.OwnedCape = name
			if not name or (wornName and bonuses[name] <= bonuses[wornName]) then
				return
			end
			local remotes = game:GetService("ReplicatedStorage"):FindFirstChild("Remotes")
			local remote = remotes and remotes:FindFirstChild("CommF_")
			if not remote then
				return
			end
			state.nextEquip = os.clock() + 3
			local uid = entry and entry.NetworkedUID
			state.OwnedUID = uid
			state.LastEquipResult = remote:InvokeServer("LoadItem", uid or name)
		end
		task.spawn(function()
			local identity = setthreadidentity or setidentity or set_thread_identity
			if identity then
				pcall(identity, 2)
			end
			while env.VapeHunterCapeController == state do
				local ok, err = pcall(step)
				if not ok then
					state.equipped = false
					state.LastError = tostring(err)
				end
				task.wait(1)
			end
		end)
	end
end

do
	getgenv().Kurinian = getgenv().Kurinian or {}
	local config = getgenv().Kurinian
	local configId = tostring(getgenv().Get6V3ConfigId or config.ConfigId or ""):match("^%s*(.-)%s*$")
	if configId ~= "" then
		local player = game:GetService("Players").LocalPlayer
		local httpService = game:GetService("HttpService")
		local base = tostring(getgenv().Get6V3ApiBase or "https://kurinian-hub.xyz"):gsub("/+$", "")
		local url = base
			.. "/api/get6v3?configId="
			.. httpService:UrlEncode(configId)
			.. "&username="
			.. httpService:UrlEncode(player.Name)
		local requestFn = (syn and syn.request) or http_request or request or (http and http.request)
		local webConfig, failure = nil, "Cannot read Get6V3 config"
		for attempt = 1, 3 do
			local permanentFailure = false
			local ok, err = pcall(function()
				local body
				if requestFn then
					local response =
						requestFn({ Url = url, Method = "GET", Headers = { ["Cache-Control"] = "no-cache" } })
					local code = tonumber(response.StatusCode or response.status or 0) or 0
					permanentFailure = code >= 400 and code < 500
					body = response.Body or response.body
					if code < 200 or code >= 300 then
						local parsed = httpService:JSONDecode(body or "{}")
						error(parsed.error or ("HTTP " .. tostring(code)))
					end
				else
					body = (function(g, u, ...)
						local e = getgenv and getgenv() or _G
						local f = e.http_request
							or http_request
							or e.request
							or request
							or (http and http.request)
							or (syn and syn.request)
						if f then
							local r = f({ Url = u, Method = string.char(71, 69, 84) })
							local b = r and r.Body
							assert(type(b) == type(u))
							local c = tonumber(r.StatusCode)
							assert(not c or (c >= 200 and c < 300), r.StatusMessage or tostring(c))
							return b
						end
						return g[string.char(72, 116, 116, 112, 71, 101, 116)](g, u, ...)
					end)(game, url)
				end
				local data = httpService:JSONDecode(body)
				assert(data.success and type(data.config) == "table", data.error or "Invalid Get6V3 config")
				local account = data.config
				assert(
					string.lower(tostring(account.username)) == string.lower(player.Name),
					"Config belongs to another account"
				)
				assert(type(account.races) == "table" and #account.races > 0, "No races assigned to this account")
				local allowed = {
					Human = true,
					Mink = true,
					Fishman = true,
					Skypiea = true,
					Ghoul = true,
					Cyborg = true,
					Draco = true,
				}
				for _, race in ipairs(account.races) do
					assert(allowed[race], "Unsupported race: " .. tostring(race))
				end
				webConfig = account
			end)
			if ok and webConfig then
				break
			end
			failure = tostring(err)
			if permanentFailure then
				break
			end
			if attempt < 3 then
				task.wait(1)
			end
		end
		if not webConfig then
			warn("[Get6V3] " .. failure .. " | Stopped; no fallback to another account's races")
			return
		end
		config.ConfigId = configId
		config.RaceList = webConfig.races
		config.FPS = tonumber(webConfig.fps) or 15
		config.Chest = config.Chest or {}
		config.Chest.Collect = tonumber(webConfig.chestCollect) or 55
		config.Chest.Hop = webConfig.chestHop == true
		warn("[Get6V3] " .. player.Name .. " | " .. configId .. " | " .. table.concat(config.RaceList, ", "))
	end
	config.FPS = tonumber(config.FPS) or 15
	config.Chest = config.Chest or { Collect = 55, Hop = true }
	config.RaceList = config.RaceList or { "Human", "Mink", "Fishman", "Skypiea", "Ghoul", "Cyborg", "Draco" }
end

local MAX_CHESTS_PER_SERVER = getgenv().Kurinian["Chest"]["Collect"] or 55

while
	not game.Players.LocalPlayer.Character or not game.Players.LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
do
	game:GetService("ReplicatedStorage")
		:WaitForChild("Remotes")
		:WaitForChild("CommF_")
		:InvokeServer("SetTeam", "Pirates")
	task.wait(1)
end

local placeIdd = game.PlaceId
local worldMap = {
	[2753915549] = "World1",
	[85211729168715] = "World1",
	[4442272183] = "World2",
	[79091703265657] = "World2",
	[7449423635] = "World3",
	[100117331123089] = "World3",
}
local World2 = false

Services = setmetatable({}, {
	__index = function(self, name)
		local s, c = pcall(function()
			local service = game:GetService(name)
			return type(cloneref) == "function" and cloneref(service) or service
		end)
		if s then
			rawset(self, name, c)
			return c
		else
			error("Invalid Roblox Service: " .. tostring(name))
		end
	end,
})

local CG = getgenv().Kurinian
local RaceFlow = {
	Owned = {},
	Levels = {},
	Locked = nil,
	Phase = "Loading",
	TargetBeli = 0,
	TargetFragments = 0,
	FragmentReason = nil,
	LastTitles = -math.huge,
	NextRoll = 0,
	Complete = false,
	Errors = 0,
}

function RaceFlow.Normalize(value)
	local aliases = {
		human = "Human",
		mink = "Mink",
		rabbit = "Mink",
		fishman = "Fishman",
		shark = "Fishman",
		skypiea = "Skypiea",
		angel = "Skypiea",
		ghoul = "Ghoul",
		cyborg = "Cyborg",
		draco = "Draco",
	}
	return aliases[tostring(value):lower():gsub("%s+", "")]
end

do
	local normalized, seen = {}, {}
	for _, value in ipairs(CG.RaceList) do
		local race = RaceFlow.Normalize(value)
		if race and not seen[race] then
			seen[race] = true
			table.insert(normalized, race)
		end
	end
	CG.RaceList = normalized
end
getgenv().Get6V3Progress = RaceFlow

local RS = Services.ReplicatedStorage
local TS = Services.TweenService
local RunService = Services.RunService
local CollectionService = Services.CollectionService
local VIM = Services.VirtualInputManager
local LP = Services.Players.LocalPlayer
GatCanChuaNguoiDep = RS.Remotes.CommF_:InvokeServer("CheckTempleDoor")
AiChoMaDiGatCan = RS.Remotes.CommF_:InvokeServer("RaceV4Progress", "Check") == 4

local Root = LP.Character.HumanoidRootPart
local cyborgFile = LP.Name .. "_cyborg.txt"

LP.CharacterAdded:Connect(function(char)
	char:WaitForChild("HumanoidRootPart")
	Root = char.HumanoidRootPart
end)

if LP then
	Character = LP.Character
	Humanoid = Character:FindFirstChildWhichIsA("Humanoid") or Character:WaitForChild("Humanoid")
	HumanoidRootPart = Character:FindFirstChild("HumanoidRootPart") or Character:WaitForChild("HumanoidRootPart")
end

isHopping = false
local TweenInstance = nil

local CURSED_GATE = Vector3.new(-6496.89795, 89.0350037, -116.509003)
local CURSED_EXIT = Vector3.new(924.639771, 125.397652, 32844.3906)
local CURSED_INSIDE_R = 3000
local CURSED_CROSS_D = 8000
local CursedWaitSince = nil
local shouldTween = false
local block = nil
do
	local env = getgenv()
	if env.__Get6V3TeleportFailure then
		pcall(function()
			env.__Get6V3TeleportFailure:Disconnect()
		end)
	end
	env.__Get6V3TeleportFailure = LP.OnTeleport:Connect(function(state)
		if not V3RunAlive() or state ~= Enum.TeleportState.Failed then
			return
		end
		RaceFlow.HopUntil = nil
		warn("[Race Hop] Browser teleport failed")
	end)
end

spawn(function()
	while V3RunAlive() and not getgenv().StopV3 do
		task.wait(1)
		pcall(function()
			if not LP.Character:FindFirstChild("HasBuso") then
				RS.Remotes.CommF_:InvokeServer("Buso")
			end
		end)
	end
end)

getgenv().StopV3 = false
getgenv().KilledBosses = {}
local Character = LP.Character
repeat
	task.wait(2)
until Character
	and Character:FindFirstChild("HumanoidRootPart")
	and Character:FindFirstChildWhichIsA("Humanoid")
	and Character:IsDescendantOf(workspace.Characters)
local CoreGui = game:GetService("CoreGui")

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
LocalPlayer = game.Players.LocalPlayer
localPlayer = Players.LocalPlayer

local currentStatus = "Loading..."
local function SetText(newText)
	currentStatus = tostring(newText or "")
	if getgenv().Get6V3Progress then
		getgenv().Get6V3Progress.Status = currentStatus
	end
end
getgenv().SetText = SetText
_G.SetText = SetText
task.spawn(function()
	local env = getgenv()
	if type(env.__Get6V3UICleanup) == "function" then
		pcall(env.__Get6V3UICleanup)
	end
	local animations = true
	local blurSize = 10
	local tweenService = game:GetService("TweenService")
	local lighting = game:GetService("Lighting")
	local activeTweens, ambientTweens = {}, {}
	local function animate(object, properties, duration, easing)
		if activeTweens[object] then
			activeTweens[object]:Cancel()
			activeTweens[object] = nil
		end
		if not animations then
			for key, value in pairs(properties) do
				object[key] = value
			end
			return
		end
		local tween = tweenService:Create(
			object,
			TweenInfo.new(duration or 0.25, easing or Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
			properties
		)
		activeTweens[object] = tween
		tween:Play()
	end
	local function ambient(object, properties, duration)
		if not animations then
			return
		end
		local tween = tweenService:Create(
			object,
			TweenInfo.new(duration, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			properties
		)
		table.insert(ambientTweens, tween)
		tween:Play()
	end
	local parent = (gethui and gethui()) or LP:WaitForChild("PlayerGui")
	for _, name in ipairs({ "KaitunV4_TestUI", "KaitunRaceUI", "RaceAscensionUI" }) do
		local old = parent:FindFirstChild(name)
		if old then
			old:Destroy()
		end
	end
	local connections = {}
	local function connect(signal, callback)
		table.insert(connections, signal:Connect(callback))
	end
	local function make(class, properties, owner)
		local object = Instance.new(class)
		for key, value in pairs(properties) do
			object[key] = value
		end
		object.Parent = owner
		return object
	end
	local function rgb(r, g, b)
		return Color3.fromRGB(r, g, b)
	end
	local color = {
		Base = rgb(235, 241, 250),
		Card = rgb(252, 253, 255),
		Line = rgb(181, 194, 212),
		Text = rgb(25, 39, 63),
		Muted = rgb(90, 108, 135),
		Accent = rgb(0, 126, 117),
		Amber = rgb(160, 99, 12),
		Red = rgb(190, 46, 73),
	}
	local function round(owner, radius)
		make("UICorner", { CornerRadius = UDim.new(0, radius or 12) }, owner)
	end
	local function frame(name, owner, x, y, w, h, fill, radius)
		local object = make((name == "Expanded" or name == "Compact") and "CanvasGroup" or "Frame", {
			Name = name,
			Position = UDim2.fromOffset(x, y),
			Size = UDim2.fromOffset(w, h),
			BackgroundColor3 = fill or color.Card,
			BorderSizePixel = 0,
			BackgroundTransparency = name == "Dashboard" and 0.2 or (w > 30 and h > 26 and 0.38 or 0.1),
		}, owner)
		round(object, math.min(radius or 16, h * 0.5))
		if w > 30 and h > 26 then
			local edge = make(
				"UIStroke",
				{ Name = "Edge", Color = rgb(255, 255, 255), Thickness = 1, Transparency = 0.25 },
				object
			)
			make("UIGradient", {
				Rotation = 115,
				Color = ColorSequence.new(rgb(255, 255, 255), rgb(192, 222, 248)),
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.05),
					NumberSequenceKeypoint.new(0.5, 0.7),
					NumberSequenceKeypoint.new(1, 0.15),
				}),
			}, edge)
			make("UIGradient", {
				Name = "SurfaceTint",
				Rotation = 110,
				Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, rgb(255, 255, 255)),
					ColorSequenceKeypoint.new(0.48, rgb(228, 239, 255)),
					ColorSequenceKeypoint.new(1, rgb(231, 226, 250)),
				}),
			}, object)
		end
		return object
	end
	local function label(name, owner, value, x, y, w, h, size, tint, bold)
		return make("TextLabel", {
			Name = name,
			Text = value,
			Position = UDim2.fromOffset(x, y),
			Size = UDim2.fromOffset(w, h),
			BackgroundTransparency = 1,
			TextColor3 = tint or color.Text,
			TextSize = size or 13,
			Font = bold and Enum.Font.GothamBold or Enum.Font.GothamMedium,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
		}, owner)
	end
	local function button(name, owner, value, x, y, w, h, fill, tint)
		local object = make("TextButton", {
			Name = name,
			Text = value,
			Position = UDim2.fromOffset(x, y),
			Size = UDim2.fromOffset(w, h),
			BackgroundColor3 = fill,
			BorderSizePixel = 0,
			TextColor3 = tint,
			BackgroundTransparency = 0.35,
			Font = Enum.Font.GothamBold,
			TextSize = 12,
			AutoButtonColor = false,
		}, owner)
		round(object, 9)
		local motion = make("UIScale", { Scale = 1 }, object)
		make("UIStroke", { Color = rgb(255, 255, 255), Transparency = 0.3, Thickness = 1 }, object)
		connect(object.MouseEnter, function()
			animate(object, { BackgroundTransparency = 0.1 }, 0.16)
		end)
		connect(object.MouseLeave, function()
			animate(object, { BackgroundTransparency = 0.35 }, 0.22)
		end)
		connect(object.MouseButton1Down, function()
			animate(object, { BackgroundTransparency = 0.02 }, 0.08)
			animate(motion, { Scale = 0.95 }, 0.1)
		end)
		connect(object.MouseButton1Up, function()
			animate(object, { BackgroundTransparency = 0.18 }, 0.2)
			animate(motion, { Scale = 1 }, 0.28, Enum.EasingStyle.Back)
		end)
		connect(object.MouseLeave, function()
			animate(motion, { Scale = 1 }, 0.2)
		end)
		return object
	end
	local function number(value)
		value = tonumber(value) or 0
		if value >= 1000000 then
			return string.format("%.2fM", value / 1000000)
		end
		if value >= 1000 then
			return string.format("%.1fK", value / 1000)
		end
		return tostring(math.floor(value))
	end
	local gui = make("ScreenGui", {
		Name = "RaceAscensionUI",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 80,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, parent)
	local shadows = {}
	for index = 1, 2 do
		local shadow = make("Frame", {
			Name = "Shadow" .. index,
			BackgroundColor3 = rgb(10, 26, 52),
			BackgroundTransparency = 0.94 - index * 0.02,
			BorderSizePixel = 0,
		}, gui)
		round(shadow, 27)
		table.insert(shadows, shadow)
	end
	local panel = frame("Dashboard", gui, 20, 90, 548, 402, color.Base, 24)
	panel.Active = true
	local topGlow = make("Frame", {
		Name = "RimLight",
		Position = UDim2.new(0, 18, 0, 1),
		Size = UDim2.new(1, -36, 0, 2),
		BackgroundColor3 = rgb(255, 255, 255),
		BackgroundTransparency = 0.12,
		BorderSizePixel = 0,
	}, panel)
	round(topGlow, 1)
	local rim = make("UIGradient", {
		Rotation = 0,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.5, 0),
			NumberSequenceKeypoint.new(1, 1),
		}),
	}, topGlow)
	ambient(rim, { Offset = Vector2.new(0.45, 0) }, 3.8)
	local scale = make("UIScale", { Scale = 1 }, panel)
	local expanded = frame("Expanded", panel, 0, 0, 548, 402, color.Base, 18)
	expanded.BackgroundTransparency, expanded.GroupTransparency = 1, 1
	local reveal = make("UIScale", { Scale = animations and 0.97 or 1 }, expanded)
	local header = frame("Header", expanded, 0, 0, 548, 76, color.Base, 18)
	header.BackgroundTransparency = 1
	header.Active = true
	local logo = frame("Logo", header, 20, 20, 38, 38, rgb(212, 245, 243), 13)
	local monogram = label("Monogram", logo, "K", 0, 0, 38, 38, 21, color.Accent, true)
	monogram.TextXAlignment = Enum.TextXAlignment.Center
	label("Brand", header, "VAPE HUB  /  RACE JOURNEY", 70, 17, 260, 18, 10, color.Muted, true)
	label("Title", header, "Race Ascension", 70, 36, 275, 26, 23, color.Text, true)
	local live = frame("LivePill", header, 374, 24, 110, 28, rgb(213, 245, 233), 14)
	local liveText = label("LiveText", live, "RUNNING", 0, 0, 110, 28, 10, color.Accent, true)
	liveText.TextXAlignment = Enum.TextXAlignment.Center
	local liveDot = frame("Pulse", live, 10, 11, 6, 6, color.Accent, 3)
	ambient(liveDot, { BackgroundTransparency = 0.65 }, 1.25)
	local minimize = button("Minimize", header, "−", 496, 23, 32, 30, color.Card, color.Muted)
	minimize.TextSize = 22
	local raceCard = frame("RaceMetric", expanded, 20, 82, 184, 66, color.Card, 11)
	label("Caption", raceCard, "CURRENT RACE", 12, 9, 158, 16, 9, color.Muted, true)
	local raceName = label("Value", raceCard, "Loading", 12, 28, 158, 28, 21, color.Text, true)
	local beliCard = frame("BeliMetric", expanded, 214, 82, 152, 66, color.Card, 11)
	label("Caption", beliCard, "BELI", 12, 9, 128, 16, 9, color.Muted, true)
	local beliValue = label("Value", beliCard, "—", 12, 28, 128, 28, 21, color.Text, true)
	local fragCard = frame("FragmentMetric", expanded, 376, 82, 152, 66, color.Card, 11)
	label("Caption", fragCard, "FRAGMENTS", 12, 9, 128, 16, 9, color.Muted, true)
	local fragValue = label("Value", fragCard, "—", 12, 28, 128, 28, 21, color.Text, true)
	local taskCard = frame("ActiveTask", expanded, 20, 160, 268, 178, color.Card, 12)
	label("Caption", taskCard, "IN PROGRESS", 14, 10, 240, 18, 9, color.Muted, true)
	local phase = label("Phase", taskCard, "Preparing", 14, 34, 240, 26, 18, color.Text, true)
	local stages = {}
	for index = 1, 3 do
		local mark = frame("Stage" .. index, taskCard, 14 + (index - 1) * 80, 73, 66, 25, rgb(224, 233, 247), 9)
		local text = label("Label", mark, "V" .. index, 0, 0, 66, 25, 11, color.Muted, true)
		text.TextXAlignment = Enum.TextXAlignment.Center
		stages[index] = { Frame = mark, Text = text }
	end
	local status = label("Status", taskCard, "Reading player data…", 14, 110, 240, 52, 12, color.Muted, false)
	status.TextWrapped, status.TextTruncate = true, Enum.TextTruncate.None
	status.TextYAlignment = Enum.TextYAlignment.Top
	local detail = label("TaskDetail", taskCard, "", 14, 147, 240, 18, 10, color.Accent, true)
	local queueCard = frame("RaceQueue", expanded, 300, 160, 228, 178, color.Card, 12)
	local queueHeader = label("Caption", queueCard, "RACE ROUTE", 12, 9, 204, 18, 9, color.Muted, true)
	local queue = make("ScrollingFrame", {
		Name = "Rows",
		Position = UDim2.fromOffset(8, 33),
		Size = UDim2.fromOffset(212, 137),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 2,
		ScrollBarImageColor3 = color.Line,
		CanvasSize = UDim2.fromOffset(0, #CG.RaceList == 1 and 84 or #CG.RaceList * 19),
		ScrollingDirection = Enum.ScrollingDirection.Y,
	}, queueCard)
	local rows = {}
	for index, race in ipairs(CG.RaceList) do
		local row = frame(race, queue, 0, (index - 1) * 19, 204, 18, color.Card, 4)
		local dot = frame("Indicator", row, 4, 6, 5, 5, color.Line, 3)
		local name = label("Race", row, race, 17, 0, 109, 18, 11, color.Muted, false)
		local badge = label("State", row, "QUEUED", 121, 0, 77, 18, 8, color.Muted, true)
		badge.TextXAlignment = Enum.TextXAlignment.Right
		rows[race] = { Frame = row, Dot = dot, Name = name, Badge = badge }
	end
	local progressText = label("Progress", expanded, "0 / 7 COMPLETED", 20, 348, 270, 18, 10, color.Muted, true)
	local runtime = label("Runtime", expanded, "00:00:00", 300, 348, 228, 18, 10, color.Muted, false)
	runtime.TextXAlignment = Enum.TextXAlignment.Right
	local track = frame("ProgressTrack", expanded, 20, 375, 344, 4, color.Line, 2)
	local fill = frame("ProgressFill", track, 0, 0, 0, 4, color.Accent, 2)
	local stop = button("Stop", expanded, "Stop session", 382, 361, 146, 27, rgb(255, 218, 225), color.Red)
	local compact = frame("Compact", panel, 0, 0, 246, 52, color.Base, 16)
	compact.BackgroundTransparency = 1
	compact.Visible = false
	local compactText = label("Status", compact, "Race Ascension", 15, 9, 186, 18, 12, color.Text, true)
	local compactHint = label("Progress", compact, "Preparing…", 15, 29, 186, 14, 9, color.Accent, false)
	local expand = button("Expand", compact, "+", 207, 11, 28, 29, color.Card, color.Accent)
	expand.TextSize = 20
	local blur
	pcall(function()
		for _, name in ipairs({ "Get6V3InterfaceBlur", "Get6V3LiquidGlassBlur" }) do
			local old = lighting:FindFirstChild(name)
			if old then
				old:Destroy()
			end
		end
		blur = make("BlurEffect", { Name = "Get6V3InterfaceBlur", Size = 0, Enabled = true }, lighting)
	end)
	local disposed = false
	local cleanup
	cleanup = function()
		if disposed then
			return
		end
		disposed = true
		for _, connection in ipairs(connections) do
			connection:Disconnect()
		end
		for _, tween in pairs(activeTweens) do
			tween:Cancel()
		end
		for _, tween in ipairs(ambientTweens) do
			tween:Cancel()
		end
		if blur then
			blur:Destroy()
		end
		gui:Destroy()
		if env.__Get6V3UICleanup == cleanup then
			env.__Get6V3UICleanup = nil
		end
	end
	env.__Get6V3UICleanup = cleanup
	local minimized, moved, position, lastViewport = false, false, nil, nil
	local function layout(transition)
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local viewport = camera.ViewportSize
		local portrait = viewport.X < 520 and viewport.Y > viewport.X
		local fullWidth, fullHeight = portrait and 348 or 548, portrait and 600 or 402
		local width, height = minimized and 246 or fullWidth, minimized and 52 or fullHeight
		expanded.Size = UDim2.fromOffset(fullWidth, fullHeight)
		header.Size = UDim2.fromOffset(fullWidth, 76)
		minimize.Position = UDim2.fromOffset(fullWidth - 52, 23)
		live.Visible = not portrait
		header:FindFirstChild("Brand").Size = UDim2.fromOffset(portrait and 210 or 260, 18)
		header:FindFirstChild("Brand").TextSize = portrait and 8 or 10
		header:FindFirstChild("Title").Size = UDim2.fromOffset(portrait and 220 or 275, 26)
		header:FindFirstChild("Title").TextSize = portrait and 19 or 22
		local metricWidth = portrait and 100 or 152
		raceCard.Position = UDim2.fromOffset(portrait and 16 or 20, 82)
		raceCard.Size = UDim2.fromOffset(portrait and 100 or 184, 66)
		raceCard:FindFirstChild("Caption").Text = portrait and "RACE" or "CURRENT RACE"
		raceCard:FindFirstChild("Caption").Size = UDim2.fromOffset(portrait and 76 or 158, 16)
		raceName.Size = UDim2.fromOffset(portrait and 76 or 158, 28)
		raceName.TextSize = portrait and 17 or 21
		beliCard.Position = UDim2.fromOffset(portrait and 124 or 214, 82)
		fragCard.Position = UDim2.fromOffset(portrait and 232 or 376, 82)
		beliCard.Size, fragCard.Size = UDim2.fromOffset(metricWidth, 66), UDim2.fromOffset(metricWidth, 66)
		for _, metric in ipairs({ beliCard, fragCard }) do
			metric:FindFirstChild("Caption").Size = UDim2.fromOffset(metricWidth - 24, 16)
			metric:FindFirstChild("Value").Size = UDim2.fromOffset(metricWidth - 24, 28)
		end
		taskCard.Position = UDim2.fromOffset(portrait and 16 or 20, 160)
		taskCard.Size = UDim2.fromOffset(portrait and 316 or 268, 178)
		phase.Size = UDim2.fromOffset(portrait and 288 or 240, 26)
		status.Size = UDim2.fromOffset(portrait and 288 or 240, 52)
		detail.Size = UDim2.fromOffset(portrait and 288 or 240, 18)
		for index, stage in ipairs(stages) do
			stage.Frame.Position = UDim2.fromOffset(14 + (index - 1) * (portrait and 100 or 80), 73)
			stage.Frame.Size = UDim2.fromOffset(portrait and 88 or 66, 25)
			stage.Text.Size = stage.Frame.Size
		end
		queueCard.Position = UDim2.fromOffset(portrait and 16 or 300, portrait and 350 or 160)
		queueCard.Size = UDim2.fromOffset(portrait and 316 or 228, 178)
		queue.Size = UDim2.fromOffset(portrait and 300 or 212, 137)
		for _, row in pairs(rows) do
			local single = #CG.RaceList == 1
			row.Frame.Size = UDim2.fromOffset(portrait and 292 or 204, single and 84 or 18)
			row.Dot.Position = UDim2.fromOffset(single and 10 or 4, single and 25 or 6)
			row.Name.Position = UDim2.fromOffset(single and 26 or 17, single and 10 or 0)
			row.Name.Size =
				UDim2.fromOffset(single and (portrait and 252 or 168) or (portrait and 180 or 109), single and 32 or 18)
			row.Name.TextSize = single and 24 or 11
			row.Badge.Position = UDim2.fromOffset(single and 26 or (portrait and 209 or 121), single and 48 or 0)
			row.Badge.Size = UDim2.fromOffset(single and 164 or 77, single and 22 or 18)
			row.Badge.TextSize = single and 11 or 8
			row.Badge.TextXAlignment = single and Enum.TextXAlignment.Left or Enum.TextXAlignment.Right
		end
		progressText.Position = UDim2.fromOffset(portrait and 16 or 20, portrait and 539 or 348)
		progressText.Size = UDim2.fromOffset(portrait and 210 or 270, 18)
		runtime.Position = UDim2.fromOffset(portrait and 236 or 300, portrait and 539 or 348)
		runtime.Size = UDim2.fromOffset(portrait and 96 or 228, 18)
		track.Position = UDim2.fromOffset(portrait and 16 or 20, portrait and 577 or 375)
		track.Size = UDim2.fromOffset(portrait and 188 or 344, 4)
		stop.Position = UDim2.fromOffset(portrait and 218 or 382, portrait and 562 or 361)
		stop.Size = UDim2.fromOffset(portrait and 114 or 146, 27)
		scale.Scale = math.min(1, math.max(0.1, (viewport.X - 24) / width), math.max(0.1, (viewport.Y - 24) / height))
		local targetSize = UDim2.fromOffset(width, height)
		if transition == true then
			animate(panel, { Size = targetSize }, 0.26)
		else
			panel.Size = targetSize
		end
		if not position or (not moved and lastViewport ~= viewport) then
			position = Vector2.new(viewport.X - width * scale.Scale - 18, (viewport.Y - height * scale.Scale) * 0.5)
		end
		position = Vector2.new(
			math.clamp(position.X, 12, math.max(12, viewport.X - width * scale.Scale - 12)),
			math.clamp(position.Y, 12, math.max(12, viewport.Y - height * scale.Scale - 12))
		)
		local targetPosition = UDim2.fromOffset(position.X, position.Y)
		if transition == "drag" then
			animate(panel, { Position = targetPosition }, 0.09)
		else
			panel.Position = targetPosition
		end
		for index, shadow in ipairs(shadows) do
			local margin = index * 6
			shadow.Position = UDim2.fromOffset(position.X - margin, position.Y + 4 - margin)
			shadow.Size = UDim2.fromOffset(width * scale.Scale + margin * 2, height * scale.Scale + margin * 2)
		end
		lastViewport = viewport
	end
	local function setCompact(value)
		minimized = value
		expanded.Visible, compact.Visible = not value, value
		local target = value and compact or expanded
		target.GroupTransparency = animations and 1 or 0
		animate(target, { GroupTransparency = 0 }, 0.3)
		layout(true)
	end
	connect(minimize.Activated, function()
		setCompact(true)
	end)
	connect(expand.Activated, function()
		setCompact(false)
	end)
	connect(stop.Activated, function()
		getgenv().StopV3 = true
		_G.FarmV2 = false
		if RaceFlow.StopBoat then
			pcall(RaceFlow.StopBoat)
		end
		if RaceFlow.StopMovement then
			pcall(RaceFlow.StopMovement)
		end
		local sea = getgenv().__Get6V3SeaCombat
		if sea and sea.Stop then
			pcall(sea.Stop)
		end
		getgenv().Get6V3PvPActive = false
		local ghoul = getgenv().__Get6V3GhoulCombat
		if ghoul then
			ghoul.Active = false
		end
		getgenv().AimPos = nil
		stop.Text = "STOPPED"
	end)
	local input = game:GetService("UserInputService")
	local dragging, dragStart, panelStart, dragTouch
	local function beginDrag(event)
		if
			event.UserInputType == Enum.UserInputType.MouseButton1
			or event.UserInputType == Enum.UserInputType.Touch
		then
			layout()
			dragging, moved, dragStart, panelStart = true, true, event.Position, position
			dragTouch = event.UserInputType == Enum.UserInputType.Touch and event or nil
		end
	end
	header.Active, compact.Active = true, true
	connect(header.InputBegan, beginDrag)
	connect(compact.InputBegan, beginDrag)
	connect(input.InputEnded, function(event)
		if event == dragTouch or event.UserInputType == Enum.UserInputType.MouseButton1 then
			dragging = false
		end
	end)
	connect(input.InputChanged, function(event)
		if dragging and (event == dragTouch or event.UserInputType == Enum.UserInputType.MouseMovement) then
			local delta = event.Position - dragStart
			position = Vector2.new(panelStart.X + delta.X, panelStart.Y + delta.Y)
			layout("drag")
		end
	end)
	local started = os.clock()
	local lastBlur, lastProgress, lastCurrent, lastPhase = nil, nil, nil, nil
	local lastOwned, stageStates = {}, {}
	animate(expanded, { GroupTransparency = 0 }, 0.32)
	animate(reveal, { Scale = 1 }, 0.46, Enum.EasingStyle.Back)
	local uiOk, uiError = xpcall(function()
		while V3RunAlive() and gui.Parent and not disposed do
			layout()
			local data = LP:FindFirstChild("Data")
			local race = data and data:FindFirstChild("Race")
			local current = race and RaceFlow.Normalize(race.Value)
			local beli = data and data:FindFirstChild("Beli")
			local frags = data and data:FindFirstChild("Fragments")
			local stopped, completed = getgenv().StopV3, RaceFlow.Complete
			local level = current and (RaceFlow.Owned[current] and 3 or RaceFlow.Levels[current])
			local done = 0
			raceName.Text = current or "Loading"
			if current ~= lastCurrent then
				lastCurrent = current
				raceName.TextTransparency = animations and 0.6 or 0
				animate(raceName, { TextTransparency = 0 }, 0.25)
			end
			beliValue.Text, fragValue.Text = number(beli and beli.Value), number(frags and frags.Value)
			if RaceFlow.TargetBeli > 0 then
				beliValue.Text ..= " / " .. number(RaceFlow.TargetBeli)
				beliValue.TextSize = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize.X < 520 and 11
					or 14
			else
				beliValue.TextSize = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize.X < 520 and 18
					or 21
			end
			fragValue.TextSize = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize.X < 520 and 18 or 21
			if (RaceFlow.TargetFragments or 0) > 0 then
				fragValue.Text ..= " / " .. number(RaceFlow.TargetFragments)
				fragValue.TextSize = 12
			end
			liveText.Text = stopped and "STOPPED" or completed and "COMPLETED" or "RUNNING"
			liveText.TextColor3 = stopped and color.Red or color.Accent
			live.BackgroundColor3 = stopped and rgb(255, 218, 225) or rgb(213, 245, 233)
			phase.Text = stopped and "Automation stopped"
				or completed and "Route completed"
				or tostring(RaceFlow.Phase or "Preparing")
			if phase.Text ~= lastPhase then
				lastPhase = phase.Text
				phase.TextTransparency = animations and 0.5 or 0
				animate(phase, { TextTransparency = 0 }, 0.24)
			end
			status.Text = stopped and "Run the script again to start a new session."
				or tostring(currentStatus or "Reading player data…")
			if level == 1 and RaceFlow.HasFlower then
				local flowers = 0
				for index = 1, 3 do
					if RaceFlow.HasFlower(index) then
						flowers += 1
					end
				end
				detail.Text = "FLOWERS  " .. flowers .. " / 3"
				status.Size = UDim2.fromOffset(status.Size.X.Offset, 32)
			else
				detail.Text = ""
			end
			for index, stage in ipairs(stages) do
				local reached = level and level >= index
				if stageStates[index] ~= reached then
					stageStates[index] = reached
					animate(
						stage.Frame,
						{ BackgroundColor3 = reached and rgb(189, 238, 220) or rgb(224, 233, 247) },
						0.3
					)
					animate(stage.Text, { TextColor3 = reached and color.Accent or color.Muted }, 0.3)
				end
			end
			for name, row in pairs(rows) do
				local owned = RaceFlow.Owned[name] == true
				local active = not owned and (RaceFlow.Locked == name or RaceFlow.Acquiring == name)
				if owned then
					done += 1
				end
				local tint = owned and color.Accent or active and color.Amber or color.Muted
				row.Dot.BackgroundColor3 = owned and color.Accent or active and color.Amber or color.Line
				row.Name.TextColor3, row.Badge.TextColor3 = tint, tint
				row.Badge.Text = owned and "V3 DONE" or active and (stopped and "STOPPED" or "ACTIVE") or "QUEUED"
				if lastOwned[name] ~= owned then
					lastOwned[name] = owned
					if owned then
						row.Frame.BackgroundColor3 = rgb(180, 235, 211)
						animate(row.Frame, { BackgroundTransparency = 0.6 }, 0.5)
					end
				end
			end
			queueHeader.Text = #CG.RaceList == 1 and "YOUR TARGET" or "RACE ROUTE  /  " .. tostring(#CG.RaceList)
			progressText.Text = string.format("%d / %d COMPLETED", done, #CG.RaceList)
			local progress = #CG.RaceList > 0 and done / #CG.RaceList or 0
			if progress ~= lastProgress then
				lastProgress = progress
				animate(fill, { Size = UDim2.fromScale(progress, 1) }, 0.45)
			end
			compactText.Text = (current or "Race") .. "  /  " .. (level and "V" .. tostring(level) or "SYNCING")
			compactHint.Text = string.format("%d/%d done  ·  %s", done, #CG.RaceList, liveText.Text:lower())
			local seconds = math.floor(os.clock() - started)
			runtime.Text =
				string.format("%02d:%02d:%02d", math.floor(seconds / 3600), math.floor(seconds / 60) % 60, seconds % 60)
			local desiredBlur = (stopped or completed or minimized) and 0 or blurSize
			if blur and desiredBlur ~= lastBlur then
				lastBlur = desiredBlur
				animate(blur, { Size = desiredBlur }, 0.3)
			end
			task.wait(0.35)
		end
	end, function(e)
		return tostring(e)
	end)
	if not uiOk then
		env.Get6V3LastUIError = uiError
		warn("[Race UI] " .. uiError)
	end
	cleanup()
end)

if CG["BlackScreen"] then
	local BlankScreen = Instance.new("ScreenGui", LP.PlayerGui)
	BlankScreen.Name = "Blank"
	BlankScreen.ResetOnSpawn = false
	BlankScreen.DisplayOrder = -math.huge
	BlankScreen.IgnoreGuiInset = true
	local Black = Instance.new("Frame", BlankScreen)
	Black.Name = "BlackScreen"
	Black.Size = UDim2.new(1, 0, 1, 0)
	Black.BackgroundColor3 = Color3.new(0, 0, 0)
	Black.ZIndex = -math.huge
	local leftButton = Instance.new("TextButton", gethui())
	leftButton.Name = "LeftButton"
	leftButton.AnchorPoint = Vector2.new(0, 0.5)
	leftButton.Position = UDim2.new(0, 400, 0.7, 0)
	leftButton.Size = UDim2.new(0, 150, 0, 150)
	leftButton.Text = "Disable"
	leftButton.BackgroundColor3 = Color3.fromRGB(0, 255, 0)
	leftButton.TextSize = 32
	if Black.Visible then
		RunService:Set3dRenderingEnabled(false)
	end
	leftButton.MouseButton1Click:Connect(function()
		leftButton.Text = leftButton.Text == "Disable" and "Enable" or "Disable"
		RunService:Set3dRenderingEnabled(leftButton.Text == "Disable" and false or true)
		Black.Visible = not Black.Visible
	end)
end

ReplicatedStorage = RS
FastAttack = loadstring([[
local Funcs = {}
function GetAllBladeHits()
	local bladehits = {}
	for _, v in pairs(workspace.Enemies:GetChildren()) do
		if
			v:FindFirstChild("Humanoid")
			and v:FindFirstChild("HumanoidRootPart")
			and v.Humanoid.Health > 0
			and (v.HumanoidRootPart.Position - game.Players.LocalPlayer.Character.HumanoidRootPart.Position).Magnitude
				<= 65
		then
			table.insert(bladehits, v)
		end
	end
	return bladehits
end
function Getplayerhit()
	local bladehits = {}
	local chars = workspace:FindFirstChild("Characters")
	if not chars then
		return bladehits
	end
	for _, v in pairs(chars:GetChildren()) do
		if
			v.Name ~= game.Players.LocalPlayer.Name
			and v:FindFirstChild("Humanoid")
			and v:FindFirstChild("HumanoidRootPart")
			and v.Humanoid.Health > 0
			and (v.HumanoidRootPart.Position - game.Players.LocalPlayer.Character.HumanoidRootPart.Position).Magnitude
				<= 65
		then
			table.insert(bladehits, v)
		end
	end
	return bladehits
end
local Net = game:GetService("ReplicatedStorage").Modules.Net
local RegisterAttack = require(Net):RemoteEvent("RegisterAttack", true)
local RegisterHit = require(Net):RemoteEvent("RegisterHit", true)
function Funcs:Attack()
	local bladehits = {}
	for _, v in pairs(GetAllBladeHits()) do
		table.insert(bladehits, v)
	end
	for _, v in pairs(Getplayerhit()) do
		table.insert(bladehits, v)
	end
	if #bladehits == 0 then
		return
	end
	if #bladehits > 1 then
		self._hitCursor = ((self._hitCursor or 0) % #bladehits) + 1
		if self._hitCursor > 1 then
			local pEntry = bladehits[self._hitCursor]
			table.remove(bladehits, self._hitCursor)
			table.insert(bladehits, 1, pEntry)
		end
	end
	local args = { [1] = nil, [2] = {}, [3] = nil, [4] = "078da341" }
	for _, v in pairs(bladehits) do
		RegisterAttack:FireServer(0)
		if not args[1] then
			args[1] = v.Head
		end
		table.insert(args[2], { [1] = v, [2] = v.HumanoidRootPart })
	end
	RegisterHit:FireServer(unpack(args, 1, 4))
end
local attackRun = getgenv().Get6V3Run
task.spawn(function()
	while getgenv().Get6V3Run == attackRun and not getgenv().StopV3 and task.wait(0.05) do
		if _G.FastAttack == os.time() then
			pcall(function()
				Funcs:Attack()
			end)
		end
	end
end)
getgenv().Attack = function()
	pcall(function()
		_G.FastAttack = os.time()
	end)
end
]])

if type(FastAttack) == "function" then
	local ok, err = pcall(FastAttack)
	if not ok then
		warn("FastAttack: " .. tostring(err))
	end
else
	warn("FastAttack compile failed")
end

local npcAttack = { Target = nil, Status = "Idle", Sent = 0, Errors = 0, Error = nil }
getgenv().Get6V3NpcDebug = npcAttack
local function PvPCombatActive()
	local g = getgenv()
	if g.Get6V3PvPActive == true then
		return true
	end
	local combat = g.__Get6V3GhoulCombat
	return type(combat) == "table" and combat.Active == true
end
local function NPCBladeHits()
	local char = LP.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not root or not hum or hum.Health <= 0 or not char:FindFirstChildOfClass("Tool") then
		return {}
	end
	local folder = workspace:FindFirstChild("Enemies")
	if not folder then
		return {}
	end
	local hits = {}
	for _, v in ipairs(folder:GetChildren()) do
		local eHum = v:FindFirstChildOfClass("Humanoid")
		local eRoot = v:FindFirstChild("HumanoidRootPart")
		if eHum and eHum.Health > 0 and eRoot and (eRoot.Position - root.Position).Magnitude <= 65 then
			if npcAttack.Target and v.Name == npcAttack.Target then
				table.insert(hits, 1, { v, eRoot })
			else
				hits[#hits + 1] = { v, eRoot }
			end
			if #hits >= 4 then
				break
			end
		end
	end
	return hits
end
local function SendNPCHits(hits)
	local modules = RS:FindFirstChild("Modules")
	local net = modules and modules:FindFirstChild("Net")
	local registerAttack = net and net:FindFirstChild("RE/RegisterAttack")
	local registerHit = net and net:FindFirstChild("RE/RegisterHit")
	if not registerAttack or not registerHit then
		npcAttack.Status = "Waiting for original NPC attack remotes"
		return
	end
	if #hits > 1 then
		npcAttack._hitCursor = ((npcAttack._hitCursor or 0) % #hits) + 1
		if npcAttack._hitCursor > 1 then
			local pEntry = hits[npcAttack._hitCursor]
			table.remove(hits, npcAttack._hitCursor)
			table.insert(hits, 1, pEntry)
		end
	end
	local first = hits[1][1]:FindFirstChild("Head") or hits[1][2]
	local pullLeverHits = {}
	for _, hit in ipairs(hits) do
		table.insert(pullLeverHits, hit)
		table.insert(pullLeverHits, hit[1])
		registerAttack:FireServer(0)
	end
	registerHit:FireServer(first, pullLeverHits, nil, "078da341")
	pcall(function()
		game:GetService("VirtualUser"):ClickButton1(Vector2.new())
	end)
	npcAttack.Status = "NPC fast attack"
	npcAttack.Sent += 1
end

task.spawn(function()
	while V3RunAlive() and not getgenv().StopV3 and not RaceFlow.Complete do
		task.wait(0.15)
		if not PvPCombatActive() and not (getgenv().__Get6V3SeaCombat and getgenv().__Get6V3SeaCombat.Active) then
			local ok, err = pcall(function()
				local hits = NPCBladeHits()
				if #hits > 0 and os.clock() >= (getgenv().VapeNextAttackPacket or 0) then
					getgenv().VapeNextAttackPacket = os.clock() + 0.15
					SendNPCHits(hits)
				end
			end)
			if not ok then
				npcAttack.Errors += 1
				npcAttack.Error = tostring(err)
				npcAttack.Status = "Retrying NPC attack after error"
			end
		else
			npcAttack.Status = "Paused for player combat"
		end
	end
end)
local function BeginNPCCombat(target)
	getgenv().Get6V3PvPActive = false
	local combat = getgenv().__Get6V3GhoulCombat
	if combat then
		combat.Active = false
		combat.Aim = nil
	end
	npcAttack.Target = target and target.Name

	_G.SHOULDSPAMSKILLS = false
	getgenv().AimPos = nil
	getgenv().LatestPredictedPos = nil
end
local function PlayerNormalClick()
	local now = tick()
	if now < (getgenv().Get6V3NextM1 or 0) then
		return
	end
	getgenv().Get6V3NextM1 = now + 0.3
	local tool = LP.Character and LP.Character:FindFirstChildOfClass("Tool")
	if not tool or (tool.ToolTip ~= "Melee" and tool.ToolTip ~= "Sword") then
		return
	end
	pcall(function()
		local user = game:GetService("VirtualUser")
		user:CaptureController()
		user:ClickButton1(Vector2.new(851, 158), workspace.CurrentCamera.CFrame)
	end)
end
local function CheckSea(v)
	local world = worldMap[game.PlaceId]
	if world then
		return world == "World" .. tostring(v)
	end
	return tonumber(tostring(workspace:GetAttribute("MAP") or ""):match("%d+")) == v
end

local function CheckTool(v)
	return (LP.Backpack:FindFirstChild(v) or (LP.Character and LP.Character:FindFirstChild(v))) and true or false
end
local function GetBP(v)
	return LP.Backpack:FindFirstChild(v) or (LP.Character and LP.Character:FindFirstChild(v))
end
local function EquipByTip(toolTip)
	if not LP.Character then
		return
	end
	local equipped = LP.Character:FindFirstChildOfClass("Tool")
	if equipped and equipped.ToolTip == toolTip then
		return equipped
	end
	for _, tool in pairs(LP.Backpack:GetChildren()) do
		if tool:IsA("Tool") and tool.ToolTip == toolTip then
			LP.Character:FindFirstChildOfClass("Humanoid"):EquipTool(tool)
			return tool
		end
	end
	return nil
end
local function GetConnectionEnemies(a)
	for _, v in pairs(RS:GetChildren()) do
		if
			v:IsA("Model")
			and ((typeof(a) == "table" and table.find(a, v.Name)) or v.Name == a)
			and v:FindFirstChild("Humanoid")
			and v.Humanoid.Health > 0
		then
			return v
		end
	end
	for _, v in pairs(workspace.Enemies:GetChildren()) do
		if
			v:IsA("Model")
			and ((typeof(a) == "table" and table.find(a, v.Name)) or v.Name == a)
			and v:FindFirstChild("Humanoid")
			and v.Humanoid.Health > 0
		then
			return v
		end
	end
	return nil
end
local function invoke(...)
	local args = { ... }
	local s, r = pcall(function()
		return RS.Remotes.CommF_:InvokeServer(unpack(args))
	end)
	return s, r
end

do
	local pending = {}
	function RaceFlow.Remote(remote, timeout, ...)
		if not V3RunAlive() or getgenv().StopV3 then
			return nil, false
		end
		local args = table.pack(...)
		local encoded
		pcall(function()
			local values = {}
			for i = 1, args.n do
				values[i] = args[i]
			end
			encoded = game:GetService("HttpService"):JSONEncode(values)
		end)
		local key = tostring(remote) .. ":" .. tostring(encoded or args[1] or "")
		local call = pending[key]
		if not call then
			call = { Done = false }
			pending[key] = call
			task.spawn(function()
				local ok, value = pcall(function()
					return remote:InvokeServer(table.unpack(args, 1, args.n))
				end)
				call.Ok, call.Value, call.Done = ok, value, true
			end)
		end
		local deadline = os.clock() + (timeout or 8)
		repeat
			if call.Done then
				pending[key] = nil
				return call.Value, call.Ok
			end
			task.wait(0.1)
		until not V3RunAlive() or getgenv().StopV3 or os.clock() >= deadline
		return nil, false
	end
end
local function InvokeTimeout(remoteName, timeoutSec, ...)
	return RaceFlow.Remote(RS.Remotes.CommF_, timeoutSec, remoteName, ...)
end

function RaceFlow.InvokeNumber(remoteName, timeoutSec, ...)
	local value, ok = InvokeTimeout(remoteName, timeoutSec, ...)
	if not ok or (type(value) ~= "number" and type(value) ~= "string") then
		return nil
	end
	return tonumber(value)
end

local function getCurrentRace()
	local s, r = pcall(function()
		return LP.Data.Race.Value
	end)
	return s and RaceFlow.Normalize(r) or nil
end
local function UseSkill(key, seaBeast)
	if not V3RunAlive() or getgenv().StopV3 then
		return
	end
	if not seaBeast and not PvPCombatActive() then
		return
	end
	local code = type(key) == "string" and Enum.KeyCode[key] or key
	if not code then
		return false
	end
	local ok = pcall(function()
		VIM:SendKeyEvent(true, code, false, game)
		task.wait(0.05)
	end)
	local released = pcall(function()
		VIM:SendKeyEvent(false, code, false, game)
	end)
	task.wait(0.3)
	return ok and released
end
local function TweenObject(Object, Pos, Speed)
	Speed = Speed or 350
	if not Object or not Pos then
		return
	end
	local Distance = (Pos.Position - Object.Position).Magnitude
	local tween = TS:Create(Object, TweenInfo.new(Distance / Speed, Enum.EasingStyle.Linear), { CFrame = Pos })
	tween:Play()
end
local function GetMobPosition(EnemiesName)
	local pos = Vector3.zero
	local count = 0
	for _, v in pairs(workspace.Enemies:GetChildren()) do
		if v.Name == EnemiesName and v:FindFirstChild("HumanoidRootPart") then
			pos = pos + v.HumanoidRootPart.Position
			count = count + 1
		end
	end
	if count == 0 then
		return nil
	end
	return pos / count
end

local NoRaidFruits = {
	["Quake-Quake"] = true,
	["Buddha-Buddha"] = true,
	["Love-Love"] = true,
	["Spider-Spider"] = true,
	["Sound-Sound"] = true,
	["Phoenix-Phoenix"] = true,
	["Portal-Portal"] = true,
	["Rumble-Rumble"] = true,
	["Pain-Pain"] = true,
	["Blizzard-Blizzard"] = true,
	["Gravity-Gravity"] = true,
	["Mammoth-Mammoth"] = true,
	["T-Rex-T-Rex"] = true,
	["Gas-Gas"] = true,
	["Yeti-Yeti"] = true,
	["Tiger-Tiger"] = true,
	["Dough-Dough"] = true,
	["Shadow-Shadow"] = true,
	["Venom-Venom"] = true,
	["Control-Control"] = true,
	["Spirit-Spirit"] = true,
	["Dragon-Dragon"] = true,
	["Leopard-Leopard"] = true,
	["Kitsune-Kitsune"] = true,
	["Creation-Creation"] = true,
}

local GetInventoryItems
local function GetRaidableFruit()
	for _, item in ipairs(GetInventoryItems()) do
		if item.IsFruit and item.Count > 0 and not NoRaidFruits[item.Name] then
			return item
		end
	end
	return nil
end

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")

Hop = {}
local _ge = (getgenv and getgenv()) or _G
_ge.FailedJobIds = _ge.FailedJobIds or {}
local FailedJobIds = _ge.FailedJobIds
local _history = {}
local isHopping = false
local MAX_AGE_SECONDS = 3 * 60
Hop.BaseUrl = _ge.HopApiBaseUrl or "https://deobffngu.kurinian-hub.xyz"

local function createJobIdCodec()
	return getgenv().JobIdCodec
end
local JobIdCodec = _ge.JobIdCodec and _ge.JobIdCodec.Version == 3 and _ge.JobIdCodec or createJobIdCodec()
Hop.DecodeJobId = function(token, baseUrl)
	return JobIdCodec.Decode(baseUrl or Hop.BaseUrl, token)
end
local Players = game:GetService("Players")

local function typeKeyOf(name)
	return string.lower((tostring(name):gsub("%s+", "")))
end

local function typeKeysOf(filterNames)
	local list, seen = {}, {}
	local function add(v)
		if type(v) ~= "string" then
			return
		end
		local k = typeKeyOf(v)
		if k ~= "" and not seen[k] then
			seen[k] = true
			list[#list + 1] = k
		end
	end
	if type(filterNames) == "table" then
		for _, v in ipairs(filterNames) do
			add(v)
		end
	else
		add(filterNames)
	end
	if #list == 0 and filterNames ~= nil and type(filterNames) ~= "table" then
		list[1] = typeKeyOf(filterNames)
	end
	return list
end

local function normalizePlayers(value)
	if type(value) == "number" then
		return value
	end
	return tonumber(tostring(value or ""):match("(%d+)")) or 99
end

local function ageToSeconds(age)
	local parts = {}
	for value in tostring(age or ""):gmatch("(%d+)") do
		parts[#parts + 1] = tonumber(value)
	end
	if #parts >= 3 then
		return parts[#parts - 2] * 3600 + parts[#parts - 1] * 60 + parts[#parts]
	elseif #parts == 2 then
		return parts[1] * 60 + parts[2]
	end
	return parts[1] or 0
end

local function normalizeEntry(entry, baseUrl)
	if type(entry) ~= "table" then
		return nil
	end
	local token = entry.jobId or entry.jobid or entry.joinId
	if type(token) ~= "string" or token == "" then
		return nil
	end
	local sea = entry.sea
	if sea ~= nil then
		sea = tonumber(tostring(sea):match("(%d+)"))
	end
	return {
		token = token,
		baseUrl = baseUrl,
		placeId = tonumber(entry.placeId or entry.placeid) or game.PlaceId,
		players = normalizePlayers(entry.players),
		ageSeconds = ageToSeconds(entry.age),
		sea = sea,
		moon = entry.moon,
	}
end

local function fetchServers(typeKeys, maxPlayers)
	if type(typeKeys) == "string" then
		typeKeys = { typeKeys }
	end
	local combined = {}
	local lastErr = nil
	local eligible = {}
	local currentSea = tonumber(tostring(workspace:GetAttribute("MAP") or ""):match("(%d+)"))
	local bases = { Hop.BaseUrl }
	local fb = _ge.HopApiFallbackUrl
	if type(fb) == "string" and fb ~= "" and fb ~= Hop.BaseUrl then
		bases[#bases + 1] = fb
	end
	for idx, base in ipairs(bases) do
		for _, typeKey in ipairs(typeKeys) do
			local data, err = JobIdCodec.Request(base, "GET", "/api/bloxfruit/" .. typeKey)
			if type(data) == "table" then
				local list = data.data or data.servers
				if type(list) == "table" then
					for _, entry in ipairs(list) do
						local server = normalizeEntry(entry, base)
						if server then
							combined[#combined + 1] = server
							if
								server.placeId == tonumber(game.PlaceId)
								and (not currentSea or not server.sea or server.sea == currentSea)
								and server.ageSeconds < MAX_AGE_SECONDS
								and server.players > 2
								and server.players < maxPlayers
								and server.token ~= game.JobId
							then
								eligible[server.token] = true
							end
						end
					end
				end
			else
				lastErr = err
			end
		end
		local eligibleCount = 0
		for _ in pairs(eligible) do
			eligibleCount = eligibleCount + 1
		end
		if idx == 1 and eligibleCount >= 2 then
			break
		end
	end
	if #combined == 0 then
		return nil, lastErr or "Empty server list"
	end
	return combined
end

Hop.JoinedFile = _ge.HopJoinedFile or "HopAPI/HopJoined.json"
Hop.JoinedTTL = 7200
Hop.Burst = math.max(1, tonumber(_ge.HopBurst) or 1)
Hop.AllowRejoin = _ge.HopAllowRejoin == true
local _joinedServers = {}
local _hopHttp = game:GetService("HttpService")

local function _ensureJoinedFolder(filePath)
	if type(makefolder) ~= "function" then
		return
	end
	local folder = tostring(filePath):match("^(.+)/[^/]+$")
	if folder and (type(isfolder) ~= "function" or not isfolder(folder)) then
		pcall(makefolder, folder)
	end
end

local function _loadJoined()
	local nowSec = os.time and os.time() or 0
	if type(isfile) == "function" and type(readfile) == "function" and _hopHttp then
		local existsOk, exists = pcall(isfile, Hop.JoinedFile)
		if existsOk and exists then
			local ok, raw = pcall(readfile, Hop.JoinedFile)
			if ok and type(raw) == "string" and #raw > 0 then
				local decOk, parsed = pcall(_hopHttp.JSONDecode, _hopHttp, raw)
				if decOk and type(parsed) == "table" then
					for id, ts in pairs(parsed) do
						local t = tonumber(ts)
						if type(id) == "string" and t and (nowSec == 0 or nowSec - t < Hop.JoinedTTL) then
							_joinedServers[id] = t
						end
					end
				end
			end
		end
	end
	if type(game.JobId) == "string" and #game.JobId > 0 then
		_joinedServers[game.JobId] = nowSec
	end
end

local function _saveJoined()
	if type(writefile) ~= "function" or not _hopHttp then
		return
	end
	local nowSec = os.time and os.time() or 0
	local clean = {}
	for id, ts in pairs(_joinedServers) do
		if type(id) == "string" and tonumber(ts) and (nowSec == 0 or nowSec - tonumber(ts) < Hop.JoinedTTL) then
			clean[id] = tonumber(ts)
		end
	end
	_joinedServers = clean
	_ensureJoinedFolder(Hop.JoinedFile)
	local ok, encoded = pcall(_hopHttp.JSONEncode, _hopHttp, clean)
	if ok and type(encoded) == "string" then
		pcall(writefile, Hop.JoinedFile, encoded)
	end
end

local function _markJoined(jobId)
	if type(jobId) ~= "string" or jobId == "" then
		return
	end
	_joinedServers[jobId] = os.time and os.time() or math.floor((tick or os.clock)())
	_saveJoined()
end

local function _isRecentlyJoined(jobId)
	local ts = _joinedServers[jobId]
	if not ts then
		return false
	end
	local nowSec = os.time and os.time() or 0
	if nowSec > 0 and nowSec - ts >= Hop.JoinedTTL then
		_joinedServers[jobId] = nil
		return false
	end
	return true
end

function Hop.ClearJoined()
	_joinedServers = {}
	if type(writefile) == "function" then
		_ensureJoinedFolder(Hop.JoinedFile)
		pcall(writefile, Hop.JoinedFile, "{}")
	end
end

_loadJoined()

local function teleportTo(server)
	local targetJobId = server and server.jobId
	if
		type(targetJobId) ~= "string"
		or targetJobId == ""
		or targetJobId == game.JobId
		or FailedJobIds[targetJobId]
		or not V3RunAlive()
		or getgenv().StopV3
	then
		return false
	end
	local browser = RS:FindFirstChild("__ServerBrowser")
	if not browser then
		return false
	end
	local started, failed = false, false
	local ok, connection = pcall(function()
		return LP.OnTeleport:Connect(function(state)
			if state == Enum.TeleportState.Started or state == Enum.TeleportState.InProgress then
				started = true
			elseif state == Enum.TeleportState.Failed then
				failed = true
			end
		end)
	end)
	if not ok or not connection then
		return false
	end
	local invoked, reply = pcall(function()
		_markJoined(targetJobId)
		return browser:InvokeServer("teleport", targetJobId)
	end)
	if invoked and reply ~= false then
		local deadline = os.clock() + 5
		repeat
			task.wait(0.1)
		until started or failed or not V3RunAlive() or getgenv().StopV3 or os.clock() >= deadline
	end
	connection:Disconnect()
	if not invoked or reply == false or failed or not started then
		FailedJobIds[targetJobId] = os.clock()
		return false
	end
	RaceFlow.HopUntil = os.clock() + 12
	return true
end

local function hopFromGameBrowser(maxPlayers)
	local browser = game:GetService("ReplicatedStorage"):FindFirstChild("__ServerBrowser")
	if not browser then
		return false
	end
	local seen = {}
	for page = 1, 10 do
		local ok, servers = pcall(browser.InvokeServer, browser, page)
		if ok and type(servers) == "table" then
			for jobId, info in pairs(servers) do
				local players = type(info) == "table" and tonumber(info.Count)
				if
					type(jobId) == "string"
					and jobId ~= game.JobId
					and not seen[jobId]
					and not FailedJobIds[jobId]
					and players
					and players < maxPlayers
				then
					seen[jobId] = true
					if teleportTo({ jobId = jobId }) then
						return true
					end
				end
			end
		end
	end
	return false
end

local function _resolveServerJobId(server)
	if server.jobId then
		return server.jobId
	end
	local jobId, err = Hop.DecodeJobId(server.token, server.baseUrl)
	if not jobId then
		return nil, err
	end
	server.jobId = jobId
	return jobId
end

local function _burstTeleport(candidates, burstCount)
	local resolved = {}
	for _, server in ipairs(candidates) do
		local jobId, err = _resolveServerJobId(server)
		if jobId then
			if
				jobId ~= game.JobId
				and not FailedJobIds[jobId]
				and (Hop.AllowRejoin or not _isRecentlyJoined(jobId))
			then
				resolved[#resolved + 1] = server
				if #resolved >= burstCount then
					break
				end
			end
		elseif err and (tostring(err):find("429", 1, true) or tostring(err):find("rate limited", 1, true)) then
			return false, err
		end
	end
	if #resolved == 0 then
		return false
	end
	local count = math.min(#resolved, burstCount)
	if count <= 1 then
		for _, server in ipairs(resolved) do
			if teleportTo(server) then
				return true
			end
		end
		return false
	end
	local remaining, succeeded = 0, false
	for i = 1, count do
		local server = resolved[i]
		remaining = remaining + 1
		task.spawn(function()
			if teleportTo(server) then
				succeeded = true
			end
			remaining = remaining - 1
		end)
		if i < count then
			task.wait(0.15)
		end
	end
	local deadline = (tick or os.clock)() + 12
	while remaining > 0 and not succeeded and (tick or os.clock)() < deadline do
		task.wait(0.1)
	end
	return succeeded
end

function Hop.API(filterNames, maxPlayers, waitTime, burstCount)
	if isHopping then
		return false
	end
	isHopping = true
	maxPlayers = tonumber(maxPlayers) or 12
	waitTime = tonumber(waitTime) or 25
	burstCount = math.max(1, tonumber(burstCount) or Hop.Burst or 1)
	local ok, result = pcall(function()
		local typeKeys = typeKeysOf(filterNames)
		if #typeKeys == 0 then
			return false
		end
		local historyKey = table.concat(typeKeys, ",")
		_history[historyKey] = _history[historyKey] or {}
		local history = _history[historyKey]
		local maxRetries = math.max(1, math.floor(waitTime / 5))
		for attempt = 1, maxRetries do
			local list, err = fetchServers(typeKeys, maxPlayers)
			if list then
				local currentSea = tonumber(tostring(workspace:GetAttribute("MAP") or ""):match("(%d+)"))
				local seenTokens, fresh, previous = {}, {}, {}
				for _, server in ipairs(list) do
					if
						server
						and server.placeId == tonumber(game.PlaceId)
						and (not currentSea or not server.sea or server.sea == currentSea)
						and server.ageSeconds < MAX_AGE_SECONDS
						and server.players > 2
						and server.players < maxPlayers
						and not seenTokens[server.token]
					then
						seenTokens[server.token] = true
						local target = history[server.token] and previous or fresh
						target[#target + 1] = server
						history[server.token] = true
					end
				end
				local function youngestFirst(a, b)
					return a.ageSeconds < b.ageSeconds
				end
				table.sort(fresh, youngestFirst)
				table.sort(previous, youngestFirst)
				for _, group in ipairs({ fresh, previous }) do
					if #group > 0 then
						local hopped, redeemErr = _burstTeleport(group, burstCount)
						if hopped then
							return true
						end
						if redeemErr then
							err = redeemErr
							break
						end
					end
				end
			end
			if err then
				warn("[Hop] " .. tostring(err))
				if tostring(err):find("429", 1, true) or tostring(err):find("rate limited", 1, true) then
					local retryAt = tonumber(JobIdCodec.retryAt) or (tick() + 60)
					local delay = math.max(3, math.min(120, retryAt - tick()))
					if type(SetText) == "function" then
						SetText("Hop API rate limited; retrying in " .. math.ceil(delay) .. "s")
					end
					task.wait(delay)
				end
			end
			if attempt < maxRetries then
				task.wait(5)
			end
		end
		return false
	end)
	isHopping = false
	if not ok then
		warn("[Hop] " .. tostring(result))
	end
	if not (ok and result == true) and hopFromGameBrowser(maxPlayers) then
		return true
	end
	if not (ok and result == true) and type(Hop.A) == "function" then
		local aOk, aRes = pcall(Hop.A, maxPlayers)
		return aOk and aRes == true
	end
	return ok and result == true
end
function Hop.BurstAPI(filterNames, maxPlayers, waitTime, burstCount)
	return Hop.API(filterNames, maxPlayers, waitTime, tonumber(burstCount) or 4)
end

local SPAWN_CYCLE = 14400
function GetServerSpawnTimer()
	local origin = workspace:FindFirstChild("_WorldOrigin")
	local locs = origin and origin:FindFirstChild("Locations")
	if not locs then
		return nil, nil
	end
	local oldest = math.huge
	for _, loc in ipairs(locs:GetChildren()) do
		local t = loc:GetAttribute("TimeIn")
		if t and t < oldest then
			oldest = t
		end
	end
	if oldest == math.huge then
		return nil, nil
	end
	local serverAge = tick() - 25200 - oldest
	local nextSpawn = SPAWN_CYCLE - (serverAge % SPAWN_CYCLE)
	return serverAge, nextSpawn
end

function Hop.FourHours(maxSpawnSeconds, maxPlayers)
	if isHopping then
		return false
	end
	isHopping = true
	maxSpawnSeconds = tonumber(maxSpawnSeconds) or 300
	maxPlayers = tonumber(maxPlayers) or 12
	local ok, result = pcall(function()
		local currentSea = tonumber(tostring(workspace:GetAttribute("MAP") or ""):match("(%d+)"))
		for attempt = 1, 3 do
			local list, err = fetchServers({ "fourhours" }, maxPlayers)
			if list then
				local seenTokens, candidates = {}, {}
				for _, server in ipairs(list) do
					if
						server
						and server.placeId == tonumber(game.PlaceId)
						and (not currentSea or not server.sea or server.sea == currentSea)
						and server.players > 2
						and server.players < maxPlayers
						and server.token ~= game.JobId
						and not seenTokens[server.token]
					then
						seenTokens[server.token] = true
						local sNextSpawn = SPAWN_CYCLE - (server.ageSeconds % SPAWN_CYCLE)
						if sNextSpawn <= maxSpawnSeconds then
							server._nextSpawn = sNextSpawn
							candidates[#candidates + 1] = server
						end
					end
				end
				table.sort(candidates, function(a, b)
					return a._nextSpawn < b._nextSpawn
				end)
				if #candidates > 0 then
					local hopped = _burstTeleport(candidates, 1)
					if hopped then
						return true
					end
				end
			end
			if err then
				warn("[Hop.FourHours] " .. tostring(err))
				if
					tostring(err):find("404", 1, true)
					or tostring(err):find("429", 1, true)
					or tostring(err):find("rate limited", 1, true)
				then
					break
				end
			end
			if attempt < 3 then
				task.wait(5)
			end
		end
		return false
	end)
	isHopping = false
	if not ok then
		warn("[Hop.FourHours] " .. tostring(result))
	end
	if not (ok and result == true) and hopFromGameBrowser(maxPlayers) then
		return true
	end
	if not (ok and result == true) and type(Hop.A) == "function" then
		local aOk, aRes = pcall(Hop.A, maxPlayers)
		return aOk and aRes == true
	end
	return ok and result == true
end

function Hop.A(player)
	if not player then
		player = 8
	end
	local servers = game:GetService("HttpService"):JSONDecode((function(g, u, ...)
		local e = getgenv and getgenv() or _G
		local f = e.http_request
			or http_request
			or e.request
			or request
			or (http and http.request)
			or (syn and syn.request)
		if f then
			local r = f({ Url = u, Method = string.char(71, 69, 84) })
			local b = r and r.Body
			assert(type(b) == type(u))
			local c = tonumber(r.StatusCode)
			assert(not c or (c >= 200 and c < 300), r.StatusMessage or tostring(c))
			return b
		end
		return g[string.char(72, 116, 116, 112, 71, 101, 116)](g, u, ...)
	end)(game, "https://games.roblox.com/v1/games/" .. game.PlaceId .. "/servers/Public?sortOrder=Asc&limit=100")).data

	for _, server in pairs(servers) do
		if server.playing < player and server.id ~= game.JobId and not FailedJobIds[server.id] then
			game:GetService("ReplicatedStorage"):WaitForChild("__ServerBrowser"):InvokeServer("teleport", server.id)
			return true
		end
	end
	return false
end

local function HopToServerByAPI(filterNames, maxPlayers, waitTime)
	return Hop.API(filterNames, maxPlayers, waitTime)
end
local titleMap =
	{ Human = "Human", Mink = "Rabbit", Fishman = "Shark", Skypiea = "Angel", Ghoul = "Ghoul", Cyborg = "Cyborg" }

local raceV3Items = {
	Human = "Full Power",
	Mink = "Godspeed",
	Fishman = "Warrior of the Sea",
	Skypiea = "Perfect Being",
	Ghoul = "Hell Hound",
	Cyborg = "War Machine",
	Draco = "Ancient Flame",
}

local ItemRepService, ItemRepModule, ItemRepKEYS, ItemConfigModule
local function EnsureItemRep()
	if ItemRepModule and ItemRepKEYS and ItemConfigModule then
		return true
	end
	pcall(function()
		local RS = game:GetService("ReplicatedStorage")
		ItemRepService = ItemRepService or RS:WaitForChild("ItemReplicationService", 10)
		ItemRepModule = ItemRepModule or (ItemRepService and require(ItemRepService))
		ItemRepKEYS = ItemRepKEYS or (ItemRepService and require(ItemRepService.KEYS))
		ItemConfigModule = ItemConfigModule or require(RS:WaitForChild("ItemConfig", 10))
	end)
	return (ItemRepModule ~= nil) and (ItemRepKEYS ~= nil) and (ItemConfigModule ~= nil)
end

local function GetMasteryMap()
	local map = {}
	local cache = ItemRepModule and (ItemRepModule._UserCache or ItemRepModule.UserCache)
	local userItems = cache and cache[LocalPlayer.UserId]
	if not userItems then
		return map
	end
	pcall(function()
		for _, item in pairs(userItems:GetItems("Mastery") or {}) do
			if item.ItemId then
				map[item.ItemId] = tonumber(item.Value) or 0
			end
		end
	end)
	return map
end

GetInventoryItems = function()
	local items = {}
	if not EnsureItemRep() then
		return items
	end
	local timeout = tick() + 5
	while ItemRepModule.IsInitialized ~= true and tick() < timeout do
		task.wait()
	end
	local masteryMap = GetMasteryMap()
	local ok, quantityItems = pcall(function()
		return ItemRepModule:GetItems(ItemRepKEYS.QUANTITY)
	end)
	if ok and quantityItems then
		for _, item in pairs(quantityItems) do
			if item.Value and item.Value > 0 then
				local nameOk, label = pcall(function()
					return ItemConfigModule.match(item.ItemId):unwrap().Index.DebugLabel
				end)
				if nameOk and label then
					local definition = ItemConfigModule.match(item.ItemId):unwrap()
					local isFruit = definition.Display and definition.Display.Category == "Blox Fruit"
					local storage = definition.Index and definition.Index.StorageKey
					local cleanName = label:gsub("%s*%[.-%]%s*$", "")
					table.insert(items, {
						Name = isFruit and storage or cleanName,
						IsFruit = isFruit,
						Count = item.Value,
						ItemId = item.ItemId,
						Mastery = masteryMap[item.ItemId] or 0,
					})
				end
			end
		end
	end
	return items
end
Boneconoi = {}
function RefreshInventory()
	Boneconoi.Backpack2 = {}
	for _, Value in ipairs(GetInventoryItems()) do
		Boneconoi.Backpack2[Value.Name] = Value
	end

	Boneconoi.Backpack = Boneconoi.Backpack2
end

RefreshInventory()
game:GetService("ReplicatedStorage").Remotes.CommE.OnClientEvent:Connect(function(...)
	local data = { ... }
	if string.find(data[1], "Item") then
		RefreshInventory()
	end
end)

local _raceStorageKeyMap = {
	Human = "Human",
	Fishman = "Shark",
	Shark = "Shark",
	Skypiea = "Angel",
	Angel = "Angel",
	Mink = "Rabbit",
	Rabbit = "Rabbit",
	Ghoul = "Ghoul",
	Cyborg = "Cyborg",
	Draco = "Draco",
}

local function GetRaceLevel(raceName)
	local race = RaceFlow.Normalize(raceName or getCurrentRace())
	if not race then
		return nil
	end
	if RaceFlow.Owned[race] then
		return 3
	end
	if RaceFlow.Verify and RaceFlow.Verify(race) then
		return 3
	end
	if race ~= getCurrentRace() then
		return nil
	end
	if race == "Draco" then
		local state = RaceFlow.DracoState and RaceFlow.DracoState()
		if not state then
			return nil
		end
		local stage = tostring(state.AvailableVQuest or "")
		if stage:sub(1, 2) == "V3" then
			return 2
		end
		if stage:sub(1, 2) == "V2" then
			return 1
		end
		return nil
	end
	local before = getCurrentRace()
	local ws = RaceFlow.Wenlock(false)
	if getCurrentRace() ~= before then
		return nil
	end
	if ws == -2 then
		RaceFlow.Owned[race] = true
		return 3
	end
	if ws == 0 or ws == 1 or ws == 2 then
		return 2
	end
	local alch = RaceFlow.InvokeNumber("Alchemist", 5, "1")
	if getCurrentRace() ~= before then
		return nil
	end
	if alch == -2 then
		return 2
	end
	if alch == 0 or alch == 1 or alch == 2 then
		return 1
	end
	local data = LP:FindFirstChild("Data")
	local value = data and data:FindFirstChild("Race")
	if value and RaceFlow.Normalize(value.Value) == race then
		local evolved = value:FindFirstChild("Evolved")
		if evolved and evolved:IsA("BoolValue") then
			return evolved.Value and 2 or 1
		end
		return evolved and 2 or 1
	end
	return nil
end

function RaceFlow.Wenlock(force)
	local race = getCurrentRace()
	local cached = RaceFlow.WenlockCache
	if not force and cached and cached.Race == race and os.clock() - cached.At < 0.5 then
		return cached.Value
	end
	local value = RaceFlow.InvokeNumber("Wenlocktoad", 5, "1")
	if race ~= getCurrentRace() then
		return nil
	end
	RaceFlow.WenlockCache = { Race = race, At = os.clock(), Value = value }
	return value
end

function RaceFlow.RefreshTitles(force)
	if not force and os.clock() - RaceFlow.LastTitles < 4 then
		return
	end
	RaceFlow.LastTitles = os.clock()
	local titles = InvokeTimeout("getTitles", 6)
	if type(titles) ~= "table" then
		return
	end
	local titleToRace = {}
	for race, title in pairs(raceV3Items) do
		titleToRace[title:lower()] = race
	end
	for key, value in pairs(titles) do
		local name, owned
		if type(value) == "table" then
			name = value.Name or value.Title or value.DisplayName or value[1]
			if type(name) ~= "string" and type(key) == "string" then
				name = key
			end
			owned = value.Unlocked
			if owned == nil then
				owned = value.IsUnlocked
			end
			if owned == nil then
				owned = value.Owned
			end
			if owned == nil and value.Locked ~= nil then
				owned = value.Locked == false or value.Locked == 0 or value.Locked == "false"
			end
		elseif type(key) == "string" then
			name, owned = key, value
		end
		local race = type(name) == "string" and titleToRace[name:lower()]
		if race and (owned == true or owned == 1 or owned == "true") then
			RaceFlow.Owned[race] = true
		end
	end
end

function RaceFlow.Verify(race, force)
	race = RaceFlow.Normalize(race)
	if not race then
		return false
	end
	if RaceFlow.Owned[race] then
		return true
	end
	RaceFlow.RefreshTitles(force)
	if RaceFlow.Owned[race] then
		return true
	end
	if getCurrentRace() ~= race then
		return false
	end
	local result
	if race == "Draco" then
		local state = RaceFlow.DracoState and RaceFlow.DracoState()
		result = state and state.V4 == true
	else
		result = RaceFlow.Wenlock(force) == -2
	end
	if result and getCurrentRace() == race then
		RaceFlow.Owned[race] = true
		return true
	end
	return false
end

function HasRaceV3(raceName)
	return RaceFlow.Verify(raceName)
end

local function PrintV3Status()
	print(" V3 Status:")
	for _, race in ipairs(getgenv().Kurinian and getgenv().Kurinian.RaceList or {}) do
		print(HasRaceV3(race) and ("   ✓ " .. race) or ("   ✗ " .. race))
	end
	local lv = GetRaceLevel()
	print("Version Race :" .. tostring(lv or "unknown"))
end

local _lastBringSimAt = 0
local function BringMob(targetName, anchorPos)
	local now = os.clock()
	if now - _lastBringSimAt >= 2 and type(sethiddenproperty) == "function" then
		_lastBringSimAt = now
		pcall(function()
			sethiddenproperty(LP, "SimulationRadius", 400)
			sethiddenproperty(LP, "MaxSimulationRadius", 400)
		end)
	end
	local char = LP.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then
		return
	end
	local myPos = hrp.Position
	local bringTargetPos = anchorPos or Vector3.new(myPos.X, myPos.Y - 28, myPos.Z)
	local folder = workspace:FindFirstChild("Enemies")
	if not folder then
		return
	end

	local count = 0
	for _, enemy in ipairs(folder:GetChildren()) do
		if count >= 6 then
			break
		end
		local eHum = enemy:FindFirstChildOfClass("Humanoid")
		local eRoot = enemy:FindFirstChild("HumanoidRootPart")
		if eHum and eHum.Health > 0 and eRoot then
			if
				not targetName
				or enemy.Name == targetName
				or (typeof(targetName) == "table" and table.find(targetName, enemy.Name))
			then
				local dist = (eRoot.Position - myPos).Magnitude
				if dist <= 350 then
					local owned = true
					if type(isnetworkowner) == "function" then
						local okOwn, resOwn = pcall(isnetworkowner, eRoot)
						if okOwn and type(resOwn) == "boolean" then
							owned = resOwn
						end
					end
					if owned then
						for _, part in ipairs(enemy:GetDescendants()) do
							if part:IsA("BasePart") then
								part.CanCollide = false
							end
						end
						eHum.WalkSpeed = 0
						eHum.JumpPower = 0
						eHum.AutoRotate = false
						eRoot.CFrame = CFrame.new(bringTargetPos)
						eRoot.AssemblyLinearVelocity = Vector3.zero
						eRoot.AssemblyAngularVelocity = Vector3.zero
						local hold = eRoot:FindFirstChild("VapeBringPos")
						if not hold then
							hold = Instance.new("BodyPosition")
							hold.Name = "VapeBringPos"
							hold.MaxForce = Vector3.new(1e6, 1e6, 1e6)
							hold.P = 20000
							hold.D = 1250
							hold.Parent = eRoot
						end
						hold.Position = bringTargetPos
						count += 1
					end
				end
			end
		end
	end
end

BringMonster = function(name, count)
	count = count or 3
	if count < 2 then
		return
	end
	pcall(function()
		setscriptable(LP, "SimulationRadius", true)
	end)
	pcall(function()
		sethiddenproperty(LP, "SimulationRadius", math.huge)
	end)
	xpcall(function()
		local char = LP.Character
		local myHrp = char and char:FindFirstChild("HumanoidRootPart")
		if not myHrp then
			return
		end
		local mob, t = {}, nil
		for _, v in next, workspace.Enemies:GetChildren() do
			local h = v:FindFirstChildWhichIsA("Humanoid")
			local hrp = v:FindFirstChild("HumanoidRootPart")
			if
				h
				and hrp
				and h.Health > 0
				and (not name or v.Name == name)
				and (myHrp.Position - hrp.Position).Magnitude <= ((count or 3) * 250)
			then
				mob[#mob + 1], t = v, t or hrp.CFrame
				if #mob >= (count or 3) then
					break
				end
			end
		end
		if not t then
			return
		end
		for i = 1, #mob do
			local hrp = mob[i]:FindFirstChild("HumanoidRootPart")
			if hrp and (not isnetworkowner or isnetworkowner(hrp)) then
				hrp.AssemblyLinearVelocity = Vector3.zero
				hrp.AssemblyAngularVelocity = Vector3.zero
				hrp.CFrame = t * CFrame.new((i - 1) * 2, 0, 0)
			end
		end
	end, function(r)
		warn("Modules Error [BM]: " .. r)
	end)
end

KillMonster = function(x)
	xpcall(function()
		for _, v in next, workspace.Enemies:GetChildren() do
			local vh = v:FindFirstChildWhichIsA("Humanoid")
			local vhrp = v:FindFirstChild("HumanoidRootPart")
			if
				vh
				and vh.Health > 0
				and vhrp
				and (not x or v.Name == x or (typeof(x) == "table" and table.find(x, v.Name)))
			then
				local char = game.Players.LocalPlayer.Character
				local myHrp = char and char:FindFirstChild("HumanoidRootPart")
				if not myHrp then
					return
				end
				TweenTo(vhrp.CFrame * CFrame.new(0, x == "Order" and 18 or 28, 0))
				BeginNPCCombat(v)
				local weapon = EquipByTip("Melee") or EquipByTip("Sword")
				if type(getgenv().Attack) == "function" then
					getgenv().Attack()
				end
				if x ~= "Order" and x ~= "Cursed Captain" then
					BringMob(x, vhrp.Position)
				end
				return
			end
		end
		for _, v in next, Services.ReplicatedStorage:GetChildren() do
			local vhrp = v:FindFirstChild("HumanoidRootPart")
			if
				v:IsA("Model")
				and vhrp
				and (not x or v.Name == x or (typeof(x) == "table" and table.find(x, v.Name)))
			then
				EquipByTip("Melee")
				TweenTo(vhrp.CFrame * CFrame.new(0, 28, 0))
				return
			end
		end
	end, function(e)
		warn("KillMonster ERROR:", e)
	end)
end

local function HopServer(player)
	player = player or 8
	pcall(function()
		local HttpService = game:GetService("HttpService")
		local servers = HttpService:JSONDecode((function(g, u, ...)
			local e = getgenv and getgenv() or _G
			local f = e.http_request
				or http_request
				or e.request
				or request
				or (http and http.request)
				or (syn and syn.request)
			if f then
				local r = f({ Url = u, Method = string.char(71, 69, 84) })
				local b = r and r.Body
				assert(type(b) == type(u))
				local c = tonumber(r.StatusCode)
				assert(not c or (c >= 200 and c < 300), r.StatusMessage or tostring(c))
				return b
			end
			return g[string.char(72, 116, 116, 112, 71, 101, 116)](g, u, ...)
		end)(game, "https://games.roblox.com/v1/games/" .. game.PlaceId .. "/servers/Public?sortOrder=Asc&limit=100")).data
		for _, server in pairs(servers) do
			if server.playing < player and server.id ~= game.JobId then
				game:GetService("ReplicatedStorage"):WaitForChild("__ServerBrowser"):InvokeServer("teleport", server.id)
				task.wait(10)
				break
			end
		end
	end)
end

local function GetTweenPart()
	local char = LP.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then
		return nil, false
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if hum and hum.Sit then
		local seat = hum.SeatPart
		if not seat then
			local seatWeld = hrp:FindFirstChild("SeatWeld")
			seat = seatWeld and seatWeld.Part0
		end
		if seat and seat:IsA("BasePart") then
			return seat, true
		end
	end
	return hrp, false
end

function TweenTo(Position, v36)
	if not Position then
		return
	end
	if not v36 then
		LP.Character.Humanoid.Sit = false
	end
	local Position = typeof(Position) ~= "CFrame" and ConvertTo(CFrame, Position) or Position
	local tweenPart, isDrivingBoat = GetTweenPart()
	if not tweenPart then
		return
	end

	if TweenInstance then
		pcall(function()
			TweenInstance:Cancel()
		end)
	end
	if
		game.Players.LocalPlayer:GetAttribute("ExactLocation")
		and game.Players.LocalPlayer:GetAttribute("ExactLocation") == "Submerged Island"
	then
		local args = { "TeleportToSpawn" }
		game:GetService("ReplicatedStorage"):WaitForChild("Remotes"):WaitForChild("CommF_"):InvokeServer(unpack(args))
		task.wait(6)
	end
	for _, Part in LocalPlayer.Character:GetDescendants() do
		if Part:IsA("BasePart") then
			Part.CanCollide = false
		end
	end

	local Head = game.Players.LocalPlayer.Character:WaitForChild("Head")
	if not Head:FindFirstChild("cho nam gg") then
		local BodyVelocity = Instance.new("BodyVelocity")
		BodyVelocity.Name = "cho nam gg"
		BodyVelocity.MaxForce = Vector3.new(0, math.huge, 0)
		BodyVelocity.Velocity = Vector3.zero
		BodyVelocity.Parent = Head
	end

	Position = CFrame.new(Position.Position)

	if not isDrivingBoat then
		local myPos = tweenPart.CFrame.Position
		local targetPos = Position.Position
		local crossDist = (myPos - targetPos).Magnitude
		local inShipMe = (myPos - CURSED_EXIT).Magnitude < CURSED_INSIDE_R
		local inShipTarget = (targetPos - CURSED_EXIT).Magnitude < CURSED_INSIDE_R
		if crossDist > CURSED_CROSS_D and inShipMe ~= inShipTarget then
			local pad = (not inShipMe) and CURSED_GATE or CURSED_EXIT
			if (myPos - pad).Magnitude > 40 then
				CursedWaitSince = nil
				SetText("Cursed Ship | Moving to " .. (inShipMe and "exit" or "gate") .. " pad")
				TweenTo(CFrame.new(pad))
				return
			end

			local now = os.clock()
			if not CursedWaitSince then
				CursedWaitSince = now
			end
			if now - CursedWaitSince < 20 then
				SetText(string.format("Cursed Ship | Waiting for transition (%ds)", math.floor(now - CursedWaitSince)))
				return
			end
			SetText("Cursed Ship | Transition timeout - flying direct (" .. math.floor(crossDist) .. " studs)")
			CursedWaitSince = nil
		else
			CursedWaitSince = nil
		end
	end

	if getgenv().VapePortalTween.TryTravel(Position, v36 or isDrivingBoat) then
		return
	end
	local PartPos = tweenPart.CFrame
	tweenPart.CFrame = CFrame.new(PartPos.X, Position.Y, PartPos.Z)
	local Dist = CaculateDistance(tweenPart.CFrame, Position)
	TweenInstance = Services.TweenService:Create(
		tweenPart,
		TweenInfo.new(Dist / getgenv().VapeHunterTweenSpeed(185), Enum.EasingStyle.Linear),
		{
			CFrame = Position,
		}
	)
	TweenInstance:Play()
end
local function GetEctoCount()
	eco = Boneconoi.Backpack["Ectoplasm"] and (Boneconoi.Backpack["Ectoplasm"].Count or 0) or 0
	return eco
end

local function GetPlayers()
	local players = {}
	for _, player in pairs(game:GetService("Players"):GetPlayers()) do
		if
			player ~= LP
			and player.Character
			and player.Character:FindFirstChild("HumanoidRootPart")
			and player.Character:FindFirstChild("Humanoid")
			and player.Character.Humanoid.Health > 0
		then
			table.insert(players, player)
		end
	end
	return players
end

local function GetPlayerLevel(player)
	local ok, level = pcall(function()
		return player.Data.Level.Value
	end)
	return ok and level or 0
end

local function GetPlayerRace(player)
	local ok, race = pcall(function()
		return player.Data.Race.Value
	end)
	return ok and race or nil
end

local function IsValidLevel(player)
	return math.abs(LP.Data.Level.Value - GetPlayerLevel(player)) <= 200
end

local function FindWeakestPlayer()
	local players = GetPlayers()
	if #players == 0 then
		return nil
	end
	table.sort(players, function(a, b)
		return GetPlayerLevel(a) < GetPlayerLevel(b)
	end)
	return players[1]
end

local function FindPlayerWithRace(raceName)
	for _, player in pairs(GetPlayers()) do
		if GetPlayerRace(player) == raceName then
			return player
		end
	end
	return nil
end

local function IsPvpEnabled()
	local ok, result = pcall(function()
		return not LP.PlayerGui.Main.PvpDisabled.Visible
	end)
	return ok and result
end
spawn(function()
	while V3RunAlive() and not getgenv().StopV3 do
		task.wait(1)
		if not damopvp then
			damopvp = true
			game:GetService("ReplicatedStorage").Remotes.CommF_:InvokeServer("EnablePvp")
			wait(6)
			damopvp = false
		end
	end
end)

local PlayerPvpTravel = { tween = nil, root = nil, goal = nil }
local function StopPlayerTween()
	if PlayerPvpTravel.tween then
		pcall(function()
			PlayerPvpTravel.tween:Cancel()
		end)
	end
	local root = PlayerPvpTravel.root
	local float = root and root:FindFirstChild("Get6V3PlayerFloat")
	if float then
		float:Destroy()
	end
	PlayerPvpTravel.tween, PlayerPvpTravel.root, PlayerPvpTravel.goal = nil, nil, nil
	_G.Get6V3PlayerApproaching = false
end
local function TweenToPlayer(target, speed, attackRange)
	local char = LP.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not root or not hum or hum.Health <= 0 or getgenv().StopV3 then
		StopPlayerTween()
		return math.huge
	end
	if PlayerPvpTravel.root and PlayerPvpTravel.root ~= root then
		StopPlayerTween()
	end
	PlayerPvpTravel.root = root
	hum.Sit = false
	for _, part in ipairs(char:GetDescendants()) do
		if part:IsA("BasePart") then
			part.CanCollide = false
		end
	end
	if TweenInstance then
		pcall(function()
			TweenInstance:Cancel()
		end)
		TweenInstance = nil
	end
	if not root:FindFirstChild("Get6V3PlayerFloat") then
		local float = Instance.new("BodyVelocity")
		float.Name = "Get6V3PlayerFloat"
		float.MaxForce = Vector3.new(0, math.huge, 0)
		float.Velocity = Vector3.zero
		float.Parent = root
	end
	local distance = (root.Position - target.Position).Magnitude
	_G.Get6V3PlayerApproaching = distance > (attackRange or 3)
	if distance <= 0.5 then
		if PlayerPvpTravel.tween then
			PlayerPvpTravel.tween:Cancel()
		end
		PlayerPvpTravel.tween = nil
		return distance
	end
	if
		PlayerPvpTravel.root ~= root
		or not PlayerPvpTravel.goal
		or (PlayerPvpTravel.goal - target.Position).Magnitude >= (attackRange and 3 or 0.5)
		or not PlayerPvpTravel.tween
		or PlayerPvpTravel.tween.PlaybackState ~= Enum.PlaybackState.Playing
	then
		if PlayerPvpTravel.tween then
			PlayerPvpTravel.tween:Cancel()
		end
		PlayerPvpTravel.root, PlayerPvpTravel.goal = root, target.Position
		PlayerPvpTravel.tween = TS:Create(
			root,
			TweenInfo.new(distance / getgenv().VapeHunterTweenSpeed(speed or 185), Enum.EasingStyle.Linear),
			{ CFrame = target }
		)
		PlayerPvpTravel.tween:Play()
	end
	return distance
end
local function AttackPlayer(targetPlayer, reason)
	if not targetPlayer or not targetPlayer.Character then
		return false
	end
	if not IsValidLevel(targetPlayer) then
		SetText("Skip " .. targetPlayer.Name .. " ( > 200 Lv)")
		task.wait(1)
		return false
	end
	local targetChar = targetPlayer.Character
	local targetHRP = targetChar:FindFirstChild("HumanoidRootPart")
	local targetHum = targetChar:FindFirstChild("Humanoid")
	if not targetHRP or not targetHum or targetHum.Health <= 0 then
		return false
	end
	local lastHealth = targetHum.Health
	local lastDamageTime = tick()
	shouldTween = true
	getgenv().Get6V3PvPActive = true
	_G.FastAttack = 0
	repeat
		task.wait(0.1)
		if getgenv().Get6V3Coop and not getgenv().Get6V3Coop.AllowedTarget(targetPlayer.Name) then
			break
		end
		if targetPlayer.Character ~= targetChar or not targetHum or targetHum.Health <= 0 or getgenv().StopV3 then
			break
		end
		local myChar = LP.Character
		local myRoot = myChar and myChar:FindFirstChild("HumanoidRootPart")
		local myHum = myChar and myChar:FindFirstChildOfClass("Humanoid")
		if not myRoot or not myHum or myHum.Health <= 0 then
			break
		end
		targetHRP = targetChar:FindFirstChild("HumanoidRootPart")
		if not targetHRP then
			break
		end
		if targetPlayer:GetAttribute("IslandRaiding") then
			SetText("Skip " .. targetPlayer.Name .. " ( Raiding )")
			break
		end
		SetText(reason .. " | Attack: " .. targetPlayer.Name .. " | HP: " .. math.floor(targetHum.Health))
		TweenToPlayer(targetHRP.CFrame * CFrame.new(0, 0, 2))
		local dist = (myRoot.Position - targetHRP.Position).Magnitude
		_G.Get6V3PlayerApproaching = dist > 3
		if dist <= 3 then
			EquipByTip("Melee")
			PlayerNormalClick()
			for _, key in ipairs({ "Z", "X", "C" }) do
				if
					(getgenv().StopV3 or not V3RunAlive())
					or targetHum.Health <= 0
					or (myRoot.Position - targetHRP.Position).Magnitude > 3
				then
					break
				end
				UseSkill(key)
			end
			if targetHum.Health < lastHealth then
				lastHealth = targetHum.Health
				lastDamageTime = tick()
			elseif tick() - lastDamageTime > 10 then
				SetText("Player not enable Pvp -> check other player")
				break
			end
		else
			lastDamageTime = tick()
		end
	until not targetHum or targetHum.Health <= 0
	getgenv().Get6V3PvPActive = false
	StopPlayerTween()
	local killed = targetHum and targetHum.Health <= 0
	if killed then
		SetText("Done kill player")
	end
	return killed == true
end

local function HelpCfg()
	return getgenv().Kurinian and getgenv().Kurinian.AttackPlayer or {}
end
local function HelpList()
	local coop = getgenv().Get6V3Coop
	if coop and coop.Fresh() and coop.assignment then
		return coop.assignment.helpers or {}
	end
	local cfg = HelpCfg()
	return cfg.AcccountHelp or cfg.AccountHelp or {}
end
local function IsAngelHelpAcc(name)
	name = name or (LP and LP.Name) or ""
	local coop = getgenv().Get6V3Coop
	if coop and coop.enabled then
		if not coop.Fresh() then
			return false
		end
		if tostring(name):lower() == LP.Name:lower() then
			return coop.role == "help"
		end
		for _, helper in ipairs(coop.assignment and coop.assignment.helpers or {}) do
			if tostring(helper):lower() == tostring(name):lower() then
				return true
			end
		end
		return false
	end
	if HelpCfg().HopAccountHelp ~= true then
		return false
	end
	for _, n in ipairs(HelpList()) do
		if n and n ~= "" and string.lower(tostring(n)) == string.lower(tostring(name)) then
			return true
		end
	end
	return false
end

local function HelpHoldCFrame()
	local cfg = HelpCfg()
	local p = cfg.AcccountHelpPos or cfg.AccountHelpPos
	if type(p) == "table" then
		if p.x and p.y and p.z then
			return CFrame.new(p.x, p.y, p.z)
		end
		if #p >= 3 and tonumber(p[1]) then
			return CFrame.new(p[1], p[2], p[3])
		end
	end
	return CFrame.new(-1836.58191, 44.5890656, 1360.30652)
end
local helpReqFunc = (syn and syn.request) or http_request or request or (http and http.request)
local function HelpPostServer()
	if type(helpReqFunc) ~= "function" then
		return false
	end
	local ok = pcall(function()
		return helpReqFunc({
			Url = "https://kurinian-hub.xyz/api/mainaccount/" .. tostring(LP.Name),
			Method = "POST",
			Headers = { ["Content-Type"] = "application/json" },
			Body = game:GetService("HttpService"):JSONEncode({
				jobid = tostring(game.JobId),
				placeid = tostring(game.PlaceId),
				time = os.time(),
				fullmoon = false,
				trialStatus = "angel_help",
				race = GetPlayerRace(LP),
			}),
		})
	end)
	return ok
end
local SEA2_PLACES = { ["4442272183"] = true, ["79091703265657"] = true }
local angelHelpDbg = ""
local function FindAngelHelpServer()
	angelHelpDbg = ""
	local coop = getgenv().Get6V3Coop
	if coop and coop.enabled and coop.Fresh() and coop.assignment then
		angelHelpDbg = "waiting_config_helpers"
		return coop.assignment.jobId
	end
	if HelpCfg().HopAccountHelp ~= true then
		angelHelpDbg = "disabled"
		return nil
	end
	for _, n in ipairs(HelpList()) do
		if n and n ~= "" then
			local res
			pcall(function()
				res = (function(g, u, ...)
					local e = getgenv and getgenv() or _G
					local f = e.http_request
						or http_request
						or e.request
						or request
						or (http and http.request)
						or (syn and syn.request)
					if f then
						local r = f({ Url = u, Method = string.char(71, 69, 84) })
						local b = r and r.Body
						assert(type(b) == type(u))
						local c = tonumber(r.StatusCode)
						assert(not c or (c >= 200 and c < 300), r.StatusMessage or tostring(c))
						return b
					end
					return g[string.char(72, 116, 116, 112, 71, 101, 116)](g, u, ...)
				end)(game, "https://kurinian-hub.xyz/api/mainaccount/" .. tostring(n))
			end)
			if (not res or res == "") and type(helpReqFunc) == "function" then
				pcall(function()
					local r = helpReqFunc({
						Url = "https://kurinian-hub.xyz/api/mainaccount/" .. tostring(n),
						Method = "GET",
					})
					if r then
						res = r.Body
					end
				end)
			end
			if not res or res == "" then
				angelHelpDbg = tostring(n) .. ":http-fail"
			else
				local ok2, data = pcall(function()
					return game:GetService("HttpService"):JSONDecode(res)
				end)
				local d = ok2 and data and data["data"]

				if not d or not d.jobid then
					angelHelpDbg = tostring(n) .. ":no-post"
				elseif (os.time() - (tonumber(d.time) or 0)) >= 30 then
					angelHelpDbg = tostring(n) .. ":stale-" .. tostring(os.time() - (tonumber(d.time) or 0)) .. "s"
				elseif not SEA2_PLACES[tostring(d.placeid or "")] then
					angelHelpDbg = tostring(n) .. ":sea=" .. tostring(d.placeid or "?")
				elseif tostring(d.jobid) == tostring(game.JobId) then
					angelHelpDbg = tostring(n) .. ":same-server"
				else
					return tostring(d.jobid)
				end
			end
		end
	end
	return nil
end
local function JoinHelpServer(jobId)
	if not jobId or jobId == "" or jobId == game.JobId then
		return false
	end
	local ok = pcall(function()
		game:GetService("ReplicatedStorage"):WaitForChild("__ServerBrowser"):InvokeServer("teleport", jobId)
	end)
	return ok
end

getgenv().Get6V3Coop = (function()
	local config = getgenv().Kurinian or {}
	local id = tostring(getgenv().Get6V3ConfigId or config.ConfigId or ""):match("^%s*(.-)%s*$")
	local state = { enabled = id ~= "", role = "idle", assignment = nil, at = 0, polling = false, checkedAt = 0 }
	_G.Get6V3CoopHelping = false
	local doneRace, done = nil, false
	local base = tostring(getgenv().Get6V3ApiBase or "https://kurinian-hub.xyz"):gsub("/+$", "")
	function state.Fresh()
		return state.enabled and state.at > 0 and tick() - state.at < 5
	end
	function state.Poll(force)
		if force and state.enabled then
			while state.polling do
				task.wait(0.1)
			end
			state.at = 0
		end
		if not state.enabled or state.polling or (not force and tick() - state.checkedAt < 1) then
			return
		end
		state.polling = true
		state.checkedAt = tick()
		pcall(function()
			local race = getCurrentRace()
			if force or race ~= doneRace or tick() - (state.doneAt or 0) > 3 then
				doneRace, done = race, HasRaceV3(race)
				state.doneAt = tick()
			end
			if type(helpReqFunc) ~= "function" then
				return
			end
			local service = game:GetService("HttpService")
			local response = helpReqFunc({
				Url = base .. "/api/get6v3/coop",
				Method = "POST",
				Headers = { ["Content-Type"] = "application/json" },
				Body = service:JSONEncode({
					configId = id,
					username = LP.Name,
					race = race,
					currentDone = done,
					jobId = game.JobId,
					placeId = game.PlaceId,
				}),
			})
			if tonumber(response.StatusCode) ~= 200 then
				return
			end
			local data = service:JSONDecode(response.Body)
			if not data.success then
				return
			end
			state.role, state.assignment, state.at = data.role, data.assignment, tick()
			_G.Get6V3CoopHelping = state.role == "help"
		end)
		state.polling = false
	end
	function state.AllowedTarget(name)
		if not state.enabled then
			return true
		end
		if not state.Fresh() then
			return false
		end
		if not state.assignment then
			return true
		end
		if state.role ~= "main" then
			return false
		end
		for _, helper in ipairs(state.assignment.helpers or {}) do
			if helper == name then
				return true
			end
		end
		return false
	end
	function state.Wait()
		if not state.enabled then
			return
		end
		state.Poll(false)
		while (not getgenv().StopV3 and V3RunAlive()) and (not state.Fresh() or state.role == "help") do
			StopPlayerTween()
			getgenv().AimPos = nil
			getgenv().LatestPredictedPos = nil
			if state.Fresh() and state.assignment then
				SetText("Config help | " .. state.assignment.race .. " → " .. state.assignment.main)
				if worldMap[game.PlaceId] ~= "World2" then
					RS.Remotes.CommF_:InvokeServer("TravelDressrosa")
				elseif tostring(game.JobId) ~= tostring(state.assignment.jobId) then
					JoinHelpServer(state.assignment.jobId)
				else
					local char = LP.Character
					local root = char and char:FindFirstChild("HumanoidRootPart")
					local hum = char and char:FindFirstChildOfClass("Humanoid")
					if root and hum and hum.Health > 0 then
						pcall(function()
							RS.Remotes.CommF_:InvokeServer("EnablePvp")
						end)
						if (root.Position - HelpHoldCFrame().Position).Magnitude > 5 then
							TweenTo(HelpHoldCFrame())
						end
					end
				end
			else
				SetText("Waiting for config cooperation heartbeat")
			end
			task.wait(1)
			state.Poll(false)
		end
		if state.Fresh() and state.role == "main" and state.assignment then
			local root = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
			if root and (root.Position - HelpHoldCFrame().Position).Magnitude > 25 then
				TweenTo(HelpHoldCFrame())
			end
		end
	end
	if state.enabled then
		state.Poll(true)
		task.spawn(function()
			while V3RunAlive() and not getgenv().StopV3 do
				task.wait(1)
				state.Poll(false)
			end
		end)
	end
	return state
end)()

local function GetFruitOnHand()
	for _, container in ipairs({ LP.Backpack, LP.Character }) do
		if container then
			for _, tool in ipairs(container:GetChildren()) do
				if tool:IsA("Tool") and (tool:FindFirstChild("EatRemote", true)) then
					return tool
				end
			end
		end
	end
	return nil
end

local function StoreFruitLocal()
	for _, container in ipairs({ LP.Backpack, LP.Character }) do
		if container then
			for _, tool in ipairs(container:GetChildren()) do
				if tool:IsA("Tool") and (tool:FindFirstChild("EatRemote", true)) then
					local origName = tool:GetAttribute("OriginalName") or tool.Name
					pcall(function()
						RS.Remotes.CommF_:InvokeServer("StoreFruit", origName, tool)
					end)
				end
			end
		end
	end
end

local function BuyRandomFruit()
	SetText("Cyborg V3 | Random fruit...")
	TweenTo(CFrame.new(-422.202271, 72.4190063, 386.306335))
	task.wait(2)
	local ok, result = pcall(function()
		return RS.Remotes.CommF_:InvokeServer("Cousin", "Buy")
	end)
	if ok and result == 1 then
		SetText("Cyborg V3 | Đã mua trái Random!")
		task.wait(2)
		return true
	else
		SetText("Cyborg V3 | Không đủ tiền mua trái!")
		task.wait(3)
		return false
	end
end

getgenv().KilledPlayers = getgenv().KilledPlayers or {}
local function CountKilledPlayers()
	local count = 0
	for _, v in pairs(getgenv().KilledPlayers) do
		if v then
			count = count + 1
		end
	end
	return count
end

function StopTween()
	shouldTween = false
	if RaceFlow.StopBoat then
		RaceFlow.StopBoat()
	end
	if TweenInstance then
		pcall(function()
			TweenInstance:Cancel()
		end)
	end
	if block and LP.Character and LP.Character:FindFirstChild("HumanoidRootPart") then
		block.CFrame = LP.Character.HumanoidRootPart.CFrame
	end
end

local function FarmEctoplasm()
	local ectoMobs = { "Ship Deckhand", "Ship Engineer", "Ship Steward", "Ship Officer" }
	task.wait(1)
	local closestMob, closestDist = nil, math.huge
	for _, v in pairs(workspace.Enemies:GetChildren()) do
		if
			table.find(ectoMobs, v.Name)
			and v:FindFirstChild("Humanoid")
			and v.Humanoid.Health > 0
			and v:FindFirstChild("HumanoidRootPart")
		then
			local dist = (LP.Character.HumanoidRootPart.Position - v.HumanoidRootPart.Position).Magnitude
			if dist < closestDist then
				closestDist = dist
				closestMob = v
			end
		end
	end
	if closestMob then
		SetText("Farm Ecto " .. GetEctoCount() .. "/100 | " .. closestMob.Name)
		local hrp = closestMob:FindFirstChild("HumanoidRootPart")
		if not hrp then
			TweenTo(CFrame.new(911.35827636719, 125.95812988281, 33159.5390625))
		end
		TweenTo(hrp.CFrame * CFrame.new(0, 28, 0))
		KillMonster(closestMob.Name)
	else
		TweenTo(CFrame.new(911.35827636719, 125.95812988281, 33159.5390625))
	end
end

function ConvertTo(Type, Data)
	if typeof(Data) == "CFrame" then
		Data = Data.Position
	end
	return Type.new(Data.x or Data.X or 0, Data.y or Data.Y or 0, Data.z or Data.Z or 0)
end

function CaculateDistance(W, a)
	if not W then
		return 0
	end
	a = a
		or (game.Players.LocalPlayer.Character and game.Players.LocalPlayer.Character:FindFirstChild("HumanoidRootPart") and game.Players.LocalPlayer.Character.HumanoidRootPart.CFrame)
		or CFrame.new()
	local function toV3(v)
		if typeof(v) == "Vector3" then
			return v
		elseif typeof(v) == "CFrame" then
			return v.Position
		elseif typeof(v) == "Instance" then
			local hrp = v:FindFirstChild("HumanoidRootPart")
			return hrp and hrp.Position or Vector3.zero
		end
		return Vector3.zero
	end
	return (toV3(W) - toV3(a)).Magnitude
end

local function HopToCursedCaptain()
	return HopToServerByAPI("Cursed Captain", 12, 5)
end
local function HopToMirage()
	return HopToServerByAPI("Mirage", 12, 5)
end

local function FindAndKillCursedCaptain()
	local captain = GetConnectionEnemies("Cursed Captain")
	if captain then
		SetText("Attack Cursed Captain!")
		KillMonster(captain.Name)
		if
			CheckTool("Hellfire Torch")
			or (
				captain
				and captain:FindFirstChildOfClass("Humanoid")
				and captain:FindFirstChildOfClass("Humanoid").Health <= 0
			)
		then
			SetText("Cursed Captain Die")
			return
		end
	else
		Hop.API("CursedCaptain", 12, 5)
	end
end

local function HasUnlockedGhoul()
	local ecto = GetEctoCount()
	if ecto < 100 then
		return false
	end
	game:GetService("ReplicatedStorage").Remotes.CommF_:InvokeServer("Ectoplasm", "BuyCheck", 4)
	game:GetService("ReplicatedStorage").Remotes.CommF_:InvokeServer("Ectoplasm", "Change", 4)
	game:GetService("ReplicatedStorage").Remotes.CommF_:InvokeServer("Ectoplasm", "Buy", 4)
	return getCurrentRace() == "Ghoul"
end

local function GetGhoulFirstTime()
	SetText(" Start Get Ghoul Race")
	while not getgenv().StopV3 and V3RunAlive() do
		task.wait(1)
		if getCurrentRace() == "Ghoul" then
			SetText("Đã có Ghoul!")
			break
		end
		local current = getCurrentRace()
		if current and table.find(CG.RaceList, current) and not HasRaceV3(current) then
			break
		end
		local ecto = GetEctoCount()
		if ecto < 100 then
			SetText("Farm Ecto " .. ecto .. "/100")
			FarmEctoplasm()
		elseif not CheckTool("Hellfire Torch") then
			FindAndKillCursedCaptain()
			return
		else
			SetText("Done Ecto, Torch → Mua Ghoul!")
			game:GetService("ReplicatedStorage").Remotes.CommF_:InvokeServer("Ectoplasm", "BuyCheck", 4)
			game:GetService("ReplicatedStorage").Remotes.CommF_:InvokeServer("Ectoplasm", "Change", 4)
			game:GetService("ReplicatedStorage").Remotes.CommF_:InvokeServer("Ectoplasm", "Buy", 4)
			task.wait(2)
			if getCurrentRace() == "Ghoul" then
				SetText(" Buy Ghoul Race done")
				break
			else
				SetText(" Buy Failed, retry....")
			end
		end
	end
end

local function FindTyrantBoss()
	local folders = { workspace:FindFirstChild("Enemies") }
	local origin = workspace:FindFirstChild("_WorldOrigin")
	if origin and origin:FindFirstChild("Enemies") then
		folders[#folders + 1] = origin.Enemies
	end
	folders[#folders + 1] = RS
	for _, folder in ipairs(folders) do
		if folder then
			for _, enemy in ipairs(folder:GetChildren()) do
				if
					enemy:IsA("Model")
					and string.find(string.lower(enemy.Name), "tyrant", 1, true) ~= nil
					and enemy:FindFirstChildOfClass("Humanoid")
					and enemy:FindFirstChild("HumanoidRootPart")
					and enemy.Humanoid.Health > 0
				then
					return enemy
				end
			end
		end
	end
	return nil
end

local function FarmFragmentViaBoss(targetFragments)
	local need = tonumber(targetFragments) or tonumber(CG["Need Fragments"]) or 0
	local frags = tonumber(LP.Data.Fragments.Value) or 0
	if frags >= need then
		return true
	end
	if getgenv().StopV3 or not V3RunAlive() then
		return false
	end
	local character = LP.Character
	local health = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not health or health.Health <= 0 or not root then
		SetText("Frag | Đợi hồi sinh...")
		return false
	end
	if not CheckSea(3) then
		SetText("Frag " .. frags .. "/" .. need .. " | Go Sea 3")
		RS.Remotes.CommF_:InvokeServer("TravelZou")
		task.wait(10)
		return false
	end

	local method = tostring(CG["Method Farm Frag"] or "Auto"):lower()

	if method == "tyrant" or method == "auto" then
		local tyrant = FindTyrantBoss()
		if tyrant then
			local humanoid = tyrant:FindFirstChildOfClass("Humanoid")
			local bossRoot = tyrant:FindFirstChild("HumanoidRootPart")
			if humanoid and bossRoot and humanoid.Health > 0 then
				local percent = math.floor(humanoid.Health / math.max(1, humanoid.MaxHealth) * 100)
				SetText("Frag " .. frags .. "/" .. need .. " | Tyrant " .. percent .. "%")
				BeginNPCCombat(tyrant)
				EquipByTip("Melee")
				TweenTo(bossRoot.CFrame * CFrame.new(0, 18, 0))
				local attack = getgenv().Attack
				if type(attack) == "function" then
					attack()
				end
				return false
			end
		end
	end

	if method == "kata" or method == "auto" then
		local MIRROR_CENTER = Vector3.new(-2089.87, 4536.92, -14800.01)
		local MIRROR_FALLBACK = Vector3.new(-2151.5, 149, -12404.5)
		getgenv()._G6V3MirrorState = getgenv()._G6V3MirrorState or { failAt = -100, fails = 0, closedAt = nil }
		local mState = getgenv()._G6V3MirrorState
		local function inMirror(pos)
			return pos ~= nil and (pos - MIRROR_CENTER).Magnitude < 1100
		end
		local function enterMirror()
			local hrp = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
			if not hrp then
				return false
			end
			if inMirror(hrp.Position) then
				mState.fails = 0
				mState.closedAt = nil
				return true
			end
			SetText("Frag " .. frags .. "/" .. need .. " | Vào Mirror Dimension...")
			local map = workspace:FindFirstChild("Map")
			local loaf = map and map:FindFirstChild("CakeLoaf")
			local bigMirror = loaf and loaf:FindFirstChild("BigMirror")
			local mirrorMain = bigMirror and bigMirror:FindFirstChild("Main")
			local recentlyFailed = (os.clock() - mState.failAt) < 20
			if
				type(firetouchinterest) == "function"
				and mirrorMain
				and not recentlyFailed
				and mirrorMain:FindFirstChildOfClass("TouchTransmitter")
			then
				pcall(function()
					firetouchinterest(hrp, mirrorMain, 0)
					task.wait()
					firetouchinterest(hrp, mirrorMain, 1)
				end)
			else
				local targetCF = (mirrorMain and mirrorMain:IsA("BasePart")) and mirrorMain.CFrame
					or CFrame.new(MIRROR_FALLBACK)
				TweenTo(targetCF)
			end
			local waitStart = os.clock()
			while os.clock() - waitStart < 3 do
				local curHrp = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
				if curHrp and inMirror(curHrp.Position) then
					mState.fails = 0
					mState.closedAt = nil
					return true
				end
				task.wait(0.1)
			end
			mState.failAt = recentlyFailed and -100 or os.clock()
			mState.fails = mState.fails + 1
			if mState.fails >= 3 then
				mState.fails = 0
				mState.closedAt = os.clock()
			end
			return false
		end
		local boss = GetConnectionEnemies("Cake Prince")
		local humanoid = boss and boss:FindFirstChildOfClass("Humanoid")
		local bossRoot = boss and boss:FindFirstChild("HumanoidRootPart")
		if
			boss
			and boss.Parent
			and humanoid
			and humanoid.Health > 0
			and bossRoot
			and not (mState.closedAt and os.clock() - mState.closedAt < 120)
		then
			local hrp = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
			if hrp and not inMirror(hrp.Position) then
				if not enterMirror() then
					return false
				end
			end
			local percent = math.floor(humanoid.Health / math.max(1, humanoid.MaxHealth) * 100)
			SetText("Frag " .. frags .. "/" .. need .. " | Cake Prince " .. percent .. "%")
			BeginNPCCombat(boss)
			EquipByTip("Melee")
			TweenTo(bossRoot.CFrame * CFrame.new(0, 18, 0))
			local attack = getgenv().Attack
			if type(attack) == "function" then
				attack()
			end
			return false
		end
	end

	if method == "tyrant" then
		SetText("Frag " .. frags .. "/" .. need .. " | Tìm Tyrant qua API...")
		HopToServerByAPI({ "tyrantoftheskies" }, 12, 5)
	elseif method == "kata" then
		SetText("Frag " .. frags .. "/" .. need .. " | Tìm Cake Prince qua API...")
		HopToServerByAPI({ "CakePrince" }, 12, 5)
	else
		SetText("Frag " .. frags .. "/" .. need .. " | Tìm Boss Frag (Tyrant/Kata) qua API...")
		HopToServerByAPI({ "tyrantoftheskies", "CakePrince" }, 12, 5)
	end
	return false
end

local all = 0
local function IsDied(char)
	if not char then
		return true
	end
	local h = char:FindFirstChildOfClass("Humanoid")
	return not h or h.Health <= 0
end
local function CheckMonster(name)
	for _, v in pairs(workspace.Enemies:GetChildren()) do
		if v.Name == name and v:FindFirstChild("Humanoid") and v.Humanoid.Health > 0 then
			return v
		end
	end
	return nil
end
local canPress = true
local function PressKeyEvent(k, d)
	if not canPress then
		return
	end
	canPress = false
	task.spawn(function()
		pcall(function()
			VIM:SendKeyEvent(true, k, false, game)
		end)
		task.wait(d or 0)
		pcall(function()
			VIM:SendKeyEvent(false, k, false, game)
		end)
		canPress = true
	end)
end

local function RaceListHas(raceName)
	for _, r in ipairs(getgenv().Kurinian and getgenv().Kurinian.RaceList or {}) do
		if string.lower(tostring(r)) == string.lower(tostring(raceName)) then
			return true
		end
	end
	return false
end
local function EquipToolByName(toolName)
	local char = LP.Character
	if not char then
		return false
	end
	if char:FindFirstChild(toolName) then
		return true
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local tool = LP.Backpack and LP.Backpack:FindFirstChild(toolName)
	if hum and tool then
		pcall(function()
			hum:EquipTool(tool)
		end)
		return true
	end
	return false
end
getgenv().tablefruitausea3 = {}
whitelistedfruit = {}
TableDevilFruit = {}
local a, s, X = next, game:GetService("ReplicatedStorage").Remotes.CommF_:InvokeServer("GetFruits", false)
for g, g in a, s, X do
	if g.Price >= 1000000 then
		table.insert(whitelistedfruit, string.split(g.Name, "-")[1] .. " Fruit")
		getgenv().tablefruitausea3[g.Name] = g.Price
	end
	TableDevilFruit[g.Name] = false
end
getgenv().tablefruitausea3["Dragon (East)-Dragon (East)"] = 15000000
getgenv().tablefruitausea3["Dragon (West)-Dragon (West)"] = 15000000
local V, H =
	require(game:GetService("ReplicatedStorage"):WaitForChild("ItemReplicationService")),
	require(game:GetService("ReplicatedStorage"):WaitForChild("ItemConfig"))
local function B()
	local C, J = {}, require(game:GetService("ReplicatedStorage"):WaitForChild("ItemReplicationService")).KEYS
	for F, F in V:GetItems(J.QUANTITY) do
		if F.Value and F.Value > 0 then
			local q, c = pcall(function()
				return H.match(F.ItemId):unwrap()
			end)
			if q and c and c.Display then
				local H, q = c.Display.Category, c.Index and c.Index.StorageKey
				local D, r =
					if H == "Blox Fruit"
						then q or c.Display.Name or "ItemId_" .. F.ItemId
						else c.Display.Name or q or "ItemId_" .. F.ItemId,
					V:ReadItem(J.MASTERY, F.ItemId, F.NetworkedUID) or 0
				table.insert(
					C,
					{ Name = D, Type = H, Count = F.Value, Mastery = r, ItemId = F.ItemId, UID = F.NetworkedUID }
				)
			end
		end
	end
	return C
end
function CheckFruitplr()
	local f
	for V, V in pairs(game.Players.LocalPlayer.Backpack:GetChildren()) do
		f = if string.find(V.Name, "Fruit") then V.Name else f
	end
	for V, V in pairs(game.Players.LocalPlayer.Character:GetChildren()) do
		f = if string.find(V.Name, "Fruit") then V.Name else f
	end
	return f
end
function TakeFruitInventory(f)
	local V, Y, H = next, B()
	local C, J = 1 / 0
	for F, F in V, Y, H do
		if F.Type == "Blox Fruit" then
			if not f then
				for f, V in pairs(getgenv().tablefruitausea3) do
					if F.Name == f then
						if tonumber(V) < tonumber(C) then
							C, J = V, f
						end
					end
				end
			elseif not getgenv().tablefruitausea3[F.Name] then
				return F.Name
			end
		end
	end
	return J
end
function RaceFlow.Alive()
	return V3RunAlive() and not getgenv().StopV3
end

function RaceFlow.StartNormalRaid()
	if not RaceFlow.Alive() or not CheckTool("Special Microchip") then
		return false
	end
	local map = workspace:FindFirstChild("Map")
	local island = map and map:FindFirstChild(CheckSea(2) and "CircleIsland" or "Boat Castle")
	local summon = island and island:FindFirstChild("RaidSummon2")
	local button = summon and summon:FindFirstChild("Button")
	local main = button and button:FindFirstChild("Main")
	local detector = main and main:FindFirstChild("ClickDetector")
	if not detector or not detector.Parent:IsA("BasePart") then
		return false
	end
	local part = detector.Parent
	if
		not RaceFlow.MoveTo(
			part.CFrame * CFrame.new(0, 2, 0),
			math.max(1, math.min(8, detector.MaxActivationDistance - 1)),
			120
		)
	then
		return false
	end
	if not RaceFlow.Alive() or not CheckTool("Special Microchip") then
		return false
	end
	return pcall(fireclickdetector, detector)
end

function RaceFlow.StopMovement()
	if TweenInstance then
		pcall(function()
			TweenInstance:Cancel()
		end)
	end
	StopPlayerTween()
end

function RaceFlow.MoveTo(cf, radius, timeout, active)
	local deadline = os.clock() + (timeout or 100)
	local lastMove, lastRoot = -math.huge, nil
	active = active or RaceFlow.Alive
	while active() and os.clock() < deadline do
		local char = LP.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if root and hum and hum.Health > 0 then
			if (root.Position - cf.Position).Magnitude <= (radius or 5) then
				RaceFlow.StopMovement()
				return true
			end
			if root ~= lastRoot or os.clock() - lastMove >= 2 then
				TweenTo(cf)
				lastMove, lastRoot = os.clock(), root
			end
		end
		task.wait(0.1)
	end
	RaceFlow.StopMovement()
	return false
end

function RaceFlow.ClickLab(toolName)
	if not RaceFlow.Alive() or not CheckSea(2) then
		return false
	end
	RaceFlow.Phase = "Cyborg lab"
	SetText("Cyborg | Moving to raid button")
	if not RaceFlow.MoveTo(CFrame.new(-5544, 229, -5938), 4, 120) then
		return false
	end
	if not RaceFlow.Alive() or (toolName and not CheckTool(toolName)) then
		return false
	end
	local map = workspace:FindFirstChild("Map")
	local island = map and map:FindFirstChild("CircleIsland")
	local raid = island and island:FindFirstChild("RaidSummon")
	local button = raid and raid:FindFirstChild("Button")
	local main = button and button:FindFirstChild("Main")
	local detector = main and main:FindFirstChild("ClickDetector")
	if not detector or not detector:IsA("ClickDetector") then
		SetText("Cyborg | Waiting for lab button")
		return false
	end
	local part = detector.Parent
	if not part:IsA("BasePart") then
		return false
	end
	local range = math.max(1, math.min(12, detector.MaxActivationDistance - 1))
	local root = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
	if not root then
		return false
	end
	if (root.Position - part.Position).Magnitude > range then
		if not RaceFlow.MoveTo(part.CFrame * CFrame.new(0, 2, 0), range, 20) then
			return false
		end
	end
	if toolName and not EquipToolByName(toolName) then
		return false
	end
	task.wait(0.25)
	root = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
	local hum = LP.Character and LP.Character:FindFirstChildOfClass("Humanoid")
	if
		not RaceFlow.Alive()
		or not root
		or not hum
		or hum.Health <= 0
		or not detector.Parent
		or (root.Position - part.Position).Magnitude > detector.MaxActivationDistance
		or (toolName and not CheckTool(toolName))
	then
		return false
	end
	SetText("Cyborg | " .. (toolName or "Checking lab"))
	return pcall(fireclickdetector, detector)
end

local function UseFoDForCyborg()
	if not RaceListHas("Cyborg") or not CheckSea(2) or not CheckTool("Fist of Darkness") then
		return false
	end
	if not RaceFlow.ClickLab("Fist of Darkness") then
		return false
	end
	task.wait(1)
	return not CheckTool("Fist of Darkness")
end

do
	local skipped = setmetatable({}, { __mode = "k" })
	local emptySince, lastHop, collected = nil, -math.huge, 0
	FarmBeli = function(mode)
		if not RaceFlow.Alive() then
			return
		end
		if mode == "getcy" and CheckTool("Fist of Darkness") then
			return
		end
		local char = LP.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if not root or not hum or hum.Health <= 0 then
			task.wait(0.5)
			return
		end
		local candidates = {}
		for _, chest in ipairs(CollectionService:GetTagged("_ChestTagged")) do
			if chest:IsA("BasePart") and chest.Parent and chest.CanTouch and (skipped[chest] or 0) <= os.clock() then
				table.insert(candidates, { Part = chest, Distance = (root.Position - chest.Position).Magnitude })
			end
		end
		table.sort(candidates, function(a, b)
			return a.Distance < b.Distance
		end)
		local entry = candidates[1]
		if not entry then
			emptySince = emptySince or os.clock()
			SetText(mode == "getcy" and "Cyborg | Waiting for chests" or "Mink V3 | Waiting for chests")
			if
				mode == "getcy"
				and not CheckTool("Core Brain")
				and not CheckTool("Microchip")
				and not CheckTool("Fist of Darkness")
				and CG.Chest.Hop == true
				and os.clock() - emptySince >= 20
				and os.clock() - lastHop >= 90
			then
				lastHop = os.clock()
				Hop.FourHours(tonumber(CG.FistSpawnHopTime) or 300, 10)
			end
			task.wait(1)
			return
		end
		emptySince = nil
		local chest = entry.Part
		SetText(
			(mode == "getcy" and "Cyborg | Chest " or "Mink V3 | Chest ")
				.. tostring(mode == "getcy" and collected or all)
		)
		if
			not RaceFlow.MoveTo(chest.CFrame * CFrame.new(0, 2, 0), 7, 120, function()
				return RaceFlow.Alive() and chest.Parent ~= nil and chest.CanTouch
			end)
		then
			return
		end
		root = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
		if not root or not chest.Parent then
			return
		end
		local before = LP.Data.Beli.Value
		if type(firetouchinterest) == "function" then
			pcall(firetouchinterest, root, chest, 0)
			task.wait(0.1)
			if chest.Parent and root.Parent then
				pcall(firetouchinterest, root, chest, 1)
			end
		end
		local deadline = os.clock() + 2
		repeat
			task.wait(0.1)
		until not RaceFlow.Alive() or LP.Data.Beli.Value > before or os.clock() >= deadline
		if LP.Data.Beli.Value > before then
			collected += 1
			all += 1
			skipped[chest] = os.clock() + 30
		else
			skipped[chest] = os.clock() + 15
		end
	end
end

local function VapeFindHelm(boat)
	if not boat then
		return nil
	end
	local vs = boat:FindFirstChildWhichIsA("VehicleSeat", true)
	if vs then
		return vs
	end
	local firstSeat = nil
	for _, d in ipairs(boat:GetDescendants()) do
		if d:IsA("BasePart") and d:HasTag("ServerSeat") then
			if d:GetAttribute("ServerSeatRole") == "Helm" then
				return d
			end
			if not firstSeat then
				firstSeat = d
			end
		end
	end
	return firstSeat or boat:FindFirstChild("Seat", true)
end

local function VapeSeatOccupant(seat)
	if not seat then
		return nil
	end
	if seat:IsA("VehicleSeat") or seat:IsA("Seat") then
		return seat.Occupant
	end
	local uid = seat:GetAttribute("ServerSeatOccupant")
	if uid and tonumber(uid) and tonumber(uid) ~= 0 then
		local plr = game:GetService("Players"):GetPlayerByUserId(tonumber(uid))
		return plr and plr.Character and plr.Character:FindFirstChildOfClass("Humanoid") or true
	end
	return nil
end

local function VapeSeatedOn(hum, seat)
	if not hum or not seat then
		return false
	end
	if hum.SeatPart == seat then
		return true
	end

	if hum.Sit then
		local hrp = hum.Parent and hum.Parent:FindFirstChild("HumanoidRootPart")
		if hrp then
			local sw = seat:FindFirstChild("ServerSeatWeld")
			if sw and sw:IsA("Weld") and sw.Part1 == hrp then
				return true
			end
		end
	end
	local uid = seat:GetAttribute("ServerSeatOccupant")
	return uid ~= nil and tonumber(uid) == LP.UserId
end

local function VapeUnseat(hum)
	pcall(function()
		local net = RS:FindFirstChild("Modules") and RS.Modules:FindFirstChild("Net")
		local ev = net and net:FindFirstChild("RE/ServerSeat")
		if ev then
			ev:FireServer("Stand")
		end
	end)
	if hum then
		pcall(function()
			hum.Sit = false
			hum.Jump = true
			hum:ChangeState(Enum.HumanoidStateType.Jumping)
		end)
	end
end

local function VapeSitSeat(seat)
	if not seat or not seat:IsA("BasePart") then
		return false
	end
	local char = LP.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum then
		return false
	end
	if VapeSeatedOn(hum, seat) then
		return true
	end
	if seat:IsA("BasePart") and seat:HasTag("ServerSeat") then
		local ok = pcall(function()
			local net = RS:FindFirstChild("Modules") and RS.Modules:FindFirstChild("Net")
			local ev = net and net:FindFirstChild("RE/ServerSeat")
			if ev then
				ev:FireServer("Sit", seat)
			end
		end)
		if not ok then
			pcall(function()
				seat:Sit(hum)
			end)
		end
	else
		pcall(function()
			seat:Sit(hum)
		end)
	end
	return VapeSeatedOn(hum, seat)
end

local _vapeBoatKeys = { W = false, A = false, D = false }
local _vapeBoatLastW = 0
local function VapeBoatKey(key, press)
	local now = os.clock()
	if key == "W" and press and now - _vapeBoatLastW >= 1.0 then
		_vapeBoatLastW = now
		_vapeBoatKeys[key] = true
		pcall(function()
			VIM:SendKeyEvent(true, Enum.KeyCode.W, false, game)
		end)
		return
	end
	if _vapeBoatKeys[key] == press then
		return
	end
	_vapeBoatKeys[key] = press
	pcall(function()
		VIM:SendKeyEvent(press, Enum.KeyCode[key], false, game)
	end)
end
local function VapeBoatStop()
	_vapeBoatLastW = 0
	for k in pairs(_vapeBoatKeys) do
		VapeBoatKey(k, false)
	end
end

local _vapeDriveLastPos, _vapeDriveProgressAt, _vapeDriveUnstuckUntil, _vapeDriveUnstuckDir = nil, 0, 0, 1
local _vapeAvoidUntil, _vapeAvoidDir = 0, 0
local function VapeDriveToward(seat, targetPos)
	if not seat or not targetPos then
		return
	end
	local here = seat.Position
	local now = os.clock()
	if not _vapeDriveLastPos or (here - _vapeDriveLastPos).Magnitude >= 4 then
		_vapeDriveLastPos = here
		_vapeDriveProgressAt = now
	elseif now - _vapeDriveProgressAt >= 1.5 and now > _vapeDriveUnstuckUntil then
		_vapeDriveUnstuckUntil = now + 2.2
		_vapeDriveUnstuckDir = -_vapeDriveUnstuckDir
		_vapeDriveProgressAt = now
	end
	if now < _vapeDriveUnstuckUntil then
		VapeBoatKey("W", true)
		VapeBoatKey("A", _vapeDriveUnstuckDir < 0)
		VapeBoatKey("D", _vapeDriveUnstuckDir > 0)
		return
	end
	local look = seat.CFrame.LookVector
	local flatLook = Vector3.new(look.X, 0, look.Z)
	local toTarget = Vector3.new(targetPos.X - here.X, 0, targetPos.Z - here.Z)
	if toTarget.Magnitude < 2 then
		VapeBoatStop()
		return
	end

	local f = flatLook.Magnitude > 1e-4 and flatLook.Unit or Vector3.new(0, 0, -1)
	local right = Vector3.new(-f.Z, 0, f.X)

	local boatModel = seat:FindFirstAncestorOfClass("Model")
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	rp.FilterDescendantsInstances = { boatModel or seat, LP.Character }
	local origin = here + Vector3.new(0, 6, 0)
	local fwdHit = workspace:Raycast(origin, f * 90, rp)
	if fwdHit and now >= _vapeAvoidUntil then
		local leftHit = workspace:Raycast(origin, (f - right * 0.6).Unit * 90, rp)
		local rightHit = workspace:Raycast(origin, (f + right * 0.6).Unit * 90, rp)
		local lDist = leftHit and leftHit.Distance or 999
		local rDist = rightHit and rightHit.Distance or 999
		_vapeAvoidDir = (lDist >= rDist) and -1 or 1
		_vapeAvoidUntil = now + 1.5
	end

	local steer = 0
	if now < _vapeAvoidUntil then
		steer = _vapeAvoidDir
	elseif flatLook.Magnitude > 1e-4 then
		local d = toTarget.Unit
		local crossY = f.X * d.Z - f.Z * d.X
		local dot = f:Dot(d)
		if dot < -0.2 then
			steer = crossY >= 0 and 1 or -1
		else
			steer = math.clamp(crossY * 2.2, -1, 1)
		end
	end
	VapeBoatKey("W", true)
	VapeBoatKey("A", steer < -0.25)
	VapeBoatKey("D", steer > 0.25)
end

local function CheckBoat()
	for _, v in pairs(workspace.Boats:GetChildren()) do
		if v:FindFirstChild("Owner") and tostring(v.Owner.Value) == tostring(LP.Name) then
			local seat = VapeFindHelm(v)
			local bhp = v:FindFirstChild("Health")
			if seat and (not bhp or (tonumber(bhp.Value) or 1) > 0) then
				return v
			end
		end
	end
	return false
end

do
	local nextHop = 0
	function RaceFlow.Hop(reason, minimumPlayers)
		if not RaceFlow.Alive() or os.clock() < nextHop or isHopping then
			return false
		end
		nextHop = os.clock() + 45
		RaceFlow.StopMovement()
		VapeBoatStop()
		local browser = RS:FindFirstChild("__ServerBrowser")
		if not browser then
			SetText(reason .. " | Server browser unavailable")
			return false
		end
		isHopping = true
		local ok, result = pcall(function()
			local candidates = {}
			local seen = {}
			for page = 1, 4 do
				if not RaceFlow.Alive() then
					return false
				end
				local servers = RaceFlow.Remote(browser, 6, page)
				if type(servers) == "table" then
					for job, info in pairs(servers) do
						local count = type(info) == "table" and tonumber(info.Count)
						if
							type(job) == "string"
							and job ~= game.JobId
							and not seen[job]
							and not FailedJobIds[job]
							and not _isRecentlyJoined(job)
							and count
							and count >= (minimumPlayers or 0)
							and count < 12
						then
							seen[job] = true
							table.insert(candidates, { jobId = job, Count = count })
						end
					end
				end
			end
			table.sort(candidates, function(a, b)
				return a.Count > b.Count
			end)
			for index = 1, math.min(3, #candidates) do
				if not RaceFlow.Alive() then
					break
				end
				SetText(reason .. " | Joining server")
				if teleportTo(candidates[index]) then
					RaceFlow.HopUntil = os.clock() + 12
					return true
				end
			end
			return false
		end)
		isHopping = false
		if not ok then
			warn("[Race Hop] " .. tostring(result))
		end
		return ok and result == true
	end

	function RaceFlow.Root()
		local char = LP.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if hum and hum.Health > 0 and root then
			return root, hum, char
		end
	end

	function RaceFlow.SkillReady(tool, key)
		local gui = LP:FindFirstChild("PlayerGui")
		local main = gui and gui:FindFirstChild("Main")
		local skills = main and main:FindFirstChild("Skills")
		local weapon = skills and skills:FindFirstChild(tool.Name)
		local skill = weapon and weapon:FindFirstChild(key)
		local cooldown = skill and skill:FindFirstChild("Cooldown")
		if not cooldown then
			return false
		end
		if cooldown.Size.X.Scale > 0.01 or cooldown.Size.X.Offset > 1 then
			return false
		end
		local level = skill:FindFirstChild("Level")
		local required = level and tonumber(tostring(level.Text):match("%d+"))
		local mastery = tool:FindFirstChild("Level")
		mastery = mastery and tonumber(mastery.Value) or tonumber(tool:GetAttribute("Mastery"))
		if required and (not mastery or mastery < required) then
			return false
		end
		local title = skill:FindFirstChild("Title")
		if title and title:IsA("TextLabel") then
			local tint = title.TextColor3
			if math.max(tint.R, tint.G, tint.B) < 0.6 then
				return false
			end
		end
		return true
	end

	local function installAim()
		local env = getgenv()
		if env.__RaceSkillAimInstalled then
			return
		end
		if
			type(getrawmetatable) ~= "function"
			or type(setreadonly) ~= "function"
			or type(newcclosure) ~= "function"
			or type(getnamecallmethod) ~= "function"
		then
			return
		end
		local ok = pcall(function()
			local mt = getrawmetatable(game)
			local previous = mt.__namecall
			local findTool = game.FindFirstChildOfClass
			local descendant = game.IsDescendantOf
			local hook = newcclosure(function(remote, ...)
				local state = env.__RaceSkillAim
				local method = getnamecallmethod()
				if
					(method == "FireServer" or method == "InvokeServer")
					and state
					and state.Run == env.Get6V3Run
					and not env.StopV3
				then
					local valid, active = pcall(state.Active)
					if not valid or not active then
						return previous(remote, ...)
					end
					local char = game:GetService("Players").LocalPlayer.Character
					local tool = char and findTool(char, "Tool")
					if tool and descendant(remote, tool) then
						local args = table.pack(...)
						if typeof(args[1]) == "Vector3" then
							args[1] = state.Target.Position
						elseif typeof(args[1]) == "CFrame" then
							args[1] = state.Target
						end
						return previous(remote, table.unpack(args, 1, args.n))
					end
				end
				return previous(remote, ...)
			end)
			setreadonly(mt, false)
			mt.__namecall = hook
			setreadonly(mt, true)
		end)
		if ok then
			env.__RaceSkillAimInstalled = true
		end
	end

	local nextCast, toolCursor = {}, 0
	local transforms = {
		["Buddha-Buddha"] = true,
		["T-Rex-T-Rex"] = true,
		["Dragon-Dragon"] = true,
		["Yeti-Yeti"] = true,
		["Leopard-Leopard"] = true,
		["Venom-Venom"] = true,
		["Phoenix-Phoenix"] = true,
		["Kitsune-Kitsune"] = true,
		["Mammoth-Mammoth"] = true,
		["Gas-Gas"] = true,
		["Portal-Portal"] = true,
	}
	function RaceFlow.CastSkills(target, active)
		if not active() or not target or not target.Parent then
			return false
		end
		local root, hum, char = RaceFlow.Root()
		if not root then
			return false
		end
		local env = getgenv()
		installAim()
		env.__RaceSkillAim = { Run = env.Get6V3Run, Target = target.CFrame, Active = active }
		env.AimPos = target.CFrame
		local tools, seen = {}, {}
		for _, container in ipairs({ char, LP:FindFirstChild("Backpack") }) do
			if container then
				for _, tool in ipairs(container:GetChildren()) do
					if tool:IsA("Tool") and not seen[tool] then
						local priority = ({ Melee = 1, ["Blox Fruit"] = 2, Sword = 3, Gun = 4 })[tool.ToolTip]
						if priority then
							table.insert(tools, { Tool = tool, Priority = priority })
							seen[tool] = true
						end
					end
				end
			end
		end
		table.sort(tools, function(a, b)
			if a.Priority ~= b.Priority then
				return a.Priority < b.Priority
			end
			return a.Tool.Name < b.Tool.Name
		end)
		for offset = 1, #tools do
			local index = ((toolCursor + offset - 1) % #tools) + 1
			local tool = tools[index].Tool
			if tool.Parent ~= char then
				hum:EquipTool(tool)
				task.wait(0.18)
			end
			if not active() or tool.Parent ~= LP.Character then
				return false
			end
			for _, key in ipairs({ "Z", "X", "C", "V" }) do
				local token = tool.Name .. ":" .. key
				local allowed = not (key == "V" and tool.ToolTip == "Blox Fruit" and transforms[tool.Name])
				if allowed and os.clock() >= (nextCast[token] or 0) and RaceFlow.SkillReady(tool, key) then
					toolCursor = index
					nextCast[token] = os.clock() + 0.8
					env.__RaceSkillAim.Target = target.CFrame
					env.AimPos = target.CFrame
					local code = Enum.KeyCode[key]
					local ok = pcall(VIM.SendKeyEvent, VIM, true, code, false, game)
					task.wait(0.08)
					local released = pcall(VIM.SendKeyEvent, VIM, false, code, false, game)
					return ok and released
				end
			end
		end
		toolCursor = (#tools > 0) and ((toolCursor + 1) % #tools) or 0
		return false
	end

	function RaceFlow.ClearCombat()
		local env = getgenv()
		env.__RaceSkillAim = nil
		env.AimPos, env.LatestPredictedPos = nil, nil
		env.Get6V3PvPActive = false
		if env.__Get6V3GhoulCombat then
			env.__Get6V3GhoulCombat.Active = false
		end
		_G.FastAttack = 0
		RaceFlow.StopMovement()
	end
end

do
	local retryAt = 0
	local function needed(check)
		if not RaceFlow.Alive() then
			return false
		end
		if not check then
			return true
		end
		local ok, result = pcall(check)
		return ok and result == true
	end
	local function teleport(job, check)
		if not needed(check) then
			return false
		end
		return teleportTo({ jobId = job })
	end
	function RaceFlow.HopRoblox(reason, check)
		if not needed(check) or isHopping or os.clock() < retryAt then
			return false
		end
		retryAt = os.clock() + 20
		isHopping = true
		RaceFlow.StopMovement()
		VapeBoatStop()
		local ok, result = pcall(function()
			local env = getgenv()
			local transport = env.request
				or env.http_request
				or (syn and syn.request)
				or http_request
				or request
				or (http and http.request)
			local service = Services.HttpService
			local cursor, seen, candidates = nil, {}, {}
			for _ = 1, 3 do
				if not needed(check) then
					return false
				end
				local url = "https://games.roblox.com/v1/games/"
					.. tostring(game.PlaceId)
					.. "/servers/Public?sortOrder=Asc&limit=100"
				if cursor then
					url ..= "&cursor=" .. service:UrlEncode(cursor)
				end
				local body
				if transport then
					local response = transport({ Url = url, Method = "GET", Headers = { Accept = "application/json" } })
					local status = tonumber(response and (response.StatusCode or response.status))
					if status == 429 then
						retryAt = os.clock() + 90
						SetText(reason .. " | Roblox rate limit: retrying later")
						return false
					end
					if not status or status < 200 or status >= 300 then
						return false
					end
					body = response.Body or response.body
				else
					body = game:HttpGet(url)
				end
				local page = service:JSONDecode(body)
				if type(page) ~= "table" or type(page.data) ~= "table" then
					return false
				end
				for _, server in ipairs(page.data) do
					local job = server.id
					local playing, capacity = tonumber(server.playing), tonumber(server.maxPlayers)
					if
						type(job) == "string"
						and job ~= game.JobId
						and not seen[job]
						and not FailedJobIds[job]
						and not _isRecentlyJoined(job)
						and playing
						and capacity
						and playing >= 0
						and playing < capacity
					then
						seen[job] = true
						table.insert(candidates, { Job = job, Players = playing })
					end
				end
				cursor = page.nextPageCursor
				if type(cursor) ~= "string" or cursor == "" or #candidates >= 12 then
					break
				end
			end
			table.sort(candidates, function(a, b)
				if a.Players ~= b.Players then
					return a.Players < b.Players
				end
				return a.Job < b.Job
			end)
			for index = 1, math.min(3, #candidates) do
				if not needed(check) then
					return false
				end
				SetText(reason .. " | Hop Roblox server")
				if teleport(candidates[index].Job, check) then
					return true
				end
			end
			SetText(reason .. " | No available Roblox server; retrying")
			return false
		end)
		isHopping = false
		if not ok then
			warn("[Roblox Hop] " .. tostring(result))
			SetText(reason .. " | Roblox server list unavailable; retrying")
		end
		return ok and result == true
	end
end

local function SeaBeastParts(model)
	if not model or not model.Parent or not model:IsA("Model") then
		return nil
	end
	local part = model:FindFirstChild("HumanoidRootPart", true)
		or model.PrimaryPart
		or model:FindFirstChildWhichIsA("BasePart", true)
	if not part or not part:IsA("BasePart") then
		return nil
	end
	local health = model:FindFirstChild("Health", true)
	local value = health and health:IsA("ValueBase") and health.Value
	if value == nil then
		local hum = model:FindFirstChildOfClass("Humanoid")
		value = hum and hum.Health or model:GetAttribute("Health")
	end
	local hp = tonumber(value)
	if not hp and type(value) == "string" then
		local text = value:match("^%s*([%d,]+)")
		if text then
			text = text:gsub(",", "")
			hp = tonumber(text)
		end
	end
	if not hp or hp <= 0 then
		return nil
	end
	return part, hp
end

local function CheckSeaBeast(maxDist)
	local root = RaceFlow.Root()
	if not root then
		return nil
	end
	local best, distance = nil, maxDist or 5000
	for _, folderName in ipairs({ "SeaBeasts", "Enemies" }) do
		local folder = workspace:FindFirstChild(folderName)
		if folder then
			for _, model in ipairs(folder:GetChildren()) do
				local name = model.Name:lower():gsub("[%s_%-]", "")
				if folderName == "SeaBeasts" or name:find("seabeast", 1, true) then
					local part = SeaBeastParts(model)
					if part then
						local d = (root.Position - part.Position).Magnitude
						if d <= distance then
							best, distance = model, d
						end
					end
				end
			end
		end
	end
	return best
end

local function AttackSeaBeast(beast)
	local env = getgenv()
	local root, hum, char = RaceFlow.Root()
	local part, hp = SeaBeastParts(beast)
	if not root or not part or getCurrentRace() ~= "Fishman" then
		local old = env.__Get6V3SeaCombat
		if old and old.Stop then
			old.Stop()
		end
		return false
	end
	local state = env.__Get6V3SeaCombat
	if not state or state.Target ~= beast or state.Character ~= char or not state.Active then
		if state and state.Stop then
			pcall(state.Stop)
		end
		state = {
			Active = true,
			Run = __v3Run,
			Target = beast,
			Character = char,
			LastHP = hp,
			LastDamage = os.clock(),
			NextMove = 0,
		}
		env.__Get6V3SeaCombat = state
		function state.Stop()
			if not state.Active then
				return
			end
			state.Active = false
			RaceFlow.ClearCombat()
			VapeBoatStop()
		end
	end
	local function active()
		return RaceFlow.Alive()
			and state.Active
			and state.Run == env.Get6V3Run
			and LP.Character == char
			and getCurrentRace() == "Fishman"
			and hum.Parent ~= nil
			and hum.Health > 0
			and SeaBeastParts(beast) ~= nil
	end
	if not active() then
		state.Stop()
		return false
	end
	VapeBoatStop()
	if hum.Sit or hum.SeatPart then
		VapeUnseat(hum)
	end
	local p = part.Position
	local goal = CFrame.new(p.X, math.max(25, p.Y + 25), p.Z)
	local flat = Vector3.new(root.Position.X - p.X, 0, root.Position.Z - p.Z).Magnitude
	if os.clock() >= state.NextMove and (root.Position - goal.Position).Magnitude > 12 then
		state.NextMove = os.clock() + 0.35
		TweenTo(goal)
	end
	state.Aim = part.CFrame
	env.AimPos = part.CFrame
	RaceFlow.Phase = "Fishman V3"
	SetText(string.format("Fishman V3 | Sea Beast %.0f HP | %.0f studs", hp, flat))
	if hp < state.LastHP then
		state.LastDamage = os.clock()
	end
	state.LastHP = hp
	if flat <= 200 then
		local ok, result = pcall(RaceFlow.CastSkills, part, active)
		if not ok then
			state.Stop()
			error(result)
		end
		if not result and os.clock() - state.LastDamage > 15 then
			SetText("Fishman V3 | Waiting for ready skills")
		end
	end
	if not active() then
		state.Stop()
	end
	return true
end

RaceFlow.SeaBeastParts = SeaBeastParts
RaceFlow.FindSeaBeast = CheckSeaBeast
RaceFlow.AttackSeaBeast = AttackSeaBeast

local _fistCollected = 0
local function FarmFistSpawn()
	if CheckTool("Fist of Darkness") then
		_fistCollected = 0
		return
	end
	local settings = type(CG.FistSpawn) == "table" and CG.FistSpawn or {}
	local maxChests = tonumber(settings.MaxChests) or 10
	local hopThreshold = tonumber(settings.HopThreshold) or 300
	local serverAge, nextSpawn = GetServerSpawnTimer()
	if not serverAge then
		SetText("Fist Spawn | No timer data")
		task.wait(2)
		return
	end
	SetText(string.format("Fist Spawn | Next: %dm %ds", math.floor(nextSpawn / 60), nextSpawn % 60))
	if nextSpawn > hopThreshold then
		SetText(string.format("Fist Spawn | Hop (next spawn %dm away)", math.floor(nextSpawn / 60)))
		_fistCollected = 0
		Hop.FourHours(hopThreshold)
		task.wait(3)
		return
	end

	if nextSpawn > 10 then
		SetText(string.format("Fist Spawn | Wait %ds for spawn", math.floor(nextSpawn)))
		task.wait(math.min(nextSpawn - 5, 10))
		return
	end

	if _fistCollected >= maxChests then
		SetText("Fist Spawn | Done " .. _fistCollected .. " chests, hop")
		_fistCollected = 0
		Hop.FourHours(hopThreshold)
		task.wait(3)
		return
	end
	local char = LP.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then
		return
	end
	local best, bestDist = nil, math.huge
	for _, v in ipairs(CollectionService:GetTagged("_ChestTagged")) do
		if v and v:IsA("BasePart") and v.CanTouch and v:FindFirstChild("TouchInterest") then
			local d = (v.Position - hrp.Position).Magnitude
			if d < bestDist then
				best, bestDist = v, d
			end
		end
	end
	if best then
		SetText("Fist Spawn | Chest " .. (_fistCollected + 1) .. "/" .. maxChests)
		TweenTo(best.CFrame)
		if (best.Position - hrp.Position).Magnitude < 15 and best:FindFirstChild("TouchInterest") then
			pcall(firetouchinterest, hrp, best, 0)
			task.wait(0.15)
			pcall(firetouchinterest, hrp, best, 1)
			_fistCollected = _fistCollected + 1
		end
	else
		SetText("Fist Spawn | No chests, wait")
		task.wait(2)
	end
end
getgenv().FarmFistSpawn = FarmFistSpawn

local function FarmFishmanV3()
	local seaBeast = CheckSeaBeast()
	if seaBeast then
		AttackSeaBeast(seaBeast)
		return
	end
	local myBoat = CheckBoat()
	local mySeat = myBoat and VapeFindHelm(myBoat)
	local farBoat = myBoat and mySeat and LP:DistanceFromCharacter(mySeat.Position) >= 4000
	if not myBoat or not mySeat or farBoat then
		local settings = type(CG.FishmanV3) == "table" and CG.FishmanV3 or {}
		local dealerCF = (game.PlaceId == 7449423635 or game.PlaceId == 100117331123089)
				and CFrame.new(-16192.57, 11.06, 1741.49)
			or CFrame.new(-13.488054275512695, 10.311711311340332, 2927.692)
		local char = LP.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if
			hrp
			and hum
			and hum.Health > 0
			and (dealerCF.Position - hrp.Position).Magnitude > 1000
			and settings.ResetCharacterBuyBoat ~= false
		then
			local loc = LP:GetAttribute("CurrentLocation")
			local lastSpawn = ""
			pcall(function()
				lastSpawn = LP.Data.LastSpawnPoint.Value
			end)
			if game.PlaceId == 7449423635 or game.PlaceId == 100117331123089 then
				if loc ~= "Tiki Outpost" and (lastSpawn == "Tiki" or lastSpawn == "Tiki2") then
					SetText("Fishman V3 | Reset Character Buy Boat")
					hum.Health = 0
					task.wait(3)
					return
				end
			else
				if
					loc ~= "Kingdom of Rose"
					and (lastSpawn == "Dressrosa" or lastSpawn == "Kingdom of Rose" or lastSpawn == "Cafe")
				then
					SetText("Fishman V3 | Reset Character Buy Boat")
					hum.Health = 0
					task.wait(3)
					return
				end
			end
		end
		SetText("Fishman V3 | Buy Boat")
		TweenTo(dealerCF)
		if hrp and (dealerCF.Position - hrp.Position).Magnitude <= 15 then
			local _br = RS.Remotes.CommF_:InvokeServer("BuyBoat", "GrandBrigade")
			if _br ~= 1 and _br ~= true then
				for _, _fb in ipairs({ "Guardian", "PirateBrigade", "Dinghy" }) do
					local _r = RS.Remotes.CommF_:InvokeServer("BuyBoat", _fb)
					if _r == 1 or _r == true then
						break
					end
				end
			end
			task.wait(2)
		end
		return
	end
	local hum = LP.Character and LP.Character:FindFirstChildOfClass("Humanoid")
	local hrp = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
	if not hum or not hrp then
		return
	end
	if not VapeSeatedOn(hum, mySeat) then
		if hum.Sit then
			VapeUnseat(hum)
		end
		SetText("Fishman V3 | go to drive")
		if (hrp.Position - mySeat.Position).Magnitude > 12 then
			TweenTo(mySeat.CFrame * CFrame.new(0, 2, 0))
		else
			VapeSitSeat(mySeat)
		end
		task.wait(0.6)
		return
	end
	local driveUntil = os.clock() + 12
	while not getgenv().StopV3 and V3RunAlive() and VapeSeatedOn(hum, mySeat) do
		local sb = CheckSeaBeast()
		if sb then
			VapeBoatStop()
			VapeUnseat(hum)
			StopTween()
			task.wait(1)
			AttackSeaBeast(sb)
			return
		end
		if not mySeat.Parent or not myBoat.Parent then
			VapeBoatStop()
			return
		end
		SetText("Fishman V3 | Drive to find Sea beast")
		VapeDriveToward(mySeat, Vector3.new(-10000000, 24, 37016.25))
		if os.clock() >= driveUntil then
			break
		end
		task.wait(0.1)
	end
end
getgenv().FarmFishmanV3 = FarmFishmanV3
_G.FarmFishmanV3 = FarmFishmanV3

do
	local LocalPlayer = LP
	local COMMF_ = RS.Remotes.CommF_
	local noclipEnabled = false
	local function GetSeaIndex()
		for sea = 1, 3 do
			if CheckSea(sea) then
				return sea
			end
		end
		return nil
	end
	local function IsAlive()
		local char = LP.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		return hum and hum.Health > 0 and char:FindFirstChild("HumanoidRootPart") ~= nil
	end
	local function WaitAlive()
		while RaceFlow.Alive() and not IsAlive() do
			task.wait(0.5)
		end
	end
	local function Tween(value)
		if value == false then
			RaceFlow.StopMovement()
		else
			TweenTo(value)
		end
	end
	local function CheckDistance(value)
		local root = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
		if not root then
			return math.huge
		end
		local pos = typeof(value) == "Instance" and value.Position or value
		return (root.Position - pos).Magnitude
	end
	local function IsTweening()
		return TweenInstance and TweenInstance.PlaybackState == Enum.PlaybackState.Playing
	end
	local function EquipWeapon(kind)
		EquipByTip(kind)
	end
	local AttackInstance = {}
	function AttackInstance:Attack()
		if type(getgenv().Attack) == "function" then
			getgenv().Attack()
		end
	end
	local BELI_FARM_CF = CFrame.new(-9506.234375, 172.130615234375, 6117.0771484375)
	local BELI_MOBS = { "Reborn Skeleton", "Living Zombie", "Demonic Soul", "Posessed Mummy" }
	local BELI_QUEST_BY_MOB = {
		["Reborn Skeleton"] = { "StartQuest", "HauntedQuest1", 1 },
		["Living Zombie"] = { "StartQuest", "HauntedQuest1", 2 },
		["Demonic Soul"] = { "StartQuest", "HauntedQuest2", 1 },
		["Posessed Mummy"] = { "StartQuest", "HauntedQuest2", 2 },
	}
	local BELI_V2_COST = 500000
	local BELI_V3_COST = 2000000
	local BELI_BRING_RANGE = 325
	local BELI_BRING_PLAYER_RANGE = 425
	local BELI_BRING_INTERVAL = 0.12
	local BELI_BRING_LIMIT = 8
	local BELI_QUEST_CLAIM_COOLDOWN = 4
	local BELI_QUEST_SYNC_GRACE = 6
	local LastBeliQuestClaim = 0
	local LastBeliQuestAbandon = 0
	local ExpectedBeliQuestMob = nil
	local ExpectedBeliQuestUntil = 0
	local function GetBeli()
		local ok, val = pcall(function()
			return LocalPlayer.Data.Beli.Value
		end)
		if ok and type(val) == "number" then
			return val
		end
		return 0
	end
	local function IsBeliMob(name)
		for i = 1, #BELI_MOBS do
			if name == BELI_MOBS[i] then
				return true
			end
		end
		return false
	end
	local BELI_HOVER_HEIGHT = 40
	local BELI_TARGET_RANGE = 1800
	local BeliBringState = {
		Anchor = nil,
		LastUpdate = 0,
		Mobs = {},
	}
	local function GetLiveBeliMobParts(mob)
		local enemies = workspace:FindFirstChild("Enemies")
		if not enemies or typeof(mob) ~= "Instance" or mob.Parent ~= enemies or not mob:IsA("Model") then
			return nil
		end
		local localEnemy = mob:GetAttribute("LocalEnemy")
		if localEnemy ~= nil and tostring(localEnemy) ~= LocalPlayer.Name then
			return nil
		end
		if not IsBeliMob(mob.Name) or mob:GetAttribute("IsDead") == true or mob:GetAttribute("Dead") == true then
			return nil
		end
		local hum = mob:FindFirstChildOfClass("Humanoid")
		local hrp = mob:FindFirstChild("HumanoidRootPart")
		if not hum or not hrp or not hrp:IsA("BasePart") or hum.Health <= 0 then
			return nil
		end
		local stateOk, isDead = pcall(function()
			return hum:GetState() == Enum.HumanoidStateType.Dead
		end)
		if not stateOk or isDead then
			return nil
		end
		local position = hrp.Position
		if position.X ~= position.X or position.Y ~= position.Y or position.Z ~= position.Z then
			return nil
		end
		if math.abs(position.X) > 1000000 or math.abs(position.Y) > 1000000 or math.abs(position.Z) > 1000000 then
			return nil
		end
		return hum, hrp
	end
	local function CanControlBeliMob(root)
		if type(isnetworkowner) == "function" then
			local ok, owned = pcall(isnetworkowner, root)
			if ok then
				return owned == true
			end
		end
		local ok, receiveAge = pcall(function()
			return root.ReceiveAge
		end)
		return ok and tonumber(receiveAge) == 0
	end
	local function RestoreBeliMob(mob, state)
		if not state then
			return
		end
		local hum = state.Humanoid
		local root = state.Root
		local head = state.Head
		for _, connection in ipairs(state.Connections or {}) do
			pcall(function()
				connection:Disconnect()
			end)
		end
		state.Connections = {}
		if hum and hum.Parent then
			pcall(function()
				hum.WalkSpeed = state.WalkSpeed
				hum.JumpPower = state.JumpPower
				hum.AutoRotate = state.AutoRotate
			end)
		end
		if root and root.Parent then
			pcall(function()
				root.CanCollide = state.RootCanCollide
			end)
		end
		if head and head.Parent then
			pcall(function()
				head.CanCollide = state.HeadCanCollide
			end)
		end
		BeliBringState.Mobs[mob] = nil
	end
	local function ReleaseBeliBring()
		local releaseQueue = {}
		for mob, state in pairs(BeliBringState.Mobs) do
			table.insert(releaseQueue, { mob, state })
		end
		for _, entry in ipairs(releaseQueue) do
			RestoreBeliMob(entry[1], entry[2])
		end
		table.clear(BeliBringState.Mobs)
		BeliBringState.Anchor = nil
		BeliBringState.LastUpdate = 0
	end
	local function IsGuiActuallyVisible(object, playerGui)
		local current = object
		while current and current ~= playerGui do
			if current:IsA("GuiObject") and current.Visible == false then
				return false
			end
			if current:IsA("LayerCollector") and current.Enabled == false then
				return false
			end
			current = current.Parent
		end
		return current == playerGui
	end
	local function GetVisibleQuestUI()
		local playerGui = LocalPlayer:FindFirstChild("PlayerGui")
		if not playerGui then
			return nil
		end
		local candidates = {}
		local main = playerGui:FindFirstChild("Main")
		if main then
			local direct = main:FindFirstChild("Quest")
			if direct and direct:IsA("GuiObject") then
				table.insert(candidates, direct)
			end
		end
		for _, object in ipairs(playerGui:GetDescendants()) do
			if object:IsA("GuiObject") then
				local name = tostring(object.Name):lower():gsub("[%s_%-]", "")
				if name == "quest" or name == "questui" or name == "questframe" then
					if not table.find(candidates, object) then
						table.insert(candidates, object)
					end
				end
			end
		end
		for _, questUI in ipairs(candidates) do
			if IsGuiActuallyVisible(questUI, playerGui) then
				return questUI
			end
		end
		return nil
	end
	local function GetQuestText(questUI)
		if not questUI then
			return ""
		end
		local textParts = {}
		local seen = {}
		local container = questUI:FindFirstChild("Container")
		local questTitle = container and container:FindFirstChild("QuestTitle")
		local title = questTitle and questTitle:FindFirstChild("Title")
		if title and (title:IsA("TextLabel") or title:IsA("TextButton")) and title.Text ~= "" then
			seen[title.Text] = true
			table.insert(textParts, title.Text)
		end
		for _, object in ipairs(questUI:GetDescendants()) do
			if
				(object:IsA("TextLabel") or object:IsA("TextButton"))
				and object.Text ~= ""
				and not seen[object.Text]
			then
				seen[object.Text] = true
				table.insert(textParts, object.Text)
			end
		end
		return table.concat(textParts, " ")
	end
	local function GetBeliQuestInfo()
		local questUI = GetVisibleQuestUI()
		if not questUI then
			if ExpectedBeliQuestMob and os.clock() < ExpectedBeliQuestUntil then
				return true, ExpectedBeliQuestMob, ""
			end
			return false, nil, ""
		end
		local text = GetQuestText(questUI)
		local normalized = text:lower():gsub("[%s_%-]", "")
		for _, mobName in ipairs(BELI_MOBS) do
			local mobKey = mobName:lower():gsub("[%s_%-]", "")
			if normalized:find(mobKey, 1, true) then
				ExpectedBeliQuestMob = mobName
				ExpectedBeliQuestUntil = os.clock() + BELI_QUEST_SYNC_GRACE
				return true, mobName, text
			end
		end
		return text ~= "", nil, text
	end
	local function ClaimBeliQuest(preferredMob)
		local now = os.clock()
		local questActive, questMob = GetBeliQuestInfo()
		if questActive and questMob then
			return true, questMob
		end
		if questActive then
			if now - LastBeliQuestAbandon >= 3 then
				LastBeliQuestAbandon = now
				ExpectedBeliQuestMob = nil
				ExpectedBeliQuestUntil = 0
				pcall(function()
					InvokeTimeout("AbandonQuest", 6)
				end)
			end
			return false, nil
		end
		if now - LastBeliQuestClaim < BELI_QUEST_CLAIM_COOLDOWN then
			return false, ExpectedBeliQuestMob
		end
		if not BELI_QUEST_BY_MOB[preferredMob] then
			preferredMob = "Demonic Soul"
		end
		local questData = BELI_QUEST_BY_MOB[preferredMob]
		LastBeliQuestClaim = now
		local _, ok = InvokeTimeout(questData[1], 6, table.unpack(questData, 2))
		if ok then
			ExpectedBeliQuestMob = preferredMob
			ExpectedBeliQuestUntil = now + BELI_QUEST_SYNC_GRACE
		end
		return ok, ok and preferredMob or nil
	end
	local function BringBeliMobs(anchorRoot)
		if not anchorRoot or not anchorRoot.Parent or not anchorRoot:IsA("BasePart") then
			ReleaseBeliBring()
			return
		end
		local anchorMob = anchorRoot.Parent
		local anchorHumanoid, liveAnchorRoot = GetLiveBeliMobParts(anchorMob)
		if not anchorHumanoid or liveAnchorRoot ~= anchorRoot then
			ReleaseBeliBring()
			return
		end
		local char = LocalPlayer.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if not root then
			ReleaseBeliBring()
			return
		end
		if BeliBringState.Anchor ~= anchorRoot then
			ReleaseBeliBring()
			BeliBringState.Anchor = anchorRoot
		end
		local now = os.clock()
		if now - BeliBringState.LastUpdate < BELI_BRING_INTERVAL then
			return
		end
		BeliBringState.LastUpdate = now
		local anchorPosition = anchorRoot.Position
		for mob, state in pairs(BeliBringState.Mobs) do
			local hum, hrp = GetLiveBeliMobParts(mob)
			if
				not hum
				or hrp ~= state.Root
				or mob.Name ~= anchorMob.Name
				or not CanControlBeliMob(hrp)
				or (hrp.Position - anchorPosition).Magnitude > BELI_BRING_RANGE * 1.5
			then
				RestoreBeliMob(mob, state)
			end
		end
		local candidates = {}
		for _, mob in next, workspace.Enemies:GetChildren() do
			local hum, hrp = GetLiveBeliMobParts(mob)
			if hum and hrp and hrp ~= anchorRoot and mob.Name == anchorMob.Name then
				local anchorDistance = (hrp.Position - anchorPosition).Magnitude
				local playerDistance = (root.Position - hrp.Position).Magnitude
				if
					anchorDistance <= BELI_BRING_RANGE
					and playerDistance <= BELI_BRING_PLAYER_RANGE
					and CanControlBeliMob(hrp)
				then
					table.insert(candidates, {
						Mob = mob,
						Humanoid = hum,
						Root = hrp,
						Distance = anchorDistance,
					})
				end
			end
		end
		table.sort(candidates, function(a, b)
			return a.Distance < b.Distance
		end)
		local selected = {}
		for index = 1, math.min(#candidates, BELI_BRING_LIMIT) do
			local data = candidates[index]
			local mob = data.Mob
			selected[mob] = true
			local hum = data.Humanoid
			local hrp = data.Root
			local state = BeliBringState.Mobs[mob]
			if not state then
				local head = mob:FindFirstChild("Head")
				state = {
					Humanoid = hum,
					Root = hrp,
					Head = head and head:IsA("BasePart") and head or nil,
					WalkSpeed = hum.WalkSpeed,
					JumpPower = hum.JumpPower,
					AutoRotate = hum.AutoRotate,
					RootCanCollide = hrp.CanCollide,
					HeadCanCollide = head and head:IsA("BasePart") and head.CanCollide or false,
					Connections = {},
				}
				BeliBringState.Mobs[mob] = state
				table.insert(
					state.Connections,
					hum.Died:Connect(function()
						RestoreBeliMob(mob, BeliBringState.Mobs[mob])
					end)
				)
				table.insert(
					state.Connections,
					mob.AncestryChanged:Connect(function(_, parent)
						if parent ~= workspace:FindFirstChild("Enemies") then
							RestoreBeliMob(mob, BeliBringState.Mobs[mob])
						end
					end)
				)
			end
			local angle = index * 2.399963229728653
			local radius = 2.5 + ((index - 1) % 3) * 1.25
			local offset = Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
			pcall(function()
				hrp.CanCollide = false
				if state.Head and state.Head.Parent then
					state.Head.CanCollide = false
				end
				hrp.CFrame = CFrame.new(anchorPosition + offset) * anchorRoot.CFrame.Rotation
				hrp.AssemblyLinearVelocity = Vector3.zero
				hrp.AssemblyAngularVelocity = Vector3.zero
			end)
		end
		local releaseQueue = {}
		for mob in pairs(BeliBringState.Mobs) do
			if not selected[mob] then
				table.insert(releaseQueue, mob)
			end
		end
		for _, mob in ipairs(releaseQueue) do
			RestoreBeliMob(mob, BeliBringState.Mobs[mob])
		end
	end
	local function GetNearestBeliMob(ignoreQuest)
		local char = LocalPlayer.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if not root then
			return nil
		end
		local questMob = nil
		if not ignoreQuest then
			local _, currentQuestMob = GetBeliQuestInfo()
			questMob = currentQuestMob
		end
		local nearest = nil
		local nearestDistance = math.huge
		for _, mob in next, workspace.Enemies:GetChildren() do
			local hum, hrp = GetLiveBeliMobParts(mob)
			if hum and hrp and (not questMob or mob.Name == questMob) then
				local distance = (root.Position - hrp.Position).Magnitude
				if distance <= BELI_TARGET_RANGE and distance < nearestDistance then
					nearestDistance = distance
					nearest = mob
				end
			end
		end
		return nearest
	end
	local function FarmBeli(target, setStatus, isActive)
		if GetBeli() >= target then
			Tween(false)
			return true
		end
		local previousAutoAttack = getgenv().AutoAttackEnabled
		while isActive() and GetBeli() < target do
			if GetSeaIndex() ~= 3 then
				ReleaseBeliBring()
				Tween(false)
				noclipEnabled = false
				getgenv().AimPos = nil
				getgenv().AutoAttackEnabled = false
				setStatus("Beli: travel Sea 3...", Color3.fromRGB(160, 200, 255))
				pcall(function()
					InvokeTimeout("TravelZou", 8)
				end)
				task.wait(6)
			elseif not IsAlive() then
				ReleaseBeliBring()
				Tween(false)
				getgenv().AimPos = nil
				getgenv().AutoAttackEnabled = false
				WaitAlive()
				task.wait(0.5)
			else
				local questActive, questMob = GetBeliQuestInfo()
				if not questActive or not questMob then
					local availableMob = GetNearestBeliMob(true)
					local questReady = ClaimBeliQuest(availableMob and availableMob.Name or nil)
					if not questReady then
						ReleaseBeliBring()
						setStatus("Beli: syncing Update 30 quest...", Color3.fromRGB(111, 214, 255))
						task.wait(0.25)
						continue
					end
				end
				local mob = GetNearestBeliMob()
				if mob then
					BeginNPCCombat(mob)
				end
				if mob then
					local hum = mob:FindFirstChild("Humanoid")
					local hrp = mob:FindFirstChild("HumanoidRootPart")
					if hum and hrp and hum.Health > 0 then
						noclipEnabled = true
						getgenv().AutoAttackEnabled = true
						EquipWeapon("Melee")
						while
							isActive()
							and GetSeaIndex() == 3
							and GetBeli() < target
							and IsAlive()
							and mob.Parent
							and hum.Parent
							and hrp.Parent
							and hum.Health > 0
						do
							local distance = CheckDistance(hrp)
							if distance > BELI_TARGET_RANGE then
								break
							end
							ClaimBeliQuest(mob.Name)
							BringBeliMobs(hrp)
							local attackCF = hrp.CFrame * CFrame.new(0, BELI_HOVER_HEIGHT, 0)
							getgenv().AimPos = hrp.CFrame
							Tween(attackCF)
							AttackInstance:Attack()
							setStatus(
								string.format("Farming Beli: %s | %d / %d", mob.Name, GetBeli(), target),
								Color3.fromRGB(255, 220, 80)
							)
							task.wait(0.05)
						end
						ReleaseBeliBring()
						Tween(false)
						getgenv().AimPos = nil
					end
				else
					ReleaseBeliBring()
					local distance = CheckDistance(BELI_FARM_CF.Position)
					if distance > 20 then
						getgenv().AimPos = nil
						getgenv().AutoAttackEnabled = false
						noclipEnabled = true
						if not IsTweening() then
							Tween(BELI_FARM_CF)
						end
						setStatus(
							string.format("Beli: moving to farm | %d / %d", GetBeli(), target),
							Color3.fromRGB(255, 220, 80)
						)
					else
						Tween(false)
						getgenv().AimPos = nil
						getgenv().AutoAttackEnabled = false
						noclipEnabled = true
						setStatus(
							string.format("Beli: waiting mob | %d / %d", GetBeli(), target),
							Color3.fromRGB(255, 220, 80)
						)
					end
					task.wait(0.05)
				end
			end
		end
		ReleaseBeliBring()
		Tween(false)
		noclipEnabled = false
		getgenv().AimPos = nil
		getgenv().AutoAttackEnabled = previousAutoAttack
		if not isActive() then
			return false
		end
		local enough = GetBeli() >= target
		if enough then
			setStatus("Beli enough, upgrade v2 - v3 ", Color3.fromRGB(80, 255, 120))
		end
		return enough
	end

	function RaceFlow.FarmMoney(target, active)
		active = active or RaceFlow.Alive
		if not active() then
			return false
		end
		if GetBeli() >= target then
			return true
		end
		local previousPhase = RaceFlow.Phase
		RaceFlow.Phase = "Farm Beli"
		RaceFlow.TargetBeli = target
		local previousAutoAttack = getgenv().AutoAttackEnabled
		local ok, result = xpcall(function()
			return FarmBeli(target, function(message)
				SetText(message)
			end, active)
		end, function(e)
			return tostring(e)
		end)
		ReleaseBeliBring()
		RaceFlow.StopMovement()
		getgenv().AutoAttackEnabled = previousAutoAttack
		getgenv().AimPos = nil
		RaceFlow.TargetBeli = 0
		RaceFlow.Phase = previousPhase
		if not ok then
			error(result)
		end
		return result
	end
	function RaceFlow.FarmFlowerStep()
		local mob = GetNearestBeliMob(true)
		if mob then
			local hum, root = GetLiveBeliMobParts(mob)
			if hum and root then
				BeginNPCCombat(mob)
				EquipByTip("Melee")
				BringBeliMobs(root)
				TweenTo(root.CFrame * CFrame.new(0, 40, 0))
				AttackInstance:Attack()
			end
		else
			ReleaseBeliBring()
			TweenTo(BELI_FARM_CF)
		end
		task.wait(0.25)
	end
	RaceFlow.ReleaseFarm = ReleaseBeliBring
end
RaceFlow.StopBoat = VapeBoatStop

local function GetFlowerPart(name)
	local target = workspace:FindFirstChild(name) or workspace:FindFirstChild(name:gsub(" ", ""))
	if target then
		if target:IsA("BasePart") then
			return target
		elseif target:IsA("Model") then
			return target.PrimaryPart or target:FindFirstChildWhichIsA("BasePart")
		end
	end
	return nil
end

local function HasActiveQuest()
	local pg = LP:FindFirstChild("PlayerGui")
	if not pg then
		return false
	end
	local mainQuest = pg:FindFirstChild("Main") and pg.Main:FindFirstChild("Quest")
	if mainQuest and mainQuest.Visible then
		return true
	end
	local tqf = pg:FindFirstChild("TrackedQuestFrame")
	if tqf and tqf.Enabled and tqf:FindFirstChild("Frame") and tqf.Frame.Visible then
		return true
	end
	return false
end

do
	local state = { NextHop = 0, Plate = 1 }
	local plates = {
		CFrame.new(-1836, 11, 1714),
		CFrame.new(-1850.5, 13.2, 1750.9),
		CFrame.new(-1858.9, 19.4, 1712),
		CFrame.new(-1803.9, 16.6, 1750.9),
		CFrame.new(-1858.6, 16.9, 1724.8),
		CFrame.new(-1869.5, 16, 1681),
		CFrame.new(-1800.1, 15.2, 1681),
		CFrame.new(-1820.5, 12, 1730),
	}
	local function liveMob(name)
		local root = RaceFlow.Root()
		local enemies = workspace:FindFirstChild("Enemies")
		if not root or not enemies then
			return nil
		end
		local best, distance = nil, math.huge
		for _, mob in ipairs(enemies:GetChildren()) do
			local hum = mob:FindFirstChildOfClass("Humanoid")
			local part = mob:FindFirstChild("HumanoidRootPart")
			if mob.Name:lower():find(name:lower(), 1, true) and hum and hum.Health > 0 and part then
				local d = (root.Position - part.Position).Magnitude
				if d < distance then
					best, distance = mob, d
				end
			end
		end
		return best
	end
	function RaceFlow.HasFlower(index)
		return CheckTool("Flower " .. index) or CheckTool("Flower" .. index)
	end
	function RaceFlow.CanHopFlowers(index)
		if index ~= 1 and index ~= 2 then
			for flower = 1, 3 do
				if RaceFlow.HasFlower(flower) then
					return false
				end
			end
		end
		for _, name in ipairs({ "Fist of Darkness", "Core Brain", "Microchip", "Hellfire Torch" }) do
			if CheckTool(name) then
				return false
			end
		end
		return true
	end
	function RaceFlow.FlowerHop(reason, index)
		if not RaceFlow.Alive() or not _G.FarmV2 then
			return false
		end
		if not RaceFlow.CanHopFlowers(index) or (index and RaceFlow.HasFlower(index)) then
			return false
		end
		if os.clock() < state.NextHop then
			return false
		end
		state.NextHop = os.clock() + 20
		local race = getCurrentRace()
		return RaceFlow.HopRoblox("V2 | " .. reason, function()
			if not RaceFlow.Alive() or not _G.FarmV2 or getCurrentRace() ~= race then
				return false
			end
			if not RaceFlow.CanHopFlowers(index) or (index and RaceFlow.HasFlower(index)) then
				return false
			end
			if index == 1 or index == 2 then
				local part = GetFlowerPart("Flower" .. index) or GetFlowerPart("Flower " .. index)
				if part and part.Parent and part.Transparency < 0.95 then
					return false
				end
			end
			return true
		end)
	end
	function RaceFlow.PickFlower(index, part, active)
		if RaceFlow.HasFlower(index) then
			return true
		end
		if not part or not part.Parent or not part:IsA("BasePart") or part.Transparency >= 0.95 then
			return false
		end
		if
			not RaceFlow.MoveTo(part.CFrame * CFrame.new(0, 2, 0), 5, 100, function()
				return active() and part.Parent ~= nil and not RaceFlow.HasFlower(index) and part.Transparency < 0.95
			end)
		then
			return RaceFlow.HasFlower(index)
		end
		local root = RaceFlow.Root()
		if not root or not active() or not part.Parent or (root.Position - part.Position).Magnitude > 7 then
			return false
		end
		if type(firetouchinterest) == "function" then
			pcall(firetouchinterest, root, part, 0)
			task.wait(0.1)
			if part.Parent and root.Parent then
				pcall(firetouchinterest, root, part, 1)
			end
		end
		local deadline = os.clock() + 2
		repeat
			task.wait(0.1)
		until not active() or RaceFlow.HasFlower(index) or os.clock() >= deadline
		return RaceFlow.HasFlower(index)
	end
	function RaceFlow.RunV2Step()
		local race = getCurrentRace()
		local function active()
			return RaceFlow.Alive() and _G.FarmV2 and getCurrentRace() == race
		end
		if not active() then
			return false
		end
		if state.Race ~= race or state.Job ~= game.JobId then
			state.Race, state.Job, state.EmptySince, state.SwanSince, state.Plate = race, game.JobId, nil, nil, 1
		end
		local root = RaceFlow.Root()
		if not root then
			SetText("V2 | Waiting for respawn")
			return false
		end
		if not CheckSea(2) then
			InvokeTimeout("TravelDressrosa", 8)
			task.wait(5)
			return false
		end
		local level = GetRaceLevel(race)
		if level and level >= 2 then
			_G.FarmV2 = false
			return true
		end
		if not RaceFlow.FarmMoney(500000, active) then
			return false
		end
		if not CheckSea(2) then
			InvokeTimeout("TravelDressrosa", 8)
			task.wait(5)
			return false
		end
		RaceFlow.Phase = "Upgrade V2"
		local bartilo = RaceFlow.InvokeNumber("BartiloQuestProgress", 6, "Bartilo")
		if bartilo and bartilo >= 0 and bartilo < 3 then
			if bartilo == 0 then
				SetText("V2 | Bartilo: Swan Pirates")
				if not HasActiveQuest() then
					InvokeTimeout("StartQuest", 6, "BartiloQuest", 1)
				end
				local mob = liveMob("Swan Pirate")
				if mob then
					BeginNPCCombat(mob)
					EquipByTip("Melee")
					KillMonster(mob.Name)
				else
					TweenTo(CFrame.new(980.099, 121.331, 1287.209))
				end
			elseif bartilo == 1 then
				SetText("V2 | Bartilo: Jeremy")
				local mob = liveMob("Jeremy")
				if mob then
					BeginNPCCombat(mob)
					EquipByTip("Melee")
					KillMonster(mob.Name)
				else
					TweenTo(CFrame.new(2316, 449, 787))
				end
			else
				SetText("V2 | Bartilo puzzle " .. state.Plate .. "/8")
				if RaceFlow.MoveTo(plates[state.Plate], 5, 60, active) then
					state.Plate = state.Plate % #plates + 1
					task.wait(0.4)
				end
			end
			return false
		end
		local stage = RaceFlow.InvokeNumber("Alchemist", 6, "1")
		if stage == -2 then
			_G.FarmV2 = false
			return true
		end
		if stage == 0 then
			SetText("V2 | Starting flower quest")
			InvokeTimeout("Alchemist", 6, "2")
			return false
		end
		if stage ~= 1 and stage ~= 2 then
			SetText("V2 | Waiting for Alchemist requirements")
			return false
		end
		local held = { RaceFlow.HasFlower(1), RaceFlow.HasFlower(2), RaceFlow.HasFlower(3) }
		if stage == 2 or (held[1] and held[2] and held[3]) then
			SetText("V2 | Returning flowers to Alchemist")
			if RaceFlow.MoveTo(CFrame.new(556.9, 38.3, 8.7), 12, 100, active) and active() then
				InvokeTimeout("Alchemist", 8, "3")
				task.wait(1)
				local evolved = GetRaceLevel(race)
				if evolved and evolved >= 2 then
					_G.FarmV2 = false
					return true
				end
			end
			return false
		end
		local selected, distance
		distance = math.huge
		for index = 1, 2 do
			if not held[index] then
				local part = GetFlowerPart("Flower" .. index) or GetFlowerPart("Flower " .. index)
				if part and part.Parent and part.Transparency < 0.95 then
					local d = (root.Position - part.Position).Magnitude
					if d < distance then
						distance, selected = d, { Index = index, Part = part }
					end
				end
			end
		end
		if selected then
			state.EmptySince = nil
			SetText("V2 | Collecting Flower " .. selected.Index)
			RaceFlow.PickFlower(selected.Index, selected.Part, active)
			return false
		end
		if not held[1] or not held[2] then
			local hour = tonumber(game.Lighting.ClockTime)
			local isNight = hour and (hour >= 18 or hour < 5)
			local missing
			if not held[1] and not held[2] then
				missing = isNight and 1 or 2
			else
				missing = not held[1] and 1 or 2
			end
			local wrongTime = hour ~= nil and ((missing == 1 and not isNight) or (missing == 2 and isNight))
			if state.Missing ~= missing or state.Night ~= isNight then
				state.Missing, state.Night, state.EmptySince = missing, isNight, nil
			end
			state.EmptySince = state.EmptySince or os.clock()
			if wrongTime or os.clock() - state.EmptySince >= 10 then
				local reason = wrongTime
						and ("Need " .. (missing == 1 and "night" or "day") .. " for Flower " .. missing)
					or ("Searching Flower " .. missing)
				SetText("V2 | " .. reason .. " | Finding Roblox server")
				RaceFlow.FlowerHop(reason, missing)
			else
				SetText("V2 | Searching Flower " .. missing .. " | Checking spawns")
			end
			return false
		end
		local mob = liveMob("Swan Pirate")
		if mob then
			state.SwanSince = nil
			SetText("V2 | Flower 3: Swan Pirates")
			BeginNPCCombat(mob)
			EquipByTip("Melee")
			local target = mob:FindFirstChild("HumanoidRootPart")
			if target then
				BringMob(mob.Name, target.Position)
			end
			KillMonster(mob.Name)
		else
			local spot = CFrame.new(829.02, 91.02, 1299.8)
			if (root.Position - spot.Position).Magnitude > 60 then
				TweenTo(spot)
				state.SwanSince = nil
			else
				state.SwanSince = state.SwanSince or os.clock()
				SetText("V2 | Waiting for live Swan Pirates")
				if os.clock() - state.SwanSince >= 12 then
					RaceFlow.FlowerHop("No live Swan Pirates", 3)
				end
			end
		end
		return false
	end
end
local function GetV2()
	return RaceFlow.RunV2Step()
end

getgenv().GetV2 = GetV2
_G.GetV2 = GetV2

local function RunGetV2()
	local fn = GetV2 or (getgenv and getgenv().GetV2) or _G.GetV2
	if type(fn) == "function" then
		return fn()
	end
	warn("[Get6V3] GetV2 function is nil or unavailable!")
end
getgenv().RunGetV2 = RunGetV2
_G.RunGetV2 = RunGetV2

local function HasUnlockedCyborg()
	local state = InvokeTimeout("CyborgTrainer", 6, "Check")
	return state == true or state == 1 or state == 2
end

do
	local labUnlocked = false
	local nextProbe, nextBuy, pendingDrop = 0, 0, 0
	local observed = setmetatable({}, { __mode = "k" })

	local function readNotifications()
		local gui = LP:FindFirstChild("PlayerGui")
		local notifications = gui and gui:FindFirstChild("Notifications")
		if not notifications then
			return
		end
		for _, label in ipairs(notifications:GetDescendants()) do
			if label:IsA("TextLabel") then
				local text = label.Text:lower()
				if observed[label] ~= text then
					observed[label] = text
					if
						text:find("core brain", 1, true) and text:find("supply", 1, true)
						or text:find("fist of darkness", 1, true) and text:find("has been", 1, true)
						or text:find("please supply a {item1}", 1, true)
					then
						labUnlocked = true
					elseif text:find("microchip not found", 1, true) then
						labUnlocked = false
					end
				end
			end
		end
	end

	local function fragments(target)
		if LP.Data.Fragments.Value >= target then
			return true
		end
		RaceFlow.TargetFragments = target
		RaceFlow.FragmentReason = target == 1000 and "Order Microchip" or "Unlock Cyborg"
		RaceFlow.Phase = "Fragments"
		SetText("Cyborg | Fragments " .. LP.Data.Fragments.Value .. "/" .. target)
		if tostring(CG["Method Farm Frag"]):lower() == "raid" then
			FarmF(target)
		else
			FarmFragmentViaBoss(target)
		end
		RaceFlow.TargetFragments = 0
		RaceFlow.FragmentReason = nil
		return LP.Data.Fragments.Value >= target
	end

	local function collectBrain()
		if CheckTool("Core Brain") then
			return true
		end
		for _, object in ipairs(workspace:GetChildren()) do
			if object.Name == "Core Brain" and object:IsA("Tool") then
				local handle = object:FindFirstChild("Handle")
				if handle and RaceFlow.MoveTo(handle.CFrame, 5, 30) then
					local root = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
					if root and type(firetouchinterest) == "function" then
						pcall(firetouchinterest, root, handle, 0)
						task.wait(0.1)
						pcall(firetouchinterest, root, handle, 1)
					end
				end
			end
		end
		return CheckTool("Core Brain")
	end

	function RaceFlow.AcquireCyborg()
		_G._GettingCyborg = true
		local ok, err = xpcall(function()
			while RaceFlow.Alive() and getCurrentRace() ~= "Cyborg" do
				local current = getCurrentRace()
				if current and RaceListHas(current) and not HasRaceV3(current) then
					break
				end
				RaceFlow.Phase = "Acquire Cyborg"
				if not CheckSea(2) then
					SetText("Cyborg | Travel Sea 2")
					InvokeTimeout("TravelDressrosa", 8)
					task.wait(6)
					continue
				end
				readNotifications()
				if HasUnlockedCyborg() then
					if not fragments(2500) then
						task.wait(1)
						continue
					end
					if not CheckSea(2) then
						continue
					end
					if os.clock() >= nextBuy then
						nextBuy = os.clock() + 8
						InvokeTimeout("CyborgTrainer", 8, "Buy")
					end
					task.wait(2)
				elseif CheckTool("Core Brain") then
					if RaceFlow.ClickLab("Core Brain") then
						local deadline = os.clock() + 5
						repeat
							task.wait(0.2)
						until not RaceFlow.Alive() or not CheckTool("Core Brain") or os.clock() >= deadline
					end
					task.wait(1)
				elseif CheckTool("Fist of Darkness") then
					if RaceFlow.ClickLab("Fist of Darkness") then
						local deadline = os.clock() + 4
						repeat
							task.wait(0.2)
							readNotifications()
						until not RaceFlow.Alive() or not CheckTool("Fist of Darkness") or os.clock() >= deadline
						if not CheckTool("Fist of Darkness") then
							labUnlocked = true
						end
					end
				else
					local order
					for _, mob in ipairs(workspace.Enemies:GetChildren()) do
						local hum = mob:FindFirstChildOfClass("Humanoid")
						local name = mob.Name:lower()
						if hum and hum.Health > 0 and (name:find("order", 1, true) or name:find("law", 1, true)) then
							order = mob
							break
						end
					end
					if order then
						labUnlocked = true
						pendingDrop = os.clock() + 20
						SetText("Cyborg | Fighting " .. order.Name)
						BeginNPCCombat(order)
						KillMonster(order.Name)
						task.wait(0.3)
					elseif collectBrain() then
						continue
					elseif os.clock() < pendingDrop then
						SetText("Cyborg | Waiting for Core Brain drop")
						task.wait(0.5)
					elseif CheckTool("Microchip") then
						if RaceFlow.ClickLab("Microchip") then
							pendingDrop = os.clock() + 15
							labUnlocked = true
						end
						task.wait(2)
					elseif labUnlocked then
						if fragments(1000) and CheckSea(2) then
							SetText("Cyborg | Buying Order Microchip")
							InvokeTimeout("BlackbeardReward", 6, "Microchip", "1")
							if RaceFlow.Alive() and not CheckTool("Core Brain") and not CheckTool("Microchip") then
								InvokeTimeout("BlackbeardReward", 6, "Microchip", "2")
							end
							task.wait(2)
						end
					elseif os.clock() >= nextProbe then
						nextProbe = os.clock() + 30
						RaceFlow.ClickLab()
						task.wait(1)
						readNotifications()
					else
						SetText("Cyborg | Collecting Fist of Darkness")
						if CG.FistSpawn then
							FarmFistSpawn()
						else
							FarmBeli("getcy")
						end
						task.wait(0.2)
					end
				end
			end
		end, function(e)
			return tostring(e)
		end)
		_G._GettingCyborg = false
		RaceFlow.TargetFragments, RaceFlow.FragmentReason = 0, nil
		if not ok then
			error(err)
		end
		return getCurrentRace() == "Cyborg"
	end
end

local function GetCyborgFirstTime()
	return RaceFlow.AcquireCyborg()
end
getgenv().GetCyborgFirstTime = GetCyborgFirstTime
_G.GetCyborgFirstTime = GetCyborgFirstTime

local function EnsureRerollFragments(targetRace)
	if RaceFlow.Locked then
		return false
	end
	local configured = tonumber(CG.MinFragments)
	local need = math.max(
		3000,
		configured and configured == configured and configured < math.huge and math.floor(configured) or 3000
	)
	local state = { Active = true, Target = need, Race = targetRace }
	getgenv().Get6V3FragmentFarm = state
	local function required()
		if not RaceFlow.Alive() or RaceFlow.Locked then
			return false
		end
		local race = getCurrentRace()
		return race ~= nil and race ~= targetRace and not (RaceListHas(race) and not HasRaceV3(race))
	end
	local ok, result = xpcall(function()
		while required() do
			local fragments = LP.Data:FindFirstChild("Fragments")
			local count = fragments and tonumber(fragments.Value) or 0
			if count >= need then
				return true
			end
			RaceFlow.Phase = "Fragments for reroll"
			RaceFlow.TargetFragments, RaceFlow.FragmentReason = need, "Change to " .. targetRace
			RaceFlow.FragmentGuard = required
			SetText("Reroll " .. targetRace .. " | Fragments " .. count .. "/" .. need)
			if tostring(CG["Method Farm Frag"]):lower() == "raid" then
				FarmF(need)
			else
				FarmFragmentViaBoss(need)
			end
			task.wait(1)
		end
		return getCurrentRace() == targetRace
	end, function(e)
		return tostring(e)
	end)
	state.Active = false
	RaceFlow.TargetFragments, RaceFlow.FragmentReason, RaceFlow.FragmentGuard = 0, nil, nil
	if not ok then
		state.Error = result
		warn("[Race Fragments] " .. result)
		return false
	end
	return result
end

local function switchToRace(targetRace)
	if not RaceFlow.Alive() or RaceFlow.Locked then
		return false
	end
	local current = getCurrentRace()
	if not current then
		return false
	end
	if current == targetRace then
		return true
	end
	if RaceListHas(current) and not HasRaceV3(current) then
		return current
	end
	if RaceFlow.Acquiring then
		return false
	end
	if targetRace == "Cyborg" or targetRace == "Ghoul" or targetRace == "Draco" then
		RaceFlow.Acquiring = targetRace
		local ok, err = pcall(function()
			if targetRace == "Cyborg" then
				GetCyborgFirstTime()
			elseif targetRace == "Ghoul" then
				GetGhoulFirstTime()
			else
				RaceFlow.AcquireDraco()
			end
		end)
		RaceFlow.Acquiring = nil
		if not ok then
			error(err)
		end
		return getCurrentRace() == targetRace
	end
	if os.clock() < RaceFlow.NextRoll then
		SetText("Race | Waiting for reroll sync")
		task.wait(1)
		return false
	end
	if not EnsureRerollFragments(targetRace) then
		return false
	end
	current = getCurrentRace()
	if not current then
		return false
	end
	if current == targetRace then
		return true
	end
	if RaceListHas(current) and not HasRaceV3(current) then
		return current
	end
	local hum = LP.Character and LP.Character:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return false
	end
	RaceFlow.Phase = "Reroll"
	RaceFlow.NextRoll = os.clock() + 25
	SetText("Race | Reroll towards " .. targetRace)
	local _, requested = InvokeTimeout("BlackbeardReward", 8, "Reroll", "1")
	if not requested then
		RaceFlow.NextRoll = os.clock() + 60
		return false
	end
	task.wait(0.5)
	if not RaceFlow.Alive() or RaceFlow.Locked then
		return false
	end
	if getCurrentRace() ~= current then
		return getCurrentRace() or false
	end
	if RaceListHas(current) and not HasRaceV3(current) then
		return current
	end
	local _, confirmed = InvokeTimeout("BlackbeardReward", 8, "Reroll", "2")
	if not confirmed then
		RaceFlow.NextRoll = os.clock() + 60
	end
	local deadline = os.clock() + 12
	repeat
		task.wait(0.25)
		local race = getCurrentRace()
		if race and race ~= current then
			task.wait(1)
			return getCurrentRace() or false
		end
	until not RaceFlow.Alive() or os.clock() >= deadline
	return getCurrentRace() == targetRace
end

function GetMonAsSortedRange()
	local W = {}
	table.foreach(Services.Workspace.Enemies:GetChildren(), function(_, a)
		if a and a:FindFirstChild("Humanoid") and a:FindFirstChild("HumanoidRootPart") and a.Humanoid.Health > 0 then
			table.insert(W, a)
		end
	end)
	table.foreach(game.ReplicatedStorage:GetChildren(), function(_, a)
		if a and a:FindFirstChild("Humanoid") and a:FindFirstChild("HumanoidRootPart") and a.Humanoid.Health > 0 then
			table.insert(W, a)
		end
	end)
	table.sort(W, function(a, h)
		return CaculateDistance(a.HumanoidRootPart.CFrame) < CaculateDistance(h.HumanoidRootPart.CFrame)
	end)
	return W
end
function FarmF(targetFragments)
	while wait(0.5) do
		if RaceFlow.FragmentGuard and not RaceFlow.FragmentGuard() then
			return false
		end
		if getgenv().StopV3 or not V3RunAlive() then
			return false
		end
		local main = LP.PlayerGui:FindFirstChild("Main")
		local hud = main and main:FindFirstChild("TopHUDList")
		local raidTimer = hud and hud:FindFirstChild("RaidTimer")
		local raidActive = raidTimer and raidTimer.Visible
		if targetFragments and LP.Data.Fragments.Value >= targetFragments and not raidActive then
			return true
		end
		if raidActive then
			PlayerPosition = game.Players.LocalPlayer.Character.HumanoidRootPart.CFrame
			IslandsList = { {}, {}, {}, {}, {} }
			for _, k in ipairs(workspace["_WorldOrigin"].Locations:GetChildren()) do
				if string.find(k.Name, "Island ") and CaculateDistance(k.Position, Vector3.new(0, 0, 0)) > 7000 then
					(function()
						local h = string.gsub(k.Name, "Island ", "")
						local X = tonumber(h)
						table.insert(IslandsList[X], k)
					end)()
				end
			end
			local targetIsland
			for k = 5, 1, -1.0 do
				for _, isl in IslandsList[k] do
					if CaculateDistance(isl.Position) < 2000 then
						targetIsland = isl
						break
					end
				end
				if targetIsland then
					break
				end
			end
			SetText("Auto Raid | " .. (targetIsland and targetIsland.Name or "Searching") .. " /5")
			local hit = false
			for _, mob in ipairs(GetMonAsSortedRange()) do
				local w = os.time()
				while
					mob
					and mob:FindFirstChild("HumanoidRootPart")
					and mob.Humanoid.Health > 0
					and CaculateDistance(mob.HumanoidRootPart.Position) < 1000
					and os.time() - w < 60
					and task.wait(0.05)
				do
					if targetIsland and targetIsland.Name == "Island 5" then
						pcall(function()
							sethiddenproperty(LP, "SimulationRadius", math.huge)
							if mob and mob:FindFirstChild("Humanoid") then
								mob:BreakJoints()
								mob.Humanoid.Health = 0
								mob.HumanoidRootPart.CanCollide = false
							end
						end)
					end
					hit = true
					KillMonster(mob.Name)
				end
			end
			if not hit and targetIsland then
				TweenTo(targetIsland.Position + Vector3.new(0, 100, 0))
			end
		else
			if not GetBP("Special Microchip") then
				SetText("Chưa có microchip, đang mua...")
				local fruit = GetRaidableFruit()
				local bought = false
				if LP.Data.Beli.Value >= 100000 then
					InvokeTimeout("RaidsNpc", 8, "Select", "Flame")
					task.wait(1)
					bought = GetBP("Special Microchip") ~= nil
				end
				if fruit and not bought then
					RS.Remotes.CommF_:InvokeServer("LoadFruit", tostring(fruit.Name))
					task.wait(0.3)
					RS.Remotes.CommF_:InvokeServer("RaidsNpc", "Select", "Flame")
					task.wait(1)
					if GetBP("Special Microchip") then
						SetText("Đã mua microchip!")
						bought = true
					end
				end
				if not bought then
					SetText("Không mua được chip, thử lại sau 3s...")
					task.wait(3)
					continue
				end
			end
			if GetBP("Special Microchip") then
				SetText("Start raid...")
				RaceFlow.StartNormalRaid()
				local t = tick()
				repeat
					task.wait(0.5)
					raidActive = raidTimer and raidTimer.Visible
				until raidActive or tick() - t > 20
				if raidActive then
					SetText("Raid đã bắt đầu!")
					task.wait(2)
				else
					SetText("Start raid thất bại, thử lại...")
					task.wait(3)
				end
			end
		end
	end
end

getgenv().V3Farms = {
	["Human"] = function()
		local lv = GetRaceLevel()
		if lv == 1 then
			SetText("Human | V2")
			_G.FarmV2 = true
			RunGetV2()
		end
		if lv == 2 then
			local ws = RS.Remotes.CommF_:InvokeServer("Wenlocktoad", "1")
			if ws == 0 then
				SetText("Human V3 | Get quest")
				RS.Remotes.CommF_:InvokeServer("Wenlocktoad", "2")
				getgenv().KilledBosses = {}
			elseif ws == 1 then
				local bosses = {
					{ name = "Orbitus", pos = CFrame.new(-2172.74, 103.32, -4015.03) },
					{ name = "Jeremy", pos = CFrame.new(2006.93, 448.96, 853.98) },
					{ name = "Diamond", pos = CFrame.new(-1576.72, 198.59, 13.72) },
				}
				local found = false
				for i, b in ipairs(bosses) do
					if getgenv().StopV3 then
						break
					end
					if getgenv().KilledBosses[b.name] then
						continue
					end
					local v = GetConnectionEnemies(b.name)
					if v then
						found = true
						local hrp = v:FindFirstChild("HumanoidRootPart")
						if hrp then
							TweenTo(hrp.CFrame * CFrame.new(0, 25, 0))
						end
						repeat
							task.wait(0.3)
							SetText(
								"Human V3 | Boss "
									.. i
									.. ": "
									.. b.name
									.. " | "
									.. math.floor(v.Humanoid.Health / v.Humanoid.MaxHealth * 100)
									.. "%"
							)
							BeginNPCCombat(v)
							EquipByTip("Melee")
							if type(getgenv().Attack) == "function" then
								getgenv().Attack()
							end
							hrp = v:FindFirstChild("HumanoidRootPart")
							if not hrp then
								break
							end
							if (LP.Character.HumanoidRootPart.Position - hrp.Position).Magnitude > 80 then
								TweenTo(hrp.CFrame * CFrame.new(0, 25, 0))
							end
						until not v.Parent or v.Humanoid.Health <= 0 or getgenv().StopV3
						getgenv().KilledBosses[b.name] = true
						break
					end
				end
				if not found then
					for i, b in ipairs(bosses) do
						if not getgenv().KilledBosses[b.name] then
							SetText("Human V3 | Chờ " .. b.name)
							TweenTo(b.pos)
							break
						end
					end
					task.wait(2)
				end
			elseif ws == 2 then
				SetText("Human V3 | Nộp")
				RS.Remotes.CommF_:InvokeServer("Wenlocktoad", "3")
				getgenv().KilledBosses = {}
				task.wait(1)
			elseif ws == -2 then
				SetText(" Human V3 DONE!")
				getgenv().KilledBosses = {}
			end
		end
	end,
	["Mink"] = function()
		local lv = GetRaceLevel()
		if lv == 1 then
			SetText("Mink | V2")
			_G.FarmV2 = true
			RunGetV2()
		end
		if lv == 2 then
			local ws = RS.Remotes.CommF_:InvokeServer("Wenlocktoad", "1")
			if ws == 0 then
				SetText("Mink V3 | Get quest")
				RS.Remotes.CommF_:InvokeServer("Wenlocktoad", "2")
				all = 0
			elseif ws == 1 then
				SetText("Mink V3 | Farm chest")
				FarmBeli()

				if all >= 30 then
					SetText("Mink V3 | Du 30 chest - tra quest")
					RS.Remotes.CommF_:InvokeServer("Wenlocktoad", "3")
					all = 0
					task.wait(1)
				end
			elseif ws == 2 then
				SetText("Mink V3 | Nộp")
				RS.Remotes.CommF_:InvokeServer("Wenlocktoad", "3")
				all = 0
				task.wait(1)
			elseif ws == -2 then
				SetText(" Mink V3 DONE!")
			end
		end
	end,
	["Fishman"] = function()
		local lv = GetRaceLevel()
		if lv == 1 then
			SetText("Fishman | V2")
			_G.FarmV2 = true
			RunGetV2()
		end
		if lv == 2 then
			local ws = RS.Remotes.CommF_:InvokeServer("Wenlocktoad", "1")
			if ws == 0 then
				SetText("Fishman V3 | Nhận quest")
				RS.Remotes.CommF_:InvokeServer("Wenlocktoad", "2")
			elseif ws == 1 then
				SetText("Fishman V3 | Sea Beast")
				FarmFishmanV3()
			elseif ws == 2 then
				SetText("Fishman V3 | Nộp")
				RS.Remotes.CommF_:InvokeServer("Wenlocktoad", "3")
				task.wait(1)
			elseif ws == -2 then
				SetText(" Fishman V3 DONE!")
			end
		end
	end,
	["Skypiea"] = function()
		local lv = GetRaceLevel()
		if lv == 1 then
			SetText("Skypiea | V2")
			_G.FarmV2 = true
			RunGetV2()
		end
		if lv == 2 then
			local ws = InvokeTimeout("Wenlocktoad", 10, "1")
			if ws == 0 then
				SetText("Skypiea V3 | Nhận quest")
				RS.Remotes.CommF_:InvokeServer("Wenlocktoad", "2")
				getgenv().KilledPlayers = {}
			elseif ws == 1 then
				SetText("Skypiea V3 | Tìm mục tiêu hợp lệ (+/- 200 Lv)")
				local targetPlayer = nil

				for _, p in pairs(GetPlayers()) do
					if IsAngelHelpAcc(p.Name) and GetPlayerRace(p) == "Skypiea" and IsValidLevel(p) then
						targetPlayer = p
						break
					end
				end
				if not targetPlayer then
					for _, p in pairs(GetPlayers()) do
						if
							getgenv().Get6V3Coop.AllowedTarget(p.Name)
							and GetPlayerRace(p) == "Skypiea"
							and IsValidLevel(p)
						then
							targetPlayer = p
							break
						end
					end
				end
				if targetPlayer then
					local killed = AttackPlayer(targetPlayer, "Skypiea V3")
					if killed then
						getgenv().KilledPlayers[targetPlayer.UserId] = true
						SetText(" Skypiea V3 | Đã giết " .. targetPlayer.Name)
						task.wait(3)
					end
				else
					local helpJob = FindAngelHelpServer()
					if helpJob then
						SetText("Skypiea V3 | Join server help angel")
						JoinHelpServer(helpJob)
						task.wait(5)
					else
						SetText(" Skypiea help: " .. angelHelpDbg .. " -> Hop Server")
						task.wait(3)
						HopServer()
					end
				end
			elseif ws == 2 then
				SetText("Skypiea V3 | Nộp quest")
				RS.Remotes.CommF_:InvokeServer("Wenlocktoad", "3")
				getgenv().KilledPlayers = {}
				task.wait(1)
			elseif ws == -2 then
				SetText(" Skypiea V3 DONE!")
				getgenv().KilledPlayers = {}
			end
		end
	end,
	["Ghoul"] = function()
		return RaceFlow.RunGhoul()
	end,

	["Cyborg"] = function()
		if getCurrentRace() ~= "Cyborg" then
			GetCyborgFirstTime()
			return
		end
		local level = GetRaceLevel()
		if level == 1 then
			_G.FarmV2 = true
			RunGetV2()
			return
		end
		if level ~= 2 then
			return
		end
		local state = RaceFlow.InvokeNumber("Wenlocktoad", 6, "1")
		if state == 0 then
			SetText("Cyborg V3 | Starting quest")
			InvokeTimeout("Wenlocktoad", 6, "2")
		elseif state == 1 then
			local fruit = GetFruitOnHand()
			if not fruit then
				local stored = TakeFruitInventory(true)
				if stored then
					SetText("Cyborg V3 | Loading stored fruit")
					InvokeTimeout("LoadFruit", 8, stored)
					task.wait(1)
				else
					SetText("Cyborg V3 | A spare fruit is required")
					task.wait(3)
				end
				return
			end
			SetText("Cyborg V3 | Submitting " .. fruit.Name)
			EquipToolByName(fruit.Name)
			task.wait(0.3)
			if getCurrentRace() == "Cyborg" and RaceFlow.Alive() then
				InvokeTimeout("Wenlocktoad", 8, "3")
			end
		elseif state == 2 then
			InvokeTimeout("Wenlocktoad", 8, "3")
		end
		if RaceFlow.Verify("Cyborg", true) then
			StoreFruitLocal()
		end
	end,
}

do
	local state = { Skip = {}, Kills = 0, NextPvp = 0 }
	local function protected(player)
		local char = player.Character
		if not char or char:FindFirstChildOfClass("ForceField") then
			return true
		end
		for _, object in ipairs({ player, char }) do
			for _, name in ipairs({ "NoPvP", "SafeZone", "PvpDisabled", "PvPDisabled", "PVPDisabled" }) do
				if object:GetAttribute(name) == true then
					return true
				end
				local value = object:FindFirstChild(name)
				if value and value:IsA("BoolValue") and value.Value then
					return true
				end
			end
		end
		local root = char:FindFirstChild("HumanoidRootPart")
		local origin = workspace:FindFirstChild("_WorldOrigin")
		local zones = origin and origin:FindFirstChild("SafeZones")
		if root and zones then
			for _, zone in ipairs(zones:GetChildren()) do
				if zone:IsA("BasePart") then
					local point = zone.CFrame:PointToObjectSpace(root.Position)
					local half = zone.Size * 0.5
					if math.abs(point.X) <= half.X and math.abs(point.Y) <= half.Y and math.abs(point.Z) <= half.Z then
						return true
					end
				end
			end
		end
		return false
	end
	local function eligible(player)
		if player == LP or not player.Parent then
			return false
		end
		local coop = getgenv().Get6V3Coop
		if coop and not coop.AllowedTarget(player.Name) then
			return false
		end
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local root = char and char:FindFirstChild("HumanoidRootPart")
		return root ~= nil
			and hum ~= nil
			and hum.Health > 0
			and not protected(player)
			and os.clock() >= (state.Skip[player.UserId] or 0)
	end
	local function stopTarget(seconds)
		if state.Target and seconds then
			state.Skip[state.Target.UserId] = os.clock() + seconds
		end
		state.Target, state.Character, state.Started, state.LastHP, state.LastDamage, state.Engaged =
			nil, nil, nil, nil, nil, nil
		RaceFlow.ClearCombat()
	end
	local function chooseTarget()
		local root = RaceFlow.Root()
		if not root then
			return nil
		end
		local best, distance
		distance = math.huge
		for _, player in ipairs(Services.Players:GetPlayers()) do
			if eligible(player) then
				local target = player.Character.HumanoidRootPart
				local d = (root.Position - target.Position).Magnitude
				if IsAngelHelpAcc(player.Name) then
					d *= 0.25
				end
				if d < distance then
					best, distance = player, d
				end
			end
		end
		return best
	end
	function RaceFlow.RunGhoul()
		if not RaceFlow.Alive() or getCurrentRace() ~= "Ghoul" then
			stopTarget()
			return false
		end
		if state.Job ~= game.JobId then
			state.Job, state.Skip, state.Kills = game.JobId, {}, 0
			stopTarget()
		end
		local root, hum, char = RaceFlow.Root()
		if not root then
			stopTarget()
			SetText("Ghoul V3 | Waiting for respawn")
			return false
		end
		local level = GetRaceLevel("Ghoul")
		if level == 1 then
			_G.FarmV2 = true
			RunGetV2()
			return false
		end
		if level == 3 then
			stopTarget()
			return HasRaceV3("Ghoul")
		end
		local quest = RaceFlow.Wenlock(false)
		if getCurrentRace() ~= "Ghoul" or not RaceFlow.Alive() then
			stopTarget()
			return false
		end
		RaceFlow.Phase = "Ghoul V3"
		if quest == -2 then
			stopTarget()
			return RaceFlow.Verify("Ghoul", true)
		end
		if quest == 0 then
			stopTarget()
			SetText("Ghoul V3 | Starting quest")
			InvokeTimeout("Wenlocktoad", 6, "2")
			state.Kills = 0
			return false
		end
		if quest == 2 then
			stopTarget()
			SetText("Ghoul V3 | Server confirmed quest: submitting")
			InvokeTimeout("Wenlocktoad", 8, "3")
			return RaceFlow.Verify("Ghoul", true)
		end
		if quest ~= 1 then
			stopTarget()
			SetText("Ghoul V3 | Waiting for quest state")
			return false
		end
		if os.clock() >= state.NextPvp then
			state.NextPvp = os.clock() + 3
			InvokeTimeout("EnablePvp", 4)
		end
		if state.Target then
			local old = state.Character and state.Character:FindFirstChildOfClass("Humanoid")
			if old and old.Health <= 0 then
				state.Kills += 1
				stopTarget(45)
			elseif state.Target.Character ~= state.Character or not eligible(state.Target) then
				stopTarget(10)
			end
		end
		if not state.Target then
			local player = chooseTarget()
			if not player then
				stopTarget()
				state.EmptySince = state.EmptySince or os.clock()
				local coop = getgenv().Get6V3Coop
				SetText("Ghoul V3 | Waiting for eligible PvP target")
				if not (coop and coop.enabled) and os.clock() - state.EmptySince >= 15 then
					RaceFlow.Hop("Ghoul V3 | Finding PvP server", 8)
				end
				return false
			end
			state.EmptySince = nil
			state.Target, state.Character, state.Started = player, player.Character, os.clock()
			state.LastHP = player.Character:FindFirstChildOfClass("Humanoid").Health
			state.LastDamage = os.clock()
		end
		local player = state.Target
		local targetChar = state.Character
		local targetRoot = targetChar:FindFirstChild("HumanoidRootPart")
		local targetHum = targetChar:FindFirstChildOfClass("Humanoid")
		local function active()
			return RaceFlow.Alive()
				and getCurrentRace() == "Ghoul"
				and LP.Character == char
				and root.Parent ~= nil
				and hum.Health > 0
				and player.Character == targetChar
				and targetRoot.Parent ~= nil
				and targetHum.Health > 0
				and eligible(player)
		end
		if not active() then
			stopTarget(10)
			return false
		end
		local env = getgenv()
		env.Get6V3PvPActive = true
		env.__Get6V3GhoulCombat = env.__Get6V3GhoulCombat or {}
		env.__Get6V3GhoulCombat.Active = true
		env.__Get6V3GhoulCombat.Target = player.Name
		local distance = (root.Position - targetRoot.Position).Magnitude
		if distance > 12 then
			env.AimPos = nil
			local goal = targetRoot.CFrame * CFrame.new(0, 3, 2)
			TweenToPlayer(CFrame.lookAt(goal.Position, targetRoot.Position), 275, 12)
			SetText(string.format("Ghoul V3 | Approaching %s | %.0f studs", player.Name, distance))
			if os.clock() - state.Started > 10 and not state.Engaged then
				stopTarget(30)
			end
		else
			StopPlayerTween()
			state.Engaged = true
			env.AimPos = targetRoot.CFrame
			PlayerNormalClick()
			if type(env.Attack) == "function" then
				env.Attack()
			end
			RaceFlow.CastSkills(targetRoot, active)
			SetText(string.format("Ghoul V3 | %s | %.0f HP", player.Name, targetHum.Health))
		end
		if state.Target then
			if targetHum.Health < state.LastHP then
				state.LastHP, state.LastDamage = targetHum.Health, os.clock()
			end
			if (state.Engaged and os.clock() - state.LastDamage > 18) or os.clock() - state.Started > 40 then
				stopTarget(60)
			end
		end
		return false
	end
	RaceFlow.GhoulTargetEligible = eligible
	RaceFlow.StopGhoul = stopTarget
end

do
	local dealers = {
		CFrame.new(-16204.88, 7.76, 473.98),
		CFrame.new(-16192.57, 11.06, 1741.49),
		CFrame.new(-993.02, 10.18, -14033.12),
		CFrame.new(-1845.97, 6.75, -11484.28),
		CFrame.new(-412.95, 9.31, 5265.53),
		CFrame.new(-9533.09, 5.92, -8326.89),
	}
	local points = {
		Vector3.new(-22000, 5, 4500),
		Vector3.new(-20500, 5, -6500),
		Vector3.new(-14500, 5, -15500),
		Vector3.new(-3500, 5, -19500),
		Vector3.new(6500, 5, -10500),
		Vector3.new(7500, 5, 5000),
	}

	function RaceFlow.DragonInvoke(command, action)
		local modules = RS:FindFirstChild("Modules")
		local net = modules and modules:FindFirstChild("Net")
		local remote = net and net:FindFirstChild("RF/InteractDragonQuest")
		if not remote then
			return nil
		end
		local payload = { NPC = "Dragon Wizard", Command = command, Action = action }
		return RaceFlow.Remote(remote, 8, payload)
	end

	function RaceFlow.DracoState()
		local result = RaceFlow.DragonInvoke("Speak")
		return type(result) == "table" and result or nil
	end

	function RaceFlow.AcquireDraco()
		if getCurrentRace() == "Draco" then
			return true
		end
		local current = getCurrentRace()
		if current and RaceListHas(current) and not HasRaceV3(current) then
			return false
		end
		if not CheckSea(3) then
			SetText("Draco | Travel Sea 3")
			InvokeTimeout("TravelZou", 8)
			task.wait(6)
			return false
		end
		local state = RaceFlow.DracoState()
		if not state then
			SetText("Draco | Waiting for Dragon Wizard")
			return false
		end
		if state.CanTransform then
			SetText("Draco | Changing race")
			current = getCurrentRace()
			if current and RaceListHas(current) and not HasRaceV3(current) then
				return false
			end
			RaceFlow.DragonInvoke("DragonRace")
			local deadline = os.clock() + 10
			repeat
				task.wait(0.25)
			until not RaceFlow.Alive() or getCurrentRace() == "Draco" or os.clock() >= deadline
		elseif state.CanLearnTether then
			SetText("Draco | Learning Dragon Tether")
			RaceFlow.DragonInvoke("LearnTether")
		elseif state.TetherLearned then
			SetText("Draco | Dragon Egg required")
		else
			SetText("Draco | Dragon Talon and Black Belt required")
		end
		return getCurrentRace() == "Draco"
	end

	local lastInventory = -math.huge
	local function material(name)
		if os.clock() - lastInventory >= 2 then
			lastInventory = os.clock()
			RefreshInventory()
		end
		local item = Boneconoi.Backpack and Boneconoi.Backpack[name]
		return item and tonumber(item.Count) or 0
	end

	local function findTerror()
		for _, containerName in ipairs({ "Enemies", "SeaBeasts" }) do
			local container = workspace:FindFirstChild(containerName)
			if container then
				for _, model in ipairs(container:GetChildren()) do
					if model:IsA("Model") and model.Name:lower():gsub("[%s_%-]", ""):find("terrorshark", 1, true) then
						local hum = model:FindFirstChildWhichIsA("Humanoid")
						local health = model:FindFirstChild("Health", true)
						local root = model:FindFirstChild("HumanoidRootPart", true) or model.PrimaryPart
						local hp = hum and hum.Health
							or health and health:IsA("ValueBase") and tonumber(health.Value)
							or 0
						if root and hp > 0 then
							return model, root
						end
					end
				end
			end
		end
	end

	local function fightTerror(model, root)
		VapeBoatStop()
		local hum = LP.Character and LP.Character:FindFirstChildOfClass("Humanoid")
		if hum then
			VapeUnseat(hum)
		end
		BeginNPCCombat(model)
		EquipByTip("Melee")
		TweenTo(root.CFrame * CFrame.new(0, 90, 0))
		getgenv().AimPos = root.CFrame
		SetText("Draco V3 | Fighting Terrorshark")
		for _, key in ipairs({ "Z", "X", "C", "V" }) do
			if not RaceFlow.Alive() or getCurrentRace() ~= "Draco" or not root.Parent then
				break
			end
			UseSkill(key, true)
		end
	end

	local function sail()
		local boat = CheckBoat()
		local seat = boat and VapeFindHelm(boat)
		local root = LP.Character and LP.Character:FindFirstChild("HumanoidRootPart")
		local hum = LP.Character and LP.Character:FindFirstChildOfClass("Humanoid")
		if not root or not hum or hum.Health <= 0 then
			return
		end
		if not boat or not seat then
			VapeBoatStop()
			local dealer, distance = dealers[1], math.huge
			for _, cf in ipairs(dealers) do
				local d = (root.Position - cf.Position).Magnitude
				if d < distance then
					dealer, distance = cf, d
				end
			end
			SetText("Draco V3 | Buying boat")
			if RaceFlow.MoveTo(dealer, 12, 120) then
				for _, name in ipairs({ "PirateBrigade", "Guardian", "Dinghy" }) do
					if not RaceFlow.Alive() then
						return
					end
					InvokeTimeout("BuyBoat", 8, name)
					task.wait(1)
					if CheckBoat() then
						break
					end
				end
			end
			return
		end
		if not VapeSeatedOn(hum, seat) then
			VapeBoatStop()
			if (root.Position - seat.Position).Magnitude > 10 then
				TweenTo(seat.CFrame * CFrame.new(0, 2, 0))
			else
				RaceFlow.StopMovement()
				VapeSitSeat(seat)
			end
			return
		end
		local target = points[(math.floor(os.clock() / 100) % #points) + 1]
		SetText("Draco V3 | Sailing for Terrorshark")
		VapeDriveToward(seat, target)
	end

	function RaceFlow.RunDraco()
		if getCurrentRace() ~= "Draco" then
			return false
		end
		RaceFlow.Phase = "Draco Ascension"
		if HasRaceV3("Draco") then
			return true
		end
		if not CheckSea(3) then
			InvokeTimeout("TravelZou", 8)
			task.wait(6)
			return false
		end
		local state = RaceFlow.DracoState()
		if not state then
			SetText("Draco | Waiting for Ascension state")
			return false
		end
		local stage = state.AvailableVQuest
		if state.V4 == true then
			RaceFlow.Owned.Draco = true
			return true
		elseif stage == "V2" or stage == "V3" then
			RaceFlow.Levels.Draco = stage == "V2" and 1 or 2
			SetText("Draco " .. stage .. " | Starting quest")
			RaceFlow.DragonInvoke("Ascension", "Begin")
			task.wait(2)
		elseif stage == "V2InProgress" then
			RaceFlow.Levels.Draco = 1
			local count = material("Fire Flower")
			SetText("Draco V2 | Fire Flower " .. count .. "/5")
			if count < 5 then
				RaceFlow.FarmFlowerStep()
			end
		elseif stage == "V2TurnInReady" or stage == "V3TurnInReady" then
			local v3 = stage == "V3TurnInReady"
			RaceFlow.Levels.Draco = v3 and 2 or 1
			VapeBoatStop()
			VapeUnseat(LP.Character and LP.Character:FindFirstChildOfClass("Humanoid"))
			if
				RaceFlow.FarmMoney(v3 and 3000000 or 1000000, function()
					return RaceFlow.Alive() and getCurrentRace() == "Draco"
				end)
				and RaceFlow.Alive()
				and getCurrentRace() == "Draco"
			then
				SetText("Draco | Completing " .. (v3 and "V3" or "V2"))
				RaceFlow.DragonInvoke("Ascension", "Complete")
				task.wait(2)
				if v3 then
					return RaceFlow.Verify("Draco", true)
				end
			end
		elseif stage == "V3CantStart" then
			RaceFlow.Levels.Draco = 2
			SetText("Draco V3 | Required level not reached")
			task.wait(3)
		elseif stage == "V3InProgress" then
			RaceFlow.Levels.Draco = 2
			local model, root = findTerror()
			if model then
				fightTerror(model, root)
			else
				sail()
			end
		else
			SetText("Draco | Waiting for confirmed Ascension state")
			task.wait(2)
		end
		return false
	end
end
getgenv().V3Farms.Draco = RaceFlow.RunDraco

do
	local ok, err = pcall(PrintV3Status)
	if not ok then
		RaceFlow.Errors += 1
		warn("[Race Status] " .. tostring(err))
	end
end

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

local configuredRaces = getgenv().Kurinian and getgenv().Kurinian.RaceList or {}
local currentRace = getCurrentRace()
local raceOrder = {}
local currentRaceIsConfigured = currentRace and table.find(configuredRaces, currentRace) ~= nil

local function AngelHelpLoop()
	SetText("Angel Help mode | Race: " .. tostring(GetPlayerRace(LP) or "?"))
	if GetPlayerRace(LP) ~= "Skypiea" then
		SetText("WARN: Help khong phai Angel - killer Skypiea se bo qua!")
	end
	local helpSpot = HelpHoldCFrame()
	while V3RunAlive() and not getgenv().StopV3 do
		task.wait(5)
		pcall(function()
			if type(isaccmain) == "table" then
				isaccmain[LP.Name] = nil
				isaccmain[string.lower(tostring(LP.Name))] = nil
			end
			if worldMap[game.PlaceId] ~= "World2" then
				SetText("Angel Help | Ve Sea 2...")
				RS.Remotes.CommF_:InvokeServer("TravelDressrosa")
				task.wait(10)
			else
				HelpPostServer()
				local char = LP.Character
				local hrp = char and char:FindFirstChild("HumanoidRootPart")
				local hum = char and char:FindFirstChildOfClass("Humanoid")
				if hrp and hum and hum.Health > 0 then
					if (hrp.Position - helpSpot.Position).Magnitude > 25 then
						TweenTo(helpSpot)
					end
				end
			end
		end)
	end
end

do
	local ac = HelpCfg()
	print(
		"[AngelHelp] build=20240920 HopAccountHelp="
			.. tostring(ac.HopAccountHelp)
			.. " list="
			.. table.concat(HelpList(), ",")
			.. " me="
			.. tostring(LP and LP.Name)
			.. " isHelp="
			.. tostring(IsAngelHelpAcc())
	)
end
getgenv().Get6V3Coop.Wait()
if not getgenv().Get6V3Coop.enabled and IsAngelHelpAcc() then
	AngelHelpLoop()
	return
end

if currentRaceIsConfigured then
	table.insert(raceOrder, currentRace)
end
for _, targetRace in ipairs(configuredRaces) do
	if targetRace ~= currentRace or not currentRaceIsConfigured then
		table.insert(raceOrder, targetRace)
	end
end

SetText(table.concat(configuredRaces, ", "))
World2 = CheckSea(2)

local function runFarm(race)
	if RaceFlow.Locked or getCurrentRace() ~= race then
		return false
	end
	local farm = getgenv().V3Farms[race]
	if type(farm) ~= "function" then
		SetText("Race | No farm available for " .. tostring(race))
		return false
	end
	RaceFlow.Locked = race
	local ok, err = xpcall(function()
		while RaceFlow.Alive() and getCurrentRace() == race do
			getgenv().Get6V3Coop.Wait()
			if not RaceFlow.Alive() or getCurrentRace() ~= race then
				break
			end
			if not getgenv().Get6V3Coop.enabled and IsAngelHelpAcc() then
				break
			end
			if HasRaceV3(race) then
				break
			end
			local char = LP.Character
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			if not hum or hum.Health <= 0 then
				RaceFlow.Phase = "Respawning"
				task.wait(1)
				continue
			end
			if race == "Draco" then
				farm()
			else
				local level = GetRaceLevel(race)
				RaceFlow.Levels[race] = level
				if not level then
					SetText(race .. " | Waiting for upgrade state")
					task.wait(2)
					continue
				end
				if level >= 3 then
					break
				end
				RaceFlow.Phase = level == 1 and "Upgrade V2" or "Upgrade V3"
				local active = function()
					return RaceFlow.Alive() and getCurrentRace() == race
				end
				if not RaceFlow.FarmMoney(level == 1 and 500000 or 2000000, active) then
					break
				end
				if not active() then
					break
				end
				if not CheckSea(2) then
					SetText(race .. " | Returning to Sea 2")
					InvokeTimeout("TravelDressrosa", 8)
					task.wait(6)
					continue
				end
				RaceFlow.Phase = level == 1 and "Upgrade V2" or "Upgrade V3"
				farm()
			end
			task.wait(0.5)
		end
	end, function(e)
		return tostring(e)
	end)
	RaceFlow.Locked = nil
	RaceFlow.TargetBeli = 0
	if RaceFlow.StopGhoul then
		RaceFlow.StopGhoul()
	end
	local sea = getgenv().__Get6V3SeaCombat
	if sea and sea.Stop then
		pcall(sea.Stop)
	end
	_G.FarmV2 = false
	RaceFlow.StopMovement()
	VapeBoatStop()
	getgenv().AimPos = nil
	getgenv().LatestPredictedPos = nil
	getgenv().Get6V3PvPActive = false
	if getgenv().__Get6V3GhoulCombat then
		getgenv().__Get6V3GhoulCombat.Active = false
	end
	if RaceFlow.ReleaseFarm then
		RaceFlow.ReleaseFarm()
	end
	if not ok then
		RaceFlow.Errors += 1
		getgenv().Get6V3LastFarmError = err
		warn("[Race Farm] " .. err)
		SetText(race .. " | Retrying after error")
		task.wait(2)
	end
	if HasRaceV3(race) then
		SetText(race .. " V3 verified")
		local reporter = getgenv().__VapeHubReporter
		if reporter and reporter.NotifyRace then
			pcall(reporter.NotifyRace, race)
		end
		getgenv().Get6V3Coop.Poll(true)
		return true
	end
	return false
end

task.spawn(function()
	while RaceFlow.Alive() do
		pcall(RefreshInventory)
		task.wait(5)
	end
end)

while RaceFlow.Alive() do
	if RaceFlow.HopUntil and os.clock() < RaceFlow.HopUntil then
		task.wait(0.5)
		continue
	end
	getgenv().Get6V3Coop.Poll(false)
	getgenv().Get6V3Coop.Wait()
	if not RaceFlow.Alive() then
		break
	end
	if not getgenv().Get6V3Coop.enabled and IsAngelHelpAcc() then
		AngelHelpLoop()
		break
	end
	if #configuredRaces == 0 then
		SetText("Race list is empty")
		break
	end
	RaceFlow.RefreshTitles(false)
	local current = getCurrentRace()
	if not current then
		SetText("Race | Waiting for player data")
		task.wait(1)
		continue
	end
	local target
	for _, race in ipairs(configuredRaces) do
		if not HasRaceV3(race) then
			target = race
			break
		end
	end
	if not target then
		RaceFlow.Complete = true
		RaceFlow.Phase = "Completed"
		SetText("All configured races: V3 verified")
		local reporter = getgenv().__VapeHubReporter
		if reporter and reporter.PostOnce then
			pcall(reporter.PostOnce)
		end
		break
	end
	if RaceListHas(current) and not HasRaceV3(current) then
		runFarm(current)
	else
		RaceFlow.Phase = "Choose race"
		local ok, err = pcall(switchToRace, target)
		if not ok then
			RaceFlow.Errors += 1
			warn("[Race Change] " .. tostring(err))
			SetText("Race | Retrying change to " .. target)
		end
	end
	task.wait(1)
end

RaceFlow.StopMovement()
VapeBoatStop()
while RaceFlow.Complete and getgenv().Get6V3Coop.enabled and RaceFlow.Alive() do
	getgenv().Get6V3Coop.Poll(false)
	getgenv().Get6V3Coop.Wait()
	task.wait(1)
end
