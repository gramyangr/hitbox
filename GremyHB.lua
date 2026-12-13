local __DARKLUA_BUNDLE_MODULES={cache={}::any}do do local function __modImpl()local hasSetStackHidden = type(setstackhidden) == "function"

local FOV_DIAGONAL = Enum.FieldOfViewMode.Diagonal
local FOV_MAX_AXIS = Enum.FieldOfViewMode.MaxAxis

local ROOT_PART_NAMES = {
	"HumanoidRootPart",
	"Root",
	"UpperTorso",
	"Torso",
	"Head",
}

local function hideStackFn(fn)
	if hasSetStackHidden and type(fn) == "function" then
		pcall(setstackhidden, fn, true)
	end
	return fn
end

local function cloneDeep(src, seen)
	if type(src) ~= "table" then return src end
	if seen and seen[src] then return seen[src] end
	seen = seen or {}
	local copy = table.clone(src)
	seen[src] = copy
	for k, v in copy do
		if type(v) == "table" then
			copy[k] = cloneDeep(v, seen)
		end
	end
	return copy
end

local function isEmptyList(t)
	return t == nil or (type(t) == "table" and next(t) == nil)
end

local function disconnectList(conns)
	if not conns then return end
	for i = 1, #conns do
		local conn = conns[i]
		if conn and conn.Connected then
			conn:Disconnect()
		end
	end
end

local function resolveCharacterRoot(char, allowFallbackSearch)
	if not char or not char.Parent then return nil end
	local primary = char.PrimaryPart
	if primary and primary.Parent ~= nil and primary:IsA("BasePart") then
		return primary
	end
	for i = 1, #ROOT_PART_NAMES do
		local part = char:FindFirstChild(ROOT_PART_NAMES[i])
		if part and part:IsA("BasePart") then
			return part
		end
	end
	if allowFallbackSearch ~= false then
		return char:FindFirstChildWhichIsA("BasePart", true)
	end
	return nil
end

local function computeFocalLength(vpX, vpY, fov, fovMode)
	local halfTan = math.tan(math.rad(math.clamp(fov or 70, 1, 179) * 0.5))
	local refAxis = vpY
	if fovMode == FOV_DIAGONAL then
		refAxis = math.sqrt(vpX * vpX + vpY * vpY)
	elseif fovMode == FOV_MAX_AXIS then
		refAxis = math.max(vpX, vpY)
	end
	return halfTan > 0 and ((refAxis * 0.5) / halfTan) or 500
end

return {
	HideStackFn          = hideStackFn,
	CloneDeep            = cloneDeep,
	IsEmptyList          = isEmptyList,
	DisconnectList       = disconnectList,
	ResolveCharacterRoot = resolveCharacterRoot,
	ComputeFocalLength   = computeFocalLength,
}
end function __DARKLUA_BUNDLE_MODULES.a():typeof(__modImpl())local v=__DARKLUA_BUNDLE_MODULES.cache.a if not v then v={c=__modImpl()}__DARKLUA_BUNDLE_MODULES.cache.a=v end return v.c end end do local function __modImpl()
local hasLoadstring = type(loadstring) == "function"

local bootHttpGet = (function()
	local ok, fn = pcall(function() return game.HttpGet end)
	return (ok and type(fn) == "function") and fn or nil
end)()

local httpRequestFn = (function()
	local candidates = {
		request,
		http_request,
		type(http) == "table" and http.request or nil,
	}
	for i = 1, #candidates do
		if type(candidates[i]) == "function" then
			return candidates[i]
		end
	end
	return nil
end)()

local cachedHttpMode = nil

local function callGameHttpGet(url)
	return game:HttpGet(url)
end

local function tryHttpMode(mode, url)
	if mode == "namecall" then
		local ok, res = pcall(callGameHttpGet, url)
		if ok and type(res) == "string" and res ~= "" then return res end
	elseif mode == "cached" and bootHttpGet then
		local ok, res = pcall(bootHttpGet, game, url)
		if ok and type(res) == "string" and res ~= "" then return res end
	elseif mode == "request" and httpRequestFn then
		local ok, resp = pcall(httpRequestFn, { Url = url, Method = "GET" })
		if ok and type(resp) == "table" and type(resp.Body) == "string" and resp.Body ~= "" then
			local statusOk = (resp.Success ~= false) and (not resp.StatusCode or (resp.StatusCode >= 200 and resp.StatusCode < 300))
			if statusOk then return resp.Body end
		end
	end
	return nil
end

local Http = {}

function Http.Get(url)
	if type(url) ~= "string" or url == "" then return nil end
	if cachedHttpMode then
		return tryHttpMode(cachedHttpMode, url)
	end
	local modes = { "namecall", "cached", "request" }
	for i = 1, #modes do
		local res = tryHttpMode(modes[i], url)
		if res then
			cachedHttpMode = modes[i]
			return res
		end
	end
	return nil
end

function Http.Compile(source)
	if not hasLoadstring or type(source) ~= "string" or source == "" then
		return nil
	end
	local ok, fn = pcall(loadstring, source)
	return (ok and type(fn) == "function") and fn or nil
end

function Http.FetchFn(url)
	local source = Http.Get(url)
	return source and Http.Compile(source) or nil
end

function Http.LoadURL(url, requireResult, ...)
	local fn = Http.FetchFn(url)
	if fn then
		local okRun, result = pcall(fn, ...)
		if okRun and (not requireResult or result) then
			return true, result
		end
	end
	return false, nil
end

return Http
end function __DARKLUA_BUNDLE_MODULES.b():typeof(__modImpl())local v=__DARKLUA_BUNDLE_MODULES.cache.b if not v then v={c=__modImpl()}__DARKLUA_BUNDLE_MODULES.cache.b=v end return v.c end end do local function __modImpl()
local cloneref = type(cloneref) == "function" and cloneref or function(obj) return obj end

-- Services
local Players   = cloneref(game:GetService("Players"))
local Workspace = cloneref(game:GetService("Workspace"))
local Terrain   = Workspace.Terrain

-- Constants / Config
local MAX_PENDING_NPC_WATCHES = 128
local LIMB_REFRESH_SYNC_CAP   = 24
local DESC_SCAN_SLICE         = 250
local DEAD_STATE              = Enum.HumanoidStateType.Dead

local util = __DARKLUA_BUNDLE_MODULES.a()

local NON_CONTAINER_CLASSES = {
	Part            = true,
	MeshPart        = true,
	WedgePart       = true,
	CornerWedgePart = true,
	TrussPart       = true,
	UnionOperation  = true,
	Seat            = true,
	VehicleSeat     = true,
	SpawnLocation   = true,
	Decal           = true,
	Texture         = true,
	Attachment      = true,
	Motor6D         = true,
	Weld            = true,
	WeldConstraint  = true,
	Sound           = true,
	ParticleEmitter = true,
	PointLight      = true,
	SpotLight       = true,
	SurfaceLight    = true,
	Script          = true,
	LocalScript     = true,
	ModuleScript    = true,
	NumberValue     = true,
	StringValue     = true,
	BoolValue       = true,
	ObjectValue     = true,
	IntValue        = true,
	SpecialMesh     = true,
	SurfaceGui      = true,
	BillboardGui    = true,
	Beam            = true,
	Trail           = true,
}

-- State
local localPlayer = Players.LocalPlayer

local function isLiveInstance(inst)
	if typeof(inst) ~= "Instance" then return false end
	local p = inst.Parent
	if p == nil then return false end
	if p == game then return true end
	local cn = p.ClassName
	if cn == "Workspace" or cn == "Players" then return true end
	return inst:IsDescendantOf(game)
end

local function isParented(inst)
	return inst ~= nil and inst.Parent ~= nil
end

local resolveCharacterRoot = util.ResolveCharacterRoot
local isEmptyList          = util.IsEmptyList

local function normalizeNPCDetectionMode(mode)
	if mode == "Smart" or mode == "All" then
		return mode
	end
	return "Humanoid"
end

local function hasBasePartChild(model, name)
	local c = model:FindFirstChild(name)
	return c ~= nil and c:IsA("BasePart")
end

local function hasHealthMarker(model)
	if type(model:GetAttribute("Health")) == "number"
		or type(model:GetAttribute("HP")) == "number"
		or type(model:GetAttribute("MaxHealth")) == "number" then
		return true
	end
	local h = model:FindFirstChild("Health") or model:FindFirstChild("HP")
	return h ~= nil and (h.ClassName == "NumberValue" or h.ClassName == "IntValue")
end

local function matchesHeuristicNPC(model, isWorkspaceFallback, targetLimbSeg)
	-- Tier 1: Standard rig anatomy without Humanoid (direct-child C calls, 0 allocs)
	local hasHead = hasBasePartChild(model, "Head")
	local hasHRP  = hasBasePartChild(model, "HumanoidRootPart")
	if hasHead and (hasHRP or hasBasePartChild(model, "UpperTorso") or hasBasePartChild(model, "Torso") or hasBasePartChild(model, "LowerTorso")) then
		return true
	end
	if hasHRP and (hasBasePartChild(model, "UpperTorso") or hasBasePartChild(model, "Torso")) then
		return true
	end

	-- Tier 2: AnimationController-driven custom rig (monsters, skinned meshes)
	if model:FindFirstChildOfClass("AnimationController") ~= nil then
		if not isWorkspaceFallback then
			return true
		end
		if hasHead or hasHRP
			or (targetLimbSeg and hasBasePartChild(model, targetLimbSeg))
			or hasHealthMarker(model) then
			return true
		end
	end

	return false
end

local function disconnectConn(conn)
	if conn and conn.Connected then
		conn:Disconnect()
	end
	return nil
end

local ConnectionManager = {}
ConnectionManager.__index = ConnectionManager

function ConnectionManager.new()
	return setmetatable({ _conns = {} }, ConnectionManager)
end

function ConnectionManager:Track(conn, label)
	if not conn then return nil end
	local conns = self._conns
	if label ~= nil then
		local prev = conns[label]
		if prev and prev ~= conn and prev.Connected then
			prev:Disconnect()
		end
		conns[label] = conn
	else
		conns[conn] = conn
	end
	return conn
end

function ConnectionManager:Connect(signal, fn, label)
	if not signal or not fn then return nil end
	return self:Track(signal:Connect(fn), label)
end

function ConnectionManager:Disconnect(label)
	if label == nil then return end
	local conn = self._conns[label]
	if not conn then return end
	self._conns[label] = nil
	if conn.Connected then conn:Disconnect() end
end

function ConnectionManager:DisconnectAll()
	local conns = self._conns
	for _, conn in conns do
		if conn.Connected then conn:Disconnect() end
	end
	table.clear(conns)
end

function ConnectionManager:Destroy()
	self:DisconnectAll()
end

local DEFAULTS = {
	PLAYER_ENABLED         = true,
	NPC_ENABLED            = false,
	NPC_FILTER             = nil,
	NPC_DIRECTORIES        = {},

	ON_CHARACTER_ADDED     = nil,
	ON_CHARACTER_REMOVING  = nil,
	ON_NPC_ADDED           = nil,
	ON_NPC_REMOVING        = nil,

	TARGET_LIMB            = nil,
	FORCEFIELD_CHECK       = false,
	STOP_TRACKING_ON_DEATH = true,
	DEATH_DETECT_METHOD    = "Health",
	NPC_DETECTION_MODE     = "Humanoid",
	CUSTOM_HEALTH_CHECK    = nil,
	CUSTOM_DEATH_EVENTS    = false,
	ON_LIMB_READY          = nil,
	ON_LIMB_LOST           = nil,
	ON_TARGET_REVIVED      = nil,

	NPC_SPAWN_WAIT_TIMEOUT = 5,

	GET_PLAYER_FROM_CHARACTER = nil,
	CUSTOM_CHARACTER_SYSTEM   = false,

	TEAM_MODE            = "none",
	CUSTOM_TEAM_RESOLVER = nil,
	TEAM_WHITELIST       = nil,
	TEAM_BLACKLIST       = nil,
	PLAYER_WHITELIST     = nil,
	PLAYER_BLACKLIST     = nil,
}

local FILTER_TABLE_KEYS = {
	TEAM_WHITELIST   = true,
	TEAM_BLACKLIST   = true,
	PLAYER_WHITELIST = true,
	PLAYER_BLACKLIST = true,
	NPC_DIRECTORIES  = true,
}

local function normalizeDirectoryPath(path)
	path = tostring(path or "")
	path = string.gsub(path, "^%s+", "")
	path = string.gsub(path, "%s+$", "")
	path = string.gsub(path, "^game:GetService%(%s*['\"]([^'\"]+)['\"]%s*%)", "%1")
	path = string.gsub(path, "^game%.", "")

	if string.lower(string.sub(path, 1, 9)) == "workspace" then
		local nextChar = string.sub(path, 10, 10)
		if nextChar == "" or nextChar == "." or nextChar == ":" or nextChar == "[" then
			path = "Workspace" .. string.sub(path, 10)
		end
	end

	path = string.gsub(path, ":%s*WaitForChild%(%s*['\"]([^'\"]+)['\"]%s*%)", ".%1")
	path = string.gsub(path, ":%s*FindFirstChild%(%s*['\"]([^'\"]+)['\"]%s*%)", ".%1")
	path = string.gsub(path, "%[%s*['\"]([^'\"]+)['\"]%s*%]", ".%1")
	path = string.gsub(path, "%.+", ".")
	path = string.gsub(path, "^%.", "")
	path = string.gsub(path, "%.$", "")

	return path
end

local function sanitizeDirectoryList(list)
	if type(list) ~= "table" then return {} end
	local out  = {}
	local seen = {}
	for i = 1, #list do
		local entry = list[i]
		if type(entry) == "string" then
			local norm = normalizeDirectoryPath(entry)
			if norm ~= "" and not seen[norm] then
				seen[norm]     = true
				out[#out + 1]  = norm
			end
		elseif typeof(entry) == "Instance" and not seen[entry] then
			seen[entry]   = true
			out[#out + 1] = entry
		end
	end
	return out
end

local function areListsEqual(a, b)
	if a == b then return true end
	if isEmptyList(a) and isEmptyList(b) then return true end
	if type(a) ~= "table" or type(b) ~= "table" then return false end
	local n = #a
	if n ~= #b then return false end
	for i = 1, n do
		if a[i] ~= b[i] then return false end
	end
	return true
end

local function mergeSettings(user)
	local s = table.clone(DEFAULTS)
	if type(user) == "table" then
		for k, v in user do
			if k == "NPC_DIRECTORIES" then
				s[k] = sanitizeDirectoryList(v)
			elseif FILTER_TABLE_KEYS[k] and type(v) == "table" then
				s[k] = table.clone(v)
			else
				s[k] = v
			end
		end
	end

	if type(s.NPC_DIRECTORIES) ~= "table" then
		s.NPC_DIRECTORIES = {}
	elseif not (type(user) == "table" and type(user.NPC_DIRECTORIES) == "table") then
		s.NPC_DIRECTORIES = table.clone(s.NPC_DIRECTORIES)
	end

	s.NPC_DETECTION_MODE = normalizeNPCDetectionMode(s.NPC_DETECTION_MODE)

	return s
end

local function compilePlayerList(list)
	if type(list) ~= "table" or #list == 0 then return nil end
	local byId, byName, byInst = {}, {}, {}
	for i = 1, #list do
		local entry = list[i]
		local t = type(entry)
		if t == "number" then
			byId[entry] = true
		elseif t == "string" then
			byName[entry] = true
		elseif typeof(entry) == "Instance" and entry.ClassName == "Player" then
			byInst[entry] = true
		end
	end
	return { byId = byId, byName = byName, byInst = byInst }
end

local function compileTeamList(list)
	if type(list) ~= "table" or #list == 0 then return nil end
	local byName, byInst = {}, {}
	for i = 1, #list do
		local entry = list[i]
		if type(entry) == "string" then
			byName[entry] = true
		elseif typeof(entry) == "Instance" and entry.ClassName == "Team" then
			byInst[entry] = true
		end
	end
	return { byName = byName, byInst = byInst }
end

local function matchCompiledPlayer(compiled, player)
	return compiled.byInst[player] == true
		or compiled.byId[player.UserId] == true
		or compiled.byName[player.Name] == true
end

local function matchCompiledTeam(compiled, team)
	if team == nil then return false end
	if typeof(team) == "Instance" then
		return compiled.byInst[team] == true or compiled.byName[team.Name] == true
	end
	return compiled.byInst[team] == true or compiled.byName[tostring(team)] == true
end

local function getPlayerFromCharacter(settings, model)
	local custom = settings.GET_PLAYER_FROM_CHARACTER
	if custom then
		local ok, result = pcall(custom, model)
		if ok and result ~= nil then return result end
		return nil
	end
	return Players:GetPlayerFromCharacter(model)
end

local function parseLimbPath(targetLimb)
	if type(targetLimb) ~= "string" or targetLimb == "" then return nil end
	local segs     = {}
	local stepKeys = {}
	local intKeys  = {}
	for seg in string.gmatch(targetLimb, "[^%.]+") do
		local t = string.match(seg, "^%s*(.-)%s*$")
		if t ~= "" then
			local idx = #segs + 1
			segs[idx]     = t
			stepKeys[idx] = "Step" .. idx
			intKeys[idx]  = "Int" .. idx
		end
	end
	if #segs == 0 then return nil end
	return { segs = segs, stepKeys = stepKeys, intKeys = intKeys }
end

local function splitNormalizedRoot(path)
	if type(path) ~= "string" or path == "" then return nil, nil, true end
	local norm = normalizeDirectoryPath(path)
	if norm == "" then return nil, nil, true end

	local parts = string.split(norm, ".")
	if #parts == 0 then return nil, nil, true end

	local rawHead = parts[1]
	local head    = string.lower(rawHead)
	local root

	if head == "game" then
		root = game
	elseif head == "workspace" then
		root = Workspace
	else
		local ok, svc = pcall(game.GetService, game, rawHead)
		if not ok or not svc then
			return nil, nil, true
		end
		root = cloneref(svc)
	end

	return root, parts, false
end

local function resolvePathImmediate(path)
	local current, parts = splitNormalizedRoot(path)
	if not current then return nil end

	for i = 2, #parts do
		local part = parts[i]
		if part ~= "" then
			current = current:FindFirstChild(part)
			if not current then return nil end
		end
	end

	return current
end

local scratchHealthGuards = {}

local function disconnectList(list)
	if not list then return end
	for _, c in list do
		if c and c.Connected then
			c:Disconnect()
		end
	end
	table.clear(list)
end

local function findMatchingChild(container, name, isLeaf)
	local first = container:FindFirstChild(name)
	if not first then return nil end
	if not isLeaf or first:IsA("BasePart") then
		return first
	end
	local children = container:GetChildren()
	for i = 1, #children do
		local c = children[i]
		if c.Name == name and c:IsA("BasePart") then
			return c
		end
	end
	return nil
end

local TargetEntry = {}
TargetEntry.__index = TargetEntry

function TargetEntry.new(manager, model, playerObject, dir, cachedHumanoid, preFiltered)
	local self = setmetatable({
		_manager      = manager,
		model         = model,
		player        = playerObject,
		_dir          = dir,
		_humanoid     = cachedHumanoid,
		_destroyed    = false,
		_ready        = false,
		_eligible     = playerObject ~= nil,
		_tracked      = false,
		_died         = false,
		_ffCount      = 0,
		_customPolled = false,
		_anchor       = nil,
		_limb         = nil,
		_limbReady    = false,
		_pathData     = nil,

		_ancestryConn = nil,
		_anchorConn   = nil,
		_waitDescConn = nil,
		_waitPrimConn = nil,
		_deathConn    = nil,
		_ffAddConn    = nil,
		_ffRemConn    = nil,
		_humWaitConn        = nil,
		_limbConn           = nil,
		_limbWaitConn       = nil,
		_pathConns          = nil,
		_filterAttrConn     = nil,
		_filterChildConn    = nil,
		_filterReevalQueued = false,
	}, TargetEntry)

	if playerObject ~= nil then
		self:_bindAncestry()
		self:_refreshStream()
	else
		self:EvaluateFilter(preFiltered)
	end

	return self
end

function TargetEntry:IsBlocked()
	return self._died or self._ffCount > 0
end

function TargetEntry:IsDead()
	return self._died
end

function TargetEntry:GetAnchor()
	if self._destroyed then return nil end
	local anchor = self._anchor
	if anchor and anchor.Parent ~= nil and (anchor.Parent == self.model or anchor:IsDescendantOf(self.model)) then
		return anchor
	end
	return nil
end

function TargetEntry:GetHumanoid()
	local h = self._humanoid
	if h and h.Parent == self.model then
		return h
	end
	h = self.model and self.model:FindFirstChildOfClass("Humanoid") or nil
	self._humanoid = h
	return h
end

function TargetEntry:_bindAncestry()
	if self._ancestryConn or typeof(self.model) ~= "Instance" then return end
	self._ancestryConn = self.model.AncestryChanged:Connect(function()
		if not self._destroyed then
			self:_refreshStream()
		end
	end)
end

function TargetEntry:_disconnectWaitSignals()
	self._waitDescConn = disconnectConn(self._waitDescConn)
	self._waitPrimConn = disconnectConn(self._waitPrimConn)
end

function TargetEntry:_ensureWaitSignals()
	local model = self.model
	if not self._waitDescConn then
		self._waitDescConn = model.DescendantAdded:Connect(function(desc)
			if not self._destroyed and desc:IsA("BasePart") then
				self:_refreshStream()
			end
		end)
	end
	if not self._waitPrimConn then
		self._waitPrimConn = model:GetPropertyChangedSignal("PrimaryPart"):Connect(function()
			if not self._destroyed then
				self:_refreshStream()
			end
		end)
	end
end

function TargetEntry:_bindAnchor(anchor)
	if self._anchor == anchor then return end
	self._anchor     = anchor
	self._anchorConn = disconnectConn(self._anchorConn)
	if not anchor then return end

	self._anchorConn = anchor.AncestryChanged:Connect(function()
		if not self._destroyed then
			self:_refreshStream()
		end
	end)
end

function TargetEntry:_teardownGuard()
	self._deathConn   = disconnectConn(self._deathConn)
	self._ffAddConn   = disconnectConn(self._ffAddConn)
	self._ffRemConn   = disconnectConn(self._ffRemConn)
	self._humWaitConn = disconnectConn(self._humWaitConn)
	if self._customPolled then
		self._customPolled = false
		self._manager:_unregisterCustomHealthGuard(self)
	end
	self._died    = false
	self._ffCount = 0
end

function TargetEntry:_bindForceField()
	local model = self.model
	local count = 0
	if model:FindFirstChildWhichIsA("ForceField") then
		local children = model:GetChildren()
		for i = 1, #children do
			if children[i].ClassName == "ForceField" then
				count = count + 1
			end
		end
	end
	self._ffCount = count

	self._ffAddConn = model.ChildAdded:Connect(function(child)
		if self._destroyed or child.ClassName ~= "ForceField" then return end
		local wasBlocked = self:IsBlocked()
		self._ffCount = self._ffCount + 1
		if not wasBlocked and self:IsBlocked() then
			self:_updateTrackedState(false, false)
		end
	end)

	self._ffRemConn = model.ChildRemoved:Connect(function(child)
		if self._destroyed or child.ClassName ~= "ForceField" then return end
		local wasBlocked = self:IsBlocked()
		self._ffCount = math.max(0, self._ffCount - 1)
		if wasBlocked and not self:IsBlocked() then
			self:_updateTrackedState(false, false)
		end
	end)
end

function TargetEntry:_connectReviveSignal(humanoid)
	if self._destroyed or not humanoid or not isLiveInstance(self.model) then return end
	self._deathConn = disconnectConn(self._deathConn)
	local method = self._manager._settings.DEATH_DETECT_METHOD

	if method == "Health" then
		self._deathConn = humanoid:GetPropertyChangedSignal("Health"):Connect(function()
			if not self._destroyed and humanoid.Health > 0 then
				self:_onRevived(humanoid)
			end
		end)
	elseif humanoid.StateChanged then
		self._deathConn = humanoid.StateChanged:Connect(function(_, newState)
			if not self._destroyed and newState ~= DEAD_STATE and humanoid.Health > 0 then
				self:_onRevived(humanoid)
			end
		end)
	end
end

function TargetEntry:_connectDeathSignal(humanoid)
	if self._destroyed then return end
	self._humanoid  = humanoid
	self._deathConn = disconnectConn(self._deathConn)
	local method = self._manager._settings.DEATH_DETECT_METHOD

	if method == "Health" then
		if humanoid.Health <= 0 then
			self:_onDied(humanoid, true)
			return
		end
		self._deathConn = humanoid:GetPropertyChangedSignal("Health"):Connect(function()
			if not self._destroyed and humanoid.Health <= 0 then
				self:_onDied(humanoid, false)
			end
		end)
	else
		if humanoid.GetState and humanoid:GetState() == DEAD_STATE then
			self:_onDied(humanoid, true)
			return
		end
		self._deathConn = humanoid.Died:Connect(function()
			if not self._destroyed then
				self:_onDied(humanoid, false)
			end
		end)
	end
end

function TargetEntry:_onDied(humanoid, silent)
	if self._destroyed or self._died then return end
	self._died      = true
	self._deathConn = disconnectConn(self._deathConn)
	if humanoid then
		self:_connectReviveSignal(humanoid)
	end
	if not silent then
		self:_updateTrackedState(true, false)
	end
end

function TargetEntry:_onRevived(humanoid)
	if self._destroyed or not self._died then return end
	self._died      = false
	self._deathConn = disconnectConn(self._deathConn)
	if humanoid and humanoid.Parent == self.model then
		self:_connectDeathSignal(humanoid)
	end
	self:_updateTrackedState(false, true)
end

function TargetEntry:_evaluateCustomHealth(silent)
	if self._destroyed then return end
	local fn = self._manager._settings.CUSTOM_HEALTH_CHECK
	if type(fn) ~= "function" then return end
	local ok, alive = pcall(fn, self.model, self.player)
	if not ok then return end
	local isDead = (alive == false)
	if isDead ~= self._died then
		self._died = isDead
		if not silent then
			self:_updateTrackedState(isDead, not isDead)
		end
	end
end

function TargetEntry:PollCustomHealth()
	if self._destroyed or not self._customPolled then return end
	self:_evaluateCustomHealth(false)
end

function TargetEntry:SetDead(isDead)
	if self._destroyed then return end
	if not self._manager._settings.STOP_TRACKING_ON_DEATH then return end
	local dead = isDead == true
	if dead ~= self._died then
		self._died = dead
		self:_updateTrackedState(dead, not dead)
	end
end

function TargetEntry:RefreshGuard(notifyOnDiff)
	if self._destroyed then return end
	local wasBlocked = self:IsBlocked()
	local wasDead    = self._died

	self:_teardownGuard()

	local model = self.model
	if not isParented(model) then return end
	local settings = self._manager._settings

	if settings.FORCEFIELD_CHECK then
		self:_bindForceField()
	end

	if settings.STOP_TRACKING_ON_DEATH then
		if type(settings.CUSTOM_HEALTH_CHECK) == "function" then
			if not settings.CUSTOM_DEATH_EVENTS then
				self._customPolled = true
				self._manager:_registerCustomHealthGuard(self)
			end
			self:_evaluateCustomHealth(true)
		else
			local cached   = self._humanoid
			local humanoid = (cached and cached.Parent == model) and cached or model:FindFirstChildOfClass("Humanoid")
			self._humanoid = humanoid

			if humanoid then
				self:_connectDeathSignal(humanoid)
			elseif self._manager:_isHumanoidRequired() or self.player ~= nil then
				self._humWaitConn = model.ChildAdded:Connect(function(child)
					if not self._destroyed and child.ClassName == "Humanoid" then
						self._humWaitConn = disconnectConn(self._humWaitConn)
						self:_connectDeathSignal(child)
						if self._died ~= wasDead then
							self:_updateTrackedState(self._died, not self._died)
						end
					end
				end)
			end
		end
	end

	if notifyOnDiff then
		local nowBlocked = self:IsBlocked()
		if wasBlocked ~= nowBlocked then
			self:_updateTrackedState(self._died and not wasDead, wasDead and not self._died)
		else
			self:_updateTrackedState(self._died, false)
		end
	end
end

function TargetEntry:_setReady(ready)
	if self._ready == ready then return end
	self._ready = ready
	if ready then
		self:RefreshGuard(false)
		self:_updateTrackedState(false, false)
	else
		self:_teardownGuard()
		self:_updateTrackedState(false, false)
	end
end

function TargetEntry:_refreshStream()
	if self._destroyed then return end

	local model = self.model
	if not isLiveInstance(model) then
		self:_bindAnchor(nil)
		self:_disconnectWaitSignals()
		self:_setReady(false)
		return
	end

	local currentAnchor = self._anchor
	if currentAnchor and currentAnchor.Parent ~= nil and (currentAnchor.Parent == model or currentAnchor:IsDescendantOf(model)) then
		self:_disconnectWaitSignals()
		self:_setReady(true)
		return
	end

	local anchor = resolveCharacterRoot(model)
	if anchor then
		self:_disconnectWaitSignals()
		self:_bindAnchor(anchor)
		self:_setReady(true)
	else
		self:_bindAnchor(nil)
		self:_ensureWaitSignals()
		self:_setReady(false)
	end
end

function TargetEntry:_clearPathConns()
	if self._pathConns then
		disconnectList(self._pathConns)
	end
end

function TargetEntry:_resolveMultiStep(container, pathData, depth)
	if self._destroyed or self._limbReady or not isParented(container) then return end

	local segs     = pathData.segs
	local stepKeys = pathData.stepKeys
	local intKeys  = pathData.intKeys
	local name     = segs[depth]
	local isLeaf   = depth == #segs
	local stepKey  = stepKeys[depth]

	local pathConns = self._pathConns
	if not pathConns then
		pathConns = {}
		self._pathConns = pathConns
	end

	local function proceed(child)
		if self._destroyed or self._limbReady then return end
		if isLeaf then
			for i = 1, depth - 1 do
				local k = intKeys[i]
				pathConns[k] = disconnectConn(pathConns[k])
			end
			self:_onLimbFound(child)
		else
			local ik = intKeys[depth]
			pathConns[ik] = disconnectConn(pathConns[ik])
			pathConns[ik] = child.AncestryChanged:Connect(function()
				if self._destroyed then return end
				if child.Parent == nil or not child:IsDescendantOf(self.model) then
					for i = depth, #segs do
						pathConns[stepKeys[i] ] = disconnectConn(pathConns[stepKeys[i] ])
						pathConns[intKeys[i] ]  = disconnectConn(pathConns[intKeys[i] ])
					end
					if self._limbReady then
						self:_onLimbStreamLost()
					else
						self:_resolveMultiStep(container, pathData, depth)
					end
				end
			end)
			self:_resolveMultiStep(child, pathData, depth + 1)
		end
	end

	local existing = findMatchingChild(container, name, isLeaf)
	if existing then
		proceed(existing)
	else
		pathConns[stepKey] = disconnectConn(pathConns[stepKey])
		pathConns[stepKey] = container.ChildAdded:Connect(function(child)
			if child.Name == name and (not isLeaf or child:IsA("BasePart")) then
				pathConns[stepKey] = disconnectConn(pathConns[stepKey])
				proceed(child)
			end
		end)
	end
end

function TargetEntry:_startLimbTracking()
	if self._destroyed or self._limbReady or not isParented(self.model) then return end
	local pathData = self._manager._limbPath
	self._pathData = pathData
	if not pathData then return end

	local segs = pathData.segs
	if #segs == 1 then
		local name     = segs[1]
		local existing = findMatchingChild(self.model, name, true)
		if existing then
			self:_onLimbFound(existing)
		else
			self._limbWaitConn = disconnectConn(self._limbWaitConn)
			self._limbWaitConn = self.model.ChildAdded:Connect(function(child)
				if not self._destroyed and not self._limbReady and child.Name == name and child:IsA("BasePart") then
					self._limbWaitConn = disconnectConn(self._limbWaitConn)
					self:_onLimbFound(child)
				end
			end)
		end
	else
		self:_resolveMultiStep(self.model, pathData, 1)
	end
end

function TargetEntry:_onLimbFound(limb)
	self._limbWaitConn = disconnectConn(self._limbWaitConn)
	self:_clearPathConns()
	self._limb      = limb
	self._limbReady = true

	self._limbConn = disconnectConn(self._limbConn)
	self._limbConn = limb.AncestryChanged:Connect(function()
		if self._destroyed then return end
		if limb.Parent == nil or not isParented(self.model) or not limb:IsDescendantOf(self.model) then
			self:_onLimbStreamLost()
		end
	end)

	self._manager:_onLimbReady(self.player, self.model, limb)
end

function TargetEntry:_onLimbStreamLost()
	if self._destroyed or not self._limbReady then return end

	self._limbReady = false
	local oldLimb   = self._limb
	self._limb      = nil
	self._limbConn  = disconnectConn(self._limbConn)
	self:_clearPathConns()

	self._manager:_onLimbLost(self.player, self.model, oldLimb, false)

	if not self._destroyed and self._tracked and not self._limbReady and isParented(self.model) and self._manager._limbPath then
		self:_startLimbTracking()
	end
end

function TargetEntry:_teardownLimbTracking(fromDeath)
	self._limbConn     = disconnectConn(self._limbConn)
	self._limbWaitConn = disconnectConn(self._limbWaitConn)
	self:_clearPathConns()

	local wasReady = self._limbReady
	local oldLimb  = self._limb
	self._limbReady = false
	self._limb      = nil

	if wasReady or fromDeath then
		self._manager:_onLimbLost(self.player, self.model, oldLimb, fromDeath == true)
	end
end

function TargetEntry:RefreshLimb()
	if self._destroyed then return end
	self:_teardownLimbTracking(false)
	if not self._destroyed and self._tracked and self._manager._limbPath then
		self:_startLimbTracking()
	end
end

function TargetEntry:_updateTrackedState(fromDeath, wasRevived)
	if self._destroyed then return end
	local manager     = self._manager
	local model       = self.model
	local shouldTrack = self._ready and self._eligible and not self:IsBlocked()

	if shouldTrack and not self._tracked then
		self._tracked = true
		manager:_onTargetTracked(model)
		local anchor = self:GetAnchor() or resolveCharacterRoot(model)
		local hum    = self:GetHumanoid()
		if self.player then
			manager:_fireCallback("ON_CHARACTER_ADDED", manager._settings.ON_CHARACTER_ADDED, self.player, model, anchor, hum)
		else
			manager:_fireCallback("ON_NPC_ADDED", manager._settings.ON_NPC_ADDED, model, anchor, hum)
		end
		if wasRevived and not self._destroyed and self._tracked then
			manager:_onTargetRevived(self.player, model, anchor, hum)
		end
		if not self._destroyed and self._tracked and manager._limbPath then
			self:_startLimbTracking()
		end
	elseif not shouldTrack and self._tracked then
		self._tracked = false
		local diedFlag = fromDeath == true or self._died
		self:_teardownLimbTracking(diedFlag)
		if not self._destroyed then
			manager:_onTargetUntracked(model)
			if self.player then
				manager:_fireCallback("ON_CHARACTER_REMOVING", manager._settings.ON_CHARACTER_REMOVING, self.player, model)
			else
				manager:_fireCallback("ON_NPC_REMOVING", manager._settings.ON_NPC_REMOVING, model)
			end
		end
	end
end

function TargetEntry:_disconnectFilterWatch()
	self._filterAttrConn     = disconnectConn(self._filterAttrConn)
	self._filterChildConn    = disconnectConn(self._filterChildConn)
	self._filterReevalQueued = false
end

function TargetEntry:_bindFilterWatch()
	if self._destroyed or self._eligible or self._filterAttrConn then return end
	local model = self.model
	if not isLiveInstance(model) then return end
	local mgr = self._manager
	if not mgr:_isHumanoidRequired() or type(mgr._settings.NPC_FILTER) ~= "function" then
		return
	end

	local gen = mgr._generation
	local function queueReeval()
		if self._destroyed or self._eligible or self._filterReevalQueued then return end
		self._filterReevalQueued = true
		task.defer(function()
			self._filterReevalQueued = false
			if self._destroyed or self._eligible or not mgr._running or not mgr._npcConnsStarted
				or mgr._generation ~= gen or mgr._npcSet[model] ~= self then
				return
			end
			if not self:IsStructurallyValid() then
				mgr:_unregisterNPC(model)
				return
			end
			self:EvaluateFilter(false)
		end)
	end

	self._filterAttrConn  = model.AttributeChanged:Connect(queueReeval)
	self._filterChildConn = model.ChildAdded:Connect(queueReeval)
end

function TargetEntry:EvaluateFilter(preFiltered)
	if self._destroyed or self.player ~= nil then return end

	local eligible = true
	if not preFiltered then
		local filter = self._manager._settings.NPC_FILTER
		if type(filter) == "function" then
			local ok, result = pcall(filter, self.model)
			eligible = (ok and result) and true or false
		end
	end
	self._eligible = eligible

	if eligible then
		self:_disconnectFilterWatch()
		if not self._ancestryConn then
			self:_bindAncestry()
			self:_refreshStream()
			return
		end
	else
		self:_teardownGuard()
		self._ancestryConn = disconnectConn(self._ancestryConn)
		self:_bindAnchor(nil)
		self:_disconnectWaitSignals()
		self._ready = false
	end

	self:_updateTrackedState(false, false)

	if not eligible and not self._destroyed
		and self._manager:_isHumanoidRequired()
		and type(self._manager._settings.NPC_FILTER) == "function" then
		self:_bindFilterWatch()
	else
		self:_disconnectFilterWatch()
	end
end

function TargetEntry:IsStructurallyValid()
	local manager = self._manager
	local model   = self.model
	if not isParented(model) or not model:IsA("Model") then return false end
	if model == manager:GetLocalCharacter() then return false end
	local hum = model:FindFirstChildOfClass("Humanoid")
	if not hum then
		if manager:_isHumanoidRequired() then
			return false
		end
		if type(manager._settings.NPC_FILTER) ~= "function" then
			local isWsFallback = (self._dir == Workspace) and manager._usingFallbackWorkspace
			local mode = manager._settings.NPC_DETECTION_MODE
			if mode == "Smart" and not matchesHeuristicNPC(model, isWsFallback, manager:_getTargetLimbFirstSeg()) then
				return false
			elseif mode == "All" and (isWsFallback or model:FindFirstChildWhichIsA("BasePart") == nil) then
				return false
			end
		end
	end
	if manager:GetPlayerFromCharacter(model) then return false end
	return true
end

function TargetEntry:Destroy()
	if self._destroyed then return end
	local wasTracked = self._tracked
	local model      = self.model
	local player     = self.player
	self._tracked    = false
	self._destroyed  = true

	self:_disconnectFilterWatch()
	self:_teardownLimbTracking(false)
	self:_teardownGuard()
	self._ancestryConn = disconnectConn(self._ancestryConn)
	self:_bindAnchor(nil)
	self:_disconnectWaitSignals()
	self._ready    = false
	self._humanoid = nil

	if wasTracked then
		self._manager:_onTargetUntracked(model)
		if player then
			self._manager:_fireCallback("ON_CHARACTER_REMOVING", self._manager._settings.ON_CHARACTER_REMOVING, player, model)
		else
			self._manager:_fireCallback("ON_NPC_REMOVING", self._manager._settings.ON_NPC_REMOVING, model)
		end
	end
end

local PlayerSlot = {}
PlayerSlot.__index = PlayerSlot

function PlayerSlot.new(parent, player, initialChar)
	local self = setmetatable({
		_parent      = parent,
		player       = player,
		_destroyed   = false,
		_character   = nil,
		_entry       = nil,
		_eligible    = false,
		_charAddConn = nil,
		_charRemConn = nil,
		_teamConn    = nil,
	}, PlayerSlot)

	self:UpdateCharacterModeSignals()
	self:UpdateTeamSignal()
	self._eligible = parent:_evaluatePlayerFilter(player)

	local char = initialChar
	if not char and not parent._settings.CUSTOM_CHARACTER_SYSTEM then
		char = player.Character
	end
	if char then
		self:_onCharacterAdded(char)
	end

	return self
end

function PlayerSlot:UpdateCharacterModeSignals()
	if self._destroyed then return end
	if not self._parent._settings.CUSTOM_CHARACTER_SYSTEM then
		if not self._charAddConn then
			self._charAddConn = self.player.CharacterAdded:Connect(function(char)
				self:_onCharacterAdded(char)
			end)
		end
		if not self._charRemConn then
			self._charRemConn = self.player.CharacterRemoving:Connect(function(char)
				self:_onCharacterRemoving(char)
			end)
		end
	else
		self._charAddConn = disconnectConn(self._charAddConn)
		self._charRemConn = disconnectConn(self._charRemConn)
	end
end

function PlayerSlot:UpdateTeamSignal()
	local s = self._parent._settings
	if s.TEAM_MODE ~= "none" then
		if not self._teamConn then
			self._teamConn = self.player:GetPropertyChangedSignal("Team"):Connect(function()
				self:EvaluateFilter()
			end)
		end
	else
		self._teamConn = disconnectConn(self._teamConn)
	end
end

function PlayerSlot:EvaluateFilter()
	if self._destroyed then return end
	local eligible = self._parent:_evaluatePlayerFilter(self.player)
	self._eligible = eligible

	if eligible then
		if self._character and not self._entry then
			local entry = TargetEntry.new(self._parent, self._character, self.player)
			if self._destroyed or self._character ~= entry.model or not self._eligible then
				entry:Destroy()
			else
				self._entry = entry
			end
		end
	elseif self._entry then
		local entry = self._entry
		self._entry = nil
		entry:Destroy()
	end
end

function PlayerSlot:_onCharacterAdded(char)
	if self._destroyed or typeof(char) ~= "Instance" or not char:IsA("Model") then return end

	self._parent:_unregisterNPC(char)

	if self._character == char then
		if self._eligible and not self._entry then
			self:EvaluateFilter()
		end
		return
	end

	if self._character ~= nil then
		self:_onCharacterRemoving(self._character)
		if self._destroyed then return end
	end

	self._character = char
	self._parent._playerCharSet[char] = true
	if type(self._parent._settings.CUSTOM_TEAM_RESOLVER) == "function" then
		self._eligible = self._parent:_evaluatePlayerFilter(self.player)
	end
	if self._eligible then
		local entry = TargetEntry.new(self._parent, char, self.player)
		if self._destroyed or self._character ~= char or not self._eligible then
			entry:Destroy()
		else
			self._entry = entry
		end
	end
end

function PlayerSlot:_onCharacterRemoving(char)
	if self._destroyed then return end
	if char ~= nil and self._character ~= char then return end
	local oldChar = self._character
	if not oldChar then return end

	if self._entry then
		local entry = self._entry
		self._entry = nil
		entry:Destroy()
	end
	if self._character == oldChar then
		self._character = nil
	end
	self._parent._playerCharSet[oldChar] = nil
end

function PlayerSlot:Destroy()
	if self._destroyed then return end
	self._destroyed   = true
	self._charAddConn = disconnectConn(self._charAddConn)
	self._charRemConn = disconnectConn(self._charRemConn)
	self._teamConn    = disconnectConn(self._teamConn)
	if self._entry then
		local entry = self._entry
		self._entry = nil
		entry:Destroy()
	end
	local oldChar = self._character
	if oldChar then
		self._parent._playerCharSet[oldChar] = nil
	end
	self._character = nil
end

local Manager = {}
Manager.__index = Manager

function Manager:_fireCallback(name, cb, ...)
	if type(cb) ~= "function" then return true end
	return (pcall(cb, ...))
end

function Manager:_recompileFilters()
	local s = self._settings
	self._compiledPlayerWhitelist = compilePlayerList(s.PLAYER_WHITELIST)
	self._compiledPlayerBlacklist = compilePlayerList(s.PLAYER_BLACKLIST)
	self._compiledTeamWhitelist   = compileTeamList(s.TEAM_WHITELIST)
	self._compiledTeamBlacklist   = compileTeamList(s.TEAM_BLACKLIST)
end

function Manager:_evaluatePlayerFilter(player)
	local s = self._settings

	local wl = self._compiledPlayerWhitelist
	if wl then
		if not matchCompiledPlayer(wl, player) then
			return false
		end
	end

	local bl = self._compiledPlayerBlacklist
	if bl then
		if matchCompiledPlayer(bl, player) then
			return false
		end
	end

	local mode = s.TEAM_MODE
	if mode == "none" then
		return true
	end

	local lp       = localPlayer
	local resolver = s.CUSTOM_TEAM_RESOLVER
	local localTeam, otherTeam
	if type(resolver) == "function" then
		local okL, lt = pcall(resolver, lp)
		local okO, ot = pcall(resolver, player)
		localTeam = okL and lt or nil
		otherTeam = okO and ot or nil
	else
		localTeam = lp and lp.Team or nil
		otherTeam = player.Team
	end

	if mode == "same" then
		if localTeam == nil or otherTeam == nil then return false end
		return localTeam == otherTeam
	elseif mode == "different" then
		if localTeam ~= nil then
			return otherTeam ~= localTeam
		end
		return true
	elseif mode == "whitelist" then
		local twl = self._compiledTeamWhitelist
		if not twl then return false end
		return matchCompiledTeam(twl, otherTeam)
	elseif mode == "blacklist" then
		local tbl = self._compiledTeamBlacklist
		if not tbl then return true end
		return not matchCompiledTeam(tbl, otherTeam)
	end

	return true
end

function Manager.new(userSettings)
	local settings    = mergeSettings(userSettings)
	local refBindable = Instance.new("BindableEvent")

	local self = setmetatable({
		_settings = settings,
		_limbPath = parseLimbPath(settings.TARGET_LIMB),

		_compiledPlayerWhitelist = nil,
		_compiledPlayerBlacklist = nil,
		_compiledTeamWhitelist   = nil,
		_compiledTeamBlacklist   = nil,

		_playerTable        = {},
		_playerCharSet      = {},
		_playerRescanTimer  = nil,
		_customPlayerChars  = {},
		_customCharToPlayer = {},
		_npcSet             = {},
		_customHealthGuards = {},
		_customHealthPoller = false,
		_externalPoller     = false,
		_externalWakeFn     = nil,

		_pendingWatchConns     = {},
		_pendingWatchAncestry  = {},
		_pendingWatchTimers    = {},
		_pendingWatchDeadlines = {},
		_pendingWatchDirs      = {},
		_pendingWatchCount     = 0,
		_limbRefreshToken     = nil,

		_connections    = nil,
		_npcConnections = nil,
		_localConns     = ConnectionManager.new(),

		_playerConnsStarted     = false,
		_npcConnsStarted        = false,
		_usingFallbackWorkspace = false,

		_running          = false,
		_destroyed        = false,
		_generation       = 0,
		_playerGeneration = 0,
		_runGeneration    = 0,

		_dirIdCounter      = 0,
		_dirUidMap         = {},
		_dirRefCount       = {},
		_stringDirMap      = {},
		_stringWatchTokens = {},
		_stringWatchConns  = {},
		_npcDirOwners      = {},

		_customLocalChar    = nil,
		_localAnchor        = nil,
		_localAnchorChar    = nil,
		_sampleChar         = nil,
		_lastEmittedRefChar = nil,
		_refCharBindable    = refBindable,
		ReferenceCharacterChanged = refBindable.Event,
	}, Manager)

	self:_recompileFilters()
	self:_bindLocalPlayerSignals()

	return self
end

function Manager:_isHumanoidRequired()
	return self._settings.NPC_DETECTION_MODE == "Humanoid"
end

function Manager:_getTargetLimbFirstSeg()
	return self._limbPath and self._limbPath.segs[1] or nil
end

function Manager:IsRunning()
	return self._running and not self._destroyed
end

function Manager:GetPlayerFromCharacter(model)
	if not model then return nil end
	local customOwner = self._customCharToPlayer[model]
	if customOwner then
		if isLiveInstance(customOwner) then
			return customOwner
		end
		self._customCharToPlayer[model]      = nil
		self._customPlayerChars[customOwner] = nil
	end
	return getPlayerFromCharacter(self._settings, model)
end

function Manager:_emitReferenceCharIfChanged()
	if self._destroyed or not self._refCharBindable then return end
	local ref = self:GetReferenceCharacter()
	if ref and ref ~= self._lastEmittedRefChar then
		self._lastEmittedRefChar = ref
		self._refCharBindable:Fire(ref)
	elseif not ref then
		self._lastEmittedRefChar = nil
	end
end

function Manager:_onTargetTracked(model)
	if not model or self._destroyed then return end
	if not self:GetLocalCharacter() and not isLiveInstance(self._sampleChar) then
		self._sampleChar = model
		self:_emitReferenceCharIfChanged()
	end
end

function Manager:_onTargetUntracked(model)
	if not model or self._destroyed then return end
	if self._sampleChar == model or self._lastEmittedRefChar == model then
		if self._sampleChar == model then
			self._sampleChar = nil
		end
		self:_emitReferenceCharIfChanged()
	end
end

function Manager:_bindLocalPlayerSignals()
	if self._destroyed then return end
	local lp = localPlayer
	if lp then
		self._localConns:Disconnect("WaitLocalPlayer")

		local stalePd = self._playerTable[lp]
		if stalePd then
			self._playerTable[lp] = nil
			stalePd:Destroy()
		end

		if lp.Character then
			self:_unregisterNPC(lp.Character)
		end

		self._localConns:Connect(lp:GetPropertyChangedSignal("Character"), function()
			if self._destroyed then return end
			local c = lp.Character
			if c then
				self:_unregisterNPC(c)
			end
			self:_emitReferenceCharIfChanged()
		end, "LocalCharChanged")

		self:_emitReferenceCharIfChanged()
	else
		self._localConns:Connect(Players:GetPropertyChangedSignal("LocalPlayer"), function()
			localPlayer = Players.LocalPlayer
			if not self._destroyed then
				self:_bindLocalPlayerSignals()
				if self._running and self._playerConnsStarted then
					self:_bindLocalTeamSignal()
				end
			end
		end, "WaitLocalPlayer")
	end
end

function Manager:_bindLocalTeamSignal()
	if not self._connections then return end
	local lp = localPlayer
	if not lp then return end
	self._connections:Connect(lp:GetPropertyChangedSignal("Team"), function()
		if not self._running or self._destroyed then return end
		local mode = self._settings.TEAM_MODE
		if mode == "none" or mode == "whitelist" or mode == "blacklist" then return end
		for _, pd in self._playerTable do
			if not self._running or self._destroyed then break end
			pd:EvaluateFilter()
		end
	end, "LocalTeamChanged")
end

function Manager:SetLocalCharacter(model)
	if self._destroyed then return end
	if model ~= nil and not isLiveInstance(model) then
		model = nil
	end
	if self._customLocalChar == model then return end
	self._customLocalChar = model

	if model then
		self:_unregisterNPC(model)
		local lp = localPlayer
		if lp and self._playerTable[lp] then
			local pd = self._playerTable[lp]
			self._playerTable[lp] = nil
			pd:Destroy()
		end
	end

	self:_emitReferenceCharIfChanged()
end

function Manager:GetLocalCharacter()
	if self._destroyed then return nil end
	local custom = self._customLocalChar
	if custom then
		if isLiveInstance(custom) then
			return custom
		end
		self._customLocalChar = nil
	end
	local lp = localPlayer
	local stdChar = lp and lp.Character or nil
	return isLiveInstance(stdChar) and stdChar or nil
end

function Manager:GetLocalAnchor()
	if self._destroyed then return nil end
	local char = self:GetLocalCharacter()
	if not char then
		self._localAnchor     = nil
		self._localAnchorChar = nil
		return nil
	end
	local cached = self._localAnchor
	if self._localAnchorChar == char and cached and cached.Parent ~= nil and (cached.Parent == char or cached:IsDescendantOf(char)) then
		return cached
	end
	local anchor = resolveCharacterRoot(char)
	self._localAnchorChar = char
	self._localAnchor     = anchor
	return anchor
end

function Manager:GetTargetContext(model)
	if self._destroyed or not model then return nil, nil, nil end
	local player = self:GetPlayerFromCharacter(model)
	if player then
		local slot = self._playerTable[player]
		if slot and slot._entry and slot._character == model then
			local entry  = slot._entry
			local anchor = entry:GetAnchor() or resolveCharacterRoot(model)
			local hum    = entry:GetHumanoid()
			return anchor, hum, player
		end
	end
	local npcEntry = self._npcSet[model]
	if npcEntry then
		local anchor = npcEntry:GetAnchor() or resolveCharacterRoot(model)
		local hum    = npcEntry:GetHumanoid()
		return anchor, hum, nil
	end
	return resolveCharacterRoot(model), model:FindFirstChildOfClass("Humanoid"), player
end

function Manager:SetSampleCharacter(model)
	if self._destroyed then return end
	if model ~= nil and not isLiveInstance(model) then
		model = nil
	end
	self._sampleChar = model
	self:_emitReferenceCharIfChanged()
end

function Manager:GetReferenceCharacter()
	if self._destroyed then return nil end
	local localChar = self:GetLocalCharacter()
	if localChar then
		return localChar
	end
	if isLiveInstance(self._sampleChar) then
		return self._sampleChar
	end
	for _, char in self._customPlayerChars do
		if isLiveInstance(char) then
			self._sampleChar = char
			return char
		end
	end
	for _, pd in self._playerTable do
		if isLiveInstance(pd._character) then
			self._sampleChar = pd._character
			return pd._character
		end
	end
	for model in self._npcSet do
		if isLiveInstance(model) then
			self._sampleChar = model
			return model
		end
	end
	return nil
end

function Manager:OnReferenceCharacterChanged(callback)
	if self._destroyed or type(callback) ~= "function" or not self._refCharBindable then
		return nil
	end
	return self._refCharBindable.Event:Connect(callback)
end

function Manager:_onLimbReady(player, model, limb)
	local cb = self._settings.ON_LIMB_READY
	self:_fireCallback("ON_LIMB_READY", cb, player, model, limb)
end

function Manager:_onLimbLost(player, model, limb, fromDeath)
	local cb = self._settings.ON_LIMB_LOST
	self:_fireCallback("ON_LIMB_LOST", cb, player, model, limb, fromDeath == true)
end

function Manager:_onTargetRevived(player, model, anchor, hum)
	local cb = self._settings.ON_TARGET_REVIVED
	self:_fireCallback("ON_TARGET_REVIVED", cb, player, model, anchor, hum)
end

local function pollCustomHealthGuards(self, rgen)
	if next(self._customHealthGuards) == nil
		or not self._settings.STOP_TRACKING_ON_DEATH
		or type(self._settings.CUSTOM_HEALTH_CHECK) ~= "function" then
		return false
	end
	local n = 0
	for g in self._customHealthGuards do
		n = n + 1
		scratchHealthGuards[n] = g
	end
	for i = 1, n do
		local g = scratchHealthGuards[i]
		scratchHealthGuards[i] = nil
		if self._running and not self._destroyed and self._runGeneration == rgen
			and self._customHealthGuards[g] and not g._destroyed then
			g:PollCustomHealth()
		end
	end
	return true
end

function Manager:_startCustomHealthPoller()
	if self._externalPoller or self._customHealthPoller or not self._running or self._destroyed then return end
	if next(self._customHealthGuards) == nil then return end
	self._customHealthPoller = true
	local rgen = self._runGeneration
	task.spawn(function()
		while self._running and not self._destroyed and self._runGeneration == rgen and not self._externalPoller do
			task.wait(0.25)
			if not self._running or self._destroyed or self._runGeneration ~= rgen or self._externalPoller then
				break
			end
			if not pollCustomHealthGuards(self, rgen) then
				break
			end
		end
		if self._runGeneration == rgen then
			self._customHealthPoller = false
		end
	end)
end

function Manager:SetExternalPoller(enabled, wakeFn)
	self._externalPoller = enabled == true
	self._externalWakeFn = type(wakeFn) == "function" and wakeFn or nil
	if self._externalPoller then
		self._customHealthPoller = false
		local now = os.clock()
		local running = coroutine.running()
		for model, timer in self._pendingWatchTimers do
			if timer ~= running then
				pcall(task.cancel, timer)
			end
			self._pendingWatchTimers[model] = nil
			if self._pendingWatchConns[model] then
				local t = self._settings.NPC_SPAWN_WAIT_TIMEOUT or 5
				if self._usingFallbackWorkspace and t > 2 then
					t = 2
				end
				self._pendingWatchDeadlines[model] = now + t
			end
		end
		if self:HasPendingTickWork() and self._externalWakeFn then
			self._externalWakeFn()
		end
	elseif self._running and not self._destroyed then
		self:_startCustomHealthPoller()
	end
end

function Manager:HasPendingTickWork()
	return self._running and not self._destroyed
		and (next(self._customHealthGuards) ~= nil or self._pendingWatchCount > 0)
end

function Manager:Step(now)
	if not self._running or self._destroyed then return end
	now = now or os.clock()

	if self._pendingWatchCount > 0 then
		local expired = nil
		for model, deadline in self._pendingWatchDeadlines do
			if now >= deadline then
				if not expired then expired = {} end
				expired[#expired + 1] = model
			end
		end
		if expired then
			for i = 1, #expired do
				self:_cancelPendingNPCWatch(expired[i])
			end
		end
	end

	pollCustomHealthGuards(self, self._runGeneration)
end

function Manager:_registerCustomHealthGuard(guard)
	self._customHealthGuards[guard] = true
	if not self._running or self._destroyed then return end
	if self._externalPoller then
		if self._externalWakeFn then
			self._externalWakeFn()
		end
		return
	end
	self:_startCustomHealthPoller()
end

function Manager:_unregisterCustomHealthGuard(guard)
	self._customHealthGuards[guard] = nil
end

function Manager:_refreshAllTargetGuards()
	for _, slot in self._playerTable do
		if self._destroyed or not self._running then return end
		if slot._entry then
			slot._entry:RefreshGuard(true)
		end
	end
	for _, entry in self._npcSet do
		if self._destroyed or not self._running then return end
		entry:RefreshGuard(true)
	end
end

function Manager:_isIgnoredNPCAncestry(model, rootDir)
	local localChar = self._customLocalChar or (localPlayer and localPlayer.Character)
	if model == localChar then return true end
	local cam    = Workspace.CurrentCamera
	local parent = model.Parent
	while parent and parent ~= rootDir and parent ~= Workspace and parent ~= game do
		if parent == cam or parent == Terrain or parent == localChar then
			return true
		end
		if self._npcSet[parent] or self._customCharToPlayer[parent] or self._playerCharSet[parent] then
			return true
		end
		local cn = parent.ClassName
		if NON_CONTAINER_CLASSES[cn] or cn == "Tool" or cn == "Accessory" or cn == "Hat" then
			return true
		end
		if parent:IsA("Tool") or parent:IsA("Accoutrement") or parent:IsA("BasePart") then
			return true
		end
		parent = parent.Parent
	end
	return false
end

function Manager:_checkNPCStructural(model, allowMissingWatch, isWorkspaceFallback)
	if not model or not model:IsA("Model") then return false, false, nil end
	if model == self:GetLocalCharacter() then return false, false, nil end
	local hum = model:FindFirstChildOfClass("Humanoid")
	if hum then
		if self:GetPlayerFromCharacter(model) then return false, false, nil end
		return true, false, hum
	end
	if self:_isHumanoidRequired() then
		if not allowMissingWatch then return false, false, nil end
		if self:GetPlayerFromCharacter(model) then return false, false, nil end
		return false, true, nil
	end
	if self:GetPlayerFromCharacter(model) then return false, false, nil end
	if type(self._settings.NPC_FILTER) == "function" then
		return true, false, nil
	end
	local mode = self._settings.NPC_DETECTION_MODE
	if mode == "Smart" then
		return matchesHeuristicNPC(model, isWorkspaceFallback == true, self:_getTargetLimbFirstSeg()), false, nil
	elseif mode == "All" then
		return (not isWorkspaceFallback) and (model:FindFirstChildWhichIsA("BasePart") ~= nil), false, nil
	end
	return false, false, nil
end

function Manager:_registerNPC(model, dir, isInitialScan, skipHumanoidWatch, isWorkspaceFallback)
	if self._destroyed or not model then return false end
	if not isParented(model) then return false end
	if self._npcSet[model] or self._pendingWatchConns[model] then return false end
	if not isInitialScan and not isLiveInstance(model) then return false end

	if isWorkspaceFallback == nil then
		isWorkspaceFallback = (dir == Workspace and self._usingFallbackWorkspace)
	end

	local allowWatch = (not isInitialScan) and (not skipHumanoidWatch)
	local valid, missingHumanoid, hum = self:_checkNPCStructural(model, allowWatch, isWorkspaceFallback)
	if not valid then
		if allowWatch and missingHumanoid then
			self:_watchForHumanoid(model, dir)
		end
		return false
	end

	local preFiltered = false
	if not self:_isHumanoidRequired() then
		local filter = self._settings.NPC_FILTER
		if type(filter) == "function" then
			local okF, resF = pcall(filter, model)
			if not (okF and resF) then
				return false
			end
			preFiltered = true
		end
	end

	self:_finishRegisterNPC(model, dir, hum, preFiltered)
	return true
end

function Manager:_finishRegisterNPC(model, dir, cachedHumanoid, preFiltered)
	if self._destroyed or not self._running or not self._npcConnsStarted or not self._settings.NPC_ENABLED then return end
	if not isParented(model) then return end
	if self._npcSet[model] then return end
	if model == self:GetLocalCharacter() or self._playerCharSet[model] or self:GetPlayerFromCharacter(model) then return end

	local entry = TargetEntry.new(self, model, nil, dir, cachedHumanoid, preFiltered)
	if self._destroyed or not self._running or not self._npcConnsStarted or not self._settings.NPC_ENABLED then
		entry:Destroy()
		return
	end
	self._npcSet[model] = entry
	if dir then
		self._npcDirOwners[model] = dir
	end
end

function Manager:_watchForHumanoid(model, dir)
	if self._pendingWatchConns[model] then return end
	if self._pendingWatchCount >= MAX_PENDING_NPC_WATCHES then return end
	local timeout = self._settings.NPC_SPAWN_WAIT_TIMEOUT or 5
	if timeout <= 0 then return end
	if self._usingFallbackWorkspace and timeout > 2 then
		timeout = 2
	end

	local gen = self._generation
	self._pendingWatchCount = self._pendingWatchCount + 1
	if dir then
		self._pendingWatchDirs[model] = dir
	end

	self._pendingWatchConns[model] = model.ChildAdded:Connect(function(child)
		if child.ClassName ~= "Humanoid" then return end
		local savedDir = self._pendingWatchDirs[model] or dir
		self:_cancelPendingNPCWatch(model)
		if self._running and self._npcConnsStarted and not self._destroyed
			and self._generation == gen and isLiveInstance(model) then
			if not savedDir or self._dirUidMap[savedDir] ~= nil then
				self:_registerNPC(model, savedDir, false)
			end
		end
	end)

	self._pendingWatchAncestry[model] = model.AncestryChanged:Connect(function()
		if model.Parent == nil then
			self:_cancelPendingNPCWatch(model)
		end
	end)

	if self._externalPoller then
		self._pendingWatchDeadlines[model] = os.clock() + timeout
		if self._externalWakeFn then
			self._externalWakeFn()
		end
	else
		self._pendingWatchTimers[model] = task.delay(timeout, function()
			self._pendingWatchTimers[model] = nil
			self:_cancelPendingNPCWatch(model)
		end)
	end
end

function Manager:_cancelPendingNPCWatch(model)
	local conn = self._pendingWatchConns[model]
	if conn then
		self._pendingWatchConns[model] = nil
		if self._pendingWatchCount > 0 then
			self._pendingWatchCount = self._pendingWatchCount - 1
		end
		if conn.Connected then conn:Disconnect() end
	end
	local aConn = self._pendingWatchAncestry[model]
	if aConn then
		self._pendingWatchAncestry[model] = nil
		if aConn.Connected then aConn:Disconnect() end
	end
	local timer = self._pendingWatchTimers[model]
	if timer then
		self._pendingWatchTimers[model] = nil
		if timer ~= coroutine.running() then
			pcall(task.cancel, timer)
		end
	end
	self._pendingWatchDeadlines[model] = nil
	self._pendingWatchDirs[model] = nil
end

function Manager:_clearAllPendingNPCWatches()
	for _, conn in self._pendingWatchConns do
		if conn.Connected then conn:Disconnect() end
	end
	for _, aConn in self._pendingWatchAncestry do
		if aConn.Connected then aConn:Disconnect() end
	end
	local running = coroutine.running()
	for _, timer in self._pendingWatchTimers do
		if timer ~= running then
			pcall(task.cancel, timer)
		end
	end
	table.clear(self._pendingWatchConns)
	table.clear(self._pendingWatchAncestry)
	table.clear(self._pendingWatchTimers)
	table.clear(self._pendingWatchDeadlines)
	table.clear(self._pendingWatchDirs)
	self._pendingWatchCount = 0
end

function Manager:_unregisterNPC(model)
	if not model then return end
	self:_cancelPendingNPCWatch(model)

	local data = self._npcSet[model]
	if data then
		self._npcSet[model]       = nil
		self._npcDirOwners[model] = nil
		data:Destroy()
	else
		self._npcDirOwners[model] = nil
	end
end

function Manager:_hasStringDir(entry)
	local dirs = self._settings.NPC_DIRECTORIES
	if type(dirs) ~= "table" then return false end
	for i = 1, #dirs do
		if dirs[i] == entry then return true end
	end
	return false
end

function Manager:_activateAndWatchStringDir(entry, resolved, gen, token)
	self._stringDirMap[entry] = resolved
	local uid = self:_activateDirectory(resolved, false)
	if uid and self._npcConnections then
		local rebound = false
		self._npcConnections:Connect(resolved.AncestryChanged, function()
			if rebound or self._destroyed or not self._running or not self._npcConnsStarted then return end
			if self._generation ~= gen or self._stringWatchTokens[entry] ~= token then return end
			if not isLiveInstance(resolved) then
				rebound = true
				if self._stringDirMap[entry] == resolved then
					self._stringDirMap[entry] = nil
				end
				self:_deactivateDirectoryInstance(resolved)
				if self:_hasStringDir(entry) then
					self:_bindStringDirectoryAsync(entry)
				end
			end
		end, uid .. "_StringDirAncestry_" .. tostring(token))
	end
end

function Manager:_clearStringDirWatch(entry)
	local conns = self._stringWatchConns[entry]
	if conns then
		self._stringWatchConns[entry] = nil
		disconnectList(conns)
	end
end

function Manager:_bindStringDirectoryAsync(entry)
	self:_clearStringDirWatch(entry)

	local root, parts, fatal = splitNormalizedRoot(entry)
	if fatal or not root then return end

	local segs = {}
	for i = 2, #parts do
		local p = parts[i]
		if p ~= "" then
			segs[#segs + 1] = p
		end
	end

	local gen   = self._generation
	local token = {}
	self._stringWatchTokens[entry] = token

	if #segs == 0 then
		if isLiveInstance(root) then
			self:_activateAndWatchStringDir(entry, root, gen, token)
		end
		return
	end

	local conns = {}
	self._stringWatchConns[entry] = conns

	local function isStillValid()
		return self._running and self._npcConnsStarted and not self._destroyed
			and self._generation == gen and self._stringWatchTokens[entry] == token
			and self:_hasStringDir(entry)
	end

	local watchStep
	local function advance(child, idx)
		if not isStillValid() then
			self:_clearStringDirWatch(entry)
			return
		end
		if idx == #segs then
			self:_clearStringDirWatch(entry)
			if isLiveInstance(child) then
				self:_activateAndWatchStringDir(entry, child, gen, token)
			else
				self:_bindStringDirectoryAsync(entry)
			end
			return
		end
		local aConn
		aConn = child.AncestryChanged:Connect(function()
			if not isStillValid() then
				self:_clearStringDirWatch(entry)
				return
			end
			if child.Parent == nil then
				self:_bindStringDirectoryAsync(entry)
			end
		end)
		conns[#conns + 1] = aConn
		watchStep(child, idx + 1)
	end

	watchStep = function(container, idx)
		if not isStillValid() then
			self:_clearStringDirWatch(entry)
			return
		end
		local seg      = segs[idx]
		local existing = container:FindFirstChild(seg)
		if existing then
			advance(existing, idx)
			return
		end
		local cConn
		cConn = container.ChildAdded:Connect(function(child)
			if not isStillValid() then
				self:_clearStringDirWatch(entry)
				return
			end
			if child.Name == seg then
				if cConn and cConn.Connected then cConn:Disconnect() end
				advance(child, idx)
			end
		end)
		conns[#conns + 1] = cConn
	end

	watchStep(root, 1)
end

function Manager:_bindDirectoryEntry(entry)
	if isLiveInstance(entry) then
		self:_activateDirectory(entry, false)
	elseif type(entry) == "string" then
		local immediate = resolvePathImmediate(entry)
		if immediate and isLiveInstance(immediate) then
			local token = {}
			self._stringWatchTokens[entry] = token
			self:_activateAndWatchStringDir(entry, immediate, self._generation, token)
		else
			self:_bindStringDirectoryAsync(entry)
		end
	end
end

function Manager:_scanDirectoryTree(dir, uid, gen, isWorkspaceFallback)
	task.spawn(function()
		local stack   = { dir }
		local top     = 1
		local budget  = 0
		local cam     = Workspace.CurrentCamera
		local localCh = self:GetLocalCharacter()

		while top > 0 do
			if not self._running or self._destroyed or self._generation ~= gen or self._dirUidMap[dir] ~= uid then
				return
			end

			local node = stack[top]
			stack[top] = nil
			top        = top - 1

			if isParented(node) or node == Workspace then
				local children = node:GetChildren()
				for i = 1, #children do
					local child = children[i]
					if child ~= Terrain and child ~= cam and child ~= localCh then
						local cn = child.ClassName
						if NON_CONTAINER_CLASSES[cn] then
							budget = budget + 1
						elseif cn == "Model" or child:IsA("Model") then
							if not self._npcSet[child] and not self._customCharToPlayer[child] then
								local hum = child:FindFirstChildOfClass("Humanoid")
								if hum then
									if not self:GetPlayerFromCharacter(child) then
										self:_finishRegisterNPC(child, dir, hum)
									end
									budget = budget + 8
								elseif not self:_isHumanoidRequired() then
									local filter = self._settings.NPC_FILTER
									local hasFilter = type(filter) == "function"
									local accepted = false
									if hasFilter then
										local okF, resF = pcall(filter, child)
										accepted = okF and resF == true
									else
										local mode = self._settings.NPC_DETECTION_MODE
										if mode == "Smart" then
											accepted = matchesHeuristicNPC(child, isWorkspaceFallback, self:_getTargetLimbFirstSeg())
										elseif mode == "All" then
											accepted = (not isWorkspaceFallback) and (child:FindFirstChildWhichIsA("BasePart") ~= nil)
										end
									end
									if accepted and not self:GetPlayerFromCharacter(child) then
										self:_finishRegisterNPC(child, dir, nil, hasFilter)
										budget = budget + 8
									else
										top        = top + 1
										stack[top] = child
										budget     = budget + 1
									end
								else
									top        = top + 1
									stack[top] = child
									budget     = budget + 1
								end
							end
						elseif cn == "Folder" then
							top        = top + 1
							stack[top] = child
							budget     = budget + 1
						elseif not child:IsA("BasePart")
							and not child:IsA("Tool")
							and not child:IsA("Accoutrement") then
							top        = top + 1
							stack[top] = child
							budget     = budget + 1
						else
							budget = budget + 1
						end
					end
				end

				if budget >= DESC_SCAN_SLICE and top > 0 then
					budget = 0
					task.wait()
					cam     = Workspace.CurrentCamera
					localCh = self:GetLocalCharacter()
				end
			end
		end
	end)
end

function Manager:_activateDirectory(dir, useDescendants)
	if not dir or not self._npcConnections then return nil end

	local existingUid = self._dirUidMap[dir]
	if existingUid then
		self._dirRefCount[dir] = (self._dirRefCount[dir] or 1) + 1
		return existingUid
	end

	self._dirIdCounter = self._dirIdCounter + 1
	local uid = tostring(self._dirIdCounter)
	self._dirUidMap[dir]   = uid
	self._dirRefCount[dir] = 1

	local gen = self._generation
	local isWorkspaceFallback = useDescendants == true

	self._npcConnections:Connect(dir.DescendantAdded, function(desc)
		local model
		if desc.ClassName == "Humanoid" then
			local parent = desc.Parent
			if not parent or not parent:IsA("Model") or self._npcSet[parent] then return end
			model = parent
		elseif desc:IsA("Model") then
			if self._npcSet[desc] then return end
			model = desc
		elseif not self:_isHumanoidRequired() then
			if desc.ClassName == "AnimationController"
				or ((desc.Name == "Head" or desc.Name == "HumanoidRootPart") and desc:IsA("BasePart")) then
				local parent = desc.Parent
				if not parent or not parent:IsA("Model") or self._npcSet[parent] then return end
				model = parent
			else
				return
			end
		else
			return
		end

		if self:_isIgnoredNPCAncestry(model, dir) then return end

		task.defer(function()
			if self._running and self._npcConnsStarted
				and not self._destroyed
				and self._generation == gen
				and self._dirUidMap[dir] == uid
				and isParented(model)
				and not self._npcSet[model]
				and not self:_isIgnoredNPCAncestry(model, dir) then
				self:_registerNPC(model, dir, false, true, isWorkspaceFallback)
			end
		end)
	end, uid .. "_DescendantAdded")

	self._npcConnections:Connect(dir.DescendantRemoving, function(desc)
		if not desc:IsA("Model") then return end
		if self._npcSet[desc] or self._pendingWatchConns[desc] then
			self:_unregisterNPC(desc)
		end
	end, uid .. "_DescendantRemoving")

	self:_scanDirectoryTree(dir, uid, gen, isWorkspaceFallback)

	return uid
end

function Manager:_deactivateDirectoryInstance(instance)
	if not instance then return end
	local uid = self._dirUidMap[instance]
	if not uid then return end

	local refs = (self._dirRefCount[instance] or 1) - 1
	if refs > 0 then
		self._dirRefCount[instance] = refs
		return
	end

	self._dirRefCount[instance] = nil
	self._dirUidMap[instance]   = nil

	if self._npcConnections then
		self._npcConnections:Disconnect(uid .. "_DescendantAdded")
		self._npcConnections:Disconnect(uid .. "_DescendantRemoving")
		self._npcConnections:Disconnect(uid .. "_ChildAdded")
		self._npcConnections:Disconnect(uid .. "_ChildRemoved")
	end

	local pendingModels = {}
	for model, owner in self._pendingWatchDirs do
		if owner == instance then
			pendingModels[#pendingModels + 1] = model
		end
	end
	for i = 1, #pendingModels do
		self:_cancelPendingNPCWatch(pendingModels[i])
	end

	local toRemove = {}
	for model, owner in self._npcDirOwners do
		if owner == instance then
			toRemove[#toRemove + 1] = model
		end
	end
	for i = 1, #toRemove do
		self:_unregisterNPC(toRemove[i])
	end
end

local function refreshSingleEntryLimb(entry, hasTarget)
	if not entry or entry._destroyed then return end
	if entry._tracked then
		if hasTarget then
			entry:RefreshLimb()
		else
			entry:_teardownLimbTracking(false)
		end
	elseif entry._limbReady then
		entry:_teardownLimbTracking(false)
	end
end

function Manager:_refreshAllLimbObservers()
	local hasTarget = self._limbPath ~= nil
	local token     = {}
	self._limbRefreshToken = token

	local processed  = 0
	local deferredPD = nil
	local deferredND = nil

	for _, slot in self._playerTable do
		if self._destroyed or not self._running or self._limbRefreshToken ~= token then return end
		local entry = slot._entry
		if entry and (entry._tracked or entry._limbReady) then
			if processed < LIMB_REFRESH_SYNC_CAP then
				processed = processed + 1
				refreshSingleEntryLimb(entry, hasTarget)
			else
				if not deferredPD then deferredPD = {} end
				deferredPD[#deferredPD + 1] = slot
			end
		end
	end

	for _, entry in self._npcSet do
		if self._destroyed or not self._running or self._limbRefreshToken ~= token then return end
		if entry._tracked or entry._limbReady then
			if processed < LIMB_REFRESH_SYNC_CAP then
				processed = processed + 1
				refreshSingleEntryLimb(entry, hasTarget)
			else
				if not deferredND then deferredND = {} end
				deferredND[#deferredND + 1] = entry
			end
		end
	end

	if not deferredPD and not deferredND then return end

	task.spawn(function()
		task.wait()
		local slice = 0
		if deferredPD then
			for i = 1, #deferredPD do
				if self._destroyed or not self._running or self._limbRefreshToken ~= token then return end
				local slot = deferredPD[i]
				if not slot._destroyed and self._playerTable[slot.player] == slot then
					refreshSingleEntryLimb(slot._entry, self._limbPath ~= nil)
					slice = slice + 1
					if slice >= LIMB_REFRESH_SYNC_CAP then
						slice = 0
						task.wait()
					end
				end
			end
		end
		if deferredND then
			for i = 1, #deferredND do
				if self._destroyed or not self._running or self._limbRefreshToken ~= token then return end
				local entry = deferredND[i]
				if not entry._destroyed and self._npcSet[entry.model] == entry then
					refreshSingleEntryLimb(entry, self._limbPath ~= nil)
					slice = slice + 1
					if slice >= LIMB_REFRESH_SYNC_CAP then
						slice = 0
						task.wait()
					end
				end
			end
		end
	end)
end

function Manager:_rescanAllNPCDirectories()
	local mode = self._settings.NPC_DETECTION_MODE
	local gen  = self._generation
	for dir, uid in self._dirUidMap do
		if isLiveInstance(dir) and (dir ~= Workspace or mode == "Smart" or type(self._settings.NPC_FILTER) == "function") then
			self:_scanDirectoryTree(dir, uid, gen, dir == Workspace)
		end
	end
end

function Manager:_rescanNPCFilter()
	if self._destroyed or not self._running or not self._npcConnsStarted then return end

	local snapshotModels = {}
	for model in self._npcSet do
		snapshotModels[#snapshotModels + 1] = model
	end

	local gen = self._generation
	for i = 1, #snapshotModels do
		if not self._running or self._destroyed or not self._npcConnsStarted or self._generation ~= gen then
			return
		end
		local model = snapshotModels[i]
		local data  = self._npcSet[model]
		if data then
			if not data:IsStructurallyValid() then
				self:_unregisterNPC(model)
			else
				data:EvaluateFilter(false)
			end
		end
	end
end

function Manager:_setCustomCharMapping(player, model)
	local prevModel = self._customPlayerChars[player]
	if prevModel and prevModel ~= model then
		if self._customCharToPlayer[prevModel] == player then
			self._customCharToPlayer[prevModel] = nil
		end
	end
	if model then
		local prevOwner = self._customCharToPlayer[model]
		if prevOwner and prevOwner ~= player then
			self._customPlayerChars[prevOwner] = nil
			local prevPd = self._playerTable[prevOwner]
			if prevPd then
				prevPd:_onCharacterRemoving(model)
			end
		end
		self._customPlayerChars[player] = model
		self._customCharToPlayer[model] = player
	else
		self._customPlayerChars[player] = nil
	end
end

function Manager:_applyStoredCustomCharacters()
	if not self._running or not self._playerConnsStarted or not self._settings.PLAYER_ENABLED then return end
	local lp = localPlayer
	for player, model in self._customPlayerChars do
		if not self._running or not self._playerConnsStarted or not self._settings.PLAYER_ENABLED or self._destroyed then return end
		if not isLiveInstance(player) or not isLiveInstance(model) then
			self._customPlayerChars[player] = nil
			if model and self._customCharToPlayer[model] == player then
				self._customCharToPlayer[model] = nil
			end
		elseif player ~= lp then
			local slot = self._playerTable[player]
			if not slot then
				slot = PlayerSlot.new(self, player, model)
				if self._destroyed or not self._running or not self._playerConnsStarted or not self._settings.PLAYER_ENABLED or self._playerTable[player] then
					slot:Destroy()
				else
					self._playerTable[player] = slot
				end
			else
				slot:_onCharacterAdded(model)
			end
		end
	end
end

function Manager:_rescanCustomPlayers()
	if not self._running or not self._settings.CUSTOM_CHARACTER_SYSTEM then return end

	self:_applyStoredCustomCharacters()

	local getPlayer = self._settings.GET_PLAYER_FROM_CHARACTER
	if type(getPlayer) ~= "function" then return end

	local dirs        = self._settings.NPC_DIRECTORIES
	local hasUserDirs = type(dirs) == "table" and #dirs > 0
	if not hasUserDirs then return end

	for i = 1, #dirs do
		local entry    = dirs[i]
		local instance = isLiveInstance(entry) and entry or self._stringDirMap[entry]
		if not instance and type(entry) == "string" then
			instance = resolvePathImmediate(entry)
		end
		if instance and isLiveInstance(instance) then
			local children = instance:GetChildren()
			for j = 1, #children do
				local obj = children[j]
				if obj:IsA("Model") then
					local ok, player = pcall(getPlayer, obj)
					if ok and player then
						self:RegisterPlayerCharacter(player, obj)
					end
				end
			end
		end
	end
end

function Manager:_createPlayerSlot(player, isCustom)
	if self._destroyed or not self._running or not self._playerConnsStarted or not self._settings.PLAYER_ENABLED then
		return nil
	end
	local initChar = isCustom and self._customPlayerChars[player] or player.Character
	if initChar and not isLiveInstance(initChar) then
		initChar = nil
	end
	local slot = PlayerSlot.new(self, player, initChar)
	if self._destroyed or not self._running or not self._playerConnsStarted or not self._settings.PLAYER_ENABLED or self._playerTable[player] then
		slot:Destroy()
		return nil
	end
	self._playerTable[player] = slot
	return slot
end

function Manager:_rescanPlayers()
	if self._destroyed or not self._running or not self._playerConnsStarted then return false end

	local changed  = false
	local isCustom = self._settings.CUSTOM_CHARACTER_SYSTEM
	local lp       = localPlayer
	local snapshot = Players:GetPlayers()

	for i = 1, #snapshot do
		if not self._running or self._destroyed or not self._playerConnsStarted then break end
		local p = snapshot[i]
		if p ~= lp and isLiveInstance(p) then
			local pd = self._playerTable[p]
			if not pd then
				self:_createPlayerSlot(p, isCustom)
				changed = true
			else
				local wasTracked = pd._entry ~= nil and pd._entry._tracked == true
				if not isCustom and p.Character then
					pd:_onCharacterAdded(p.Character)
				elseif isCustom then
					local customChar = self._customPlayerChars[p]
					if customChar and isLiveInstance(customChar) then
						pd:_onCharacterAdded(customChar)
					end
				end
				pd:EvaluateFilter()
				local nowTracked = pd._entry ~= nil and pd._entry._tracked == true
				if nowTracked ~= wasTracked then
					changed = true
				end
			end
		end
	end
	return changed
end

function Manager:_startPlayerTracking()
	if self._destroyed or not self._running or self._playerConnsStarted then return end
	self._playerConnsStarted = true

	local pgen = self._playerGeneration

	self._connections:Connect(Players.PlayerAdded, function(p)
		if self._destroyed or not self._running or not self._playerConnsStarted then return end
		if p ~= localPlayer and not self._playerTable[p] then
			self:_createPlayerSlot(p, self._settings.CUSTOM_CHARACTER_SYSTEM)
		end
	end, "PlayerAdded")

	self._connections:Connect(Players.PlayerRemoving, function(p)
		self:_setCustomCharMapping(p, nil)
		local pd = self._playerTable[p]
		if pd then
			self._playerTable[p] = nil
			pd:Destroy()
		end
	end, "PlayerRemoving")

	self:_bindLocalTeamSignal()

	local snapshot = Players:GetPlayers()
	local isCustom = self._settings.CUSTOM_CHARACTER_SYSTEM
	local lp       = localPlayer

	for i = 1, #snapshot do
		if not self._running or self._destroyed or not self._playerConnsStarted or not self._settings.PLAYER_ENABLED then return end
		local p = snapshot[i]
		if p ~= lp and not self._playerTable[p] and isLiveInstance(p) then
			self:_createPlayerSlot(p, isCustom)
		end
	end

	if isCustom then
		self:_applyStoredCustomCharacters()
	end

	self._playerRescanTimer = task.delay(2, function()
		self._playerRescanTimer = nil
		if not self._destroyed and self._running and self._playerConnsStarted
			and self._playerGeneration == pgen then
			self:_rescanPlayers()
		end
	end)
end

function Manager:_bindNPCDedup()
	if not self._npcConnections or self._settings.CUSTOM_CHARACTER_SYSTEM then return end
	local conns = self._npcConnections
	local lp    = localPlayer

	local function bindPlayer(p)
		if not p or p == lp then return end
		if p.Character then
			self:_unregisterNPC(p.Character)
		end
		conns:Connect(p:GetPropertyChangedSignal("Character"), function()
			if self._destroyed or not self._running or not self._npcConnsStarted then return end
			if p.Character then
				self:_unregisterNPC(p.Character)
			end
		end, p)
	end

	conns:Connect(Players.PlayerAdded, function(p)
		if self._destroyed or not self._running or not self._npcConnsStarted then return end
		bindPlayer(p)
	end, "NPCDedupPlayerAdded")

	conns:Connect(Players.PlayerRemoving, function(p)
		conns:Disconnect(p)
	end, "NPCDedupPlayerRemoving")

	local snapshot = Players:GetPlayers()
	for i = 1, #snapshot do
		if not self._running or self._destroyed or not self._npcConnsStarted then return end
		bindPlayer(snapshot[i])
	end
end

function Manager:_startNPCTracking()
	if self._destroyed or not self._running or self._npcConnsStarted then return end
	self._npcConnsStarted = true
	self._npcConnections  = ConnectionManager.new()

	self:_bindNPCDedup()
	if not self._running or self._destroyed or not self._npcConnsStarted then return end

	local dirs        = self._settings.NPC_DIRECTORIES
	local hasUserDirs = type(dirs) == "table" and #dirs > 0

	if not hasUserDirs then
		self._usingFallbackWorkspace = true
		self:_activateDirectory(Workspace, true)
		return
	end

	self._usingFallbackWorkspace = false
	for i = 1, #dirs do
		if not self._running or self._destroyed or not self._npcConnsStarted then return end
		self:_bindDirectoryEntry(dirs[i])
	end
end

function Manager:_stopPlayerTracking()
	if not self._playerConnsStarted and next(self._playerTable) == nil then return end
	self._playerConnsStarted = false
	self._playerGeneration   = self._playerGeneration + 1

	local rescanTimer = self._playerRescanTimer
	if rescanTimer then
		self._playerRescanTimer = nil
		if rescanTimer ~= coroutine.running() then
			pcall(task.cancel, rescanTimer)
		end
	end

	if self._connections then
		self._connections:Disconnect("PlayerAdded")
		self._connections:Disconnect("PlayerRemoving")
		self._connections:Disconnect("LocalTeamChanged")
	end

	local toDestroy = {}
	for _, pd in self._playerTable do
		toDestroy[#toDestroy + 1] = pd
	end
	table.clear(self._playerTable)
	table.clear(self._playerCharSet)

	for i = 1, #toDestroy do
		toDestroy[i]:Destroy()
	end
end

function Manager:_stopNPCTracking()
	if not self._npcConnsStarted and next(self._npcSet) == nil then return end
	self._npcConnsStarted        = false
	self._usingFallbackWorkspace = false
	self._generation             = self._generation + 1

	if self._npcConnections then
		self._npcConnections:Destroy()
		self._npcConnections = nil
	end

	self:_clearAllPendingNPCWatches()

	local npcDataList = {}
	for _, data in self._npcSet do
		if data then npcDataList[#npcDataList + 1] = data end
	end
	table.clear(self._npcSet)
	table.clear(self._dirUidMap)
	table.clear(self._dirRefCount)
	table.clear(self._stringDirMap)
	table.clear(self._stringWatchTokens)
	for _, conns in self._stringWatchConns do
		disconnectList(conns)
	end
	table.clear(self._stringWatchConns)
	table.clear(self._npcDirOwners)

	for i = 1, #npcDataList do
		npcDataList[i]:Destroy()
	end
end

function Manager:Start()
	if self._destroyed or self._running then return end
	self._running       = true
	self._runGeneration = self._runGeneration + 1
	self._connections   = ConnectionManager.new()

	if self._settings.PLAYER_ENABLED then
		self:_startPlayerTracking()
	end

	if self._settings.NPC_ENABLED and self._running and not self._destroyed then
		self:_startNPCTracking()
	end
end

function Manager:Stop()
	if self._destroyed or not self._running then return end
	self._running            = false
	self._runGeneration      = self._runGeneration + 1
	self._limbRefreshToken   = nil
	self._customHealthPoller = false

	self:_stopNPCTracking()
	self:_stopPlayerTracking()
	table.clear(self._customHealthGuards)

	if self._connections then
		self._connections:Destroy()
		self._connections = nil
	end
end

function Manager:AddDirectory(dir)
	if self._destroyed then return end
	if type(dir) == "string" then
		dir = normalizeDirectoryPath(dir)
		if dir == "" then return end
	elseif not isLiveInstance(dir) then
		return
	end

	local dirs = self._settings.NPC_DIRECTORIES
	if type(dirs) ~= "table" then
		dirs = {}
		self._settings.NPC_DIRECTORIES = dirs
	end

	for i = 1, #dirs do
		if dirs[i] == dir then return end
	end

	table.insert(dirs, dir)

	if self._running and self._settings.NPC_ENABLED and self._npcConnsStarted then
		if self._usingFallbackWorkspace then
			self._usingFallbackWorkspace = false
			self:_deactivateDirectoryInstance(Workspace)
		end
		self:_bindDirectoryEntry(dir)
	end
end

function Manager:RemoveDirectory(dir)
	if self._destroyed then return end
	if type(dir) == "string" then
		dir = normalizeDirectoryPath(dir)
		if dir == "" then return end
	end

	local dirs = self._settings.NPC_DIRECTORIES
	if type(dirs) ~= "table" then return end

	for i = 1, #dirs do
		if dirs[i] == dir then
			table.remove(dirs, i)

			if type(dir) == "string" then
				self._stringWatchTokens[dir] = nil
				self:_clearStringDirWatch(dir)
			end

			if self._running and self._settings.NPC_ENABLED and self._npcConnsStarted then
				local instance
				if isLiveInstance(dir) then
					instance = dir
				elseif type(dir) == "string" then
					instance = self._stringDirMap[dir]
					self._stringDirMap[dir] = nil
				end

				if instance then
					self:_deactivateDirectoryInstance(instance)
				end

				if #dirs == 0 and not self._usingFallbackWorkspace then
					self._usingFallbackWorkspace = true
					self:_activateDirectory(Workspace, true)
				end
			end
			return
		end
	end
end

function Manager:GetDirectories()
	local dirs = self._settings.NPC_DIRECTORIES
	if type(dirs) ~= "table" then return {} end
	return table.clone(dirs)
end

function Manager:Set(key, value)
	if self._destroyed then return end

	if key == "NPC_DIRECTORIES" then
		local cleanDirs = sanitizeDirectoryList(value)
		if areListsEqual(self._settings[key], cleanDirs) then return end
		self._settings[key] = cleanDirs
	elseif key == "NPC_DETECTION_MODE" then
		local norm = normalizeNPCDetectionMode(value)
		if self._settings[key] == norm then return end
		self._settings[key] = norm
		if self._running and self._npcConnsStarted then
			self:_rescanNPCFilter()
			if norm ~= "Humanoid" then
				self:_rescanAllNPCDirectories()
			end
		end
		return
	elseif FILTER_TABLE_KEYS[key] then
		local nextList = type(value) == "table" and table.clone(value) or nil
		if areListsEqual(self._settings[key], nextList) then return end
		self._settings[key] = nextList
	else
		if self._settings[key] == value then return end
		self._settings[key] = value
	end

	if key == "TARGET_LIMB" then
		self._limbPath = parseLimbPath(value)
		if self._running then
			self:_refreshAllLimbObservers()
		end
		return
	end

	if key == "FORCEFIELD_CHECK" or key == "STOP_TRACKING_ON_DEATH"
		or key == "DEATH_DETECT_METHOD" or key == "CUSTOM_HEALTH_CHECK"
		or key == "CUSTOM_DEATH_EVENTS" then
		if self._running then
			self:_refreshAllTargetGuards()
		end
		return
	end

	if key == "CUSTOM_CHARACTER_SYSTEM" then
		if self._running and self._playerConnsStarted then
			for p, slot in self._playerTable do
				if not self._running or self._destroyed then break end
				slot:UpdateCharacterModeSignals()
				if not value then
					if p.Character then
						slot:_onCharacterAdded(p.Character)
					elseif slot._character then
						slot:_onCharacterRemoving(slot._character)
					end
				else
					local customChar = self._customPlayerChars[p]
					if customChar and isLiveInstance(customChar) then
						slot:_onCharacterAdded(customChar)
					elseif slot._character then
						slot:_onCharacterRemoving(slot._character)
					end
				end
			end
			if value then
				self:_rescanCustomPlayers()
			elseif self._npcConnsStarted then
				self:_bindNPCDedup()
			end
		end
		return
	end

	if key == "GET_PLAYER_FROM_CHARACTER" then
		if self._running and self._npcConnsStarted then
			self:_rescanNPCFilter()
		end
		if self._running and self._settings.CUSTOM_CHARACTER_SYSTEM and self._settings.PLAYER_ENABLED then
			self:_rescanCustomPlayers()
		end
		return
	end

	if key == "PLAYER_WHITELIST" or key == "PLAYER_BLACKLIST"
		or key == "TEAM_WHITELIST" or key == "TEAM_BLACKLIST" then
		self:_recompileFilters()
	end

	if key == "TEAM_MODE" and self._running then
		for _, slot in self._playerTable do
			if not self._running or self._destroyed then break end
			slot:UpdateTeamSignal()
		end
	end

	if key == "TEAM_MODE" or key == "CUSTOM_TEAM_RESOLVER"
		or key == "TEAM_WHITELIST" or key == "TEAM_BLACKLIST"
		or key == "PLAYER_WHITELIST" or key == "PLAYER_BLACKLIST" then
		self:ReevaluatePlayerFilters()
		return
	end

	if key == "NPC_FILTER" then
		self:_rescanNPCFilter()
		if self._running and self._npcConnsStarted and not self:_isHumanoidRequired() then
			self:_rescanAllNPCDirectories()
		end
		return
	end

	if key == "PLAYER_ENABLED" and self._running then
		if value then
			self:_startPlayerTracking()
			if self._settings.CUSTOM_CHARACTER_SYSTEM then
				self:_rescanCustomPlayers()
			end
		else
			self:_stopPlayerTracking()
		end
		return
	end

	if key == "NPC_ENABLED" and self._running then
		if value then
			self:_startNPCTracking()
		else
			self:_stopNPCTracking()
		end
		return
	end

	if key == "NPC_DIRECTORIES" and self._running and self._settings.NPC_ENABLED then
		self:_stopNPCTracking()
		self:_startNPCTracking()
	end
end

function Manager:Get(key)
	local val = self._settings[key]
	if FILTER_TABLE_KEYS[key] and type(val) == "table" then
		return table.clone(val)
	end
	return val
end

function Manager:RegisterPlayerCharacter(player, model)
	if self._destroyed then return end
	if not player or not model or typeof(model) ~= "Instance" or not model:IsA("Model") then return end

	if player == localPlayer then
		self:SetLocalCharacter(model)
		return
	end

	self:_unregisterNPC(model)
	self:_setCustomCharMapping(player, model)

	if not isLiveInstance(self._sampleChar) then
		self._sampleChar = model
		self:_emitReferenceCharIfChanged()
	end

	if not self._running or not self._playerConnsStarted or not self._settings.PLAYER_ENABLED then
		return
	end

	local slot = self._playerTable[player]
	if not slot then
		slot = PlayerSlot.new(self, player, model)
		if self._destroyed or not self._running or not self._playerConnsStarted or not self._settings.PLAYER_ENABLED or self._playerTable[player] then
			slot:Destroy()
		else
			self._playerTable[player] = slot
		end
	else
		slot:_onCharacterAdded(model)
	end
end

function Manager:UnregisterPlayerCharacter(player, model)
	if self._destroyed or not player then return end
	if model == nil or self._customPlayerChars[player] == model then
		self:_setCustomCharMapping(player, nil)
	end
	local pd = self._playerTable[player]
	if pd then
		pd:_onCharacterRemoving(model)
	end
end

function Manager:ReevaluatePlayerFilters()
	if not self._running or self._destroyed then return end
	for _, pd in self._playerTable do
		if not self._running or self._destroyed then break end
		pd:EvaluateFilter()
	end
end

function Manager:SetTargetDead(model, isDead)
	if self._destroyed or not self._running or not model then return end
	local entry = self._npcSet[model]
	if entry then
		entry:SetDead(isDead)
		return
	end
	local player = self:GetPlayerFromCharacter(model)
	if player then
		local slot = self._playerTable[player]
		if slot and slot._entry and slot._character == model then
			slot._entry:SetDead(isDead)
		end
	end
end

function Manager:ReevaluateNPC(model)
	if self._destroyed or not self._running or not self._npcConnsStarted then return end
	if typeof(model) ~= "Instance" or not model:IsA("Model") or not isLiveInstance(model) then return end

	local entry = self._npcSet[model]
	if entry then
		if not entry:IsStructurallyValid() then
			self:_unregisterNPC(model)
		else
			entry:EvaluateFilter(false)
		end
		return
	end

	local matchedDir = nil
	for dir in self._dirUidMap do
		if isLiveInstance(dir) and model:IsDescendantOf(dir) then
			matchedDir = dir
			break
		end
	end
	if matchedDir and not self:_isIgnoredNPCAncestry(model, matchedDir) then
		self:_registerNPC(model, matchedDir, false, true)
	end
end

function Manager:Destroy()
	if self._destroyed then return end
	self:Stop()
	self._destroyed = true

	self._localConns:Destroy()
	table.clear(self._customPlayerChars)
	table.clear(self._customCharToPlayer)
	table.clear(self._playerCharSet)
	table.clear(self._customHealthGuards)
	self._customLocalChar    = nil
	self._localAnchor        = nil
	self._localAnchorChar    = nil
	self._sampleChar         = nil
	self._lastEmittedRefChar = nil

	if self._refCharBindable then
		self._refCharBindable:Destroy()
		self._refCharBindable          = nil
		self.ReferenceCharacterChanged = nil
	end
end

setmetatable(Manager, {
	__call = function(_, userSettings)
		return Manager.new(userSettings)
	end,
})

return {
	Manager                = Manager,
	ConnectionManager      = ConnectionManager,
	NormalizeDirectoryPath = normalizeDirectoryPath,
	ResolveCharacterRoot   = resolveCharacterRoot,
	IsLiveInstance         = isLiveInstance,
}
end function __DARKLUA_BUNDLE_MODULES.c():typeof(__modImpl())local v=__DARKLUA_BUNDLE_MODULES.cache.c if not v then v={c=__modImpl()}__DARKLUA_BUNDLE_MODULES.cache.c=v end return v.c end end do local function __modImpl()
local cloneref  = type(cloneref) == "function" and cloneref or function(obj) return obj end
local globalEnv = type(getgenv) == "function" and getgenv() or _G

-- Services
local Players          = cloneref(game:GetService("Players"))
local RunService       = cloneref(game:GetService("RunService"))
local UserInputService = cloneref(game:GetService("UserInputService"))
local Workspace        = cloneref(game:GetService("Workspace"))

-- Constants / Config
local util = __DARKLUA_BUNDLE_MODULES.a()

local OBB_CORNER_SIGNS = {
	{ -1, -1, -1 },
	{ -1,  1, -1 },
	{ -1,  1,  1 },
	{ -1, -1,  1 },
	{  1, -1, -1 },
	{  1,  1, -1 },
	{  1,  1,  1 },
	{  1, -1,  1 },
}

-- State
local localPlayer       = Players.LocalPlayer
local cachedLimbBlocked = nil

-- Helper Functions
local function getLimbBlockedMap()
	if cachedLimbBlocked then
		return cachedLimbBlocked
	end
	local limbData = globalEnv.limbExtenderData
	local blocked  = limbData and limbData.limbBlocked
	if blocked then
		cachedLimbBlocked = blocked
	end
	return blocked
end

local function getPlayerCache()
	local limbData = globalEnv.limbExtenderData
	return limbData and limbData.playerCache or nil
end

local COLOR_OUTLINE         = Color3.fromRGB(0, 0, 0)
local COLOR_HEALTH_TRACK    = Color3.fromRGB(15, 15, 15)
local DEFAULT_RIG_BBOX_SIZE = Vector3.new(4, 5.5, 2)
local RADAR_RADIUS_FACTOR   = 0.48
local RADAR_MIN_RADIUS      = 90
local RADAR_MAX_RADIUS      = 320
local ARROW_LENGTH          = 13
local ARROW_HALF_WIDTH      = 6

local ZINDEX_BACK   = 1
local ZINDEX_MAIN   = 2
local ZINDEX_LABELS = 3

local LABEL_CACHE_FRAMES     = 120
local STATIONARY_MIN_DT      = 1 / 60
local HIGH_FPS_THRESHOLD_DT  = 0.0110
local ULTRA_FPS_THRESHOLD_DT = 0.0055
local FAST_FPS_THRESHOLD_DT  = 0.0095
local PRESSURE_THRESHOLD_DT  = 0.0190

local STANDARD_RIG_PART_LIST = {
	"Head",
	"Torso",
	"UpperTorso",
	"LowerTorso",
	"HumanoidRootPart",
}

local DEFAULT_FONT = (function()
	local ok, fonts = pcall(function() return Drawing.Fonts end)
	if ok and type(fonts) == "table" then
		return fonts.Plex or fonts.UI or 2
	end
	return 2
end)()

local DEFAULT_LOD = {
	MaxDistance        = 500,
	NearDistance       = 100,
	MediumDistance     = 250,
	OcclusionEnabled   = true,
	OcclusionFrequency = 4,
}

local DEFAULT_FLAGS = {
	Near   = { Box = true, Tracer = true, Skeleton = true,  Health = true,  Label = true,  Box3D = false },
	Medium = { Box = true, Tracer = true, Skeleton = false, Health = true,  Label = true,  Box3D = false },
	Far    = { Box = true, Tracer = true, Skeleton = false, Health = false, Label = false, Box3D = false },
}

local DEFAULT_SKELETON_MAPS = {
	R15 = {
		{ "Head", "UpperTorso" }, { "UpperTorso", "LowerTorso" },
		{ "UpperTorso", "LeftUpperArm" },  { "LeftUpperArm", "LeftLowerArm" },   { "LeftLowerArm", "LeftHand" },
		{ "UpperTorso", "RightUpperArm" }, { "RightUpperArm", "RightLowerArm" }, { "RightLowerArm", "RightHand" },
		{ "LowerTorso", "LeftUpperLeg" },  { "LeftUpperLeg", "LeftLowerLeg" },   { "LeftLowerLeg", "LeftFoot" },
		{ "LowerTorso", "RightUpperLeg" }, { "RightUpperLeg", "RightLowerLeg" }, { "RightLowerLeg", "RightFoot" },
	},
	R6 = {
		{ "Head", "Torso" },
		{ "Torso", "Left Arm" }, { "Torso", "Right Arm" },
		{ "Torso", "Left Leg" }, { "Torso", "Right Leg" },
	},
}

local DEFAULT_OPTIONS = {
	Enabled              = true,
	Color                = Color3.fromRGB(255, 50, 50),
	Box3DColor           = Color3.fromRGB(255, 50, 50),
	HealthColor          = Color3.fromRGB(9, 255, 0),
	EmptyColor           = Color3.fromRGB(255, 0, 0),
	SkeletonColor        = Color3.fromRGB(255, 157, 0),
	TextColor            = Color3.fromRGB(255, 255, 255),
	TextSize             = 16,
	ShowDistance         = false,
	UseOffscreenPoint    = true,
	OffscreenMaxDistance = 500,
	FilterLocalCharacter = true,
	AutoUntrackMissing   = true,

	LOD          = DEFAULT_LOD,
	Flags        = DEFAULT_FLAGS,
	SkeletonMaps = DEFAULT_SKELETON_MAPS,

	CanDraw                    = nil,
	HealthResolver             = nil,
	SkeletonResolver           = nil,
	BBoxResolver               = nil,
	RootResolver               = nil,
	LimbBoundsResolver         = nil,
	TracerOrigin               = nil,
	MaxInitPerFrame            = 10,
	MaxOcclusionChecksPerFrame = 15,
	TracerOnOffscreen          = false,

	TextResolver = function(model)
		return model.Name
	end,
}

local cloneDeep            = util.CloneDeep
local resolveCharacterRoot = util.ResolveCharacterRoot

local function mergeDeep(dst, src)
	for k, v in src do
		if type(v) == "table" and type(dst[k]) == "table" then
			mergeDeep(dst[k], v)
		else
			dst[k] = v
		end
	end
	return dst
end

local function computeUnextendedBBoxSize(model, root)
	for i = 1, #STANDARD_RIG_PART_LIST do
		local p = model:FindFirstChild(STANDARD_RIG_PART_LIST[i])
		if p and p:IsA("BasePart") then
			return DEFAULT_RIG_BBOX_SIZE
		end
	end

	local blocked = getLimbBlockedMap()
	if not blocked then
		local _, bbSize = model:GetBoundingBox()
		if bbSize and bbSize.Magnitude > 0.1 and bbSize.Magnitude < 60 then
			return bbSize
		end
		return DEFAULT_RIG_BBOX_SIZE
	end

	local basisCF = root and root.CFrame or model:GetPivot()
	if not basisCF or type(basisCF.PointToObjectSpace) ~= "function" then
		return DEFAULT_RIG_BBOX_SIZE
	end

	local descs          = model:GetDescendants()
	local hasBlockedPart = false
	local minX, minY, minZ =  math.huge,  math.huge,  math.huge
	local maxX, maxY, maxZ = -math.huge, -math.huge, -math.huge
	local count = 0

	for i = 1, #descs do
		local part = descs[i]
		if part:IsA("BasePart") then
			local entry = blocked[part]
			if entry then
				hasBlockedPart = true
			end
			if not part:FindFirstAncestorWhichIsA("Accoutrement")
				and not part:FindFirstAncestorWhichIsA("Tool") then
				local sz  = (entry and entry.OriginalSize) or part.Size
				local rel = basisCF:PointToObjectSpace(part.Position)
				local hx, hy, hz = sz.X * 0.5, sz.Y * 0.5, sz.Z * 0.5
				if rel.X - hx < minX then minX = rel.X - hx end
				if rel.Y - hy < minY then minY = rel.Y - hy end
				if rel.Z - hz < minZ then minZ = rel.Z - hz end
				if rel.X + hx > maxX then maxX = rel.X + hx end
				if rel.Y + hy > maxY then maxY = rel.Y + hy end
				if rel.Z + hz > maxZ then maxZ = rel.Z + hz end
				count = count + 1
			end
		end
	end

	if not hasBlockedPart then
		local _, bbSize = model:GetBoundingBox()
		if bbSize and bbSize.Magnitude > 0.1 and bbSize.Magnitude < 60 then
			return bbSize
		end
		return DEFAULT_RIG_BBOX_SIZE
	end

	if count > 0 then
		local computed = Vector3.new(
			math.clamp(maxX - minX, 0.5, 40),
			math.clamp(maxY - minY, 0.5, 40),
			math.clamp(maxZ - minZ, 0.5, 40)
		)
		if computed.Magnitude > 0.1 and computed.Magnitude < 60 then
			return computed
		end
	end

	return DEFAULT_RIG_BBOX_SIZE
end

local BUCKET_BASE_TYPE = {
	Line         = "Line",
	HealthBg     = "Line",
	HealthFill   = "Line",
	Text         = "Text",
	BoxOutline   = "Square",
	BoxInline    = "Square",
	Triangle     = "Triangle",
	ArrowOutline = "Triangle",
}

local function setDrawingZIndex(obj, z)
	obj.ZIndex = z
end

local function setDrawingFont(obj, font)
	obj.Font = font
end

local function removeDrawingRaw(obj)
	obj:Remove()
end

local function destroyDrawingRaw(obj)
	obj:Destroy()
end

local function setZIndexSafe(obj, z)
	pcall(setDrawingZIndex, obj, z)
end

local function createDrawingSlot(bucketKind)
	local rawType = BUCKET_BASE_TYPE[bucketKind] or bucketKind
	local ok, obj = pcall(Drawing.new, rawType)
	if not ok or not obj then
		return nil
	end

	local initColor = nil
	if bucketKind == "Text" then
		obj.Center  = true
		obj.Outline = true
		pcall(setDrawingFont, obj, DEFAULT_FONT)
		setZIndexSafe(obj, ZINDEX_LABELS)
	elseif bucketKind == "Line" then
		obj.Thickness = 1
		setZIndexSafe(obj, ZINDEX_MAIN)
	elseif bucketKind == "HealthBg" then
		obj.Thickness = 3
		obj.Color     = COLOR_HEALTH_TRACK
		initColor     = COLOR_HEALTH_TRACK
		setZIndexSafe(obj, ZINDEX_BACK)
	elseif bucketKind == "HealthFill" then
		obj.Thickness = 1
		setZIndexSafe(obj, ZINDEX_MAIN)
	elseif bucketKind == "BoxOutline" then
		obj.Filled    = false
		obj.Thickness = 3
		obj.Color     = COLOR_OUTLINE
		initColor     = COLOR_OUTLINE
		setZIndexSafe(obj, ZINDEX_BACK)
	elseif bucketKind == "BoxInline" then
		obj.Filled    = false
		obj.Thickness = 1
		setZIndexSafe(obj, ZINDEX_MAIN)
	elseif bucketKind == "Triangle" then
		obj.Filled    = true
		obj.Thickness = 1
		setZIndexSafe(obj, ZINDEX_MAIN)
	elseif bucketKind == "ArrowOutline" then
		obj.Filled    = false
		obj.Thickness = 2
		obj.Color     = COLOR_OUTLINE
		initColor     = COLOR_OUTLINE
		setZIndexSafe(obj, ZINDEX_BACK)
	end
	obj.Visible = false

	return {
		raw  = obj,
		vis  = false,
		col  = initColor,
		x1   = -999999,
		y1   = -999999,
		x2   = -999999,
		y2   = -999999,
		x3   = -999999,
		y3   = -999999,
		size = -1,
		txt  = nil,
	}
end

local function setSlotLine(slot, x1, y1, v1, x2, y2, v2, color)
	local raw = slot.raw
	if slot.x1 ~= x1 or slot.y1 ~= y1 then
		slot.x1  = x1
		slot.y1  = y1
		raw.From = v1 or Vector2.new(x1, y1)
	end
	if slot.x2 ~= x2 or slot.y2 ~= y2 then
		slot.x2 = x2
		slot.y2 = y2
		raw.To  = v2 or Vector2.new(x2, y2)
	end
	if color and slot.col ~= color then
		slot.col  = color
		raw.Color = color
	end
	if not slot.vis then
		slot.vis    = true
		raw.Visible = true
	end
end

local function setSlotLineCached(slot, x1, y1, vecArr, idx1, x2, y2, idx2, color)
	local raw = slot.raw
	if slot.x1 ~= x1 or slot.y1 ~= y1 then
		local v1 = vecArr[idx1]
		if not v1 then
			v1 = Vector2.new(x1, y1)
			vecArr[idx1] = v1
		end
		slot.x1  = x1
		slot.y1  = y1
		raw.From = v1
	end
	if slot.x2 ~= x2 or slot.y2 ~= y2 then
		local v2 = vecArr[idx2]
		if not v2 then
			v2 = Vector2.new(x2, y2)
			vecArr[idx2] = v2
		end
		slot.x2 = x2
		slot.y2 = y2
		raw.To  = v2
	end
	if color and slot.col ~= color then
		slot.col  = color
		raw.Color = color
	end
	if not slot.vis then
		slot.vis    = true
		raw.Visible = true
	end
end

local function setSlotSquare(slot, x, y, posVec, w, h, sizeVec, color)
	local raw = slot.raw
	if slot.x1 ~= x or slot.y1 ~= y then
		slot.x1      = x
		slot.y1      = y
		raw.Position = posVec or Vector2.new(x, y)
	end
	if slot.x2 ~= w or slot.y2 ~= h then
		slot.x2  = w
		slot.y2  = h
		raw.Size = sizeVec or Vector2.new(w, h)
	end
	if color and slot.col ~= color then
		slot.col  = color
		raw.Color = color
	end
	if not slot.vis then
		slot.vis    = true
		raw.Visible = true
	end
end

local function setSlotTriangle(slot, ax, ay, pA, bx, by, pB, cx, cy, pC, color)
	local raw = slot.raw
	if slot.x1 ~= ax or slot.y1 ~= ay then
		slot.x1    = ax
		slot.y1    = ay
		raw.PointA = pA or Vector2.new(ax, ay)
	end
	if slot.x2 ~= bx or slot.y2 ~= by then
		slot.x2    = bx
		slot.y2    = by
		raw.PointB = pB or Vector2.new(bx, by)
	end
	if slot.x3 ~= cx or slot.y3 ~= cy then
		slot.x3    = cx
		slot.y3    = cy
		raw.PointC = pC or Vector2.new(cx, cy)
	end
	if color and slot.col ~= color then
		slot.col  = color
		raw.Color = color
	end
	if not slot.vis then
		slot.vis    = true
		raw.Visible = true
	end
end

local function setSlotText(slot, text, cx, y, size, color)
	local raw = slot.raw
	if slot.txt ~= text then
		slot.txt = text
		raw.Text = text
	end
	if color and slot.col ~= color then
		slot.col  = color
		raw.Color = color
	end
	if slot.size ~= size then
		slot.size = size
		raw.Size  = size
	end
	if slot.x1 ~= cx or slot.y1 ~= y then
		slot.x1      = cx
		slot.y1      = y
		raw.Position = Vector2.new(cx, y)
	end
	if not slot.vis then
		slot.vis    = true
		raw.Visible = true
	end
end

local function destroyDrawingObject(obj)
	if not obj then return end
	local ok = pcall(removeDrawingRaw, obj)
	if not ok then
		pcall(destroyDrawingRaw, obj)
	end
end

local POOL_KINDS = {
	"Line",
	"HealthBg",
	"HealthFill",
	"Text",
	"BoxOutline",
	"BoxInline",
	"Triangle",
	"ArrowOutline",
}

local DrawingPool = {}
DrawingPool.__index = DrawingPool

function DrawingPool.new()
	local free = {}
	for i = 1, #POOL_KINDS do
		free[POOL_KINDS[i] ] = {}
	end
	return setmetatable({ _free = free }, DrawingPool)
end

function DrawingPool:Acquire(kind)
	local bucket = self._free[kind]
	local n      = bucket and #bucket or 0
	if n > 0 then
		local slot = bucket[n]
		bucket[n] = nil
		return slot
	end
	return createDrawingSlot(kind)
end

function DrawingPool:Release(kind, slot)
	if not slot then return end
	if slot.vis then
		slot.vis         = false
		slot.raw.Visible = false
	end
	local bucket = self._free[kind]
	if bucket then
		bucket[#bucket + 1] = slot
	end
end

function DrawingPool:Destroy()
	local free = self._free
	for i = 1, #POOL_KINDS do
		local bucket = free[POOL_KINDS[i] ]
		if bucket then
			for j = 1, #bucket do
				local slot = bucket[j]
				if slot then
					destroyDrawingObject(slot.raw)
				end
			end
			table.clear(bucket)
		end
	end
end

local function newTargetDraw()
	return {
		visible      = false,
		boxOutline   = nil,
		boxInline    = nil,
		box3DLines   = nil,
		box3DUsed    = 0,
		tracer       = nil,
		healthBg     = nil,
		healthFill   = nil,
		label        = nil,
		distLabel    = nil,
		arrowOutline = nil,
		arrowFill    = nil,
		skelLines    = nil,
		skelUsed     = 0,
	}
end

local function hideSlot(slot)
	if slot and slot.vis then
		slot.vis         = false
		slot.raw.Visible = false
	end
end

local function hide2DBox(draw)
	hideSlot(draw.boxOutline)
	hideSlot(draw.boxInline)
end

local function hide3DBox(draw)
	local lines = draw.box3DLines
	local used  = draw.box3DUsed
	if lines and used > 0 then
		for i = 1, used do
			hideSlot(lines[i])
		end
	end
	draw.box3DUsed = 0
end

local function hideArrow(draw)
	hideSlot(draw.arrowOutline)
	hideSlot(draw.arrowFill)
end

local function hideSkeleton(draw)
	local lines = draw.skelLines
	local used  = draw.skelUsed
	if lines and used > 0 then
		for i = 1, used do
			hideSlot(lines[i])
		end
	end
	draw.skelUsed = 0
end

local function hideTargetDraw(draw)
	if not draw or not draw.visible then return end
	draw.visible = false
	hide2DBox(draw)
	hide3DBox(draw)
	hideSlot(draw.tracer)
	hideSlot(draw.healthBg)
	hideSlot(draw.healthFill)
	hideSlot(draw.label)
	hideSlot(draw.distLabel)
	hideArrow(draw)
	hideSkeleton(draw)
end

local function releaseTargetDraw(pool, draw)
	if not draw then return end
	draw.visible = false
	if draw.boxOutline then pool:Release("BoxOutline", draw.boxOutline); draw.boxOutline = nil end
	if draw.boxInline then pool:Release("BoxInline", draw.boxInline); draw.boxInline = nil end
	if draw.box3DLines then
		local lines = draw.box3DLines
		for i = 1, #lines do
			pool:Release("Line", lines[i])
		end
		draw.box3DLines = nil
	end
	draw.box3DUsed = 0
	if draw.tracer then pool:Release("Line", draw.tracer); draw.tracer = nil end
	if draw.healthBg then pool:Release("HealthBg", draw.healthBg); draw.healthBg = nil end
	if draw.healthFill then pool:Release("HealthFill", draw.healthFill); draw.healthFill = nil end
	if draw.label then pool:Release("Text", draw.label); draw.label = nil end
	if draw.distLabel then pool:Release("Text", draw.distLabel); draw.distLabel = nil end
	if draw.arrowOutline then pool:Release("ArrowOutline", draw.arrowOutline); draw.arrowOutline = nil end
	if draw.arrowFill then pool:Release("Triangle", draw.arrowFill); draw.arrowFill = nil end
	if draw.skelLines then
		local lines = draw.skelLines
		for i = 1, #lines do
			pool:Release("Line", lines[i])
		end
		draw.skelLines = nil
	end
	draw.skelUsed = 0
end

local scratchChildPartMap = {}
local scratchPartToIdx    = {}

local function buildBoneGraphFromMap(model, map, childrenMapBuilt)
	local parts = {}
	local links = {}
	if not map then return parts, links end

	if not childrenMapBuilt then
		table.clear(scratchChildPartMap)
		local children = model:GetChildren()
		for i = 1, #children do
			local ch = children[i]
			if ch:IsA("BasePart") then
				scratchChildPartMap[ch.Name] = ch
			end
		end
	end

	table.clear(scratchPartToIdx)
	local linkLen = 0
	local partLen = 0

	for i = 1, #map do
		local pair  = map[i]
		local nameA = pair[1]
		local nameB = pair[2]

		local a = scratchChildPartMap[nameA]
		if not a then
			local found = model:FindFirstChild(nameA, true)
			if found and found:IsA("BasePart") then
				a = found
				scratchChildPartMap[nameA] = found
			end
		end

		local b = scratchChildPartMap[nameB]
		if not b then
			local found = model:FindFirstChild(nameB, true)
			if found and found:IsA("BasePart") then
				b = found
				scratchChildPartMap[nameB] = found
			end
		end

		if a and b then
			local idxA = scratchPartToIdx[a]
			if not idxA then
				partLen            = partLen + 1
				idxA               = partLen
				parts[partLen]     = a
				scratchPartToIdx[a] = idxA
			end

			local idxB = scratchPartToIdx[b]
			if not idxB then
				partLen            = partLen + 1
				idxB               = partLen
				parts[partLen]     = b
				scratchPartToIdx[b] = idxB
			end

			links[linkLen + 1] = idxA
			links[linkLen + 2] = idxB
			linkLen            = linkLen + 2
		end
	end

	table.clear(scratchPartToIdx)
	return parts, links
end

local function resolveBoneGraphForModel(model, hum, maps, resolver)
	if type(resolver) == "function" then
		local ok, customParts, customLinks = pcall(resolver, model, hum)
		if ok and type(customParts) == "table" and type(customLinks) == "table" and #customParts > 0 then
			return customParts, customLinks
		end
	end
	if not maps then return {}, {} end
	table.clear(scratchChildPartMap)
	local children = model:GetChildren()
	for i = 1, #children do
		local ch = children[i]
		if ch:IsA("BasePart") then
			scratchChildPartMap[ch.Name] = ch
		end
	end

	local parts, links
	if hum and maps[hum.RigType.Name] then
		parts, links = buildBoneGraphFromMap(model, maps[hum.RigType.Name], true)
		table.clear(scratchChildPartMap)
		return parts, links
	end

	parts, links = buildBoneGraphFromMap(model, maps.R15, true)
	if #links == 0 then
		parts, links = buildBoneGraphFromMap(model, maps.R6, true)
	end
	table.clear(scratchChildPartMap)
	return parts, links
end

local scratchCornerX  = { 0, 0, 0, 0, 0, 0, 0, 0 }
local scratchCornerY  = { 0, 0, 0, 0, 0, 0, 0, 0 }
local scratchCornerV  = { false, false, false, false, false, false, false, false }
local scratchValid    = { false, false, false, false, false, false, false, false }
local scratchBoneSX   = {}
local scratchBoneSY   = {}
local scratchBoneOK   = {}
local scratchBoneVec  = {}
local staggerCounter  = 0

local camPos         = vector.zero
local camRight       = vector.create(1, 0, 0)
local camUp          = vector.create(0, 1, 0)
local camLook        = vector.create(0, 0, -1)
local vpX, vpY       = 0, 0
local halfWX, halfHY = 0, 0
local focal          = 500

local SIXSEVENESP = {}
SIXSEVENESP.__index = SIXSEVENESP

local function isCharacterModel(model)
	if typeof(model) ~= "Instance" or not model:IsA("Model") then
		return false
	end
	return resolveCharacterRoot(model, true) ~= nil
end

function SIXSEVENESP.new(config)
	local self = setmetatable({}, SIXSEVENESP)

	self.Config = cloneDeep(DEFAULT_OPTIONS)
	if type(config) == "table" then
		mergeDeep(self.Config, config)
	end

	self.Enabled          = self.Config.Enabled ~= false
	self._models          = {}
	self._metas           = {}
	self._index           = {}
	self._count           = 0
	self._hadTargets      = false
	self._meta            = {}
	self._hintRoot        = setmetatable({}, { __mode = "ks" })
	self._hintHum         = setmetatable({}, { __mode = "ks" })
	self._toUntrack       = {}
	self._customLocalChar = nil
	self._pool            = DrawingPool.new()
	self._connections     = {}
	self._running         = false
	self._destroyed       = false
	self._frameCount      = 0
	self._labelEpoch      = 1

	self._emaDt              = 1 / 60
	self._stationaryAccum    = 0
	self._lastRenderedCamCF  = nil
	self._lastRenderedVP     = nil
	self._lastRenderedFOV    = nil
	self._forceNextFrame     = true

	self._cachedVPX          = -1
	self._cachedVPY          = -1
	self._cachedFOV          = -1
	self._cachedFOVMode      = nil
	self._cachedFocalLen     = 500
	self._cachedTracerBottom = Vector2.new(0, 0)
	self._cachedTracerCenter = Vector2.new(0, 0)
	self._cachedTracerTop    = Vector2.new(0, 10)
	self._cachedTracerTopX   = 0

	self._worldStride            = 1
	self._boneStride             = 1
	self._effectiveOccFreq       = 4
	self._effectiveMaxOcclusion  = 15
	self._initDoneThisFrame      = 0
	self._occlusionDoneThisFrame = 0

	return self
end

function SIXSEVENESP:SetLocalCharacter(model)
	self._customLocalChar = model
	self._forceNextFrame  = true
end

function SIXSEVENESP:GetLocalCharacter()
	local custom = self._customLocalChar
	if custom and custom.Parent then
		return custom
	end
	return localPlayer and localPlayer.Character or nil
end

function SIXSEVENESP:_resetHealthCache()
	local metas = self._metas
	for i = 1, self._count do
		local meta = metas[i]
		if meta then
			meta._healthPctInt = -1
		end
	end
end

function SIXSEVENESP:_resetSkeletonCache()
	local metas = self._metas
	for i = 1, self._count do
		local meta = metas[i]
		if meta then
			meta.boneParts      = {}
			meta.boneLinks      = {}
			meta.boneRetries    = 0
			meta.boneRetryFrame = -100
			meta.boneWorldFrame = -100
		end
	end
end

function SIXSEVENESP:_resetBBoxCache()
	local resolver = self.Config.BBoxResolver
	local metas    = self._metas
	local models   = self._models
	for i = 1, self._count do
		local meta  = metas[i]
		local model = models[i]
		if meta and model then
			local customSz = nil
			if type(resolver) == "function" then
				local okB, sz = pcall(resolver, model, meta.root)
				if okB and typeof(sz) == "Vector3" then
					customSz = sz
				end
			end
			meta.staticBBoxSize = customSz or (meta.hum and DEFAULT_RIG_BBOX_SIZE or computeUnextendedBBoxSize(model, meta.root))
			meta.bboxDirty      = true
		end
	end
end

function SIXSEVENESP:_resetBoundsCache()
	local metas = self._metas
	for i = 1, self._count do
		local meta = metas[i]
		if meta then
			meta.rootWorldFrame = -100
			meta.hasResizedLimb = false
		end
	end
	self._forceNextFrame = true
end

function SIXSEVENESP:_resetRootCache()
	local resolver = self.Config.RootResolver
	local hasRes   = type(resolver) == "function"
	local metas    = self._metas
	local models   = self._models
	for i = 1, self._count do
		local meta  = metas[i]
		local model = models[i]
		if meta and model then
			local customRoot = nil
			if hasRes then
				local okR, r = pcall(resolver, model)
				if okR and typeof(r) == "Instance" and r:IsA("BasePart") and r.Parent ~= nil then
					customRoot = r
				end
			end
			meta.root           = customRoot or resolveCharacterRoot(model, true)
			meta.rootCF         = nil
			meta.rootWorldFrame = -100
		end
	end
	self._forceNextFrame = true
end

function SIXSEVENESP:_hideAllDraws()
	local metas = self._metas
	for i = 1, self._count do
		local meta = metas[i]
		if meta and meta.draw then
			hideTargetDraw(meta.draw)
		end
	end
end

function SIXSEVENESP:SetOptions(options)
	if self._destroyed or type(options) ~= "table" then return end
	local wasEnabled = self.Enabled
	if options.TextResolver ~= nil and options.TextResolver ~= self.Config.TextResolver then
		self._labelEpoch = self._labelEpoch + 1
	end
	local resetHealth     = options.HealthResolver ~= nil and options.HealthResolver ~= self.Config.HealthResolver
	local resetSkeleton   = options.SkeletonResolver ~= self.Config.SkeletonResolver
	local resetBBox       = options.BBoxResolver ~= self.Config.BBoxResolver
	local resetRoot       = options.RootResolver ~= self.Config.RootResolver
	local resetLimbBounds = options.LimbBoundsResolver ~= self.Config.LimbBoundsResolver
	mergeDeep(self.Config, options)
	if resetHealth then
		self:_resetHealthCache()
	end
	if resetSkeleton then
		self:_resetSkeletonCache()
	end
	if resetRoot then
		self:_resetRootCache()
	end
	if resetBBox then
		self:_resetBBoxCache()
	end
	if resetLimbBounds or resetRoot then
		self:_resetBoundsCache()
	end
	self.Enabled         = self.Config.Enabled ~= false
	self._forceNextFrame = true
	if wasEnabled and not self.Enabled then
		self:_hideAllDraws()
	end
end

function SIXSEVENESP:Set(key, value)
	if self._destroyed or type(key) ~= "string" then return end
	if key == "TextResolver" and value ~= self.Config.TextResolver then
		self._labelEpoch = self._labelEpoch + 1
	elseif key == "HealthResolver" and value ~= self.Config.HealthResolver then
		self:_resetHealthCache()
	end
	local skeletonChanged   = key == "SkeletonResolver" and value ~= self.Config.SkeletonResolver
	local bboxChanged       = key == "BBoxResolver" and value ~= self.Config.BBoxResolver
	local rootChanged       = key == "RootResolver" and value ~= self.Config.RootResolver
	local limbBoundsChanged = key == "LimbBoundsResolver" and value ~= self.Config.LimbBoundsResolver
	if type(value) == "table" and type(self.Config[key]) == "table" then
		mergeDeep(self.Config[key], value)
	else
		self.Config[key] = value
	end
	if skeletonChanged then
		self:_resetSkeletonCache()
	end
	if rootChanged then
		self:_resetRootCache()
	end
	if bboxChanged then
		self:_resetBBoxCache()
	end
	if limbBoundsChanged or rootChanged then
		self:_resetBoundsCache()
	end
	self._forceNextFrame = true
	if key == "Enabled" then
		local wasEnabled = self.Enabled
		self.Enabled = self.Config.Enabled ~= false
		if wasEnabled and not self.Enabled then
			self:_hideAllDraws()
		end
	end
end

function SIXSEVENESP:Track(model, rootOrHint, humHint)
	if self._destroyed then
		return false, "ESP instance is destroyed"
	end
	if typeof(model) ~= "Instance" or not model:IsA("Model") or not model.Parent then
		return false, "Model is not in Workspace"
	end
	if self.Config.AutoUntrackMissing and not model:IsDescendantOf(Workspace) then
		return false, "Model is not in Workspace"
	end

	local rHint = nil
	local hHint = nil
	if type(rootOrHint) == "table" then
		rHint = rootOrHint.root
		hHint = rootOrHint.hum
	else
		rHint = rootOrHint
		hHint = humHint
	end

	local hasValidRoot = typeof(rHint) == "Instance" and rHint:IsA("BasePart") and rHint.Parent ~= nil
	if not hasValidRoot then
		if not isCharacterModel(model) then
			return false, "Model is not a valid character rig"
		end
	else
		self._hintRoot[model] = rHint
		local existingMeta = self._meta[model]
		if existingMeta and (not existingMeta.root or existingMeta.root.Parent == nil) then
			existingMeta.root = rHint
		end
	end

	if typeof(hHint) == "Instance" and hHint.ClassName == "Humanoid" and hHint.Parent ~= nil then
		self._hintHum[model] = hHint
		local existingMeta = self._meta[model]
		if existingMeta and (not existingMeta.hum or existingMeta.hum.Parent == nil) then
			existingMeta.hum = hHint
		end
	end

	if not self._index[model] then
		local idx = self._count + 1
		self._count        = idx
		self._models[idx]  = model
		self._metas[idx]   = self._meta[model] or false
		self._index[model] = idx
	end
	self._forceNextFrame = true
	return true
end

function SIXSEVENESP:Untrack(model)
	local meta = self._meta[model]
	if meta then
		if meta._ancestryConn then
			meta._ancestryConn:Disconnect()
			meta._ancestryConn = nil
		end
		if meta._destroyingConn then
			meta._destroyingConn:Disconnect()
			meta._destroyingConn = nil
		end
		if meta.draw then
			releaseTargetDraw(self._pool, meta.draw)
		end
	end
	local idx = self._index[model]
	if idx then
		self._index[model] = nil
		local count  = self._count
		local models = self._models
		local metas  = self._metas
		if idx ~= count then
			local moved = models[count]
			models[idx]        = moved
			metas[idx]         = metas[count]
			self._index[moved] = idx
		end
		models[count] = nil
		metas[count]  = nil
		self._count   = count - 1
		self._forceNextFrame = true
	end
	self._meta[model]     = nil
	self._hintRoot[model] = nil
	self._hintHum[model]  = nil
end

function SIXSEVENESP:ClearCharacters()
	local pool = self._pool
	for _, meta in self._meta do
		if meta._ancestryConn then
			meta._ancestryConn:Disconnect()
		end
		if meta._destroyingConn then
			meta._destroyingConn:Disconnect()
		end
		if meta.draw then
			releaseTargetDraw(pool, meta.draw)
		end
	end
	table.clear(self._models)
	table.clear(self._metas)
	table.clear(self._index)
	self._count = 0
	table.clear(self._meta)
	table.clear(self._hintRoot)
	table.clear(self._hintHum)
	self._forceNextFrame = true
end

function SIXSEVENESP:GetMeta(model)
	local meta = self._meta[model]
	if meta then
		return meta
	end

	local hintRoot = self._hintRoot[model]
	local hintHum  = self._hintHum[model]
	self._hintRoot[model] = nil
	self._hintHum[model]  = nil

	local customRoot = nil
	if type(self.Config.RootResolver) == "function" then
		local okR, r = pcall(self.Config.RootResolver, model)
		if okR and typeof(r) == "Instance" and r:IsA("BasePart") and r.Parent ~= nil then
			customRoot = r
		end
	end
	local root = customRoot or ((hintRoot and hintRoot.Parent ~= nil) and hintRoot or resolveCharacterRoot(model, true))
	if not root then
		return nil
	end

	local hum               = (hintHum and hintHum.Parent ~= nil) and hintHum or model:FindFirstChildOfClass("Humanoid")
	local boneParts, links  = resolveBoneGraphForModel(model, hum, self.Config.SkeletonMaps, self.Config.SkeletonResolver)
	local freq              = math.max(1, self.Config.LOD.OcclusionFrequency or 4)
	local customBBox        = nil
	if type(self.Config.BBoxResolver) == "function" then
		local okB, sz = pcall(self.Config.BBoxResolver, model, root)
		if okB and typeof(sz) == "Vector3" then
			customBBox = sz
		end
	end
	local staticBBoxSize    = customBBox or (hum and DEFAULT_RIG_BBOX_SIZE or computeUnextendedBBoxSize(model, root))

	local numBones          = #boneParts
	staggerCounter = (staggerCounter + 1) % 12

	meta = {
		draw              = newTargetDraw(),
		hum               = hum,
		humCheckFrame     = 0,
		boneParts         = boneParts,
		boneLinks         = links,
		bonePos           = numBones > 0 and table.create(numBones) or {},
		boneAlive         = numBones > 0 and table.create(numBones) or {},
		boneWorldFrame    = -100,
		boneRetryFrame    = 0,
		boneRetries       = 0,
		maxBoneRetries    = #boneParts > 0 and 4 or 1,
		stagger           = staggerCounter,
		root              = root,
		rootCF            = nil,
		rootPos           = vector.zero,
		rootRight         = vector.create(1, 0, 0),
		rootUp            = vector.create(0, 1, 0),
		rootLook          = vector.create(0, 0, -1),
		rootWorldFrame    = -100,
		noFallbackRootAt  = 0,
		staticBBoxSize    = staticBBoxSize,
		hasResizedLimb    = false,
		boxOffX           = 0,
		boxOffY           = 0,
		boxOffZ           = 0,
		boxSizeX          = staticBBoxSize.X,
		boxSizeY          = staticBBoxSize.Y,
		boxSizeZ          = staticBBoxSize.Z,
		occluded          = false,
		occludeAt         = -freq + math.random(0, freq - 1),
		ignoreList        = { model, nil },
		_lastIgnoredLocal = false,
		_maxHealth        = 100,
		_maxHealthFrame   = -100,
		_healthPctInt     = -1,
		_healthColor      = nil,
		_lastFullCol      = nil,
		_lastEmptyCol     = nil,
		_baseLabel        = nil,
		_labelFrame       = -1000,
		_labelEpoch       = 0,
		_fmtDist          = -1,
		_fmtDistStr       = nil,
	}

	self._meta[model] = meta
	local idx = self._index[model]
	if idx then
		self._metas[idx] = meta
	end

	if self.Config.AutoUntrackMissing then
		meta._ancestryConn = model.AncestryChanged:Connect(function()
			if self.Config.AutoUntrackMissing and (model.Parent == nil or not model:IsDescendantOf(Workspace)) then
				self:Untrack(model)
			end
		end)
		if model.Destroying then
			meta._destroyingConn = model.Destroying:Connect(function()
				if self.Config.AutoUntrackMissing then
					self:Untrack(model)
				end
			end)
		end
	end

	return meta
end

local function projectVec(pos)
	local d     = pos - camPos
	local depth = vector.dot(d, camLook)
	if depth <= 0 then
		return 0, 0, depth, false
	end
	local scale = focal / depth
	local sx    = halfWX + vector.dot(d, camRight) * scale
	local sy    = halfHY - vector.dot(d, camUp) * scale
	local ok    = sx >= 0 and sx <= vpX and sy >= 0 and sy <= vpY
	return sx, sy, depth, ok
end

local function computeScreenDirection(pos)
	local d   = pos - camPos
	local rx  = vector.dot(d, camRight)
	local ry  = -vector.dot(d, camUp)
	local len = math.sqrt(rx * rx + ry * ry)
	if len == 0 then
		return halfWX, halfHY, 0, -1
	end
	local inv = 1 / len
	return halfWX, halfHY, rx * inv, ry * inv
end

local function compute2DBoxBounds(size, rootPos, rootUp, rootDepth, rootOnScreen)
	if not rootOnScreen or rootDepth <= 0 then
		return false, 0, 0, 0, 0
	end

	local hVec = rootUp * (size.Y * 0.5)
	local topX, topY, topZ = projectVec(rootPos + hVec)
	local botX, botY, botZ = projectVec(rootPos - hVec)

	if topZ <= 0 or botZ <= 0 then
		return false, 0, 0, 0, 0
	end

	local height   = math.abs(topY - botY)
	local minProjH = (size.X * 0.5) * focal / rootDepth
	if height < minProjH then
		height = minProjH
	end

	local cx     = (topX + botX) * 0.5
	local cy     = (topY + botY) * 0.5
	local hw, hh = height * 0.325, height * 0.5
	local x1 = (cx - hw) // 1
	local y1 = (cy - hh) // 1
	local x2 = (cx + hw) // 1
	local y2 = (cy + hh) // 1
	if x2 < x1 + 2 then x2 = x1 + 2 end
	if y2 < y1 + 2 then y2 = y1 + 2 end

	return true, x1, y1, x2, y2
end

local function compute3DBoxScalarCorners(rootPos, rootRight, rootUp, rootLook, size)
	local hx = rootRight * (size.X * 0.5)
	local hy = rootUp    * (size.Y * 0.5)
	local hz = rootLook  * (size.Z * 0.5)

	local anyVisible = false
	for idx = 1, 8 do
		local signs = OBB_CORNER_SIGNS[idx]
		local sx, sy, depth, onScr = projectVec(rootPos + hx * signs[1] + hy * signs[2] + hz * signs[3])
		local isOk = onScr and depth > 0
		scratchCornerX[idx] = sx // 1
		scratchCornerY[idx] = sy // 1
		scratchValid[idx]   = isOk
		if isOk then
			anyVisible = true
		end
	end

	if not anyVisible then return nil end
	return scratchCornerX, scratchCornerY, scratchValid
end

local function updateUnionOBB(meta, model, rootPos, rootRight, rootUp, rootLook, playerCache, limbBoundsResolver)
	local limb, limbSize
	local entry = playerCache and playerCache[model]
	if entry then
		limb     = entry.Limb
		limbSize = entry._appliedSize or entry.TargetSize or (limb and limb.Size)
	elseif type(limbBoundsResolver) == "function" then
		local okL, rLimb, rSize = pcall(limbBoundsResolver, model)
		if okL then
			limb     = rLimb
			limbSize = rSize
		end
	end
	if not (limb and limb.Parent ~= nil and typeof(limbSize) == "Vector3") then
		meta.hasResizedLimb = false
		return
	end

	local limbCF = limb.CFrame
	local d      = limbCF.Position - rootPos
	local lx     = vector.dot(d, rootRight)
	local ly     = vector.dot(d, rootUp)
	local lz     = vector.dot(d, rootLook)

	local lR = limbCF.RightVector
	local lU = limbCF.UpVector
	local lL = limbCF.LookVector

	local hx, hy, hz = limbSize.X * 0.5, limbSize.Y * 0.5, limbSize.Z * 0.5
	local ex = math.abs(vector.dot(rootRight, lR)) * hx + math.abs(vector.dot(rootRight, lU)) * hy + math.abs(vector.dot(rootRight, lL)) * hz
	local ey = math.abs(vector.dot(rootUp, lR))    * hx + math.abs(vector.dot(rootUp, lU))    * hy + math.abs(vector.dot(rootUp, lL))    * hz
	local ez = math.abs(vector.dot(rootLook, lR))  * hx + math.abs(vector.dot(rootLook, lU))  * hy + math.abs(vector.dot(rootLook, lL))  * hz

	local baseSize = meta.staticBBoxSize or DEFAULT_RIG_BBOX_SIZE
	local bhx, bhy, bhz = baseSize.X * 0.5, baseSize.Y * 0.5, baseSize.Z * 0.5

	local minX = math.min(-bhx, lx - ex)
	local maxX = math.max( bhx, lx + ex)
	local minY = math.min(-bhy, ly - ey)
	local maxY = math.max( bhy, ly + ey)
	local minZ = math.min(-bhz, lz - ez)
	local maxZ = math.max( bhz, lz + ez)

	meta.boxOffX  = (minX + maxX) * 0.5
	meta.boxOffY  = (minY + maxY) * 0.5
	meta.boxOffZ  = (minZ + maxZ) * 0.5
	meta.boxSizeX = maxX - minX
	meta.boxSizeY = maxY - minY
	meta.boxSizeZ = maxZ - minZ
	meta.hasResizedLimb = true
end

local function projectOBBCorners(rootPos, rootRight, rootUp, rootLook, offX, offY, offZ, sizeX, sizeY, sizeZ)
	local center = rootPos + rootRight * offX + rootUp * offY + rootLook * offZ
	local hx     = rootRight * (sizeX * 0.5)
	local hy     = rootUp    * (sizeY * 0.5)
	local hz     = rootLook  * (sizeZ * 0.5)

	local any3D   = false
	local inFront = 0
	local minSX, maxSX =  math.huge, -math.huge
	local minSY, maxSY =  math.huge, -math.huge

	for idx = 1, 8 do
		local signs = OBB_CORNER_SIGNS[idx]
		local sx, sy, depth, onScr = projectVec(center + hx * signs[1] + hy * signs[2] + hz * signs[3])
		local isOk = onScr and depth > 0
		scratchCornerX[idx] = sx // 1
		scratchCornerY[idx] = sy // 1
		scratchValid[idx]   = isOk
		if isOk then
			any3D = true
		end
		if depth > 0 then
			inFront = inFront + 1
			if sx < minSX then minSX = sx end
			if sx > maxSX then maxSX = sx end
			if sy < minSY then minSY = sy end
			if sy > maxSY then maxSY = sy end
		end
	end

	local has2D = false
	local bx1, by1, bx2, by2 = 0, 0, 0, 0
	if inFront > 0 then
		bx1 = math.clamp(minSX, -vpX, vpX * 2) // 1
		by1 = math.clamp(minSY, -vpY, vpY * 2) // 1
		bx2 = math.clamp(maxSX, -vpX, vpX * 2) // 1
		by2 = math.clamp(maxSY, -vpY, vpY * 2) // 1
		if bx2 >= 0 and bx1 <= vpX and by2 >= 0 and by1 <= vpY then
			if bx2 < bx1 + 2 then bx2 = bx1 + 2 end
			if by2 < by1 + 2 then by2 = by1 + 2 end
			has2D = true
		end
	end

	return has2D, bx1, by1, bx2, by2, any3D
end

function SIXSEVENESP:IsObstructedThrottled(delta, distSq, model, localChar, meta, frame)
	if self.Config.LOD.OcclusionEnabled == false then
		meta.occluded = false
		return false
	end

	if frame - meta.occludeAt < self._effectiveOccFreq then
		return meta.occluded
	end

	if self._occlusionDoneThisFrame >= self._effectiveMaxOcclusion then
		return meta.occluded
	end

	meta.occludeAt               = frame
	self._occlusionDoneThisFrame = self._occlusionDoneThisFrame + 1

	if distSq < 0.000001 then
		meta.occluded = false
		return false
	end

	local rp = meta.rayParams
	if not rp then
		rp             = RaycastParams.new()
		rp.FilterType  = Enum.RaycastFilterType.Exclude
		rp.IgnoreWater = true
		meta.rayParams = rp
		meta._lastIgnoredLocal = nil
	end

	if meta._lastIgnoredLocal ~= localChar then
		meta._lastIgnoredLocal = localChar
		local ignoreList = meta.ignoreList
		if localChar then
			ignoreList[1] = localChar
			ignoreList[2] = model
		else
			ignoreList[1] = model
			ignoreList[2] = nil
		end
		rp.FilterDescendantsInstances = ignoreList
	end

	local result = Workspace:Raycast(camPos, delta, rp)

	local solid = false
	if result then
		local hit = result.Instance
		if hit then
			local blocked = getLimbBlockedMap()
			if not (blocked and blocked[hit]) then
				solid = hit.Transparency < 0.7
			end
		end
	end

	meta.occluded = solid
	return solid
end

function SIXSEVENESP:_drawOffscreenArrowFast(draw, rootPos, color)
	local cx, cy, dirX, dirY = computeScreenDirection(rootPos)
	if not cx then return end

	local radius = math.clamp(math.min(cx, cy) * RADAR_RADIUS_FACTOR, RADAR_MIN_RADIUS, RADAR_MAX_RADIUS)
	local tipX   = (cx + dirX * radius) // 1
	local tipY   = (cy + dirY * radius) // 1
	local baseX  = cx + dirX * (radius - ARROW_LENGTH)
	local baseY  = cy + dirY * (radius - ARROW_LENGTH)
	local perpX  = -dirY * ARROW_HALF_WIDTH
	local perpY  =  dirX * ARROW_HALF_WIDTH

	local bx  = (baseX + perpX) // 1
	local by  = (baseY + perpY) // 1
	local cx2 = (baseX - perpX) // 1
	local cy2 = (baseY - perpY) // 1

	local pool = self._pool
	local tri  = draw.arrowFill
	if not tri then
		tri = pool:Acquire("Triangle")
		if not tri then return end
		draw.arrowFill = tri
	end
	local outline = draw.arrowOutline
	if not outline then
		outline = pool:Acquire("ArrowOutline")
		draw.arrowOutline = outline
	end
	local pA, pB, pC
	if (outline and (outline.x1 ~= tipX or outline.y1 ~= tipY)) or (tri.x1 ~= tipX or tri.y1 ~= tipY) then
		pA = Vector2.new(tipX, tipY)
	end
	if (outline and (outline.x2 ~= bx or outline.y2 ~= by)) or (tri.x2 ~= bx or tri.y2 ~= by) then
		pB = Vector2.new(bx, by)
	end
	if (outline and (outline.x3 ~= cx2 or outline.y3 ~= cy2)) or (tri.x3 ~= cx2 or tri.y3 ~= cy2) then
		pC = Vector2.new(cx2, cy2)
	end
	if outline then
		setSlotTriangle(outline, tipX, tipY, pA, bx, by, pB, cx2, cy2, pC, nil)
	end
	setSlotTriangle(tri, tipX, tipY, pA, bx, by, pB, cx2, cy2, pC, color)
end

function SIXSEVENESP:_draw2DBoxFast(draw, x1, y1, x2, y2, color)
	local pool      = self._pool
	local boxInline = draw.boxInline
	if not boxInline then
		boxInline = pool:Acquire("BoxInline")
		if not boxInline then return end
		draw.boxInline = boxInline
	end
	local boxOutline = draw.boxOutline
	if not boxOutline then
		boxOutline = pool:Acquire("BoxOutline")
		draw.boxOutline = boxOutline
	end
	local w = x2 - x1
	local h = y2 - y1
	local posVec, sizeVec
	if (boxOutline and (boxOutline.x1 ~= x1 or boxOutline.y1 ~= y1)) or (boxInline.x1 ~= x1 or boxInline.y1 ~= y1) then
		posVec = Vector2.new(x1, y1)
	end
	if (boxOutline and (boxOutline.x2 ~= w or boxOutline.y2 ~= h)) or (boxInline.x2 ~= w or boxInline.y2 ~= h) then
		sizeVec = Vector2.new(w, h)
	end
	if boxOutline then
		setSlotSquare(boxOutline, x1, y1, posVec, w, h, sizeVec, nil)
	end
	setSlotSquare(boxInline, x1, y1, posVec, w, h, sizeVec, color)
end

function SIXSEVENESP:_draw3DBoxFast(draw, cxArr, cyArr, valid, color)
	local pool  = self._pool
	local lines = draw.box3DLines
	if not lines then
		lines = {}
		draw.box3DLines = lines
	end
	local cVec = scratchCornerV
	for i = 1, 8 do
		cVec[i] = false
	end

	local used = 0
	local function pushEdge(iA, iB)
		used = used + 1
		local slot = lines[used]
		if not slot then
			slot = pool:Acquire("Line")
			if not slot then
				used = used - 1
				return
			end
			lines[used] = slot
		end
		setSlotLineCached(slot, cxArr[iA], cyArr[iA], cVec, iA, cxArr[iB], cyArr[iB], iB, color)
	end

	for i = 1, 4 do
		local iNext     = i == 4 and 1 or i + 1
		local iBack     = i + 4
		local iBackNext = iNext + 4

		if valid[i] and valid[iNext] then
			pushEdge(i, iNext)
		end
		if valid[i] and valid[iBack] then
			pushEdge(i, iBack)
		end
		if valid[iBack] and valid[iBackNext] then
			pushEdge(iBack, iBackNext)
		end
	end

	local prevUsed = draw.box3DUsed
	for i = used + 1, prevUsed do
		hideSlot(lines[i])
	end
	draw.box3DUsed = used
end

function SIXSEVENESP:_resolveTracerOriginFrame(tracerOrigin)
	if tracerOrigin == nil or tracerOrigin == "Bottom" then
		local v = self._cachedTracerBottom
		return v.X, v.Y, v
	elseif tracerOrigin == "Center" then
		local v = self._cachedTracerCenter
		return v.X, v.Y, v
	elseif tracerOrigin == "Mouse" then
		local m = UserInputService:GetMouseLocation()
		local mx, my = m.X // 1, m.Y // 1
		return mx, my, Vector2.new(mx, my)
	elseif tracerOrigin == "Top" then
		local v = self._cachedTracerTop
		return v.X, v.Y, v
	elseif type(tracerOrigin) == "function" then
		local p = tracerOrigin()
		if p then
			local px, py = p.X // 1, p.Y // 1
			return px, py, Vector2.new(px, py)
		end
		return nil, nil, nil
	elseif typeof(tracerOrigin) == "Vector2" then
		return tracerOrigin.X // 1, tracerOrigin.Y // 1, tracerOrigin
	end
	return nil, nil, nil
end

function SIXSEVENESP:_drawTracerFast(draw, hasBox, x1, x2, y2, rootPos, ox, oy, oVec, color)
	if not ox then
		hideSlot(draw.tracer)
		return
	end
	local tx, ty
	if hasBox then
		tx = ((x1 + x2) * 0.5) // 1
		ty = y2
	elseif self.Config.TracerOnOffscreen then
		local sx, sy, _, onScreen = projectVec(rootPos)
		if not onScreen and self.Config.UseOffscreenPoint then
			local cx, cy, dirX, dirY = computeScreenDirection(rootPos)
			if cx then
				local sxLim = dirX ~= 0 and math.abs(math.max(1, cx) / dirX) or math.huge
				local syLim = dirY ~= 0 and math.abs(math.max(1, cy) / dirY) or math.huge
				local t = math.min(sxLim, syLim)
				tx = (cx + dirX * t) // 1
				ty = (cy + dirY * t) // 1
			end
		end
		if not tx then
			tx, ty = sx // 1, sy // 1
		end
	else
		hideSlot(draw.tracer)
		return
	end

	local slot = draw.tracer
	if not slot then
		slot = self._pool:Acquire("Line")
		draw.tracer = slot
	end
	if slot then
		setSlotLine(slot, ox, oy, oVec, tx, ty, nil, color)
	end
end

function SIXSEVENESP:_drawSkeletonFast(draw, model, meta, color, frame)
	local parts   = meta.boneParts
	local links   = meta.boneLinks
	local numPart = #parts

	if numPart == 0 then
		if meta.boneRetries < meta.maxBoneRetries and (frame - meta.boneRetryFrame) >= 45 then
			meta.boneRetryFrame = frame
			meta.boneRetries    = meta.boneRetries + 1
			parts, links        = resolveBoneGraphForModel(model, meta.hum, self.Config.SkeletonMaps, self.Config.SkeletonResolver)
			meta.boneParts      = parts
			meta.boneLinks      = links
			meta.boneWorldFrame = -100
			numPart             = #parts
			if numPart > 0 then
				meta.maxBoneRetries = 4
				meta.bonePos        = table.create(numPart)
				meta.boneAlive      = table.create(numPart)
			end
		end
		if numPart == 0 then
			hideSkeleton(draw)
			return
		end
	end

	local bonePos   = meta.bonePos
	local boneAlive = meta.boneAlive
	local stride    = self._boneStride
	local refreshW  = meta.boneWorldFrame < 0 or stride <= 1 or ((frame + meta.stagger) % stride == 0)

	if refreshW then
		meta.boneWorldFrame = frame
		local missingAny    = false
		for i = 1, numPart do
			local p = parts[i]
			if p.Parent ~= nil then
				bonePos[i]   = p.Position
				boneAlive[i] = true
			else
				boneAlive[i] = false
				missingAny   = true
			end
		end

		if missingAny and meta.boneRetries < meta.maxBoneRetries and (frame - meta.boneRetryFrame) >= 30 then
			meta.boneRetryFrame = frame
			meta.boneRetries    = meta.boneRetries + 1
			parts, links        = resolveBoneGraphForModel(model, meta.hum, self.Config.SkeletonMaps, self.Config.SkeletonResolver)
			meta.boneParts      = parts
			meta.boneLinks      = links
			numPart             = #parts
			for i = 1, numPart do
				local p = parts[i]
				if p.Parent ~= nil then
					bonePos[i]   = p.Position
					boneAlive[i] = true
				else
					boneAlive[i] = false
				end
			end
		end
	end

	local sxArr  = scratchBoneSX
	local syArr  = scratchBoneSY
	local okArr  = scratchBoneOK
	local vecArr = scratchBoneVec

	for i = 1, numPart do
		vecArr[i] = false
		if boneAlive[i] then
			local sx, sy, depth, onScr = projectVec(bonePos[i])
			if depth > 0 then
				sxArr[i] = sx // 1
				syArr[i] = sy // 1
				okArr[i] = onScr and 2 or 1
			else
				okArr[i] = 0
			end
		else
			okArr[i] = 0
		end
	end

	local pool  = self._pool
	local lines = draw.skelLines
	if not lines then
		lines = {}
		draw.skelLines = lines
	end
	local used     = 0
	local numLinks = #links
	for i = 1, numLinks, 2 do
		local a  = links[i]
		local b  = links[i + 1]
		local sa = okArr[a]
		local sb = okArr[b]
		if sa > 0 and sb > 0 and (sa == 2 or sb == 2) then
			used = used + 1
			local slot = lines[used]
			if not slot then
				slot = pool:Acquire("Line")
				if not slot then
					used = used - 1
					break
				end
				lines[used] = slot
			end
			setSlotLineCached(slot, sxArr[a], syArr[a], vecArr, a, sxArr[b], syArr[b], b, color)
		end
	end

	local prevUsed = draw.skelUsed
	for i = used + 1, prevUsed do
		hideSlot(lines[i])
	end
	draw.skelUsed = used
end

function SIXSEVENESP:_drawHealthFast(draw, x1, y1, y2, fullColor, emptyColor, meta, frame, model)
	local healthResolver = self.Config.HealthResolver
	local hasResolver    = type(healthResolver) == "function"
	local hum            = meta.hum
	local hasHum         = hum ~= nil and hum.Parent ~= nil
	if not hasResolver and not hasHum then
		hideSlot(draw.healthBg)
		hideSlot(draw.healthFill)
		return
	end

	local wY = y2 - y1
	if wY <= 0 then
		hideSlot(draw.healthBg)
		hideSlot(draw.healthFill)
		return
	end

	local stride = self._boneStride
	local pctInt = meta._healthPctInt
	if pctInt < 0 or stride <= 1 or ((frame + meta.stagger) % stride == 0) then
		local curH, maxH
		if hasResolver then
			local okR, hVal, mVal = pcall(healthResolver, model, meta)
			if okR and type(hVal) == "number" and type(mVal) == "number" and mVal > 0 then
				curH, maxH = hVal, mVal
			end
		end
		if not curH and hasHum then
			curH = hum.Health
			maxH = meta._maxHealth
			if (frame - meta._maxHealthFrame) >= 30 or curH > maxH or maxH <= 0 then
				maxH = hum.MaxHealth
				meta._maxHealth      = maxH
				meta._maxHealthFrame = frame
			end
		end
		if type(curH) ~= "number" or type(maxH) ~= "number" or maxH <= 0 then
			meta._healthPctInt = -1
			hideSlot(draw.healthBg)
			hideSlot(draw.healthFill)
			return
		end
		local pct = math.clamp(curH / maxH, 0, 1)
		pctInt    = (pct * 100 + 0.5) // 1
		if pctInt ~= meta._healthPctInt or meta._lastFullCol ~= fullColor or meta._lastEmptyCol ~= emptyColor then
			meta._healthPctInt = pctInt
			meta._lastFullCol  = fullColor
			meta._lastEmptyCol = emptyColor
			meta._healthColor  = (emptyColor and fullColor and type(emptyColor.Lerp) == "function")
				and emptyColor:Lerp(fullColor, pctInt * 0.01)
				or fullColor
		end
	end

	local xPos = x1 - 5
	local pool = self._pool
	local bg   = draw.healthBg
	if not bg then
		bg = pool:Acquire("HealthBg")
		draw.healthBg = bg
	end
	if bg then
		setSlotLine(bg, xPos, y1 - 1, nil, xPos, y2 + 1, nil, nil)
	end

	if pctInt > 0 then
		local bar = draw.healthFill
		if not bar then
			bar = pool:Acquire("HealthFill")
			draw.healthFill = bar
		end
		if bar then
			local tipY = (y2 - wY * (pctInt * 0.01)) // 1
			setSlotLine(bar, xPos, tipY, nil, xPos, y2, nil, meta._healthColor or fullColor)
		end
	else
		hideSlot(draw.healthFill)
	end
end

function SIXSEVENESP:_drawLabelFast(draw, model, x1, y1, x2, textSize, textColor, meta, frame)
	local slot = draw.label
	if not slot then
		slot = self._pool:Acquire("Text")
		draw.label = slot
	end
	if not slot then return end

	local cx      = ((x1 + x2) * 0.5) // 1
	local anchorY = (y1 - textSize - 3) // 1

	local baseLabel = meta._baseLabel
	if not baseLabel or meta._labelEpoch ~= self._labelEpoch or (frame - meta._labelFrame) >= LABEL_CACHE_FRAMES then
		local resolver = self.Config.TextResolver
		baseLabel        = (resolver and resolver(model, meta)) or model.Name or "?"
		meta._baseLabel  = baseLabel
		meta._labelFrame = frame
		meta._labelEpoch = self._labelEpoch
	end

	setSlotText(slot, baseLabel, cx, anchorY, textSize, textColor)
end

function SIXSEVENESP:_drawDistanceFast(draw, x1, y2, x2, textSize, textColor, distStuds, meta)
	local slot = draw.distLabel
	if not slot then
		slot = self._pool:Acquire("Text")
		draw.distLabel = slot
	end
	if not slot then return end

	local cx      = ((x1 + x2) * 0.5) // 1
	local anchorY = (y2 + 3) // 1

	if meta._fmtDist ~= distStuds or not meta._fmtDistStr then
		meta._fmtDist    = distStuds
		meta._fmtDistStr = string.format("[%dst]", distStuds)
	end

	setSlotText(slot, meta._fmtDistStr, cx, anchorY, textSize, textColor)
end

function SIXSEVENESP:RenderStep(dt)
	local count = self._count
	if count == 0 then
		if self._hadTargets then
			self._hadTargets = false
			self:_hideAllDraws()
		end
		return
	end
	self._hadTargets = true

	local cam = Workspace.CurrentCamera
	if not cam then
		self:_hideAllDraws()
		return
	end

	local camCF = cam.CFrame
	local vp    = cam.ViewportSize
	local fov   = cam.FieldOfView or 70

	if type(dt) == "number" and dt > 0 and dt < 0.5 then
		local ema = self._emaDt
		ema = ema + (dt - ema) * 0.12
		self._emaDt = ema

		if not self._forceNextFrame
			and ema < HIGH_FPS_THRESHOLD_DT
			and camCF == self._lastRenderedCamCF
			and vp == self._lastRenderedVP
			and fov == self._lastRenderedFOV then
			local accum = self._stationaryAccum + dt
			if accum < STATIONARY_MIN_DT then
				self._stationaryAccum = accum
				return
			end
		end
	end

	self._stationaryAccum   = 0
	self._forceNextFrame    = false
	self._lastRenderedCamCF = camCF
	self._lastRenderedVP    = vp
	self._lastRenderedFOV   = fov

	local frame = self._frameCount + 1
	self._frameCount = frame

	self._initDoneThisFrame      = 0
	self._occlusionDoneThisFrame = 0

	local newVpX, newVpY = vp.X, vp.Y
	local fovMode        = cam.FieldOfViewMode
	if newVpX ~= self._cachedVPX or newVpY ~= self._cachedVPY or fov ~= self._cachedFOV or fovMode ~= self._cachedFOVMode then
		self._cachedVPX     = newVpX
		self._cachedVPY     = newVpY
		self._cachedFOV     = fov
		self._cachedFOVMode = fovMode

		self._cachedFocalLen     = util.ComputeFocalLength(newVpX, newVpY, fov, fovMode)
		self._cachedTracerTopX   = (newVpX * 0.5) // 1
		self._cachedTracerBottom = Vector2.new(self._cachedTracerTopX, (newVpY - 10) // 1)
		self._cachedTracerCenter = Vector2.new(self._cachedTracerTopX, (newVpY * 0.5) // 1)
		self._cachedTracerTop    = Vector2.new(self._cachedTracerTopX, 10)
	end

	camPos         = camCF.Position
	camRight       = camCF.RightVector
	camUp          = camCF.UpVector
	camLook        = camCF.LookVector
	vpX, vpY       = newVpX, newVpY
	halfWX, halfHY = newVpX * 0.5, newVpY * 0.5
	focal          = self._cachedFocalLen

	local cfg     = self.Config
	local lod     = cfg.LOD
	local baseOcc = math.max(1, lod.OcclusionFrequency or 4)
	local baseMax = cfg.MaxOcclusionChecksPerFrame or 15
	local emaDt   = self._emaDt

	local worldStride, boneStride
	if emaDt < ULTRA_FPS_THRESHOLD_DT then
		worldStride = 2
		boneStride  = 3
		self._effectiveOccFreq      = baseOcc * 2
		self._effectiveMaxOcclusion = baseMax
	elseif emaDt < FAST_FPS_THRESHOLD_DT then
		worldStride = 1
		boneStride  = 2
		self._effectiveOccFreq      = baseOcc
		self._effectiveMaxOcclusion = baseMax
	elseif emaDt <= PRESSURE_THRESHOLD_DT then
		worldStride = 1
		boneStride  = 1
		self._effectiveOccFreq      = baseOcc
		self._effectiveMaxOcclusion = baseMax
	else
		worldStride = 2
		boneStride  = 2
		self._effectiveOccFreq      = baseOcc * 2
		self._effectiveMaxOcclusion = math.max(4, baseMax // 2)
	end
	self._worldStride = worldStride
	self._boneStride  = boneStride

	local localChar    = self:GetLocalCharacter()
	local filterLocal  = cfg.FilterLocalCharacter
	local autoUntrack  = cfg.AutoUntrackMissing
	local maxInit      = cfg.MaxInitPerFrame
	local canDrawFn    = cfg.CanDraw
	local useOffscreen = cfg.UseOffscreenPoint
	local offTracer    = cfg.TracerOnOffscreen
	local showDist     = cfg.ShowDistance

	local cfgColor     = cfg.Color
	local cfgBox3DCol  = cfg.Box3DColor
	local cfgSkelCol   = cfg.SkeletonColor
	local cfgHealthCol = cfg.HealthColor
	local cfgEmptyCol  = cfg.EmptyColor
	local cfgTextCol   = cfg.TextColor
	local cfgTextSize  = cfg.TextSize
	local tracerOx, tracerOy, tracerOVec = self:_resolveTracerOriginFrame(cfg.TracerOrigin)

	local maxDistSq          = lod.MaxDistance * lod.MaxDistance
	local offscreenMaxDist   = cfg.OffscreenMaxDistance
	local offscreenMaxDistSq = (type(offscreenMaxDist) == "number" and offscreenMaxDist > 0)
		and (offscreenMaxDist * offscreenMaxDist)
		or maxDistSq
	local nearDistSq   = lod.NearDistance * lod.NearDistance
	local mediumDistSq = lod.MediumDistance * lod.MediumDistance
	local flagsTable   = cfg.Flags
	local flagsNear    = flagsTable.Near
	local flagsMed     = flagsTable.Medium
	local flagsFar     = flagsTable.Far

	local toUntrack   = self._toUntrack
	local untrackN    = 0
	local models      = self._models
	local metas       = self._metas
	local playerCache = getPlayerCache()

	for i = 1, count do
		local model = models[i]
		local meta  = metas[i]
		if autoUntrack and (not model or model.Parent == nil) then
			untrackN = untrackN + 1
			toUntrack[untrackN] = model
		elseif filterLocal and model == localChar then
			if meta and meta.draw then
				hideTargetDraw(meta.draw)
			end
		else
			if not meta then
				if self._initDoneThisFrame < maxInit then
					meta = self:GetMeta(model)
					if meta then
						self._initDoneThisFrame = self._initDoneThisFrame + 1
					end
				end
			end

			if meta then
				local draw         = meta.draw
				local refreshWorld = (meta.rootWorldFrame < 0) or worldStride <= 1 or ((frame + meta.stagger) % worldStride == 0)
				local root         = meta.root
				if not root or (refreshWorld and root.Parent == nil) then
					local allowDeep = (frame - meta.noFallbackRootAt) >= 60
					local customRoot = nil
					if type(cfg.RootResolver) == "function" then
						local okR, r = pcall(cfg.RootResolver, model)
						if okR and typeof(r) == "Instance" and r:IsA("BasePart") and r.Parent ~= nil then
							customRoot = r
						end
					end
					root = customRoot or resolveCharacterRoot(model, allowDeep)
					if not root and allowDeep then
						meta.noFallbackRootAt = frame
					end
					meta.root           = root
					meta.rootWorldFrame = -100
					refreshWorld        = true
				end

				local rendered = false
				if root and (not canDrawFn or canDrawFn(model) ~= false) then
					local rootCF = meta.rootCF
					if refreshWorld or not rootCF then
						rootCF         = root.CFrame
						meta.rootCF    = rootCF
						meta.rootPos   = rootCF.Position
						meta.rootRight = rootCF.RightVector
						meta.rootUp    = rootCF.UpVector
						meta.rootLook  = rootCF.LookVector
						meta.rootWorldFrame = frame
						updateUnionOBB(meta, model, meta.rootPos, meta.rootRight, meta.rootUp, meta.rootLook, playerCache, cfg.LimbBoundsResolver)
					end

					local rootPos = meta.rootPos
					local delta   = rootPos - camPos
					local distSq  = vector.dot(delta, delta)

					if distSq <= maxDistSq then
						local flags
						if distSq <= nearDistSq then
							flags = flagsNear
						elseif distSq <= mediumDistSq then
							flags = flagsMed
						else
							flags = flagsFar
						end

						if flags.Health and (not meta.hum or meta.hum.Parent == nil) then
							if frame - meta.humCheckFrame >= 45 then
								meta.humCheckFrame = frame
								meta.hum           = model:FindFirstChildOfClass("Humanoid")
							end
						end

						local _, _, rootDepth, rootOnScreen = projectVec(rootPos)
						local potentiallyOnScreen = (rootOnScreen and rootDepth > 0) or flags.Box3D or meta.hasResizedLimb

						local obstructed = false
						if potentiallyOnScreen then
							obstructed = self:IsObstructedThrottled(delta, distSq, model, localChar, meta, frame)
						end

						local allowOffscreen = useOffscreen and distSq <= offscreenMaxDistSq
						if not obstructed and (potentiallyOnScreen or allowOffscreen or (flags.Tracer and offTracer)) then
							rendered     = true
							draw.visible = true

							local drew2DBox = false
							local drew3DBox = false
							local hasBox, bx1, by1, bx2, by2

							if meta.hasResizedLimb then
								local any3D
								hasBox, bx1, by1, bx2, by2, any3D = projectOBBCorners(
									rootPos, meta.rootRight, meta.rootUp, meta.rootLook,
									meta.boxOffX, meta.boxOffY, meta.boxOffZ,
									meta.boxSizeX, meta.boxSizeY, meta.boxSizeZ
								)
								if flags.Box and hasBox then
									self:_draw2DBoxFast(draw, bx1, by1, bx2, by2, cfgColor)
									drew2DBox = true
								end
								if flags.Box3D and any3D then
									self:_draw3DBoxFast(draw, scratchCornerX, scratchCornerY, scratchValid, cfgBox3DCol)
									drew3DBox = true
								end
							else
								local bboxSize = meta.staticBBoxSize or DEFAULT_RIG_BBOX_SIZE
								hasBox, bx1, by1, bx2, by2 = compute2DBoxBounds(bboxSize, rootPos, meta.rootUp, rootDepth, rootOnScreen)
								if flags.Box and hasBox then
									self:_draw2DBoxFast(draw, bx1, by1, bx2, by2, cfgColor)
									drew2DBox = true
								end
								if flags.Box3D then
									local cxArr, cyArr, valid = compute3DBoxScalarCorners(rootPos, meta.rootRight, meta.rootUp, meta.rootLook, bboxSize)
									if cxArr then
										self:_draw3DBoxFast(draw, cxArr, cyArr, valid, cfgBox3DCol)
										drew3DBox = true
									end
								end
							end

							if not drew2DBox then hide2DBox(draw) end
							if not drew3DBox then hide3DBox(draw) end

							if flags.Tracer then
								self:_drawTracerFast(draw, hasBox, bx1, bx2, by2, rootPos, tracerOx, tracerOy, tracerOVec, cfgColor)
							else
								hideSlot(draw.tracer)
							end

							if not hasBox then
								hideSkeleton(draw)
								hideSlot(draw.healthBg)
								hideSlot(draw.healthFill)
								hideSlot(draw.label)
								hideSlot(draw.distLabel)
								if allowOffscreen then
									self:_drawOffscreenArrowFast(draw, rootPos, cfgColor)
								else
									hideArrow(draw)
								end
							else
								hideArrow(draw)
								if flags.Skeleton then
									self:_drawSkeletonFast(draw, model, meta, cfgSkelCol, frame)
								else
									hideSkeleton(draw)
								end

								if flags.Health then
									self:_drawHealthFast(draw, bx1, by1, by2, cfgHealthCol, cfgEmptyCol, meta, frame, model)
								else
									hideSlot(draw.healthBg)
									hideSlot(draw.healthFill)
								end

								if flags.Label then
									self:_drawLabelFast(draw, model, bx1, by1, bx2, cfgTextSize, cfgTextCol, meta, frame)
								else
									hideSlot(draw.label)
								end

								if showDist then
									local distStuds = (math.sqrt(distSq) + 0.5) // 1
									self:_drawDistanceFast(draw, bx1, by2, bx2, cfgTextSize, cfgTextCol, distStuds, meta)
								else
									hideSlot(draw.distLabel)
								end
							end
						end
					end
				end

				if not rendered then
					hideTargetDraw(draw)
				end
			end
		end
	end

	if untrackN > 0 then
		for i = 1, untrackN do
			self:Untrack(toUntrack[i])
		end
		table.clear(toUntrack)
	end
end

function SIXSEVENESP:Start()
	if self._destroyed or self._running then return end
	self._running         = true
	self._forceNextFrame  = true
	self._stationaryAccum = 0

	local renderSignal = RunService.PreRender or RunService.RenderStepped
	self._connections.Render = renderSignal:Connect(function(dt)
		if self.Enabled and not self._destroyed then
			self:RenderStep(dt)
		end
	end)
end

function SIXSEVENESP:Stop()
	if not self._running then
		self:_hideAllDraws()
		return
	end
	self._running = false
	for _, conn in self._connections do
		if conn and conn.Connected then
			conn:Disconnect()
		end
	end
	table.clear(self._connections)
	self:_hideAllDraws()
end

function SIXSEVENESP:Destroy()
	if self._destroyed then return end
	self:Stop()
	self._destroyed = true
	self:ClearCharacters()
	self._pool:Destroy()
end

-- Connections / Init
if not localPlayer then
	local conn
	conn = Players:GetPropertyChangedSignal("LocalPlayer"):Connect(function()
		localPlayer = Players.LocalPlayer
		if localPlayer and conn then
			conn:Disconnect()
			conn = nil
		end
	end)
end

return setmetatable(SIXSEVENESP, {
	__call = function(_, config)
		return SIXSEVENESP.new(config)
	end,
})
end function __DARKLUA_BUNDLE_MODULES.d():typeof(__modImpl())local v=__DARKLUA_BUNDLE_MODULES.cache.d if not v then v={c=__modImpl()}__DARKLUA_BUNDLE_MODULES.cache.d=v end return v.c end end do local function __modImpl()
local cloneref         = type(cloneref) == "function" and cloneref or function(obj) return obj end
local gethui           = type(gethui) == "function" and gethui or nil
local compareinstances = type(compareinstances) == "function" and compareinstances or nil
local util             = __DARKLUA_BUNDLE_MODULES.a()

-- Services
local CoreGui   = cloneref(game:GetService("CoreGui"))
local Players   = cloneref(game:GetService("Players"))
local Workspace = cloneref(game:GetService("Workspace"))

-- Modules
local Chams = {}

-- Constants / Config
local MAX_ACTIVE_HIGHLIGHTS = 240
local MAX_POOL_SIZE         = 64
local BUDGET_POLL_INTERVAL  = 0.15
local BUDGET_MIN_STEP_DT    = 0.08
local SCREEN_MARGIN_FRAC    = 0.15

local DEFAULT_KEYS = { "FillColor", "OutlineColor", "FillTransparency", "OutlineTransparency" }

local KNOWN_HIGHLIGHT_PROPS = {
	FillColor           = true,
	OutlineColor        = true,
	FillTransparency    = true,
	OutlineTransparency = true,
	DepthMode           = true,
	Enabled             = true,
	Adornee             = true,
}

Chams.VERSION               = "2.5.0"
Chams.MAX_ACTIVE_HIGHLIGHTS = MAX_ACTIVE_HIGHLIGHTS
Chams.Defaults              = {
	FillColor           = Color3.fromRGB(255, 255, 0),
	OutlineColor        = Color3.new(1, 1, 1),
	FillTransparency    = 0.5,
	OutlineTransparency = 0.5,
}

-- State
local cachedContainer      = nil
local activeHighlights     = {}
local entryList            = {}
local entryCount           = 0
local inBudgetList         = {}
local inBudgetCount        = 0
local highlightShadow      = setmetatable({}, { __mode = "ks" })
local orderCounter         = 0
local totalWantedCount     = 0
local activeHighlightCount = 0
local budgetTickerToken    = nil
local externalTicker       = false
local externalWakeFn       = nil
local lastBudgetStepClock  = -1
local originProvider       = nil

local scratchTopDatas      = {}
local scratchTopDists      = {}
local scratchTopTiers      = {}
local scratchRelease       = {}
local scratchRemoveTargets = {}
local highlightPool        = {}
local poolCount            = 0

-- Helper Functions
local function getOrCreatePlayerGuiContainer()
	local lp = Players.LocalPlayer
	local pg = lp and lp:FindFirstChildOfClass("PlayerGui")
	if not pg then return nil end
	local sg = pg:FindFirstChild("_ChamsContainer")
	if sg and sg:IsA("ScreenGui") then
		sg.ResetOnSpawn = false
		return sg
	end
	local ok, created = pcall(function()
		local gui = Instance.new("ScreenGui")
		gui.Name = "_ChamsContainer"
		gui.ResetOnSpawn = false
		gui.IgnoreGuiInset = true
		gui.Parent = pg
		return gui
	end)
	if ok and created and created.Parent == pg then
		return created
	end
	return pg
end

local function getHighlightContainer()
	if cachedContainer then
		if cachedContainer == CoreGui or cachedContainer.Parent ~= nil then
			return cachedContainer
		end
	end
	if gethui then
		local ok, hui = pcall(gethui)
		if ok and typeof(hui) == "Instance" then
			cachedContainer = hui
			return hui
		end
	end
	cachedContainer = CoreGui
	return CoreGui
end

local function sameInstance(a, b)
	if a == b then return true end
	if a == nil or b == nil then return false end
	if compareinstances then
		local ok, eq = pcall(compareinstances, a, b)
		if ok then return eq == true end
	end
	return false
end

local function didParentTo(highlight, container)
	local p = highlight.Parent
	if p == nil then return false end
	if sameInstance(p, container) then return true end
	if not compareinstances and p.ClassName == container.ClassName and p.Name == container.Name then
		return true
	end
	return false
end

local function parentHighlightSafe(highlight)
	local container = getHighlightContainer()
	local ok = pcall(function()
		highlight.Parent = container
	end)
	if ok and didParentTo(highlight, container) then
		return true
	end
	if not sameInstance(container, CoreGui) then
		local okCore = pcall(function()
			highlight.Parent = CoreGui
		end)
		if okCore and didParentTo(highlight, CoreGui) then
			cachedContainer = CoreGui
			return true
		end
	end
	local pgContainer = getOrCreatePlayerGuiContainer()
	if pgContainer then
		local okPg = pcall(function()
			highlight.Parent = pgContainer
		end)
		if okPg and didParentTo(highlight, pgContainer) then
			return true
		end
	end
	return false
end

local function rawSetHighlightProp(highlight, prop, value)
	if highlight[prop] ~= value then
		highlight[prop] = value
	end
end

local function setHighlightPropCached(highlight, shadow, prop, value)
	if shadow[prop] == value then return end
	if KNOWN_HIGHLIGHT_PROPS[prop] then
		highlight[prop] = value
		shadow[prop]    = value
	else
		local ok = pcall(rawSetHighlightProp, highlight, prop, value)
		if ok then
			shadow[prop] = value
		end
	end
end

local function applyMergedProperties(highlight, properties)
	local shadow = highlightShadow[highlight]
	if not shadow then
		shadow = {}
		highlightShadow[highlight] = shadow
	end

	local defs = Chams.Defaults
	for i = 1, 4 do
		local prop = DEFAULT_KEYS[i]
		local val  = (properties and properties[prop] ~= nil) and properties[prop] or defs[prop]
		setHighlightPropCached(highlight, shadow, prop, val)
	end

	if type(properties) == "table" then
		for prop, val in properties do
			if defs[prop] == nil then
				setHighlightPropCached(highlight, shadow, prop, val)
			end
		end
	end
end

local function applyPartialProperties(highlight, properties)
	if type(properties) ~= "table" then
		return
	end
	local shadow = highlightShadow[highlight]
	if not shadow then
		shadow = {}
		highlightShadow[highlight] = shadow
	end
	for prop, value in properties do
		setHighlightPropCached(highlight, shadow, prop, value)
	end
end

local function nextOrder()
	orderCounter = orderCounter + 1
	return orderCounter
end

local function parkHighlightRaw(hl)
	hl.Enabled = false
	hl.Adornee = nil
	hl.Parent  = nil
end

local function destroyHighlightRaw(hl)
	hl.Enabled = false
	hl.Adornee = nil
	hl.Parent  = nil
	hl:Destroy()
end

local function drainHighlightPool()
	for i = poolCount, 1, -1 do
		local hl = highlightPool[i]
		highlightPool[i] = nil
		if hl then
			highlightShadow[hl] = nil
			pcall(destroyHighlightRaw, hl)
		end
	end
	poolCount = 0
end

local function acquireHighlight(character, properties)
	local highlight = nil
	local shadow    = nil

	while poolCount > 0 do
		local candidate = highlightPool[poolCount]
		highlightPool[poolCount] = nil
		poolCount = poolCount - 1
		if candidate then
			local ok = pcall(function()
				candidate.Enabled = false
				candidate.Adornee = nil
			end)
			if ok and parentHighlightSafe(candidate) then
				highlight = candidate
				shadow    = highlightShadow[highlight]
				if not shadow then
					shadow = {}
					highlightShadow[highlight] = shadow
				end
				shadow.Enabled = false
				shadow.Adornee = nil
				break
			else
				highlightShadow[candidate] = nil
				pcall(destroyHighlightRaw, candidate)
			end
		end
	end

	if not highlight then
		highlight = Instance.new("Highlight")
		highlight.Enabled = false
		highlight.Adornee = nil
		shadow = { Enabled = false, Adornee = nil }
		highlightShadow[highlight] = shadow
		if not parentHighlightSafe(highlight) then
			highlightShadow[highlight] = nil
			pcall(destroyHighlightRaw, highlight)
			return nil
		end
	end

	setHighlightPropCached(highlight, shadow, "Adornee", character)
	applyMergedProperties(highlight, properties)
	setHighlightPropCached(highlight, shadow, "Enabled", true)

	activeHighlightCount = activeHighlightCount + 1
	return highlight
end

local function releaseHighlight(highlight)
	if not highlight then return end
	if activeHighlightCount > 0 then
		activeHighlightCount = activeHighlightCount - 1
	end
	if poolCount < MAX_POOL_SIZE then
		local ok = pcall(parkHighlightRaw, highlight)
		if ok then
			local shadow = highlightShadow[highlight]
			if shadow then
				shadow.Enabled = false
				shadow.Adornee = nil
			end
			poolCount = poolCount + 1
			highlightPool[poolCount] = highlight
			return
		end
	end
	highlightShadow[highlight] = nil
	pcall(destroyHighlightRaw, highlight)
end

local function getBestSource(sources)
	local best    = nil
	local bestKey = nil
	for key, source in sources do
		if not best
			or source.priority > best.priority
			or (source.priority == best.priority and source.order > best.order) then
			best    = source
			bestKey = key
		end
	end
	return best, bestKey
end

local function resolveModelRootPos(model, data)
	local root = data.cachedRoot
	if root and root.Parent ~= nil and (root.Parent == model or root:IsDescendantOf(model)) then
		return root.Position
	end
	root = util.ResolveCharacterRoot(model, false)
	if root then
		data.cachedRoot = root
		return root.Position
	end
	data.cachedRoot = nil
	local cf = model:GetPivot()
	return cf and cf.Position or nil
end

local function addEntryToList(data)
	if data._idx then return end
	entryCount = entryCount + 1
	entryList[entryCount] = data
	data._idx = entryCount
end

local function removeEntryFromList(data)
	local idx = data._idx
	if not idx then return end
	data._idx = nil
	if idx ~= entryCount then
		local moved = entryList[entryCount]
		entryList[idx] = moved
		moved._idx     = idx
	end
	entryList[entryCount] = nil
	entryCount = entryCount - 1
end

local function setInBudget(data, flag)
	if flag then
		if not data.inBudget then
			data.inBudget = true
			inBudgetCount = inBudgetCount + 1
			inBudgetList[inBudgetCount] = data
			data._budgetIdx = inBudgetCount
		end
	else
		if data.inBudget then
			data.inBudget = false
			local bIdx = data._budgetIdx
			if bIdx then
				data._budgetIdx = nil
				if bIdx ~= inBudgetCount then
					local moved = inBudgetList[inBudgetCount]
					inBudgetList[bIdx] = moved
					moved._budgetIdx   = bIdx
				end
				inBudgetList[inBudgetCount] = nil
				inBudgetCount = inBudgetCount - 1
			end
		end
	end
end

local function disconnectDataAuxConns(data)
	local hlConn = data.hlConn
	if hlConn then
		data.hlConn = nil
		if hlConn.Connected then
			hlConn:Disconnect()
		end
	end
	local partConn = data.partConn
	if partConn then
		data.partConn = nil
		if partConn.Connected then
			partConn:Disconnect()
		end
	end
end

local function syncCharacterHighlightInstance(character, data)
	local best = data.bestSource
	if not best or not data.inBudget or character.Parent == nil or not character:IsDescendantOf(Workspace) then
		disconnectDataAuxConns(data)
		if data.highlight then
			local oldHl = data.highlight
			data.highlight     = nil
			data.appliedSource = nil
			releaseHighlight(oldHl)
		end
		return
	end

	local hl = data.highlight
	if not hl or hl.Parent == nil then
		disconnectDataAuxConns(data)
		if hl then
			highlightShadow[hl] = nil
			if activeHighlightCount > 0 then
				activeHighlightCount = activeHighlightCount - 1
			end
			data.highlight = nil
			pcall(destroyHighlightRaw, hl)
		end
		if activeHighlightCount >= MAX_ACTIVE_HIGHLIGHTS then
			setInBudget(data, false)
			return
		end
		local newHl = acquireHighlight(character, best.props)
		data.highlight     = newHl
		data.appliedSource = newHl and best or nil
		if newHl then
			data.hlConn = newHl.AncestryChanged:Connect(function()
				if data.highlight == newHl and newHl.Parent == nil then
					task.defer(function()
						if activeHighlights[character] == data and data.highlight == newHl and newHl.Parent == nil then
							syncCharacterHighlightInstance(character, data)
						end
					end)
				end
			end)
			if not character:FindFirstChildWhichIsA("BasePart", true) then
				data.partConn = character.DescendantAdded:Connect(function(desc)
					if desc:IsA("BasePart") then
						local pc = data.partConn
						if pc then
							data.partConn = nil
							if pc.Connected then pc:Disconnect() end
						end
						if activeHighlights[character] == data and data.highlight == newHl and newHl.Parent ~= nil then
							local shadow = highlightShadow[newHl]
							pcall(function()
								newHl.Adornee = nil
								newHl.Adornee = character
							end)
							if shadow then
								shadow.Adornee = character
							end
						end
					end
				end)
			end
		end
	else
		local shadow = highlightShadow[hl]
		if not shadow then
			shadow = {}
			highlightShadow[hl] = shadow
		end
		setHighlightPropCached(hl, shadow, "Adornee", character)
		if data.appliedSource ~= best then
			applyMergedProperties(hl, best.props)
			data.appliedSource = best
		end
		setHighlightPropCached(hl, shadow, "Enabled", true)
	end
end

local function stopBudgetTicker()
	budgetTickerToken = nil
end

local function ensureBudgetTicker()
	if externalTicker then
		if externalWakeFn then
			externalWakeFn()
		end
		return
	end
	if budgetTickerToken then return end
	local token = {}
	budgetTickerToken = token
	task.spawn(function()
		while budgetTickerToken == token and totalWantedCount > MAX_ACTIVE_HIGHLIGHTS do
			task.wait(BUDGET_POLL_INTERVAL)
			if budgetTickerToken ~= token or totalWantedCount <= MAX_ACTIVE_HIGHLIGHTS then
				break
			end
			Chams.StepBudget(nil, false)
		end
		if budgetTickerToken == token then
			budgetTickerToken = nil
		end
	end)
end

local function promoteAllWithinCap()
	stopBudgetTicker()
	for i = 1, entryCount do
		local data = entryList[i]
		if data.wanted and not data.inBudget then
			setInBudget(data, true)
			syncCharacterHighlightInstance(data.character, data)
		end
	end
end

local function recomputeVisibility(character)
	local data = activeHighlights[character]
	if not data then return end

	local best, bestKey
	if data.sourceCount == 1 then
		local s = data.singleSource
		if s then
			best    = s
			bestKey = data.singleKey
		end
	else
		best, bestKey = getBestSource(data.sources)
	end

	local wasWanted   = data.wanted
	local wasInBudget = data.inBudget
	local nowWanted   = best ~= nil

	data.bestSource = best
	data.bestKey    = bestKey
	data.wanted     = nowWanted

	if not wasWanted and nowWanted then
		totalWantedCount = totalWantedCount + 1
		if totalWantedCount <= MAX_ACTIVE_HIGHLIGHTS and activeHighlightCount < MAX_ACTIVE_HIGHLIGHTS then
			setInBudget(data, true)
		else
			setInBudget(data, false)
			ensureBudgetTicker()
		end
	elseif wasWanted and not nowWanted then
		if totalWantedCount > 0 then
			totalWantedCount = totalWantedCount - 1
		end
		setInBudget(data, false)
	end

	syncCharacterHighlightInstance(character, data)

	if wasWanted and not nowWanted then
		if totalWantedCount <= MAX_ACTIVE_HIGHLIGHTS then
			promoteAllWithinCap()
		elseif wasInBudget then
			Chams.StepBudget(nil, false)
		end
	elseif not wasWanted and nowWanted and totalWantedCount > MAX_ACTIVE_HIGHLIGHTS then
		Chams.StepBudget(nil, false)
	end
end

local function watchCharacter(character, skipWatch)
	local conns = {}
	if character.Destroying then
		conns[#conns + 1] = character.Destroying:Connect(function()
			Chams.RemoveAllHighlights(character)
		end)
	end
	if not skipWatch then
		conns[#conns + 1] = character.AncestryChanged:Connect(function()
			if not character.Parent or not character:IsDescendantOf(Workspace) then
				Chams.RemoveAllHighlights(character)
			end
		end)
	else
		conns[#conns + 1] = character.AncestryChanged:Connect(function()
			local data = activeHighlights[character]
			if data then
				syncCharacterHighlightInstance(character, data)
			end
		end)
	end
	return conns
end

local function teardownEntry(character, data, deferBudget)
	local wasInBudget = data.inBudget
	if data.wanted and totalWantedCount > 0 then
		totalWantedCount = totalWantedCount - 1
	end
	setInBudget(data, false)
	disconnectDataAuxConns(data)
	if data.highlight then
		local oldHl = data.highlight
		data.highlight = nil
		releaseHighlight(oldHl)
	end
	table.clear(data.sources)
	data.sourceCount  = 0
	data.singleSource = nil
	data.singleKey    = nil
	util.DisconnectList(data.connections)
	removeEntryFromList(data)
	activeHighlights[character] = nil

	if not deferBudget then
		if totalWantedCount <= MAX_ACTIVE_HIGHLIGHTS then
			promoteAllWithinCap()
		elseif wasInBudget then
			Chams.StepBudget(nil, false)
		end
	end
	return wasInBudget
end

local function removeHighlightInternal(character, sourceKey, deferBudget)
	local data = activeHighlights[character]
	if not data then return false, false end

	local source = data.sources[sourceKey]
	if not source then return false, false end

	data.sources[sourceKey] = nil
	if data.appliedSource == source then
		data.appliedSource = nil
	end

	local sc = data.sourceCount - 1
	data.sourceCount = sc
	if sc <= 0 then
		local wasInBudget = teardownEntry(character, data, deferBudget)
		return true, wasInBudget
	end

	if sc == 1 then
		local k, s = next(data.sources)
		data.singleKey    = k
		data.singleSource = s
	end
	recomputeVisibility(character)
	return true, false
end

-- Core Logic
function Chams.SetOriginProvider(fn)
	originProvider = type(fn) == "function" and fn or nil
end

function Chams.StepBudget(originPos, force)
	if totalWantedCount <= MAX_ACTIVE_HIGHLIGHTS then
		promoteAllWithinCap()
		return
	end

	local now = os.clock()
	if not force and (now - lastBudgetStepClock) < BUDGET_MIN_STEP_DT then
		return
	end
	lastBudgetStepClock = now

	local cam = Workspace.CurrentCamera

	if not originPos and originProvider then
		local ok, provided = pcall(originProvider)
		if ok and typeof(provided) == "Vector3" then
			originPos = provided
		end
	end
	if not originPos then
		originPos = cam and cam.CFrame.Position or nil
	end
	if not originPos then return end

	local camPos, camRight, camUp, camLook
	local halfWX, halfHY, focal, minSX, maxSX, minSY, maxSY
	if cam then
		local camCF = cam.CFrame
		camPos   = camCF.Position
		camRight = camCF.RightVector
		camUp    = camCF.UpVector
		camLook  = camCF.LookVector
		local vp      = cam.ViewportSize
		local vpX     = vp.X
		local vpY     = vp.Y
		halfWX        = vpX * 0.5
		halfHY        = vpY * 0.5
		focal        = util.ComputeFocalLength(vpX, vpY, cam.FieldOfView, cam.FieldOfViewMode)
		local marginX = vpX * SCREEN_MARGIN_FRAC
		local marginY = vpY * SCREEN_MARGIN_FRAC
		minSX, maxSX = -marginX, vpX + marginX
		minSY, maxSY = -marginY, vpY + marginY
	end

	local topDatas = scratchTopDatas
	local topDists = scratchTopDists
	local topTiers = scratchTopTiers
	local topCount = 0
	local maxIdx   = 1
	local maxTier  = -1
	local maxDist  = -1

	for i = 1, entryCount do
		local data      = entryList[i]
		local character = data.character
		if data.wanted and character.Parent ~= nil and character:IsDescendantOf(Workspace) then
			local pos = resolveModelRootPos(character, data)
			local dSq, tier
			if pos then
				local d = pos - originPos
				dSq = vector.dot(d, d)
				if cam then
					local cd    = pos - camPos
					local depth = vector.dot(cd, camLook)
					if depth > 0 then
						local scale = focal / depth
						local sx    = halfWX + vector.dot(cd, camRight) * scale
						local sy    = halfHY - vector.dot(cd, camUp) * scale
						tier = (sx >= minSX and sx <= maxSX and sy >= minSY and sy <= maxSY) and 0 or 1
					else
						tier = 1
					end
				else
					tier = 0
				end
			else
				dSq  = math.huge
				tier = 1
			end

			if topCount < MAX_ACTIVE_HIGHLIGHTS then
				topCount = topCount + 1
				topDatas[topCount] = data
				topDists[topCount] = dSq
				topTiers[topCount] = tier
				if tier > maxTier or (tier == maxTier and dSq > maxDist) then
					maxTier = tier
					maxDist = dSq
					maxIdx  = topCount
				end
			elseif tier < maxTier or (tier == maxTier and dSq < maxDist) then
				topDatas[maxIdx] = data
				topDists[maxIdx] = dSq
				topTiers[maxIdx] = tier
				maxTier = topTiers[1]
				maxDist = topDists[1]
				maxIdx  = 1
				for j = 2, MAX_ACTIVE_HIGHLIGHTS do
					local tj = topTiers[j]
					local dj = topDists[j]
					if tj > maxTier or (tj == maxTier and dj > maxDist) then
						maxTier = tj
						maxDist = dj
						maxIdx  = j
					end
				end
			end
		end
	end

	for i = 1, topCount do
		topDatas[i]._markKeep = true
	end

	local relCount = 0
	for i = inBudgetCount, 1, -1 do
		local data = inBudgetList[i]
		if not data._markKeep then
			setInBudget(data, false)
			if data.highlight then
				relCount = relCount + 1
				scratchRelease[relCount] = data
			end
		end
	end

	for i = 1, relCount do
		local d = scratchRelease[i]
		scratchRelease[i] = nil
		disconnectDataAuxConns(d)
		if d.highlight then
			local oldHl = d.highlight
			d.highlight     = nil
			d.appliedSource = nil
			releaseHighlight(oldHl)
		end
	end

	for i = 1, topCount do
		local d = topDatas[i]
		topDatas[i] = nil
		topDists[i] = nil
		topTiers[i] = nil
		d._markKeep = nil
		if d.wanted then
			if not (d.inBudget and d.highlight and d.highlight.Parent ~= nil and d.appliedSource == d.bestSource) then
				setInBudget(d, true)
				syncCharacterHighlightInstance(d.character, d)
			end
		end
	end
end

function Chams.AddHighlight(character, sourceKey, properties, priority, skipWatch, rootHint)
	if typeof(character) ~= "Instance" or not character:IsA("Model") or character == Workspace then
		return nil
	end
	if type(sourceKey) ~= "string" then
		return nil
	end
	if not skipWatch and (not character.Parent or not character:IsDescendantOf(Workspace)) then
		return nil
	end

	local validHint = typeof(rootHint) == "Instance" and rootHint:IsA("BasePart") and rootHint.Parent ~= nil and rootHint or nil

	local data = activeHighlights[character]
	if not data then
		data = {
			character     = character,
			sources       = {},
			sourceCount   = 0,
			singleSource  = nil,
			singleKey     = nil,
			connections   = watchCharacter(character, skipWatch),
			watchFull     = not skipWatch,
			bestSource    = nil,
			bestKey       = nil,
			appliedSource = nil,
			highlight     = nil,
			wanted        = false,
			inBudget      = false,
			cachedRoot    = validHint,
			_idx          = nil,
			_budgetIdx    = nil,
		}
		activeHighlights[character] = data
		addEntryToList(data)
	else
		if validHint and not (data.cachedRoot and data.cachedRoot.Parent ~= nil) then
			data.cachedRoot = validHint
		end
		if not skipWatch and not data.watchFull then
			util.DisconnectList(data.connections)
			data.connections = watchCharacter(character, false)
			data.watchFull   = true
		end
	end

	local existing = data.sources[sourceKey]
	if existing then
		existing.order = nextOrder()
		if priority ~= nil then
			existing.priority = priority
		end
		if type(properties) == "table" then
			local dst = existing.props
			for k, v in properties do
				dst[k] = v
			end
			if data.appliedSource == existing and data.highlight and data.highlight.Parent ~= nil then
				applyPartialProperties(data.highlight, properties)
			end
		end
	else
		local newSrc = {
			props    = type(properties) == "table" and table.clone(properties) or {},
			priority = priority or 0,
			order    = nextOrder(),
		}
		data.sources[sourceKey] = newSrc
		local sc = data.sourceCount + 1
		data.sourceCount = sc
		if sc == 1 then
			data.singleSource = newSrc
			data.singleKey    = sourceKey
		else
			data.singleSource = nil
			data.singleKey    = nil
		end
	end

	recomputeVisibility(character)
	return data.highlight
end

function Chams.RemoveHighlight(character, sourceKey)
	if type(sourceKey) ~= "string" then
		return
	end
	removeHighlightInternal(character, sourceKey, false)
end

function Chams.RemoveAllHighlights(character)
	local data = activeHighlights[character]
	if not data then return end
	teardownEntry(character, data, false)
end

function Chams.IsHighlighted(character, sourceKey)
	local data = activeHighlights[character]
	if not data then return false end
	if sourceKey == nil then
		return next(data.sources) ~= nil
	end
	return data.sources[sourceKey] ~= nil
end

function Chams.UpdateHighlight(character, sourceKey, properties)
	local data = activeHighlights[character]
	if not data then return false end
	local source = data.sources[sourceKey]
	if not source then return false end
	if type(properties) == "table" then
		local dst = source.props
		for k, v in properties do
			dst[k] = v
		end
		if data.bestSource == source then
			if data.highlight and data.highlight.Parent ~= nil then
				applyPartialProperties(data.highlight, properties)
			elseif data.inBudget and character.Parent ~= nil and character:IsDescendantOf(Workspace) then
				syncCharacterHighlightInstance(character, data)
			end
		end
	end
	return true
end

function Chams.UpdateSource(sourceKey, properties)
	if type(sourceKey) ~= "string" or type(properties) ~= "table" then return 0 end
	local count = 0
	for i = 1, entryCount do
		local data   = entryList[i]
		local source = data.sources[sourceKey]
		if source then
			local dst = source.props
			for k, v in properties do
				dst[k] = v
			end
			if data.bestSource == source then
				if data.highlight and data.highlight.Parent ~= nil then
					applyPartialProperties(data.highlight, properties)
				elseif data.inBudget and data.character.Parent ~= nil and data.character:IsDescendantOf(Workspace) then
					syncCharacterHighlightInstance(data.character, data)
				end
			end
			count = count + 1
		end
	end
	return count
end

function Chams.RemoveSource(sourceKey)
	if type(sourceKey) ~= "string" then return 0 end
	local targets = scratchRemoveTargets
	local count   = 0
	for i = 1, entryCount do
		local data = entryList[i]
		if data.sources[sourceKey] then
			count = count + 1
			targets[count] = data.character
		end
	end
	if count == 0 then return 0 end

	local anyInBudget = false
	for i = 1, count do
		local ch = targets[i]
		targets[i] = nil
		local _, wasInBudget = removeHighlightInternal(ch, sourceKey, true)
		if wasInBudget then
			anyInBudget = true
		end
	end

	if totalWantedCount <= MAX_ACTIVE_HIGHLIGHTS then
		promoteAllWithinCap()
	elseif anyInBudget then
		Chams.StepBudget(nil, false)
	end
	return count
end

function Chams.ClearAllHighlights()
	stopBudgetTicker()
	for i = 1, entryCount do
		local data = entryList[i]
		data._idx       = nil
		data._budgetIdx = nil
		data.inBudget   = false
		disconnectDataAuxConns(data)
		if data.highlight then
			local oldHl = data.highlight
			data.highlight = nil
			releaseHighlight(oldHl)
		end
		table.clear(data.sources)
		util.DisconnectList(data.connections)
	end
	table.clear(entryList)
	table.clear(inBudgetList)
	table.clear(activeHighlights)
	entryCount           = 0
	inBudgetCount        = 0
	totalWantedCount     = 0
	activeHighlightCount = 0
end

function Chams.SetExternalTicker(enabled, wakeFn)
	externalTicker = enabled == true
	externalWakeFn = type(wakeFn) == "function" and wakeFn or nil
	if externalTicker then
		stopBudgetTicker()
		if totalWantedCount > MAX_ACTIVE_HIGHLIGHTS and externalWakeFn then
			externalWakeFn()
		end
	elseif totalWantedCount > MAX_ACTIVE_HIGHLIGHTS then
		ensureBudgetTicker()
	end
end

function Chams.NeedsBudgetStep()
	return totalWantedCount > MAX_ACTIVE_HIGHLIGHTS
end

function Chams.RefreshAll(forceRebind)
	for i = 1, entryCount do
		local data      = entryList[i]
		local character = data.character
		if data.wanted and data.inBudget and character.Parent ~= nil and character:IsDescendantOf(Workspace) then
			local hl = data.highlight
			if not hl or hl.Parent == nil then
				syncCharacterHighlightInstance(character, data)
			elseif forceRebind then
				local shadow = highlightShadow[hl]
				pcall(function()
					hl.Enabled = false
					hl.Adornee = character
					hl.Enabled = true
				end)
				if shadow then
					shadow.Adornee = character
					shadow.Enabled = true
				end
			end
		end
	end
end

function Chams.Destroy()
	originProvider = nil
	externalTicker = false
	externalWakeFn = nil
	Chams.ClearAllHighlights()
	drainHighlightPool()
end

return Chams
end function __DARKLUA_BUNDLE_MODULES.e():typeof(__modImpl())local v=__DARKLUA_BUNDLE_MODULES.cache.e if not v then v={c=__modImpl()}__DARKLUA_BUNDLE_MODULES.cache.e=v end return v.c end end do local function __modImpl()
local cloneref  = type(cloneref) == "function" and cloneref or function(obj) return obj end
local globalEnv = type(getgenv) == "function" and getgenv() or _G

-- Services
local Players    = cloneref(game:GetService("Players"))
local RunService = cloneref(game:GetService("RunService"))
local Workspace  = cloneref(game:GetService("Workspace"))

-- State
local localPlayer = Players.LocalPlayer

local limbData = globalEnv.limbExtenderData or {}
globalEnv.limbExtenderData = limbData

limbData.limbBlocked           = limbData.limbBlocked           or {}
if getmetatable(limbData.limbBlocked) ~= nil then
	setmetatable(limbData.limbBlocked, nil)
end
limbData.ownWatchCallbacks     = limbData.ownWatchCallbacks     or setmetatable({}, { __mode = "ks" })
limbData._spoofReadKeys        = limbData._spoofReadKeys        or {}
limbData._spoofWriteKeys       = limbData._spoofWriteKeys       or {}
limbData._spoofFirstByte       = limbData._spoofFirstByte       or {}
limbData._readNegCount         = limbData._readNegCount         or 0
limbData._writeNegCount        = limbData._writeNegCount        or 0
limbData._gameScriptFns        = limbData._gameScriptFns        or {}
limbData.chamsIdCounter        = limbData.chamsIdCounter        or 0
limbData._hooksV2Installed     = limbData._hooksV2Installed     or false
limbData._hooksArmed           = limbData._hooksArmed           or limbData._hooksV2Installed or false
limbData._hookBackend          = limbData._hookBackend          or nil
limbData._getPropSigHandler    = nil
limbData._active               = limbData._active               or false

local function terminateExisting()
	if type(limbData.terminate) == "function" then
		pcall(limbData.terminate)
		limbData.terminate = nil
	end
	table.clear(limbData.limbBlocked)
	limbData._active = false
	if type(limbData._disarmHooks) == "function" then
		pcall(limbData._disarmHooks)
	end
end

local util = __DARKLUA_BUNDLE_MODULES.a()
local http = __DARKLUA_BUNDLE_MODULES.b()

local hasLoadstring               = type(loadstring) == "function"
local okSig, rawGetPropChangedSig = pcall(function() return game.GetPropertyChangedSignal end)
local hasGetPropSig               = okSig and type(rawGetPropChangedSig) == "function"
local hasCheckcaller              = type(checkcaller) == "function"
local hasGetconnections           = type(getconnections) == "function"
local hasHookmetamethod           = type(hookmetamethod) == "function"
local hasGetrawmetatable          = type(getrawmetatable) == "function"
local hasSetreadonly              = type(setreadonly) == "function"

local hideStackFn          = util.HideStackFn
local cloneDeep            = util.CloneDeep
local isEmptyList          = util.IsEmptyList
local disconnectList       = util.DisconnectList
local resolveCharacterRoot = util.ResolveCharacterRoot
limbData.util              = util

if hasGetPropSig and not limbData._origGetPropSig then
	limbData._origGetPropSig = rawGetPropChangedSig
end

local getIdentityFn = type(getthreadidentity) == "function" and getthreadidentity or nil
local setIdentityFn = type(setthreadidentity) == "function" and setthreadidentity or nil
local hasThreadIdentity = getIdentityFn ~= nil and setIdentityFn ~= nil
local executorIdentity  = nil
local fastIdentity      = false
if hasThreadIdentity then
	local okId, curId = pcall(getIdentityFn)
	if okId and type(curId) == "number" then
		executorIdentity = curId >= 6 and curId or 8
		if pcall(setIdentityFn, executorIdentity) then
			pcall(setIdentityFn, curId)
			fastIdentity = true
		end
	else
		executorIdentity = 8
	end
end

local function beginElevated()
	if not hasThreadIdentity then return nil end
	if fastIdentity then
		local curId = getIdentityFn()
		if type(curId) == "number" and curId < executorIdentity then
			setIdentityFn(executorIdentity)
			return curId
		end
		return nil
	end
	local okId, curId = pcall(getIdentityFn)
	if okId and type(curId) == "number" and curId < executorIdentity then
		if pcall(setIdentityFn, executorIdentity) then
			return curId
		end
	end
	return nil
end

local function endElevated(prevIdentity)
	if prevIdentity ~= nil then
		if fastIdentity then
			setIdentityFn(prevIdentity)
		else
			pcall(setIdentityFn, prevIdentity)
		end
	end
end

local COSMETIC_BATCH_SIZE      = 16
local DYNAMIC_SLICE_SIZE       = 16
local MAX_SIZE_WRITES_PER_FRAME = 4
local DYNAMIC_SCALE_STEPS      = 10
local DYNAMIC_SCALE_INV_STEPS  = 1 / DYNAMIC_SCALE_STEPS
local DYNAMIC_HYSTERESIS       = 0.65
local DIRTY_COALESCE_INTERVAL  = 0.03
local NON_HRP_ROOT_PRIORITY    = -127
local DIST_MAX_PAD             = 5
local DIST_MIN_FACTOR          = 0.1
local MIN_LIMB_AXIS            = 0.05
local CONN_RECHECK_INTERVAL    = 1.0

local READ_SPECIAL_COM      = 3

local ROOT_PART_NAMES = {
	"HumanoidRootPart",
	"Root",
	"UpperTorso",
	"Torso",
	"Head",
}

local LIMB_PROPS = {
	Size                 = { writable = true,  staticWatch = false, valType = "Vector3" },
	Transparency         = { writable = true,  staticWatch = true,  valType = "number"  },
	CanTouch             = { writable = true,  staticWatch = true,  valType = "boolean" },
	CastShadow           = { writable = true,  staticWatch = true,  valType = "boolean" },
	Massless             = { writable = true,  staticWatch = true,  valType = "boolean" },
	RootPriority         = { writable = true,  staticWatch = true,  valType = "int8"    },
	Mass                 = { writable = false, staticWatch = false },
	AssemblyMass         = { writable = false, staticWatch = false },
	CenterOfMass         = { writable = false, staticWatch = false },
	AssemblyCenterOfMass = { writable = false, staticWatch = false },
}

local PROP_ALIASES = {
	size                 = "Size",
	transparency         = "Transparency",
	canTouch             = "CanTouch",
	castShadow           = "CastShadow",
	massless             = "Massless",
	rootPriority         = "RootPriority",
	mass                 = "Mass",
	assemblyMass         = "AssemblyMass",
	centerOfMass         = "CenterOfMass",
	assemblyCenterOfMass = "AssemblyCenterOfMass",
}

local CLAMPED_UNIT_KEYS = {
	LIMB_TRANSPARENCY          = true,
	CHAMS_FILL_TRANSPARENCY    = true,
	CHAMS_OUTLINE_TRANSPARENCY = true,
}

local ESP_DIRECT_KEY_MAP = {
	ESP_COLOR           = "Color",
	ESP_BOX3D_COLOR     = "Box3DColor",
	ESP_HEALTH_COLOR    = "HealthColor",
	ESP_EMPTY_COLOR     = "EmptyColor",
	ESP_SKELETON_COLOR  = "SkeletonColor",
	ESP_TEXT_COLOR      = "TextColor",
	ESP_TEXT_SIZE       = "TextSize",
	ESP_DISTANCE               = "ShowDistance",
	ESP_OFFSCREEN_POINT        = "UseOffscreenPoint",
	ESP_OFFSCREEN_MAX_DISTANCE = "OffscreenMaxDistance",
	ESP_FILTER_LOCAL           = "FilterLocalCharacter",
	ESP_TRACER_ORIGIN   = "TracerOrigin",
	ESP_CAN_DRAW             = "CanDraw",
	ESP_HEALTH_RESOLVER      = "HealthResolver",
	ESP_SKELETON_RESOLVER    = "SkeletonResolver",
	ESP_BBOX_RESOLVER        = "BBoxResolver",
	ESP_ROOT_RESOLVER        = "RootResolver",
	ESP_LIMB_BOUNDS_RESOLVER = "LimbBoundsResolver",
}

local SWEPT_BLOCKED_PROPS  = {}
local WATCH_PROP_TO_TARGET = {}
local spoofReadKeys        = limbData._spoofReadKeys
local spoofWriteKeys       = limbData._spoofWriteKeys
local spoofFirstByte       = limbData._spoofFirstByte

table.clear(spoofReadKeys)
table.clear(spoofWriteKeys)
table.clear(spoofFirstByte)
limbData._readNegCount  = 0
limbData._writeNegCount = 0

for prop, info in LIMB_PROPS do
	local origField = "Original" .. prop
	spoofReadKeys[prop] = origField
	if info.writable then
		SWEPT_BLOCKED_PROPS[#SWEPT_BLOCKED_PROPS + 1] = prop
		spoofWriteKeys[prop] = origField
	end
	if info.staticWatch then
		WATCH_PROP_TO_TARGET[prop] = "Target" .. prop
	end
end

for alias, canon in PROP_ALIASES do
	spoofReadKeys[alias] = spoofReadKeys[canon]
	if spoofWriteKeys[canon] then
		spoofWriteKeys[alias] = spoofWriteKeys[canon]
	end
end

if limbData._hooksV2DynamicCOM then
	spoofReadKeys.AssemblyCenterOfMass = READ_SPECIAL_COM
	spoofReadKeys.assemblyCenterOfMass = READ_SPECIAL_COM
end

for k in spoofReadKeys do
	local b = string.byte(k, 1)
	if b then
		spoofFirstByte[b] = true
	end
end

local HOT_NON_SPOOF_KEYS = {
	"CFrame", "Position", "Parent", "Name", "ClassName",
	"AssemblyLinearVelocity", "AssemblyAngularVelocity", "Velocity", "RotVelocity",
	"CanCollide", "Anchored", "Color", "BrickColor", "Material",
	"Orientation", "Rotation", "Changed", "GetPropertyChangedSignal",
	"IsA", "FindFirstChild", "IsDescendantOf", "GetAttribute",
}
for i = 1, #HOT_NON_SPOOF_KEYS do
	local k = HOT_NON_SPOOF_KEYS[i]
	if spoofReadKeys[k] == nil then
		spoofReadKeys[k] = false
	end
	if spoofWriteKeys[k] == nil then
		spoofWriteKeys[k] = false
	end
end

local function normalizeSpoofKey(key)
	if type(key) == "string" and spoofFirstByte[string.byte(key, 1)] then
		local nulPos = string.find(key, "\0", 1, true)
		if nulPos then
			return nulPos > 1 and string.sub(key, 1, nulPos - 1) or key
		end
	end
	return key
end

local PROP_VALIDATORS = {
	Vector3 = function(value)
		if typeof(value) ~= "Vector3" then return false, nil end
		return true, Vector3.new(
			math.max(0.001, value.X),
			math.max(0.001, value.Y),
			math.max(0.001, value.Z)
		)
	end,
	boolean = function(value)
		if type(value) ~= "boolean" then return false, nil end
		return true, value
	end,
	number = function(value)
		if type(value) ~= "number" or value ~= value then return false, nil end
		return true, value
	end,
	int8 = function(value)
		if type(value) ~= "number" or value ~= value or value < -127 or value > 127 then
			return false, nil
		end
		return true, value >= 0 and math.floor(value) or math.ceil(value)
	end,
}

local WRITE_PROP_DESC = {}
for prop, info in LIMB_PROPS do
	if info.writable then
		WRITE_PROP_DESC[prop] = {
			orig     = "Original" .. prop,
			canon    = prop,
			validate = PROP_VALIDATORS[info.valType],
		}
	end
end
for alias, canon in PROP_ALIASES do
	if WRITE_PROP_DESC[canon] then
		WRITE_PROP_DESC[alias] = WRITE_PROP_DESC[canon]
	end
end

local BUNDLED_MODULES = {
	MANAGER = function() return __DARKLUA_BUNDLE_MODULES.c() end,
	ESP     = function() return __DARKLUA_BUNDLE_MODULES.d() end,
	CHAMS   = function() return __DARKLUA_BUNDLE_MODULES.e() end,
}

local GAME_SCRIPT_URLS = {
	[1054526971] = "https://raw.githubusercontent.com/Axiogenesis/AXIOS/refs/heads/main/projects/limb-extender/games/brm5.lua",
	[113491250]  = "https://raw.githubusercontent.com/Axiogenesis/AXIOS/refs/heads/main/projects/limb-extender/games/pf.lua",
}

local SCHEMA = {
	TARGET_LIMB                = { default = "Head",       kind = "manager",  manager = "TARGET_LIMB" },
	LIMB_SIZE                  = { default = 15,           kind = "cosmetic" },
	LIMB_TRANSPARENCY          = { default = 0.7,          kind = "cosmetic" },
	LIMB_CAN_TOUCH             = { default = false,        kind = "cosmetic" },
	FORCEFIELD_CHECK           = { default = false,        kind = "manager",  manager = "FORCEFIELD_CHECK" },
	STOP_TRACKING_ON_DEATH     = { default = true,         kind = "manager",  manager = "STOP_TRACKING_ON_DEATH" },
	DEATH_DETECT_METHOD        = { default = "Health",     kind = "manager",  manager = "DEATH_DETECT_METHOD" },
	NPC_DETECTION_MODE         = { default = "Humanoid",   kind = "manager",  manager = "NPC_DETECTION_MODE" },
	CUSTOM_HEALTH_CHECK        = { default = nil,          kind = "manager",  manager = "CUSTOM_HEALTH_CHECK" },
	CUSTOM_DEATH_EVENTS        = { default = false,        kind = "manager",  manager = "CUSTOM_DEATH_EVENTS" },
	NPC_SPAWN_WAIT_TIMEOUT     = { default = 5,            kind = "manager",  manager = "NPC_SPAWN_WAIT_TIMEOUT" },
	PLAYER_ENABLED             = { default = true,         kind = "manager",  manager = "PLAYER_ENABLED" },
	NPC_ENABLED                = { default = false,        kind = "manager",  manager = "NPC_ENABLED" },
	NPC_FILTER                 = { default = nil,          kind = "manager",  manager = "NPC_FILTER" },
	NPC_DIRECTORIES            = { default = {},           kind = "manager",  manager = "NPC_DIRECTORIES" },
	CUSTOM_CHARACTER_SYSTEM    = { default = false,        kind = "manager",  manager = "CUSTOM_CHARACTER_SYSTEM" },
	GET_PLAYER_FROM_CHARACTER  = { default = nil,          kind = "manager",  manager = "GET_PLAYER_FROM_CHARACTER" },

	DYNAMIC_SCALE_ENABLED      = { default = true,         kind = "dynamic" },
	DYNAMIC_SCALE_RANGE_MULT   = { default = 1.5,          kind = "dynamic" },
	DYNAMIC_SCALE_UPDATE_RATE  = { default = 8,            kind = "dynamic" },

	TEAM_MODE                  = { default = "none",       kind = "manager",  manager = "TEAM_MODE" },
	CUSTOM_TEAM_RESOLVER       = { default = nil,          kind = "manager",  manager = "CUSTOM_TEAM_RESOLVER" },
	TEAM_WHITELIST             = { default = nil,          kind = "manager",  manager = "TEAM_WHITELIST" },
	TEAM_BLACKLIST             = { default = nil,          kind = "manager",  manager = "TEAM_BLACKLIST" },
	PLAYER_WHITELIST           = { default = nil,          kind = "manager",  manager = "PLAYER_WHITELIST" },
	PLAYER_BLACKLIST           = { default = nil,          kind = "manager",  manager = "PLAYER_BLACKLIST" },

	ESP                        = { default = true,                            kind = "esp" },
	ESP_COLOR                  = { default = Color3.fromRGB(255, 50, 50),     kind = "esp" },
	ESP_BOX3D_COLOR            = { default = Color3.fromRGB(255, 50, 50),     kind = "esp" },
	ESP_HEALTH_COLOR           = { default = Color3.fromRGB(9, 255, 0),       kind = "esp" },
	ESP_EMPTY_COLOR            = { default = Color3.fromRGB(255, 0, 0),       kind = "esp" },
	ESP_SKELETON_COLOR         = { default = Color3.fromRGB(255, 157, 0),     kind = "esp" },
	ESP_TEXT_COLOR             = { default = Color3.fromRGB(255, 255, 255),   kind = "esp" },
	ESP_TEXT_SIZE              = { default = 16,                              kind = "esp" },
	ESP_OFFSCREEN_POINT        = { default = true,                            kind = "esp" },
	ESP_OFFSCREEN_MAX_DISTANCE = { default = 500,                             kind = "esp" },
	ESP_FILTER_LOCAL           = { default = true,                            kind = "esp" },
	ESP_MAX_DISTANCE           = { default = 500,                             kind = "esp" },
	ESP_NEAR_DISTANCE          = { default = 100,                             kind = "esp" },
	ESP_MEDIUM_DISTANCE        = { default = 250,                             kind = "esp" },
	ESP_OCCLUSION              = { default = false,                           kind = "esp" },
	ESP_OCCLUSION_FREQUENCY    = { default = 4,                               kind = "esp" },
	ESP_BOX                    = { default = true,                            kind = "esp" },
	ESP_BOX3D                  = { default = false,                           kind = "esp" },
	ESP_TRACER                 = { default = true,                            kind = "esp" },
	ESP_SKELETON               = { default = true,                            kind = "esp" },
	ESP_HEALTH                 = { default = true,                            kind = "esp" },
	ESP_LABEL                  = { default = true,                            kind = "esp" },
	ESP_DISTANCE               = { default = false,                           kind = "esp" },
	ESP_NEAR_FLAGS             = { default = { Box = true, Tracer = true, Skeleton = true,  Health = true,  Label = true,  Box3D = false }, kind = "esp", merge = true },
	ESP_MEDIUM_FLAGS           = { default = { Box = true, Tracer = true, Skeleton = false, Health = true,  Label = true,  Box3D = false }, kind = "esp", merge = true },
	ESP_FAR_FLAGS              = { default = { Box = true, Tracer = true, Skeleton = false, Health = false, Label = false, Box3D = false }, kind = "esp", merge = true },
	ESP_TEXT_RESOLVER          = { default = nil,                             kind = "esp" },
	ESP_CAN_DRAW               = { default = nil,                             kind = "esp" },
	ESP_HEALTH_RESOLVER        = { default = nil,                             kind = "esp" },
	ESP_SKELETON_RESOLVER      = { default = nil,                             kind = "esp" },
	ESP_BBOX_RESOLVER          = { default = nil,                             kind = "esp" },
	ESP_ROOT_RESOLVER          = { default = nil,                             kind = "esp" },
	ESP_LIMB_BOUNDS_RESOLVER   = { default = nil,                             kind = "esp" },
	ESP_TRACER_ORIGIN          = { default = nil,                             kind = "esp" },

	CHAMS                      = { default = false,                           kind = "chams" },
	CHAMS_FILL_COLOR           = { default = Color3.fromRGB(255, 255, 0),     kind = "chams" },
	CHAMS_OUTLINE_COLOR        = { default = Color3.fromRGB(255, 255, 255),   kind = "chams" },
	CHAMS_FILL_TRANSPARENCY    = { default = 0.5,                             kind = "chams" },
	CHAMS_OUTLINE_TRANSPARENCY = { default = 0.5,                             kind = "chams" },
	CHAMS_ALWAYS_ON_TOP        = { default = false,                           kind = "chams" },
}

local function tablesShallowEqual(a, b)
	if a == b then return true end
	if isEmptyList(a) and isEmptyList(b) then return true end
	if type(a) ~= "table" or type(b) ~= "table" then return false end
	if #a ~= #b then return false end
	for k, v in a do
		if b[k] ~= v then return false end
	end
	for k in b do
		if a[k] == nil then return false end
	end
	return true
end

local function mergeSettings(user)
	local s = {}
	for key, meta in SCHEMA do
		local def = meta.default
		if def ~= nil then
			s[key] = type(def) == "table" and cloneDeep(def) or def
		end
	end
	if type(user) ~= "table" then return s end
	for key, val in user do
		local meta = SCHEMA[key]
		if meta then
			if meta.merge then
				if type(val) == "table" and type(s[key]) == "table" then
					for fk, fv in val do
						s[key][fk] = fv
					end
				end
			elseif CLAMPED_UNIT_KEYS[key] and type(val) == "number" then
				s[key] = math.clamp(val, 0, 1)
			else
				s[key] = type(val) == "table" and cloneDeep(val) or val
			end
		end
	end
	return s
end

local function resolveSizeVector(sizeVal)
	if typeof(sizeVal) == "Vector3" then
		return Vector3.new(
			math.max(MIN_LIMB_AXIS, sizeVal.X),
			math.max(MIN_LIMB_AXIS, sizeVal.Y),
			math.max(MIN_LIMB_AXIS, sizeVal.Z)
		)
	end
	local n = math.max(MIN_LIMB_AXIS, tonumber(sizeVal) or 15)
	return Vector3.new(n, n, n)
end

local function resolveUpdateInterval(rate)
	local r = tonumber(rate)
	return (r and r > 0) and (1 / r) or 0.125
end

local loadingWaiters = {}
local gameScriptFns  = limbData._gameScriptFns

local function runSingleFlight(waitKey, workFn)
	local waiters = loadingWaiters[waitKey]
	if waiters then
		local co = coroutine.running()
		if co then
			waiters[#waiters + 1] = co
			coroutine.yield()
		end
		return
	end

	loadingWaiters[waitKey] = {}
	pcall(workFn)

	local queued = loadingWaiters[waitKey]
	loadingWaiters[waitKey] = nil
	if queued then
		for i = 1, #queued do
			task.spawn(queued[i])
		end
	end
end

local function ensureBundledModule(cacheKey)
	if limbData[cacheKey] then return limbData[cacheKey] end

	local loader = BUNDLED_MODULES[cacheKey]
	if not loader then return nil end

	local ok, mod = pcall(loader)
	if ok and mod then
		limbData[cacheKey] = mod
		return mod
	end
	return nil
end

local function ensureGameScriptFn(gameId, skipSet)
	if gameScriptFns[gameId] then return gameScriptFns[gameId] end
	if skipSet and skipSet[gameId] then return nil end

	local url = GAME_SCRIPT_URLS[gameId]
	if not url then return nil end

	runSingleFlight("game:" .. tostring(gameId), function()
		if not gameScriptFns[gameId] then
			local fn = http.FetchFn(url)
			if fn then
				gameScriptFns[gameId] = fn
			end
		end
	end)

	return gameScriptFns[gameId]
end

local function prefetchRemoteModules()
	local failedSet = {}
	local gameId    = game.GameId
	if GAME_SCRIPT_URLS[gameId] and not gameScriptFns[gameId] then
		if not ensureGameScriptFn(gameId) then
			failedSet[gameId] = true
		end
	end
	return failedSet
end

local function nextChamsSourceKey()
	limbData.chamsIdCounter = limbData.chamsIdCounter + 1
	return "LimbExtender_" .. limbData.chamsIdCounter
end

local limbBlocked       = limbData.limbBlocked
local ownWatchCallbacks = limbData.ownWatchCallbacks

local function getRealPropSig(entry, limb, prop)
	local propSigs = entry._realPropSigs
	if not propSigs then
		propSigs = {}
		entry._realPropSigs = propSigs
	end
	local sig = propSigs[prop]
	if not sig and hasGetPropSig then
		local origFn = limbData._origGetPropSig or rawGetPropChangedSig
		sig = origFn(limb, prop)
		if sig then
			propSigs[prop] = sig
		end
	end
	return sig
end

local function suppressSignalConnections(realSignal, disabledConns, disabledSet, emptyAt, now)
	if not realSignal then return end
	if emptyAt and emptyAt[realSignal] and (now - emptyAt[realSignal]) < CONN_RECHECK_INTERVAL then
		return
	end
	local conns = getconnections(realSignal)
	local foundExternal = false
	for i = 1, #conns do
		local conn = conns[i]
		if conn.ForeignState ~= true and conn.LuaConnection ~= false then
			local fn = conn.Function
			if not (fn and ownWatchCallbacks[fn]) then
				foundExternal = true
				if conn.Enabled then
					pcall(conn.Disable, conn)
					if conn.Enabled then
						pcall(conn.Disconnect, conn)
					elseif disabledSet and not disabledSet[conn] then
						disabledSet[conn] = true
						disabledConns[#disabledConns + 1] = conn
					end
				end
			end
		end
	end
	if emptyAt then
		emptyAt[realSignal] = foundExternal and nil or now
	end
end

local function beginSuppressedWrite(entry, limb, propName)
	if not (hasGetconnections and entry and limb) then return end
	local disabledConns = entry._disabledConns
	if not disabledConns then
		disabledConns = {}
		entry._disabledConns = disabledConns
	end
	local disabledSet = entry._disabledConnSet
	if not disabledSet then
		disabledSet = setmetatable({}, { __mode = "k" })
		entry._disabledConnSet = disabledSet
	end
	local emptyAt = entry._connEmptyAt
	if not emptyAt then
		emptyAt = setmetatable({}, { __mode = "k" })
		entry._connEmptyAt = emptyAt
	end
	local now = os.clock()

	suppressSignalConnections(entry._realChangedSig, disabledConns, disabledSet, emptyAt, now)
	if not propName then
		for i = 1, #SWEPT_BLOCKED_PROPS do
			suppressSignalConnections(getRealPropSig(entry, limb, SWEPT_BLOCKED_PROPS[i]), disabledConns, disabledSet, emptyAt, now)
		end
	elseif spoofWriteKeys[propName] then
		local canon = PROP_ALIASES[propName] or propName
		suppressSignalConnections(getRealPropSig(entry, limb, canon), disabledConns, disabledSet, emptyAt, now)
	end
end

local function capturePhysicsSnapshot(entry, limb)
	local origCOM                      = limb.AssemblyCenterOfMass
	entry.OriginalMass                 = limb.Mass
	entry.OriginalAssemblyMass         = limb.AssemblyMass
	entry.OriginalCenterOfMass         = limb.CenterOfMass or Vector3.new()
	entry.OriginalAssemblyCenterOfMass = origCOM
	entry.OriginalCOMOffset            = limb.CFrame:PointToObjectSpace(origCOM)
end

local function rawWriteProp(limb, prop, value)
	local origNew = limbData._origNewIndex
	if origNew then
		origNew(limb, prop, value)
	else
		limb[prop] = value
	end
end

local function setLimbPropSuppressed(entry, limb, propName, value)
	beginSuppressedWrite(entry, limb, propName)
	entry._internalWrite = true
	rawWriteProp(limb, propName, value)
	entry._internalWrite = false
end

local function runSuppressedMultiWrite(entry, limb, fn)
	beginSuppressedWrite(entry, limb, nil)
	entry._internalWrite = true
	fn(entry, limb)
	entry._internalWrite = false
end

local function rawRestoreBody(entry, limb)
	local origNew = limbData._origNewIndex
	if origNew then
		if entry.OriginalSize ~= nil then
			origNew(limb, "Size", entry.OriginalSize)
		end
		if entry.OriginalTransparency ~= nil then
			origNew(limb, "Transparency", entry.OriginalTransparency)
		end
		if entry.OriginalCanTouch ~= nil then
			origNew(limb, "CanTouch", entry.OriginalCanTouch)
		end
		if entry.OriginalCastShadow ~= nil then
			origNew(limb, "CastShadow", entry.OriginalCastShadow)
		end
		if entry.TargetMassless ~= nil and entry.OriginalMassless ~= nil then
			origNew(limb, "Massless", entry.OriginalMassless)
		end
		if entry.TargetRootPriority ~= nil and entry.OriginalRootPriority ~= nil then
			origNew(limb, "RootPriority", entry.OriginalRootPriority)
		end
		return
	end
	if entry.OriginalSize ~= nil then
		limb.Size = entry.OriginalSize
	end
	if entry.OriginalTransparency ~= nil then
		limb.Transparency = entry.OriginalTransparency
	end
	if entry.OriginalCanTouch ~= nil then
		limb.CanTouch = entry.OriginalCanTouch
	end
	if entry.OriginalCastShadow ~= nil then
		limb.CastShadow = entry.OriginalCastShadow
	end
	if entry.TargetMassless ~= nil and entry.OriginalMassless ~= nil then
		limb.Massless = entry.OriginalMassless
	end
	if entry.TargetRootPriority ~= nil and entry.OriginalRootPriority ~= nil then
		limb.RootPriority = entry.OriginalRootPriority
	end
end

local function restoreEntryRawProps(entry, limb)
	runSuppressedMultiWrite(entry, limb, rawRestoreBody)
end

local function reenableDisabledConns(disabledConns)
	local prevId = beginElevated()
	for i = 1, #disabledConns do
		pcall(disabledConns[i].Enable, disabledConns[i])
	end
	endElevated(prevId)
end

local function flushReenableBatches(batches)
	if not batches or #batches == 0 then return end
	local prevId = beginElevated()
	for i = 1, #batches do
		local conns = batches[i].conns
		for j = 1, #conns do
			pcall(conns[j].Enable, conns[j])
		end
	end
	endElevated(prevId)
end

local function detachEntrySignals(entry, limbAlive, pendingReenables)
	entry._realChangedSig  = nil
	entry._realPropSigs    = nil
	entry._connEmptyAt     = nil
	entry._disabledConnSet = nil

	local disabledConns = entry._disabledConns
	entry._disabledConns = nil
	if disabledConns and #disabledConns > 0 and limbAlive then
		if pendingReenables then
			pendingReenables[#pendingReenables + 1] = {
				conns = disabledConns,
				dueAt = os.clock() + 0.05,
			}
			return true
		elseif task.delay then
			task.delay(0.05, reenableDisabledConns, disabledConns)
		else
			task.defer(function()
				task.defer(reenableDisabledConns, disabledConns)
			end)
		end
	end
	return false
end

limbData._readSpoof = hideStackFn(function(data, keyOrTag, preTag, rawIdx)
	if data._internalWrite then
		return false, nil
	end
	local tag = preTag ~= nil and preTag or keyOrTag
	if type(tag) == "string" then
		local mapped = spoofReadKeys[tag]
		if type(mapped) == "string" then
			return true, data[mapped]
		elseif mapped == nil then
			local clean = normalizeSpoofKey(tag)
			if clean ~= tag then
				mapped = spoofReadKeys[clean]
				if type(mapped) == "string" then
					return true, data[mapped]
				end
			end
		end
		tag = mapped
	end
	if tag == READ_SPECIAL_COM then
		local limb   = data.Limb
		local offset = data.OriginalCOMOffset
		if limb and offset then
			if rawIdx then
				if rawIdx(limb, "Parent") ~= nil then
					local cf = rawIdx(limb, "CFrame")
					if cf then
						return true, cf:PointToWorldSpace(offset)
					end
				end
			elseif limb.Parent ~= nil then
				data._internalWrite = true
				local cf = limb.CFrame
				data._internalWrite = false
				if cf then
					return true, cf:PointToWorldSpace(offset)
				end
			end
		end
		return true, data.OriginalAssemblyCenterOfMass
	end
	return false, nil
end)

local function fireSignalConnections(realSignal, tempSet, ...)
	if not (hasGetconnections and realSignal) then return end
	local ok, conns = pcall(getconnections, realSignal)
	if not ok or type(conns) ~= "table" then return end

	for i = 1, #conns do
		local conn = conns[i]
		if conn.ForeignState ~= true and conn.LuaConnection ~= false then
			local fn = conn.Function
			if not (fn and ownWatchCallbacks[fn]) then
				if conn.Enabled then
					if type(conn.Fire) == "function" then
						pcall(conn.Fire, conn, ...)
					elseif type(fn) == "function" then
						task.spawn(fn, ...)
					end
				elseif tempSet and tempSet[conn] and type(fn) == "function" then
					task.spawn(fn, ...)
				end
			end
		end
	end
end

local applySpoofedWriteSignals = hideStackFn(function(limb, data, canon)
	data._connEmptyAt = nil
	local disabledSet = data._disabledConnSet
	fireSignalConnections(getRealPropSig(data, limb, canon), disabledSet)
	fireSignalConnections(data._realChangedSig, disabledSet, canon)
end)

limbData._writeSpoof = hideStackFn(function(limb, data, clean, value, orig)
	if data._internalWrite then
		return false
	end
	local desc = WRITE_PROP_DESC[clean]
	if not desc then
		if orig then return false end
		clean = normalizeSpoofKey(clean)
		desc  = WRITE_PROP_DESC[clean]
		if not desc then
			return false
		end
	end
	local valid, sanitized = desc.validate(value)
	if not valid then
		return false
	end
	value = sanitized

	local canon = desc.canon
	orig        = orig or desc.orig
	if (canon == "RootPriority" and data.TargetRootPriority == nil)
		or (canon == "Massless" and data.TargetMassless == nil) then
		data[orig] = value
		return false
	end
	local prevVal = data[orig]
	if prevVal == value then
		return true
	end
	if canon == "Size" and type(data.OriginalMass) == "number" and typeof(prevVal) == "Vector3" then
		local oldVol = prevVal.X * prevVal.Y * prevVal.Z
		local newVol = value.X * value.Y * value.Z
		if oldVol > 0 and newVol > 0 then
			data.OriginalMass = data.OriginalMass * (newVol / oldVol)
		end
	end
	data[orig] = value

	local prevId = beginElevated()
	applySpoofedWriteSignals(limb, data, canon)
	endElevated(prevId)
	return true
end)

local lastSweepAt = 0
local function sweepDeadLimbBlocked()
	local now = os.clock()
	if (now - lastSweepAt) < 10 then return end
	lastSweepAt = now
	for limb in limbBlocked do
		if limb.Parent == nil then
			limbBlocked[limb] = nil
		end
	end
end

local _checkcaller  = checkcaller
local _type         = type
local _strByte      = string.byte
local _strFind      = string.find
local _strSub       = string.sub
local _firstByte    = spoofFirstByte
local MAX_NEG_CACHE = 256

local handleIndexSlow = hideStackFn(function(data, key, tag, rawIdx)
	if tag == READ_SPECIAL_COM then
		local readSpoof = limbData._readSpoof
		if readSpoof then
			return readSpoof(data, key, tag, rawIdx)
		end
		return false, nil
	end
	if _type(key) ~= "string" or data._internalWrite or _checkcaller() then
		return false, nil
	end
	if _firstByte[_strByte(key, 1)] then
		local nulPos = _strFind(key, "\0", 1, true)
		if nulPos then
			if nulPos > 1 then
				local cleanTag = spoofReadKeys[_strSub(key, 1, nulPos - 1)]
				if cleanTag then
					if cleanTag ~= READ_SPECIAL_COM then
						return true, data[cleanTag]
					end
					local readSpoof = limbData._readSpoof
					if readSpoof then
						return readSpoof(data, key, cleanTag, rawIdx)
					end
				end
			end
			return false, nil
		end
	end
	if limbData._readNegCount < MAX_NEG_CACHE then
		spoofReadKeys[key] = false
		limbData._readNegCount += 1
	end
	return false, nil
end)

local handleNewIndexSlow = hideStackFn(function(self, data, key, value, orig)
	if data._internalWrite or _checkcaller() then
		return false
	end
	if orig then
		local writeSpoof = limbData._writeSpoof
		return writeSpoof ~= nil and writeSpoof(self, data, key, value, orig)
	end
	if _type(key) ~= "string" then
		return false
	end
	if _firstByte[_strByte(key, 1)] then
		local nulPos = _strFind(key, "\0", 1, true)
		if nulPos then
			if nulPos > 1 then
				local clean = _strSub(key, 1, nulPos - 1)
				local cleanOrig = spoofWriteKeys[clean]
				if cleanOrig then
					local writeSpoof = limbData._writeSpoof
					return writeSpoof ~= nil and writeSpoof(self, data, clean, value, cleanOrig)
				end
			end
			return false
		end
	end
	if limbData._writeNegCount < MAX_NEG_CACHE then
		spoofWriteKeys[key] = false
		limbData._writeNegCount += 1
	end
	return false
end)

local NATIVE_HOOK_FACTORY_SRC = [[--!native
--!optimize 2
return function(activeLimbBlocked, activeSpoofRead, activeSpoofWrite, checkcallerFn, indexSlow, newIndexSlow, specialComTag)
	local originalIndex, originalNewIndex
	local function setOriginals(oi, oni)
		originalIndex, originalNewIndex = oi, oni
	end

	local function rawIndexHook(...)
		local self = ...
		local data = activeLimbBlocked[self]
		if data then
			local _, key = ...
			local tag = activeSpoofRead[key]
			if tag ~= false then
				if tag then
					if not data._internalWrite and not checkcallerFn() then
						if tag ~= specialComTag then
							return data[tag]
						end
						local hit, val = indexSlow(data, key, tag, originalIndex)
						if hit then
							return val
						end
					end
				else
					local hit, val = indexSlow(data, key, nil, originalIndex)
					if hit then
						return val
					end
				end
			end
		end
		return originalIndex(...)
	end

	local function rawNewIndexHook(...)
		local self = ...
		local data = activeLimbBlocked[self]
		if data then
			local _, key, value = ...
			local orig = activeSpoofWrite[key]
			if orig ~= false then
				if newIndexSlow(self, data, key, value, orig) then
					return
				end
			end
		end
		return originalNewIndex(...)
	end

	return rawIndexHook, rawNewIndexHook, setOriginals
end]]

local function fallbackHookFactory(activeLimbBlocked, activeSpoofRead, activeSpoofWrite, checkcallerFn, indexSlow, newIndexSlow, specialComTag)
	local originalIndex, originalNewIndex
	local function setOriginals(oi, oni)
		originalIndex, originalNewIndex = oi, oni
	end

	local function rawIndexHook(...)
		local self = ...
		local data = activeLimbBlocked[self]
		if data then
			local _, key = ...
			local tag = activeSpoofRead[key]
			if tag ~= false then
				if tag then
					if not data._internalWrite and not checkcallerFn() then
						if tag ~= specialComTag then
							return data[tag]
						end
						local hit, val = indexSlow(data, key, tag, originalIndex)
						if hit then
							return val
						end
					end
				else
					local hit, val = indexSlow(data, key, nil, originalIndex)
					if hit then
						return val
					end
				end
			end
		end
		return originalIndex(...)
	end

	local function rawNewIndexHook(...)
		local self = ...
		local data = activeLimbBlocked[self]
		if data then
			local _, key, value = ...
			local orig = activeSpoofWrite[key]
			if orig ~= false then
				if newIndexSlow(self, data, key, value, orig) then
					return
				end
			end
		end
		return originalNewIndex(...)
	end

	return rawIndexHook, rawNewIndexHook, setOriginals
end

local function getOrCreateHookClosures()
	if limbData._idxClosure and limbData._newIdxClosure and limbData._setHookOriginals then
		return limbData._idxClosure, limbData._newIdxClosure, limbData._setHookOriginals
	end
	local factory = nil
	if hasLoadstring then
		local okCompile, chunk = pcall(loadstring, NATIVE_HOOK_FACTORY_SRC)
		if okCompile and type(chunk) == "function" then
			local okRun, res = pcall(chunk)
			if okRun and type(res) == "function" then
				factory = res
			end
		end
	end
	if not factory then
		factory = fallbackHookFactory
	end
	local rawIdx, rawNewIdx, setOriginals = factory(
		limbBlocked,
		spoofReadKeys,
		spoofWriteKeys,
		_checkcaller,
		handleIndexSlow,
		handleNewIndexSlow,
		READ_SPECIAL_COM
	)
	limbData._idxClosure       = hideStackFn(rawIdx)
	limbData._newIdxClosure    = hideStackFn(rawNewIdx)
	limbData._setHookOriginals = setOriginals
	return limbData._idxClosure, limbData._newIdxClosure, limbData._setHookOriginals
end

local function ensureHooksArmed()
	if limbData._hooksArmed then
		return true
	end
	if not hasCheckcaller then
		return false
	end

	local idxClosure, newIdxClosure, setOriginals = getOrCreateHookClosures()
	local originalIndex, originalNewIndex
	local indexHooked    = false
	local newIndexHooked = false
	local backend        = nil

	if hasHookmetamethod then
		local okIdx, origIdx = pcall(hookmetamethod, game, "__index", idxClosure)
		if okIdx and origIdx then
			originalIndex = origIdx
			indexHooked   = true
			local okNew, origNew = pcall(hookmetamethod, game, "__newindex", newIdxClosure)
			if okNew and origNew then
				originalNewIndex = origNew
				newIndexHooked   = true
				backend          = "hookmetamethod"
			else
				pcall(hookmetamethod, game, "__index", origIdx)
				originalIndex = nil
				indexHooked   = false
			end
		end
	end

	if not (indexHooked and newIndexHooked) and hasGetrawmetatable and hasSetreadonly then
		local mt = getrawmetatable(game)
		setreadonly(mt, false)
		originalIndex    = mt.__index
		originalNewIndex = mt.__newindex
		mt.__index       = idxClosure
		mt.__newindex    = newIdxClosure
		setreadonly(mt, true)
		indexHooked    = true
		newIndexHooked = true
		backend        = "rawmt"
	end

	if indexHooked and newIndexHooked then
		setOriginals(originalIndex, originalNewIndex)
		limbData._origIndex         = originalIndex
		limbData._origNewIndex      = originalNewIndex
		limbData._hookBackend       = backend
		limbData._hooksArmed        = true
		limbData._hooksV2Installed  = true
		limbData._hooksV2DynamicCOM = true
		spoofReadKeys.AssemblyCenterOfMass = READ_SPECIAL_COM
		spoofReadKeys.assemblyCenterOfMass = READ_SPECIAL_COM
		return true
	end
	return false
end

local function disarmHooks()
	if not limbData._hooksArmed then
		return
	end
	local origIdx = limbData._origIndex
	local origNew = limbData._origNewIndex
	local backend = limbData._hookBackend
	if not (origIdx and origNew) then
		return
	end

	local restored = false
	if backend == "hookmetamethod" and hasHookmetamethod then
		local ok1 = pcall(hookmetamethod, game, "__index", origIdx)
		local ok2 = pcall(hookmetamethod, game, "__newindex", origNew)
		restored = ok1 and ok2
	elseif backend == "rawmt" and hasGetrawmetatable and hasSetreadonly then
		local mt = getrawmetatable(game)
		setreadonly(mt, false)
		mt.__index    = origIdx
		mt.__newindex = origNew
		setreadonly(mt, true)
		restored = true
	end

	if restored then
		limbData._hooksArmed       = false
		limbData._hooksV2Installed = false
		limbData._origIndex        = nil
		limbData._origNewIndex     = nil
	end
end

limbData._disarmHooks = disarmHooks

local function recalcEntryDistFields(entry, rangeMult)
	local radius = entry.LimbRadius
	if not radius then return end
	entry._maxDistSq  = (radius * rangeMult + DIST_MAX_PAD) ^ 2
	entry._minDistSq  = (radius * DIST_MIN_FACTOR) ^ 2
	local rangeSq     = entry._maxDistSq - entry._minDistSq
	entry._rangeInvSq = (rangeSq > 0) and (1 / rangeSq) or 0
	entry._scaleStep  = nil
end

local function applyEntryTargets(entry, newVec, isHRP, settings)
	entry.BaseTargetSize     = newVec
	entry.TargetSize         = newVec
	entry.TargetTransparency = settings.LIMB_TRANSPARENCY
	entry.TargetCanTouch     = settings.LIMB_CAN_TOUCH == true
	entry.TargetCastShadow   = false
	if isHRP then
		entry.TargetMassless     = nil
		entry.TargetRootPriority = nil
	else
		entry.TargetMassless     = true
		entry.TargetRootPriority = NON_HRP_ROOT_PRIORITY
	end
	entry.LimbRadius = math.max(newVec.X, newVec.Y, newVec.Z) * 0.5
	recalcEntryDistFields(entry, settings.DYNAMIC_SCALE_RANGE_MULT or 1.0)
end

local function evalDynamicStep(entry, limbPos, localPos)
	local baseSize  = entry.BaseTargetSize
	local origSize  = entry.OriginalSize
	local maxDistSq = entry._maxDistSq
	if not baseSize or not origSize or not maxDistSq or not localPos then
		return DYNAMIC_SCALE_STEPS
	end

	local d      = limbPos - localPos
	local sqDist = vector.dot(d, d)
	if sqDist >= maxDistSq then
		return DYNAMIC_SCALE_STEPS
	end

	local minDistSq  = entry._minDistSq
	local rangeInvSq = entry._rangeInvSq
	if not rangeInvSq or rangeInvSq <= 0 then
		return DYNAMIC_SCALE_STEPS
	end
	if sqDist <= minDistSq then
		return 0
	end

	local factor     = math.sqrt(math.clamp((sqDist - minDistSq) * rangeInvSq, 0, 1))
	local continuous = factor * DYNAMIC_SCALE_STEPS
	local prevStep   = entry._scaleStep

	if prevStep ~= nil and prevStep > 0 and prevStep < DYNAMIC_SCALE_STEPS then
		if math.abs(continuous - prevStep) < DYNAMIC_HYSTERESIS then
			return prevStep
		end
	end

	local nextStep = (continuous + 0.5) // 1
	if nextStep < 1 then
		nextStep = 1
	elseif nextStep >= DYNAMIC_SCALE_STEPS then
		nextStep = DYNAMIC_SCALE_STEPS - 1
	end
	return nextStep
end

local function stepToSizeAndBound(entry, step)
	if step >= DYNAMIC_SCALE_STEPS then
		return entry.BaseTargetSize, "max"
	elseif step <= 0 then
		return entry.OriginalSize, "min"
	end
	return entry.OriginalSize:Lerp(entry.BaseTargetSize, step * DYNAMIC_SCALE_INV_STEPS), nil
end

local function writeLimbSize(entry, limb, targetSize, boundState, step)
	setLimbPropSuppressed(entry, limb, "Size", targetSize)
	entry.TargetSize   = targetSize
	entry._appliedSize = targetSize
	entry._scaleBound  = boundState
	entry._scaleStep   = step
end

local function syncSizeWatchdog(entry, _, dynamicEnabled)
	entry._watchSize = not dynamicEnabled
end

local function disconnectEntryWatchdogs(entry)
	if entry._watchConn then
		entry._watchConn:Disconnect()
		entry._watchConn = nil
	end
end

local function setupLimbWatchdog(entry, limb, settings)
	if not entry or not limb then return end
	disconnectEntryWatchdogs(entry)

	entry._watchSize = not settings.DYNAMIC_SCALE_ENABLED
	local sig = entry._realChangedSig
	if not sig then
		entry._internalWrite = true
		sig = limb.Changed
		entry._internalWrite = false
		entry._realChangedSig = sig
	end

	local lastWatchWrite = {}
	local cb = function(propName)
		if entry._internalWrite or not limb.Parent then return end
		local targetField = WATCH_PROP_TO_TARGET[propName]
		if not targetField then
			if propName == "Size" and entry._watchSize then
				targetField = "TargetSize"
			else
				return
			end
		end
		local target = entry[targetField]
		if target ~= nil and limb[propName] ~= target then
			local now  = os.clock()
			local prev = lastWatchWrite[propName]
			lastWatchWrite[propName] = now
			if prev and (now - prev) < 0.1 then
				entry._internalWrite = true
				rawWriteProp(limb, propName, target)
				entry._internalWrite = false
			else
				local prevId = beginElevated()
				setLimbPropSuppressed(entry, limb, propName, target)
				endElevated(prevId)
			end
			if propName == "Size" then
				entry._appliedSize = target
			end
		end
	end
	ownWatchCallbacks[cb] = true
	entry._watchConn = sig:Connect(cb)
end

local LimbExtender = {}
LimbExtender.__index = LimbExtender

function LimbExtender:_saveEntryData(char, limb)
	local cache = self._playerCache
	local entry = cache[char]
	if entry then
		if entry.Limb == limb then
			return entry
		end
		local prevLimb = entry.Limb
		if prevLimb then
			disconnectEntryWatchdogs(entry)
			local prevAlive = prevLimb.Parent ~= nil
			if prevAlive then
				restoreEntryRawProps(entry, prevLimb)
			end
			limbBlocked[prevLimb] = nil
			if detachEntrySignals(entry, prevAlive, self._pendingReenables) then
				self:_syncHeartbeat()
			end
		end
		entry._appliedSize = nil
		entry._scaleBound  = nil
		entry._scaleStep   = nil
	else
		entry = {
			Character                    = false,
			Limb                         = false,
			OriginalSize                 = false,
			OriginalTransparency         = false,
			OriginalCanTouch             = false,
			OriginalCastShadow           = false,
			OriginalMassless             = false,
			OriginalRootPriority         = false,
			OriginalMass                 = false,
			OriginalAssemblyMass         = false,
			OriginalCenterOfMass         = false,
			OriginalAssemblyCenterOfMass = false,
			OriginalCOMOffset            = false,
			BaseTargetSize               = false,
			TargetSize                   = false,
			TargetTransparency           = false,
			TargetCanTouch               = false,
			TargetCastShadow             = false,
			TargetMassless               = nil,
			TargetRootPriority           = nil,
			LimbRadius                   = false,
			_internalWrite               = false,
			_appliedSize                 = nil,
			_scaleBound                  = nil,
			_scaleStep                   = nil,
			_maxDistSq                   = nil,
			_minDistSq                   = nil,
			_rangeInvSq                  = nil,
			_watchSize                   = false,
			_watchConn                   = nil,
			_realChangedSig              = false,
			_realPropSigs                = nil,
			_disabledConns               = nil,
			_disabledConnSet             = nil,
			_connEmptyAt                 = nil,
		}
		cache[char] = entry
		local count = self._cacheCount + 1
		self._cacheCount       = count
		self._cacheList[count] = entry
		self._cacheIndex[char] = count
	end

	entry._internalWrite       = true
	entry.Character            = char
	entry.Limb                 = limb
	entry.OriginalSize         = limb.Size
	entry.OriginalTransparency = limb.Transparency
	entry.OriginalCanTouch     = limb.CanTouch
	entry.OriginalCastShadow   = limb.CastShadow
	entry.OriginalMassless     = limb.Massless
	entry.OriginalRootPriority = limb.RootPriority
	entry._realChangedSig      = limb.Changed

	local hooksReady = ensureHooksArmed()
	if hooksReady then
		capturePhysicsSnapshot(entry, limb)
	end
	entry._internalWrite = false

	limbBlocked[limb] = entry
	limbData._active  = true
	sweepDeadLimbBlocked()

	return entry
end

function LimbExtender:_syncESPLocalCharacter(char)
	if self._ESP and type(self._ESP.SetLocalCharacter) == "function" then
		self._ESP:SetLocalCharacter(char)
	end
end

function LimbExtender:_updateLocalCharacter()
	local char = nil
	if self._manager and type(self._manager.GetLocalCharacter) == "function" then
		char = self._manager:GetLocalCharacter()
	end
	if not char then
		local custom = self._customLocalChar
		if custom and custom.Parent then
			char = custom
		else
			self._customLocalChar = nil
			char = localPlayer and localPlayer.Character or nil
		end
	end

	self._localChar = char
	if self._manager and type(self._manager.GetLocalAnchor) == "function" then
		self._localHRP = self._manager:GetLocalAnchor()
	else
		self._localHRP = resolveCharacterRoot(char)
	end
	self:_syncESPLocalCharacter(char)

	if char and (self._playerCache[char] or self._trackedTargets[char] ~= nil) then
		local prevId = beginElevated()
		self:_onTargetRemoved(char)
		endElevated(prevId)
	end
end

function LimbExtender:_getLocalPosition()
	local hrp = self._localHRP
	if hrp and hrp.Parent then
		return hrp.Position
	end
	if self._manager and type(self._manager.GetLocalAnchor) == "function" then
		hrp = self._manager:GetLocalAnchor()
		self._localHRP = hrp
		if hrp and hrp.Parent then
			return hrp.Position
		end
	end
	local char = self._localChar
	if char and char.Parent then
		hrp = resolveCharacterRoot(char)
		self._localHRP = hrp
		if hrp and hrp.Parent then
			return hrp.Position
		end
	elseif self._customLocalChar then
		self._customLocalChar = nil
		self._localChar       = nil
	end
	local cam = Workspace.CurrentCamera
	return cam and cam.CFrame.Position or nil
end

local function rawApplyTargetsBody(entry, limb)
	local origNew = limbData._origNewIndex
	if origNew then
		if limb.Size ~= entry.TargetSize then
			origNew(limb, "Size", entry.TargetSize)
		end
		if limb.Transparency ~= entry.TargetTransparency then
			origNew(limb, "Transparency", entry.TargetTransparency)
		end
		if limb.CanTouch ~= entry.TargetCanTouch then
			origNew(limb, "CanTouch", entry.TargetCanTouch)
		end
		if limb.CastShadow ~= entry.TargetCastShadow then
			origNew(limb, "CastShadow", entry.TargetCastShadow)
		end
		if entry.TargetMassless ~= nil and limb.Massless ~= entry.TargetMassless then
			origNew(limb, "Massless", entry.TargetMassless)
		end
		if entry.TargetRootPriority ~= nil and limb.RootPriority ~= entry.TargetRootPriority then
			origNew(limb, "RootPriority", entry.TargetRootPriority)
		end
		return
	end
	if limb.Size ~= entry.TargetSize then
		limb.Size = entry.TargetSize
	end
	if limb.Transparency ~= entry.TargetTransparency then
		limb.Transparency = entry.TargetTransparency
	end
	if limb.CanTouch ~= entry.TargetCanTouch then
		limb.CanTouch = entry.TargetCanTouch
	end
	if limb.CastShadow ~= entry.TargetCastShadow then
		limb.CastShadow = entry.TargetCastShadow
	end
	if entry.TargetMassless ~= nil and limb.Massless ~= entry.TargetMassless then
		limb.Massless = entry.TargetMassless
	end
	if entry.TargetRootPriority ~= nil and limb.RootPriority ~= entry.TargetRootPriority then
		limb.RootPriority = entry.TargetRootPriority
	end
end

function LimbExtender:_syncLimbProperties(entry, limb, resetWatchdogs, cachedLocalPos)
	local s      = self._settings
	local newVec = self._limbSizeVec
	local isHRP  = limb.Name == "HumanoidRootPart"

	applyEntryTargets(entry, newVec, isHRP, s)

	local appliedSize, boundState, step
	if s.DYNAMIC_SCALE_ENABLED then
		local localPos = cachedLocalPos or self:_getLocalPosition()
		if localPos then
			step = evalDynamicStep(entry, limb.Position, localPos)
		else
			step = DYNAMIC_SCALE_STEPS
		end
		appliedSize, boundState = stepToSizeAndBound(entry, step)
	else
		step = DYNAMIC_SCALE_STEPS
		appliedSize, boundState = newVec, "max"
	end

	entry.TargetSize   = appliedSize
	entry._appliedSize = appliedSize
	entry._scaleBound  = boundState
	entry._scaleStep   = step

	runSuppressedMultiWrite(entry, limb, rawApplyTargetsBody)

	if resetWatchdogs or not entry._watchConn then
		setupLimbWatchdog(entry, limb, s)
	end
end

function LimbExtender:_cancelESPRetry(char)
	local conn = self._espRetryConns[char]
	if conn then
		self._espRetryConns[char] = nil
		if conn.Connected then
			conn:Disconnect()
		end
	end
end

function LimbExtender:_enqueueESPRetry(char)
	if not char or self._espRetryConns[char] then return end
	if not self._running or self._destroyed or not self._settings.ESP or not self._ESP then return end

	if char.Parent ~= nil then
		local anchor = self._targetAnchors[char]
		local hum    = self._targetHumanoids[char]
		if self._ESP:Track(char, anchor, hum) then
			return
		end
	end

	local runId = self._runId
	self._espRetryConns[char] = char.AncestryChanged:Connect(function()
		if self._destroyed or not self._running or self._runId ~= runId
			or self._trackedTargets[char] == nil or not self._settings.ESP or not self._ESP then
			self:_cancelESPRetry(char)
			return
		end
		if char.Parent ~= nil then
			local prevId = beginElevated()
			local anchor = self._targetAnchors[char]
			local hum    = self._targetHumanoids[char]
			if (not anchor or not anchor.Parent) and self._manager and type(self._manager.GetTargetContext) == "function" then
				local a, h = self._manager:GetTargetContext(char)
				anchor = a or anchor
				hum    = h or hum
				self._targetAnchors[char]   = anchor
				self._targetHumanoids[char] = hum
			end
			if self._ESP:Track(char, anchor, hum) then
				self:_cancelESPRetry(char)
			end
			endElevated(prevId)
		end
	end)
end

function LimbExtender:_attachVisuals(char, anchor, hum)
	if anchor == nil and hum == nil and self._manager and type(self._manager.GetTargetContext) == "function" then
		anchor, hum = self._manager:GetTargetContext(char)
	end
	if anchor then self._targetAnchors[char] = anchor end
	if hum then self._targetHumanoids[char] = hum end

	if self._settings.ESP and self._ESP then
		if not self._ESP:Track(char, anchor or self._targetAnchors[char], hum or self._targetHumanoids[char]) then
			self:_enqueueESPRetry(char)
		end
	end

	if self._settings.CHAMS and self._CHAMS then
		local cfg = self._cachedChamsConfig
		if not cfg then
			cfg = self:_buildChamsConfig()
			self._cachedChamsConfig = cfg
		end
		self._chamsActive = true
		self._CHAMS.AddHighlight(char, self._chamsSourceKey, cfg, 0, true, anchor or self._targetAnchors[char])
	end
end

function LimbExtender:_detachVisuals(char)
	self:_cancelESPRetry(char)
	if self._ESP then
		self._ESP:Untrack(char)
	end
	if self._CHAMS and self._chamsActive then
		self._CHAMS.RemoveHighlight(char, self._chamsSourceKey)
	end
end

function LimbExtender:_isLocalChar(char)
	return char == self._localChar or char == self._customLocalChar or (localPlayer and localPlayer.Character == char)
end

function LimbExtender:_markTargetActive(player, char, anchor, hum)
	if anchor then self._targetAnchors[char] = anchor end
	if hum then self._targetHumanoids[char] = hum end
	if self._trackedTargets[char] == nil then
		self._trackedTargets[char] = player or false
		self:_attachVisuals(char, anchor, hum)
	elseif player then
		self._trackedTargets[char] = player
	end
end

function LimbExtender:_canTrackCategory(player)
	if not self._running or self._destroyed then return false end
	if player ~= nil then
		return self._settings.PLAYER_ENABLED == true
	end
	return self._settings.NPC_ENABLED == true
end

function LimbExtender:_onTargetAdded(player, char, anchor, hum)
	if not char or not self:_canTrackCategory(player) or self:_isLocalChar(char) then return end
	local prevId = beginElevated()
	self:_markTargetActive(player, char, anchor, hum)
	endElevated(prevId)
end

function LimbExtender:_onTargetRemoved(char)
	if not char then return end
	local prevId = beginElevated()
	self._trackedTargets[char]  = nil
	self._targetAnchors[char]   = nil
	self._targetHumanoids[char] = nil
	self:_restoreLimb(char)
	self:_detachVisuals(char)
	endElevated(prevId)
end

function LimbExtender:_onTargetRevived(player, char, anchor, hum)
	if not char or not self:_canTrackCategory(player) or self:_isLocalChar(char) then return end
	local prevId = beginElevated()
	self:_markTargetActive(player, char, anchor, hum)
	endElevated(prevId)
end

function LimbExtender:_applyLimb(char, limb)
	local entry = self:_saveEntryData(char, limb)
	if not entry then return end

	self:_syncLimbProperties(entry, limb, true)
	self:_syncHeartbeat()
end

function LimbExtender:_restoreLimb(char, activeLimb)
	local cache = self._playerCache
	local entry = cache[char]
	if not entry then return end

	disconnectEntryWatchdogs(entry)

	local targetLimb = activeLimb or entry.Limb
	local limbAlive  = targetLimb ~= nil and targetLimb.Parent ~= nil
	if limbAlive then
		restoreEntryRawProps(entry, targetLimb)
	end

	if targetLimb then
		limbBlocked[targetLimb] = nil
	end
	if entry.Limb and entry.Limb ~= targetLimb then
		if entry.Limb.Parent ~= nil then
			restoreEntryRawProps(entry, entry.Limb)
		end
		limbBlocked[entry.Limb] = nil
	end

	local queuedReenable = detachEntrySignals(entry, limbAlive, self._pendingReenables)

	cache[char] = nil
	local idx   = self._cacheIndex[char]
	local count = self._cacheCount
	if idx then
		self._cacheIndex[char] = nil
		local list = self._cacheList
		if idx ~= count then
			local moved = list[count]
			list[idx] = moved
			self._cacheIndex[moved.Character] = idx
			if self._cosmeticCursor > 0 and idx < self._cosmeticCursor and count >= self._cosmeticCursor then
				self._cosmeticCursor = idx
			end
		end
		list[count] = nil
		if self._scaleCursor > count - 1 then
			self._scaleCursor = 1
		end
		if self._cosmeticCursor > count - 1 then
			self._cosmeticCursor = 0
		end
	end
	if count > 0 then
		count = count - 1
		self._cacheCount = count
	end
	if count <= 0 then
		limbData._active = false
		self._cosmeticCursor = 0
		disarmHooks()
	end
	if queuedReenable or count <= 0 then
		self:_syncHeartbeat()
	end
	sweepDeadLimbBlocked()
	table.clear(entry)
end

function LimbExtender:_applyLimbs(player, char, limb)
	if not char or not limb or not self:_canTrackCategory(player) or self:_isLocalChar(char) then return end
	local prevId = beginElevated()
	self:_markTargetActive(player, char)
	if self._customHitboxMode then
		if type(self._customHitboxSync) == "function" then
			pcall(self._customHitboxSync, self)
		end
	else
		self:_applyLimb(char, limb)
	end
	endElevated(prevId)
end

function LimbExtender:_removeLimbs(_, char, limb)
	if self._suppressOnLimbLost or not char then return end
	local prevId = beginElevated()
	self:_restoreLimb(char, limb)
	if self._trackedTargets[char] == nil or not char.Parent then
		self._trackedTargets[char]  = nil
		self._targetAnchors[char]   = nil
		self._targetHumanoids[char] = nil
		self:_detachVisuals(char)
	end
	endElevated(prevId)
end

function LimbExtender:_needsHeartbeat()
	if self._destroyed then return false end
	if #self._pendingReenables > 0 then return true end
	if not self._running then return false end
	if self._dirtyESP or self._dirtyCHAMS or self._dirtyCosmetic or self._cosmeticCursor > 0 then
		return true
	end
	if self._settings.DYNAMIC_SCALE_ENABLED and self._cacheCount > 0 then
		return true
	end
	if self._chamsActive and self._CHAMS and type(self._CHAMS.NeedsBudgetStep) == "function" and self._CHAMS.NeedsBudgetStep() then
		return true
	end
	if self._manager and type(self._manager.HasPendingTickWork) == "function" and self._manager:HasPendingTickWork() then
		return true
	end
	return false
end

function LimbExtender:_syncHeartbeat()
	if self._destroyed then return end
	local want = self:_needsHeartbeat()
	if want and not self._hbActive then
		self._hbActive = true
		self._conns:Connect(RunService.Heartbeat, function(dt)
			self:_onHeartbeat(dt)
		end, "MainHeartbeat")
	elseif not want and self._hbActive then
		self._hbActive = false
		self._conns:Disconnect("MainHeartbeat")
		self._scaleCursor = 1
	end
end

function LimbExtender:_stopAuxQueues()
	for _, conn in self._espRetryConns do
		if conn and conn.Connected then
			conn:Disconnect()
		end
	end
	table.clear(self._espRetryConns)
end

function LimbExtender:_syncESP(skipSet)
	local s = self._settings
	if s.ESP then
		local espModule = ensureBundledModule("ESP")
		if self._destroyed then return end
		if not s.ESP then
			if self._ESP then
				self._ESP:Destroy()
				self._ESP = nil
			end
			return
		end
		if espModule then
			if not self._ESP then
				self._ESP = espModule.new(self:_buildESPConfig())
				self:_syncESPLocalCharacter(self._localChar)
				if self._running then
					self._ESP:Start()
					for char in self._trackedTargets do
						if not self._ESP:Track(char, self._targetAnchors[char], self._targetHumanoids[char]) then
							self:_enqueueESPRetry(char)
						end
					end
				end
			else
				self._ESP:SetOptions(self:_buildESPConfig())
			end
		else
			s.ESP = false
		end
	elseif self._ESP then
		self:_stopAuxQueues()
		self._ESP:Destroy()
		self._ESP = nil
	end
end

function LimbExtender:_detachAllChams(clearOrigin)
	local chams = self._CHAMS
	if not chams then
		self._chamsActive = false
		return
	end
	if clearOrigin and type(chams.SetExternalTicker) == "function" then
		chams.SetExternalTicker(false)
	end
	if clearOrigin and type(chams.SetOriginProvider) == "function" then
		chams.SetOriginProvider(nil)
	end
	if self._chamsActive then
		if type(chams.RemoveSource) == "function" then
			chams.RemoveSource(self._chamsSourceKey)
		else
			for char in self._trackedTargets do
				chams.RemoveHighlight(char, self._chamsSourceKey)
			end
		end
	end
	self._chamsActive = false
end

function LimbExtender:_syncChams(skipSet)
	local s = self._settings
	self._cachedChamsConfig = nil

	if s.CHAMS then
		local chamsModule = ensureBundledModule("CHAMS")
		if self._destroyed then return end
		if s.CHAMS then
			if chamsModule then
				self._CHAMS = chamsModule
				if type(chamsModule.SetOriginProvider) == "function" then
					chamsModule.SetOriginProvider(self._originProviderFn)
				end
				if type(chamsModule.SetExternalTicker) == "function" then
					chamsModule.SetExternalTicker(true, self._wakeHeartbeatFn)
				end
				local config = self:_buildChamsConfig()
				self._cachedChamsConfig = config
				if self._running and next(self._trackedTargets) ~= nil then
					self._chamsActive = true
					for char in self._trackedTargets do
						if not chamsModule.UpdateHighlight(char, self._chamsSourceKey, config) then
							chamsModule.AddHighlight(char, self._chamsSourceKey, config, 0, true, self._targetAnchors[char])
						end
					end
					if type(chamsModule.StepBudget) == "function" then
						chamsModule.StepBudget(self:_getLocalPosition(), true)
					end
					self:_syncHeartbeat()
				end
				return
			else
				s.CHAMS = false
			end
		end
	end

	self:_detachAllChams(true)
	self:_syncHeartbeat()
end

function LimbExtender:_restoreAllCachedLimbs()
	local list = self._cacheList
	for i = self._cacheCount, 1, -1 do
		local entry = list[i]
		if entry and entry.Character then
			self:_restoreLimb(entry.Character, entry.Limb)
		end
	end
	table.clear(self._playerCache)
	table.clear(list)
	table.clear(self._cacheIndex)
	self._cacheCount = 0
	table.clear(limbBlocked)
	limbData._active = false
	disarmHooks()
end

function LimbExtender:_teardownAllTargets()
	self:_restoreAllCachedLimbs()

	self:_stopAuxQueues()
	if self._ESP then
		if type(self._ESP.ClearCharacters) == "function" then
			self._ESP:ClearCharacters()
		else
			for char in self._trackedTargets do
				self._ESP:Untrack(char)
			end
		end
	end
	self:_detachAllChams(false)
	table.clear(self._trackedTargets)
	table.clear(self._targetAnchors)
	table.clear(self._targetHumanoids)
end

function LimbExtender:_scheduleDirtyWork()
	if not self._running or self._destroyed then return end
	if self._dirtyFlushAt == 0 then
		self._dirtyFlushAt = os.clock() + DIRTY_COALESCE_INTERVAL
	end
	self:_syncHeartbeat()
end

function LimbExtender:_flushDirtyFlags()
	self._dirtyFlushAt = 0
	if self._dirtyESP then
		self._dirtyESP = false
		if self._settings.ESP and not limbData.ESP then
			task.spawn(function()
				if not self._running or self._destroyed then return end
				local prevId = beginElevated()
				pcall(self._syncESP, self)
				endElevated(prevId)
				self:_syncHeartbeat()
			end)
		else
			local prevId = beginElevated()
			pcall(self._syncESP, self)
			endElevated(prevId)
		end
	end
	if self._dirtyCHAMS then
		self._dirtyCHAMS = false
		if self._settings.CHAMS and not limbData.CHAMS then
			task.spawn(function()
				if not self._running or self._destroyed then return end
				local prevId = beginElevated()
				pcall(self._syncChams, self)
				endElevated(prevId)
				self:_syncHeartbeat()
			end)
		else
			local prevId = beginElevated()
			pcall(self._syncChams, self)
			endElevated(prevId)
		end
	end
	if self._dirtyCosmetic then
		self._dirtyCosmetic = false
		if self._cacheCount > 0 then
			self._cosmeticCursor = 1
		else
			self._cosmeticCursor = 0
		end
	end
end

function LimbExtender:_stepCosmeticSlice()
	local n = self._cacheCount
	local startIdx = self._cosmeticCursor
	if startIdx <= 0 or n == 0 or startIdx > n then
		self._cosmeticCursor = 0
		return
	end
	local list           = self._cacheList
	local dynamicEnabled = self._settings.DYNAMIC_SCALE_ENABLED
	local localPos       = dynamicEnabled and self:_getLocalPosition() or nil
	local last           = math.min(startIdx + COSMETIC_BATCH_SIZE - 1, n)
	local prevId         = beginElevated()
	for j = startIdx, last do
		local entry = list[j]
		if entry then
			local limb = entry.Limb
			if limb and limb.Parent then
				self:_syncLimbProperties(entry, limb, false, localPos)
			end
		end
	end
	endElevated(prevId)
	if last >= self._cacheCount then
		self._cosmeticCursor = 0
	else
		self._cosmeticCursor = last + 1
	end
end

function LimbExtender:_drainPendingReenables(now)
	local queue = self._pendingReenables
	local n = #queue
	if n == 0 then return end
	local elevated = false
	local prevId   = nil
	local i = 1
	while i <= n do
		local item = queue[i]
		if now >= item.dueAt then
			queue[i] = queue[n]
			queue[n] = nil
			n = n - 1
			if not elevated then
				elevated = true
				prevId   = beginElevated()
			end
			local conns = item.conns
			for j = 1, #conns do
				pcall(conns[j].Enable, conns[j])
			end
		else
			i = i + 1
		end
	end
	if elevated then
		endElevated(prevId)
	end
end

function LimbExtender:_onHeartbeat(dt)
	local now = os.clock()
	self:_drainPendingReenables(now)

	if not self._running or self._destroyed then
		self:_syncHeartbeat()
		return
	end

	if self._dirtyFlushAt > 0 and now >= self._dirtyFlushAt then
		self:_flushDirtyFlags()
	end
	if self._cosmeticCursor > 0 then
		self:_stepCosmeticSlice()
	end

	if self._settings.DYNAMIC_SCALE_ENABLED and self._cacheCount > 0 then
		self:_stepDynamicScale(dt)
	end

	if self._chamsActive and self._CHAMS and type(self._CHAMS.NeedsBudgetStep) == "function"
		and self._CHAMS.NeedsBudgetStep() and now >= self._nextChamsBudgetAt then
		self._nextChamsBudgetAt = now + 0.15
		self._CHAMS.StepBudget(self:_getLocalPosition(), false)
	end

	if self._manager and type(self._manager.HasPendingTickWork) == "function"
		and self._manager:HasPendingTickWork() and now >= self._nextManagerStepAt then
		self._nextManagerStepAt = now + 0.25
		local prevId = beginElevated()
		self._manager:Step(now)
		endElevated(prevId)
	end

	self:_syncHeartbeat()
end

function LimbExtender:_initGameScript(skipSet)
	local gameId  = game.GameId
	local urlList = GAME_SCRIPT_URLS[gameId]
	if not urlList or self._gameScriptFetched or self._fetchingGameScript then return end
	self._fetchingGameScript = true

	task.spawn(function()
		local prevId = beginElevated()
		local fn     = ensureGameScriptFn(gameId, skipSet)
		local loaded = false
		if type(fn) == "function" and not self._destroyed then
			loaded = pcall(fn, self)
		end
		endElevated(prevId)
		self._fetchingGameScript = false
		if loaded then
			self._gameScriptFetched = true
			if self._destroyed then
				if type(self._customDestroy) == "function" then
					pcall(self._customDestroy, self)
				end
				return
			end
			if self._running and self._customSetup and not self._runningCustomSetup then
				self._runningCustomSetup = true
				local pId = beginElevated()
				pcall(self._customSetup, self)
				endElevated(pId)
				self._runningCustomSetup = false
			end
		elseif self._destroyed and type(self._customDestroy) == "function" then
			pcall(self._customDestroy, self)
		end
	end)
end

function LimbExtender:_runGameScriptIfNeeded()
	local gameId  = game.GameId
	local urlList = GAME_SCRIPT_URLS[gameId]
	if not urlList then return end

	if self._customSetup then
		if self._runningCustomSetup or not self._running or self._destroyed then return end
		local runId = self._runId
		task.spawn(function()
			if not self._running or self._destroyed or self._runId ~= runId or self._runningCustomSetup then return end
			self._runningCustomSetup = true
			local prevId = beginElevated()
			pcall(self._customSetup, self)
			endElevated(prevId)
			self._runningCustomSetup = false
		end)
		return
	end

	self:_initGameScript()
end

function LimbExtender:_syncAllSizeWatchdogs(dynamicEnabled)
	local list = self._cacheList
	for i = 1, self._cacheCount do
		local entry = list[i]
		if entry then
			local limb = entry.Limb
			if limb and limb.Parent then
				syncSizeWatchdog(entry, limb, dynamicEnabled)
			end
		end
	end
end

function LimbExtender:_stepDynamicScale(dt)
	if not self._running or self._destroyed then return end
	local total = self._cacheCount
	if total == 0 then
		return
	end

	local list     = self._cacheList
	local interval = self._dynamicInterval
	self._nextDynamicUpdate = self._nextDynamicUpdate + dt

	local startIdx = self._scaleCursor
	local localPos
	if startIdx == 1 then
		if self._nextDynamicUpdate < interval then return end
		self._nextDynamicUpdate = interval > 0 and (self._nextDynamicUpdate % interval) or 0

		localPos = self:_getLocalPosition()
		if not localPos then return end
	else
		localPos = self:_getLocalPosition()
		if not localPos then
			self._scaleCursor = 1
			return
		end
	end

	local lastIdx    = math.min(startIdx + DYNAMIC_SLICE_SIZE - 1, total)
	local elevated   = false
	local prevId     = nil
	local writesDone = 0
	local stoppedAt  = lastIdx
	for i = startIdx, lastIdx do
		local entry = list[i]
		local limb  = entry and entry.Limb
		if limb and limb.Parent and entry._maxDistSq then
			local prevStep = entry._scaleStep
			local nextStep = evalDynamicStep(entry, limb.Position, localPos)
			if nextStep ~= prevStep then
				local targetSize, boundState = stepToSizeAndBound(entry, nextStep)
				if targetSize then
					if not elevated then
						elevated = true
						prevId   = beginElevated()
					end
					writeLimbSize(entry, limb, targetSize, boundState, nextStep)
					writesDone = writesDone + 1
					if writesDone >= MAX_SIZE_WRITES_PER_FRAME then
						stoppedAt = i
						break
					end
				end
			end
		end
	end
	if elevated then
		endElevated(prevId)
	end

	self._scaleCursor = stoppedAt >= total and 1 or (stoppedAt + 1)
end

function LimbExtender:_resolveTargetLabel(model)
	local cached = self._trackedTargets[model]
	if cached ~= nil then
		if cached ~= false and typeof(cached) == "Instance" then
			return cached.Name
		end
		return model.Name
	end
	if self._manager and type(self._manager.GetPlayerFromCharacter) == "function" then
		local player = self._manager:GetPlayerFromCharacter(model)
		if player and typeof(player) == "Instance" then
			return player.Name
		end
	end
	return model.Name
end

local function syncTogglesInto(dst, s, flags)
	local hasFlags = type(flags) == "table"
	dst.Box      = hasFlags and (s.ESP_BOX      and flags.Box)      or false
	dst.Box3D    = hasFlags and (s.ESP_BOX3D    and flags.Box3D)    or false
	dst.Tracer   = hasFlags and (s.ESP_TRACER   and flags.Tracer)   or false
	dst.Skeleton = hasFlags and (s.ESP_SKELETON and flags.Skeleton) or false
	dst.Health   = hasFlags and (s.ESP_HEALTH   and flags.Health)   or false
	dst.Label    = hasFlags and (s.ESP_LABEL    and flags.Label)    or false
end

function LimbExtender:_buildESPConfig()
	local s   = self._settings
	local cfg = self._espConfigCache
	if not cfg then
		cfg = {
			AutoUntrackMissing = false,
			LOD                = {},
			Flags              = { Near = {}, Medium = {}, Far = {} },
		}
		self._espConfigCache = cfg
	end
	cfg.Color                = s.ESP_COLOR
	cfg.Box3DColor           = s.ESP_BOX3D_COLOR
	cfg.HealthColor          = s.ESP_HEALTH_COLOR
	cfg.EmptyColor           = s.ESP_EMPTY_COLOR
	cfg.SkeletonColor        = s.ESP_SKELETON_COLOR
	cfg.TextColor            = s.ESP_TEXT_COLOR
	cfg.TextSize             = s.ESP_TEXT_SIZE
	cfg.ShowDistance         = s.ESP_DISTANCE
	cfg.UseOffscreenPoint    = s.ESP_OFFSCREEN_POINT
	cfg.OffscreenMaxDistance = s.ESP_OFFSCREEN_MAX_DISTANCE
	cfg.FilterLocalCharacter = s.ESP_FILTER_LOCAL
	cfg.TextResolver         = s.ESP_TEXT_RESOLVER or self._defaultTextResolver
	cfg.CanDraw              = s.ESP_CAN_DRAW
	cfg.HealthResolver       = s.ESP_HEALTH_RESOLVER
	cfg.SkeletonResolver     = s.ESP_SKELETON_RESOLVER
	cfg.BBoxResolver         = s.ESP_BBOX_RESOLVER
	cfg.RootResolver         = s.ESP_ROOT_RESOLVER
	cfg.LimbBoundsResolver   = s.ESP_LIMB_BOUNDS_RESOLVER
	cfg.TracerOrigin         = s.ESP_TRACER_ORIGIN

	local lod = cfg.LOD
	lod.MaxDistance        = s.ESP_MAX_DISTANCE
	lod.NearDistance       = s.ESP_NEAR_DISTANCE
	lod.MediumDistance     = s.ESP_MEDIUM_DISTANCE
	lod.OcclusionEnabled   = s.ESP_OCCLUSION
	lod.OcclusionFrequency = s.ESP_OCCLUSION_FREQUENCY

	syncTogglesInto(cfg.Flags.Near,   s, s.ESP_NEAR_FLAGS)
	syncTogglesInto(cfg.Flags.Medium, s, s.ESP_MEDIUM_FLAGS)
	syncTogglesInto(cfg.Flags.Far,    s, s.ESP_FAR_FLAGS)
	return cfg
end

function LimbExtender:_buildChamsConfig()
	local s = self._settings
	return {
		FillColor           = s.CHAMS_FILL_COLOR,
		OutlineColor        = s.CHAMS_OUTLINE_COLOR,
		FillTransparency    = s.CHAMS_FILL_TRANSPARENCY,
		OutlineTransparency = s.CHAMS_OUTLINE_TRANSPARENCY,
		DepthMode           = s.CHAMS_ALWAYS_ON_TOP and "AlwaysOnTop" or "Occluded",
	}
end

function LimbExtender:_buildManagerConfig()
	local s   = self._settings
	local cfg = {
		ON_CHARACTER_ADDED    = function(player, model, anchor, hum) self:_onTargetAdded(player, model, anchor, hum) end,
		ON_CHARACTER_REMOVING = function(_, model) self:_onTargetRemoved(model) end,
		ON_NPC_ADDED          = function(model, anchor, hum) self:_onTargetAdded(nil, model, anchor, hum) end,
		ON_NPC_REMOVING       = function(model) self:_onTargetRemoved(model) end,
		ON_LIMB_READY         = function(player, model, limb) self:_applyLimbs(player, model, limb) end,
		ON_LIMB_LOST          = function(player, model, limb) self:_removeLimbs(player, model, limb) end,
		ON_TARGET_REVIVED     = function(player, model, anchor, hum) self:_onTargetRevived(player, model, anchor, hum) end,
	}
	for key, meta in SCHEMA do
		if meta.manager then
			cfg[meta.manager] = s[key]
		end
	end
	return cfg
end

function LimbExtender:_syncDirectoriesFromManager()
	local dirs = self._manager:GetDirectories()
	if type(dirs) == "table" then
		self._settings.NPC_DIRECTORIES = table.clone(dirs)
	end
end

function LimbExtender.new(userSettings)
	local prevId  = beginElevated()
	local myEpoch = (limbData._createEpoch or 0) + 1
	limbData._createEpoch = myEpoch
	terminateExisting()

	local settings  = mergeSettings(userSettings)
	local failedSet = prefetchRemoteModules()
	if prevId == nil then
		prevId = beginElevated()
	end
	if limbData._createEpoch ~= myEpoch then
		endElevated(prevId)
		return false
	end

	local managerModule = ensureBundledModule("MANAGER")
	if limbData._createEpoch ~= myEpoch or not managerModule or not managerModule.Manager then
		endElevated(prevId)
		return false
	end

	terminateExisting()

	local playerCache = {}
	limbData.playerCache    = playerCache
	limbData.targetLimbName = settings.TARGET_LIMB

	local fallbackRefBindable = nil

	local self = setmetatable({
		_settings            = settings,
		_limbSizeVec         = resolveSizeVector(settings.LIMB_SIZE),
		_dynamicInterval     = resolveUpdateInterval(settings.DYNAMIC_SCALE_UPDATE_RATE),
		_playerCache         = playerCache,
		_trackedTargets      = {},
		_targetAnchors       = {},
		_targetHumanoids     = {},
		_cacheCount          = 0,
		_cacheList           = {},
		_cacheIndex          = {},
		_manager             = nil,
		_managerModule       = managerModule,
		_conns               = managerModule.ConnectionManager.new(),
		_ESP                 = nil,
		_espConfigCache      = nil,
		_CHAMS               = nil,
		_chamsActive         = false,
		_cachedChamsConfig   = nil,
		_originProviderFn    = nil,
		_running             = false,
		_destroyed           = false,
		_runId               = 0,
		_dirtyCosmetic       = false,
		_dirtyESP            = false,
		_dirtyCHAMS          = false,
		_suppressOnLimbLost  = false,
		_dirtyFlushAt        = 0,
		_cosmeticCursor      = 0,
		_nextChamsBudgetAt   = 0,
		_nextManagerStepAt   = 0,
		_pendingReenables    = {},
		_hbActive            = false,
		_wakeHeartbeatFn     = nil,
		_gameScriptFetched   = false,
		_fetchingGameScript  = false,
		_runningCustomSetup  = false,
		_customSetup         = nil,
		_customCleanup       = nil,
		_customDestroy       = nil,
		_customHitboxMode    = false,
		_customHitboxSync    = nil,
		_nextDynamicUpdate   = 0,
		_scaleCursor         = 1,
		_espRetryConns       = {},
		_customLocalChar     = nil,
		_sampleChar          = nil,
		_fallbackRefBindable = nil,
		ReferenceCharacterChanged = nil,
		_localChar           = nil,
		_localHRP            = nil,
		_chamsSourceKey      = nextChamsSourceKey(),
		_defaultTextResolver = nil,
		_terminateFn         = nil,
	}, LimbExtender)

	self._defaultTextResolver = function(model)
		return self:_resolveTargetLabel(model)
	end
	self._originProviderFn = function()
		return self:_getLocalPosition()
	end
	self._wakeHeartbeatFn = function()
		self:_syncHeartbeat()
	end

	local mgr = managerModule.Manager.new(self:_buildManagerConfig())
	self._manager = mgr
	if type(mgr.SetExternalPoller) == "function" then
		mgr:SetExternalPoller(true, self._wakeHeartbeatFn)
	end

	local terminateFn = function() self:Destroy() end
	self._terminateFn  = terminateFn
	limbData.terminate = terminateFn

	if type(mgr.OnReferenceCharacterChanged) == "function" then
		self.ReferenceCharacterChanged = mgr.ReferenceCharacterChanged
		self._conns:Connect(mgr.ReferenceCharacterChanged, function()
			self:_updateLocalCharacter()
		end, "MgrRef")
	else
		fallbackRefBindable = Instance.new("BindableEvent")
		self._fallbackRefBindable      = fallbackRefBindable
		self.ReferenceCharacterChanged = fallbackRefBindable.Event
	end

	self:_syncESP(failedSet)
	self:_syncChams(failedSet)
	self:_updateLocalCharacter()
	self:_initGameScript(failedSet)

	endElevated(prevId)
	return self
end

function LimbExtender:IsRunning()
	return self._running and not self._destroyed
end

function LimbExtender:SetLocalCharacter(model)
	if self._destroyed then return end
	if model ~= nil and (typeof(model) ~= "Instance" or not model.Parent) then
		model = nil
	end
	self._customLocalChar = model
	if self._manager and type(self._manager.SetLocalCharacter) == "function" then
		local prevId = beginElevated()
		self._manager:SetLocalCharacter(model)
		endElevated(prevId)
	end
	self:_updateLocalCharacter()
	if self._fallbackRefBindable and model then
		self._fallbackRefBindable:Fire(model)
	end
end

function LimbExtender:GetLocalCharacter()
	if self._destroyed then return nil end
	local char = self._localChar
	if char and char.Parent then
		return char
	end
	self:_updateLocalCharacter()
	return self._localChar
end

function LimbExtender:SetSampleCharacter(model)
	if self._destroyed then return end
	if model ~= nil and (typeof(model) ~= "Instance" or not model.Parent) then
		model = nil
	end
	self._sampleChar = model
	if self._manager and type(self._manager.SetSampleCharacter) == "function" then
		local prevId = beginElevated()
		self._manager:SetSampleCharacter(model)
		endElevated(prevId)
	elseif self._fallbackRefBindable and not self._localChar and model then
		self._fallbackRefBindable:Fire(model)
	end
end

function LimbExtender:GetReferenceCharacter()
	if self._destroyed then return nil end
	if self._manager and type(self._manager.GetReferenceCharacter) == "function" then
		local ref = self._manager:GetReferenceCharacter()
		if ref and ref.Parent then
			return ref
		end
	end
	local localChar = self:GetLocalCharacter()
	if localChar and localChar.Parent then
		return localChar
	end
	if self._sampleChar and self._sampleChar.Parent then
		return self._sampleChar
	end
	for char in self._trackedTargets do
		if char and char.Parent then
			return char
		end
	end
	return nil
end

function LimbExtender:OnReferenceCharacterChanged(callback)
	if self._destroyed or type(callback) ~= "function" then
		return nil
	end
	if self._manager and type(self._manager.OnReferenceCharacterChanged) == "function" then
		return self._manager:OnReferenceCharacterChanged(callback)
	end
	if self._fallbackRefBindable then
		return self._fallbackRefBindable.Event:Connect(callback)
	end
	return nil
end

function LimbExtender:Start()
	if self._destroyed or self._running then return end
	local prevId  = beginElevated()
	self._running = true
	self._runId   = self._runId + 1
	self._dirtyCosmetic = false

	self:_updateLocalCharacter()

	if self._dirtyESP then
		self._dirtyESP = false
		self:_syncESP()
	end
	if self._dirtyCHAMS then
		self._dirtyCHAMS = false
		self:_syncChams()
	end
	if not self._running or self._destroyed then
		endElevated(prevId)
		return
	end

	self._manager:Start()
	if self._ESP and self._settings.ESP then
		self._ESP:Start()
	end

	self._nextDynamicUpdate = self._dynamicInterval
	if self._settings.CHAMS and self._CHAMS and type(self._CHAMS.SetOriginProvider) == "function" then
		self._CHAMS.SetOriginProvider(self._originProviderFn)
	end
	if self._settings.CHAMS and self._CHAMS and type(self._CHAMS.SetExternalTicker) == "function" then
		self._CHAMS.SetExternalTicker(true, self._wakeHeartbeatFn)
	end

	self:_runGameScriptIfNeeded()

	if self._dirtyCosmetic or self._dirtyESP or self._dirtyCHAMS then
		self:_scheduleDirtyWork()
	else
		self:_syncHeartbeat()
	end
	endElevated(prevId)
end

function LimbExtender:Stop()
	if self._destroyed or not self._running then return end
	self._running = false
	self._runId   = self._runId + 1

	local prevId = beginElevated()
	if type(self._customCleanup) == "function" then
		pcall(self._customCleanup, self)
	end

	self._dirtyFlushAt   = 0
	self._cosmeticCursor = 0
	self._scaleCursor    = 1
	self:_stopAuxQueues()

	self._suppressOnLimbLost = true
	self._manager:Stop()
	self._suppressOnLimbLost = false

	if self._ESP then
		self._ESP:Stop()
	end

	self:_teardownAllTargets()
	if self._CHAMS then
		if type(self._CHAMS.SetExternalTicker) == "function" then
			self._CHAMS.SetExternalTicker(false)
		end
		if type(self._CHAMS.SetOriginProvider) == "function" then
			self._CHAMS.SetOriginProvider(nil)
		end
	end
	self:_syncHeartbeat()
	endElevated(prevId)
end

function LimbExtender:Toggle(state)
	if self._destroyed then return end
	if type(state) == "boolean" then
		if state then self:Start() else self:Stop() end
	else
		if self._running then self:Stop() else self:Start() end
	end
end

function LimbExtender:SetDynamicScale(enabled, rangeMult)
	if self._destroyed then return end
	local prevId = beginElevated()
	enabled = not not enabled

	local s           = self._settings
	local prevEnabled = s.DYNAMIC_SCALE_ENABLED
	s.DYNAMIC_SCALE_ENABLED = enabled
	if rangeMult ~= nil then
		s.DYNAMIC_SCALE_RANGE_MULT = tonumber(rangeMult) or s.DYNAMIC_SCALE_RANGE_MULT
	end

	self._scaleCursor       = 1
	self._nextDynamicUpdate = self._dynamicInterval

	if enabled then
		local mult = s.DYNAMIC_SCALE_RANGE_MULT or 1.0
		local list = self._cacheList
		for i = 1, self._cacheCount do
			recalcEntryDistFields(list[i], mult)
		end
	else
		local list = self._cacheList
		for i = 1, self._cacheCount do
			local entry = list[i]
			local limb  = entry.Limb
			local base  = entry.BaseTargetSize
			if limb and limb.Parent and base then
				writeLimbSize(entry, limb, base, "max", DYNAMIC_SCALE_STEPS)
			end
			entry._maxDistSq  = nil
			entry._minDistSq  = nil
			entry._rangeInvSq = nil
			entry._scaleStep  = nil
		end
	end

	if enabled ~= prevEnabled then
		self:_syncAllSizeWatchdogs(enabled)
	end
	self:_syncHeartbeat()
	endElevated(prevId)
end

function LimbExtender:_syncCustomHitboxState()
	if not self._customHitboxMode then return end
	if type(self._customHitboxSync) == "function" then
		pcall(self._customHitboxSync, self)
	end
	if self._ESP and type(self._ESP._resetBoundsCache) == "function" then
		self._ESP:_resetBoundsCache()
	end
end

function LimbExtender:Set(key, value)
	if self._destroyed then return end
	local meta = SCHEMA[key]
	if not meta then return end

	local s = self._settings
	if key == "DYNAMIC_SCALE_ENABLED" then
		local boolVal = not not value
		if s.DYNAMIC_SCALE_ENABLED == boolVal then return end
		self:SetDynamicScale(boolVal)
		return
	end

	if key == "LIMB_SIZE" then
		local nextVec = resolveSizeVector(value)
		s[key] = value
		if nextVec == self._limbSizeVec then return end
		self._limbSizeVec = nextVec
		if self._customHitboxMode then
			local prevId = beginElevated()
			self:_syncCustomHitboxState()
			endElevated(prevId)
			return
		end
		self._dirtyCosmetic = true
		self:_scheduleDirtyWork()
		return
	end

	if CLAMPED_UNIT_KEYS[key] and type(value) == "number" then
		value = math.clamp(value, 0, 1)
	end

	if meta.merge then
		if type(value) ~= "table" then return end
		if type(s[key]) ~= "table" then s[key] = {} end
		local changed = false
		for k, v in value do
			if s[key][k] ~= v then
				s[key][k] = v
				changed = true
			end
		end
		if not changed then return end
	elseif type(value) == "table" then
		if tablesShallowEqual(s[key], value) then return end
		s[key] = cloneDeep(value)
	else
		if s[key] == value then return end
		s[key] = value
	end

	local kind = meta.kind
	if kind == "manager" then
		local prevId = beginElevated()
		if key == "TARGET_LIMB" then
			limbData.targetLimbName = value
			if self._running and self._cacheCount > 0 then
				self:_restoreAllCachedLimbs()
			end
			self:_syncCustomHitboxState()
		end
		self._manager:Set(meta.manager, s[key])
		if key == "PLAYER_ENABLED" then
			self:_syncCustomHitboxState()
		end
		if (key == "PLAYER_ENABLED" or key == "NPC_ENABLED") and not s[key] then
			local wantPlayer = (key == "PLAYER_ENABLED")
			local toRemove   = nil
			for char, owner in self._trackedTargets do
				local isPlayer = (owner ~= false)
				if isPlayer == wantPlayer then
					if not toRemove then toRemove = {} end
					toRemove[#toRemove + 1] = char
				end
			end
			if toRemove then
				for i = 1, #toRemove do
					self:_onTargetRemoved(toRemove[i])
				end
			end
		end
		endElevated(prevId)
		return
	elseif kind == "dynamic" then
		if key == "DYNAMIC_SCALE_RANGE_MULT" then
			local mult = tonumber(value) or 1.0
			s[key] = mult
			if s.DYNAMIC_SCALE_ENABLED then
				local list = self._cacheList
				for i = 1, self._cacheCount do
					recalcEntryDistFields(list[i], mult)
				end
				self._nextDynamicUpdate = self._dynamicInterval
			end
		elseif key == "DYNAMIC_SCALE_UPDATE_RATE" then
			self._dynamicInterval = resolveUpdateInterval(value)
		end
		return
	elseif kind == "esp" then
		local directKey = ESP_DIRECT_KEY_MAP[key]
		if directKey and self._ESP and s.ESP then
			self._ESP:Set(directKey, s[key])
			return
		end
		self._dirtyESP = true
	elseif kind == "chams" then
		self._dirtyCHAMS = true
	else
		self._dirtyCosmetic = true
	end

	self:_scheduleDirtyWork()
end

function LimbExtender:Get(key)
	local val = self._settings[key]
	return type(val) == "table" and cloneDeep(val) or val
end

function LimbExtender:_callManager(method, ...)
	if self._destroyed or not self._manager then return nil end
	local fn = self._manager[method]
	if type(fn) ~= "function" then return nil end
	local prevId = beginElevated()
	local res    = fn(self._manager, ...)
	endElevated(prevId)
	return res
end

function LimbExtender:AddDirectory(dir)
	self:_callManager("AddDirectory", dir)
	if not self._destroyed then
		local prevId = beginElevated()
		self:_syncDirectoriesFromManager()
		endElevated(prevId)
	end
end

function LimbExtender:RemoveDirectory(dir)
	self:_callManager("RemoveDirectory", dir)
	if not self._destroyed then
		local prevId = beginElevated()
		self:_syncDirectoriesFromManager()
		endElevated(prevId)
	end
end

function LimbExtender:GetDirectories()
	local dirs = self:_callManager("GetDirectories")
	return type(dirs) == "table" and table.clone(dirs) or {}
end

function LimbExtender:RegisterPlayerCharacter(player, model)
	self:_callManager("RegisterPlayerCharacter", player, model)
end

function LimbExtender:UnregisterPlayerCharacter(player, model)
	self:_callManager("UnregisterPlayerCharacter", player, model)
end

function LimbExtender:SetTargetDead(model, isDead)
	self:_callManager("SetTargetDead", model, isDead)
end

function LimbExtender:ReevaluateNPC(model)
	self:_callManager("ReevaluateNPC", model)
end

function LimbExtender:ReevaluatePlayerFilters()
	self:_callManager("ReevaluatePlayerFilters")
end

function LimbExtender:NewConnectionManager()
	local mod = self._managerModule
	return mod and mod.ConnectionManager.new() or nil
end

function LimbExtender:NormalizeDirectoryPath(path)
	local mod = self._managerModule
	return mod and mod.NormalizeDirectoryPath(path) or tostring(path or "")
end

function LimbExtender:IsLiveInstance(inst)
	local mod = self._managerModule
	if mod and mod.IsLiveInstance then
		return mod.IsLiveInstance(inst)
	end
	return typeof(inst) == "Instance" and inst.Parent ~= nil and inst:IsDescendantOf(game)
end

function LimbExtender:Destroy()
	if self._destroyed then return end
	self:Stop()
	self._destroyed = true

	local prevId = beginElevated()
	if type(self._customDestroy) == "function" then
		pcall(self._customDestroy, self)
	end
	if self._conns then
		self._conns:Destroy()
	end
	self._hbActive = false
	if #self._pendingReenables > 0 then
		local leftover = table.clone(self._pendingReenables)
		table.clear(self._pendingReenables)
		if task.delay then
			task.delay(0.05, flushReenableBatches, leftover)
		else
			flushReenableBatches(leftover)
		end
	end
	if self._fallbackRefBindable then
		self._fallbackRefBindable:Destroy()
		self._fallbackRefBindable = nil
	end
	self.ReferenceCharacterChanged = nil

	self:_detachAllChams(true)
	self._cachedChamsConfig = nil
	self._CHAMS             = nil

	if self._ESP then
		self._ESP:Destroy()
		self._ESP = nil
	end

	if self._manager then
		if type(self._manager.SetExternalPoller) == "function" then
			self._manager:SetExternalPoller(false)
		end
		if type(self._manager.Destroy) == "function" then
			self._manager:Destroy()
		end
		self._manager = nil
	end

	if limbData.playerCache == self._playerCache then
		limbData.playerCache    = nil
		limbData.targetLimbName = nil
	end
	if limbData.terminate == self._terminateFn then
		limbData.terminate = nil
	end
	endElevated(prevId)
end

-- Connections / Init
if limbData._lpWaitConn and limbData._lpWaitConn.Connected then
	limbData._lpWaitConn:Disconnect()
end
limbData._lpWaitConn = nil

if not localPlayer then
	local conn
	conn = Players:GetPropertyChangedSignal("LocalPlayer"):Connect(function()
		localPlayer = Players.LocalPlayer
		if localPlayer and conn then
			conn:Disconnect()
			if limbData._lpWaitConn == conn then
				limbData._lpWaitConn = nil
			end
			conn = nil
		end
	end)
	limbData._lpWaitConn = conn
end

return setmetatable(LimbExtender, {
	__call = function(_, userSettings)
		return LimbExtender.new(userSettings)
	end,
})
end function __DARKLUA_BUNDLE_MODULES.f():typeof(__modImpl())local v=__DARKLUA_BUNDLE_MODULES.cache.f if not v then v={c=__modImpl()}__DARKLUA_BUNDLE_MODULES.cache.f=v end return v.c end end end
local cloneref  = type(cloneref) == "function" and cloneref or function(obj) return obj end
local globalEnv = type(getgenv) == "function" and getgenv() or _G

globalEnv.uiLE = globalEnv.uiLE or {}
local uiLE = globalEnv.uiLE

if uiLE.loading then return end
uiLE.loading = true

local function clearDropdownRefs()
	uiLE.targetLimbDropdown       = nil
	uiLE.whitelistTeamsDropdown   = nil
	uiLE.blacklistTeamsDropdown   = nil
	uiLE.whitelistPlayersDropdown = nil
	uiLE.blacklistPlayersDropdown = nil
	uiLE.npcDirsDropdown          = nil
end

local function destroyActiveUI()
	clearDropdownRefs()
	local oldActive = uiLE.activeUI
	uiLE.activeUI  = nil
	uiLE.uiLibrary = nil
	if oldActive and oldActive.Window then
		pcall(oldActive.Window.Unload, oldActive.Window)
	end
end

local okBoot, bootErr = pcall(function()
	-- Services
	local Players          = cloneref(game:GetService("Players"))
	local UserInputService = cloneref(game:GetService("UserInputService"))
	local TeamsService     = cloneref(game:GetService("Teams"))

	-- State (LocalPlayer)
	local localPlayer = Players.LocalPlayer
	local lpWaitConn  = nil
	if not localPlayer then
		lpWaitConn = Players:GetPropertyChangedSignal("LocalPlayer"):Connect(function()
			localPlayer = Players.LocalPlayer
			if localPlayer and lpWaitConn then
				lpWaitConn:Disconnect()
				lpWaitConn = nil
			end
		end)
	end

	-- Modules
	local LimbExtender = __DARKLUA_BUNDLE_MODULES.f()
	local http         = __DARKLUA_BUNDLE_MODULES.b()

	-- Constants / Config
	local RAYFIELD_URL           = "https://sirius.menu/gen2"
	local NO_TEAMS_PLACEHOLDER   = "(no teams found)"
	local NO_PLAYERS_PLACEHOLDER = "(no players online)"
	local NO_DIRS_PLACEHOLDER    = "(workspace fallback)"

	uiLE.limbExtender     = LimbExtender
	local prefetchedLibFn = http.FetchFn(RAYFIELD_URL)

	if not uiLE.limbExtender then return end

	if type(uiLE._cleanupScanners) == "function" then
		uiLE._cleanupScanners()
		uiLE._cleanupScanners = nil
	end

	destroyActiveUI()

	if uiLE.controller then
		pcall(uiLE.controller.Destroy, uiLE.controller)
		uiLE.controller = nil
	end

	local isPC = (function()
		local okPlat, platform = pcall(UserInputService.GetPlatform, UserInputService)
		if okPlat and platform then
			return platform == Enum.Platform.Windows
				or platform == Enum.Platform.OSX
				or platform == Enum.Platform.Linux
				or platform == Enum.Platform.UWP
		end
		return not UserInputService.TouchEnabled or UserInputService.KeyboardEnabled
	end)()

	local ctrl = uiLE.limbExtender.new(not isPC and { ESP = false } or nil)
	if not ctrl then return end
	uiLE.controller = ctrl

	local function isControllerRunning()
		if type(ctrl.IsRunning) == "function" then
			return ctrl:IsRunning()
		end
		return ctrl._running == true
	end

	local function setLodFlag(key, field, value)
		ctrl:Set(key, { [field] = value })
	end

	local function safeRefreshDropdown(dropdown, list, fallbackItem)
		if not dropdown then return end
		local opts = (#list > 0) and list or { fallbackItem }
		pcall(dropdown.Refresh, dropdown, opts)
	end

	local function mergeSavedStringsIntoOptions(baseList, listA, listB, placeholder)
		local out  = {}
		local seen = {}
		local function addList(list)
			if type(list) ~= "table" then return end
			for i = 1, #list do
				local item = list[i]
				if type(item) == "string" and item ~= "" and item ~= placeholder and not seen[item] then
					seen[item]    = true
					out[#out + 1] = item
				end
			end
		end
		addList(baseList)
		addList(listA)
		addList(listB)
		if #out == 0 then
			out[1] = placeholder
		end
		return out
	end

	local function normalizeSingleSelection(sel)
		if type(sel) == "table" then
			return sel[1]
		end
		return sel
	end

	local function normalizeMultiSelection(sel, placeholder)
		local out = {}
		if type(sel) == "table" then
			for i = 1, #sel do
				local item = sel[i]
				if type(item) == "string" and item ~= placeholder then
					out[#out + 1] = item
				end
			end
		elseif type(sel) == "string" and sel ~= placeholder then
			out[1] = sel
		end
		return out
	end

	local lowerCache = {}
	local function getLowerCached(str)
		local l = lowerCache[str]
		if not l then
			l = string.lower(str)
			lowerCache[str] = l
		end
		return l
	end

	local function ciComparator(a, b)
		return getLowerCached(a) < getLowerCached(b)
	end

	local function createListScanner(comparator, onRefresh)
		local scanner = {
			list   = {},
			set    = {},
			queued = false,
		}

		function scanner:RefreshNow()
			self.queued = false
			table.sort(self.list, comparator)
			onRefresh(self.list, self.set)
		end

		function scanner:Schedule()
			if self.queued then return end
			self.queued = true
			task.defer(function()
				self:RefreshNow()
			end)
		end

		function scanner:Insert(item)
			if not item or self.set[item] then return false end
			self.set[item] = true
			self.list[#self.list + 1] = item
			return true
		end

		function scanner:Register(item)
			if self:Insert(item) then
				self:Schedule()
			end
		end

		function scanner:Unregister(item)
			if not item or not self.set[item] then return false end
			self.set[item] = nil
			local idx = table.find(self.list, item)
			if idx then
				table.remove(self.list, idx)
				self:Schedule()
			end
			return true
		end

		function scanner:Clear()
			table.clear(self.list)
			table.clear(self.set)
		end

		return scanner
	end

	local limbPriorityCache = {}
	local lastScannedChar   = nil

	local LIMB_PRIORITY = {
		"Head", "HumanoidRootPart", "UpperTorso", "LowerTorso", "Torso",
		"LeftUpperArm", "LeftLowerArm", "LeftHand", "RightUpperArm", "RightLowerArm", "RightHand",
		"Left Arm", "Right Arm",
		"LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "RightUpperLeg", "RightLowerLeg", "RightFoot",
		"Left Leg", "Right Leg",
	}

	local limbPriorityLower = {}
	for i = 1, #LIMB_PRIORITY do
		limbPriorityLower[i] = string.lower(LIMB_PRIORITY[i])
	end

	local function getLimbPriority(name)
		local cached = limbPriorityCache[name]
		if cached then return cached end
		local lower = getLowerCached(name)
		for index = 1, #limbPriorityLower do
			if string.find(lower, limbPriorityLower[index], 1, true) then
				limbPriorityCache[name] = index
				return index
			end
		end
		limbPriorityCache[name] = math.huge
		return math.huge
	end

	local function limbComparator(a, b)
		local pa = getLimbPriority(a)
		local pb = getLimbPriority(b)
		if pa ~= pb then return pa < pb end
		return getLowerCached(a) < getLowerCached(b)
	end

	local limbScanner = createListScanner(limbComparator, function(list, set)
		local currentTarget = ctrl:Get("TARGET_LIMB")
		if type(currentTarget) == "string" and currentTarget ~= "" and not set[currentTarget] then
			local withCurrent = table.clone(list)
			table.insert(withCurrent, 1, currentTarget)
			safeRefreshDropdown(uiLE.targetLimbDropdown, withCurrent, currentTarget)
			return
		end
		safeRefreshDropdown(uiLE.targetLimbDropdown, list, currentTarget or "Head")
	end)

	local function resolveValidLimbPath(part, character)
		local parent = part.Parent
		if parent == character then
			return part.Name
		end
		local path = part.Name
		while parent and parent ~= character do
			if parent:IsA("Accoutrement") or parent:IsA("Tool") then
				return nil
			end
			path   = parent.Name .. "." .. path
			parent = parent.Parent
		end
		if parent ~= character then
			return nil
		end
		return path
	end

	local scannerConns = ctrl:NewConnectionManager()

	local function scanCharacter(character)
		if character and character == lastScannedChar and character.Parent ~= nil then
			return
		end
		scannerConns:Disconnect("CharDesc")
		lastScannedChar = character
		if not character then return end

		limbScanner:Clear()

		local nodeStack   = { character }
		local prefixStack = { "" }
		local top         = 1

		while top > 0 do
			local node   = nodeStack[top]
			local prefix = prefixStack[top]
			nodeStack[top]   = nil
			prefixStack[top] = nil
			top              = top - 1

			local children = node:GetChildren()
			for i = 1, #children do
				local child = children[i]
				if not child:IsA("Accoutrement") and not child:IsA("Tool") then
					local isPart      = child:IsA("BasePart")
					local isContainer = isPart or child:IsA("Model") or child:IsA("Folder")
					if isContainer then
						local fullPath = prefix == "" and child.Name or (prefix .. "." .. child.Name)
						if isPart then
							limbScanner:Insert(fullPath)
						end
						top              = top + 1
						nodeStack[top]   = child
						prefixStack[top] = fullPath
					end
				end
			end
		end

		limbScanner:RefreshNow()

		scannerConns:Connect(character.DescendantAdded, function(desc)
			if not character.Parent or not desc:IsA("BasePart") then return end
			if desc.Parent == character and limbScanner.set[desc.Name] then return end
			local path = resolveValidLimbPath(desc, character)
			if path then
				limbScanner:Register(path)
			end
		end, "CharDesc")
	end

	local function initializeLimbScanning()
		scannerConns:Disconnect("CharAdded")
		scannerConns:Disconnect("CharDesc")
		lastScannedChar = nil
		local refSig = ctrl.ReferenceCharacterChanged
		if typeof(refSig) == "RBXScriptSignal" then
			scannerConns:Connect(refSig, scanCharacter, "CharAdded")
			local current = ctrl:GetReferenceCharacter()
			if current then
				scanCharacter(current)
			end
		elseif localPlayer then
			scannerConns:Connect(localPlayer.CharacterAdded, scanCharacter, "CharAdded")
			if localPlayer.Character then
				scanCharacter(localPlayer.Character)
			end
		end
	end

	local teamScanner = createListScanner(ciComparator, function(list)
		safeRefreshDropdown(uiLE.whitelistTeamsDropdown, list, NO_TEAMS_PLACEHOLDER)
		safeRefreshDropdown(uiLE.blacklistTeamsDropdown, list, NO_TEAMS_PLACEHOLDER)
	end)

	local function initializeTeamScanning()
		scannerConns:Disconnect("TeamsAdded")
		scannerConns:Disconnect("TeamsRemoved")
		teamScanner:Clear()
		local children = TeamsService:GetChildren()
		for i = 1, #children do
			local team = children[i]
			if team.ClassName == "Team" then
				teamScanner:Insert(team.Name)
			end
		end
		teamScanner:RefreshNow()
		scannerConns:Connect(TeamsService.ChildAdded, function(child)
			if child.ClassName == "Team" then teamScanner:Register(child.Name) end
		end, "TeamsAdded")
		scannerConns:Connect(TeamsService.ChildRemoved, function(child)
			if child.ClassName == "Team" then teamScanner:Unregister(child.Name) end
		end, "TeamsRemoved")
	end

	local nameToUserId = {}
	local userIdToName = {}

	local playerScanner = createListScanner(ciComparator, function(list)
		safeRefreshDropdown(uiLE.whitelistPlayersDropdown, list, NO_PLAYERS_PLACEHOLDER)
		safeRefreshDropdown(uiLE.blacklistPlayersDropdown, list, NO_PLAYERS_PLACEHOLDER)
	end)

	local function insertPlayer(player)
		if not player or player.ClassName ~= "Player" then return false end
		local name = player.Name
		if nameToUserId[name] then return false end
		nameToUserId[name]          = player.UserId
		userIdToName[player.UserId] = name
		return playerScanner:Insert(name)
	end

	local function initializePlayerScanning()
		scannerConns:Disconnect("PlayerAdded")
		scannerConns:Disconnect("PlayerRemoving")
		playerScanner:Clear()
		table.clear(nameToUserId)
		table.clear(userIdToName)
		local lp   = localPlayer
		local list = Players:GetPlayers()
		for i = 1, #list do
			if list[i] ~= lp then
				insertPlayer(list[i])
			end
		end
		playerScanner:RefreshNow()
		scannerConns:Connect(Players.PlayerAdded, function(player)
			if player ~= localPlayer and insertPlayer(player) then
				playerScanner:Schedule()
			end
		end, "PlayerAdded")
		scannerConns:Connect(Players.PlayerRemoving, function(player)
			if not player or player.ClassName ~= "Player" then return end
			local name = player.Name
			if not nameToUserId[name] then return end
			nameToUserId[name]          = nil
			userIdToName[player.UserId] = nil
			playerScanner:Unregister(name)
		end, "PlayerRemoving")
	end

	uiLE._cleanupScanners = function()
		if lpWaitConn and lpWaitConn.Connected then
			lpWaitConn:Disconnect()
		end
		lpWaitConn = nil
		scannerConns:Destroy()
		lastScannedChar = nil
	end

	local function unloadAll()
		if type(uiLE._cleanupScanners) == "function" then
			uiLE._cleanupScanners()
			uiLE._cleanupScanners = nil
		end
		table.clear(lowerCache)
		table.clear(limbPriorityCache)
		destroyActiveUI()
		if uiLE.controller then
			pcall(uiLE.controller.Destroy, uiLE.controller)
			uiLE.controller = nil
		end
	end

	local LOADING_SUBTITLES = {
			"ESMIRINGHOY",
			"im filipino how could you tell",
			"goddamn discrete structures",
			"KING ON TOP🤙",
			"im a stupid skid",
			"ching chang chong",
			"jenson's huang",
			"ts so overrated",
			"yall this script is 3 years old",
	}
	local THEMES_V2      = { "default", "cobalt", "ember", "amethyst", "frost", "rose" }
	local TRACER_ORIGINS = { "Bottom", "Center", "Mouse", "Top" }
	local DEATH_METHODS  = {
		{ label = "Health",        value = "Health" },
		{ label = "Humanoid.Died", value = "Died"   },
	}
	local NPC_DETECTION_MODES = {
		{ label = "Humanoid Only",       value = "Humanoid" },
		{ label = "Smart (No-Humanoid)", value = "Smart"    },
		{ label = "All (Dirs Only)",     value = "All"      },
	}
	local TEAM_MODES = {
		{ label = "None",           value = "none"      },
		{ label = "Different Team", value = "different" },
		{ label = "Same Team",      value = "same"      },
		{ label = "Whitelist",      value = "whitelist" },
		{ label = "Blacklist",      value = "blacklist" },
	}
	local LOD_TIERS = {
		{ label = "Near",   key = "ESP_NEAR_FLAGS"   },
		{ label = "Medium", key = "ESP_MEDIUM_FLAGS" },
		{ label = "Far",    key = "ESP_FAR_FLAGS"    },
	}
	local LOD_FEATURES = {
		{ name = "2D Box",     field = "Box"      },
		{ name = "3D Box",     field = "Box3D"    },
		{ name = "Tracer",     field = "Tracer"   },
		{ name = "Skeleton",   field = "Skeleton" },
		{ name = "Health", field = "Health"   },
		{ name = "Label",      field = "Label"    },
	}

	local function notifyActiveUI(title, content, duration, useToast)
		local active = uiLE.activeUI
		local w      = active and active.Window
		if not w or w.unloaded then return end
		if useToast and type(w.Toast) == "function" then
			pcall(w.Toast, w, { title = title, subtitle = content, duration = duration or 3.5 })
		elseif type(w.Notify) == "function" then
			pcall(w.Notify, w, { title = title, content = content, duration = duration or 4 })
		end
	end

	local function buildLabeledDropdownOptions(defs, savedValue, fallbackLabel)
		local options      = table.create(#defs)
		local labelToValue = {}
		local defaultLabel = fallbackLabel
		for i = 1, #defs do
			local pair = defs[i]
			options[i]               = pair.label
			labelToValue[pair.label] = pair.value
			if pair.value == savedValue then
				defaultLabel = pair.label
			end
		end
		return options, labelToValue, defaultLabel
	end

	local function trimPatternInput(text)
		return type(text) == "string" and string.match(text, "^%s*(.-)%s*$") or ""
	end

	local function buildUI()
		local libFn = prefetchedLibFn or http.FetchFn(RAYFIELD_URL)
		if not libFn then return end
		prefetchedLibFn = libFn

		destroyActiveUI()
		globalEnv.RAYFIELD_SECURE = true

		local okRun, Rayfield = pcall(libFn)
		if not (okRun and Rayfield) then
			error("Failed to initialize Rayfield Gen2")
		end
		uiLE.uiLibrary = Rayfield

		local Window = Rayfield:CreateWindow({
			name          ="GREMY HUB",
			subtitle      = LOADING_SUBTITLES[math.random(#LOADING_SUBTITLES)],
			theme         = "default",
			sidebarLayout = true,
			configuration = {
				autoSave     = true,
				autoLoad     = true,
				fileName     = "Configuration",
				customFolder = "LimbExtenderConfigs",
			},
		})
		uiLE.uiLibrary.Window = Window
		uiLE.activeUI         = { Window = Window }

		local thisUI             = uiLE.activeUI
		local bootingUI          = true
		local pendingModifyLimbs = nil
		local reconcileLodFn     = nil
		local loadDepth          = 0

		local function flushBootAndConfig()
			if uiLE.activeUI ~= thisUI or ctrl._destroyed then return end
			if loadDepth > 0 then return end
			bootingUI = false
			if reconcileLodFn then
				reconcileLodFn()
			end
			if pendingModifyLimbs ~= nil then
				local want = pendingModifyLimbs
				pendingModifyLimbs = nil
				ctrl:Toggle(want)
			end
		end

		local origLoad = Window.Load
		if type(origLoad) == "function" then
			Window.Load = function(win, ...)
				if win == Window then
					loadDepth = loadDepth + 1
					bootingUI = true
					local ok, res = pcall(origLoad, win, ...)
					loadDepth = loadDepth - 1
					task.defer(flushBootAndConfig)
					if not ok then
						error(res)
					end
					return res
				end
				return origLoad(win, ...)
			end
		end

		local origShow = Window.Show
		if type(origShow) == "function" then
			Window.Show = function(win, ...)
				if win == Window and bootingUI then
					task.defer(flushBootAndConfig)
				end
				return origShow(win, ...)
			end
		end

		local function setElementLocked(handle, locked, reason)
			if not handle then return end
			if locked and type(handle.Lock) == "function" then
				pcall(handle.Lock, handle, reason)
			elseif not locked and type(handle.Unlock) == "function" then
				pcall(handle.Unlock, handle)
			end
		end

		local function createToggle(tab, name, flag, default, customCallback, description)
			local saved = ctrl:Get(flag)
			local value = saved ~= nil and (saved == true) or (default == true)
			return tab:CreateToggle({
				name        = name,
				description = description,
				flag        = flag,
				value       = value,
				callback    = customCallback or function(v) ctrl:Set(flag, v) end,
			})
		end

		local function createSlider(tab, name, flag, range, increment, suffix, default, description, customCallback)
			local saved = ctrl:Get(flag)
			local value = saved ~= nil and saved or (default ~= nil and default or range[1])
			return tab:CreateSlider({
				name        = name,
				description = description,
				flag        = flag,
				value       = value,
				range       = range,
				increment   = increment,
				suffix      = suffix or "",
				callback    = customCallback or function(v) ctrl:Set(flag, v) end,
			})
		end

		local function createColorPicker(tab, name, flag, description)
			return tab:CreateColorPicker({
				name        = name,
				description = description,
				flag        = flag,
				color       = ctrl:Get(flag) or Color3.new(1, 1, 1),
				callback    = function(v) ctrl:Set(flag, v) end,
			})
		end

		local function createDropdown(tab, name, flag, options, defaultOption, multi, callback, placeholder, description)
			local wrappedCb = multi
				and function(sel) callback(normalizeMultiSelection(sel, placeholder)) end
				or  function(sel) callback(normalizeSingleSelection(sel)) end
			return tab:CreateDropdown({
				name        = name,
				description = description,
				flag        = flag,
				options     = options,
				value       = defaultOption,
				multiSelect = multi or false,
				callback    = wrappedCb,
			})
		end

		local function createToggleRow(tab, items)
			local handles   = table.create(#items)
			local container = tab
			if type(tab.CreateGroup) == "function" then
				local okGrp, grp = pcall(tab.CreateGroup, tab, { direction = "row" })
				if okGrp and grp and type(grp.CreateToggle) == "function" then
					container = grp
				end
			end
			for i = 1, #items do
				local item = items[i]
				handles[i] = createToggle(container, item.name, item.flag, item.default, item.callback, item.description)
			end
			return handles
		end

		local function createButtonRow(tab, buttons)
			local container = tab
			if type(tab.CreateGroup) == "function" then
				local okGrp, grp = pcall(tab.CreateGroup, tab, { direction = "row" })
				if okGrp and grp and type(grp.CreateButton) == "function" then
					container = grp
				end
			end
			for i = 1, #buttons do
				container:CreateButton(buttons[i])
			end
		end

		local function createLodMatrix(tab)
			local okRow, rowGrp = pcall(tab.CreateGroup, tab, { direction = "row" })
			if not (okRow and rowGrp and type(rowGrp.CreateGroup) == "function") then return end
			for i = 1, #LOD_TIERS do
				local tier      = LOD_TIERS[i]
				local key       = tier.key
				local tierFlags = ctrl:Get(key)
				local hasTable  = type(tierFlags) == "table"
				local okCol, colGrp = pcall(rowGrp.CreateGroup, rowGrp, { direction = "column" })
				if okCol and colGrp and type(colGrp.CreateToggle) == "function" then
					colGrp:CreateSection({ name = tier.label })
					for j = 1, #LOD_FEATURES do
						local feature = LOD_FEATURES[j]
						local field   = feature.field
						createToggle(
							colGrp,
							feature.name,
							key .. "_" .. field,
							hasTable and tierFlags[field] == true,
							function(v) setLodFlag(key, field, v) end
						)
					end
				end
			end
		end

		local Tabs = {}

		-- Extender
		Window:CreateSection({ name = "Extender" })
		Tabs.Hitbox  = Window:CreateTab({ name = "Hitbox" })
		Tabs.Players = Window:CreateTab({ name = "Players" })
		Tabs.NPCs    = Window:CreateTab({ name = "NPCs" })

		-- Hitbox tab
		Tabs.Hitbox:CreateSection({ name = "Control" })

		local modifyLimbsToggle = createToggle(
			Tabs.Hitbox,
			"Modify Limbs",
			"ModifyLimbs",
			isControllerRunning(),
			function(v)
				local want = (v == true)
				if bootingUI then
					pendingModifyLimbs = want
					return
				end
				ctrl:Toggle(want)
			end
		)

		Tabs.Hitbox:CreateKeybind({
			name     = "Toggle Keybind",
			flag     = "ToggleKeybind",
			value    = Enum.KeyCode.L,
			hold     = false,
			callback = function()
				local current   = (bootingUI and pendingModifyLimbs ~= nil) and pendingModifyLimbs or isControllerRunning()
				local nextState = not current
				if bootingUI then
					pendingModifyLimbs = nextState
				end
				if modifyLimbsToggle then
					if type(modifyLimbsToggle.Set) == "function" then
						modifyLimbsToggle:Set(nextState)
					elseif type(modifyLimbsToggle.SetValue) == "function" then
						modifyLimbsToggle:SetValue(nextState)
					end
				end
				if not bootingUI and isControllerRunning() ~= nextState then
					ctrl:Toggle(nextState)
				end
			end,
		})

		Tabs.Hitbox:CreateSection({ name = "Limb" })
		local currentTargetLimb = ctrl:Get("TARGET_LIMB") or "Head"
		local existingLimbs     = #limbScanner.list > 0 and table.clone(limbScanner.list) or { currentTargetLimb }
		if not limbScanner.set[currentTargetLimb] and existingLimbs[1] ~= currentTargetLimb then
			table.insert(existingLimbs, 1, currentTargetLimb)
		end
		uiLE.targetLimbDropdown = createDropdown(Tabs.Hitbox, "Target Limb", "TARGET_LIMB",
			existingLimbs, currentTargetLimb, false, function(selected)
				if type(selected) == "string" and selected ~= "" then
					ctrl:Set("TARGET_LIMB", selected)
				end
			end)
		createSlider(Tabs.Hitbox, "Limb Size", "LIMB_SIZE", { 1, 30 }, 0.5, "", 15)
		createSlider(Tabs.Hitbox, "Limb Transparency", "LIMB_TRANSPARENCY", { 0, 1 }, 0.05, "", 0.7)
		createToggle(Tabs.Hitbox, "Limb CanTouch", "LIMB_CAN_TOUCH", false)

		Tabs.Hitbox:CreateDivider({ text = "Scaling" })
		Tabs.Hitbox:CreateSection({ name = "Proximity Shrink" })
		local shrinkRangeSlider, shrinkRateSlider
		local function syncShrinkLocks(enabled)
			setElementLocked(shrinkRangeSlider, not enabled, "Enable Proximity Shrink")
			setElementLocked(shrinkRateSlider, not enabled, "Enable Proximity Shrink")
		end
		createToggle(Tabs.Hitbox, "Shrink Enabled", "DYNAMIC_SCALE_ENABLED", true, function(v)
			ctrl:Set("DYNAMIC_SCALE_ENABLED", v)
			syncShrinkLocks(v == true)
		end, "Automatically scale down extended limbs when targets get close")
		shrinkRangeSlider = createSlider(Tabs.Hitbox, "Shrink Range", "DYNAMIC_SCALE_RANGE_MULT", { 0.2, 5 }, 0.1, "x", 1.5, "Multiplier on limb size controlling when shrink begins")
		shrinkRateSlider  = createSlider(Tabs.Hitbox, "Update Rate", "DYNAMIC_SCALE_UPDATE_RATE", { 5, 60 }, 1, "Hz", 8, "How often proximity scaling recalculates per second")
		syncShrinkLocks(ctrl:Get("DYNAMIC_SCALE_ENABLED") ~= false)

		Tabs.Hitbox:CreateDivider({ text = "Targeting" })
		Tabs.Hitbox:CreateSection({ name = "Target Rules" })
		local deathMethodDropdown
		local function syncDeathLock(enabled)
			setElementLocked(deathMethodDropdown, not enabled, "Enable Ignore Dead Targets")
		end
		createToggleRow(Tabs.Hitbox, {
			{ name = "ForceField Check",    flag = "FORCEFIELD_CHECK",       default = false },
			{
				name     = "Ignore Dead Targets",
				flag     = "STOP_TRACKING_ON_DEATH",
				default  = true,
				callback = function(v)
					ctrl:Set("STOP_TRACKING_ON_DEATH", v)
					syncDeathLock(v == true)
				end,
			},
		})

		local deathMethodOptions, deathOptionToMethod, defaultDeathLabel = buildLabeledDropdownOptions(
			DEATH_METHODS, ctrl:Get("DEATH_DETECT_METHOD") or "Health", "Health"
		)
		deathMethodDropdown = createDropdown(Tabs.Hitbox, "Death Detection", "DEATH_DETECT_METHOD", deathMethodOptions, defaultDeathLabel, false, function(selected)
			ctrl:Set("DEATH_DETECT_METHOD", deathOptionToMethod[selected] or "Health")
		end, nil, "Choose whether dead targets are detected via Health == 0 or Humanoid.Died")
		syncDeathLock(ctrl:Get("STOP_TRACKING_ON_DEATH") ~= false)

		-- Players tab
		Tabs.Players:CreateSection({ name = "Players" })
		createToggle(Tabs.Players, "Players", "PLAYER_ENABLED", true)
		if #playerScanner.list == 0 and next(nameToUserId) == nil then
			initializePlayerScanning()
		end

		local function filterOnlinePlayerNames(entryList)
			if type(entryList) ~= "table" then return {} end
			local names, seen = {}, {}
			for i = 1, #entryList do
				local item = entryList[i]
				local name = type(item) == "number" and userIdToName[item]
					or (type(item) == "string" and nameToUserId[item] ~= nil and item or nil)
				if name and not seen[name] then
					seen[name] = true
					names[#names + 1] = name
				end
			end
			return names
		end

		local function buildUpdatedPlayerEntries(selectedNames)
			local entries, seenIds = {}, {}
			for i = 1, #selectedNames do
				local name = selectedNames[i]
				local uid  = nameToUserId[name]
				if uid then
					if not seenIds[uid] then
						seenIds[uid] = true
						entries[#entries + 1] = uid
					end
				elseif type(name) == "string" and name ~= "" and name ~= NO_PLAYERS_PLACEHOLDER then
					entries[#entries + 1] = name
				end
			end
			return entries
		end

		local savedPlayerWhitelistNames = filterOnlinePlayerNames(ctrl:Get("PLAYER_WHITELIST"))
		local savedPlayerBlacklistNames = filterOnlinePlayerNames(ctrl:Get("PLAYER_BLACKLIST"))
		local playerOptions             = #playerScanner.list > 0 and table.clone(playerScanner.list) or { NO_PLAYERS_PLACEHOLDER }

		uiLE.whitelistPlayersDropdown = createDropdown(Tabs.Players, "Whitelist Players", "PLAYER_WHITELIST_DROPDOWN",
			playerOptions, savedPlayerWhitelistNames, true, function(selectedNames)
				ctrl:Set("PLAYER_WHITELIST", buildUpdatedPlayerEntries(selectedNames))
			end, NO_PLAYERS_PLACEHOLDER)

		uiLE.blacklistPlayersDropdown = createDropdown(Tabs.Players, "Blacklist Players", "PLAYER_BLACKLIST_DROPDOWN",
			playerOptions, savedPlayerBlacklistNames, true, function(selectedNames)
				ctrl:Set("PLAYER_BLACKLIST", buildUpdatedPlayerEntries(selectedNames))
			end, NO_PLAYERS_PLACEHOLDER)

		Tabs.Players:CreateSection({ name = "Teams" })
		local function syncTeamLocks(mode)
			setElementLocked(uiLE.whitelistTeamsDropdown, mode ~= "whitelist", "Set Team Filter to Whitelist")
			setElementLocked(uiLE.blacklistTeamsDropdown, mode ~= "blacklist", "Set Team Filter to Blacklist")
		end
		local teamModeOptions, teamOptionToMode, defaultTeamLabel = buildLabeledDropdownOptions(
			TEAM_MODES, ctrl:Get("TEAM_MODE") or "none", "None"
		)
		createDropdown(Tabs.Players, "Team Filter", "TEAM_MODE", teamModeOptions, defaultTeamLabel, false, function(selected)
			local mode = teamOptionToMode[selected] or "none"
			ctrl:Set("TEAM_MODE", mode)
			syncTeamLocks(mode)
		end, nil, "Filter targets by team relation, whitelist, or blacklist")

		local savedTeamWhitelist = ctrl:Get("TEAM_WHITELIST") or {}
		local savedTeamBlacklist = ctrl:Get("TEAM_BLACKLIST") or {}
		local teamOptions        = mergeSavedStringsIntoOptions(
			teamScanner.list, savedTeamWhitelist, savedTeamBlacklist, NO_TEAMS_PLACEHOLDER
		)

		uiLE.whitelistTeamsDropdown = createDropdown(Tabs.Players, "Whitelist Teams", "TEAM_WHITELIST_DROPDOWN",
			teamOptions, savedTeamWhitelist, true, function(selected)
				ctrl:Set("TEAM_WHITELIST", selected)
			end, NO_TEAMS_PLACEHOLDER)

		uiLE.blacklistTeamsDropdown = createDropdown(Tabs.Players, "Blacklist Teams", "TEAM_BLACKLIST_DROPDOWN",
			teamOptions, savedTeamBlacklist, true, function(selected)
				ctrl:Set("TEAM_BLACKLIST", selected)
			end, NO_TEAMS_PLACEHOLDER)
		syncTeamLocks(ctrl:Get("TEAM_MODE") or "none")

		-- NPCs tab
		Tabs.NPCs:CreateSection({ name = "Detection" })
		createToggle(Tabs.NPCs, "NPCs", "NPC_ENABLED", false)

		local npcDetectOptions, npcDetectOptionToMode, defaultNpcDetectLabel = buildLabeledDropdownOptions(
			NPC_DETECTION_MODES, ctrl:Get("NPC_DETECTION_MODE") or "Humanoid", "Humanoid Only"
		)
		createDropdown(Tabs.NPCs, "NPC Detection", "NPC_DETECTION_MODE", npcDetectOptions, defaultNpcDetectLabel, false, function(selected)
			ctrl:Set("NPC_DETECTION_MODE", npcDetectOptionToMode[selected] or "Humanoid")
		end, nil, "Choose how NPCs are detected: Humanoid Only, Smart heuristics, or All models in explicit NPC Directories")

		Tabs.NPCs:CreateSection({ name = "Directories" })
		local knownNpcDirs   = {}
		local syncingNpcDirs = false

		local function getStringDirectories()
			local raw = ctrl:GetDirectories()
			local out = {}
			for i = 1, #raw do
				if type(raw[i]) == "string" and raw[i] ~= "" then
					out[#out + 1] = raw[i]
				end
			end
			return out
		end

		local function addKnownNpcDir(dir)
			if type(dir) == "string" and dir ~= "" and not table.find(knownNpcDirs, dir) then
				knownNpcDirs[#knownNpcDirs + 1] = dir
			end
		end

		local initialNpcDirs = getStringDirectories()
		for i = 1, #initialNpcDirs do
			addKnownNpcDir(initialNpcDirs[i])
		end

		local function syncNpcDirDropdown()
			if not uiLE.npcDirsDropdown then return end
			local active = getStringDirectories()
			for i = 1, #active do
				addKnownNpcDir(active[i])
			end
			local opts = (#knownNpcDirs > 0) and knownNpcDirs or { NO_DIRS_PLACEHOLDER }
			local sel  = (#active > 0) and active or { NO_DIRS_PLACEHOLDER }

			syncingNpcDirs = true
			pcall(uiLE.npcDirsDropdown.Refresh, uiLE.npcDirsDropdown, opts)
			if type(uiLE.npcDirsDropdown.Set) == "function" then
				pcall(uiLE.npcDirsDropdown.Set, uiLE.npcDirsDropdown, sel)
			end
			syncingNpcDirs = false
		end

		local npcDirOptions = #knownNpcDirs > 0 and knownNpcDirs or { NO_DIRS_PLACEHOLDER }
		local npcDirDefault = #initialNpcDirs > 0 and initialNpcDirs or { NO_DIRS_PLACEHOLDER }
		uiLE.npcDirsDropdown = createDropdown(Tabs.NPCs, "NPC Directories", nil,
			npcDirOptions, npcDirDefault, true, function(selected)
				if syncingNpcDirs then return end
				local chosen    = type(selected) == "table" and selected or {}
				local chosenSet = {}
				for i = 1, #chosen do chosenSet[chosen[i] ] = true end

				local current    = getStringDirectories()
				local currentSet = {}
				for i = 1, #current do currentSet[current[i] ] = true end

				for i = 1, #current do
					if not chosenSet[current[i] ] then ctrl:RemoveDirectory(current[i]) end
				end
				for i = 1, #chosen do
					if not currentSet[chosen[i] ] then ctrl:AddDirectory(chosen[i]) end
				end

				if #chosen == 0 and #knownNpcDirs == 0 and type(uiLE.npcDirsDropdown.Set) == "function" then
					syncingNpcDirs = true
					pcall(uiLE.npcDirsDropdown.Set, uiLE.npcDirsDropdown, { NO_DIRS_PLACEHOLDER })
					syncingNpcDirs = false
				end
			end, NO_DIRS_PLACEHOLDER, "Checked folders are actively scanned; uncheck all for workspace fallback")

		local addNpcDirInput
		local clearingNpcDirInput = false
		local function clearAddNpcDirInput()
			if addNpcDirInput and type(addNpcDirInput.Set) == "function" then
				clearingNpcDirInput = true
				pcall(addNpcDirInput.Set, addNpcDirInput, "")
				clearingNpcDirInput = false
			end
		end

		addNpcDirInput = Tabs.NPCs:CreateInput({
			name        = "Add NPC Directory",
			description = "Dot-separated path to an NPC container (e.g. Workspace.NPCs)",
			value       = "",
			placeholder = "e.g. Workspace.NPCs",
			callback    = function(text)
				if clearingNpcDirInput then return end
				local trimmed = trimPatternInput(text)
				if trimmed == "" then return end
				local norm = ctrl:NormalizeDirectoryPath(trimmed)
				if norm == "" then
					notifyActiveUI("NPC Directory", "Invalid directory path", 3, true)
					return
				end
				if table.find(getStringDirectories(), norm) then
					clearAddNpcDirInput()
					notifyActiveUI("NPC Directory", "Already active: " .. norm, 3, true)
					return
				end
				addKnownNpcDir(norm)
				ctrl:AddDirectory(norm)
				syncNpcDirDropdown()
				clearAddNpcDirInput()
				notifyActiveUI("NPC Directory", "Added " .. norm, 3, true)
			end,
		})

		createButtonRow(Tabs.NPCs, {
			{
				name        = "Remove Selected Directories",
				description = "Delete checked folders from the NPC directory list",
				callback    = function()
					local active = getStringDirectories()
					if #active == 0 then
						notifyActiveUI("NPC Directory", "No active directories selected to remove", 3, true)
						return
					end
					local removeSet = {}
					for i = 1, #active do
						removeSet[active[i] ] = true
						ctrl:RemoveDirectory(active[i])
					end
					for i = #knownNpcDirs, 1, -1 do
						if removeSet[knownNpcDirs[i] ] then
							table.remove(knownNpcDirs, i)
						end
					end
					syncNpcDirDropdown()
					notifyActiveUI("NPC Directory", "Removed " .. tostring(#active) .. " directory(s)", 3, true)
				end,
			},
			{
				name        = "Clear Custom Directories",
				description = "Reset NPC scan list back to workspace fallback",
				callback    = function()
					local dirs = getStringDirectories()
					if #dirs == 0 and #knownNpcDirs == 0 then
						syncNpcDirDropdown()
						notifyActiveUI("NPC Directory", "No custom directories to clear", 3, true)
						return
					end
					for i = 1, #dirs do
						ctrl:RemoveDirectory(dirs[i])
					end
					table.clear(knownNpcDirs)
					syncNpcDirDropdown()
					notifyActiveUI("NPC Directory", "Cleared custom NPC directories", 3, true)
				end,
			},
		})

		-- Visuals
		Window:CreateSection({ name = "Visuals" })
		Tabs.Chams = Window:CreateTab({ name = "Chams" })

		Tabs.Chams:CreateSection({ name = "Highlight" })
		createToggleRow(Tabs.Chams, {
			{ name = "Chams Enabled", flag = "CHAMS",               default = false },
			{ name = "Always On Top", flag = "CHAMS_ALWAYS_ON_TOP", default = false, description = "Render chams highlights through walls and geometry" },
		})

		Tabs.Chams:CreateSection({ name = "Colors" })
		local function createChamsColorPicker(name, colorFlag, transFlag, defaultColor, desc)
			local savedTrans = ctrl:Get(transFlag)
			Tabs.Chams:CreateColorPicker({
				name        = name,
				description = desc,
				flag        = colorFlag,
				color       = ctrl:Get(colorFlag) or defaultColor,
				alpha       = 1 - (savedTrans ~= nil and savedTrans or 0.5),
				callback    = function(color, alpha)
					if typeof(color) == "Color3" then ctrl:Set(colorFlag, color) end
					if type(alpha) == "number" then ctrl:Set(transFlag, math.clamp(1 - alpha, 0, 1)) end
				end,
			})
		end
		createChamsColorPicker("Fill Color", "CHAMS_FILL_COLOR", "CHAMS_FILL_TRANSPARENCY", Color3.fromRGB(255, 255, 0), "Highlight fill tint and opacity")
		createChamsColorPicker("Outline Color", "CHAMS_OUTLINE_COLOR", "CHAMS_OUTLINE_TRANSPARENCY", Color3.fromRGB(255, 255, 255), "Highlight outline tint and opacity")

		if isPC then
			Tabs.ESP = Window:CreateTab({ name = "ESP" })

			Tabs.ESP:CreateSection({ name = "General" })
			createToggle(Tabs.ESP, "Enabled", "ESP", true)

			local tracerOriginDropdown, offscreenDistSlider
			local function syncTracerLock(enabled)
				setElementLocked(tracerOriginDropdown, not enabled, "Enable Tracer")
			end
			local function syncOffscreenLock(enabled)
				setElementLocked(offscreenDistSlider, not enabled, "Enable Off-Screen Arrow")
			end

			Tabs.ESP:CreateSection({ name = "Elements" })
			createToggleRow(Tabs.ESP, {
				{ name = "2D Box", flag = "ESP_BOX",   default = true  },
				{ name = "3D Box", flag = "ESP_BOX3D", default = false },
			})
			createToggleRow(Tabs.ESP, {
				{
					name     = "Tracer",
					flag     = "ESP_TRACER",
					default  = true,
					callback = function(v)
						ctrl:Set("ESP_TRACER", v)
						syncTracerLock(v == true)
					end,
				},
				{ name = "Skeleton", flag = "ESP_SKELETON", default = true },
			})
			createToggleRow(Tabs.ESP, {
				{ name = "Health", flag = "ESP_HEALTH", default = true },
				{ name = "Label",      flag = "ESP_LABEL",  default = true },
			})
			createToggleRow(Tabs.ESP, {
				{ name = "Distance Tag", flag = "ESP_DISTANCE", default = false },
				{
					name     = "Off-Screen Arrow",
					flag     = "ESP_OFFSCREEN_POINT",
					default  = true,
					callback = function(v)
						ctrl:Set("ESP_OFFSCREEN_POINT", v)
						syncOffscreenLock(v == true)
					end,
				},
			})

			local savedOrigin   = ctrl:Get("ESP_TRACER_ORIGIN")
			local defaultOrigin = (type(savedOrigin) == "string" and table.find(TRACER_ORIGINS, savedOrigin)) and savedOrigin or "Bottom"
			tracerOriginDropdown = createDropdown(Tabs.ESP, "Tracer Origin", "ESP_TRACER_ORIGIN", TRACER_ORIGINS, defaultOrigin, false, function(selected)
				if type(selected) == "string" and selected ~= "" then
					ctrl:Set("ESP_TRACER_ORIGIN", selected)
				end
			end)
			syncTracerLock(ctrl:Get("ESP_TRACER") ~= false)

			Tabs.ESP:CreateSection({ name = "Styling" })
			createColorPicker(Tabs.ESP, "Box / Tracer", "ESP_COLOR")
			createColorPicker(Tabs.ESP, "3D Box", "ESP_BOX3D_COLOR")
			createColorPicker(Tabs.ESP, "Skeleton", "ESP_SKELETON_COLOR")
			createColorPicker(Tabs.ESP, "Health (Full)", "ESP_HEALTH_COLOR")
			createColorPicker(Tabs.ESP, "Health (Empty)", "ESP_EMPTY_COLOR")
			createColorPicker(Tabs.ESP, "Text", "ESP_TEXT_COLOR")
			createSlider(Tabs.ESP, "Text Size", "ESP_TEXT_SIZE", { 8, 32 }, 1, "px", 16)

			Tabs.ESP:CreateDivider({ text = "Level of Detail" })
			Tabs.ESP:CreateSection({ name = "Distance Thresholds" })
			if type(Tabs.ESP.CreateText) == "function" then
				Tabs.ESP:CreateText({
					name = "Level of Detail (LOD)",
					text = "Targets within Near use Near. Between Near and Medium uses Medium. Beyond Medium up to Max uses Far.",
				})
			end

			local nearDistSlider, medDistSlider, maxDistSlider
			local syncingDistances = false

			local function applySlider(flag, handle, val)
				ctrl:Set(flag, val)
				if not handle then return end
				if type(handle.Set) == "function" then
					pcall(handle.Set, handle, val)
				elseif type(handle.SetValue) == "function" then
					pcall(handle.SetValue, handle, val)
				end
			end

			local function clampLodDistances(changedFlag, v)
				if changedFlag ~= nil then
					ctrl:Set(changedFlag, v)
				end
				if bootingUI or syncingDistances then return end
				syncingDistances = true
				local near = tonumber(ctrl:Get("ESP_NEAR_DISTANCE")) or 100
				local med  = tonumber(ctrl:Get("ESP_MEDIUM_DISTANCE")) or 250
				local mx   = tonumber(ctrl:Get("ESP_MAX_DISTANCE")) or 500
				local off  = tonumber(ctrl:Get("ESP_OFFSCREEN_MAX_DISTANCE")) or 500

				if changedFlag == "ESP_NEAR_DISTANCE" then
					if near > med then med = math.clamp(near, 100, 1000); applySlider("ESP_MEDIUM_DISTANCE", medDistSlider, med) end
					if med > mx then mx = math.clamp(med, 100, 2000); applySlider("ESP_MAX_DISTANCE", maxDistSlider, mx) end
				elseif changedFlag == "ESP_MEDIUM_DISTANCE" then
					if med < near then near = math.clamp(med, 50, 500); applySlider("ESP_NEAR_DISTANCE", nearDistSlider, near) end
					if med > mx then mx = math.clamp(med, 100, 2000); applySlider("ESP_MAX_DISTANCE", maxDistSlider, mx) end
				elseif changedFlag == "ESP_MAX_DISTANCE" then
					if med > mx then med = math.clamp(mx, 100, 1000); applySlider("ESP_MEDIUM_DISTANCE", medDistSlider, med) end
					if near > med then near = math.clamp(med, 50, 500); applySlider("ESP_NEAR_DISTANCE", nearDistSlider, near) end
					if off > mx then off = math.clamp(mx, 50, 2000); applySlider("ESP_OFFSCREEN_MAX_DISTANCE", offscreenDistSlider, off) end
				elseif changedFlag == "ESP_OFFSCREEN_MAX_DISTANCE" then
					if off > mx then
						applySlider("ESP_OFFSCREEN_MAX_DISTANCE", offscreenDistSlider, math.clamp(mx, 50, 2000))
					end
				else
					if near > med then med = math.clamp(near, 100, 1000); applySlider("ESP_MEDIUM_DISTANCE", medDistSlider, med) end
					if med > mx then mx = math.clamp(med, 100, 2000); applySlider("ESP_MAX_DISTANCE", maxDistSlider, mx) end
					if off > mx then off = math.clamp(mx, 50, 2000); applySlider("ESP_OFFSCREEN_MAX_DISTANCE", offscreenDistSlider, off) end
				end
				syncingDistances = false
			end
			reconcileLodFn = clampLodDistances

			nearDistSlider = createSlider(Tabs.ESP, "Near", "ESP_NEAR_DISTANCE", { 50, 500 }, 10, "st", 100, "Max studs for the Near LOD feature set", function(v)
				clampLodDistances("ESP_NEAR_DISTANCE", v)
			end)
			medDistSlider = createSlider(Tabs.ESP, "Medium", "ESP_MEDIUM_DISTANCE", { 100, 1000 }, 10, "st", 250, "Max studs for the Medium LOD feature set", function(v)
				clampLodDistances("ESP_MEDIUM_DISTANCE", v)
			end)
			maxDistSlider = createSlider(Tabs.ESP, "Max", "ESP_MAX_DISTANCE", { 100, 2000 }, 50, "st", 500, "Hard cutoff beyond which ESP stops rendering", function(v)
				clampLodDistances("ESP_MAX_DISTANCE", v)
			end)
			offscreenDistSlider = createSlider(Tabs.ESP, "Off-Screen", "ESP_OFFSCREEN_MAX_DISTANCE", { 50, 2000 }, 25, "st", 500, "Max studs to draw off-screen arrows (capped by Max)", function(v)
				clampLodDistances("ESP_OFFSCREEN_MAX_DISTANCE", v)
			end)
			syncOffscreenLock(ctrl:Get("ESP_OFFSCREEN_POINT") ~= false)

			Tabs.ESP:CreateDivider({ text = "LOD Tiers" })
			createLodMatrix(Tabs.ESP)

			Tabs.ESP:CreateSection({ name = "Performance" })
			local occlusionFreqSlider
			local function syncOcclusionLock(enabled)
				setElementLocked(occlusionFreqSlider, not enabled, "Enable Occlusion Checking")
			end
			createToggle(Tabs.ESP, "Occlusion Checking", "ESP_OCCLUSION", false, function(v)
				ctrl:Set("ESP_OCCLUSION", v)
				syncOcclusionLock(v == true)
			end, "Raycast visibility checks to dim or hide occluded targets")
			occlusionFreqSlider = createSlider(Tabs.ESP, "Occlusion Frequency", "ESP_OCCLUSION_FREQUENCY", { 1, 20 }, 1, "frames", 4, "Frames between raycast occlusion updates (higher = faster)")
			syncOcclusionLock(ctrl:Get("ESP_OCCLUSION") == true)
		end

		-- System
		Window:CreateSection({ name = "System" })
		Tabs.Settings = Window:CreateTab({ name = "Settings" })

		Tabs.Settings:CreateSection({ name = "Interface" })
		createDropdown(Tabs.Settings, "Current Theme", "CurrentTheme", THEMES_V2, "default", false, function(selected)
			if type(selected) == "string" and selected ~= "" and type(Window.ChangeTheme) == "function" then
				pcall(Window.ChangeTheme, Window, selected)
			end
		end)

		Tabs.Settings:CreateButton({
			name        = "Unload GREMY HUB",
			description = "Tear down UI, scanners, and controller cleanly",
			callback    = function()
				task.defer(unloadAll)
			end,
		})

		if task.delay then
			task.delay(5, function()
				if bootingUI and loadDepth == 0 then
					flushBootAndConfig()
				end
			end)
		end
	end

	initializeLimbScanning()
	initializeTeamScanning()
	initializePlayerScanning()

	buildUI()
end)

uiLE.loading = false
