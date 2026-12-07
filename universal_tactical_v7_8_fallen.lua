--[[
	===========================================================================================
	UNIVERSAL ADVANCED TACTICAL SCRIPT v7.8 (TWW + ER:LC + MM2 + DH + AR2 + FALLEN SURVIVAL)
	- Modular Game Architecture (GAME tab): Auto-detect + override (6 Game Modules + Universal)
	- Module F — Fallen Survival:
	  * Survival Player ESP: Team/Clan ally check (Green), Hostile (Red), Sleeper ([SLEEP]
	    lavender) & Wounded/Downed ([DOWNED] amber) states, equipped weapon readout & sleeper filter
	  * Bounded World ESP (40-slot pool): Resource Nodes (Sulfur/Metal/Stone/Hemp + valuable-only
	    filter), Crates & Airdrops, Dropped Bags/Corpses/Sleepers, Scientists/NPCs & Wildlife,
	    and Base/Raiding markers (Tool Cupboards, Stashes, Turrets, Chests)
	  * Fallen Survival Ballistics & Combat: Iterative lead + drop solver across Rifle, Sniper,
	    Pistol/SMG and Bow/Crossbow classes (Aimbot + Silent Aim), skips Sleepers/Downed players,
	    optional hostile NPC fallback targeting, pauses while driving/mounted
	- Preserves Modules A-E, Config Profiles (now saving Fallen Survival), Live Build Inspector
	  (all 6 games), and all v7.1 stability fixes
	===========================================================================================
]]

-- ============================================================================
-- 1. LIMPIEZA PREVIA, CAPACIDADES Y SERVICIOS SEGUROS
-- ============================================================================
local env = (type(getgenv) == "function" and getgenv()) or _G

for _, key in ipairs({ "__UT_v5_Cleanup", "__UT_v6_Cleanup", "__UT_v7_Cleanup", "__UT_v7_1_Cleanup", "__UT_v7_2_Cleanup", "__UT_v7_3_Cleanup", "__UT_v7_4_Cleanup", "__UT_v7_5_Cleanup", "__UT_v7_6_Cleanup", "__UT_v7_7_Cleanup", "__UT_v7_8_Cleanup" }) do
	if type(env[key]) == "function" then
		pcall(env[key])
	end
end

local function getSafeService(serviceName)
	local service = game:GetService(serviceName)
	if type(cloneref) == "function" then
		local ok, cloned = pcall(cloneref, service)
		if ok and cloned then
			return cloned
		end
	end
	return service
end

local RunService = getSafeService("RunService")
local UserInputService = getSafeService("UserInputService")
local TweenService = getSafeService("TweenService")
local Players = getSafeService("Players")
local CoreGui = getSafeService("CoreGui")
local Workspace = getSafeService("Workspace")
local Lighting = getSafeService("Lighting")
local HttpService = getSafeService("HttpService")
local Teams = getSafeService("Teams")
local ReplicatedStorage = getSafeService("ReplicatedStorage")
local StatsService = getSafeService("Stats")

-- Referencias crudas para comparaciones exactas dentro de metamethod hooks
local RawPlayers = game:GetService("Players")
local RawWorkspace = workspace
local RawLocalPlayer = RawPlayers.LocalPlayer
while not RawLocalPlayer do
	RawPlayers:GetPropertyChangedSignal("LocalPlayer"):Wait()
	RawLocalPlayer = RawPlayers.LocalPlayer
end
local RawMouse = RawLocalPlayer:GetMouse()

local LocalPlayer = Players.LocalPlayer or RawLocalPlayer
local Cam = Workspace.CurrentCamera
local Mouse = LocalPlayer:GetMouse()

local Capabilities = {
	Drawing = pcall(function()
		local probe = Drawing.new("Line")
		probe:Remove()
	end),
	HookMetamethod = type(hookmetamethod) == "function" and type(getnamecallmethod) == "function",
	NewCClosure = type(newcclosure) == "function",
	CheckCaller = type(checkcaller) == "function",
	CompareInstances = type(compareinstances) == "function",
	MouseMoveRel = type(mousemoverel) == "function",
	WriteFile = type(writefile) == "function",
	ReadFile = type(readfile) == "function",
	IsFile = type(isfile) == "function",
	MakeFolder = type(makefolder) == "function",
	IsFolder = type(isfolder) == "function",
	ListFiles = type(listfiles) == "function",
	DelFile = type(delfile) == "function",
	SetClipboard = type(setclipboard) == "function",
}
Capabilities.FileSystem = Capabilities.WriteFile and Capabilities.ReadFile and Capabilities.IsFile

local wrapClosure = Capabilities.NewCClosure and newcclosure or function(fn) return fn end
local isExecutorCall = Capabilities.CheckCaller and checkcaller or function() return false end

local function SameInstance(a, b)
	if a == b then return true end
	if a == nil or b == nil then return false end
	if Capabilities.CompareInstances then
		local ok, eq = pcall(compareinstances, a, b)
		if ok and eq then return true end
	end
	return false
end

local function IsLocalPlayer(player)
	if not player then return false end
	if SameInstance(player, LocalPlayer) or SameInstance(player, RawLocalPlayer) then
		return true
	end
	if RawLocalPlayer and RawLocalPlayer.UserId ~= 0 and player.UserId == RawLocalPlayer.UserId then
		return true
	end
	return false
end

local function GetRandomTag()
	local ok, guid = pcall(function()
		return HttpService:GenerateGUID(false)
	end)
	if ok and type(guid) == "string" then
		return "UI_" .. string.gsub(guid, "-", ""):sub(1, 12)
	end
	return "UI_" .. tostring(math.random(100000, 999999))
end

local function AttachProtectedGui(gui)
	if type(gethui) == "function" then
		local ok, hui = pcall(gethui)
		if ok and hui then
			gui.Parent = hui
			return true
		end
	end
	if syn and type(syn.protect_gui) == "function" then
		pcall(syn.protect_gui, gui)
	end
	local okCore = pcall(function()
		gui.Parent = CoreGui:FindFirstChild("RobloxGui") or CoreGui
	end)
	if okCore and gui.Parent then
		return true
	end
	local pgui = LocalPlayer:FindFirstChildOfClass("PlayerGui") or LocalPlayer:WaitForChild("PlayerGui", 5)
	if pgui then
		gui.Parent = pgui
		return true
	end
	return false
end

-- ============================================================================
-- 2. CONFIGURACIÓN MAESTRA Y ESQUEMA DE PERFILES
-- ============================================================================
local Config = {
	-- Aimbot (Compatible con cámara custom / AR2)
	AimbotEnabled = false,
	AimMethod = "Auto", -- "Auto" (usa MouseMoveRel si existe), "MouseMoveRel", "CameraLate"
	AimKey = Enum.UserInputType.MouseButton2,
	TargetPart = "Head",
	FovOrigin = "Auto", -- "Auto" (LockCenter->Center), "Mouse", "Center"
	FovSize = 140,
	ShowFov = true,
	Prediction = 0.065,
	Smoothing = 0.25,
	AimMouseSens = 0.35, -- Sin calibrar: ajustar según DPI y sensibilidad del juego
	AimMaxStep = 60, -- Tope de píxeles por frame en MouseMoveRel
	Wallcheck = true,
	TeamCheck = true,
	StickyAim = false,
	CurrentAimTarget = nil,
	CurrentAimPlayer = nil,

	-- Silent Aim Universal (Metamethod Hooking)
	SilentAimEnabled = false,
	SilentAimKey = Enum.KeyCode.Unknown, -- Unknown = siempre activo si SilentAimEnabled está ON
	SilentAimHolding = true,
	SilentFovSize = 150,
	ShowSilentFov = true,
	ShowSilentTargetDot = true,
	SilentTargetPart = "Head",
	SilentPrediction = 0.0,
	SilentHitChance = 100,
	SilentTeamCheck = true,
	SilentWallCheck = false,
	SilentOnlyWhileFiring = false,
	SilentCamSpoof = false,
	CurrentSilentPart = nil,

	-- ESP & Visuales
	EspEnabled = false,
	EspKey = Enum.KeyCode.RightShift,
	EspHideAllies = false,
	MaxDistance = 2500,
	CornerEnabled = false,
	CornerThickness = 2,
	ChamsEnabled = false,
	ChamsOpacity = 0.50,
	ChamsOutlineOpacity = 1.00,
	NameEnabled = false,
	NameTeamColor = true, -- Verde aliado / Rojo enemigo
	NameSize = 14,
	HealthBarEnabled = false,
	HealthBarSize = 2.0,
	HealthTextEnabled = false,
	HealthTextSize = 12,
	DistanceEnabled = false,
	DistanceSize = 12,
	TracersEnabled = false,
	TracerOrigin = "Bottom", -- "Bottom", "Center", "Top"

	-- Entorno, Visión Nocturna, X-Ray, Movimiento y Seguridad
	NightVisionEnabled = false,
	NightVisionKey = Enum.KeyCode.N,
	NightVisionBrightness = 2.5,
	XRayEnabled = false,
	XRayKey = Enum.KeyCode.X,
	XRayOpacity = 0.65,
	XRayMethod = "LocalMod", -- "LocalMod" o "Direct"
	NoclipEnabled = false,
	NoclipKey = Enum.KeyCode.Unknown,
	DeleteKey = Enum.KeyCode.Unknown,
	TeleportKey = Enum.KeyCode.Unknown,
	AntiClientKick = true,

	-- Módulo de Juego: TWW (A), ER:LC (B), MM2 (C), Da Hood (D), AR2 (E) y Fallen Survival (F)
	GameModuleMode = "Auto", -- "Auto", "Universal", "TheWildWest", "ERLC", "MurderMystery2", "DaHood", "ApocalypseRising2", "FallenSurvival"
	TwwFactionEsp = true,
	TwwShowFactionTag = true,
	TwwShowBounty = true,
	TwwShowOutlaws = true,
	TwwShowLawmen = true,
	TwwShowCivilians = true,
	TwwAnimalEsp = false,
	TwwResourceEsp = false,
	TwwWorldMaxDist = 1800,
	TwwBallisticsEnabled = true,
	TwwWeaponClass = "Auto", -- "Auto", "Rifle", "Revolver", "Bow"
	TwwRifleSpeed = 1200, -- Sin calibrar (studs/s): verificar con Live Build Inspector
	TwwRevolverSpeed = 850, -- Sin calibrar (studs/s): verificar con Live Build Inspector
	TwwBowSpeed = 320, -- Sin calibrar (studs/s): verificar con Live Build Inspector
	TwwBulletGravity = 196.2, -- Sin calibrar (studs/s^2): gravedad base Roblox; ajustar según caída observada
	TwwDropScale = 1.0, -- Multiplicador fino de caída de bala (0 = sin caída, 1 = gravedad completa)

	-- Módulo B: Emergency Response: Liberty County (ER:LC)
	ErlcRoleEsp = true,
	ErlcShowRoleTag = true,
	ErlcShowStatusTag = true, -- Muestra [WANTED] / [CUFFED] / [ARMED]
	ErlcShowPolice = true,
	ErlcShowSheriff = true,
	ErlcShowFire = true,
	ErlcShowDot = true,
	ErlcShowCivilians = true,
	ErlcShowCriminals = true,
	ErlcCrossDepartmentAlly = true, -- Policía y Sheriff se tratan como aliados
	ErlcRespectCombatState = true, -- Ignora esposados, abatidos/taseados y zona segura
	ErlcIgnoreFireDot = true, -- No apuntar a Bomberos ni DOT (no combatientes)
	ErlcLeoOnlyHostiles = true, -- Si eres Policía/Sheriff, apuntar solo a Buscados o Armados
	ErlcRequireFirearm = true, -- Solo activar combate con arma de fuego equipada (no esposa/radar/MDT)
	ErlcPauseWhileDriving = true, -- Pausa Aimbot/Silent Aim al conducir un vehículo
	ErlcGunPrediction = 0.045, -- Sin calibrar (segundos): predicción para armas de fuego ER:LC

	-- Módulo C: Murder Mystery 2 (MM2)
	Mm2RoleEsp = true,
	Mm2ShowRoleTag = true,
	Mm2ShowMurderer = true,
	Mm2ShowSheriff = true,
	Mm2ShowInnocents = true,
	Mm2GunDropEsp = true,
	Mm2CombatMode = "Auto", -- "Auto" (detecta Pistola/Cuchillo), "Gun", "Knife", "Off"
	Mm2SheriffOnlyMurderer = true,
	Mm2KnifePrioritizeSheriff = false,
	Mm2GunPrediction = 0.08, -- Sin calibrar (segundos): predicción lineal para Modo Pistola
	Mm2KnifeSpeed = 125, -- Sin calibrar (studs/s): velocidad estimada de Knife Throw
	Mm2KnifeGravity = 50, -- Sin calibrar (studs/s^2): gravedad/arco estimado de Knife Throw
	Mm2KnifeDropScale = 1.0, -- Multiplicador fino de arco de cuchillo (0 = recto)
	Mm2RemoteRedirect = true, -- Redirección heurística en Remotes del Tool Gun/Knife equipado

	-- Módulo D: Da Hood (Camlock/Target Lock, Ping Prediction, Resolver, Knock Check & ESP)
	DhEspEnabled = true,
	DhShowWeapon = true,
	DhShowStatusTag = true, -- Muestra [KO] / [GRABBED] / [LOCKED] / [AA]
	DhAutoPingPrediction = true, -- Calcula predicción dinámica según ping en vivo
	DhPrediction = 0.135, -- Sin calibrar (s): predicción manual cuando Auto-Ping está OFF
	DhPingBase = 0.045, -- Sin calibrar (s): offset base para Auto-Ping
	DhPingScale = 1.0, -- Sin calibrar: multiplicador del ping en segundos (base + ping_s * scale)
	DhJumpOffset = 0.0, -- Compensación vertical opcional cuando el objetivo está en el aire
	DhResolverMode = "Auto", -- "Auto" (corrige solo anomalías), "ForceDelta", "Zero", "Off"
	DhResolverThreshold = 85, -- Sin calibrar (studs/s): umbral de velocidad anómala/anti-aim
	DhKnockCheck = true, -- Bloquea apuntar a jugadores derribados (K.O) o agarrados (Grabbed)
	DhCrewCheck = true, -- Trata miembros del mismo Crew (DataFolder.Information.Crew) como aliados
	DhTargetLockEnabled = true, -- Habilita Camlock / Target Lock con tecla
	DhTargetLockKey = Enum.KeyCode.Unknown, -- Tecla toggle para fijar/soltar objetivo
	DhCamlockHoldFree = true, -- Si hay Target Lock activo, Camlock sigue sin mantener AimKey
	DhSilentUseTargetLock = true, -- Silent Aim prioriza el Target Lock activo
	DhMainEventRedirect = true, -- Redirección opcional en MainEvent ("UpdateMousePos")

	-- Módulo E: Apocalypse Rising 2 (AR2)
	Ar2EspEnabled = true,
	Ar2ShowWeapon = true,
	Ar2ShowSquadTag = true,
	Ar2SquadCheck = true, -- Detecta compañeros de escuadrón/grupo como aliados
	Ar2ZombieEsp = false,
	Ar2CorpseEsp = false,
	Ar2VehicleEsp = false,
	Ar2LootEsp = false,
	Ar2LootMilitaryOnly = true, -- Filtra solo loot militar / armas / mochilas / botiquines
	Ar2WorldMaxDist = 1600,
	Ar2BallisticsEnabled = true,
	Ar2WeaponClass = "Auto", -- "Auto", "Rifle", "Sniper", "PistolSMG"
	Ar2RifleSpeed = 1800, -- Sin calibrar (studs/s): verificar en build real
	Ar2SniperSpeed = 2400, -- Sin calibrar (studs/s): verificar en build real
	Ar2PistolSmgSpeed = 1150, -- Sin calibrar (studs/s): verificar en build real
	Ar2BulletGravity = 196.2, -- Sin calibrar (studs/s^2): gravedad base Roblox; ajustar según caída
	Ar2DropScale = 0.55, -- Multiplicador fino de caída de bala AR2 (0 = sin caída)
	Ar2TargetZombies = false, -- Opcional: permite apuntar a zombies si no hay jugador en FOV
	Ar2PauseWhileDriving = true, -- Pausa Aimbot/Silent Aim al conducir vehículos/botes
	Ar2TweenTeleport = true, -- Usa Tween Teleport suave en lugar de PivotTo instantáneo en AR2
	Ar2TweenSpeed = 120, -- Sin calibrar (studs/s): velocidad del Tween Teleport

	-- Módulo F: Fallen Survival (Rust-style Survival: Nodos, Cajas/Airdrops, Sleepers, Balística)
	FsEspEnabled = true,
	FsShowWeapon = true,
	FsShowStatusTag = true, -- Muestra [TEAM] / [SLEEP] / [DOWNED]
	FsShowSleepers = true, -- Mostrar jugadores dormidos (Sleepers) en ESP
	FsTeamCheck = true, -- Detecta compañeros de equipo / clan como aliados
	FsSkipSleepers = true, -- Aimbot/Silent Aim ignora Sleepers
	FsSkipDowned = true, -- Aimbot/Silent Aim ignora jugadores derribados/heridos
	FsNodeEsp = false, -- World ESP de nodos de recursos (Sulfur, Metal, Stone, Hemp)
	FsNodesValuableOnly = true, -- Filtra solo nodos valiosos (Sulfur / Metal / HQM)
	FsCrateEsp = false, -- World ESP de cajas militares, elite, barriles y airdrops
	FsBagEsp = false, -- World ESP de bolsas de loot, cadáveres y sleepers del mundo
	FsNpcEsp = false, -- World ESP de Científicos/NPCs y animales salvajes
	FsBaseEsp = false, -- World ESP de Tool Cupboards (TC), Stashes, Torretas y Cofres
	FsWorldMaxDist = 1600,
	FsBallisticsEnabled = true,
	FsWeaponClass = "Auto", -- "Auto", "Rifle", "Sniper", "PistolSMG", "Bow"
	FsRifleSpeed = 1400, -- Sin calibrar (studs/s): verificar en build real
	FsSniperSpeed = 2000, -- Sin calibrar (studs/s): verificar en build real
	FsPistolSmgSpeed = 950, -- Sin calibrar (studs/s): verificar en build real
	FsBowSpeed = 280, -- Sin calibrar (studs/s): verificar en build real (Arco/Ballesta)
	FsBulletGravity = 196.2, -- Sin calibrar (studs/s^2): gravedad base Roblox
	FsDropScale = 0.65, -- Multiplicador fino de caída de proyectil (0 = sin caída)
	FsTargetNpcs = false, -- Opcional: apunta a Científicos/NPCs hostiles si no hay jugador en FOV
	FsPauseWhileDriving = true, -- Pausa combate al conducir vehículos/botes/monturas

	-- Interfaz UI
	MenuKey = Enum.KeyCode.Insert,
}

-- Lista explícita de campos persistentes (excluye estado transitorio de ejecución)
local ProfileSchema = {
	-- Aimbot
	{ key = "AimbotEnabled", kind = "boolean" },
	{ key = "AimMethod", kind = "string", options = { "Auto", "MouseMoveRel", "CameraLate" } },
	{ key = "AimKey", kind = "enum" },
	{ key = "TargetPart", kind = "string", options = { "Head", "Torso", "Feet" } },
	{ key = "FovOrigin", kind = "string", options = { "Auto", "Mouse", "Center" } },
	{ key = "FovSize", kind = "number", min = 10, max = 800 },
	{ key = "ShowFov", kind = "boolean" },
	{ key = "Prediction", kind = "number", min = 0, max = 1 },
	{ key = "Smoothing", kind = "number", min = 0.05, max = 1 },
	{ key = "AimMouseSens", kind = "number", min = 0.05, max = 3.0 },
	{ key = "AimMaxStep", kind = "number", min = 5, max = 200 },
	{ key = "Wallcheck", kind = "boolean" },
	{ key = "TeamCheck", kind = "boolean" },
	{ key = "StickyAim", kind = "boolean" },

	-- Silent Aim
	{ key = "SilentAimEnabled", kind = "boolean" },
	{ key = "SilentAimKey", kind = "enum" },
	{ key = "SilentFovSize", kind = "number", min = 10, max = 800 },
	{ key = "ShowSilentFov", kind = "boolean" },
	{ key = "ShowSilentTargetDot", kind = "boolean" },
	{ key = "SilentTargetPart", kind = "string", options = { "Head", "Torso", "Feet", "Random" } },
	{ key = "SilentPrediction", kind = "number", min = 0, max = 1 },
	{ key = "SilentHitChance", kind = "number", min = 10, max = 100 },
	{ key = "SilentTeamCheck", kind = "boolean" },
	{ key = "SilentWallCheck", kind = "boolean" },
	{ key = "SilentOnlyWhileFiring", kind = "boolean" },
	{ key = "SilentCamSpoof", kind = "boolean" },

	-- ESP & Visuales
	{ key = "EspEnabled", kind = "boolean" },
	{ key = "EspKey", kind = "enum" },
	{ key = "EspHideAllies", kind = "boolean" },
	{ key = "MaxDistance", kind = "number", min = 100, max = 10000 },
	{ key = "CornerEnabled", kind = "boolean" },
	{ key = "CornerThickness", kind = "number", min = 1, max = 6 },
	{ key = "ChamsEnabled", kind = "boolean" },
	{ key = "ChamsOpacity", kind = "number", min = 0, max = 1 },
	{ key = "ChamsOutlineOpacity", kind = "number", min = 0, max = 1 },
	{ key = "NameEnabled", kind = "boolean" },
	{ key = "NameTeamColor", kind = "boolean" },
	{ key = "NameSize", kind = "number", min = 8, max = 32 },
	{ key = "HealthBarEnabled", kind = "boolean" },
	{ key = "HealthBarSize", kind = "number", min = 1, max = 8 },
	{ key = "HealthTextEnabled", kind = "boolean" },
	{ key = "HealthTextSize", kind = "number", min = 8, max = 32 },
	{ key = "DistanceEnabled", kind = "boolean" },
	{ key = "DistanceSize", kind = "number", min = 8, max = 32 },
	{ key = "TracersEnabled", kind = "boolean" },
	{ key = "TracerOrigin", kind = "string", options = { "Bottom", "Center", "Top" } },

	-- Entorno y Misc
	{ key = "NightVisionEnabled", kind = "boolean" },
	{ key = "NightVisionKey", kind = "enum" },
	{ key = "NightVisionBrightness", kind = "number", min = 1, max = 6 },
	{ key = "XRayEnabled", kind = "boolean" },
	{ key = "XRayKey", kind = "enum" },
	{ key = "XRayOpacity", kind = "number", min = 0.1, max = 0.95 },
	{ key = "XRayMethod", kind = "string", options = { "LocalMod", "Direct" } },
	{ key = "NoclipEnabled", kind = "boolean" },
	{ key = "NoclipKey", kind = "enum" },
	{ key = "DeleteKey", kind = "enum" },
	{ key = "TeleportKey", kind = "enum" },
	{ key = "AntiClientKick", kind = "boolean" },
	{ key = "MenuKey", kind = "enum" },

	-- Módulo de Juego y The Wild West
	{ key = "GameModuleMode", kind = "string", options = { "Auto", "Universal", "TheWildWest", "ERLC", "MurderMystery2", "DaHood", "ApocalypseRising2", "FallenSurvival" } },
	{ key = "TwwFactionEsp", kind = "boolean" },
	{ key = "TwwShowFactionTag", kind = "boolean" },
	{ key = "TwwShowBounty", kind = "boolean" },
	{ key = "TwwShowOutlaws", kind = "boolean" },
	{ key = "TwwShowLawmen", kind = "boolean" },
	{ key = "TwwShowCivilians", kind = "boolean" },
	{ key = "TwwAnimalEsp", kind = "boolean" },
	{ key = "TwwResourceEsp", kind = "boolean" },
	{ key = "TwwWorldMaxDist", kind = "number", min = 200, max = 5000 },
	{ key = "TwwBallisticsEnabled", kind = "boolean" },
	{ key = "TwwWeaponClass", kind = "string", options = { "Auto", "Rifle", "Revolver", "Bow" } },
	{ key = "TwwRifleSpeed", kind = "number", min = 100, max = 5000 },
	{ key = "TwwRevolverSpeed", kind = "number", min = 100, max = 5000 },
	{ key = "TwwBowSpeed", kind = "number", min = 50, max = 2000 },
	{ key = "TwwBulletGravity", kind = "number", min = 0, max = 600 },
	{ key = "TwwDropScale", kind = "number", min = 0, max = 2.5 },

	-- Módulo B: Emergency Response: Liberty County (ER:LC)
	{ key = "ErlcRoleEsp", kind = "boolean" },
	{ key = "ErlcShowRoleTag", kind = "boolean" },
	{ key = "ErlcShowStatusTag", kind = "boolean" },
	{ key = "ErlcShowPolice", kind = "boolean" },
	{ key = "ErlcShowSheriff", kind = "boolean" },
	{ key = "ErlcShowFire", kind = "boolean" },
	{ key = "ErlcShowDot", kind = "boolean" },
	{ key = "ErlcShowCivilians", kind = "boolean" },
	{ key = "ErlcShowCriminals", kind = "boolean" },
	{ key = "ErlcCrossDepartmentAlly", kind = "boolean" },
	{ key = "ErlcRespectCombatState", kind = "boolean" },
	{ key = "ErlcIgnoreFireDot", kind = "boolean" },
	{ key = "ErlcLeoOnlyHostiles", kind = "boolean" },
	{ key = "ErlcRequireFirearm", kind = "boolean" },
	{ key = "ErlcPauseWhileDriving", kind = "boolean" },
	{ key = "ErlcGunPrediction", kind = "number", min = 0, max = 0.5 },

	-- Módulo C: Murder Mystery 2 (MM2)
	{ key = "Mm2RoleEsp", kind = "boolean" },
	{ key = "Mm2ShowRoleTag", kind = "boolean" },
	{ key = "Mm2ShowMurderer", kind = "boolean" },
	{ key = "Mm2ShowSheriff", kind = "boolean" },
	{ key = "Mm2ShowInnocents", kind = "boolean" },
	{ key = "Mm2GunDropEsp", kind = "boolean" },
	{ key = "Mm2CombatMode", kind = "string", options = { "Auto", "Gun", "Knife", "Off" } },
	{ key = "Mm2SheriffOnlyMurderer", kind = "boolean" },
	{ key = "Mm2KnifePrioritizeSheriff", kind = "boolean" },
	{ key = "Mm2GunPrediction", kind = "number", min = 0, max = 0.5 },
	{ key = "Mm2KnifeSpeed", kind = "number", min = 30, max = 600 },
	{ key = "Mm2KnifeGravity", kind = "number", min = 0, max = 400 },
	{ key = "Mm2KnifeDropScale", kind = "number", min = 0, max = 2.5 },
	{ key = "Mm2RemoteRedirect", kind = "boolean" },

	-- Módulo D: Da Hood
	{ key = "DhEspEnabled", kind = "boolean" },
	{ key = "DhShowWeapon", kind = "boolean" },
	{ key = "DhShowStatusTag", kind = "boolean" },
	{ key = "DhAutoPingPrediction", kind = "boolean" },
	{ key = "DhPrediction", kind = "number", min = 0, max = 0.5 },
	{ key = "DhPingBase", kind = "number", min = 0, max = 0.3 },
	{ key = "DhPingScale", kind = "number", min = 0, max = 2.5 },
	{ key = "DhJumpOffset", kind = "number", min = -2.0, max = 2.0 },
	{ key = "DhResolverMode", kind = "string", options = { "Auto", "ForceDelta", "Zero", "Off" } },
	{ key = "DhResolverThreshold", kind = "number", min = 30, max = 300 },
	{ key = "DhKnockCheck", kind = "boolean" },
	{ key = "DhCrewCheck", kind = "boolean" },
	{ key = "DhTargetLockEnabled", kind = "boolean" },
	{ key = "DhTargetLockKey", kind = "enum" },
	{ key = "DhCamlockHoldFree", kind = "boolean" },
	{ key = "DhSilentUseTargetLock", kind = "boolean" },
	{ key = "DhMainEventRedirect", kind = "boolean" },

	-- Módulo E: Apocalypse Rising 2 (AR2)
	{ key = "Ar2EspEnabled", kind = "boolean" },
	{ key = "Ar2ShowWeapon", kind = "boolean" },
	{ key = "Ar2ShowSquadTag", kind = "boolean" },
	{ key = "Ar2SquadCheck", kind = "boolean" },
	{ key = "Ar2ZombieEsp", kind = "boolean" },
	{ key = "Ar2CorpseEsp", kind = "boolean" },
	{ key = "Ar2VehicleEsp", kind = "boolean" },
	{ key = "Ar2LootEsp", kind = "boolean" },
	{ key = "Ar2LootMilitaryOnly", kind = "boolean" },
	{ key = "Ar2WorldMaxDist", kind = "number", min = 200, max = 5000 },
	{ key = "Ar2BallisticsEnabled", kind = "boolean" },
	{ key = "Ar2WeaponClass", kind = "string", options = { "Auto", "Rifle", "Sniper", "PistolSMG" } },
	{ key = "Ar2RifleSpeed", kind = "number", min = 200, max = 6000 },
	{ key = "Ar2SniperSpeed", kind = "number", min = 200, max = 6000 },
	{ key = "Ar2PistolSmgSpeed", kind = "number", min = 150, max = 4000 },
	{ key = "Ar2BulletGravity", kind = "number", min = 0, max = 600 },
	{ key = "Ar2DropScale", kind = "number", min = 0, max = 2.5 },
	{ key = "Ar2TargetZombies", kind = "boolean" },
	{ key = "Ar2PauseWhileDriving", kind = "boolean" },
	{ key = "Ar2TweenTeleport", kind = "boolean" },
	{ key = "Ar2TweenSpeed", kind = "number", min = 20, max = 500 },

	-- Módulo F: Fallen Survival
	{ key = "FsEspEnabled", kind = "boolean" },
	{ key = "FsShowWeapon", kind = "boolean" },
	{ key = "FsShowStatusTag", kind = "boolean" },
	{ key = "FsShowSleepers", kind = "boolean" },
	{ key = "FsTeamCheck", kind = "boolean" },
	{ key = "FsSkipSleepers", kind = "boolean" },
	{ key = "FsSkipDowned", kind = "boolean" },
	{ key = "FsNodeEsp", kind = "boolean" },
	{ key = "FsNodesValuableOnly", kind = "boolean" },
	{ key = "FsCrateEsp", kind = "boolean" },
	{ key = "FsBagEsp", kind = "boolean" },
	{ key = "FsNpcEsp", kind = "boolean" },
	{ key = "FsBaseEsp", kind = "boolean" },
	{ key = "FsWorldMaxDist", kind = "number", min = 200, max = 5000 },
	{ key = "FsBallisticsEnabled", kind = "boolean" },
	{ key = "FsWeaponClass", kind = "string", options = { "Auto", "Rifle", "Sniper", "PistolSMG", "Bow" } },
	{ key = "FsRifleSpeed", kind = "number", min = 150, max = 5000 },
	{ key = "FsSniperSpeed", kind = "number", min = 200, max = 6000 },
	{ key = "FsPistolSmgSpeed", kind = "number", min = 150, max = 4000 },
	{ key = "FsBowSpeed", kind = "number", min = 50, max = 1500 },
	{ key = "FsBulletGravity", kind = "number", min = 0, max = 600 },
	{ key = "FsDropScale", kind = "number", min = 0, max = 2.5 },
	{ key = "FsTargetNpcs", kind = "boolean" },
	{ key = "FsPauseWhileDriving", kind = "boolean" },
}

-- Registro bidireccional de controles UI indexado por clave de Config
local UIControls = {}

local Connections = {}
local function TrackConnection(conn)
	table.insert(Connections, conn)
	return conn
end

local Unloaded = false
local ListeningKeybind = nil
local IsDraggingUI = false
local IsWindowFocused = true
local IsMouseButton1Down = false
local SilentRollPassed = true
local LastSilentRollTime = 0
local SilentRandomPartName = "Head"
local AimAccumX, AimAccumY = 0, 0
local LastAimTargetPart = nil
local LateAimStepTag = GetRandomTag() .. "_Aim"

TrackConnection(Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
	Cam = Workspace.CurrentCamera
end))

-- ============================================================================
-- 3. UTILIDADES DE JUEGO (RIGS, CHARACTERS FALLBACK, WALLCHECK PERFORANTE)
-- ============================================================================
local function IsFiniteNumber(n)
	return type(n) == "number" and n == n and math.abs(n) < 1e7
end

local function IsFiniteVector3(v)
	return typeof(v) == "Vector3" and IsFiniteNumber(v.X) and IsFiniteNumber(v.Y) and IsFiniteNumber(v.Z)
end

local function ResolvePlayerCharacter(player)
	if not player then return nil end
	local char = player.Character
	if char and char.Parent then
		return char
	end
	local charsFolder = Workspace:FindFirstChild("Characters")
	if charsFolder then
		local found = charsFolder:FindFirstChild(player.Name)
		if found and found:IsA("Model") then
			return found
		end
	end
	return nil
end

local function GetCharacterHealth(char)
	if not char or not char.Parent then return 0, 100 end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if hum then
		local maxHp = (IsFiniteNumber(hum.MaxHealth) and hum.MaxHealth > 0) and hum.MaxHealth or 100
		if hum:GetState() == Enum.HumanoidStateType.Dead then
			return 0, maxHp
		end
		local hp = IsFiniteNumber(hum.Health) and hum.Health or 0
		return math.max(hp, 0), maxHp
	end

	-- Respaldo si el juego guarda vida en NumberValue/IntValue o atributo
	local stats = char:FindFirstChild("Stats")
	local hpObj = (stats and stats:FindFirstChild("Health")) or char:FindFirstChild("Health")
	if hpObj and (hpObj:IsA("NumberValue") or hpObj:IsA("IntValue")) then
		local maxObj = (stats and stats:FindFirstChild("MaxHealth")) or char:FindFirstChild("MaxHealth")
		local maxHp = 100
		if maxObj and (maxObj:IsA("NumberValue") or maxObj:IsA("IntValue")) and IsFiniteNumber(maxObj.Value) and maxObj.Value > 0 then
			maxHp = maxObj.Value
		end
		local hp = IsFiniteNumber(hpObj.Value) and hpObj.Value or 0
		return math.max(hp, 0), maxHp
	end

	local hpAttr = char:GetAttribute("Health")
	if IsFiniteNumber(hpAttr) then
		local maxAttr = char:GetAttribute("MaxHealth")
		local maxHp = (IsFiniteNumber(maxAttr) and maxAttr > 0) and maxAttr or 100
		return math.max(hpAttr, 0), maxHp
	end

	-- Sin Humanoid ni fuente de vida verificable: no asumir vivo (evita cadáveres/modelos vacíos)
	return 0, 100
end

local function IsTeammate(player)
	if IsLocalPlayer(player) then
		return true
	end
	if player.Team ~= nil and LocalPlayer.Team ~= nil then
		return player.Team == LocalPlayer.Team
	end
	if not player.Neutral and not LocalPlayer.Neutral then
		return player.TeamColor == LocalPlayer.TeamColor
	end
	local okAttr, pTeam, lTeam = pcall(function()
		return player:GetAttribute("Team"), LocalPlayer:GetAttribute("Team")
	end)
	if okAttr and pTeam ~= nil and lTeam ~= nil then
		return pTeam == lTeam
	end
	return false
end

local function GetAimOrigin2D()
	if not Cam then
		return UserInputService:GetMouseLocation()
	end
	if Config.FovOrigin == "Center" then
		return Vector2.new(Cam.ViewportSize.X * 0.5, Cam.ViewportSize.Y * 0.5)
	elseif Config.FovOrigin == "Auto" and UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter then
		return Vector2.new(Cam.ViewportSize.X * 0.5, Cam.ViewportSize.Y * 0.5)
	end
	return UserInputService:GetMouseLocation()
end

local function GetRootPart(char)
	if not char then return nil end
	return char:FindFirstChild("HumanoidRootPart")
		or char:FindFirstChild("UpperTorso")
		or char:FindFirstChild("Torso")
		or char.PrimaryPart
		or char:FindFirstChildWhichIsA("BasePart")
end

local RANDOM_PART_POOL = { "Head", "UpperTorso", "Torso", "HumanoidRootPart", "LowerTorso" }

local function RollSilentRandomPartName()
	SilentRandomPartName = RANDOM_PART_POOL[math.random(1, #RANDOM_PART_POOL)]
end

local function GetTargetPart(char, partName)
	if not char then return nil end
	if partName == "Head" then
		return char:FindFirstChild("Head") or GetRootPart(char)
	elseif partName == "Torso" then
		return char:FindFirstChild("UpperTorso")
			or char:FindFirstChild("Torso")
			or char:FindFirstChild("HumanoidRootPart")
			or GetRootPart(char)
	elseif partName == "Feet" then
		return char:FindFirstChild("LeftFoot")
			or char:FindFirstChild("RightFoot")
			or char:FindFirstChild("Left Leg")
			or char:FindFirstChild("Right Leg")
			or char:FindFirstChild("LowerTorso")
			or GetRootPart(char)
	elseif partName == "Random" then
		local preferred = char:FindFirstChild(SilentRandomPartName)
		if preferred and preferred:IsA("BasePart") then
			return preferred
		end
		for _, name in ipairs(RANDOM_PART_POOL) do
			local p = char:FindFirstChild(name)
			if p and p:IsA("BasePart") then
				return p
			end
		end
	end
	return char:FindFirstChild("Head") or GetRootPart(char)
end

local function GetPartVelocity(part)
	if not part then return Vector3.zero end
	local ok, vel = pcall(function() return part.AssemblyLinearVelocity end)
	if ok and IsFiniteVector3(vel) then return vel end
	local okLegacy, legacyVel = pcall(function() return part.Velocity end)
	if okLegacy and IsFiniteVector3(legacyVel) then return legacyVel end
	return Vector3.zero
end

-- Wallcheck perforante: ignora personaje local, cámara, follaje/vidrios y partes sin colisión
local MAX_WALLCHECK_PIERCES = 16

local function IsTargetVisible(targetPart, targetChar)
	if not Cam or not targetPart then return false end
	local origin = Cam.CFrame.Position
	local targetPos = targetPart.Position
	if not IsFiniteVector3(origin) or not IsFiniteVector3(targetPos) then return false end
	if (targetPos - origin).Magnitude < 1e-3 then return true end

	local ignoreList = {}
	local localChar = ResolvePlayerCharacter(LocalPlayer)
	if localChar then table.insert(ignoreList, localChar) end
	if Cam then table.insert(ignoreList, Cam) end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.IgnoreWater = true

	local currentOrigin = origin
	for _ = 1, MAX_WALLCHECK_PIERCES do
		params.FilterDescendantsInstances = ignoreList
		local direction = targetPos - currentOrigin
		local distRemaining = direction.Magnitude
		if distRemaining < 0.05 then return true end

		local hit = Workspace:Raycast(currentOrigin, direction, params)
		if not hit or not hit.Instance then
			return true
		end
		if hit.Instance:IsDescendantOf(targetChar) then
			return true
		end
		-- Ignorar partes no sólidas o casi transparentes (hierba, follaje, ventanas, cajas invisibles)
		if hit.Instance:IsA("BasePart") and (not hit.Instance.CanCollide or hit.Instance.Transparency >= 0.85) then
			table.insert(ignoreList, hit.Instance)
			local afterHitRemaining = (targetPos - hit.Position).Magnitude
			if afterHitRemaining <= 0.1 then
				return true
			end
			local step = math.min(0.02, afterHitRemaining * 0.25)
			currentOrigin = hit.Position + (direction.Unit * step)
		else
			return false
		end
	end
	return false
end

local function BuildCharacterSet()
	local charSet = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		local char = ResolvePlayerCharacter(plr)
		if char then
			charSet[char] = true
		end
	end
	return charSet
end

-- Verificación O(profundidad) subiendo por Parent en lugar de O(P) IsDescendantOf por parte
local function IsCharacterPart(instance, prebuiltCharSet)
	if not instance then return false end
	local charSet = prebuiltCharSet or BuildCharacterSet()
	local charsFolder = Workspace:FindFirstChild("Characters")
	local curr = instance
	local depth = 0
	while curr and curr ~= Workspace and curr ~= game and depth < 12 do
		if charSet[curr] then
			return true
		end
		if curr:IsA("Model") then
			if charsFolder and curr.Parent == charsFolder then
				return true
			end
			if curr:FindFirstChildOfClass("Humanoid") then
				return true
			end
		end
		curr = curr.Parent
		depth += 1
	end
	return false
end

local function IsKeyPressed(bind)
	if bind == nil or bind == Enum.KeyCode.Unknown then return false end
	if bind.EnumType == Enum.KeyCode then
		return UserInputService:IsKeyDown(bind)
	elseif bind.EnumType == Enum.UserInputType then
		return UserInputService:IsMouseButtonPressed(bind)
	end
	return false
end

local function MatchesBind(input, bind)
	if bind == nil or bind == Enum.KeyCode.Unknown then return false end
	if bind.EnumType == Enum.KeyCode then
		return input.KeyCode == bind
	elseif bind.EnumType == Enum.UserInputType then
		return input.UserInputType == bind
	end
	return false
end


-- ============================================================================
-- 3B. MÓDULOS ESPECÍFICOS POR JUEGO — A. THE WILD WEST (COMPATIBILIDAD ACTUAL)
-- ============================================================================
-- Configuración centralizada de build / heurísticas (SIN dependencias obsoletas de require())
-- NOTA DE PROVENIENCIA: PlaceIds, nombres de carpetas y constantes balísticas de esta tabla
-- están marcados como "UNVERIFIED_HEURISTIC" hasta validarlos en tu build real con el botón
-- "Run Live Build Inspector" dentro de la pestaña GAME.
local GameBuildConfig = {
	TheWildWest = {
		Provenance = {
			Status = "UNVERIFIED_HEURISTIC",
			Build = "unknown_live_build",
			Note = "Verifique PlaceId, contenedores de Workspace y stats de arma usando el Live Build Inspector (F9).",
		},
		-- Dejar vacío o añadir el PlaceId observado en tu build; la autodetección también revisa firmas vivas.
		KnownPlaceIds = {},
		-- Firmas vivas de Workspace/Teams para autodetectar TWW sin romper si cambia el PlaceId o hay sub-places
		SignatureTeamKeywords = { "outlaw", "lawmen", "lawman", "sheriff", "cowboy", "mayor", "hitman" },
		SignatureWorkspaceFolders = { "WORKSPACE_Entities", "WORKSPACE_Interactables", "WORKSPACE_Geometry" },

		-- Reglas de clasificación de facción por nombre de equipo / atributo
		FactionKeywords = {
			Outlaw = { "outlaw", "bandit", "criminal", "hitman", "robber", "forajido", "gang" },
			Lawman = { "lawman", "lawmen", "sheriff", "marshal", "deputy", "mayor", "police", "alguacil", "ranger" },
			Civilian = { "civilian", "citizen", "cowboy", "doctor", "miner", "hunter", "bartender", "trader", "prospector", "civil" },
		},
		FactionColors = {
			Outlaw = Color3.fromRGB(255, 65, 65),
			Lawman = Color3.fromRGB(70, 165, 255),
			Civilian = Color3.fromRGB(245, 215, 85),
			Neutral = Color3.fromRGB(220, 220, 230),
		},
		FactionTags = {
			Outlaw = "OUTLAW",
			Lawman = "LAW",
			Civilian = "CIV",
			Neutral = "",
		},

		-- Rutas candidatas probadas con FindFirstChild (nunca WaitForChild bloqueante ni require())
		AnimalContainerPaths = {
			{ "WORKSPACE_Entities", "Animals" },
			{ "Entities", "Animals" },
			{ "Animals" },
			{ "Wildlife" },
			{ "NPCs", "Animals" },
		},
		ResourceContainerPaths = {
			{ "WORKSPACE_Interactables", "Mining", "OreDeposits" },
			{ "WORKSPACE_Interactables", "Mining" },
			{ "WORKSPACE_Interactables", "Resources" },
			{ "WORKSPACE_Interactables", "Trees" },
			{ "WORKSPACE_Interactables" },
			{ "Interactables", "Mining" },
			{ "Mining", "OreDeposits" },
			{ "OreDeposits" },
			{ "Resources" },
			{ "Ores" },
		},
		AnimalNameKeywords = {
			"bear", "grizzly", "gator", "alligator", "bison", "buffalo", "deer", "stag", "buck",
			"wolf", "cougar", "panther", "coyote", "boar", "fox", "elk", "horse", "legendary",
		},
		ResourceNameKeywords = {
			"gold", "silver", "iron", "coal", "copper", "zinc", "limestone", "ore", "deposit",
			"vein", "crystal", "diamond", "thunderstruck", "cactus", "chest", "safe", "loot", "crate",
		},
		ResourceColorMap = {
			thunderstruck = Color3.fromRGB(165, 110, 255),
			gold = Color3.fromRGB(255, 210, 55),
			diamond = Color3.fromRGB(90, 240, 255),
			crystal = Color3.fromRGB(90, 240, 255),
			silver = Color3.fromRGB(215, 225, 240),
			iron = Color3.fromRGB(210, 145, 105),
			copper = Color3.fromRGB(225, 130, 70),
			coal = Color3.fromRGB(145, 145, 155),
			chest = Color3.fromRGB(255, 175, 60),
			safe = Color3.fromRGB(255, 175, 60),
		},

		-- Clasificación heurística de clase de arma equipada cuando el Tool no expone velocidad directa
		RifleKeywords = {
			"rifle", "carbine", "winchester", "sharps", "martini", "hartford", "spencer",
			"paterson", "lynx", "sniper", "musket", "rolling", "henry", "springfield", "shotgun",
		},
		RevolverKeywords = {
			"revolver", "pistol", "navy", "peacemaker", "schofield", "lemat", "cattleman",
			"volcanic", "derringer", "colt", "model", "dragoon", "six", "handgun", "lancaster",
		},
		BowKeywords = { "bow", "crossbow", "arrow", "longbow" },

		-- Claves candidatas si la build actual expone velocidad/gravedad en atributos o ValueObjects del Tool
		LiveSpeedKeys = { "ProjectileSpeed", "MuzzleVelocity", "BulletSpeed", "ProjectileVelocity", "Velocity", "Speed" },
		LiveGravityKeys = { "BulletDrop", "ProjectileGravity", "DropGravity", "Gravity" },
	},

	ERLC = {
		Provenance = {
			Status = "UNVERIFIED_HEURISTIC",
			Build = "unknown_live_build",
			Note = "Verifique PlaceId, nombres de Teams, atributos Wanted/Cuffed y nombres de armas usando el Live Build Inspector (F9).",
		},
		KnownPlaceIds = {},
		SignatureTeamKeywords = { "police", "sheriff", "fire", "dot", "transportation", "civilian" },
		SignatureWorkspaceFolders = { "Vehicles", "TrafficLights", "Buildings", "Map" },

		-- Palabras clave de roles ER:LC (orden de evaluación estricto: Sheriff > Police > Fire > DOT > Civilian; Wanted asciende a Criminal)
		RoleTeamKeywords = {
			Police = { "police", "rcpd", "pd", "officer", "swat" },
			Sheriff = { "sheriff", "lcso", "deputy", "county" },
			Fire = { "fire", "ems", "paramedic", "fd", "rescue", "bombero" },
			DOT = { "dot", "transportation", "tow", "utility", "public works" },
			Civilian = { "civilian", "citizen", "civ" },
		},
		RoleColors = {
			Police = Color3.fromRGB(55, 115, 255), -- Azul Policía
			Sheriff = Color3.fromRGB(70, 210, 255), -- Celeste/Cian Sheriff (LCSO)
			Fire = Color3.fromRGB(255, 125, 40), -- Naranja Bomberos/EMS
			DOT = Color3.fromRGB(255, 225, 60), -- Amarillo DOT
			Civilian = Color3.fromRGB(110, 235, 140), -- Verde Claro Civil
			Criminal = Color3.fromRGB(255, 50, 50), -- Rojo Criminal/Buscado
		},
		RoleTags = {
			Police = "POLICE",
			Sheriff = "SHERIFF",
			Fire = "FIRE",
			DOT = "DOT",
			Civilian = "CIV",
			Criminal = "WANTED",
		},

		-- Claves heurísticas para estado Wanted / Cuffed / Downed / Safezone
		WantedKeys = { "Wanted", "IsWanted", "WantedLevel", "WantedStars", "Bounty", "Criminal" },
		CuffedKeys = { "Cuffed", "Handcuffed", "IsCuffed", "Arrested", "Detained", "InCustody" },
		DownedKeys = { "Downed", "IsDowned", "Tased", "IsTased", "Ragdolled", "Incapacitated", "Knocked" },
		SafezoneKeys = { "Safezone", "InSafezone", "SafeZone", "SpawnProtected", "Protected" },

		-- Clasificación de armas de fuego vs herramientas utilitarias ER:LC (para no romper controles de esposas/MDT/radar/manguera)
		NonFirearmKeywords = {
			"cuff", "handcuff", "taser", "tazer", "baton", "nightstick", "radar", "lidar", "mdt",
			"citation", "ticket", "hose", "extinguisher", "axe", "halligan", "medkit", "bandage",
			"defib", "stretcher", "wrench", "cone", "barrier", "flare", "flashlight", "radio",
			"megaphone", "camera", "phone", "clipboard", "key", "lockpick", "crowbar", "drill",
			"c4", "bag", "scanner", "spike", "stop", "sign", "broom", "shovel", "hammer",
		},
		FirearmKeywords = {
			"glock", "beretta", "m9", "p226", "sig", "colt", "1911", "deagle", "desert", "revolver",
			"pistol", "handgun", "m4", "ar15", "ar-15", "ak", "ak47", "ak-47", "scar", "hk", "mp5",
			"ump", "kriss", "vector", "p90", "uzi", "mac", "smg", "carbine", "rifle", "sniper",
			"remington", "mossberg", "benelli", "shotgun", "m24", "lmt", "fn", "fal", "g36",
			"famas", "aug", "sks", "draco", "tec", "ppsh", "m14", "m16", "thompson", "barrett",
		},
	},

	MurderMystery2 = {
		Provenance = {
			Status = "UNVERIFIED_HEURISTIC",
			Build = "unknown_live_build",
			Note = "Verifique PlaceId, nombres de herramientas Gun/Knife, GunDrop y Remotes usando el Live Build Inspector (F9).",
		},
		KnownPlaceIds = {},
		SignatureWorkspaceNames = { "Lobby", "GunDrop", "CoinContainer" },
		SignatureReplicatedNames = { "GetPlayerData", "Remotes" },
		ExactKnifeNames = { Knife = true },
		ExactGunNames = { Gun = true, SheriffGun = true },
		IgnoredToolKeywords = { "radio", "boombox", "emote", "toy", "teddy", "pet", "spray", "coffee", "pizza", "gg", "phone", "tablet", "firework" },
		KnifeKeywords = { "knife", "scythe", "dagger", "cleaver", "blade", "slasher", "batwing", "fang", "saw", "heat", "shark", "lugerknife" },
		GunKeywords = { "gun", "revolver", "luger", "laser", "blaster", "pistol", "sheriff", "amerilaser", "lightbringer", "darkbringer", "harvester", "icepiercer" },
		GunDropNames = { "gundrop", "droppedgun", "sheriffgun", "gun_drop" },
		RoleColors = {
			Murderer = Color3.fromRGB(255, 55, 55),
			Sheriff = Color3.fromRGB(65, 155, 255),
			Innocent = Color3.fromRGB(70, 235, 110),
		},
		RoleTags = {
			Murderer = "MURDERER",
			Sheriff = "SHERIFF",
			Innocent = "INNOCENT",
		},
		GunDropColor = Color3.fromRGB(0, 235, 255),
	},

	DaHood = {
		Provenance = {
			Status = "UNVERIFIED_HEURISTIC",
			Build = "unknown_live_build",
			Note = "Verifique PlaceId, BodyEffects (K.O/SDeath), DataFolder.Information.Crew y MainEvent usando el Live Build Inspector (F9).",
		},
		KnownPlaceIds = {},
		SignatureWorkspaceFolders = { "Players", "Ignored", "MAP", "Cashiers" },
		SignatureReplicatedNames = { "MainEvent" },
		MainEventNames = { "MainEvent", "MainRemotes" },
		MousePosRemoteCommands = {
			UpdateMousePos = true,
			UpdateMousePosI = true,
			UpdateMousePosI2 = true,
			MOUSE = true,
			MousePos = true,
			MousePosUPDATE = true,
		},
		KnockKeys = { "K.O", "KO", "Knocked", "IsKnocked", "Downed", "SDeath" },
		GrabbedKeys = { "Grabbed", "GRABBING_CONSTRAINT", "IsGrabbed" },
		Colors = {
			Enemy = Color3.fromRGB(255, 65, 65),
			Crew = Color3.fromRGB(70, 235, 110),
			Knocked = Color3.fromRGB(165, 165, 175),
			Locked = Color3.fromRGB(225, 75, 255),
			Weapon = Color3.fromRGB(255, 215, 95),
		},
	},

	ApocalypseRising2 = {
		Provenance = {
			Status = "UNVERIFIED_HEURISTIC",
			Build = "unknown_live_build",
			Note = "Verifique PlaceId, contenedores Characters/Zombies/Corpses/Vehicles/Loot y nombres de armas usando el Live Build Inspector (F9).",
		},
		KnownPlaceIds = {},
		SignatureWorkspaceFolders = { "Characters", "Zombies", "Loot", "Corpses", "Vehicles" },
		SignatureReplicatedNames = { "Assets", "Libraries", "Shared" },

		-- Rutas candidatas probadas con FindFirstChild (sin WaitForChild bloqueante ni require())
		ZombieContainerPaths = {
			{ "Zombies", "Mobs" },
			{ "Zombies" },
			{ "Infected" },
			{ "NPCs", "Zombies" },
		},
		CorpseContainerPaths = {
			{ "Corpses" },
			{ "Bodies" },
			{ "DeathBags" },
			{ "Loot", "Corpses" },
		},
		VehicleContainerPaths = {
			{ "Vehicles", "Spawned" },
			{ "Vehicles" },
		},
		LootContainerPaths = {
			{ "Loot" },
			{ "Drops" },
			{ "Map", "Loot" },
			{ "Map", "Shared", "Loot" },
			{ "ItemSpawns" },
		},

		-- Clasificación heurística de armas equipadas y loot militar / de alto valor
		SniperKeywords = {
			"psg", "m40", "l96", "m14", "dmr", "sniper", "mosin", "enfield", "springfield",
			"svt", "svd", "dragunov", "barrett", "kar98", "k98", "garand", "camp carbine", "m24",
		},
		RifleKeywords = {
			"ak", "akm", "ak-47", "ak74", "m16", "m4", "xm177", "aug", "fal", "g3", "scar",
			"m249", "saw", "m60", "m1919", "bar", "rpk", "pkm", "rifle", "carbine", "shotgun",
			"spas", "maverick", "auto-5", "m1014", "remington", "winchester", "mini-14", "sks",
		},
		PistolSmgKeywords = {
			"mp5", "mp40", "uzi", "mac-10", "mac10", "thompson", "m3", "grease", "ppsh", "sten",
			"tec-9", "tec9", "skorpion", "pistol", "m9", "1911", "deagle", "revolver", "python",
			"makarov", "luger", "glock", "hi-power", "m1911", "smg", "pdw",
		},
		MilitaryLootKeywords = {
			"military", "spec ops", "special", "weapon", "gun", "rifle", "sniper", "smg", "lmg",
			"ak", "m16", "m4", "m14", "m249", "m60", "fal", "g3", "aug", "psg", "l96", "mp5",
			"spas", "deagle", "ammo", "5.56", "7.62", "5.45", "9mm", ".45", "crate", "case",
			"medkit", "military med", "booster", "blood", "duffel", "seabag", "pack", "rucksack",
			"suppressor", "optic", "acog", "reflex", "kobra", "grip", "laser", "vest", "armor", "helmet",
		},
		SpecialZombieKeywords = {
			"boss", "special", "infected", "juggernaut", "military", "spec", "hazmat", "swat",
			"bandit", "captain", "commander", "pilot", "ghillie", "red", "plague", "patient",
		},
		NonWeaponModelKeywords = {
			"hair", "hat", "helmet", "vest", "shirt", "pants", "backpack", "bag", "pack",
			"belt", "holster", "glasses", "mask", "watch", "glove", "boot", "cape", "accessory",
		},
		LiveSpeedKeys = { "ProjectileSpeed", "MuzzleVelocity", "BulletSpeed", "Velocity", "Speed" },
		LiveGravityKeys = { "BulletDrop", "ProjectileGravity", "Gravity", "Drop" },
		Colors = {
			Squad = Color3.fromRGB(65, 255, 110),
			Enemy = Color3.fromRGB(255, 60, 60),
			Weapon = Color3.fromRGB(255, 215, 95),
			Zombie = Color3.fromRGB(165, 255, 95),
			SpecialZombie = Color3.fromRGB(255, 115, 50),
			Corpse = Color3.fromRGB(235, 105, 255),
			Vehicle = Color3.fromRGB(70, 200, 255),
			MilitaryLoot = Color3.fromRGB(255, 210, 55),
			Loot = Color3.fromRGB(200, 215, 235),
		},
	},

	FallenSurvival = {
		Provenance = {
			Status = "UNVERIFIED_HEURISTIC",
			Build = "unknown_live_build",
			Note = "Verifique PlaceId, contenedores Nodes/Crates/Bags/Sleepers/NPCs/Buildings y stats de armas usando el Live Build Inspector (F9).",
		},
		KnownPlaceIds = {},
		SignatureWorkspaceFolders = { "Nodes", "Ores", "Sleepers", "Buildings", "Structures", "Deployables", "Crates", "Airdrops", "Bases" },
		SignatureReplicatedNames = { "Blueprints", "Crafting", "Clans", "ItemData" },

		-- Rutas candidatas probadas con FindFirstChild (sin WaitForChild bloqueante ni require())
		NodeContainerPaths = {
			{ "Nodes" },
			{ "Resources", "Nodes" },
			{ "Resources" },
			{ "Ores" },
			{ "Map", "Nodes" },
			{ "Map", "Resources" },
			{ "World", "Nodes" },
			{ "Harvestables" },
		},
		CrateContainerPaths = {
			{ "Crates" },
			{ "Loot", "Crates" },
			{ "Loot" },
			{ "Airdrops" },
			{ "SupplyDrops" },
			{ "Drops" },
			{ "Monuments", "Loot" },
			{ "Map", "Loot" },
		},
		BagContainerPaths = {
			{ "Bags" },
			{ "LootBags" },
			{ "Corpses" },
			{ "Sleepers" },
			{ "DeadBodies" },
			{ "Backpacks" },
			{ "DroppedItems" },
		},
		NpcContainerPaths = {
			{ "NPCs" },
			{ "Scientists" },
			{ "Animals" },
			{ "Wildlife" },
			{ "AI" },
			{ "Mobs" },
			{ "Entities" },
		},
		BaseContainerPaths = {
			{ "Buildings" },
			{ "Bases" },
			{ "Structures" },
			{ "Deployables" },
			{ "PlayerBuildings" },
			{ "Placed" },
		},

		-- Claves heurísticas para estado Sleeper / Wounded-Downed
		SleeperKeys = { "Sleeping", "IsSleeping", "Sleeper", "Offline", "Asleep" },
		DownedKeys = { "Wounded", "IsWounded", "Downed", "IsDowned", "Knocked", "K.O", "KO", "Incapacitated", "Crawling" },

		-- Clasificación heurística de armas (Arco/Ballesta, Sniper/Bolt, Pistol/SMG/Shotgun, Rifle/AR)
		BowKeywords = { "bow", "crossbow", "compound", "arrow", "spear" },
		SniperKeywords = { "bolt", "l96", "m24", "sniper", "dmr", "awm", "barrett", "svd", "kar98", "hunting rifle" },
		PistolSmgKeywords = {
			"revolver", "python", "pistol", "eoka", "glock", "m9", "p250", "sap", "thompson",
			"mp5", "custom smg", "smg", "uzi", "mac", "nailgun", "waterpipe", "pipe",
			"double barrel", "db", "spas", "pump", "shotgun",
		},
		RifleKeywords = {
			"ak", "ak47", "ak-47", "assault", "lr-300", "lr300", "m4", "m16", "sar",
			"semi-auto", "m249", "m39", "scar", "fal", "g3", "rifle", "carbine",
		},
		NonWeaponModelKeywords = {
			"hair", "hat", "helmet", "vest", "shirt", "pants", "backpack", "bag", "pack",
			"armor", "hazmat", "boot", "glove", "hoodie", "jacket", "kilt", "facemask", "accessory",
		},

		-- Filtros de World ESP (nodos, cajas/airdrops, NPCs/fauna, estructuras de base)
		ValuableNodeKeywords = { "sulfur", "sulphur", "metal", "iron", "hqm", "high quality", "gold", "titanium", "crystal" },
		AllNodeKeywords = { "sulfur", "sulphur", "metal", "iron", "stone", "rock", "ore", "node", "hemp", "cloth", "flint", "coal", "hqm" },
		CrateKeywords = { "crate", "military", "elite", "airdrop", "supply", "drop", "heli", "bradley", "locked", "hackable", "toolbox", "barrel", "chest", "box", "case", "loot" },
		AirdropKeywords = { "airdrop", "supply", "heli", "bradley", "locked", "hackable", "elite" },
		HostileNpcKeywords = { "scientist", "bandit", "heavy", "raider", "guard", "soldier", "mercenary", "npc", "boss" },
		WildlifeKeywords = { "bear", "wolf", "boar", "deer", "stag", "horse", "chicken", "animal", "wildlife" },
		BaseKeywords = { "cupboard", "tc", "tool cupboard", "stash", "turret", "sleeping bag", "bed", "chest", "large box", "furnace", "workbench", "safe", "vending" },

		LiveSpeedKeys = { "ProjectileSpeed", "MuzzleVelocity", "BulletSpeed", "ArrowSpeed", "Velocity", "Speed" },
		LiveGravityKeys = { "BulletDrop", "ProjectileGravity", "DropGravity", "Gravity", "Drop" },
		Colors = {
			Team = Color3.fromRGB(65, 255, 110),
			Enemy = Color3.fromRGB(255, 65, 65),
			Sleeper = Color3.fromRGB(165, 145, 215),
			Downed = Color3.fromRGB(240, 175, 70),
			Weapon = Color3.fromRGB(255, 215, 95),
			Sulfur = Color3.fromRGB(255, 235, 60),
			Metal = Color3.fromRGB(220, 145, 85),
			Stone = Color3.fromRGB(195, 200, 210),
			Hemp = Color3.fromRGB(100, 235, 120),
			Crate = Color3.fromRGB(255, 185, 50),
			Airdrop = Color3.fromRGB(0, 235, 255),
			Bag = Color3.fromRGB(235, 105, 255),
			HostileNpc = Color3.fromRGB(255, 95, 75),
			Wildlife = Color3.fromRGB(190, 245, 115),
			Base = Color3.fromRGB(120, 185, 255),
		},
	},
}

local function ContainsAnyKeyword(textLower, keywords)
	if not textLower or #textLower == 0 then return false end
	for _, kw in ipairs(keywords) do
		if string.find(textLower, kw, 1, true) then
			return true
		end
	end
	return false
end

local function ResolvePathFromWorkspace(segments)
	local curr = Workspace
	for _, seg in ipairs(segments) do
		if not curr then return nil end
		curr = curr:FindFirstChild(seg)
	end
	return curr
end

local DetectedGameModuleCache = nil
local LastGameDetectTime = 0

local function DetectGameModuleAuto()
	local now = os.clock()
	if DetectedGameModuleCache and (now - LastGameDetectTime) < 3.0 then
		return DetectedGameModuleCache
	end
	LastGameDetectTime = now

	local placeId = game.PlaceId
	local tww = GameBuildConfig.TheWildWest
	local erlc = GameBuildConfig.ERLC
	local mm2 = GameBuildConfig.MurderMystery2
	local dh = GameBuildConfig.DaHood
	local ar2 = GameBuildConfig.ApocalypseRising2
	local fs = GameBuildConfig.FallenSurvival

	for _, knownId in ipairs(tww.KnownPlaceIds) do
		if placeId == knownId then
			DetectedGameModuleCache = "TheWildWest"
			return DetectedGameModuleCache
		end
	end
	for _, knownId in ipairs(erlc.KnownPlaceIds) do
		if placeId == knownId then
			DetectedGameModuleCache = "ERLC"
			return DetectedGameModuleCache
		end
	end
	for _, knownId in ipairs(mm2.KnownPlaceIds) do
		if placeId == knownId then
			DetectedGameModuleCache = "MurderMystery2"
			return DetectedGameModuleCache
		end
	end
	for _, knownId in ipairs(dh.KnownPlaceIds) do
		if placeId == knownId then
			DetectedGameModuleCache = "DaHood"
			return DetectedGameModuleCache
		end
	end
	for _, knownId in ipairs(ar2.KnownPlaceIds) do
		if placeId == knownId then
			DetectedGameModuleCache = "ApocalypseRising2"
			return DetectedGameModuleCache
		end
	end
	for _, knownId in ipairs(fs.KnownPlaceIds) do
		if placeId == knownId then
			DetectedGameModuleCache = "FallenSurvival"
			return DetectedGameModuleCache
		end
	end

	local okTeams, teamList = pcall(function() return Teams:GetTeams() end)
	local teamsSafe = (okTeams and type(teamList) == "table") and teamList or {}

	-- Puntuación The Wild West
	local twwScore = 0
	for _, folderName in ipairs(tww.SignatureWorkspaceFolders) do
		if Workspace:FindFirstChild(folderName) then
			twwScore += 2
		end
	end
	local twwTeamHits = 0
	for _, t in ipairs(teamsSafe) do
		if ContainsAnyKeyword(string.lower(t.Name), tww.SignatureTeamKeywords) then
			twwTeamHits += 1
		end
	end
	if twwTeamHits >= 2 then
		twwScore += 2
	elseif twwTeamHits == 1 then
		twwScore += 1
	end

	-- Puntuación ER:LC (equipos Police + Sheriff + Fire + DOT + Civilian)
	local erlcScore = 0
	local sawPd, sawSheriff, sawFire, sawDot = false, false, false, false
	for _, t in ipairs(teamsSafe) do
		local tn = string.lower(t.Name)
		if ContainsAnyKeyword(tn, erlc.RoleTeamKeywords.Police) then sawPd = true end
		if ContainsAnyKeyword(tn, erlc.RoleTeamKeywords.Sheriff) then sawSheriff = true end
		if ContainsAnyKeyword(tn, erlc.RoleTeamKeywords.Fire) then sawFire = true end
		if ContainsAnyKeyword(tn, erlc.RoleTeamKeywords.DOT) then sawDot = true end
	end
	local deptCount = (sawPd and 1 or 0) + (sawSheriff and 1 or 0) + (sawFire and 1 or 0) + (sawDot and 1 or 0)
	if deptCount >= 3 then
		erlcScore += 5
	elseif deptCount == 2 and (sawFire or sawDot) then
		erlcScore += 3
	end
	if Workspace:FindFirstChild("Vehicles") and Workspace:FindFirstChild("TrafficLights") then
		erlcScore += 2
	end

	-- Puntuación Murder Mystery 2 (herramientas Knife/Gun, GunDrop, Lobby/GetPlayerData)
	local mm2Score = 0
	for _, wsName in ipairs(mm2.SignatureWorkspaceNames) do
		if Workspace:FindFirstChild(wsName) then
			mm2Score += 1
		end
	end
	for _, rsName in ipairs(mm2.SignatureReplicatedNames) do
		if ReplicatedStorage:FindFirstChild(rsName) then
			mm2Score += 1
		end
	end
	local sawKnife, sawGun = false, false
	for _, plr in ipairs(Players:GetPlayers()) do
		local bp = plr:FindFirstChildOfClass("Backpack")
		local ch = ResolvePlayerCharacter(plr)
		if (bp and bp:FindFirstChild("Knife")) or (ch and ch:FindFirstChild("Knife")) then
			sawKnife = true
		end
		if (bp and bp:FindFirstChild("Gun")) or (ch and ch:FindFirstChild("Gun")) then
			sawGun = true
		end
		if sawKnife and sawGun then break end
	end
	if sawKnife and sawGun then
		mm2Score += 3
	elseif sawKnife or sawGun then
		mm2Score += 1
	end

	-- Puntuación Da Hood (MainEvent, BodyEffects/K.O, Ignored/Cashiers)
	local dhScore = 0
	if ReplicatedStorage:FindFirstChild("MainEvent") then
		dhScore += 3
	end
	local localChar = ResolvePlayerCharacter(LocalPlayer)
	if localChar and localChar:FindFirstChild("BodyEffects") then
		dhScore += 3
	end
	if Workspace:FindFirstChild("Ignored") and Workspace:FindFirstChild("Cashiers") then
		dhScore += 2
	end
	if LocalPlayer:FindFirstChild("DataFolder") then
		dhScore += 1
	end

	-- Puntuación Apocalypse Rising 2 (Characters + Zombies + Loot + Corpses + Vehicles)
	local ar2Score = 0
	local ar2FolderHits = 0
	for _, folderName in ipairs(ar2.SignatureWorkspaceFolders) do
		if Workspace:FindFirstChild(folderName) then
			ar2FolderHits += 1
		end
	end
	if ar2FolderHits >= 3 then
		ar2Score += 6
	elseif ar2FolderHits == 2 and (Workspace:FindFirstChild("Zombies") or Workspace:FindFirstChild("Corpses")) then
		ar2Score += 4
	elseif Workspace:FindFirstChild("Characters") and Workspace:FindFirstChild("Zombies") then
		ar2Score += 4
	end
	if ReplicatedStorage:FindFirstChild("Assets") and ReplicatedStorage:FindFirstChild("Libraries") then
		ar2Score += 2
	end

	-- Puntuación Fallen Survival (Nodes/Sleepers/Buildings/Crates/Airdrops + Blueprints/Crafting/Clans)
	local fsScore = 0
	local hasNodes = Workspace:FindFirstChild("Nodes") ~= nil
	local hasSleepers = Workspace:FindFirstChild("Sleepers") ~= nil
	local hasStructures = (Workspace:FindFirstChild("Buildings") ~= nil)
		or (Workspace:FindFirstChild("Structures") ~= nil)
		or (Workspace:FindFirstChild("Deployables") ~= nil)
		or (Workspace:FindFirstChild("Bases") ~= nil)
	local hasCrates = (Workspace:FindFirstChild("Crates") ~= nil) or (Workspace:FindFirstChild("Airdrops") ~= nil)
	if hasNodes then fsScore += 3 end
	if hasSleepers then fsScore += 3 end
	if hasStructures and (hasNodes or hasSleepers or hasCrates) then fsScore += 2 end
	if hasCrates then fsScore += 1 end
	for _, rsName in ipairs(fs.SignatureReplicatedNames) do
		if ReplicatedStorage:FindFirstChild(rsName) then
			fsScore += 1
		end
	end
	-- Evitar colisión si es claramente AR2 (Zombies presentes) o TWW (WORKSPACE_Entities)
	if Workspace:FindFirstChild("Zombies") or Workspace:FindFirstChild("WORKSPACE_Entities") then
		fsScore = math.max(0, fsScore - 3)
	end

	local bestMod, bestScore = "Universal", 1
	if twwScore > bestScore then bestMod, bestScore = "TheWildWest", twwScore end
	if erlcScore > bestScore then bestMod, bestScore = "ERLC", erlcScore end
	if mm2Score > bestScore then bestMod, bestScore = "MurderMystery2", mm2Score end
	if dhScore > bestScore then bestMod, bestScore = "DaHood", dhScore end
	if ar2Score > bestScore then bestMod, bestScore = "ApocalypseRising2", ar2Score end
	if fsScore > bestScore then bestMod, bestScore = "FallenSurvival", fsScore end

	DetectedGameModuleCache = bestMod
	return DetectedGameModuleCache
end

local function GetActiveGameModule()
	if Config.GameModuleMode == "Universal" then
		return "Universal"
	elseif Config.GameModuleMode == "TheWildWest" then
		return "TheWildWest"
	elseif Config.GameModuleMode == "ERLC" then
		return "ERLC"
	elseif Config.GameModuleMode == "MurderMystery2" then
		return "MurderMystery2"
	elseif Config.GameModuleMode == "DaHood" then
		return "DaHood"
	elseif Config.GameModuleMode == "ApocalypseRising2" then
		return "ApocalypseRising2"
	elseif Config.GameModuleMode == "FallenSurvival" then
		return "FallenSurvival"
	end
	return DetectGameModuleAuto()
end

local function IsTwwActive()
	return GetActiveGameModule() == "TheWildWest"
end

local function IsErlcActive()
	return GetActiveGameModule() == "ERLC"
end

local function IsMm2Active()
	return GetActiveGameModule() == "MurderMystery2"
end

local function IsDaHoodActive()
	return GetActiveGameModule() == "DaHood"
end

local function IsAr2Active()
	return GetActiveGameModule() == "ApocalypseRising2"
end

local function IsFsActive()
	return GetActiveGameModule() == "FallenSurvival"
end

local function ReadNumericHint(instance, keys)
	if not instance then return nil end
	for _, k in ipairs(keys) do
		local attr = instance:GetAttribute(k)
		if IsFiniteNumber(attr) and attr > 0 then
			return attr
		end
		local child = instance:FindFirstChild(k)
		if child and (child:IsA("NumberValue") or child:IsA("IntValue")) and IsFiniteNumber(child.Value) and child.Value > 0 then
			return child.Value
		end
	end
	return nil
end

local function ReadPlayerBounty(player, char)
	if not player then return 0 end
	local bountyKeys = { "Bounty", "WantedBounty", "Wanted" }
	for _, container in ipairs({
		player,
		player:FindFirstChild("States"),
		player:FindFirstChild("leaderstats"),
		player:FindFirstChild("Stats"),
		char,
	}) do
		if container then
			for _, k in ipairs(bountyKeys) do
				local attr = container:GetAttribute(k)
				if IsFiniteNumber(attr) and attr > 0 then
					return attr
				end
				local obj = container:FindFirstChild(k)
				if obj and (obj:IsA("NumberValue") or obj:IsA("IntValue")) and IsFiniteNumber(obj.Value) and obj.Value > 0 then
					return obj.Value
				end
			end
		end
	end
	return 0
end

local function ClassifyTwwFaction(player, char)
	local tww = GameBuildConfig.TheWildWest
	local bounty = ReadPlayerBounty(player, char)

	local labelParts = {}
	if player and player.Team then
		table.insert(labelParts, string.lower(player.Team.Name))
	end
	for _, holder in ipairs({ player, char }) do
		if holder then
			for _, attrKey in ipairs({ "Faction", "Role", "Team", "Alignment" }) do
				local v = holder:GetAttribute(attrKey)
				if type(v) == "string" and #v > 0 then
					table.insert(labelParts, string.lower(v))
				end
			end
		end
	end
	local combined = table.concat(labelParts, " ")

	local faction = "Neutral"
	if ContainsAnyKeyword(combined, tww.FactionKeywords.Outlaw) then
		faction = "Outlaw"
	elseif ContainsAnyKeyword(combined, tww.FactionKeywords.Lawman) then
		faction = "Lawman"
	elseif bounty > 0 then
		-- En TWW un jugador con recompensa activa (y que no es Lawman) se clasifica como Forajido
		faction = "Outlaw"
	elseif ContainsAnyKeyword(combined, tww.FactionKeywords.Civilian) then
		faction = "Civilian"
	end

	return {
		Faction = faction,
		Color = tww.FactionColors[faction] or tww.FactionColors.Neutral,
		Tag = tww.FactionTags[faction] or "",
		Bounty = bounty,
	}
end

local function ShouldAllowTwwFactionESP(factionInfo)
	if not IsTwwActive() or not Config.TwwFactionEsp then
		return true
	end
	local f = factionInfo.Faction
	if f == "Outlaw" then return Config.TwwShowOutlaws end
	if f == "Lawman" then return Config.TwwShowLawmen end
	if f == "Civilian" then return Config.TwwShowCivilians end
	return true
end

-- Resuelve velocidad de proyectil y gravedad para el arma equipada (prioriza atributos reales del Tool)
local function ResolveEquippedWeaponBallistics()
	local tww = GameBuildConfig.TheWildWest
	local weaponName = "None"
	local liveSpeed, liveGrav = nil, nil

	local localChar = ResolvePlayerCharacter(LocalPlayer)
	local tool = localChar and localChar:FindFirstChildOfClass("Tool")
	if tool then
		weaponName = tool.Name
		liveSpeed = ReadNumericHint(tool, tww.LiveSpeedKeys)
		liveGrav = ReadNumericHint(tool, tww.LiveGravityKeys)
		if not liveSpeed then
			local cfgFolder = tool:FindFirstChild("Config") or tool:FindFirstChild("Stats") or tool:FindFirstChild("Configuration")
			if cfgFolder then
				liveSpeed = ReadNumericHint(cfgFolder, tww.LiveSpeedKeys)
				liveGrav = liveGrav or ReadNumericHint(cfgFolder, tww.LiveGravityKeys)
			end
		end
	end

	local selectedClass = Config.TwwWeaponClass
	if selectedClass == "Auto" then
		local lowerName = string.lower(weaponName)
		if ContainsAnyKeyword(lowerName, tww.BowKeywords) then
			selectedClass = "Bow"
		elseif ContainsAnyKeyword(lowerName, tww.RevolverKeywords) then
			selectedClass = "Revolver"
		elseif ContainsAnyKeyword(lowerName, tww.RifleKeywords) then
			selectedClass = "Rifle"
		else
			selectedClass = "Rifle"
		end
	end

	local presetSpeed = Config.TwwRifleSpeed
	if selectedClass == "Revolver" then
		presetSpeed = Config.TwwRevolverSpeed
	elseif selectedClass == "Bow" then
		presetSpeed = Config.TwwBowSpeed
	end

	local finalSpeed = liveSpeed or presetSpeed
	local baseGravity = liveGrav or Config.TwwBulletGravity
	local finalGravity = math.max(0, baseGravity * Config.TwwDropScale)

	return {
		Speed = finalSpeed,
		Gravity = finalGravity,
		WeaponClass = selectedClass,
		WeaponName = weaponName,
		Source = liveSpeed and "LiveTool" or "PresetUncal",
	}
end

-- Solver balístico iterativo puro: compensa velocidad del objetivo (lead) y caída de bala (drop)
-- Sistema de coordenadas Roblox: eje +Y arriba, mano derecha, unidades en studs y segundos.
local function SolveBallisticAimPoint(origin, targetPos, targetVel, projectileSpeed, gravity, maxTime)
	if not IsFiniteVector3(origin) or not IsFiniteVector3(targetPos) then
		return targetPos, 0
	end
	if not IsFiniteNumber(projectileSpeed) or projectileSpeed <= 1 then
		return targetPos, 0
	end

	local vel = IsFiniteVector3(targetVel) and targetVel or Vector3.zero
	local g = (IsFiniteNumber(gravity) and gravity >= 0) and gravity or 0
	local tCap = (IsFiniteNumber(maxTime) and maxTime > 0) and maxTime or 3.0

	local dist0 = (targetPos - origin).Magnitude
	if dist0 < 1e-3 then
		return targetPos, 0
	end

	local t = math.clamp(dist0 / projectileSpeed, 0, tCap)
	local solvedPos = targetPos

	for _ = 1, 4 do
		local dropOffset = 0.5 * g * t * t
		solvedPos = Vector3.new(
			targetPos.X + (vel.X * t),
			targetPos.Y + (vel.Y * t) + dropOffset,
			targetPos.Z + (vel.Z * t)
		)
		local newDist = (solvedPos - origin).Magnitude
		t = math.clamp(newDist / projectileSpeed, 0, tCap)
	end

	if not IsFiniteVector3(solvedPos) then
		return targetPos, 0
	end
	return solvedPos, t
end

local CachedWeaponBallistics = {
	Speed = Config.TwwRifleSpeed,
	Gravity = Config.TwwBulletGravity,
	WeaponClass = "Rifle",
	WeaponName = "None",
	Source = "PresetUncal",
}
local CachedTwwActive = false


-- ============================================================================
-- 3C. MÓDULO C: MURDER MYSTERY 2 (ROLES, GUN/KNIFE AIMBOT & SILENT AIM)
-- ============================================================================
local function ClassifyMm2ToolKind(tool)
	if not tool or not tool:IsA("Tool") then return nil end
	local mm2 = GameBuildConfig.MurderMystery2
	local name = tool.Name
	if mm2.ExactKnifeNames[name] then return "Knife" end
	if mm2.ExactGunNames[name] then return "Gun" end

	local lower = string.lower(name)
	if ContainsAnyKeyword(lower, mm2.IgnoredToolKeywords) then
		return nil
	end
	-- Inspección auxiliar por hijos típicos de armas MM2 si el Tool tiene nombre de skin
	if tool:FindFirstChild("KnifeLocal") or tool:FindFirstChild("Throw") then
		return "Knife"
	end
	if tool:FindFirstChild("GunLocal") or tool:FindFirstChild("CreateBeam") then
		return "Gun"
	end
	if ContainsAnyKeyword(lower, mm2.KnifeKeywords) then return "Knife" end
	if ContainsAnyKeyword(lower, mm2.GunKeywords) then return "Gun" end
	return nil
end

local function ClassifyMm2Role(player, char)
	local mm2 = GameBuildConfig.MurderMystery2
	local role = "Innocent"
	local hasKnife, hasGun = false, false

	if player then
		-- 1) Revisión directa de Character (equipado) y Backpack (inventario)
		local containers = {}
		local c = char or ResolvePlayerCharacter(player)
		if c then table.insert(containers, c) end
		local bp = player:FindFirstChildOfClass("Backpack")
		if bp then table.insert(containers, bp) end

		for _, cont in ipairs(containers) do
			for _, child in ipairs(cont:GetChildren()) do
				if child:IsA("Tool") then
					local kind = ClassifyMm2ToolKind(child)
					if kind == "Knife" then
						hasKnife = true
					elseif kind == "Gun" then
						hasGun = true
					end
				end
			end
		end

		-- 2) Respaldo por atributos si el juego expone Role en Player o Character
		if not hasKnife and not hasGun then
			for _, holder in ipairs({ player, c }) do
				if holder then
					local rAttr = holder:GetAttribute("Role")
					if type(rAttr) == "string" then
						local rl = string.lower(rAttr)
						if string.find(rl, "murder", 1, true) then
							hasKnife = true
						elseif string.find(rl, "sheriff", 1, true) or string.find(rl, "hero", 1, true) then
							hasGun = true
						end
					end
				end
			end
		end
	end

	if hasKnife then
		role = "Murderer"
	elseif hasGun then
		role = "Sheriff"
	else
		role = "Innocent"
	end

	return {
		Role = role,
		Color = mm2.RoleColors[role] or mm2.RoleColors.Innocent,
		Tag = mm2.RoleTags[role] or "INNOCENT",
		HasKnife = hasKnife,
		HasGun = hasGun,
	}
end

local function ShouldAllowMm2RoleESP(roleInfo)
	if not IsMm2Active() or not Config.Mm2RoleEsp then
		return true
	end
	local r = roleInfo.Role
	if r == "Murderer" then return Config.Mm2ShowMurderer end
	if r == "Sheriff" then return Config.Mm2ShowSheriff end
	return Config.Mm2ShowInnocents
end

local function ResolveLocalMm2CombatState()
	local localChar = ResolvePlayerCharacter(LocalPlayer)
	local equippedTool = localChar and localChar:FindFirstChildOfClass("Tool")
	local detectedKind = equippedTool and ClassifyMm2ToolKind(equippedTool) or "None"

	-- Si el usuario no tiene el arma en la mano pero sí en la mochila, detectamos el rol local
	local localRoleInfo = ClassifyMm2Role(LocalPlayer, localChar)
	local activeMode = "None"

	if Config.Mm2CombatMode == "Off" then
		activeMode = "None"
	elseif Config.Mm2CombatMode == "Gun" then
		activeMode = "Gun"
	elseif Config.Mm2CombatMode == "Knife" then
		activeMode = "Knife"
	else
		if detectedKind == "Gun" or detectedKind == "Knife" then
			activeMode = detectedKind
		elseif localRoleInfo.Role == "Sheriff" then
			activeMode = "Gun"
		elseif localRoleInfo.Role == "Murderer" then
			activeMode = "Knife"
		else
			activeMode = "None"
		end
	end

	-- Cachear Remotes que pertenecen exclusivamente al Tool Gun/Knife equipado (evita recorridos dentro de __namecall)
	local remotes = {}
	if equippedTool and (detectedKind == "Gun" or detectedKind == "Knife" or activeMode == "Gun" or activeMode == "Knife") then
		for _, desc in ipairs(equippedTool:GetDescendants()) do
			if desc:IsA("RemoteEvent") or desc:IsA("RemoteFunction") then
				table.insert(remotes, desc)
				if #remotes >= 8 then break end
			end
		end
	end

	local hrp = GetRootPart(localChar)
	local originPos = (Cam and Cam.CFrame.Position) or (hrp and hrp.Position) or Vector3.zero

	return {
		Active = IsMm2Active(),
		Mode = activeMode, -- "Gun", "Knife", "None"
		LocalRole = localRoleInfo.Role,
		WeaponName = equippedTool and equippedTool.Name or "None",
		ToolRemotes = remotes,
		OriginPos = originPos,
	}
end

local CachedMm2State = {
	Active = false,
	Mode = "None",
	LocalRole = "Innocent",
	WeaponName = "None",
	ToolRemotes = {},
	OriginPos = Vector3.zero,
}


-- ============================================================================
-- 3D. MÓDULO B: EMERGENCY RESPONSE: LIBERTY COUNTY (ER:LC)
-- ============================================================================
local function ReadFlagOrPositiveNumber(containers, keys)
	for _, cont in ipairs(containers) do
		if cont then
			for _, k in ipairs(keys) do
				local attr = cont:GetAttribute(k)
				if attr == true then
					return true, 1
				elseif IsFiniteNumber(attr) and attr > 0 then
					return true, attr
				elseif type(attr) == "string" and #attr > 0 then
					local low = string.lower(attr)
					if low == "true" or low == "wanted" or low == "cuffed" or low == "criminal" or low == "downed" then
						return true, 1
					end
				end

				local obj = cont:FindFirstChild(k)
				if obj then
					if obj:IsA("BoolValue") and obj.Value == true then
						return true, 1
					elseif (obj:IsA("NumberValue") or obj:IsA("IntValue")) and IsFiniteNumber(obj.Value) and obj.Value > 0 then
						return true, obj.Value
					elseif obj:IsA("StringValue") and #obj.Value > 0 then
						local low = string.lower(obj.Value)
						if low == "true" or low == "wanted" or low == "cuffed" or low == "criminal" then
							return true, 1
						end
					end
				end
			end
		end
	end
	return false, 0
end

local function IsErlcFirearmTool(tool)
	if not tool or not tool:IsA("Tool") then return false end
	local erlc = GameBuildConfig.ERLC
	local lower = string.lower(tool.Name)

	-- Excluir herramientas utilitarias primero (evita falsos positivos como "Radar Gun" o "Taser")
	if ContainsAnyKeyword(lower, erlc.NonFirearmKeywords) then
		return false
	end
	if ContainsAnyKeyword(lower, erlc.FirearmKeywords) then
		return true
	end

	-- Respaldo por atributos o hijos típicos de armas de fuego (munición / cargador / cadencia)
	for _, ammoKey in ipairs({ "Ammo", "CurrentAmmo", "MagSize", "MaxAmmo", "FireRate", "RPM", "Damage" }) do
		if tool:GetAttribute(ammoKey) ~= nil or tool:FindFirstChild(ammoKey) ~= nil then
			return true
		end
	end
	return false
end

local function IsCharacterDrivingVehicle(char)
	if not char then return false end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum then return false end
	local seat = hum.SeatPart
	if seat and seat:IsA("VehicleSeat") then
		return true
	end
	return false
end

local function ClassifyErlcRole(player, char)
	local erlc = GameBuildConfig.ERLC
	local c = char or (player and ResolvePlayerCharacter(player)) or nil

	local containers = {}
	if player then
		table.insert(containers, player)
		local st = player:FindFirstChild("States")
		if st then table.insert(containers, st) end
		local ls = player:FindFirstChild("leaderstats")
		if ls then table.insert(containers, ls) end
		local stats = player:FindFirstChild("Stats")
		if stats then table.insert(containers, stats) end
	end
	if c then table.insert(containers, c) end

	local isWanted, wantedLevel = ReadFlagOrPositiveNumber(containers, erlc.WantedKeys)
	local isCuffed = ReadFlagOrPositiveNumber(containers, erlc.CuffedKeys)
	local isDowned = ReadFlagOrPositiveNumber(containers, erlc.DownedKeys)
	local inSafezone = ReadFlagOrPositiveNumber(containers, erlc.SafezoneKeys)

	local equippedTool = c and c:FindFirstChildOfClass("Tool") or nil
	local isArmed = equippedTool and IsErlcFirearmTool(equippedTool) or false

	-- Determinar departamento base desde Team.Name y atributos
	local teamLower = (player and player.Team and string.lower(player.Team.Name)) or ""
	if #teamLower == 0 and player then
		local tAttr = player:GetAttribute("Team") or player:GetAttribute("Department")
		if type(tAttr) == "string" then teamLower = string.lower(tAttr) end
	end

	local baseDept = "Civilian"
	if ContainsAnyKeyword(teamLower, erlc.RoleTeamKeywords.Sheriff) then
		baseDept = "Sheriff"
	elseif ContainsAnyKeyword(teamLower, erlc.RoleTeamKeywords.Police) then
		baseDept = "Police"
	elseif ContainsAnyKeyword(teamLower, erlc.RoleTeamKeywords.Fire) then
		baseDept = "Fire"
	elseif ContainsAnyKeyword(teamLower, erlc.RoleTeamKeywords.DOT) then
		baseDept = "DOT"
	elseif ContainsAnyKeyword(teamLower, erlc.RoleTeamKeywords.Civilian) then
		baseDept = "Civilian"
	end

	-- Si un civil está buscado, su rol visual y táctico es Criminal
	local role = baseDept
	if isWanted and baseDept == "Civilian" then
		role = "Criminal"
	end

	local isLeo = (baseDept == "Police" or baseDept == "Sheriff")
	local isNonCombatant = (baseDept == "Fire" or baseDept == "DOT")

	return {
		Role = role, -- "Police", "Sheriff", "Fire", "DOT", "Civilian", "Criminal"
		BaseDept = baseDept,
		Color = erlc.RoleColors[role] or erlc.RoleColors.Civilian,
		Tag = erlc.RoleTags[role] or "CIV",
		IsLeo = isLeo,
		IsNonCombatant = isNonCombatant,
		IsWanted = isWanted,
		WantedLevel = wantedLevel,
		IsCuffed = isCuffed,
		IsDowned = isDowned,
		InSafezone = inSafezone,
		IsArmed = isArmed,
		WeaponName = equippedTool and equippedTool.Name or "None",
	}
end

local function ShouldAllowErlcRoleESP(erlcInfo)
	if not IsErlcActive() or not Config.ErlcRoleEsp then
		return true
	end
	local r = erlcInfo.Role
	if r == "Police" then return Config.ErlcShowPolice end
	if r == "Sheriff" then return Config.ErlcShowSheriff end
	if r == "Fire" then return Config.ErlcShowFire end
	if r == "DOT" then return Config.ErlcShowDot end
	if r == "Criminal" then return Config.ErlcShowCriminals end
	return Config.ErlcShowCivilians
end

local function AreErlcAllies(localInfo, targetInfo)
	if not localInfo or not targetInfo then return false end
	-- Policía y Sheriff (LCSO) son aliados interdepartamentales en ER:LC
	if Config.ErlcCrossDepartmentAlly and localInfo.IsLeo and targetInfo.IsLeo then
		return true
	end
	-- Mismo departamento no civil (Police-Police, Sheriff-Sheriff, Fire-Fire, DOT-DOT)
	if localInfo.BaseDept ~= "Civilian" and localInfo.BaseDept == targetInfo.BaseDept then
		return true
	end
	return false
end

local function ResolveLocalErlcState()
	local localChar = ResolvePlayerCharacter(LocalPlayer)
	local localInfo = ClassifyErlcRole(LocalPlayer, localChar)
	local isDriving = IsCharacterDrivingVehicle(localChar)

	local suppressed = false
	local suppressReason = "Ready"
	if Config.ErlcPauseWhileDriving and isDriving then
		suppressed = true
		suppressReason = "Driving"
	elseif Config.ErlcRespectCombatState and (localInfo.IsCuffed or localInfo.IsDowned or localInfo.InSafezone) then
		suppressed = true
		suppressReason = localInfo.IsCuffed and "Cuffed" or (localInfo.IsDowned and "Downed" or "Safezone")
	elseif Config.ErlcRequireFirearm and not localInfo.IsArmed then
		suppressed = true
		suppressReason = "NoFirearm"
	end

	return {
		Active = IsErlcActive(),
		LocalInfo = localInfo,
		IsDriving = isDriving,
		IsArmed = localInfo.IsArmed,
		WeaponName = localInfo.WeaponName,
		CombatSuppressed = suppressed,
		SuppressReason = suppressReason,
	}
end

local CachedErlcState = {
	Active = false,
	LocalInfo = nil,
	IsDriving = false,
	IsArmed = false,
	WeaponName = "None",
	CombatSuppressed = false,
	SuppressReason = "Idle",
}


-- ============================================================================
-- 3E. MÓDULO D: DA HOOD (PING PREDICTION, RESOLVER, KNOCK CHECK & TARGET LOCK)
-- ============================================================================
local DaHoodPosTracker = setmetatable({}, { __mode = "k" })
local DaHoodResolvedPartVel = setmetatable({}, { __mode = "k" })
local DaHoodLockedPlayer = nil

local function ReadLocalPingMs()
	local okStats, pingVal = pcall(function()
		local net = StatsService and StatsService:FindFirstChild("Network")
		local serverStats = net and net:FindFirstChild("ServerStatsItem")
		local dataPing = serverStats and serverStats:FindFirstChild("Data Ping")
		if dataPing then
			return dataPing:GetValue()
		end
		return nil
	end)
	if okStats and IsFiniteNumber(pingVal) and pingVal >= 0 then
		return math.clamp(pingVal, 0, 1000)
	end
	local okNet, netPing = pcall(function()
		return LocalPlayer:GetNetworkPing() * 1000
	end)
	if okNet and IsFiniteNumber(netPing) and netPing >= 0 then
		return math.clamp(netPing, 0, 1000)
	end
	return 0
end

local function ComputeDaHoodEffectivePrediction(pingMs)
	if Config.DhAutoPingPrediction then
		local pSec = math.clamp((IsFiniteNumber(pingMs) and pingMs or 0) / 1000, 0, 1.0)
		return math.clamp(Config.DhPingBase + (pSec * Config.DhPingScale), 0, 0.5)
	end
	return math.clamp(Config.DhPrediction, 0, 0.5)
end

local function ReadDaHoodCrewId(player)
	if not player then return nil end
	local df = player:FindFirstChild("DataFolder")
	local info = df and df:FindFirstChild("Information")
	local crewObj = info and info:FindFirstChild("Crew")
	if crewObj and (crewObj:IsA("StringValue") or crewObj:IsA("IntValue") or crewObj:IsA("NumberValue")) then
		local s = tostring(crewObj.Value)
		if #s > 0 and s ~= "0" then
			return s
		end
	end
	local attrCrew = player:GetAttribute("Crew")
	if attrCrew ~= nil then
		local s = tostring(attrCrew)
		if #s > 0 and s ~= "0" then
			return s
		end
	end
	return nil
end

local function AreDaHoodCrewAllies(player)
	if not Config.DhCrewCheck or not player then return false end
	local localCrew = ReadDaHoodCrewId(LocalPlayer)
	if not localCrew then return false end
	local targetCrew = ReadDaHoodCrewId(player)
	return (targetCrew ~= nil and targetCrew == localCrew)
end

local function ClassifyDaHoodState(player, char)
	local dh = GameBuildConfig.DaHood
	local c = char or (player and ResolvePlayerCharacter(player)) or nil
	local bodyEffects = c and c:FindFirstChild("BodyEffects") or nil

	local isKnocked = false
	local isGrabbed = false
	local isAirborne = false
	local weaponName = "None"

	if c then
		local containers = { c }
		if bodyEffects then table.insert(containers, bodyEffects) end
		if player then table.insert(containers, player) end

		isKnocked = ReadFlagOrPositiveNumber(containers, dh.KnockKeys)
		isGrabbed = ReadFlagOrPositiveNumber(containers, dh.GrabbedKeys)
			or (c:FindFirstChild("GRABBING_CONSTRAINT") ~= nil)

		local hum = c:FindFirstChildOfClass("Humanoid")
		if hum then
			local st = hum:GetState()
			if st == Enum.HumanoidStateType.Freefall or st == Enum.HumanoidStateType.Jumping then
				isAirborne = true
			end
			-- Respaldo si K.O no está en BodyEffects pero el jugador está tirado con vida mínima
			if not isKnocked and hum.Health <= 5 and hum.PlatformStand then
				isKnocked = true
			end
		end

		local tool = c:FindFirstChildOfClass("Tool")
		if tool then
			weaponName = tool.Name
		end
	end

	local tracker = player and DaHoodPosTracker[player] or nil
	local isAnomalous = (tracker and tracker.Anomalous) and true or false
	local isLocked = (DaHoodLockedPlayer ~= nil and SameInstance(player, DaHoodLockedPlayer))
	local isCrew = AreDaHoodCrewAllies(player)

	local color = dh.Colors.Enemy
	if isLocked then
		color = dh.Colors.Locked
	elseif isKnocked or isGrabbed then
		color = dh.Colors.Knocked
	elseif isCrew then
		color = dh.Colors.Crew
	end

	return {
		IsKnocked = isKnocked,
		IsGrabbed = isGrabbed,
		IsAirborne = isAirborne,
		IsAnomalous = isAnomalous,
		IsLocked = isLocked,
		IsCrew = isCrew,
		WeaponName = weaponName,
		Color = color,
	}
end

-- Resolver básico por frame: compara AssemblyLinearVelocity contra el desplazamiento real (delta pos / dt)
-- Detecta anti-aim / velocity spoofers y guarda la velocidad resuelta en tabla pura (hook-safe).
local function UpdateDaHoodResolverStep()
	if not IsDaHoodActive() then return end
	local now = os.clock()
	local threshold = Config.DhResolverThreshold
	local mode = Config.DhResolverMode

	for _, player in ipairs(Players:GetPlayers()) do
		if IsLocalPlayer(player) then continue end
		local char = ResolvePlayerCharacter(player)
		local root = GetRootPart(char)
		if not char or not root then
			DaHoodPosTracker[player] = nil
			continue
		end

		local currPos = root.Position
		if not IsFiniteVector3(currPos) then continue end

		local reportedVel = GetPartVelocity(root)
		local entry = DaHoodPosTracker[player]
		local deltaVel = Vector3.zero

		if entry then
			local dt = now - entry.LastTime
			if dt >= 0.004 and dt <= 0.35 then
				local disp = currPos - entry.LastPos
				-- Descartar saltos de teletransporte/respawn (> 35 studs en un frame) para no contaminar la velocidad
				if disp.Magnitude <= 35 then
					local rawDelta = disp / dt
					if IsFiniteVector3(rawDelta) then
						deltaVel = entry.SmoothedVel:Lerp(rawDelta, 0.38)
					else
						deltaVel = entry.SmoothedVel
					end
				else
					deltaVel = Vector3.zero
				end
			else
				deltaVel = entry.SmoothedVel
			end
		end

		local repMag = reportedVel.Magnitude
		local divergence = (reportedVel - deltaVel).Magnitude
		local ySpoof = (math.abs(reportedVel.Y) > 75 and math.abs(deltaVel.Y) < 20)
		local anomalous = (repMag > threshold) or (divergence > threshold) or ySpoof

		local resolvedVel = reportedVel
		if mode == "ForceDelta" then
			resolvedVel = deltaVel
		elseif mode == "Auto" and anomalous then
			resolvedVel = deltaVel
		elseif mode == "Zero" and anomalous then
			resolvedVel = Vector3.zero
		end
		if not IsFiniteVector3(resolvedVel) then
			resolvedVel = Vector3.zero
		end

		DaHoodPosTracker[player] = {
			LastPos = currPos,
			LastTime = now,
			SmoothedVel = deltaVel,
			ResolvedVel = resolvedVel,
			Anomalous = anomalous,
		}

		-- Asociar velocidad resuelta a las partes objetivo habituales para lectura O(1) sin llamadas a Instance
		DaHoodResolvedPartVel[root] = resolvedVel
		local head = char:FindFirstChild("Head")
		if head then DaHoodResolvedPartVel[head] = resolvedVel end
		local upper = char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")
		if upper then DaHoodResolvedPartVel[upper] = resolvedVel end
		local lower = char:FindFirstChild("LowerTorso")
		if lower then DaHoodResolvedPartVel[lower] = resolvedVel end
	end
end

local CachedDaHoodState = {
	Active = false,
	PingMs = 0,
	EffectivePrediction = Config.DhPrediction,
	MainEvent = nil,
	LockedPlayer = nil,
	LockedPart = nil,
	LockedAirborne = false,
	SilentPartAirborne = false,
}

local function ResolveDaHoodMainEvent()
	for _, name in ipairs(GameBuildConfig.DaHood.MainEventNames) do
		local found = ReplicatedStorage:FindFirstChild(name)
		if found and found:IsA("RemoteEvent") then
			return found
		end
	end
	return nil
end

local function IsDaHoodPlayerLockable(player)
	if not player or not player.Parent or IsLocalPlayer(player) then return false, nil end
	local char = ResolvePlayerCharacter(player)
	if not char then return false, nil end
	local hp = GetCharacterHealth(char)
	if hp <= 0 then return false, nil end
	if Config.TeamCheck and AreDaHoodCrewAllies(player) then return false, nil end
	local dhInfo = ClassifyDaHoodState(player, char)
	if Config.DhKnockCheck and (dhInfo.IsKnocked or dhInfo.IsGrabbed) then
		return false, nil
	end
	local part = GetTargetPart(char, Config.TargetPart)
	if not part then return false, nil end
	return true, part, dhInfo
end

local function ToggleDaHoodTargetLock()
	if not IsDaHoodActive() or not Config.DhTargetLockEnabled or not Cam then return end
	if DaHoodLockedPlayer then
		DaHoodLockedPlayer = nil
		CachedDaHoodState.LockedPlayer = nil
		CachedDaHoodState.LockedPart = nil
		Config.CurrentAimTarget = nil
		Config.CurrentAimPlayer = nil
		AimAccumX, AimAccumY = 0, 0
		return
	end

	local aimOrigin = GetAimOrigin2D()
	local bestPlr, bestPart, bestDist = nil, nil, math.max(Config.FovSize, 260)
	for _, player in ipairs(Players:GetPlayers()) do
		local ok, part = IsDaHoodPlayerLockable(player)
		if ok and part then
			local sp, onScreen = Cam:WorldToViewportPoint(part.Position)
			if onScreen and sp.Z > 0.1 then
				local d = (Vector2.new(sp.X, sp.Y) - aimOrigin).Magnitude
				if d < bestDist then
					bestDist = d
					bestPlr = player
					bestPart = part
				end
			end
		end
	end

	if bestPlr and bestPart then
		DaHoodLockedPlayer = bestPlr
		CachedDaHoodState.LockedPlayer = bestPlr
		CachedDaHoodState.LockedPart = bestPart
	end
end

-- Redirección pura para ReplicatedStorage.MainEvent:FireServer("UpdateMousePos", pos) en Da Hood
local function RedirectDaHoodMainEventArgs(args, argCount, targetPos)
	if argCount < 2 or type(args[1]) ~= "string" then
		return false
	end
	local cmd = args[1]
	local allowedCmd = GameBuildConfig.DaHood.MousePosRemoteCommands[cmd]
	if not allowedCmd then
		local low = string.lower(cmd)
		if not string.find(low, "mousepos", 1, true) then
			return false
		end
	end

	local modified = false
	for i = 2, argCount do
		local a = args[i]
		local t = typeof(a)
		if t == "Vector3" and IsFiniteVector3(a) then
			args[i] = targetPos
			modified = true
		elseif t == "CFrame" and IsFiniteVector3(a.Position) then
			args[i] = CFrame.new(targetPos)
			modified = true
		elseif t == "table" then
			local cloned = {}
			local tableChanged = false
			for k, v in pairs(a) do
				if typeof(v) == "Vector3" and IsFiniteVector3(v) then
					cloned[k] = targetPos
					tableChanged = true
				else
					cloned[k] = v
				end
			end
			if tableChanged then
				args[i] = cloned
				modified = true
			end
		end
	end
	return modified
end


-- ============================================================================
-- 3F. MÓDULO E: APOCALYPSE RISING 2 (SQUADS, EQUIPPED WEAPONS, BALLISTICS & TWEEN TP)
-- ============================================================================
local function ReadAr2SquadId(player)
	if not player then return nil end
	-- 1) Atributos directos en Player o Character
	for _, holder in ipairs({ player, ResolvePlayerCharacter(player) }) do
		if holder then
			for _, attrKey in ipairs({ "Squad", "SquadId", "Group", "GroupId", "Party", "PartyId" }) do
				local v = holder:GetAttribute(attrKey)
				if v ~= nil then
					local s = tostring(v)
					if #s > 0 and s ~= "0" and s ~= "None" then
						return s
					end
				end
			end
		end
	end

	-- 2) ValueObjects bajo Player / Stats / States
	for _, cont in ipairs({ player, player:FindFirstChild("Stats"), player:FindFirstChild("States") }) do
		if cont then
			for _, k in ipairs({ "Squad", "Group", "Party" }) do
				local obj = cont:FindFirstChild(k)
				if obj then
					if (obj:IsA("StringValue") or obj:IsA("IntValue") or obj:IsA("NumberValue")) then
						local s = tostring(obj.Value)
						if #s > 0 and s ~= "0" then return s end
					elseif obj:IsA("ObjectValue") and obj.Value ~= nil then
						return obj.Value:GetFullName()
					end
				end
			end
		end
	end

	-- 3) Carpetas ReplicatedStorage.Squads / Groups donde los miembros aparecen por nombre
	for _, folderName in ipairs({ "Squads", "Groups", "Parties" }) do
		local container = ReplicatedStorage:FindFirstChild(folderName)
		if container then
			for _, sq in ipairs(container:GetChildren()) do
				if sq:FindFirstChild(player.Name) then
					return folderName .. ":" .. sq.Name
				end
				local members = sq:FindFirstChild("Members")
				if members and members:FindFirstChild(player.Name) then
					return folderName .. ":" .. sq.Name
				end
			end
		end
	end

	return nil
end

local function AreAr2SquadAllies(player)
	if not player then return false end
	if IsLocalPlayer(player) then return true end
	if not Config.Ar2SquadCheck then return false end
	if IsTeammate(player) then return true end
	local localSq = ReadAr2SquadId(LocalPlayer)
	if not localSq then return false end
	local targetSq = ReadAr2SquadId(player)
	return (targetSq ~= nil and targetSq == localSq)
end

-- AR2 suele montar el arma equipada dentro de Character.Equipped o como Model/Tool en Character
local function DetectAr2EquippedWeapon(char)
	if not char then return "None", nil end
	local ar2 = GameBuildConfig.ApocalypseRising2

	-- 1) Tool estándar si existe
	local tool = char:FindFirstChildOfClass("Tool")
	if tool then
		return tool.Name, tool
	end

	-- 2) Carpeta/Modelo Equipped (patrón habitual de AR2)
	local eqFolder = char:FindFirstChild("Equipped")
	if eqFolder then
		for _, child in ipairs(eqFolder:GetChildren()) do
			if child:IsA("Model") or child:IsA("Tool") then
				local low = string.lower(child.Name)
				if not ContainsAnyKeyword(low, ar2.NonWeaponModelKeywords) then
					return child.Name, child
				end
			end
		end
	end

	-- 3) Atributo en Character o Model directo con nombre de arma conocida
	local attrWep = char:GetAttribute("EquippedWeapon") or char:GetAttribute("CurrentWeapon") or char:GetAttribute("Weapon")
	if type(attrWep) == "string" and #attrWep > 0 then
		return attrWep, nil
	end

	for _, child in ipairs(char:GetChildren()) do
		if child:IsA("Model") then
			local low = string.lower(child.Name)
			if not ContainsAnyKeyword(low, ar2.NonWeaponModelKeywords) then
				if ContainsAnyKeyword(low, ar2.SniperKeywords)
					or ContainsAnyKeyword(low, ar2.RifleKeywords)
					or ContainsAnyKeyword(low, ar2.PistolSmgKeywords) then
					return child.Name, child
				end
			end
		end
	end

	return "None", nil
end

local function ClassifyAr2Player(player, char)
	local ar2 = GameBuildConfig.ApocalypseRising2
	local c = char or (player and ResolvePlayerCharacter(player)) or nil
	local isSquad = AreAr2SquadAllies(player)
	local weaponName = DetectAr2EquippedWeapon(c)

	return {
		IsSquad = isSquad,
		WeaponName = weaponName,
		Color = isSquad and ar2.Colors.Squad or ar2.Colors.Enemy,
		Tag = isSquad and "SQUAD" or "",
	}
end

local function ResolveAr2WeaponBallistics()
	local ar2 = GameBuildConfig.ApocalypseRising2
	local localChar = ResolvePlayerCharacter(LocalPlayer)
	local weaponName, weaponObj = DetectAr2EquippedWeapon(localChar)

	local liveSpeed, liveGrav = nil, nil
	if weaponObj then
		liveSpeed = ReadNumericHint(weaponObj, ar2.LiveSpeedKeys)
		liveGrav = ReadNumericHint(weaponObj, ar2.LiveGravityKeys)
		if not liveSpeed then
			local cfg = weaponObj:FindFirstChild("Config") or weaponObj:FindFirstChild("Stats") or weaponObj:FindFirstChild("FireConfig")
			if cfg then
				liveSpeed = ReadNumericHint(cfg, ar2.LiveSpeedKeys)
				liveGrav = liveGrav or ReadNumericHint(cfg, ar2.LiveGravityKeys)
			end
		end
	end

	local selectedClass = Config.Ar2WeaponClass
	if selectedClass == "Auto" then
		local low = string.lower(weaponName)
		if ContainsAnyKeyword(low, ar2.SniperKeywords) then
			selectedClass = "Sniper"
		elseif ContainsAnyKeyword(low, ar2.PistolSmgKeywords) then
			selectedClass = "PistolSMG"
		else
			selectedClass = "Rifle"
		end
	end

	local presetSpeed = Config.Ar2RifleSpeed
	if selectedClass == "Sniper" then
		presetSpeed = Config.Ar2SniperSpeed
	elseif selectedClass == "PistolSMG" then
		presetSpeed = Config.Ar2PistolSmgSpeed
	end

	local finalSpeed = liveSpeed or presetSpeed
	local baseGrav = liveGrav or Config.Ar2BulletGravity
	local finalGrav = math.max(0, baseGrav * Config.Ar2DropScale)

	return {
		Speed = finalSpeed,
		Gravity = finalGrav,
		WeaponClass = selectedClass,
		WeaponName = weaponName,
		Source = liveSpeed and "LiveWeapon" or "PresetUncal",
	}
end

local CachedAr2State = {
	Active = false,
	IsDriving = false,
	CombatSuppressed = false,
	Ballistics = {
		Speed = Config.Ar2RifleSpeed,
		Gravity = Config.Ar2BulletGravity * Config.Ar2DropScale,
		WeaponClass = "Rifle",
		WeaponName = "None",
		Source = "PresetUncal",
	},
}

local function ResolveLocalAr2State()
	local localChar = ResolvePlayerCharacter(LocalPlayer)
	local driving = IsCharacterDrivingVehicle(localChar)
	local ballistics = ResolveAr2WeaponBallistics()
	local suppressed = (Config.Ar2PauseWhileDriving and driving) and true or false
	return {
		Active = IsAr2Active(),
		IsDriving = driving,
		CombatSuppressed = suppressed,
		Ballistics = ballistics,
	}
end

-- Helper acotado para obtener zombies vivos en AR2 (usado por World ESP y por Ar2TargetZombies)
local function CollectAr2LivingZombies(maxCount)
	local results = {}
	local cap = maxCount or 80
	local ar2 = GameBuildConfig.ApocalypseRising2
	local seen = {}
	for _, segs in ipairs(ar2.ZombieContainerPaths) do
		local container = ResolvePathFromWorkspace(segs)
		if container then
			for _, child in ipairs(container:GetChildren()) do
				if not seen[child] and child:IsA("Model") then
					local hp = GetCharacterHealth(child)
					if hp > 0 then
						seen[child] = true
						table.insert(results, child)
						if #results >= cap then
							return results
						end
					end
				end
			end
		end
	end
	return results
end


-- ============================================================================
-- 3G. MÓDULO F: FALLEN SURVIVAL (CLAN/TEAM, SLEEPERS, BALLISTICS & WORLD ESP)
-- ============================================================================
local function ReadFsTeamOrClanId(player)
	if not player then return nil end
	for _, holder in ipairs({ player, ResolvePlayerCharacter(player) }) do
		if holder then
			for _, attrKey in ipairs({ "Clan", "ClanId", "TeamId", "Group", "GroupId", "Squad", "Party" }) do
				local v = holder:GetAttribute(attrKey)
				if v ~= nil then
					local s = tostring(v)
					if #s > 0 and s ~= "0" and s ~= "None" then
						return s
					end
				end
			end
		end
	end

	for _, cont in ipairs({ player, player:FindFirstChild("Stats"), player:FindFirstChild("States"), player:FindFirstChild("Data") }) do
		if cont then
			for _, k in ipairs({ "Clan", "ClanId", "Team", "Group", "Squad" }) do
				local obj = cont:FindFirstChild(k)
				if obj then
					if obj:IsA("StringValue") or obj:IsA("IntValue") or obj:IsA("NumberValue") then
						local s = tostring(obj.Value)
						if #s > 0 and s ~= "0" and s ~= "None" then return s end
					elseif obj:IsA("ObjectValue") and obj.Value ~= nil then
						return obj.Value:GetFullName()
					end
				end
			end
		end
	end

	for _, folderName in ipairs({ "Clans", "Teams", "Groups", "Squads" }) do
		local container = ReplicatedStorage:FindFirstChild(folderName)
		if container then
			for _, grp in ipairs(container:GetChildren()) do
				if grp:FindFirstChild(player.Name) then
					return folderName .. ":" .. grp.Name
				end
				local members = grp:FindFirstChild("Members")
				if members and members:FindFirstChild(player.Name) then
					return folderName .. ":" .. grp.Name
				end
			end
		end
	end

	return nil
end

local function AreFsAllies(player)
	if not player then return false end
	if IsLocalPlayer(player) then return true end
	if not Config.FsTeamCheck then return false end
	if IsTeammate(player) then return true end
	local localClan = ReadFsTeamOrClanId(LocalPlayer)
	if not localClan then return false end
	local targetClan = ReadFsTeamOrClanId(player)
	return (targetClan ~= nil and targetClan == localClan)
end

local function DetectFsEquippedWeapon(char)
	if not char then return "None", nil end
	local fs = GameBuildConfig.FallenSurvival

	local tool = char:FindFirstChildOfClass("Tool")
	if tool then
		return tool.Name, tool
	end

	for _, holderName in ipairs({ "Equipped", "HeldItem", "ActiveItem", "Weapon" }) do
		local holder = char:FindFirstChild(holderName)
		if holder then
			if holder:IsA("Tool") then
				return holder.Name, holder
			elseif holder:IsA("Folder") or holder:IsA("Model") then
				for _, child in ipairs(holder:GetChildren()) do
					if child:IsA("Model") or child:IsA("Tool") then
						local low = string.lower(child.Name)
						if not ContainsAnyKeyword(low, fs.NonWeaponModelKeywords) then
							return child.Name, child
						end
					end
				end
			end
		end
	end

	local attrWep = char:GetAttribute("EquippedItem") or char:GetAttribute("EquippedWeapon") or char:GetAttribute("Weapon") or char:GetAttribute("ActiveTool")
	if type(attrWep) == "string" and #attrWep > 0 then
		return attrWep, nil
	end

	for _, child in ipairs(char:GetChildren()) do
		if child:IsA("Model") then
			local low = string.lower(child.Name)
			if not ContainsAnyKeyword(low, fs.NonWeaponModelKeywords) then
				if ContainsAnyKeyword(low, fs.BowKeywords)
					or ContainsAnyKeyword(low, fs.SniperKeywords)
					or ContainsAnyKeyword(low, fs.RifleKeywords)
					or ContainsAnyKeyword(low, fs.PistolSmgKeywords) then
					return child.Name, child
				end
			end
		end
	end

	return "None", nil
end

local function ClassifyFsPlayer(player, char)
	local fs = GameBuildConfig.FallenSurvival
	local c = char or (player and ResolvePlayerCharacter(player)) or nil

	local containers = {}
	if c then
		table.insert(containers, c)
		local st = c:FindFirstChild("States") or c:FindFirstChild("Status")
		if st then table.insert(containers, st) end
	end
	if player then
		table.insert(containers, player)
		local pst = player:FindFirstChild("States") or player:FindFirstChild("Stats")
		if pst then table.insert(containers, pst) end
	end

	local isSleeper = ReadFlagOrPositiveNumber(containers, fs.SleeperKeys)
	local isDowned = ReadFlagOrPositiveNumber(containers, fs.DownedKeys)

	if c and not isSleeper and not isDowned then
		local hum = c:FindFirstChildOfClass("Humanoid")
		if hum and hum.Health <= 10 and hum.PlatformStand then
			isDowned = true
		end
	end

	local isTeam = AreFsAllies(player)
	local weaponName = DetectFsEquippedWeapon(c)

	local color = fs.Colors.Enemy
	if isTeam then
		color = fs.Colors.Team
	elseif isSleeper then
		color = fs.Colors.Sleeper
	elseif isDowned then
		color = fs.Colors.Downed
	end

	return {
		IsTeam = isTeam,
		IsSleeper = isSleeper,
		IsDowned = isDowned,
		WeaponName = weaponName,
		Color = color,
	}
end

local function ShouldAllowFsPlayerESP(fsInfo)
	if not IsFsActive() or not Config.FsEspEnabled then
		return true
	end
	if fsInfo.IsSleeper and not Config.FsShowSleepers then
		return false
	end
	return true
end

local function ResolveFsWeaponBallistics()
	local fs = GameBuildConfig.FallenSurvival
	local localChar = ResolvePlayerCharacter(LocalPlayer)
	local weaponName, weaponObj = DetectFsEquippedWeapon(localChar)

	local liveSpeed, liveGrav = nil, nil
	if weaponObj then
		liveSpeed = ReadNumericHint(weaponObj, fs.LiveSpeedKeys)
		liveGrav = ReadNumericHint(weaponObj, fs.LiveGravityKeys)
		if not liveSpeed then
			local cfg = weaponObj:FindFirstChild("Config") or weaponObj:FindFirstChild("Stats") or weaponObj:FindFirstChild("Settings")
			if cfg then
				liveSpeed = ReadNumericHint(cfg, fs.LiveSpeedKeys)
				liveGrav = liveGrav or ReadNumericHint(cfg, fs.LiveGravityKeys)
			end
		end
	end

	local selectedClass = Config.FsWeaponClass
	if selectedClass == "Auto" then
		local low = string.lower(weaponName)
		if ContainsAnyKeyword(low, fs.BowKeywords) then
			selectedClass = "Bow"
		elseif ContainsAnyKeyword(low, fs.SniperKeywords) then
			selectedClass = "Sniper"
		elseif ContainsAnyKeyword(low, fs.PistolSmgKeywords) then
			selectedClass = "PistolSMG"
		else
			selectedClass = "Rifle"
		end
	end

	local presetSpeed = Config.FsRifleSpeed
	if selectedClass == "Sniper" then
		presetSpeed = Config.FsSniperSpeed
	elseif selectedClass == "PistolSMG" then
		presetSpeed = Config.FsPistolSmgSpeed
	elseif selectedClass == "Bow" then
		presetSpeed = Config.FsBowSpeed
	end

	local finalSpeed = liveSpeed or presetSpeed
	local baseGrav = liveGrav or Config.FsBulletGravity
	local finalGrav = math.max(0, baseGrav * Config.FsDropScale)

	return {
		Speed = finalSpeed,
		Gravity = finalGrav,
		WeaponClass = selectedClass,
		WeaponName = weaponName,
		Source = liveSpeed and "LiveWeapon" or "PresetUncal",
	}
end

local CachedFsState = {
	Active = false,
	IsDriving = false,
	CombatSuppressed = false,
	Ballistics = {
		Speed = Config.FsRifleSpeed,
		Gravity = Config.FsBulletGravity * Config.FsDropScale,
		WeaponClass = "Rifle",
		WeaponName = "None",
		Source = "PresetUncal",
	},
}

local function ResolveLocalFsState()
	local localChar = ResolvePlayerCharacter(LocalPlayer)
	local driving = IsCharacterDrivingVehicle(localChar)
	local ballistics = ResolveFsWeaponBallistics()
	local suppressed = (Config.FsPauseWhileDriving and driving) and true or false
	return {
		Active = IsFsActive(),
		IsDriving = driving,
		CombatSuppressed = suppressed,
		Ballistics = ballistics,
	}
end

local function PickFsNodeColor(nameLower)
	local cols = GameBuildConfig.FallenSurvival.Colors
	if string.find(nameLower, "sulfur", 1, true) or string.find(nameLower, "sulphur", 1, true) then
		return cols.Sulfur
	elseif string.find(nameLower, "metal", 1, true) or string.find(nameLower, "iron", 1, true) or string.find(nameLower, "hqm", 1, true) then
		return cols.Metal
	elseif string.find(nameLower, "hemp", 1, true) or string.find(nameLower, "cloth", 1, true) then
		return cols.Hemp
	end
	return cols.Stone
end

-- Helper acotado para recolectar NPCs hostiles vivos en Fallen Survival (Científicos/Bandidos, excluyendo jugadores)
local function CollectFsHostileNpcs(maxCount)
	local results = {}
	local cap = maxCount or 45
	local fs = GameBuildConfig.FallenSurvival
	local charSet = BuildCharacterSet()
	local seen = {}

	for _, segs in ipairs(fs.NpcContainerPaths) do
		local container = ResolvePathFromWorkspace(segs)
		if container then
			for _, child in ipairs(container:GetChildren()) do
				if not seen[child] and not charSet[child] and child:IsA("Model") then
					local hp = GetCharacterHealth(child)
					if hp > 0 then
						local low = string.lower(child.Name)
						local isWildlife = ContainsAnyKeyword(low, fs.WildlifeKeywords)
						local isHostile = ContainsAnyKeyword(low, fs.HostileNpcKeywords) or (not isWildlife)
						if isHostile then
							seen[child] = true
							table.insert(results, child)
							if #results >= cap then
								return results
							end
						end
					end
				end
			end
		end
	end
	return results
end

-- Filtro unificado por módulo para Aimbot y Silent Aim:
-- En MM2 Modo Pistola (Sheriff), apunta EXCLUSIVAMENTE al Asesino.
-- En MM2 Modo Cuchillo (Asesino), apunta al objetivo vivo más cercano (con prioridad opcional al Sheriff).
local function EvaluateTargetForActiveModule(player, char)
	-- Módulo B: ER:LC (verificación de equipo interdepartamental + estado de combate + hostilidad)
	if IsErlcActive() then
		if CachedErlcState.CombatSuppressed then
			return false, 0
		end
		local localInfo = CachedErlcState.LocalInfo
		local targetInfo = ClassifyErlcRole(player, char)

		if Config.ErlcIgnoreFireDot and targetInfo.IsNonCombatant then
			return false, 0
		end
		if Config.ErlcRespectCombatState and (targetInfo.IsCuffed or targetInfo.IsDowned or targetInfo.InSafezone) then
			return false, 0
		end
		if localInfo then
			if AreErlcAllies(localInfo, targetInfo) then
				return false, 0
			end
			if localInfo.IsLeo and Config.ErlcLeoOnlyHostiles then
				if not targetInfo.IsWanted and not targetInfo.IsArmed then
					return false, 0
				end
				return true, targetInfo.IsArmed and 100 or 60
			end
			-- Si el jugador local es Civil/Criminal, priorizar LEO (Policía/Sheriff)
			if localInfo.BaseDept == "Civilian" and targetInfo.IsLeo then
				return true, 80
			end
		end
		return true, targetInfo.IsArmed and 40 or 0
	end

	-- Módulo E: Apocalypse Rising 2 (verificación de escuadrón y pausa al conducir)
	if IsAr2Active() then
		if CachedAr2State.CombatSuppressed then
			return false, 0
		end
		if AreAr2SquadAllies(player) then
			return false, 0
		end
		return true, 100
	end

	-- Módulo F: Fallen Survival (equipo/clan, sleepers, derribados y conducción)
	if IsFsActive() then
		if CachedFsState.CombatSuppressed then
			return false, 0
		end
		if AreFsAllies(player) then
			return false, 0
		end
		local fsInfo = ClassifyFsPlayer(player, char)
		if Config.FsSkipSleepers and fsInfo.IsSleeper then
			return false, 0
		end
		if Config.FsSkipDowned and fsInfo.IsDowned then
			return false, 0
		end
		return true, 100
	end

	-- Módulo D: Da Hood (Knock Check + prioridad a Target Lock activo)
	if IsDaHoodActive() then
		local dhInfo = ClassifyDaHoodState(player, char)
		if Config.DhKnockCheck and (dhInfo.IsKnocked or dhInfo.IsGrabbed) then
			return false, 0
		end
		if dhInfo.IsLocked then
			return true, 200
		end
		return true, 0
	end

	-- Módulo C: MM2
	if IsMm2Active() and Config.Mm2CombatMode ~= "Off" then
		local mode = CachedMm2State.Mode
		if mode == "Gun" and Config.Mm2SheriffOnlyMurderer then
			local roleInfo = ClassifyMm2Role(player, char)
			if roleInfo.Role ~= "Murderer" then
				return false, 0
			end
			return true, 100
		elseif mode == "Knife" then
			local roleInfo = ClassifyMm2Role(player, char)
			if Config.Mm2KnifePrioritizeSheriff and roleInfo.Role == "Sheriff" then
				return true, 50
			end
			return true, 0
		end
	end

	return true, 0
end

-- Redirección pura (sin llamadas a Instance) de argumentos Vector3/CFrame para Remotes del Tool MM2
local function RedirectMm2ToolRemoteArgs(args, argCount, originPos, targetPos)
	local modified = false
	for i = 1, argCount do
		local a = args[i]
		local t = typeof(a)
		if t == "Vector3" and IsFiniteVector3(a) then
			local mag = a.Magnitude
			local distFromOrigin = (a - originPos).Magnitude
			if mag >= 0.95 and mag <= 1.05 and distFromOrigin > 2 then
				-- Vector de dirección unitario
				local delta = targetPos - originPos
				if delta.Magnitude > 1e-4 then
					args[i] = delta.Unit
					modified = true
				end
			elseif distFromOrigin > 6.0 then
				-- Posición mundial de impacto/destino (conserva posiciones de origen/cañón cercanas al jugador)
				args[i] = targetPos
				modified = true
			end
		elseif t == "CFrame" and IsFiniteVector3(a.Position) then
			local distFromOrigin = (a.Position - originPos).Magnitude
			if distFromOrigin <= 6.0 then
				-- CFrame de origen (mano/cañón): conserva posición y orienta hacia el objetivo
				if (targetPos - a.Position).Magnitude > 0.1 then
					args[i] = CFrame.lookAt(a.Position, targetPos)
					modified = true
				end
			else
				-- CFrame de destino/impacto
				args[i] = CFrame.new(targetPos)
				modified = true
			end
		end
	end
	return modified
end

local function RefreshCachedGameStates()
	CachedTwwActive = IsTwwActive()
	if CachedTwwActive and Config.TwwBallisticsEnabled then
		CachedWeaponBallistics = ResolveEquippedWeaponBallistics()
	end

	if IsErlcActive() then
		CachedErlcState = ResolveLocalErlcState()
	else
		CachedErlcState.Active = false
		CachedErlcState.CombatSuppressed = false
		CachedErlcState.SuppressReason = "Idle"
		CachedErlcState.LocalInfo = nil
	end

	if IsMm2Active() then
		CachedMm2State = ResolveLocalMm2CombatState()
	else
		CachedMm2State.Active = false
		CachedMm2State.Mode = "None"
		table.clear(CachedMm2State.ToolRemotes)
	end

	if IsAr2Active() then
		CachedAr2State = ResolveLocalAr2State()
	else
		CachedAr2State.Active = false
		CachedAr2State.IsDriving = false
		CachedAr2State.CombatSuppressed = false
	end

	if IsFsActive() then
		CachedFsState = ResolveLocalFsState()
	else
		CachedFsState.Active = false
		CachedFsState.IsDriving = false
		CachedFsState.CombatSuppressed = false
	end

	if IsDaHoodActive() then
		UpdateDaHoodResolverStep()
		local pingMs = ReadLocalPingMs()
		local effPred = ComputeDaHoodEffectivePrediction(pingMs)
		local mainEv = CachedDaHoodState.MainEvent
		if not mainEv or not mainEv.Parent then
			mainEv = ResolveDaHoodMainEvent()
		end

		local lockedPart, lockedAir = nil, false
		if DaHoodLockedPlayer then
			local okLock, lpPart, lpInfo = IsDaHoodPlayerLockable(DaHoodLockedPlayer)
			if okLock and lpPart then
				lockedPart = lpPart
				lockedAir = (lpInfo and lpInfo.IsAirborne) and true or false
			else
				DaHoodLockedPlayer = nil
			end
		end

		CachedDaHoodState.Active = true
		CachedDaHoodState.PingMs = pingMs
		CachedDaHoodState.EffectivePrediction = effPred
		CachedDaHoodState.MainEvent = mainEv
		CachedDaHoodState.LockedPlayer = DaHoodLockedPlayer
		CachedDaHoodState.LockedPart = lockedPart
		CachedDaHoodState.LockedAirborne = lockedAir
	else
		CachedDaHoodState.Active = false
		CachedDaHoodState.LockedPlayer = nil
		CachedDaHoodState.LockedPart = nil
		CachedDaHoodState.MainEvent = nil
		DaHoodLockedPlayer = nil
	end
end

-- Punto de apuntado unificado (sin llamadas a Instance/UIS dentro de metamethod hooks)
local function ComputeAimWorldPosition(targetPart, isSilent)
	if not targetPart then return nil end
	local targetPos = targetPart.Position
	if not IsFiniteVector3(targetPos) then return nil end

	local vel = GetPartVelocity(targetPart)

	-- Módulo A: The Wild West (velocidad de proyectil + caída de bala)
	if CachedTwwActive and Config.TwwBallisticsEnabled and Cam then
		local origin = Cam.CFrame.Position
		local solvedPos = SolveBallisticAimPoint(origin, targetPos, vel, CachedWeaponBallistics.Speed, CachedWeaponBallistics.Gravity, 3.0)
		return solvedPos
	end

	-- Módulo E: Apocalypse Rising 2 (velocidad de proyectil + caída de bala AR2)
	if CachedAr2State.Active and Config.Ar2BallisticsEnabled and Cam then
		local origin = Cam.CFrame.Position
		local b = CachedAr2State.Ballistics
		local solvedPos = SolveBallisticAimPoint(origin, targetPos, vel, b.Speed, b.Gravity, 3.0)
		return solvedPos
	end

	-- Módulo F: Fallen Survival (balística de arco/ballesta/rifle/sniper con lead + drop)
	if CachedFsState.Active and Config.FsBallisticsEnabled and Cam then
		local origin = Cam.CFrame.Position
		local b = CachedFsState.Ballistics
		local solvedPos = SolveBallisticAimPoint(origin, targetPos, vel, b.Speed, b.Gravity, 3.0)
		return solvedPos
	end

	-- Módulo B: ER:LC (predicción lineal ajustada a armas de fuego de ER:LC)
	if CachedErlcState.Active then
		local erlcPred = Config.ErlcGunPrediction
		local pos = (erlcPred > 0) and (targetPos + (vel * erlcPred)) or targetPos
		return IsFiniteVector3(pos) and pos or nil
	end

	-- Módulo D: Da Hood (predicción por ping + velocidad resuelta contra anti-aim + jump offset)
	if CachedDaHoodState.Active then
		local resolvedVel = DaHoodResolvedPartVel[targetPart] or vel
		local dhPred = CachedDaHoodState.EffectivePrediction
		local pos = (dhPred > 0) and (targetPos + (resolvedVel * dhPred)) or targetPos
		local airborne = isSilent and CachedDaHoodState.SilentPartAirborne or CachedDaHoodState.LockedAirborne
		if airborne and Config.DhJumpOffset ~= 0 then
			pos = pos + Vector3.new(0, Config.DhJumpOffset, 0)
		end
		return IsFiniteVector3(pos) and pos or nil
	end

	-- Módulo C: Murder Mystery 2 (Modo Pistola = predicción lineal; Modo Cuchillo = trayectoria de lanzamiento)
	if CachedMm2State.Active and Config.Mm2CombatMode ~= "Off" and Cam then
		if CachedMm2State.Mode == "Gun" then
			local gunPred = Config.Mm2GunPrediction
			local pos = (gunPred > 0) and (targetPos + (vel * gunPred)) or targetPos
			return IsFiniteVector3(pos) and pos or nil
		elseif CachedMm2State.Mode == "Knife" then
			local origin = Cam.CFrame.Position
			local knifeGrav = math.max(0, Config.Mm2KnifeGravity * Config.Mm2KnifeDropScale)
			local solvedPos = SolveBallisticAimPoint(origin, targetPos, vel, Config.Mm2KnifeSpeed, knifeGrav, 2.5)
			return solvedPos
		end
	end

	local pred = isSilent and Config.SilentPrediction or Config.Prediction
	if pred > 0 then
		targetPos = targetPos + (vel * pred)
	end
	return IsFiniteVector3(targetPos) and targetPos or nil
end

-- Inspector en vivo de la build actual (TWW + MM2, salida en consola F9 y portapapeles si existe)
local function BuildLiveProbeReport()
	local lines = {}
	table.insert(lines, "=== UNIVERSAL TACTICAL v7.8 | LIVE BUILD INSPECTOR ===")
	table.insert(lines, string.format("PlaceId: %s | GameId: %s", tostring(game.PlaceId), tostring(game.GameId)))
	table.insert(lines, string.format("Detected Module: %s | Mode: %s | Active: %s", DetectGameModuleAuto(), Config.GameModuleMode, GetActiveGameModule()))

	-- Teams
	local teamNames = {}
	local okTeams, teamList = pcall(function() return Teams:GetTeams() end)
	if okTeams and type(teamList) == "table" then
		for _, t in ipairs(teamList) do
			table.insert(teamNames, t.Name)
		end
	end
	table.insert(lines, "Teams (" .. tostring(#teamNames) .. "): " .. (#teamNames > 0 and table.concat(teamNames, ", ") or "None"))
	table.insert(lines, "LocalPlayer.Team: " .. (LocalPlayer.Team and LocalPlayer.Team.Name or "nil"))

	-- Contenedores Workspace top-level (acotado a 35 para salida limpia)
	local wsFolders = {}
	for _, child in ipairs(Workspace:GetChildren()) do
		if child:IsA("Folder") or child:IsA("Model") then
			table.insert(wsFolders, child.Name .. "[" .. child.ClassName .. "]")
			if #wsFolders >= 35 then break end
		end
	end
	table.insert(lines, "Workspace Folders/Models: " .. table.concat(wsFolders, ", "))

	-- Verificar rutas candidatas de Animales y Recursos
	local tww = GameBuildConfig.TheWildWest
	local matchedAnimals = {}
	for _, segs in ipairs(tww.AnimalContainerPaths) do
		local found = ResolvePathFromWorkspace(segs)
		if found then
			table.insert(matchedAnimals, table.concat(segs, "/") .. " (" .. tostring(#found:GetChildren()) .. " children)")
		end
	end
	table.insert(lines, "Matched Animal Containers: " .. (#matchedAnimals > 0 and table.concat(matchedAnimals, "; ") or "NONE"))

	local matchedResources = {}
	for _, segs in ipairs(tww.ResourceContainerPaths) do
		local found = ResolvePathFromWorkspace(segs)
		if found then
			table.insert(matchedResources, table.concat(segs, "/") .. " (" .. tostring(#found:GetChildren()) .. " children)")
		end
	end
	table.insert(lines, "Matched Resource Containers: " .. (#matchedResources > 0 and table.concat(matchedResources, "; ") or "NONE"))

	-- Inspección de arma equipada
	local localChar = ResolvePlayerCharacter(LocalPlayer)
	local tool = localChar and localChar:FindFirstChildOfClass("Tool")
	if tool then
		local b = ResolveEquippedWeaponBallistics()
		table.insert(lines, string.format("Equipped Tool: %s | Class: %s | Speed: %.1f (%s) | Gravity: %.1f", tool.Name, b.WeaponClass, b.Speed, b.Source, b.Gravity))
		local attrs = {}
		local okAttrs, attrMap = pcall(function() return tool:GetAttributes() end)
		if okAttrs and type(attrMap) == "table" then
			for k, v in pairs(attrMap) do
				table.insert(attrs, tostring(k) .. "=" .. tostring(v))
			end
		end
		table.insert(lines, "Tool Attributes: " .. (#attrs > 0 and table.concat(attrs, ", ") or "None"))
	else
		table.insert(lines, "Equipped Tool: None (equipa un rifle o revólver y vuelve a ejecutar)")
	end

	-- Diagnóstico específico ER:LC (roles por departamento, estado local, vehículo, arma y atributos)
	local erlcLocal = ResolveLocalErlcState()
	local lInfo = erlcLocal.LocalInfo
	table.insert(lines, string.format(
		"ER:LC Local: Role=%s | Dept=%s | Armed=%s (%s) | Driving=%s | Suppressed=%s (%s)",
		lInfo and lInfo.Role or "nil",
		lInfo and lInfo.BaseDept or "nil",
		tostring(erlcLocal.IsArmed),
		erlcLocal.WeaponName,
		tostring(erlcLocal.IsDriving),
		tostring(erlcLocal.CombatSuppressed),
		erlcLocal.SuppressReason
	))
	local erlcCounts = { Police = 0, Sheriff = 0, Fire = 0, DOT = 0, Civilian = 0, Criminal = 0 }
	for _, plr in ipairs(Players:GetPlayers()) do
		local info = ClassifyErlcRole(plr, ResolvePlayerCharacter(plr))
		erlcCounts[info.Role] = (erlcCounts[info.Role] or 0) + 1
	end
	table.insert(lines, string.format(
		"ER:LC Role Counts: PD=%d | Sheriff=%d | Fire=%d | DOT=%d | Civ=%d | Wanted=%d",
		erlcCounts.Police, erlcCounts.Sheriff, erlcCounts.Fire, erlcCounts.DOT, erlcCounts.Civilian, erlcCounts.Criminal
	))
	local lpAttrs = {}
	local okLpA, lpMap = pcall(function() return LocalPlayer:GetAttributes() end)
	if okLpA and type(lpMap) == "table" then
		for k, v in pairs(lpMap) do
			table.insert(lpAttrs, tostring(k) .. "=" .. tostring(v))
		end
	end
	table.insert(lines, "LocalPlayer Attributes: " .. (#lpAttrs > 0 and table.concat(lpAttrs, ", ") or "None"))

	-- Diagnóstico específico MM2 (roles detectados, GunDrop y Remotes de herramientas)
	local mm2Roles = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		local rInfo = ClassifyMm2Role(plr, ResolvePlayerCharacter(plr))
		if rInfo.Role ~= "Innocent" then
			table.insert(mm2Roles, plr.Name .. "=" .. rInfo.Role)
		end
	end
	table.insert(lines, "MM2 Special Roles: " .. (#mm2Roles > 0 and table.concat(mm2Roles, ", ") or "None (Lobby o sin herramientas)"))

	local mm2State = ResolveLocalMm2CombatState()
	local remNames = {}
	for _, r in ipairs(mm2State.ToolRemotes) do
		table.insert(remNames, r.Name .. "[" .. r.ClassName .. "]")
	end
	table.insert(lines, string.format("MM2 Local: Role=%s | Mode=%s | Tool=%s | ToolRemotes=%s", mm2State.LocalRole, mm2State.Mode, mm2State.WeaponName, #remNames > 0 and table.concat(remNames, ", ") or "None"))

	local gunDropFound = "NONE"
	for _, child in ipairs(Workspace:GetChildren()) do
		if ContainsAnyKeyword(string.lower(child.Name), GameBuildConfig.MurderMystery2.GunDropNames) then
			gunDropFound = child:GetFullName()
			break
		elseif child:IsA("Model") or child:IsA("Folder") then
			local sub = child:FindFirstChild("GunDrop")
			if sub then
				gunDropFound = sub:GetFullName()
				break
			end
		end
	end
	table.insert(lines, "MM2 GunDrop: " .. gunDropFound)

	-- Diagnóstico específico Da Hood (Ping, Predicción, MainEvent, BodyEffects, Crew y Resolver)
	local dhPing = ReadLocalPingMs()
	local dhPred = ComputeDaHoodEffectivePrediction(dhPing)
	local dhMainEv = ResolveDaHoodMainEvent()
	local dhLocalCrew = ReadDaHoodCrewId(LocalPlayer)
	table.insert(lines, string.format(
		"Da Hood: Ping=%.1fms | EffPred=%.4fs | MainEvent=%s | Crew=%s | Locked=%s",
		dhPing,
		dhPred,
		dhMainEv and dhMainEv:GetFullName() or "NONE",
		tostring(dhLocalCrew),
		DaHoodLockedPlayer and DaHoodLockedPlayer.Name or "None"
	))
	local beNames = {}
	local lbe = localChar and localChar:FindFirstChild("BodyEffects") or nil
	if lbe then
		for _, ch in ipairs(lbe:GetChildren()) do
			table.insert(beNames, ch.Name .. "[" .. ch.ClassName .. "]")
			if #beNames >= 15 then break end
		end
	end
	table.insert(lines, "Da Hood BodyEffects: " .. (#beNames > 0 and table.concat(beNames, ", ") or "None"))

	-- Diagnóstico específico AR2 (contenedores Characters/Zombies/Corpses/Vehicles/Loot, arma y escuadrón)
	local ar2Cfg = GameBuildConfig.ApocalypseRising2
	local ar2St = ResolveLocalAr2State()
	local ar2B = ar2St.Ballistics
	table.insert(lines, string.format(
		"AR2 Local: Weapon=%s | Class=%s | Speed=%.0f (%s) | g=%.1f | Driving=%s | Squad=%s",
		ar2B.WeaponName,
		ar2B.WeaponClass,
		ar2B.Speed,
		ar2B.Source,
		ar2B.Gravity,
		tostring(ar2St.IsDriving),
		tostring(ReadAr2SquadId(LocalPlayer))
	))
	local function summarizePaths(pathList)
		local hits = {}
		for _, segs in ipairs(pathList) do
			local f = ResolvePathFromWorkspace(segs)
			if f then
				table.insert(hits, table.concat(segs, "/") .. "(" .. tostring(#f:GetChildren()) .. ")")
			end
		end
		return (#hits > 0) and table.concat(hits, "; ") or "NONE"
	end
	local charsFolder = Workspace:FindFirstChild("Characters")
	table.insert(lines, "AR2 Workspace.Characters: " .. (charsFolder and (tostring(#charsFolder:GetChildren()) .. " models") or "NONE"))
	table.insert(lines, "AR2 Zombies: " .. summarizePaths(ar2Cfg.ZombieContainerPaths))
	table.insert(lines, "AR2 Corpses: " .. summarizePaths(ar2Cfg.CorpseContainerPaths))
	table.insert(lines, "AR2 Vehicles: " .. summarizePaths(ar2Cfg.VehicleContainerPaths))
	table.insert(lines, "AR2 Loot: " .. summarizePaths(ar2Cfg.LootContainerPaths))

	-- Diagnóstico específico Fallen Survival (Nodes/Crates/Bags/NPCs/Bases, arma y clan)
	local fsCfg = GameBuildConfig.FallenSurvival
	local fsSt = ResolveLocalFsState()
	local fsB = fsSt.Ballistics
	table.insert(lines, string.format(
		"Fallen Local: Weapon=%s | Class=%s | Speed=%.0f (%s) | g=%.1f | Driving=%s | Clan=%s",
		fsB.WeaponName,
		fsB.WeaponClass,
		fsB.Speed,
		fsB.Source,
		fsB.Gravity,
		tostring(fsSt.IsDriving),
		tostring(ReadFsTeamOrClanId(LocalPlayer))
	))
	table.insert(lines, "Fallen Nodes: " .. summarizePaths(fsCfg.NodeContainerPaths))
	table.insert(lines, "Fallen Crates/Drops: " .. summarizePaths(fsCfg.CrateContainerPaths))
	table.insert(lines, "Fallen Bags/Sleepers: " .. summarizePaths(fsCfg.BagContainerPaths))
	table.insert(lines, "Fallen NPCs/Animals: " .. summarizePaths(fsCfg.NpcContainerPaths))
	table.insert(lines, "Fallen Bases/Deployables: " .. summarizePaths(fsCfg.BaseContainerPaths))

	table.insert(lines, "======================================================")
	return table.concat(lines, "\n")
end

-- ============================================================================
-- 4. VISIÓN NOCTURNA (MODO DÍA), X-RAY, ANTI-FALL NOCLIP, DELETE Y TELEPORT
-- ============================================================================
local SavedLighting = nil
local SavedAtmospheres = setmetatable({}, { __mode = "k" })
local SavedColorCorrections = setmetatable({}, { __mode = "k" })
local NightVisionConns = {}
local ApplyingNightVision = false

local function ApplyNightVisionToChild(child)
	if not Config.NightVisionEnabled then return end
	if child:IsA("Atmosphere") then
		if not SavedAtmospheres[child] then
			SavedAtmospheres[child] = {
				Density = child.Density,
				Haze = child.Haze,
				Glare = child.Glare,
			}
		end
		pcall(function()
			child.Density = 0
			child.Haze = 0
			child.Glare = 0
		end)
	elseif child:IsA("ColorCorrectionEffect") then
		if child.Brightness < 0 or child.Contrast < 0 then
			if not SavedColorCorrections[child] then
				SavedColorCorrections[child] = {
					Brightness = child.Brightness,
					Contrast = child.Contrast,
					Enabled = child.Enabled,
				}
			end
			pcall(function()
				child.Brightness = math.max(child.Brightness, 0.05)
				child.Contrast = math.max(child.Contrast, 0)
			end)
		end
	end
end

local function EnforceNightVision()
	if ApplyingNightVision or not Config.NightVisionEnabled or Unloaded then return end
	ApplyingNightVision = true
	pcall(function()
		Lighting.ClockTime = 14
		Lighting.Brightness = Config.NightVisionBrightness
		Lighting.Ambient = Color3.fromRGB(190, 190, 190)
		Lighting.OutdoorAmbient = Color3.fromRGB(205, 205, 205)
		Lighting.GlobalShadows = false
		Lighting.FogStart = 0
		Lighting.FogEnd = 100000
		Lighting.ExposureCompensation = 0.25
	end)
	for _, child in ipairs(Lighting:GetChildren()) do
		ApplyNightVisionToChild(child)
	end
	ApplyingNightVision = false
end

local function ToggleNightVision(state)
	for _, c in ipairs(NightVisionConns) do
		pcall(function() c:Disconnect() end)
	end
	table.clear(NightVisionConns)

	if state then
		if not SavedLighting then
			SavedLighting = {
				ClockTime = Lighting.ClockTime,
				Brightness = Lighting.Brightness,
				Ambient = Lighting.Ambient,
				OutdoorAmbient = Lighting.OutdoorAmbient,
				GlobalShadows = Lighting.GlobalShadows,
				FogStart = Lighting.FogStart,
				FogEnd = Lighting.FogEnd,
				ExposureCompensation = Lighting.ExposureCompensation,
			}
		end
		EnforceNightVision()
		table.insert(NightVisionConns, Lighting.Changed:Connect(function()
			if Config.NightVisionEnabled and not ApplyingNightVision and not Unloaded then
				task.defer(EnforceNightVision)
			end
		end))
		table.insert(NightVisionConns, Lighting.ChildAdded:Connect(function(child)
			if Config.NightVisionEnabled and not Unloaded then
				task.defer(ApplyNightVisionToChild, child)
			end
		end))
	else
		if SavedLighting then
			ApplyingNightVision = true
			pcall(function()
				Lighting.ClockTime = SavedLighting.ClockTime
				Lighting.Brightness = SavedLighting.Brightness
				Lighting.Ambient = SavedLighting.Ambient
				Lighting.OutdoorAmbient = SavedLighting.OutdoorAmbient
				Lighting.GlobalShadows = SavedLighting.GlobalShadows
				Lighting.FogStart = SavedLighting.FogStart
				Lighting.FogEnd = SavedLighting.FogEnd
				Lighting.ExposureCompensation = SavedLighting.ExposureCompensation
			end)
			SavedLighting = nil
			ApplyingNightVision = false
		end
		for atm, vals in pairs(SavedAtmospheres) do
			if atm and atm.Parent then
				pcall(function()
					atm.Density = vals.Density
					atm.Haze = vals.Haze
					atm.Glare = vals.Glare
				end)
			end
			SavedAtmospheres[atm] = nil
		end
		for cc, vals in pairs(SavedColorCorrections) do
			if cc and cc.Parent then
				pcall(function()
					cc.Brightness = vals.Brightness
					cc.Contrast = vals.Contrast
					cc.Enabled = vals.Enabled
				end)
			end
			SavedColorCorrections[cc] = nil
		end
	end
end

-- X-RAY (Con verificación O(profundidad) y refresco incremental con presupuesto por frame)
local XRayOriginalState = setmetatable({}, { __mode = "k" })
local XRayInList = setmetatable({}, { __mode = "k" })
local XRayPartList = {}
local XRayRefreshCursor = 1
local XRayDescendantConn = nil
local XRAY_PARTS_PER_FRAME = 250

local function WriteXRayProperties(inst, saved)
	if Config.XRayMethod == "Direct" then
		local targetTrans = math.max(saved.Trans, Config.XRayOpacity)
		if inst.LocalTransparencyModifier ~= saved.LTM then
			inst.LocalTransparencyModifier = saved.LTM
		end
		if math.abs(inst.Transparency - targetTrans) > 1e-3 then
			inst.Transparency = targetTrans
		end
	else
		if math.abs(inst.Transparency - saved.Trans) > 1e-3 then
			inst.Transparency = saved.Trans
		end
		if math.abs(inst.LocalTransparencyModifier - Config.XRayOpacity) > 1e-3 then
			inst.LocalTransparencyModifier = Config.XRayOpacity
		end
	end
end

local function ApplyXRayToPart(inst, charSet)
	if not inst:IsA("BasePart") or inst:IsA("Terrain") then return end
	if IsCharacterPart(inst, charSet) then return end

	local saved = XRayOriginalState[inst]
	if saved == nil then
		if inst.Transparency >= 0.95 then return end
		saved = {
			LTM = inst.LocalTransparencyModifier,
			Trans = inst.Transparency,
		}
		XRayOriginalState[inst] = saved
	end
	if not XRayInList[inst] then
		XRayInList[inst] = true
		table.insert(XRayPartList, inst)
	end

	WriteXRayProperties(inst, saved)
end

local function RefreshXRayCachedParts()
	if not Config.XRayEnabled then return end
	local count = #XRayPartList
	local i = 1
	while i <= count do
		local part = XRayPartList[i]
		local saved = part and XRayOriginalState[part]
		if part and part.Parent and saved then
			WriteXRayProperties(part, saved)
			i += 1
		else
			if part then
				XRayOriginalState[part] = nil
				XRayInList[part] = nil
			end
			XRayPartList[i] = XRayPartList[count]
			XRayPartList[count] = nil
			count -= 1
		end
	end
	XRayRefreshCursor = 1
end

local function StepXRayIncrementalRefresh()
	if not Config.XRayEnabled then return end
	local count = #XRayPartList
	if count == 0 then return end
	if XRayRefreshCursor > count then
		XRayRefreshCursor = 1
	end

	local processed = 0
	while processed < XRAY_PARTS_PER_FRAME and count > 0 do
		if XRayRefreshCursor > count then
			XRayRefreshCursor = 1
		end
		local part = XRayPartList[XRayRefreshCursor]
		local saved = part and XRayOriginalState[part]
		if part and part.Parent and saved then
			WriteXRayProperties(part, saved)
			XRayRefreshCursor += 1
		else
			if part then
				XRayOriginalState[part] = nil
				XRayInList[part] = nil
			end
			XRayPartList[XRayRefreshCursor] = XRayPartList[count]
			XRayPartList[count] = nil
			count -= 1
		end
		processed += 1
	end
end

local function ToggleXRay(state)
	if XRayDescendantConn then
		XRayDescendantConn:Disconnect()
		XRayDescendantConn = nil
	end

	if state then
		table.clear(XRayPartList)
		XRayInList = setmetatable({}, { __mode = "k" })
		XRayRefreshCursor = 1
		local charSet = BuildCharacterSet()
		for _, desc in ipairs(Workspace:GetDescendants()) do
			ApplyXRayToPart(desc, charSet)
		end
		XRayDescendantConn = Workspace.DescendantAdded:Connect(function(desc)
			if Config.XRayEnabled and not Unloaded then
				task.defer(function()
					if Config.XRayEnabled and not Unloaded and desc and desc.Parent then
						ApplyXRayToPart(desc, nil)
					end
				end)
			end
		end)
	else
		for part, saved in pairs(XRayOriginalState) do
			if part and part.Parent then
				pcall(function()
					part.LocalTransparencyModifier = saved.LTM
					part.Transparency = saved.Trans
				end)
			end
			XRayOriginalState[part] = nil
		end
		table.clear(XRayPartList)
		XRayInList = setmetatable({}, { __mode = "k" })
		XRayRefreshCursor = 1
	end
end

-- ANTI-FALL NOCLIP
local NoclipOriginalCollide = setmetatable({}, { __mode = "k" })
local NoclipConn = nil

local function RestoreNoclipParts()
	for part, origState in pairs(NoclipOriginalCollide) do
		if part and part.Parent then
			pcall(function() part.CanCollide = origState end)
		end
		NoclipOriginalCollide[part] = nil
	end
end

local function ManageNoclip(state)
	if NoclipConn then
		NoclipConn:Disconnect()
		NoclipConn = nil
	end
	if not state then
		RestoreNoclipParts()
		return
	end

	NoclipConn = RunService.Stepped:Connect(function()
		if Unloaded or not Config.NoclipEnabled then return end
		local char = ResolvePlayerCharacter(LocalPlayer)
		if not char then return end

		local hrp = GetRootPart(char)
		local hum = char:FindFirstChildOfClass("Humanoid")

		for _, part in ipairs(char:GetDescendants()) do
			if part:IsA("BasePart") then
				if NoclipOriginalCollide[part] == nil then
					NoclipOriginalCollide[part] = part.CanCollide
				end
				part.CanCollide = false
			end
		end

		if hrp and hum and hum.Health > 0 then
			local descending = UserInputService:IsKeyDown(Enum.KeyCode.LeftControl)
			local jumping = UserInputService:IsKeyDown(Enum.KeyCode.Space)
			if not descending and not jumping then
				local standHeight = (hum.HipHeight > 0 and hum.HipHeight or 2.0) + (hrp.Size.Y * 0.5)
				local params = RaycastParams.new()
				params.FilterType = Enum.RaycastFilterType.Exclude
				params.FilterDescendantsInstances = { char }
				params.IgnoreWater = true

				local floorHit = Workspace:Raycast(hrp.Position, Vector3.new(0, -(standHeight + 2.2), 0), params)
				if floorHit then
					local targetY = floorHit.Position.Y + standHeight
					local vel = GetPartVelocity(hrp)
					if hrp.Position.Y <= targetY + 0.35 and vel.Y < 0 then
						pcall(function()
							hrp.AssemblyLinearVelocity = Vector3.new(vel.X, 0, vel.Z)
						end)
						if hrp.Position.Y < targetY - 0.1 then
							pcall(function()
								hrp.CFrame = CFrame.new(hrp.Position.X, targetY, hrp.Position.Z) * (hrp.CFrame - hrp.CFrame.Position)
							end)
						end
					end
				else
					local voidY = (Workspace.FallenPartsDestroyHeight or -500) + 25
					if hrp.Position.Y < voidY then
						local vel = GetPartVelocity(hrp)
						pcall(function()
							hrp.AssemblyLinearVelocity = Vector3.new(vel.X, math.max(vel.Y, 0), vel.Z)
						end)
					end
				end
			end
		end
	end)
end

-- DELETE REVERSIBLE Y TELEPORT
local DeletedPartsCache = {}

local function LocalDeleteUnderCursor()
	if not Cam then return end
	local mousePos = UserInputService:GetMouseLocation()
	local unitRay = Cam:ViewportPointToRay(mousePos.X, mousePos.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local localChar = ResolvePlayerCharacter(LocalPlayer)
	params.FilterDescendantsInstances = localChar and { localChar } or {}

	local hit = Workspace:Raycast(unitRay.Origin, unitRay.Direction * 1500, params)
	if hit and hit.Instance and hit.Instance:IsA("BasePart") and not hit.Instance:IsA("Terrain") then
		local part = hit.Instance
		if IsCharacterPart(part) then return end
		if not DeletedPartsCache[part] then
			DeletedPartsCache[part] = {
				CanCollide = part.CanCollide,
				CanQuery = part.CanQuery,
				LocalTransparencyModifier = part.LocalTransparencyModifier,
			}
			part.CanCollide = false
			part.CanQuery = false
			part.LocalTransparencyModifier = 1
		end
	end
end

local function RestoreDeletedParts()
	for part, saved in pairs(DeletedPartsCache) do
		if part and part.Parent then
			pcall(function()
				part.CanCollide = saved.CanCollide
				part.CanQuery = saved.CanQuery
				part.LocalTransparencyModifier = saved.LocalTransparencyModifier
			end)
		end
		DeletedPartsCache[part] = nil
	end
end

local ActiveTeleportTween = nil

local function CancelActiveTeleportTween()
	if ActiveTeleportTween then
		pcall(function() ActiveTeleportTween:Cancel() end)
		ActiveTeleportTween = nil
	end
end

local function TeleportUnderCursor()
	if not Cam then return end
	local char = ResolvePlayerCharacter(LocalPlayer)
	local hrp = GetRootPart(char)
	if not char or not hrp then return end

	local mousePos = UserInputService:GetMouseLocation()
	local unitRay = Cam:ViewportPointToRay(mousePos.X, mousePos.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { char }

	local hit = Workspace:Raycast(unitRay.Origin, unitRay.Direction * 2500, params)
	if hit and IsFiniteVector3(hit.Position) then
		local dest = hit.Position + Vector3.new(0, 3.5, 0)
		local rot = hrp.CFrame - hrp.CFrame.Position
		local goalCF = CFrame.new(dest) * rot

		CancelActiveTeleportTween()

		if IsAr2Active() and Config.Ar2TweenTeleport then
			local dist = (dest - hrp.Position).Magnitude
			local speed = math.max(Config.Ar2TweenSpeed, 20)
			local duration = math.clamp(dist / speed, 0.08, 12.0)
			pcall(function()
				hrp.AssemblyLinearVelocity = Vector3.zero
				local tw = TweenService:Create(hrp, TweenInfo.new(duration, Enum.EasingStyle.Linear), { CFrame = goalCF })
				ActiveTeleportTween = tw
				tw.Completed:Connect(function()
					if ActiveTeleportTween == tw then
						ActiveTeleportTween = nil
					end
					if hrp and hrp.Parent then
						pcall(function() hrp.AssemblyLinearVelocity = Vector3.zero end)
					end
				end)
				tw:Play()
			end)
		else
			pcall(function()
				hrp.AssemblyLinearVelocity = Vector3.zero
				char:PivotTo(goalCF)
			end)
		end
	end
end

-- ============================================================================
-- 5. INTERFAZ GRÁFICA
-- ============================================================================
local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = GetRandomTag()
ScreenGui.ResetOnSpawn = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.IgnoreGuiInset = true
AttachProtectedGui(ScreenGui)

local MainFrame = Instance.new("Frame")
MainFrame.Name = GetRandomTag()
MainFrame.Parent = ScreenGui
MainFrame.BackgroundColor3 = Color3.fromRGB(18, 18, 22)
MainFrame.BorderSizePixel = 0
MainFrame.Position = UDim2.new(0.5, -205, 0.5, -265)
MainFrame.Size = UDim2.new(0, 410, 0, 530)
MainFrame.Active = true
MainFrame.ClipsDescendants = true

Instance.new("UICorner", MainFrame).CornerRadius = UDim.new(0, 8)
local MainStroke = Instance.new("UIStroke", MainFrame)
MainStroke.Color = Color3.fromRGB(65, 105, 225)
MainStroke.Thickness = 1.5

local function IsPointInsideMainFrame(pos2d)
	if not MainFrame.Visible then return false end
	local absPos = MainFrame.AbsolutePosition
	local absSize = MainFrame.AbsoluteSize
	return pos2d.X >= absPos.X and pos2d.X <= (absPos.X + absSize.X)
		and pos2d.Y >= absPos.Y and pos2d.Y <= (absPos.Y + absSize.Y)
end

local TopBar = Instance.new("Frame")
TopBar.Parent = MainFrame
TopBar.BackgroundColor3 = Color3.fromRGB(25, 25, 30)
TopBar.BorderSizePixel = 0
TopBar.Size = UDim2.new(1, 0, 0, 38)

local TitleLabel = Instance.new("TextLabel")
TitleLabel.Parent = TopBar
TitleLabel.BackgroundTransparency = 1
TitleLabel.Size = UDim2.new(1, -15, 1, 0)
TitleLabel.Position = UDim2.new(0, 15, 0, 0)
TitleLabel.Font = Enum.Font.GothamBold
TitleLabel.Text = "UNIVERSAL TACTICAL v7.8 | 6 MODULES"
TitleLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
TitleLabel.TextSize = 13
TitleLabel.TextXAlignment = Enum.TextXAlignment.Left

do
	local dragStart, startPos
	TrackConnection(TopBar.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			IsDraggingUI = true
			dragStart = input.Position
			startPos = MainFrame.Position
		end
	end))
	TrackConnection(UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			IsDraggingUI = false
		end
	end))
	TrackConnection(UserInputService.InputChanged:Connect(function(input)
		if IsDraggingUI and input.UserInputType == Enum.UserInputType.MouseMovement then
			local delta = input.Position - dragStart
			MainFrame.Position = UDim2.new(
				startPos.X.Scale, startPos.X.Offset + delta.X,
				startPos.Y.Scale, startPos.Y.Offset + delta.Y
			)
		end
	end))
end

local TabContainer = Instance.new("Frame")
TabContainer.Parent = MainFrame
TabContainer.BackgroundColor3 = Color3.fromRGB(22, 22, 26)
TabContainer.BorderSizePixel = 0
TabContainer.Position = UDim2.new(0, 0, 0, 38)
TabContainer.Size = UDim2.new(1, 0, 0, 32)

local function CreateTabBtn(text, pos, width)
	local btn = Instance.new("TextButton")
	btn.Parent = TabContainer
	btn.BackgroundColor3 = Color3.fromRGB(30, 30, 35)
	btn.BorderSizePixel = 0
	btn.Position = pos
	btn.Size = width
	btn.Font = Enum.Font.GothamBold
	btn.Text = text
	btn.TextColor3 = Color3.fromRGB(150, 150, 160)
	btn.TextSize = 10
	return btn
end

local tabW = 1 / 6
local AimbotTabBtn = CreateTabBtn("AIMBOT", UDim2.new(tabW * 0, 0, 0, 0), UDim2.new(tabW, 0, 1, 0))
local SilentTabBtn = CreateTabBtn("SILENT", UDim2.new(tabW * 1, 0, 0, 0), UDim2.new(tabW, 0, 1, 0))
local EspTabBtn = CreateTabBtn("VISUALS", UDim2.new(tabW * 2, 0, 0, 0), UDim2.new(tabW, 0, 1, 0))
local GameTabBtn = CreateTabBtn("GAME", UDim2.new(tabW * 3, 0, 0, 0), UDim2.new(tabW, 0, 1, 0))
local MiscTabBtn = CreateTabBtn("MISC", UDim2.new(tabW * 4, 0, 0, 0), UDim2.new(tabW, 0, 1, 0))
local ProfilesTabBtn = CreateTabBtn("PROFILES", UDim2.new(tabW * 5, 0, 0, 0), UDim2.new(tabW, 0, 1, 0))

AimbotTabBtn.BackgroundColor3 = Color3.fromRGB(65, 105, 225)
AimbotTabBtn.TextColor3 = Color3.fromRGB(255, 255, 255)

local function CreatePage()
	local page = Instance.new("ScrollingFrame")
	page.Parent = MainFrame
	page.BackgroundTransparency = 1
	page.Position = UDim2.new(0, 0, 0, 74)
	page.Size = UDim2.new(1, 0, 1, -74)
	page.CanvasSize = UDim2.new(0, 0, 0, 0)
	page.AutomaticCanvasSize = Enum.AutomaticSize.Y
	page.ScrollBarThickness = 3
	page.ScrollBarImageColor3 = Color3.fromRGB(65, 105, 225)
	page.Visible = false

	local layout = Instance.new("UIListLayout", page)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 7)

	local padding = Instance.new("UIPadding", page)
	padding.PaddingTop = UDim.new(0, 10)
	padding.PaddingBottom = UDim.new(0, 14)
	padding.PaddingLeft = UDim.new(0, 14)
	padding.PaddingRight = UDim.new(0, 14)

	return page
end

local AimbotPage = CreatePage()
AimbotPage.Visible = true
local SilentPage = CreatePage()
local EspPage = CreatePage()
local GamePage = CreatePage()
local MiscPage = CreatePage()
local ProfilesPage = CreatePage()

local function SwitchTab(activeBtn, activePage)
	local btns = { AimbotTabBtn, SilentTabBtn, EspTabBtn, GameTabBtn, MiscTabBtn, ProfilesTabBtn }
	local pages = { AimbotPage, SilentPage, EspPage, GamePage, MiscPage, ProfilesPage }
	for i, btn in ipairs(btns) do
		TweenService:Create(btn, TweenInfo.new(0.18), {
			BackgroundColor3 = Color3.fromRGB(30, 30, 35),
			TextColor3 = Color3.fromRGB(150, 150, 160),
		}):Play()
		pages[i].Visible = false
	end
	TweenService:Create(activeBtn, TweenInfo.new(0.18), {
		BackgroundColor3 = Color3.fromRGB(65, 105, 225),
		TextColor3 = Color3.fromRGB(255, 255, 255),
	}):Play()
	activePage.Visible = true
end

AimbotTabBtn.MouseButton1Click:Connect(function() SwitchTab(AimbotTabBtn, AimbotPage) end)
SilentTabBtn.MouseButton1Click:Connect(function() SwitchTab(SilentTabBtn, SilentPage) end)
EspTabBtn.MouseButton1Click:Connect(function() SwitchTab(EspTabBtn, EspPage) end)
GameTabBtn.MouseButton1Click:Connect(function() SwitchTab(GameTabBtn, GamePage) end)
MiscTabBtn.MouseButton1Click:Connect(function() SwitchTab(MiscTabBtn, MiscPage) end)
ProfilesTabBtn.MouseButton1Click:Connect(function() SwitchTab(ProfilesTabBtn, ProfilesPage) end)

-- ============================================================================
-- 6. CONSTRUCTORES DE CONTROLES UI (CON SINCRONIZACIÓN PARA PERFILES)
-- ============================================================================
local function FormatNumber(v, step)
	if step >= 1 and step % 1 == 0 then
		return string.format("%d", math.floor(v + 0.5))
	elseif step >= 0.1 then
		return string.format("%.1f", v)
	elseif step >= 0.01 then
		return string.format("%.2f", v)
	else
		return string.format("%.3f", v)
	end
end

local function CreateInfoBanner(parent, text, color)
	local Frame = Instance.new("Frame", parent)
	Frame.BackgroundColor3 = Color3.fromRGB(24, 24, 30)
	Frame.Size = UDim2.new(1, -4, 0, 26)
	Instance.new("UICorner", Frame).CornerRadius = UDim.new(0, 6)

	local Label = Instance.new("TextLabel", Frame)
	Label.BackgroundTransparency = 1
	Label.Position = UDim2.new(0, 10, 0, 0)
	Label.Size = UDim2.new(1, -20, 1, 0)
	Label.Font = Enum.Font.GothamBold
	Label.Text = text
	Label.TextColor3 = color or Color3.fromRGB(170, 180, 200)
	Label.TextSize = 11
	Label.TextXAlignment = Enum.TextXAlignment.Left
	Label.TextTruncate = Enum.TextTruncate.AtEnd
	return Label
end

local function CreateToggle(parent, text, defaultState, callback, configKey)
	local Frame = Instance.new("Frame", parent)
	Frame.BackgroundColor3 = Color3.fromRGB(28, 28, 34)
	Frame.Size = UDim2.new(1, -4, 0, 32)
	Instance.new("UICorner", Frame).CornerRadius = UDim.new(0, 6)

	local Label = Instance.new("TextLabel", Frame)
	Label.BackgroundTransparency = 1
	Label.Position = UDim2.new(0, 12, 0, 0)
	Label.Size = UDim2.new(0.72, 0, 1, 0)
	Label.Font = Enum.Font.GothamSemibold
	Label.Text = text
	Label.TextColor3 = Color3.fromRGB(220, 220, 230)
	Label.TextSize = 11
	Label.TextXAlignment = Enum.TextXAlignment.Left
	Label.TextTruncate = Enum.TextTruncate.AtEnd

	local Btn = Instance.new("TextButton", Frame)
	Btn.BackgroundColor3 = defaultState and Color3.fromRGB(46, 139, 87) or Color3.fromRGB(60, 60, 70)
	Btn.Position = UDim2.new(1, -65, 0.5, -11)
	Btn.Size = UDim2.new(0, 55, 0, 22)
	Btn.Font = Enum.Font.GothamBold
	Btn.Text = defaultState and "ON" or "OFF"
	Btn.TextColor3 = Color3.fromRGB(255, 255, 255)
	Btn.TextSize = 11
	Instance.new("UICorner", Btn).CornerRadius = UDim.new(0, 4)

	local state = defaultState
	local function setState(newState, invokeCallback)
		state = newState and true or false
		TweenService:Create(Btn, TweenInfo.new(0.14), {
			BackgroundColor3 = state and Color3.fromRGB(46, 139, 87) or Color3.fromRGB(60, 60, 70),
		}):Play()
		Btn.Text = state and "ON" or "OFF"
		if invokeCallback ~= false then
			callback(state, Btn)
		end
	end

	Btn.MouseButton1Click:Connect(function()
		setState(not state, true)
	end)

	local ctrl = {
		Kind = "boolean",
		Button = Btn,
		SetState = setState,
		SetValue = setState,
		GetState = function() return state end,
	}
	if configKey then UIControls[configKey] = ctrl end
	return ctrl
end

local function CreateActionButton(parent, text, color, callback)
	local Btn = Instance.new("TextButton", parent)
	Btn.BackgroundColor3 = color or Color3.fromRGB(55, 55, 75)
	Btn.Size = UDim2.new(1, -4, 0, 30)
	Btn.Font = Enum.Font.GothamBold
	Btn.Text = text
	Btn.TextColor3 = Color3.fromRGB(255, 255, 255)
	Btn.TextSize = 11
	Instance.new("UICorner", Btn).CornerRadius = UDim.new(0, 6)
	Btn.MouseButton1Click:Connect(callback)
	return Btn
end

local function CreateSelector(parent, text, options, defaultIndex, callback, configKey)
	local Frame = Instance.new("Frame", parent)
	Frame.BackgroundColor3 = Color3.fromRGB(28, 28, 34)
	Frame.Size = UDim2.new(1, -4, 0, 32)
	Instance.new("UICorner", Frame).CornerRadius = UDim.new(0, 6)

	local Label = Instance.new("TextLabel", Frame)
	Label.BackgroundTransparency = 1
	Label.Position = UDim2.new(0, 12, 0, 0)
	Label.Size = UDim2.new(0.52, 0, 1, 0)
	Label.Font = Enum.Font.GothamSemibold
	Label.Text = text
	Label.TextColor3 = Color3.fromRGB(220, 220, 230)
	Label.TextSize = 11
	Label.TextXAlignment = Enum.TextXAlignment.Left

	local Btn = Instance.new("TextButton", Frame)
	Btn.BackgroundColor3 = Color3.fromRGB(50, 50, 75)
	Btn.Position = UDim2.new(0.52, 0, 0.5, -11)
	Btn.Size = UDim2.new(0.48, -10, 0, 22)
	Btn.Font = Enum.Font.GothamBold
	Btn.Text = options[defaultIndex]
	Btn.TextColor3 = Color3.fromRGB(255, 255, 255)
	Btn.TextSize = 11
	Instance.new("UICorner", Btn).CornerRadius = UDim.new(0, 4)

	local index = defaultIndex
	local function setValue(newVal, invokeCallback)
		for i, opt in ipairs(options) do
			if opt == newVal then
				index = i
				Btn.Text = opt
				if invokeCallback ~= false then
					callback(opt)
				end
				return true
			end
		end
		return false
	end

	Btn.MouseButton1Click:Connect(function()
		index = (index % #options) + 1
		Btn.Text = options[index]
		callback(options[index])
	end)

	local ctrl = {
		Kind = "string",
		Button = Btn,
		SetValue = setValue,
		GetValue = function() return options[index] end,
	}
	if configKey then UIControls[configKey] = ctrl end
	return ctrl
end

local function CreateNumberInput(parent, text, defaultVal, step, minVal, maxVal, callback, configKey)
	local Frame = Instance.new("Frame", parent)
	Frame.BackgroundColor3 = Color3.fromRGB(28, 28, 34)
	Frame.Size = UDim2.new(1, -4, 0, 32)
	Instance.new("UICorner", Frame).CornerRadius = UDim.new(0, 6)

	local Label = Instance.new("TextLabel", Frame)
	Label.BackgroundTransparency = 1
	Label.Position = UDim2.new(0, 12, 0, 0)
	Label.Size = UDim2.new(0.54, 0, 1, 0)
	Label.Font = Enum.Font.GothamSemibold
	Label.Text = text
	Label.TextColor3 = Color3.fromRGB(220, 220, 230)
	Label.TextSize = 11
	Label.TextXAlignment = Enum.TextXAlignment.Left
	Label.TextTruncate = Enum.TextTruncate.AtEnd

	local MinusBtn = Instance.new("TextButton", Frame)
	MinusBtn.BackgroundColor3 = Color3.fromRGB(50, 50, 60)
	MinusBtn.Position = UDim2.new(1, -112, 0.5, -11)
	MinusBtn.Size = UDim2.new(0, 24, 0, 22)
	MinusBtn.Font = Enum.Font.GothamBold
	MinusBtn.Text = "-"
	MinusBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	Instance.new("UICorner", MinusBtn).CornerRadius = UDim.new(0, 4)

	local Input = Instance.new("TextBox", Frame)
	Input.BackgroundColor3 = Color3.fromRGB(18, 18, 22)
	Input.Position = UDim2.new(1, -84, 0.5, -11)
	Input.Size = UDim2.new(0, 48, 0, 22)
	Input.Font = Enum.Font.GothamBold
	Input.Text = FormatNumber(defaultVal, step)
	Input.TextColor3 = Color3.fromRGB(255, 255, 255)
	Input.TextSize = 11
	Input.ClearTextOnFocus = false
	Instance.new("UICorner", Input).CornerRadius = UDim.new(0, 4)

	local PlusBtn = Instance.new("TextButton", Frame)
	PlusBtn.BackgroundColor3 = Color3.fromRGB(50, 50, 60)
	PlusBtn.Position = UDim2.new(1, -32, 0.5, -11)
	PlusBtn.Size = UDim2.new(0, 24, 0, 22)
	PlusBtn.Font = Enum.Font.GothamBold
	PlusBtn.Text = "+"
	PlusBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	Instance.new("UICorner", PlusBtn).CornerRadius = UDim.new(0, 4)

	local val = defaultVal
	local function setValue(newVal, invokeCallback)
		if not IsFiniteNumber(newVal) then return end
		val = math.clamp(newVal, minVal, maxVal)
		Input.Text = FormatNumber(val, step)
		if invokeCallback ~= false then
			callback(val)
		end
	end

	MinusBtn.MouseButton1Click:Connect(function() setValue(val - step, true) end)
	PlusBtn.MouseButton1Click:Connect(function() setValue(val + step, true) end)
	Input.FocusLost:Connect(function() setValue(tonumber(Input.Text) or val, true) end)

	local ctrl = {
		Kind = "number",
		Input = Input,
		SetValue = setValue,
		GetValue = function() return val end,
	}
	if configKey then UIControls[configKey] = ctrl end
	return ctrl
end

local function CancelListeningKeybind()
	if ListeningKeybind then
		ListeningKeybind.Button.Text = ListeningKeybind.PreviousText
		ListeningKeybind.Button.BackgroundColor3 = Color3.fromRGB(50, 50, 75)
		ListeningKeybind = nil
	end
end

local function FormatBindText(bind)
	if bind == nil or bind == Enum.KeyCode.Unknown then
		return "[ None ]"
	end
	return "[ " .. bind.Name .. " ]"
end

local function CreateKeybind(parent, text, defaultKey, callback, configKey)
	local Frame = Instance.new("Frame", parent)
	Frame.BackgroundColor3 = Color3.fromRGB(28, 28, 34)
	Frame.Size = UDim2.new(1, -4, 0, 32)
	Instance.new("UICorner", Frame).CornerRadius = UDim.new(0, 6)

	local Label = Instance.new("TextLabel", Frame)
	Label.BackgroundTransparency = 1
	Label.Position = UDim2.new(0, 12, 0, 0)
	Label.Size = UDim2.new(0.52, 0, 1, 0)
	Label.Font = Enum.Font.GothamSemibold
	Label.Text = text
	Label.TextColor3 = Color3.fromRGB(220, 220, 230)
	Label.TextSize = 11
	Label.TextXAlignment = Enum.TextXAlignment.Left

	local Btn = Instance.new("TextButton", Frame)
	Btn.BackgroundColor3 = Color3.fromRGB(50, 50, 75)
	Btn.Position = UDim2.new(0.52, 0, 0.5, -11)
	Btn.Size = UDim2.new(0.48, -10, 0, 22)
	Btn.Font = Enum.Font.GothamBold
	Btn.Text = FormatBindText(defaultKey)
	Btn.TextColor3 = Color3.fromRGB(255, 200, 0)
	Btn.TextSize = 11
	Instance.new("UICorner", Btn).CornerRadius = UDim.new(0, 4)

	local currentKey = defaultKey
	local function setKey(newKey, invokeCallback)
		if newKey == nil then newKey = Enum.KeyCode.Unknown end
		currentKey = newKey
		Btn.Text = FormatBindText(currentKey)
		Btn.BackgroundColor3 = Color3.fromRGB(50, 50, 75)
		if invokeCallback ~= false then
			callback(currentKey)
		end
	end

	Btn.MouseButton1Click:Connect(function()
		if ListeningKeybind and ListeningKeybind.Button == Btn then
			CancelListeningKeybind()
			return
		end
		CancelListeningKeybind()
		ListeningKeybind = {
			Button = Btn,
			Callback = function(bound)
				currentKey = bound
				callback(bound)
			end,
			PreviousText = Btn.Text,
		}
		Btn.Text = "[ Key / Esc=Clear ]"
		Btn.BackgroundColor3 = Color3.fromRGB(145, 95, 0)
	end)

	local ctrl = {
		Kind = "enum",
		Button = Btn,
		SetKey = setKey,
		SetValue = setKey,
		GetValue = function() return currentKey end,
	}
	if configKey then UIControls[configKey] = ctrl end
	return ctrl
end

-- ============================================================================
-- 7. ASIGNACIÓN DE CONTROLES EN LAS PESTAÑAS
-- ============================================================================
-- AIMBOT
CreateInfoBanner(
	AimbotPage,
	Capabilities.MouseMoveRel and "Aim Engine: MouseMoveRel READY (AR2 Safe)" or "Aim Engine: No mousemoverel -> CameraLate",
	Capabilities.MouseMoveRel and Color3.fromRGB(90, 220, 140) or Color3.fromRGB(235, 185, 80)
)
CreateToggle(AimbotPage, "Enable Aimbot", Config.AimbotEnabled, function(state)
	Config.AimbotEnabled = state
	if not state then
		Config.CurrentAimTarget = nil
		Config.CurrentAimPlayer = nil
		LastAimTargetPart = nil
		AimAccumX, AimAccumY = 0, 0
	end
end, "AimbotEnabled")
CreateSelector(AimbotPage, "Aim Method", { "Auto", "MouseMoveRel", "CameraLate" }, 1, function(val)
	Config.AimMethod = val
	AimAccumX, AimAccumY = 0, 0
end, "AimMethod")
CreateSelector(AimbotPage, "Target Part", { "Head", "Torso", "Feet" }, 1, function(val)
	Config.TargetPart = val
	Config.CurrentAimTarget = nil
	LastAimTargetPart = nil
end, "TargetPart")
CreateSelector(AimbotPage, "FOV Origin Mode", { "Auto", "Mouse", "Center" }, 1, function(val) Config.FovOrigin = val end, "FovOrigin")
CreateToggle(AimbotPage, "Show FOV Ring", Config.ShowFov, function(state) Config.ShowFov = state end, "ShowFov")
CreateToggle(AimbotPage, "Team Check (FFA Safe)", Config.TeamCheck, function(state)
	Config.TeamCheck = state
	Config.CurrentAimTarget = nil
	Config.CurrentAimPlayer = nil
end, "TeamCheck")
CreateToggle(AimbotPage, "Wall Check (Smart Pierce)", Config.Wallcheck, function(state) Config.Wallcheck = state end, "Wallcheck")
CreateToggle(AimbotPage, "Sticky Aim (Lock Target)", Config.StickyAim, function(state)
	Config.StickyAim = state
	if not state then
		Config.CurrentAimTarget = nil
		Config.CurrentAimPlayer = nil
	end
end, "StickyAim")
CreateNumberInput(AimbotPage, "FOV Radius Size", Config.FovSize, 10, 10, 800, function(val) Config.FovSize = val end, "FovSize")
CreateNumberInput(AimbotPage, "Prediction Velocity", Config.Prediction, 0.005, 0, 1, function(val) Config.Prediction = val end, "Prediction")
CreateNumberInput(AimbotPage, "Smoothing (0.05=Smooth)", Config.Smoothing, 0.05, 0.05, 1, function(val) Config.Smoothing = val end, "Smoothing")
CreateNumberInput(AimbotPage, "Mouse Sens (Uncal)", Config.AimMouseSens, 0.05, 0.05, 3.0, function(val) Config.AimMouseSens = val end, "AimMouseSens")
CreateKeybind(AimbotPage, "Aim Keybind", Config.AimKey, function(key) Config.AimKey = key end, "AimKey")

-- SILENT AIM
CreateInfoBanner(
	SilentPage,
	Capabilities.HookMetamethod and "Hooks: Ray/Sphere/Block + ScreenRay + Mouse" or "Executor Hook: UNAVAILABLE",
	Capabilities.HookMetamethod and Color3.fromRGB(90, 220, 140) or Color3.fromRGB(235, 90, 90)
)
CreateToggle(SilentPage, "Enable Silent Aim Master", Config.SilentAimEnabled, function(state)
	Config.SilentAimEnabled = state
	if not state then Config.CurrentSilentPart = nil end
end, "SilentAimEnabled")
CreateSelector(SilentPage, "Silent Target Part", { "Head", "Torso", "Feet", "Random" }, 1, function(val)
	Config.SilentTargetPart = val
	if val == "Random" then RollSilentRandomPartName() end
end, "SilentTargetPart")
CreateToggle(SilentPage, "Show Silent FOV Ring", Config.ShowSilentFov, function(state) Config.ShowSilentFov = state end, "ShowSilentFov")
CreateToggle(SilentPage, "Show Locked Target Dot", Config.ShowSilentTargetDot, function(state) Config.ShowSilentTargetDot = state end, "ShowSilentTargetDot")
CreateToggle(SilentPage, "Silent Team Check", Config.SilentTeamCheck, function(state) Config.SilentTeamCheck = state end, "SilentTeamCheck")
CreateToggle(SilentPage, "Silent Wall Check", Config.SilentWallCheck, function(state) Config.SilentWallCheck = state end, "SilentWallCheck")
CreateToggle(SilentPage, "Only Redirect While Firing", Config.SilentOnlyWhileFiring, function(state) Config.SilentOnlyWhileFiring = state end, "SilentOnlyWhileFiring")
CreateToggle(SilentPage, "Cam CFrame Spoof (Fire)", Config.SilentCamSpoof, function(state) Config.SilentCamSpoof = state end, "SilentCamSpoof")
CreateNumberInput(SilentPage, "Silent FOV Radius", Config.SilentFovSize, 10, 10, 800, function(val) Config.SilentFovSize = val end, "SilentFovSize")
CreateNumberInput(SilentPage, "Silent Prediction", Config.SilentPrediction, 0.005, 0, 1, function(val) Config.SilentPrediction = val end, "SilentPrediction")
CreateNumberInput(SilentPage, "Hit Chance % (Legit)", Config.SilentHitChance, 5, 10, 100, function(val) Config.SilentHitChance = val end, "SilentHitChance")
CreateKeybind(SilentPage, "Silent Aim Hold Key", Config.SilentAimKey, function(key)
	Config.SilentAimKey = key
	Config.SilentAimHolding = (key == Enum.KeyCode.Unknown)
end, "SilentAimKey")

-- VISUALS / ESP
CreateInfoBanner(
	EspPage,
	Capabilities.Drawing and "Drawing API: READY (Max 28 Chams Pool)" or "Drawing API: UNAVAILABLE (Only Chams work)",
	Capabilities.Drawing and Color3.fromRGB(90, 220, 140) or Color3.fromRGB(235, 185, 80)
)
local EspMainToggle = CreateToggle(EspPage, "Enable ESP Master", Config.EspEnabled, function(state) Config.EspEnabled = state end, "EspEnabled")
CreateKeybind(EspPage, "ESP Toggle Key", Config.EspKey, function(key) Config.EspKey = key end, "EspKey")
CreateToggle(EspPage, "ESP Hide Allies", Config.EspHideAllies, function(state) Config.EspHideAllies = state end, "EspHideAllies")
CreateNumberInput(EspPage, "Max Render Distance", Config.MaxDistance, 100, 100, 10000, function(val) Config.MaxDistance = val end, "MaxDistance")

CreateToggle(EspPage, "2D Corner Box", Config.CornerEnabled, function(state) Config.CornerEnabled = state end, "CornerEnabled")
CreateNumberInput(EspPage, "Corner Box Thickness", Config.CornerThickness, 0.5, 1, 6, function(val) Config.CornerThickness = val end, "CornerThickness")

CreateToggle(EspPage, "Chams Highlight (Fill)", Config.ChamsEnabled, function(state) Config.ChamsEnabled = state end, "ChamsEnabled")
CreateNumberInput(EspPage, "Chams Fill Opacity", Config.ChamsOpacity, 0.05, 0, 1, function(val) Config.ChamsOpacity = val end, "ChamsOpacity")
CreateNumberInput(EspPage, "Chams Outline Opacity", Config.ChamsOutlineOpacity, 0.05, 0, 1, function(val) Config.ChamsOutlineOpacity = val end, "ChamsOutlineOpacity")

CreateToggle(EspPage, "Name ESP (Head)", Config.NameEnabled, function(state) Config.NameEnabled = state end, "NameEnabled")
CreateToggle(EspPage, "Name Team Color (Grn/Red)", Config.NameTeamColor, function(state) Config.NameTeamColor = state end, "NameTeamColor")
CreateNumberInput(EspPage, "Name ESP Size", Config.NameSize, 1, 8, 32, function(val) Config.NameSize = val end, "NameSize")

CreateToggle(EspPage, "Health Bar (Green/Red)", Config.HealthBarEnabled, function(state) Config.HealthBarEnabled = state end, "HealthBarEnabled")
CreateNumberInput(EspPage, "Health Bar Size", Config.HealthBarSize, 0.5, 1, 8, function(val) Config.HealthBarSize = val end, "HealthBarSize")

CreateToggle(EspPage, "Health Text [% HP]", Config.HealthTextEnabled, function(state) Config.HealthTextEnabled = state end, "HealthTextEnabled")
CreateNumberInput(EspPage, "Health Text Size", Config.HealthTextSize, 1, 8, 32, function(val) Config.HealthTextSize = val end, "HealthTextSize")

CreateToggle(EspPage, "Distance ESP [Metros]", Config.DistanceEnabled, function(state) Config.DistanceEnabled = state end, "DistanceEnabled")
CreateNumberInput(EspPage, "Distance ESP Size", Config.DistanceSize, 1, 8, 32, function(val) Config.DistanceSize = val end, "DistanceSize")

CreateToggle(EspPage, "Snapline Tracers", Config.TracersEnabled, function(state) Config.TracersEnabled = state end, "TracersEnabled")
CreateSelector(EspPage, "Tracer Origin Position", { "Bottom", "Center", "Top" }, 1, function(val) Config.TracerOrigin = val end, "TracerOrigin")

-- GAME MODULES / A. TWW, B. ER:LC, C. MM2, D. DA HOOD, E. AR2 & F. FALLEN SURVIVAL
local GameModuleStatusBanner = CreateInfoBanner(
	GamePage,
	"Active Module: " .. GetActiveGameModule() .. " (PlaceId: " .. tostring(game.PlaceId) .. ")",
	(IsTwwActive() or IsErlcActive() or IsMm2Active() or IsDaHoodActive() or IsAr2Active() or IsFsActive()) and Color3.fromRGB(90, 220, 140) or Color3.fromRGB(165, 195, 255)
)
local TwwBallisticsBanner = CreateInfoBanner(
	GamePage,
	"Combat Status: Ready (Presets UNCALIBRATED — verify via Probe)",
	Color3.fromRGB(235, 185, 80)
)
local function UpdateGameModuleBanner()
	local active = GetActiveGameModule()
	GameModuleStatusBanner.Text = "Active Module: " .. active .. " | Mode: " .. Config.GameModuleMode
	GameModuleStatusBanner.TextColor3 = (active ~= "Universal") and Color3.fromRGB(90, 220, 140) or Color3.fromRGB(165, 195, 255)
end

CreateSelector(GamePage, "Game Module Mode", { "Auto", "Universal", "TheWildWest", "ERLC", "MurderMystery2", "DaHood", "ApocalypseRising2", "FallenSurvival" }, 1, function(val)
	Config.GameModuleMode = val
	DetectedGameModuleCache = nil
	RefreshCachedGameStates()
	UpdateGameModuleBanner()
end, "GameModuleMode")

CreateInfoBanner(GamePage, "--- A. THE WILD WEST: FACTION & WORLD ESP ---", Color3.fromRGB(245, 215, 85))
CreateToggle(GamePage, "TWW Faction Colors (Outlaw/Law/Civ)", Config.TwwFactionEsp, function(state) Config.TwwFactionEsp = state end, "TwwFactionEsp")
CreateToggle(GamePage, "Show Faction Tag [OUTLAW/LAW/CIV]", Config.TwwShowFactionTag, function(state) Config.TwwShowFactionTag = state end, "TwwShowFactionTag")
CreateToggle(GamePage, "Show Bounty [$] on Outlaws", Config.TwwShowBounty, function(state) Config.TwwShowBounty = state end, "TwwShowBounty")
CreateToggle(GamePage, "Filter: Show Outlaws (Red)", Config.TwwShowOutlaws, function(state) Config.TwwShowOutlaws = state end, "TwwShowOutlaws")
CreateToggle(GamePage, "Filter: Show Lawmen (Blue)", Config.TwwShowLawmen, function(state) Config.TwwShowLawmen = state end, "TwwShowLawmen")
CreateToggle(GamePage, "Filter: Show Civilians (Gold)", Config.TwwShowCivilians, function(state) Config.TwwShowCivilians = state end, "TwwShowCivilians")
CreateToggle(GamePage, "TWW Animal ESP (Bear/Gator/Bison)", Config.TwwAnimalEsp, function(state) Config.TwwAnimalEsp = state end, "TwwAnimalEsp")
CreateToggle(GamePage, "TWW Resource ESP (Ores/Thunder)", Config.TwwResourceEsp, function(state) Config.TwwResourceEsp = state end, "TwwResourceEsp")
CreateNumberInput(GamePage, "World ESP Max Distance", Config.TwwWorldMaxDist, 100, 200, 5000, function(val) Config.TwwWorldMaxDist = val end, "TwwWorldMaxDist")

CreateInfoBanner(GamePage, "--- A. THE WILD WEST: BALLISTICS (LEAD + DROP) ---", Color3.fromRGB(120, 205, 255))
CreateToggle(GamePage, "Enable Ballistics (Aimbot+Silent)", Config.TwwBallisticsEnabled, function(state) Config.TwwBallisticsEnabled = state end, "TwwBallisticsEnabled")
CreateSelector(GamePage, "Weapon Ballistic Class", { "Auto", "Rifle", "Revolver", "Bow" }, 1, function(val) Config.TwwWeaponClass = val end, "TwwWeaponClass")
CreateNumberInput(GamePage, "Rifle Speed [studs/s Uncal]", Config.TwwRifleSpeed, 50, 100, 5000, function(val) Config.TwwRifleSpeed = val end, "TwwRifleSpeed")
CreateNumberInput(GamePage, "Revolver Speed [studs/s Uncal]", Config.TwwRevolverSpeed, 50, 100, 5000, function(val) Config.TwwRevolverSpeed = val end, "TwwRevolverSpeed")
CreateNumberInput(GamePage, "Bow Speed [studs/s Uncal]", Config.TwwBowSpeed, 20, 50, 2000, function(val) Config.TwwBowSpeed = val end, "TwwBowSpeed")
CreateNumberInput(GamePage, "Bullet Gravity [studs/s^2 Uncal]", Config.TwwBulletGravity, 10, 0, 600, function(val) Config.TwwBulletGravity = val end, "TwwBulletGravity")
CreateNumberInput(GamePage, "Bullet Drop Scale (0-2.5)", Config.TwwDropScale, 0.05, 0, 2.5, function(val) Config.TwwDropScale = val end, "TwwDropScale")



CreateInfoBanner(GamePage, "--- B. ER:LC: ROLES ESP (PD/LCSO/FIRE/DOT/CIV/WANTED) ---", Color3.fromRGB(70, 210, 255))
CreateToggle(GamePage, "ER:LC Role Colors & Filters", Config.ErlcRoleEsp, function(state) Config.ErlcRoleEsp = state end, "ErlcRoleEsp")
CreateToggle(GamePage, "Show Role Tag [POLICE/SHERIFF/DOT]", Config.ErlcShowRoleTag, function(state) Config.ErlcShowRoleTag = state end, "ErlcShowRoleTag")
CreateToggle(GamePage, "Show Combat Status [ARMED/CUFFED]", Config.ErlcShowStatusTag, function(state) Config.ErlcShowStatusTag = state end, "ErlcShowStatusTag")
CreateToggle(GamePage, "Filter: Show Police (Blue)", Config.ErlcShowPolice, function(state) Config.ErlcShowPolice = state end, "ErlcShowPolice")
CreateToggle(GamePage, "Filter: Show Sheriff (Cyan)", Config.ErlcShowSheriff, function(state) Config.ErlcShowSheriff = state end, "ErlcShowSheriff")
CreateToggle(GamePage, "Filter: Show Fire/EMS (Orange)", Config.ErlcShowFire, function(state) Config.ErlcShowFire = state end, "ErlcShowFire")
CreateToggle(GamePage, "Filter: Show DOT (Yellow)", Config.ErlcShowDot, function(state) Config.ErlcShowDot = state end, "ErlcShowDot")
CreateToggle(GamePage, "Filter: Show Civilians (Green)", Config.ErlcShowCivilians, function(state) Config.ErlcShowCivilians = state end, "ErlcShowCivilians")
CreateToggle(GamePage, "Filter: Show Criminals/Wanted (Red)", Config.ErlcShowCriminals, function(state) Config.ErlcShowCriminals = state end, "ErlcShowCriminals")

CreateInfoBanner(GamePage, "--- B. ER:LC: FIREARM COMBAT & CONTROLS SAFETY ---", Color3.fromRGB(110, 235, 140))
CreateToggle(GamePage, "Police + Sheriff Allied (Cross-Dept)", Config.ErlcCrossDepartmentAlly, function(state) Config.ErlcCrossDepartmentAlly = state end, "ErlcCrossDepartmentAlly")
CreateToggle(GamePage, "Respect Combat State (Cuff/Safe)", Config.ErlcRespectCombatState, function(state) Config.ErlcRespectCombatState = state end, "ErlcRespectCombatState")
CreateToggle(GamePage, "Ignore Fire & DOT (Non-Combat)", Config.ErlcIgnoreFireDot, function(state) Config.ErlcIgnoreFireDot = state end, "ErlcIgnoreFireDot")
CreateToggle(GamePage, "LEO: Target Wanted/Armed Only", Config.ErlcLeoOnlyHostiles, function(state) Config.ErlcLeoOnlyHostiles = state end, "ErlcLeoOnlyHostiles")
CreateToggle(GamePage, "Require Equipped Firearm", Config.ErlcRequireFirearm, function(state) Config.ErlcRequireFirearm = state end, "ErlcRequireFirearm")
CreateToggle(GamePage, "Pause Combat While Driving", Config.ErlcPauseWhileDriving, function(state) Config.ErlcPauseWhileDriving = state end, "ErlcPauseWhileDriving")
CreateNumberInput(GamePage, "ER:LC Gun Prediction [s Uncal]", Config.ErlcGunPrediction, 0.005, 0, 0.5, function(val) Config.ErlcGunPrediction = val end, "ErlcGunPrediction")

CreateInfoBanner(GamePage, "--- C. MURDER MYSTERY 2 (MM2): ROLE & GUN DROP ESP ---", Color3.fromRGB(255, 95, 95))
CreateToggle(GamePage, "MM2 Role ESP (Murd/Sher/Inno)", Config.Mm2RoleEsp, function(state) Config.Mm2RoleEsp = state end, "Mm2RoleEsp")
CreateToggle(GamePage, "Show Role Tag [MURDERER/SHERIFF]", Config.Mm2ShowRoleTag, function(state) Config.Mm2ShowRoleTag = state end, "Mm2ShowRoleTag")
CreateToggle(GamePage, "Filter: Show Murderer (Red)", Config.Mm2ShowMurderer, function(state) Config.Mm2ShowMurderer = state end, "Mm2ShowMurderer")
CreateToggle(GamePage, "Filter: Show Sheriff (Blue)", Config.Mm2ShowSheriff, function(state) Config.Mm2ShowSheriff = state end, "Mm2ShowSheriff")
CreateToggle(GamePage, "Filter: Show Innocents (Green)", Config.Mm2ShowInnocents, function(state) Config.Mm2ShowInnocents = state end, "Mm2ShowInnocents")
CreateToggle(GamePage, "Gun Drop ESP (Dropped Gun)", Config.Mm2GunDropEsp, function(state) Config.Mm2GunDropEsp = state end, "Mm2GunDropEsp")

CreateInfoBanner(GamePage, "--- C. MURDER MYSTERY 2: GUN & KNIFE COMBAT ---", Color3.fromRGB(95, 200, 255))
CreateSelector(GamePage, "MM2 Combat Mode", { "Auto", "Gun", "Knife", "Off" }, 1, function(val)
	Config.Mm2CombatMode = val
	RefreshCachedGameStates()
end, "Mm2CombatMode")
CreateToggle(GamePage, "Gun Mode: Target ONLY Murderer", Config.Mm2SheriffOnlyMurderer, function(state) Config.Mm2SheriffOnlyMurderer = state end, "Mm2SheriffOnlyMurderer")
CreateToggle(GamePage, "Knife Mode: Prioritize Sheriff", Config.Mm2KnifePrioritizeSheriff, function(state) Config.Mm2KnifePrioritizeSheriff = state end, "Mm2KnifePrioritizeSheriff")
CreateNumberInput(GamePage, "Gun Move Prediction [s Uncal]", Config.Mm2GunPrediction, 0.01, 0, 0.5, function(val) Config.Mm2GunPrediction = val end, "Mm2GunPrediction")
CreateNumberInput(GamePage, "Knife Throw Speed [st/s Uncal]", Config.Mm2KnifeSpeed, 5, 30, 600, function(val) Config.Mm2KnifeSpeed = val end, "Mm2KnifeSpeed")
CreateNumberInput(GamePage, "Knife Gravity [st/s^2 Uncal]", Config.Mm2KnifeGravity, 5, 0, 400, function(val) Config.Mm2KnifeGravity = val end, "Mm2KnifeGravity")
CreateNumberInput(GamePage, "Knife Arc Drop Scale (0-2.5)", Config.Mm2KnifeDropScale, 0.05, 0, 2.5, function(val) Config.Mm2KnifeDropScale = val end, "Mm2KnifeDropScale")
CreateToggle(GamePage, "MM2 Tool Remote Redirect (Silent)", Config.Mm2RemoteRedirect, function(state) Config.Mm2RemoteRedirect = state end, "Mm2RemoteRedirect")


CreateInfoBanner(GamePage, "--- D. DA HOOD: CAMLOCK, RESOLVER & KNOCK CHECK ---", Color3.fromRGB(225, 110, 255))
CreateToggle(GamePage, "Da Hood ESP (Status/Weapon/KO)", Config.DhEspEnabled, function(state) Config.DhEspEnabled = state end, "DhEspEnabled")
CreateToggle(GamePage, "Show Equipped Weapon in ESP", Config.DhShowWeapon, function(state) Config.DhShowWeapon = state end, "DhShowWeapon")
CreateToggle(GamePage, "Show State Tags [KO/GRAB/LOCK/AA]", Config.DhShowStatusTag, function(state) Config.DhShowStatusTag = state end, "DhShowStatusTag")
CreateToggle(GamePage, "Knock Check (Skip K.O/Grabbed)", Config.DhKnockCheck, function(state) Config.DhKnockCheck = state end, "DhKnockCheck")
CreateToggle(GamePage, "Crew Check (Same Crew = Ally)", Config.DhCrewCheck, function(state) Config.DhCrewCheck = state end, "DhCrewCheck")
CreateToggle(GamePage, "Auto Ping-Based Prediction", Config.DhAutoPingPrediction, function(state) Config.DhAutoPingPrediction = state end, "DhAutoPingPrediction")
CreateNumberInput(GamePage, "Manual Prediction [s Uncal]", Config.DhPrediction, 0.005, 0, 0.5, function(val) Config.DhPrediction = val end, "DhPrediction")
CreateNumberInput(GamePage, "Ping Pred Base [s Uncal]", Config.DhPingBase, 0.005, 0, 0.3, function(val) Config.DhPingBase = val end, "DhPingBase")
CreateNumberInput(GamePage, "Ping Pred Scale [Uncal]", Config.DhPingScale, 0.05, 0, 2.5, function(val) Config.DhPingScale = val end, "DhPingScale")
CreateNumberInput(GamePage, "Airborne Jump Offset [Y]", Config.DhJumpOffset, 0.05, -2.0, 2.0, function(val) Config.DhJumpOffset = val end, "DhJumpOffset")
CreateSelector(GamePage, "Anti-Aim Velocity Resolver", { "Auto", "ForceDelta", "Zero", "Off" }, 1, function(val) Config.DhResolverMode = val end, "DhResolverMode")
CreateNumberInput(GamePage, "Resolver Anomaly Threshold", Config.DhResolverThreshold, 5, 30, 300, function(val) Config.DhResolverThreshold = val end, "DhResolverThreshold")
CreateToggle(GamePage, "Enable Target Lock / Camlock", Config.DhTargetLockEnabled, function(state)
	Config.DhTargetLockEnabled = state
	if not state then
		DaHoodLockedPlayer = nil
		CachedDaHoodState.LockedPlayer = nil
		CachedDaHoodState.LockedPart = nil
	end
end, "DhTargetLockEnabled")
CreateKeybind(GamePage, "Target Lock Toggle Key", Config.DhTargetLockKey, function(key) Config.DhTargetLockKey = key end, "DhTargetLockKey")
CreateToggle(GamePage, "Camlock Auto-Track (No Hold)", Config.DhCamlockHoldFree, function(state) Config.DhCamlockHoldFree = state end, "DhCamlockHoldFree")
CreateToggle(GamePage, "Silent Aim Uses Target Lock", Config.DhSilentUseTargetLock, function(state) Config.DhSilentUseTargetLock = state end, "DhSilentUseTargetLock")
CreateToggle(GamePage, "MainEvent MousePos Redirect", Config.DhMainEventRedirect, function(state) Config.DhMainEventRedirect = state end, "DhMainEventRedirect")


CreateInfoBanner(GamePage, "--- E. APOCALYPSE RISING 2 (AR2): SQUAD & WORLD ESP ---", Color3.fromRGB(165, 255, 95))
CreateToggle(GamePage, "AR2 Player ESP (Squad/Weapon)", Config.Ar2EspEnabled, function(state) Config.Ar2EspEnabled = state end, "Ar2EspEnabled")
CreateToggle(GamePage, "Show Equipped Weapon in ESP", Config.Ar2ShowWeapon, function(state) Config.Ar2ShowWeapon = state end, "Ar2ShowWeapon")
CreateToggle(GamePage, "Show [SQUAD] Tag on Allies", Config.Ar2ShowSquadTag, function(state) Config.Ar2ShowSquadTag = state end, "Ar2ShowSquadTag")
CreateToggle(GamePage, "Squad Check (Skip Squadmates)", Config.Ar2SquadCheck, function(state) Config.Ar2SquadCheck = state end, "Ar2SquadCheck")
CreateToggle(GamePage, "AR2 Zombie / Infected ESP", Config.Ar2ZombieEsp, function(state) Config.Ar2ZombieEsp = state end, "Ar2ZombieEsp")
CreateToggle(GamePage, "AR2 Player Corpse / Bag ESP", Config.Ar2CorpseEsp, function(state) Config.Ar2CorpseEsp = state end, "Ar2CorpseEsp")
CreateToggle(GamePage, "AR2 Vehicle / Boat ESP", Config.Ar2VehicleEsp, function(state) Config.Ar2VehicleEsp = state end, "Ar2VehicleEsp")
CreateToggle(GamePage, "AR2 Loot / Container ESP", Config.Ar2LootEsp, function(state) Config.Ar2LootEsp = state end, "Ar2LootEsp")
CreateToggle(GamePage, "AR2 Loot Filter: Military/High", Config.Ar2LootMilitaryOnly, function(state) Config.Ar2LootMilitaryOnly = state end, "Ar2LootMilitaryOnly")
CreateNumberInput(GamePage, "AR2 World ESP Max Distance", Config.Ar2WorldMaxDist, 100, 200, 5000, function(val) Config.Ar2WorldMaxDist = val end, "Ar2WorldMaxDist")

CreateInfoBanner(GamePage, "--- E. APOCALYPSE RISING 2: BALLISTICS & TWEEN TP ---", Color3.fromRGB(95, 225, 195))
CreateToggle(GamePage, "AR2 Ballistics (Aimbot+Silent)", Config.Ar2BallisticsEnabled, function(state) Config.Ar2BallisticsEnabled = state end, "Ar2BallisticsEnabled")
CreateSelector(GamePage, "AR2 Weapon Ballistic Class", { "Auto", "Rifle", "Sniper", "PistolSMG" }, 1, function(val) Config.Ar2WeaponClass = val end, "Ar2WeaponClass")
CreateNumberInput(GamePage, "AR2 Rifle Speed [st/s Uncal]", Config.Ar2RifleSpeed, 50, 200, 6000, function(val) Config.Ar2RifleSpeed = val end, "Ar2RifleSpeed")
CreateNumberInput(GamePage, "AR2 Sniper Speed [st/s Uncal]", Config.Ar2SniperSpeed, 50, 200, 6000, function(val) Config.Ar2SniperSpeed = val end, "Ar2SniperSpeed")
CreateNumberInput(GamePage, "AR2 Pistol/SMG Speed [Uncal]", Config.Ar2PistolSmgSpeed, 50, 150, 4000, function(val) Config.Ar2PistolSmgSpeed = val end, "Ar2PistolSmgSpeed")
CreateNumberInput(GamePage, "AR2 Bullet Gravity [Uncal]", Config.Ar2BulletGravity, 10, 0, 600, function(val) Config.Ar2BulletGravity = val end, "Ar2BulletGravity")
CreateNumberInput(GamePage, "AR2 Bullet Drop Scale (0-2.5)", Config.Ar2DropScale, 0.05, 0, 2.5, function(val) Config.Ar2DropScale = val end, "Ar2DropScale")
CreateToggle(GamePage, "Target Zombies (Fallback PvE)", Config.Ar2TargetZombies, function(state) Config.Ar2TargetZombies = state end, "Ar2TargetZombies")
CreateToggle(GamePage, "Pause Combat While Driving", Config.Ar2PauseWhileDriving, function(state) Config.Ar2PauseWhileDriving = state end, "Ar2PauseWhileDriving")
CreateToggle(GamePage, "Smooth Tween Teleport (AR2)", Config.Ar2TweenTeleport, function(state) Config.Ar2TweenTeleport = state end, "Ar2TweenTeleport")
CreateNumberInput(GamePage, "Tween TP Speed [st/s Uncal]", Config.Ar2TweenSpeed, 10, 20, 500, function(val) Config.Ar2TweenSpeed = val end, "Ar2TweenSpeed")


CreateInfoBanner(GamePage, "--- F. FALLEN SURVIVAL: PLAYER, CLAN & WORLD ESP ---", Color3.fromRGB(255, 185, 70))
CreateToggle(GamePage, "Fallen Player ESP (Clan/State)", Config.FsEspEnabled, function(state) Config.FsEspEnabled = state end, "FsEspEnabled")
CreateToggle(GamePage, "Show Equipped Weapon in ESP", Config.FsShowWeapon, function(state) Config.FsShowWeapon = state end, "FsShowWeapon")
CreateToggle(GamePage, "Show Tags [TEAM/SLEEP/DOWNED]", Config.FsShowStatusTag, function(state) Config.FsShowStatusTag = state end, "FsShowStatusTag")
CreateToggle(GamePage, "Show Sleepers in Player ESP", Config.FsShowSleepers, function(state) Config.FsShowSleepers = state end, "FsShowSleepers")
CreateToggle(GamePage, "Clan/Team Check (Skip Allies)", Config.FsTeamCheck, function(state) Config.FsTeamCheck = state end, "FsTeamCheck")
CreateToggle(GamePage, "Combat: Skip Sleepers", Config.FsSkipSleepers, function(state) Config.FsSkipSleepers = state end, "FsSkipSleepers")
CreateToggle(GamePage, "Combat: Skip Downed/Wounded", Config.FsSkipDowned, function(state) Config.FsSkipDowned = state end, "FsSkipDowned")
CreateToggle(GamePage, "World ESP: Resource Nodes", Config.FsNodeEsp, function(state) Config.FsNodeEsp = state end, "FsNodeEsp")
CreateToggle(GamePage, "Nodes Filter: Sulfur/Metal Only", Config.FsNodesValuableOnly, function(state) Config.FsNodesValuableOnly = state end, "FsNodesValuableOnly")
CreateToggle(GamePage, "World ESP: Crates & Airdrops", Config.FsCrateEsp, function(state) Config.FsCrateEsp = state end, "FsCrateEsp")
CreateToggle(GamePage, "World ESP: Bags/Corpses/Sleepers", Config.FsBagEsp, function(state) Config.FsBagEsp = state end, "FsBagEsp")
CreateToggle(GamePage, "World ESP: Scientists & Animals", Config.FsNpcEsp, function(state) Config.FsNpcEsp = state end, "FsNpcEsp")
CreateToggle(GamePage, "World ESP: Bases (TC/Stash/Turret)", Config.FsBaseEsp, function(state) Config.FsBaseEsp = state end, "FsBaseEsp")
CreateNumberInput(GamePage, "Fallen World ESP Max Distance", Config.FsWorldMaxDist, 100, 200, 5000, function(val) Config.FsWorldMaxDist = val end, "FsWorldMaxDist")

CreateInfoBanner(GamePage, "--- F. FALLEN SURVIVAL: BALLISTICS & COMBAT ---", Color3.fromRGB(255, 225, 110))
CreateToggle(GamePage, "Fallen Ballistics (Aimbot+Silent)", Config.FsBallisticsEnabled, function(state) Config.FsBallisticsEnabled = state end, "FsBallisticsEnabled")
CreateSelector(GamePage, "Fallen Weapon Ballistic Class", { "Auto", "Rifle", "Sniper", "PistolSMG", "Bow" }, 1, function(val) Config.FsWeaponClass = val end, "FsWeaponClass")
CreateNumberInput(GamePage, "Fallen Rifle Speed [st/s Uncal]", Config.FsRifleSpeed, 50, 150, 5000, function(val) Config.FsRifleSpeed = val end, "FsRifleSpeed")
CreateNumberInput(GamePage, "Fallen Sniper Speed [st/s Uncal]", Config.FsSniperSpeed, 50, 200, 6000, function(val) Config.FsSniperSpeed = val end, "FsSniperSpeed")
CreateNumberInput(GamePage, "Fallen Pistol/SMG Speed [Uncal]", Config.FsPistolSmgSpeed, 50, 150, 4000, function(val) Config.FsPistolSmgSpeed = val end, "FsPistolSmgSpeed")
CreateNumberInput(GamePage, "Fallen Bow/Xbow Speed [Uncal]", Config.FsBowSpeed, 20, 50, 1500, function(val) Config.FsBowSpeed = val end, "FsBowSpeed")
CreateNumberInput(GamePage, "Fallen Bullet Gravity [Uncal]", Config.FsBulletGravity, 10, 0, 600, function(val) Config.FsBulletGravity = val end, "FsBulletGravity")
CreateNumberInput(GamePage, "Fallen Bullet Drop Scale (0-2.5)", Config.FsDropScale, 0.05, 0, 2.5, function(val) Config.FsDropScale = val end, "FsDropScale")
CreateToggle(GamePage, "Target Scientists/NPCs (PvE)", Config.FsTargetNpcs, function(state) Config.FsTargetNpcs = state end, "FsTargetNpcs")
CreateToggle(GamePage, "Pause Combat While Driving", Config.FsPauseWhileDriving, function(state) Config.FsPauseWhileDriving = state end, "FsPauseWhileDriving")

CreateActionButton(GamePage, "Run Live Build Inspector (F9 + Clipboard)", Color3.fromRGB(52, 92, 140), function()
	DetectedGameModuleCache = nil
	RefreshCachedGameStates()
	UpdateGameModuleBanner()
	local report = BuildLiveProbeReport()
	print(report)
	if Capabilities.SetClipboard then
		pcall(setclipboard, report)
		TwwBallisticsBanner.Text = "Probe dumped to F9 console + Clipboard!"
	else
		TwwBallisticsBanner.Text = "Probe dumped to F9 console (no clipboard)"
	end
	TwwBallisticsBanner.TextColor3 = Color3.fromRGB(90, 220, 140)
end)

-- MISC / ENTORNO
CreateKeybind(MiscPage, "Menu Hide/Show Key", Config.MenuKey, function(key) Config.MenuKey = key end, "MenuKey")
CreateToggle(MiscPage, "Anti Client-Kick Hook", Config.AntiClientKick, function(state) Config.AntiClientKick = state end, "AntiClientKick")

local NightVisionToggle = CreateToggle(MiscPage, "Night Vision (Daylight)", Config.NightVisionEnabled, function(state)
	Config.NightVisionEnabled = state
	ToggleNightVision(state)
end, "NightVisionEnabled")
CreateKeybind(MiscPage, "Night Vision Key", Config.NightVisionKey, function(key) Config.NightVisionKey = key end, "NightVisionKey")
CreateNumberInput(MiscPage, "Daylight Brightness", Config.NightVisionBrightness, 0.25, 1, 6, function(val)
	Config.NightVisionBrightness = val
	if Config.NightVisionEnabled then EnforceNightVision() end
end, "NightVisionBrightness")

local XRayToggle = CreateToggle(MiscPage, "X-Ray Wallhack", Config.XRayEnabled, function(state)
	Config.XRayEnabled = state
	ToggleXRay(state)
end, "XRayEnabled")
CreateKeybind(MiscPage, "X-Ray Toggle Key", Config.XRayKey, function(key) Config.XRayKey = key end, "XRayKey")
CreateSelector(MiscPage, "X-Ray Method", { "LocalMod", "Direct" }, 1, function(val)
	Config.XRayMethod = val
	if Config.XRayEnabled then RefreshXRayCachedParts() end
end, "XRayMethod")
CreateNumberInput(MiscPage, "X-Ray Transparency", Config.XRayOpacity, 0.05, 0.1, 0.95, function(val)
	Config.XRayOpacity = val
	if Config.XRayEnabled then RefreshXRayCachedParts() end
end, "XRayOpacity")

local NoclipToggle = CreateToggle(MiscPage, "Anti-Fall Noclip", Config.NoclipEnabled, function(state)
	Config.NoclipEnabled = state
	ManageNoclip(state)
end, "NoclipEnabled")
CreateKeybind(MiscPage, "Noclip Toggle Key", Config.NoclipKey, function(key) Config.NoclipKey = key end, "NoclipKey")
CreateKeybind(MiscPage, "Delete Object [Key+Click]", Config.DeleteKey, function(key) Config.DeleteKey = key end, "DeleteKey")
CreateKeybind(MiscPage, "Teleport [Key+Click]", Config.TeleportKey, function(key) Config.TeleportKey = key end, "TeleportKey")
CreateActionButton(MiscPage, "Restore Locally Deleted Objects", Color3.fromRGB(50, 80, 130), RestoreDeletedParts)

-- ============================================================================
-- 7B. SISTEMA DE PERFILES DE CONFIGURACIÓN (DISCO JSON + RESPALDO RAM + UI)
-- ============================================================================
local PROFILE_FOLDER = "UniversalTactical_Profiles"
local PROFILE_PREFIX = "UT_Profile_"
local AUTOLOAD_FILE = "_autoload.json"
local INDEX_FILE = "_index.json"
local PROFILE_SCHEMA_VERSION = 1

env.__UT_v7_ProfilesMemory = env.__UT_v7_ProfilesMemory or {
	profiles = {},
	autoload = nil,
}

local UseProfileFolder = false
if Capabilities.FileSystem and Capabilities.MakeFolder and Capabilities.IsFolder then
	local okExists, exists = pcall(isfolder, PROFILE_FOLDER)
	if okExists and exists then
		UseProfileFolder = true
	else
		local okMake = pcall(makefolder, PROFILE_FOLDER)
		if okMake then
			local okCheck, nowExists = pcall(isfolder, PROFILE_FOLDER)
			UseProfileFolder = (okCheck and nowExists) and true or false
		end
	end
end

local function SanitizeProfileName(raw)
	if type(raw) ~= "string" then return nil end
	local cleaned = raw:gsub("^%s+", ""):gsub("%s+$", "")
	cleaned = cleaned:gsub("[^%w%-%_ ]", "")
	cleaned = cleaned:gsub("%s+", "_")
	if #cleaned == 0 then return nil end
	if #cleaned > 32 then cleaned = cleaned:sub(1, 32) end
	local lower = cleaned:lower()
	if lower == "_autoload" or lower == "_index" then
		return nil
	end
	return cleaned
end

local function GetProfilePath(name)
	if UseProfileFolder then
		return PROFILE_FOLDER .. "/" .. name .. ".json"
	end
	return PROFILE_PREFIX .. name .. ".json"
end

local function GetMetaPath(filename)
	if UseProfileFolder then
		return PROFILE_FOLDER .. "/" .. filename
	end
	return PROFILE_PREFIX .. filename
end

local function SafeReadJson(path)
	if not Capabilities.FileSystem then return nil end
	local okExists, exists = pcall(isfile, path)
	if not okExists or not exists then return nil end
	local okRead, content = pcall(readfile, path)
	if not okRead or type(content) ~= "string" or #content == 0 then return nil end
	local okDec, decoded = pcall(function()
		return HttpService:JSONDecode(content)
	end)
	if okDec and type(decoded) == "table" then
		return decoded
	end
	return nil
end

local function SafeWriteJson(path, tbl)
	if not Capabilities.FileSystem then return false end
	local okEnc, encoded = pcall(function()
		return HttpService:JSONEncode(tbl)
	end)
	if not okEnc or type(encoded) ~= "string" then return false end
	local okWrite = pcall(writefile, path, encoded)
	return okWrite
end

local function SerializeEnum(enumVal)
	if typeof(enumVal) ~= "EnumItem" then
		return { __enum = "KeyCode", name = "Unknown" }
	end
	if enumVal.EnumType == Enum.KeyCode then
		return { __enum = "KeyCode", name = enumVal.Name }
	elseif enumVal.EnumType == Enum.UserInputType then
		return { __enum = "UserInputType", name = enumVal.Name }
	end
	return { __enum = "KeyCode", name = "Unknown" }
end

local function DeserializeEnum(raw, fallback)
	if type(raw) ~= "table" or type(raw.__enum) ~= "string" or type(raw.name) ~= "string" then
		return fallback
	end
	if raw.__enum ~= "KeyCode" and raw.__enum ~= "UserInputType" then
		return fallback
	end
	local ok, item = pcall(function()
		return Enum[raw.__enum][raw.name]
	end)
	if ok and typeof(item) == "EnumItem" then
		return item
	end
	return fallback
end

local function OptionAllowed(val, options)
	if not options then return true end
	for _, opt in ipairs(options) do
		if opt == val then return true end
	end
	return false
end

local function CaptureProfileData()
	local data = {
		__version = PROFILE_SCHEMA_VERSION,
		__placeId = game.PlaceId,
		settings = {},
	}
	for _, field in ipairs(ProfileSchema) do
		local v = Config[field.key]
		if field.kind == "enum" then
			data.settings[field.key] = SerializeEnum(v)
		else
			data.settings[field.key] = v
		end
	end
	return data
end

-- Instantánea inmutable de valores por defecto para el botón Reset
local DefaultProfileData = CaptureProfileData()

local function ReadManifestIndex()
	local manifest = SafeReadJson(GetMetaPath(INDEX_FILE))
	local names = {}
	if type(manifest) == "table" and type(manifest.names) == "table" then
		for _, n in ipairs(manifest.names) do
			local clean = SanitizeProfileName(n)
			if clean then names[clean] = true end
		end
	end
	return names
end

local function WriteManifestIndex(nameSet)
	if not Capabilities.FileSystem then return end
	local list = {}
	for n in pairs(nameSet) do
		table.insert(list, n)
	end
	table.sort(list)
	SafeWriteJson(GetMetaPath(INDEX_FILE), { names = list })
end

local function ListSavedProfiles()
	local found = {}

	-- 1) Perfiles en memoria de sesión
	for name in pairs(env.__UT_v7_ProfilesMemory.profiles) do
		found[name] = true
	end

	-- 2) Índice local (respaldo si el ejecutor no tiene listfiles)
	if Capabilities.FileSystem then
		for name in pairs(ReadManifestIndex()) do
			local okExists, exists = pcall(isfile, GetProfilePath(name))
			if okExists and exists then
				found[name] = true
			end
		end

		-- 3) Escaneo directo de carpeta si listfiles está disponible
		if UseProfileFolder and Capabilities.ListFiles then
			local okList, files = pcall(listfiles, PROFILE_FOLDER)
			if okList and type(files) == "table" then
				for _, fullPath in ipairs(files) do
					if type(fullPath) == "string" then
						local base = fullPath:match("([^/\\]+)$") or fullPath
						local stem = base:match("^(.+)%.[jJ][sS][oO][nN]$")
						if stem then
							local clean = SanitizeProfileName(stem)
							if clean then
								found[clean] = true
							end
						end
					end
				end
			end
		end
	end

	local sorted = {}
	for name in pairs(found) do
		table.insert(sorted, name)
	end
	table.sort(sorted, function(a, b) return a:lower() < b:lower() end)
	return sorted
end

local function GetAutoLoadProfileName()
	if Capabilities.FileSystem then
		local meta = SafeReadJson(GetMetaPath(AUTOLOAD_FILE))
		if type(meta) == "table" and type(meta.profile) == "string" then
			return SanitizeProfileName(meta.profile)
		end
	end
	return SanitizeProfileName(env.__UT_v7_ProfilesMemory.autoload)
end

local function SetAutoLoadProfileName(name)
	local clean = name and SanitizeProfileName(name) or nil
	env.__UT_v7_ProfilesMemory.autoload = clean
	if Capabilities.FileSystem then
		SafeWriteJson(GetMetaPath(AUTOLOAD_FILE), { profile = clean or "" })
	end
	return clean
end

local function ApplyProfileData(payload)
	if type(payload) ~= "table" then return false, "Formato de perfil inválido" end
	local settings = type(payload.settings) == "table" and payload.settings or payload

	CancelListeningKeybind()

	-- Guardar estado previo de subsistemas con efectos secundarios
	local prevNV = Config.NightVisionEnabled
	local prevXRay = Config.XRayEnabled
	local prevNoclip = Config.NoclipEnabled

	-- Limpiar estado transitorio de apuntado
	Config.CurrentAimTarget = nil
	Config.CurrentAimPlayer = nil
	Config.CurrentSilentPart = nil
	LastAimTargetPart = nil
	AimAccumX, AimAccumY = 0, 0

	for _, field in ipairs(ProfileSchema) do
		local rawVal = settings[field.key]
		if rawVal ~= nil then
			local validated = nil
			if field.kind == "boolean" then
				if type(rawVal) == "boolean" then
					validated = rawVal
				end
			elseif field.kind == "number" then
				if IsFiniteNumber(rawVal) then
					validated = math.clamp(rawVal, field.min or -1e6, field.max or 1e6)
				end
			elseif field.kind == "string" then
				if type(rawVal) == "string" and OptionAllowed(rawVal, field.options) then
					validated = rawVal
				end
			elseif field.kind == "enum" then
				validated = DeserializeEnum(rawVal, Config[field.key])
			end

			if validated ~= nil then
				Config[field.key] = validated
				local ctrl = UIControls[field.key]
				if ctrl and ctrl.SetValue then
					ctrl.SetValue(validated, false)
				end
			end
		end
	end

	-- Sincronizar estado derivado de SilentAim
	Config.SilentAimHolding = (Config.SilentAimKey == Enum.KeyCode.Unknown)
	if Config.SilentTargetPart == "Random" then
		RollSilentRandomPartName()
	end

	-- Aplicar efectos secundarios de entorno sin re-escaneos innecesarios
	if Config.NightVisionEnabled ~= prevNV then
		ToggleNightVision(Config.NightVisionEnabled)
	elseif Config.NightVisionEnabled then
		EnforceNightVision()
	end

	if Config.XRayEnabled ~= prevXRay then
		ToggleXRay(Config.XRayEnabled)
	elseif Config.XRayEnabled then
		RefreshXRayCachedParts()
	end

	if Config.NoclipEnabled ~= prevNoclip then
		ManageNoclip(Config.NoclipEnabled)
	end

	DetectedGameModuleCache = nil
	RefreshCachedGameStates()
	UpdateGameModuleBanner()

	return true, "OK"
end

local function SaveProfileByName(rawName)
	local name = SanitizeProfileName(rawName)
	if not name then
		return false, "Nombre inválido (usa letras/números/-/_)"
	end

	local snapshot = CaptureProfileData()
	env.__UT_v7_ProfilesMemory.profiles[name] = snapshot

	if Capabilities.FileSystem then
		local okWrite = SafeWriteJson(GetProfilePath(name), snapshot)
		if not okWrite then
			return false, "Error al escribir archivo en disco"
		end
		local idx = ReadManifestIndex()
		idx[name] = true
		WriteManifestIndex(idx)
		return true, "Guardado en disco: " .. name
	end

	return true, "Guardado en RAM (sesión): " .. name
end

local function LoadProfileByName(rawName)
	local name = SanitizeProfileName(rawName)
	if not name then
		return false, "Selecciona o escribe un nombre válido"
	end

	local payload = nil
	if Capabilities.FileSystem then
		payload = SafeReadJson(GetProfilePath(name))
	end
	if not payload then
		payload = env.__UT_v7_ProfilesMemory.profiles[name]
	end
	if not payload then
		return false, "Perfil no encontrado: " .. name
	end

	local ok, err = ApplyProfileData(payload)
	if not ok then
		return false, err
	end
	env.__UT_v7_ProfilesMemory.profiles[name] = payload
	return true, "Perfil cargado: " .. name
end

local function DeleteProfileByName(rawName)
	local name = SanitizeProfileName(rawName)
	if not name then
		return false, "Nombre de perfil inválido"
	end

	local existed = (env.__UT_v7_ProfilesMemory.profiles[name] ~= nil)
	env.__UT_v7_ProfilesMemory.profiles[name] = nil

	if Capabilities.FileSystem then
		local path = GetProfilePath(name)
		local okExists, exists = pcall(isfile, path)
		if okExists and exists then
			existed = true
			if Capabilities.DelFile then
				pcall(delfile, path)
			else
				-- Si el ejecutor no tiene delfile, invalidar el archivo y quitar del índice
				pcall(writefile, path, "")
			end
		end
		local idx = ReadManifestIndex()
		idx[name] = nil
		WriteManifestIndex(idx)
	end

	if GetAutoLoadProfileName() == name then
		SetAutoLoadProfileName(nil)
	end

	if not existed then
		return false, "No existe el perfil: " .. name
	end
	return true, "Perfil eliminado: " .. name
end

-- Construcción de la pestaña PROFILES
local StorageText = Capabilities.FileSystem
	and (UseProfileFolder and ("Storage: Disk (" .. PROFILE_FOLDER .. ")") or "Storage: Disk (Flat JSON)")
	or "Storage: RAM Only (No writefile/readfile)"
CreateInfoBanner(
	ProfilesPage,
	StorageText,
	Capabilities.FileSystem and Color3.fromRGB(90, 220, 140) or Color3.fromRGB(235, 185, 80)
)

local ProfileStatusLabel = CreateInfoBanner(
	ProfilesPage,
	"Estado: Listo | Auto-Load: " .. (GetAutoLoadProfileName() or "None"),
	Color3.fromRGB(165, 195, 255)
)

local function SetProfileStatus(msg, isError)
	ProfileStatusLabel.Text = msg
	ProfileStatusLabel.TextColor3 = isError and Color3.fromRGB(245, 95, 95) or Color3.fromRGB(120, 230, 155)
end

-- Input de nombre de perfil
local ProfileNameFrame = Instance.new("Frame", ProfilesPage)
ProfileNameFrame.BackgroundColor3 = Color3.fromRGB(28, 28, 34)
ProfileNameFrame.Size = UDim2.new(1, -4, 0, 34)
Instance.new("UICorner", ProfileNameFrame).CornerRadius = UDim.new(0, 6)

local ProfileNameLbl = Instance.new("TextLabel", ProfileNameFrame)
ProfileNameLbl.BackgroundTransparency = 1
ProfileNameLbl.Position = UDim2.new(0, 10, 0, 0)
ProfileNameLbl.Size = UDim2.new(0.32, 0, 1, 0)
ProfileNameLbl.Font = Enum.Font.GothamSemibold
ProfileNameLbl.Text = "Profile Name"
ProfileNameLbl.TextColor3 = Color3.fromRGB(220, 220, 230)
ProfileNameLbl.TextSize = 11
ProfileNameLbl.TextXAlignment = Enum.TextXAlignment.Left

local ProfileNameBox = Instance.new("TextBox", ProfileNameFrame)
ProfileNameBox.BackgroundColor3 = Color3.fromRGB(18, 18, 22)
ProfileNameBox.Position = UDim2.new(0.34, 0, 0.5, -11)
ProfileNameBox.Size = UDim2.new(0.66, -10, 0, 22)
ProfileNameBox.Font = Enum.Font.GothamBold
ProfileNameBox.PlaceholderText = "ej. AR2_Legit"
ProfileNameBox.Text = "default"
ProfileNameBox.TextColor3 = Color3.fromRGB(255, 255, 255)
ProfileNameBox.TextSize = 11
ProfileNameBox.ClearTextOnFocus = false
Instance.new("UICorner", ProfileNameBox).CornerRadius = UDim.new(0, 4)

local SelectedProfileName = "default"

CreateActionButton(ProfilesPage, "Use Current Game ID (Place_" .. tostring(game.PlaceId) .. ")", Color3.fromRGB(48, 60, 92), function()
	local gameName = "Place_" .. tostring(game.PlaceId)
	ProfileNameBox.Text = gameName
	SelectedProfileName = gameName
	SetProfileStatus("Nombre fijado: " .. gameName, false)
end)

-- Fila doble Save / Load
local SaveLoadRow = Instance.new("Frame", ProfilesPage)
SaveLoadRow.BackgroundTransparency = 1
SaveLoadRow.Size = UDim2.new(1, -4, 0, 30)

local SaveProfileBtn = Instance.new("TextButton", SaveLoadRow)
SaveProfileBtn.BackgroundColor3 = Color3.fromRGB(46, 139, 87)
SaveProfileBtn.Position = UDim2.new(0, 0, 0, 0)
SaveProfileBtn.Size = UDim2.new(0.49, 0, 1, 0)
SaveProfileBtn.Font = Enum.Font.GothamBold
SaveProfileBtn.Text = "Save / Overwrite"
SaveProfileBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
SaveProfileBtn.TextSize = 11
Instance.new("UICorner", SaveProfileBtn).CornerRadius = UDim.new(0, 6)

local LoadProfileBtn = Instance.new("TextButton", SaveLoadRow)
LoadProfileBtn.BackgroundColor3 = Color3.fromRGB(65, 105, 225)
LoadProfileBtn.Position = UDim2.new(0.51, 0, 0, 0)
LoadProfileBtn.Size = UDim2.new(0.49, 0, 1, 0)
LoadProfileBtn.Font = Enum.Font.GothamBold
LoadProfileBtn.Text = "Load Profile"
LoadProfileBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
LoadProfileBtn.TextSize = 11
Instance.new("UICorner", LoadProfileBtn).CornerRadius = UDim.new(0, 6)

-- Fila doble Auto-Load / Delete
local AutoDelRow = Instance.new("Frame", ProfilesPage)
AutoDelRow.BackgroundTransparency = 1
AutoDelRow.Size = UDim2.new(1, -4, 0, 30)

local AutoLoadBtn = Instance.new("TextButton", AutoDelRow)
AutoLoadBtn.BackgroundColor3 = Color3.fromRGB(115, 85, 175)
AutoLoadBtn.Position = UDim2.new(0, 0, 0, 0)
AutoLoadBtn.Size = UDim2.new(0.49, 0, 1, 0)
AutoLoadBtn.Font = Enum.Font.GothamBold
AutoLoadBtn.Text = "Set Auto-Load"
AutoLoadBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
AutoLoadBtn.TextSize = 11
Instance.new("UICorner", AutoLoadBtn).CornerRadius = UDim.new(0, 6)

local DeleteProfileBtn = Instance.new("TextButton", AutoDelRow)
DeleteProfileBtn.BackgroundColor3 = Color3.fromRGB(155, 52, 52)
DeleteProfileBtn.Position = UDim2.new(0.51, 0, 0, 0)
DeleteProfileBtn.Size = UDim2.new(0.49, 0, 1, 0)
DeleteProfileBtn.Font = Enum.Font.GothamBold
DeleteProfileBtn.Text = "Delete Profile"
DeleteProfileBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
DeleteProfileBtn.TextSize = 11
Instance.new("UICorner", DeleteProfileBtn).CornerRadius = UDim.new(0, 6)

-- Fila doble Clear Auto-Load / Reset Defaults
local UtilityRow = Instance.new("Frame", ProfilesPage)
UtilityRow.BackgroundTransparency = 1
UtilityRow.Size = UDim2.new(1, -4, 0, 30)

local ClearAutoBtn = Instance.new("TextButton", UtilityRow)
ClearAutoBtn.BackgroundColor3 = Color3.fromRGB(60, 60, 72)
ClearAutoBtn.Position = UDim2.new(0, 0, 0, 0)
ClearAutoBtn.Size = UDim2.new(0.49, 0, 1, 0)
ClearAutoBtn.Font = Enum.Font.GothamBold
ClearAutoBtn.Text = "Clear Auto-Load"
ClearAutoBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
ClearAutoBtn.TextSize = 11
Instance.new("UICorner", ClearAutoBtn).CornerRadius = UDim.new(0, 6)

local ResetDefaultsBtn = Instance.new("TextButton", UtilityRow)
ResetDefaultsBtn.BackgroundColor3 = Color3.fromRGB(130, 88, 36)
ResetDefaultsBtn.Position = UDim2.new(0.51, 0, 0, 0)
ResetDefaultsBtn.Size = UDim2.new(0.49, 0, 1, 0)
ResetDefaultsBtn.Font = Enum.Font.GothamBold
ResetDefaultsBtn.Text = "Reset Defaults"
ResetDefaultsBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
ResetDefaultsBtn.TextSize = 11
Instance.new("UICorner", ResetDefaultsBtn).CornerRadius = UDim.new(0, 6)

-- Contenedor dinámico de perfiles guardados
local SavedListHeader = CreateInfoBanner(ProfilesPage, "Saved Profiles (Click to Select):", Color3.fromRGB(200, 205, 220))

local ProfileListContainer = Instance.new("Frame", ProfilesPage)
ProfileListContainer.BackgroundTransparency = 1
ProfileListContainer.Size = UDim2.new(1, -4, 0, 0)
ProfileListContainer.AutomaticSize = Enum.AutomaticSize.Y

local ProfileListLayout = Instance.new("UIListLayout", ProfileListContainer)
ProfileListLayout.SortOrder = Enum.SortOrder.LayoutOrder
ProfileListLayout.Padding = UDim.new(0, 5)

local function RebuildProfileListUI()
	for _, child in ipairs(ProfileListContainer:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end

	local profiles = ListSavedProfiles()
	local autoName = GetAutoLoadProfileName()
	SavedListHeader.Text = string.format("Saved Profiles (%d) | Auto: %s", #profiles, autoName or "None")

	if #profiles == 0 then
		local emptyLbl = Instance.new("TextLabel", ProfileListContainer)
		emptyLbl.BackgroundColor3 = Color3.fromRGB(24, 24, 30)
		emptyLbl.Size = UDim2.new(1, 0, 0, 28)
		emptyLbl.Font = Enum.Font.GothamSemibold
		emptyLbl.Text = "No hay perfiles guardados aún"
		emptyLbl.TextColor3 = Color3.fromRGB(140, 145, 160)
		emptyLbl.TextSize = 11
		Instance.new("UICorner", emptyLbl).CornerRadius = UDim.new(0, 5)
		return
	end

	for _, name in ipairs(profiles) do
		local isSelected = (name == SelectedProfileName)
		local isAuto = (name == autoName)

		local rowBtn = Instance.new("TextButton", ProfileListContainer)
		rowBtn.BackgroundColor3 = isSelected and Color3.fromRGB(58, 92, 195) or Color3.fromRGB(32, 32, 40)
		rowBtn.Size = UDim2.new(1, 0, 0, 28)
		rowBtn.Font = Enum.Font.GothamBold
		rowBtn.Text = isAuto and (name .. "  [AUTO]") or name
		rowBtn.TextColor3 = isAuto and Color3.fromRGB(255, 220, 110) or Color3.fromRGB(235, 235, 245)
		rowBtn.TextSize = 11
		Instance.new("UICorner", rowBtn).CornerRadius = UDim.new(0, 5)

		rowBtn.MouseButton1Click:Connect(function()
			SelectedProfileName = name
			ProfileNameBox.Text = name
			RebuildProfileListUI()
			SetProfileStatus("Seleccionado: " .. name, false)
		end)
	end
end

SaveProfileBtn.MouseButton1Click:Connect(function()
	local ok, msg = SaveProfileByName(ProfileNameBox.Text)
	if ok then
		SelectedProfileName = SanitizeProfileName(ProfileNameBox.Text) or SelectedProfileName
		ProfileNameBox.Text = SelectedProfileName
	end
	RebuildProfileListUI()
	SetProfileStatus(msg, not ok)
end)

LoadProfileBtn.MouseButton1Click:Connect(function()
	local targetName = ProfileNameBox.Text
	if targetName == "" then targetName = SelectedProfileName end
	local ok, msg = LoadProfileByName(targetName)
	if ok then
		SelectedProfileName = SanitizeProfileName(targetName) or SelectedProfileName
		ProfileNameBox.Text = SelectedProfileName
	end
	RebuildProfileListUI()
	SetProfileStatus(msg, not ok)
end)

AutoLoadBtn.MouseButton1Click:Connect(function()
	local clean = SanitizeProfileName(ProfileNameBox.Text)
	if not clean then
		SetProfileStatus("Escribe o selecciona un perfil válido", true)
		return
	end
	-- Si todavía no existe guardado, guardarlo primero para evitar auto-load roto
	local exists = false
	for _, n in ipairs(ListSavedProfiles()) do
		if n == clean then exists = true; break end
	end
	if not exists then
		local okSave, saveMsg = SaveProfileByName(clean)
		if not okSave then
			SetProfileStatus(saveMsg, true)
			return
		end
	end
	SetAutoLoadProfileName(clean)
	SelectedProfileName = clean
	RebuildProfileListUI()
	SetProfileStatus("Auto-Load fijado: " .. clean, false)
end)

DeleteProfileBtn.MouseButton1Click:Connect(function()
	local targetName = ProfileNameBox.Text
	if targetName == "" then targetName = SelectedProfileName end
	local ok, msg = DeleteProfileByName(targetName)
	RebuildProfileListUI()
	SetProfileStatus(msg, not ok)
end)

ClearAutoBtn.MouseButton1Click:Connect(function()
	SetAutoLoadProfileName(nil)
	RebuildProfileListUI()
	SetProfileStatus("Auto-Load desactivado", false)
end)

ResetDefaultsBtn.MouseButton1Click:Connect(function()
	ApplyProfileData(DefaultProfileData)
	SetProfileStatus("Configuración restaurada a valores por defecto", false)
end)

CreateActionButton(ProfilesPage, "Refresh Saved Profiles List", Color3.fromRGB(48, 48, 62), function()
	RebuildProfileListUI()
	SetProfileStatus("Lista de perfiles actualizada", false)
end)

RebuildProfileListUI()

-- ============================================================================
-- 8. MOTOR DE ESP, CHAMS POOL (MAX 28), FOV RINGS Y TARGET DOT
-- ============================================================================
local HighlightFolder = Instance.new("Folder")
HighlightFolder.Name = GetRandomTag()
HighlightFolder.Parent = ScreenGui

local ESP_Objects = {}
local MAX_ACTIVE_HIGHLIGHTS = 28

local function NewDrawing(kind)
	if not Capabilities.Drawing then return nil end
	local ok, obj = pcall(Drawing.new, kind)
	return ok and obj or nil
end

local function SafeRemoveDrawing(obj)
	if obj then
		pcall(function()
			obj.Visible = false
			obj:Remove()
		end)
	end
end

local function CreateESP(player)
	if IsLocalPlayer(player) or ESP_Objects[player] then return end

	local hl = Instance.new("Highlight")
	hl.Name = GetRandomTag()
	hl.FillColor = Color3.fromRGB(255, 0, 100)
	hl.OutlineColor = Color3.fromRGB(255, 255, 255)
	hl.FillTransparency = 1 - Config.ChamsOpacity
	hl.OutlineTransparency = 1 - Config.ChamsOutlineOpacity
	hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	hl.Enabled = false
	hl.Adornee = nil
	hl.Parent = HighlightFolder

	local objects = {
		Highlight = hl,
		Name = NewDrawing("Text"),
		HealthText = NewDrawing("Text"),
		Distance = NewDrawing("Text"),
		Weapon = NewDrawing("Text"),
		HealthBarBG = NewDrawing("Line"),
		HealthBar = NewDrawing("Line"),
		Tracer = NewDrawing("Line"),
		Corners = {},
	}

	if objects.Name then
		objects.Name.Center = true; objects.Name.Outline = true
		objects.Name.Color = Color3.fromRGB(255, 255, 255); objects.Name.Font = 2; objects.Name.Visible = false
	end
	if objects.HealthText then
		objects.HealthText.Center = true; objects.HealthText.Outline = true
		objects.HealthText.Font = 2; objects.HealthText.Visible = false
	end
	if objects.Distance then
		objects.Distance.Center = true; objects.Distance.Outline = true
		objects.Distance.Color = Color3.fromRGB(150, 255, 150); objects.Distance.Font = 2; objects.Distance.Visible = false
	end
	if objects.Weapon then
		objects.Weapon.Center = true; objects.Weapon.Outline = true
		objects.Weapon.Color = GameBuildConfig.DaHood.Colors.Weapon; objects.Weapon.Font = 2; objects.Weapon.Visible = false
	end
	if objects.HealthBarBG then
		objects.HealthBarBG.Color = Color3.fromRGB(18, 18, 18); objects.HealthBarBG.Visible = false
	end
	if objects.HealthBar then
		objects.HealthBar.Visible = false
	end
	if objects.Tracer then
		objects.Tracer.Thickness = 1; objects.Tracer.Color = Color3.fromRGB(65, 105, 225); objects.Tracer.Visible = false
	end

	if Capabilities.Drawing then
		for _ = 1, 8 do
			local line = NewDrawing("Line")
			if line then
				line.Color = Color3.fromRGB(0, 255, 150)
				line.Thickness = Config.CornerThickness
				line.Visible = false
				table.insert(objects.Corners, line)
			end
		end
	end

	ESP_Objects[player] = objects
end

local function HideESPObject(obj)
	if obj.Highlight then
		obj.Highlight.Enabled = false
		if obj.Highlight.Adornee ~= nil then
			obj.Highlight.Adornee = nil
		end
	end
	if obj.Name then obj.Name.Visible = false end
	if obj.HealthText then obj.HealthText.Visible = false end
	if obj.Distance then obj.Distance.Visible = false end
	if obj.Weapon then obj.Weapon.Visible = false end
	if obj.HealthBarBG then obj.HealthBarBG.Visible = false end
	if obj.HealthBar then obj.HealthBar.Visible = false end
	if obj.Tracer then obj.Tracer.Visible = false end
	for _, line in ipairs(obj.Corners) do
		line.Visible = false
	end
end

local function RemoveESP(player)
	local obj = ESP_Objects[player]
	if not obj then return end
	if obj.Highlight then
		pcall(function()
			obj.Highlight.Adornee = nil
			obj.Highlight:Destroy()
		end)
	end
	SafeRemoveDrawing(obj.Name)
	SafeRemoveDrawing(obj.HealthText)
	SafeRemoveDrawing(obj.Distance)
	SafeRemoveDrawing(obj.Weapon)
	SafeRemoveDrawing(obj.HealthBarBG)
	SafeRemoveDrawing(obj.HealthBar)
	SafeRemoveDrawing(obj.Tracer)
	for _, line in ipairs(obj.Corners) do
		SafeRemoveDrawing(line)
	end
	ESP_Objects[player] = nil
end

TrackConnection(Players.PlayerAdded:Connect(CreateESP))
TrackConnection(Players.PlayerRemoving:Connect(RemoveESP))
for _, player in ipairs(Players:GetPlayers()) do
	CreateESP(player)
end

local FOVring = NewDrawing("Circle")
if FOVring then
	FOVring.Visible = false; FOVring.Thickness = 1.5
	FOVring.Color = Color3.fromRGB(65, 105, 225); FOVring.Filled = false; FOVring.NumSides = 64
end

local SilentFOVring = NewDrawing("Circle")
if SilentFOVring then
	SilentFOVring.Visible = false; SilentFOVring.Thickness = 1.5
	SilentFOVring.Color = Color3.fromRGB(0, 255, 180); SilentFOVring.Filled = false; SilentFOVring.NumSides = 64
end

local SilentTargetDot = NewDrawing("Circle")
if SilentTargetDot then
	SilentTargetDot.Visible = false; SilentTargetDot.Radius = 4
	SilentTargetDot.Color = Color3.fromRGB(0, 255, 180); SilentTargetDot.Filled = true; SilentTargetDot.NumSides = 16
end

local ALLY_COLOR = Color3.fromRGB(65, 255, 110)
local ENEMY_COLOR = Color3.fromRGB(255, 65, 65)
local NEUTRAL_NAME_COLOR = Color3.fromRGB(255, 255, 255)

local function UpdateESP()
	if not Cam then return end
	local camPos = Cam.CFrame.Position
	local viewportSize = Cam.ViewportSize
	local activeCandidates = {}
	local twwMode = IsTwwActive()
	local erlcMode = IsErlcActive()
	local mm2Mode = IsMm2Active()
	local dhMode = IsDaHoodActive()
	local ar2Mode = IsAr2Active()
	local fsMode = IsFsActive()

	for player, obj in pairs(ESP_Objects) do
		local char = ResolvePlayerCharacter(player)
		local root = GetRootPart(char)
		local hp, maxHp = GetCharacterHealth(char)

		if not Config.EspEnabled or not char or not root or hp <= 0 then
			HideESPObject(obj)
			continue
		end

		local erlcRoleInfo = (erlcMode and Config.ErlcRoleEsp) and ClassifyErlcRole(player, char) or nil
		local dhInfo = (dhMode and Config.DhEspEnabled) and ClassifyDaHoodState(player, char) or nil
		local ar2Info = (ar2Mode and Config.Ar2EspEnabled) and ClassifyAr2Player(player, char) or nil
		local fsInfo = (fsMode and Config.FsEspEnabled) and ClassifyFsPlayer(player, char) or nil

		local isAlly = IsTeammate(player)
		if erlcRoleInfo and CachedErlcState.LocalInfo then
			isAlly = AreErlcAllies(CachedErlcState.LocalInfo, erlcRoleInfo)
		elseif dhInfo then
			isAlly = dhInfo.IsCrew
		elseif ar2Info then
			isAlly = ar2Info.IsSquad
		elseif fsInfo then
			isAlly = fsInfo.IsTeam
		end
		if Config.EspHideAllies and isAlly then
			HideESPObject(obj)
			continue
		end

		local factionInfo = (twwMode and Config.TwwFactionEsp) and ClassifyTwwFaction(player, char) or nil
		if factionInfo and not ShouldAllowTwwFactionESP(factionInfo) then
			HideESPObject(obj)
			continue
		end

		if erlcRoleInfo and not ShouldAllowErlcRoleESP(erlcRoleInfo) then
			HideESPObject(obj)
			continue
		end

		if fsInfo and not ShouldAllowFsPlayerESP(fsInfo) then
			HideESPObject(obj)
			continue
		end

		local mm2RoleInfo = (mm2Mode and Config.Mm2RoleEsp) and ClassifyMm2Role(player, char) or nil
		if mm2RoleInfo and not ShouldAllowMm2RoleESP(mm2RoleInfo) then
			HideESPObject(obj)
			continue
		end

		local dist = (camPos - root.Position).Magnitude
		if not IsFiniteNumber(dist) or dist > Config.MaxDistance then
			HideESPObject(obj)
			continue
		end

		table.insert(activeCandidates, {
			player = player,
			obj = obj,
			char = char,
			root = root,
			hp = hp,
			maxHp = maxHp,
			dist = dist,
			isAlly = isAlly,
			factionInfo = factionInfo,
			erlcRoleInfo = erlcRoleInfo,
			mm2RoleInfo = mm2RoleInfo,
			dhInfo = dhInfo,
			ar2Info = ar2Info,
			fsInfo = fsInfo,
		})
	end

	if Config.ChamsEnabled and #activeCandidates > MAX_ACTIVE_HIGHLIGHTS then
		table.sort(activeCandidates, function(a, b) return a.dist < b.dist end)
	end

	local usedHighlights = 0
	local fillTrans = math.clamp(1 - Config.ChamsOpacity, 0, 1)
	local outTrans = math.clamp(1 - Config.ChamsOutlineOpacity, 0, 1)

	for _, entry in ipairs(activeCandidates) do
		local player, obj, char, root, hp, maxHp, dist, isAlly, factionInfo, erlcRoleInfo, mm2RoleInfo, dhInfo, ar2Info, fsInfo =
			entry.player, entry.obj, entry.char, entry.root, entry.hp, entry.maxHp, entry.dist, entry.isAlly, entry.factionInfo, entry.erlcRoleInfo, entry.mm2RoleInfo, entry.dhInfo, entry.ar2Info, entry.fsInfo
		local roleColorOverride = (mm2RoleInfo and mm2RoleInfo.Color)
			or (fsInfo and fsInfo.Color)
			or (ar2Info and ar2Info.Color)
			or (dhInfo and dhInfo.Color)
			or (erlcRoleInfo and erlcRoleInfo.Color)
			or (factionInfo and factionInfo.Color)
			or nil

		-- Chams (libera Adornee cuando está oculto para no agotar el límite de 31 Highlights del motor)
		if Config.ChamsEnabled and usedHighlights < MAX_ACTIVE_HIGHLIGHTS then
			if obj.Highlight.Adornee ~= char then
				obj.Highlight.Adornee = char
			end
			obj.Highlight.FillColor = roleColorOverride or Color3.fromRGB(255, 0, 100)
			obj.Highlight.FillTransparency = fillTrans
			obj.Highlight.OutlineTransparency = outTrans
			obj.Highlight.Enabled = true
			usedHighlights += 1
		else
			obj.Highlight.Enabled = false
			if obj.Highlight.Adornee ~= nil then
				obj.Highlight.Adornee = nil
			end
		end

		local rootScreen, onScreen = Cam:WorldToViewportPoint(root.Position)
		if not onScreen or rootScreen.Z <= 0.1 then
			if obj.Name then obj.Name.Visible = false end
			if obj.HealthText then obj.HealthText.Visible = false end
			if obj.Distance then obj.Distance.Visible = false end
			if obj.Weapon then obj.Weapon.Visible = false end
			if obj.HealthBarBG then obj.HealthBarBG.Visible = false end
			if obj.HealthBar then obj.HealthBar.Visible = false end
			if obj.Tracer then obj.Tracer.Visible = false end
			for _, line in ipairs(obj.Corners) do line.Visible = false end
			continue
		end

		local hum = char:FindFirstChildOfClass("Humanoid")
		local head = char:FindFirstChild("Head")
		local topWorld = head and (head.Position + Vector3.new(0, 0.75, 0)) or (root.Position + Vector3.new(0, 2.7, 0))
		local hipOffset = ((hum and hum.HipHeight > 0) and hum.HipHeight or 2.0) + (root.Size.Y * 0.5) + 0.35
		local botWorld = root.Position - Vector3.new(0, hipOffset, 0)

		local topScreen = Cam:WorldToViewportPoint(topWorld)
		local botScreen = Cam:WorldToViewportPoint(botWorld)

		local height, y
		if topScreen.Z > 0.1 and botScreen.Z > 0.1 then
			local rawHeight = math.abs(botScreen.Y - topScreen.Y)
			height = math.clamp(rawHeight, 12, viewportSize.Y * 0.85)
			y = math.min(topScreen.Y, botScreen.Y)
		else
			-- Respaldo cuando cabeza o pies cruzan detrás del plano de cámara a corta distancia
			height = math.clamp((viewportSize.Y * 4.5) / math.max(rootScreen.Z, 1), 12, viewportSize.Y * 0.85)
			y = rootScreen.Y - (height * 0.5)
		end

		local width = height * 0.60
		local x = rootScreen.X - (width * 0.5)

		-- 2D Corner Box
		if Config.CornerEnabled and #obj.Corners == 8 then
			local len = math.min(width, height) / 3.5
			local t = Config.CornerThickness
			obj.Corners[1].From = Vector2.new(x, y); obj.Corners[1].To = Vector2.new(x + len, y)
			obj.Corners[2].From = Vector2.new(x, y); obj.Corners[2].To = Vector2.new(x, y + len)
			obj.Corners[3].From = Vector2.new(x + width, y); obj.Corners[3].To = Vector2.new(x + width - len, y)
			obj.Corners[4].From = Vector2.new(x + width, y); obj.Corners[4].To = Vector2.new(x + width, y + len)
			obj.Corners[5].From = Vector2.new(x, y + height); obj.Corners[5].To = Vector2.new(x + len, y + height)
			obj.Corners[6].From = Vector2.new(x, y + height); obj.Corners[6].To = Vector2.new(x, y + height - len)
			obj.Corners[7].From = Vector2.new(x + width, y + height); obj.Corners[7].To = Vector2.new(x + width - len, y + height)
			obj.Corners[8].From = Vector2.new(x + width, y + height); obj.Corners[8].To = Vector2.new(x + width, y + height - len)
			local boxColor = roleColorOverride or Color3.fromRGB(0, 255, 150)
			for _, line in ipairs(obj.Corners) do
				line.Color = boxColor
				line.Thickness = t
				line.Visible = true
			end
		else
			for _, line in ipairs(obj.Corners) do line.Visible = false end
		end

		-- Barra de Vida
		local hpPct = math.clamp(hp / (maxHp > 0 and maxHp or 100), 0, 1)
		local hpColor = Color3.fromRGB(math.floor(255 * (1 - hpPct)), math.floor(255 * hpPct), 0)

		if Config.HealthBarEnabled and obj.HealthBar and obj.HealthBarBG then
			local barThickness = Config.HealthBarSize
			local bgThickness = barThickness + 2
			local barX = x - (bgThickness * 0.5) - 4

			obj.HealthBarBG.Thickness = bgThickness
			obj.HealthBarBG.From = Vector2.new(barX, y - 1)
			obj.HealthBarBG.To = Vector2.new(barX, y + height + 1)
			obj.HealthBarBG.Visible = true

			obj.HealthBar.Thickness = barThickness
			obj.HealthBar.From = Vector2.new(barX, y + height)
			obj.HealthBar.To = Vector2.new(barX, y + height - (height * hpPct))
			obj.HealthBar.Color = hpColor
			obj.HealthBar.Visible = true
		else
			if obj.HealthBarBG then obj.HealthBarBG.Visible = false end
			if obj.HealthBar then obj.HealthBar.Visible = false end
		end

		-- Nombre sobre la cabeza (Rol en MM2/ER:LC, Facción en TWW, o Verde aliado / Rojo enemigo en Universal)
		if Config.NameEnabled and obj.Name then
			local baseName = (player.DisplayName and player.DisplayName ~= "" and player.DisplayName) or player.Name
			if mm2RoleInfo then
				local prefix = (Config.Mm2ShowRoleTag and mm2RoleInfo.Tag ~= "") and ("[" .. mm2RoleInfo.Tag .. "] ") or ""
				obj.Name.Text = prefix .. baseName
				obj.Name.Color = mm2RoleInfo.Color
			elseif fsInfo then
				local tags = {}
				if Config.FsShowStatusTag then
					if fsInfo.IsTeam then table.insert(tags, "TEAM") end
					if fsInfo.IsSleeper then table.insert(tags, "SLEEP") end
					if fsInfo.IsDowned then table.insert(tags, "DOWNED") end
				end
				local suffix = (#tags > 0) and (" [" .. table.concat(tags, "|") .. "]") or ""
				obj.Name.Text = baseName .. suffix
				obj.Name.Color = fsInfo.Color
			elseif ar2Info then
				local prefix = (Config.Ar2ShowSquadTag and ar2Info.Tag ~= "") and ("[" .. ar2Info.Tag .. "] ") or ""
				obj.Name.Text = prefix .. baseName
				obj.Name.Color = ar2Info.Color
			elseif dhInfo then
				local tags = {}
				if Config.DhShowStatusTag then
					if dhInfo.IsLocked then table.insert(tags, "LOCKED") end
					if dhInfo.IsKnocked then table.insert(tags, "KO") end
					if dhInfo.IsGrabbed then table.insert(tags, "GRAB") end
					if dhInfo.IsAnomalous then table.insert(tags, "AA") end
				end
				local suffix = (#tags > 0) and (" [" .. table.concat(tags, "|") .. "]") or ""
				obj.Name.Text = baseName .. suffix
				obj.Name.Color = dhInfo.Color
			elseif erlcRoleInfo then
				local prefix = (Config.ErlcShowRoleTag and erlcRoleInfo.Tag ~= "") and ("[" .. erlcRoleInfo.Tag .. "] ") or ""
				local statusParts = {}
				if Config.ErlcShowStatusTag then
					if erlcRoleInfo.IsCuffed then
						table.insert(statusParts, "CUFFED")
					elseif erlcRoleInfo.IsDowned then
						table.insert(statusParts, "DOWNED")
					elseif erlcRoleInfo.IsArmed then
						table.insert(statusParts, "ARMED")
					end
					if erlcRoleInfo.IsWanted and erlcRoleInfo.WantedLevel > 1 then
						table.insert(statusParts, "W" .. tostring(math.floor(erlcRoleInfo.WantedLevel)))
					end
				end
				local suffix = (#statusParts > 0) and (" [" .. table.concat(statusParts, "|") .. "]") or ""
				obj.Name.Text = prefix .. baseName .. suffix
				obj.Name.Color = erlcRoleInfo.Color
			elseif factionInfo then
				local prefix = (Config.TwwShowFactionTag and factionInfo.Tag ~= "") and ("[" .. factionInfo.Tag .. "] ") or ""
				local suffix = (Config.TwwShowBounty and factionInfo.Bounty > 0) and string.format(" [$%d]", math.floor(factionInfo.Bounty + 0.5)) or ""
				obj.Name.Text = prefix .. baseName .. suffix
				obj.Name.Color = factionInfo.Color
			else
				obj.Name.Text = baseName
				obj.Name.Color = Config.NameTeamColor and (isAlly and ALLY_COLOR or ENEMY_COLOR) or NEUTRAL_NAME_COLOR
			end
			obj.Name.Size = Config.NameSize
			local nameX = (head and topScreen.Z > 0.1) and topScreen.X or rootScreen.X
			obj.Name.Position = Vector2.new(nameX, y - Config.NameSize - 4)
			obj.Name.Visible = true
		elseif obj.Name then
			obj.Name.Visible = false
		end

		-- Texto de Vida
		local bottomCursorY = y + height + 3
		if Config.HealthTextEnabled and obj.HealthText then
			obj.HealthText.Text = string.format("[%d HP]", math.floor(hp + 0.5))
			obj.HealthText.Size = Config.HealthTextSize
			obj.HealthText.Color = hpColor
			obj.HealthText.Position = Vector2.new(rootScreen.X, bottomCursorY)
			obj.HealthText.Visible = true
			bottomCursorY += Config.HealthTextSize + 2
		elseif obj.HealthText then
			obj.HealthText.Visible = false
		end

		-- Distancia
		if Config.DistanceEnabled and obj.Distance then
			obj.Distance.Text = string.format("%d m", math.floor(dist * 0.28))
			obj.Distance.Size = Config.DistanceSize
			obj.Distance.Position = Vector2.new(rootScreen.X, bottomCursorY)
			obj.Distance.Visible = true
			bottomCursorY += Config.DistanceSize + 2
		elseif obj.Distance then
			obj.Distance.Visible = false
		end

		-- Arma equipada (Da Hood / AR2 ESP)
		if dhInfo and Config.DhShowWeapon and obj.Weapon then
			local wLabel = (dhInfo.WeaponName ~= "None") and ("[" .. dhInfo.WeaponName .. "]") or "[Fists]"
			obj.Weapon.Text = wLabel
			obj.Weapon.Size = Config.DistanceSize
			obj.Weapon.Color = (dhInfo.IsKnocked or dhInfo.IsGrabbed) and GameBuildConfig.DaHood.Colors.Knocked or GameBuildConfig.DaHood.Colors.Weapon
			obj.Weapon.Position = Vector2.new(rootScreen.X, bottomCursorY)
			obj.Weapon.Visible = true
		elseif ar2Info and Config.Ar2ShowWeapon and obj.Weapon then
			if ar2Info.WeaponName ~= "None" then
				obj.Weapon.Text = "[" .. ar2Info.WeaponName .. "]"
				obj.Weapon.Size = Config.DistanceSize
				obj.Weapon.Color = GameBuildConfig.ApocalypseRising2.Colors.Weapon
				obj.Weapon.Position = Vector2.new(rootScreen.X, bottomCursorY)
				obj.Weapon.Visible = true
			else
				obj.Weapon.Visible = false
			end
		elseif fsInfo and Config.FsShowWeapon and obj.Weapon then
			if fsInfo.WeaponName ~= "None" then
				obj.Weapon.Text = "[" .. fsInfo.WeaponName .. "]"
				obj.Weapon.Size = Config.DistanceSize
				obj.Weapon.Color = (fsInfo.IsSleeper or fsInfo.IsDowned) and fsInfo.Color or GameBuildConfig.FallenSurvival.Colors.Weapon
				obj.Weapon.Position = Vector2.new(rootScreen.X, bottomCursorY)
				obj.Weapon.Visible = true
			else
				obj.Weapon.Visible = false
			end
		elseif obj.Weapon then
			obj.Weapon.Visible = false
		end

		-- Tracers
		if Config.TracersEnabled and obj.Tracer then
			local originY = viewportSize.Y
			if Config.TracerOrigin == "Center" then
				originY = viewportSize.Y * 0.5
			elseif Config.TracerOrigin == "Top" then
				originY = 0
			end
			obj.Tracer.From = Vector2.new(viewportSize.X * 0.5, originY)
			obj.Tracer.To = Vector2.new(rootScreen.X, y + height)
			obj.Tracer.Visible = true
		elseif obj.Tracer then
			obj.Tracer.Visible = false
		end
	end
end


-- ============================================================================
-- 8B. WORLD ESP PARA THE WILD WEST (ANIMALES Y RECURSOS — POOL ACOTADO)
-- ============================================================================
local MAX_WORLD_ESP_ITEMS = 40
local WORLD_SCAN_INTERVAL = 1.25
local LastWorldScanTime = 0
local CachedWorldTargets = {}
local WorldEspPool = {}

if Capabilities.Drawing then
	for i = 1, MAX_WORLD_ESP_ITEMS do
		local lbl = NewDrawing("Text")
		if lbl then
			lbl.Center = true
			lbl.Outline = true
			lbl.Font = 2
			lbl.Size = 12
			lbl.Visible = false
			WorldEspPool[i] = lbl
		end
	end
end

local function HideAllWorldESP()
	for _, lbl in ipairs(WorldEspPool) do
		lbl.Visible = false
	end
end

local function GetWorldItemAnchor(inst)
	if not inst or not inst.Parent then return nil end
	if inst:IsA("BasePart") then return inst end
	if inst:IsA("Model") then
		return inst.PrimaryPart
			or inst:FindFirstChild("HumanoidRootPart")
			or inst:FindFirstChild("Head")
			or inst:FindFirstChildWhichIsA("BasePart")
	end
	return nil
end

local function PickResourceColor(nameLower)
	local map = GameBuildConfig.TheWildWest.ResourceColorMap
	for kw, col in pairs(map) do
		if string.find(nameLower, kw, 1, true) then
			return col
		end
	end
	return Color3.fromRGB(255, 200, 95)
end

local function RefreshWorldESPCache()
	table.clear(CachedWorldTargets)
	if not Config.EspEnabled then return end
	local seen = {}

	-- A) Escaneo de Mundo para The Wild West (Animales y Recursos)
	if IsTwwActive() then
		if not Config.TwwAnimalEsp and not Config.TwwResourceEsp then return end
		local tww = GameBuildConfig.TheWildWest

		if Config.TwwAnimalEsp then
			for _, segs in ipairs(tww.AnimalContainerPaths) do
				local container = ResolvePathFromWorkspace(segs)
				if container then
					for _, child in ipairs(container:GetChildren()) do
						if not seen[child] then
							local anchor = GetWorldItemAnchor(child)
							if anchor then
								local hum = child:FindFirstChildOfClass("Humanoid")
								if not hum or hum.Health > 0 then
									seen[child] = true
									table.insert(CachedWorldTargets, {
										Instance = child,
										Part = anchor,
										Label = "[ANIMAL] " .. child.Name,
										Color = Color3.fromRGB(255, 145, 65),
										Kind = "Animal",
									})
								end
							end
						end
					end
				end
			end
		end

		if Config.TwwResourceEsp then
			for _, segs in ipairs(tww.ResourceContainerPaths) do
				local container = ResolvePathFromWorkspace(segs)
				if container then
					local checked = 0
					for _, child in ipairs(container:GetChildren()) do
						checked += 1
						if checked > 250 then break end
						if not seen[child] then
							local lowerName = string.lower(child.Name)
							if ContainsAnyKeyword(lowerName, tww.ResourceNameKeywords) then
								local anchor = GetWorldItemAnchor(child)
								if anchor then
									local depleted = (child:GetAttribute("Depleted") == true) or (anchor.Transparency >= 0.9)
									if not depleted then
										seen[child] = true
										table.insert(CachedWorldTargets, {
											Instance = child,
											Part = anchor,
											Label = "[RES] " .. child.Name,
											Color = PickResourceColor(lowerName),
											Kind = "Resource",
										})
									end
								end
							end
						end
					end
				end
			end
		end
		return
	end

	-- E) Escaneo de Mundo para Apocalypse Rising 2 (Zombies, Cadáveres, Vehículos y Loot)
	if IsAr2Active() then
		if not Config.Ar2ZombieEsp and not Config.Ar2CorpseEsp and not Config.Ar2VehicleEsp and not Config.Ar2LootEsp then
			return
		end
		local ar2 = GameBuildConfig.ApocalypseRising2

		-- 1) Zombies / Infectados
		if Config.Ar2ZombieEsp then
			for _, zModel in ipairs(CollectAr2LivingZombies(60)) do
				if not seen[zModel] then
					local anchor = GetWorldItemAnchor(zModel)
					if anchor then
						local isSpecial = ContainsAnyKeyword(string.lower(zModel.Name), ar2.SpecialZombieKeywords)
						seen[zModel] = true
						table.insert(CachedWorldTargets, {
							Instance = zModel,
							Part = anchor,
							Label = (isSpecial and "[BOSS Z] " or "[ZOMBIE] ") .. zModel.Name,
							Color = isSpecial and ar2.Colors.SpecialZombie or ar2.Colors.Zombie,
							Kind = "Zombie",
						})
					end
				end
			end
		end

		-- 2) Cadáveres / Bolsas de jugador
		if Config.Ar2CorpseEsp then
			for _, segs in ipairs(ar2.CorpseContainerPaths) do
				local container = ResolvePathFromWorkspace(segs)
				if container then
					local checked = 0
					for _, child in ipairs(container:GetChildren()) do
						checked += 1
						if checked > 80 then break end
						if not seen[child] then
							local anchor = GetWorldItemAnchor(child)
							if anchor then
								seen[child] = true
								table.insert(CachedWorldTargets, {
									Instance = child,
									Part = anchor,
									Label = "[CORPSE] " .. child.Name,
									Color = ar2.Colors.Corpse,
									Kind = "Corpse",
								})
							end
						end
					end
				end
			end
		end

		-- 3) Vehículos y botes
		if Config.Ar2VehicleEsp then
			for _, segs in ipairs(ar2.VehicleContainerPaths) do
				local container = ResolvePathFromWorkspace(segs)
				if container then
					local checked = 0
					for _, child in ipairs(container:GetChildren()) do
						checked += 1
						if checked > 80 then break end
						if not seen[child] then
							local anchor = GetWorldItemAnchor(child)
							if anchor then
								seen[child] = true
								table.insert(CachedWorldTargets, {
									Instance = child,
									Part = anchor,
									Label = "[VEH] " .. child.Name,
									Color = ar2.Colors.Vehicle,
									Kind = "Vehicle",
								})
							end
						end
					end
				end
			end
		end

		-- 4) Loot y contenedores (acotado para evitar picos de FPS en mapas grandes)
		if Config.Ar2LootEsp then
			local totalLootChecked = 0
			for _, segs in ipairs(ar2.LootContainerPaths) do
				local container = ResolvePathFromWorkspace(segs)
				if container then
					for _, child in ipairs(container:GetChildren()) do
						totalLootChecked += 1
						if totalLootChecked > 300 then break end
						if not seen[child] then
							local low = string.lower(child.Name)
							local isMil = ContainsAnyKeyword(low, ar2.MilitaryLootKeywords)
							if not Config.Ar2LootMilitaryOnly or isMil then
								local anchor = GetWorldItemAnchor(child)
								if anchor then
									seen[child] = true
									table.insert(CachedWorldTargets, {
										Instance = child,
										Part = anchor,
										Label = (isMil and "[MIL] " or "[LOOT] ") .. child.Name,
										Color = isMil and ar2.Colors.MilitaryLoot or ar2.Colors.Loot,
										Kind = "Loot",
									})
								end
							end
						end
					end
				end
				if totalLootChecked > 300 then break end
			end
		end
		return
	end

	-- F) Escaneo de Mundo para Fallen Survival (Nodos, Cajas/Airdrops, Bolsas/Sleepers, NPCs/Animales y Bases)
	if IsFsActive() then
		if not Config.FsNodeEsp and not Config.FsCrateEsp and not Config.FsBagEsp and not Config.FsNpcEsp and not Config.FsBaseEsp then
			return
		end
		local fs = GameBuildConfig.FallenSurvival
		local charSet = BuildCharacterSet()

		-- 1) Nodos de recursos (Sulfur, Metal, Stone, Hemp)
		if Config.FsNodeEsp then
			local checked = 0
			for _, segs in ipairs(fs.NodeContainerPaths) do
				local container = ResolvePathFromWorkspace(segs)
				if container then
					for _, child in ipairs(container:GetChildren()) do
						checked += 1
						if checked > 280 then break end
						if not seen[child] then
							local low = string.lower(child.Name)
							local isVal = ContainsAnyKeyword(low, fs.ValuableNodeKeywords)
							local isNode = isVal or ContainsAnyKeyword(low, fs.AllNodeKeywords)
							if isNode and (not Config.FsNodesValuableOnly or isVal) then
								local anchor = GetWorldItemAnchor(child)
								if anchor and (child:GetAttribute("Depleted") ~= true) and anchor.Transparency < 0.9 then
									seen[child] = true
									table.insert(CachedWorldTargets, {
										Instance = child,
										Part = anchor,
										Label = (isVal and "[NODE*] " or "[NODE] ") .. child.Name,
										Color = PickFsNodeColor(low),
										Kind = "Node",
									})
								end
							end
						end
					end
				end
				if checked > 280 then break end
			end
		end

		-- 2) Cajas militares, elite, barriles y Airdrops
		if Config.FsCrateEsp then
			local checked = 0
			for _, segs in ipairs(fs.CrateContainerPaths) do
				local container = ResolvePathFromWorkspace(segs)
				if container then
					for _, child in ipairs(container:GetChildren()) do
						checked += 1
						if checked > 240 then break end
						if not seen[child] then
							local low = string.lower(child.Name)
							local isDrop = ContainsAnyKeyword(low, fs.AirdropKeywords)
							local isCrate = isDrop or ContainsAnyKeyword(low, fs.CrateKeywords)
							if isCrate then
								local anchor = GetWorldItemAnchor(child)
								if anchor then
									seen[child] = true
									table.insert(CachedWorldTargets, {
										Instance = child,
										Part = anchor,
										Label = (isDrop and "[DROP] " or "[CRATE] ") .. child.Name,
										Color = isDrop and fs.Colors.Airdrop or fs.Colors.Crate,
										Kind = "Crate",
									})
								end
							end
						end
					end
				end
				if checked > 240 then break end
			end
		end

		-- 3) Bolsas de loot, cadáveres y sleepers del mundo
		if Config.FsBagEsp then
			local checked = 0
			for _, segs in ipairs(fs.BagContainerPaths) do
				local container = ResolvePathFromWorkspace(segs)
				if container then
					for _, child in ipairs(container:GetChildren()) do
						checked += 1
						if checked > 120 then break end
						if not seen[child] and not charSet[child] then
							local anchor = GetWorldItemAnchor(child)
							if anchor then
								local low = string.lower(child.Name)
								local isSlp = string.find(low, "sleep", 1, true) ~= nil
								seen[child] = true
								table.insert(CachedWorldTargets, {
									Instance = child,
									Part = anchor,
									Label = (isSlp and "[SLEEPER] " or "[BAG] ") .. child.Name,
									Color = isSlp and fs.Colors.Sleeper or fs.Colors.Bag,
									Kind = "Bag",
								})
							end
						end
					end
				end
				if checked > 120 then break end
			end
		end

		-- 4) Científicos/NPCs hostiles y fauna salvaje
		if Config.FsNpcEsp then
			local checked = 0
			for _, segs in ipairs(fs.NpcContainerPaths) do
				local container = ResolvePathFromWorkspace(segs)
				if container then
					for _, child in ipairs(container:GetChildren()) do
						checked += 1
						if checked > 120 then break end
						if not seen[child] and not charSet[child] and child:IsA("Model") then
							local hp = GetCharacterHealth(child)
							if hp > 0 then
								local anchor = GetWorldItemAnchor(child)
								if anchor then
									local low = string.lower(child.Name)
									local isAnimal = ContainsAnyKeyword(low, fs.WildlifeKeywords)
									seen[child] = true
									table.insert(CachedWorldTargets, {
										Instance = child,
										Part = anchor,
										Label = (isAnimal and "[ANIMAL] " or "[NPC] ") .. child.Name,
										Color = isAnimal and fs.Colors.Wildlife or fs.Colors.HostileNpc,
										Kind = "NPC",
									})
								end
							end
						end
					end
				end
				if checked > 120 then break end
			end
		end

		-- 5) Estructuras clave de base (Tool Cupboard, Stash, Torretas, Cofres)
		if Config.FsBaseEsp then
			local checked = 0
			for _, segs in ipairs(fs.BaseContainerPaths) do
				local container = ResolvePathFromWorkspace(segs)
				if container then
					for _, child in ipairs(container:GetChildren()) do
						checked += 1
						if checked > 260 then break end
						if not seen[child] then
							local low = string.lower(child.Name)
							if ContainsAnyKeyword(low, fs.BaseKeywords) then
								local anchor = GetWorldItemAnchor(child)
								if anchor then
									seen[child] = true
									table.insert(CachedWorldTargets, {
										Instance = child,
										Part = anchor,
										Label = "[BASE] " .. child.Name,
										Color = fs.Colors.Base,
										Kind = "Base",
									})
								end
							end
						end
					end
				end
				if checked > 260 then break end
			end
		end
	end
end

local function UpdateWorldESP()
	if not Capabilities.Drawing or not Cam or not Config.EspEnabled then
		HideAllWorldESP()
		return
	end
	local twwEnabled = IsTwwActive() and (Config.TwwAnimalEsp or Config.TwwResourceEsp)
	local ar2Enabled = IsAr2Active() and (Config.Ar2ZombieEsp or Config.Ar2CorpseEsp or Config.Ar2VehicleEsp or Config.Ar2LootEsp)
	local fsEnabled = IsFsActive() and (Config.FsNodeEsp or Config.FsCrateEsp or Config.FsBagEsp or Config.FsNpcEsp or Config.FsBaseEsp)
	if not twwEnabled and not ar2Enabled and not fsEnabled then
		HideAllWorldESP()
		return
	end

	local now = os.clock()
	if (now - LastWorldScanTime) >= WORLD_SCAN_INTERVAL then
		LastWorldScanTime = now
		RefreshWorldESPCache()
	end

	local camPos = Cam.CFrame.Position
	local maxDist = fsEnabled and Config.FsWorldMaxDist or (ar2Enabled and Config.Ar2WorldMaxDist or Config.TwwWorldMaxDist)
	local visibleItems = {}

	for _, item in ipairs(CachedWorldTargets) do
		local part = item.Part
		if item.Instance and item.Instance.Parent and part and part.Parent then
			local dist = (camPos - part.Position).Magnitude
			if IsFiniteNumber(dist) and dist <= maxDist then
				local sp, onScreen = Cam:WorldToViewportPoint(part.Position)
				if onScreen and sp.Z > 0.1 then
					table.insert(visibleItems, {
						item = item,
						x = sp.X,
						y = sp.Y,
						dist = dist,
					})
				end
			end
		end
	end

	if #visibleItems > MAX_WORLD_ESP_ITEMS then
		table.sort(visibleItems, function(a, b) return a.dist < b.dist end)
	end

	for i = 1, #WorldEspPool do
		local lbl = WorldEspPool[i]
		local entry = visibleItems[i]
		if entry then
			lbl.Text = string.format("%s [%dm]", entry.item.Label, math.floor(entry.dist * 0.28))
			lbl.Color = entry.item.Color
			lbl.Position = Vector2.new(entry.x, entry.y)
			lbl.Visible = true
		else
			lbl.Visible = false
		end
	end
end


-- ============================================================================
-- 8C. MM2 GUN DROP ESP (ARMA CAÍDA: ETIQUETA + HIGHLIGHT A TRAVÉS DE PAREDES)
-- ============================================================================
local GunDropLabel = NewDrawing("Text")
if GunDropLabel then
	GunDropLabel.Center = true
	GunDropLabel.Outline = true
	GunDropLabel.Font = 2
	GunDropLabel.Size = 14
	GunDropLabel.Color = GameBuildConfig.MurderMystery2.GunDropColor
	GunDropLabel.Visible = false
end

local GunDropHighlight = Instance.new("Highlight")
GunDropHighlight.Name = GetRandomTag()
GunDropHighlight.FillColor = GameBuildConfig.MurderMystery2.GunDropColor
GunDropHighlight.OutlineColor = Color3.fromRGB(255, 255, 255)
GunDropHighlight.FillTransparency = 0.25
GunDropHighlight.OutlineTransparency = 0
GunDropHighlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
GunDropHighlight.Enabled = false
GunDropHighlight.Adornee = nil
GunDropHighlight.Parent = HighlightFolder

local CachedGunDropInstance = nil
local LastGunDropScanTime = 0

local function IsGunDropCandidate(inst)
	if not inst or not inst.Parent then return false end
	if not (inst:IsA("BasePart") or inst:IsA("Model")) then return false end
	if IsCharacterPart(inst) then return false end
	return ContainsAnyKeyword(string.lower(inst.Name), GameBuildConfig.MurderMystery2.GunDropNames)
end

TrackConnection(Workspace.DescendantAdded:Connect(function(desc)
	if Unloaded or not IsMm2Active() or not Config.Mm2GunDropEsp then return end
	if IsGunDropCandidate(desc) then
		CachedGunDropInstance = desc
	end
end))

local function FindMm2GunDrop()
	if CachedGunDropInstance and CachedGunDropInstance.Parent then
		return CachedGunDropInstance
	end
	CachedGunDropInstance = nil

	local now = os.clock()
	if (now - LastGunDropScanTime) < 0.6 then
		return nil
	end
	LastGunDropScanTime = now

	-- Escaneo acotado: raíz de Workspace + 1 nivel dentro de modelos/carpetas de mapa
	for _, child in ipairs(Workspace:GetChildren()) do
		if IsGunDropCandidate(child) then
			CachedGunDropInstance = child
			return child
		elseif child:IsA("Model") or child:IsA("Folder") then
			local direct = child:FindFirstChild("GunDrop")
			if direct and IsGunDropCandidate(direct) then
				CachedGunDropInstance = direct
				return direct
			end
			local checked = 0
			for _, sub in ipairs(child:GetChildren()) do
				checked += 1
				if checked > 120 then break end
				if IsGunDropCandidate(sub) then
					CachedGunDropInstance = sub
					return sub
				end
			end
		end
	end
	return nil
end

local function HideGunDropESP()
	if GunDropLabel then GunDropLabel.Visible = false end
	if GunDropHighlight then
		GunDropHighlight.Enabled = false
		if GunDropHighlight.Adornee ~= nil then
			GunDropHighlight.Adornee = nil
		end
	end
end

local function UpdateMm2GunDropESP()
	if not Cam or not Config.EspEnabled or not IsMm2Active() or not Config.Mm2GunDropEsp then
		HideGunDropESP()
		return
	end

	local dropInst = FindMm2GunDrop()
	local anchor = dropInst and GetWorldItemAnchor(dropInst) or nil
	if not dropInst or not anchor then
		HideGunDropESP()
		return
	end

	if GunDropHighlight then
		if GunDropHighlight.Adornee ~= dropInst then
			GunDropHighlight.Adornee = dropInst
		end
		GunDropHighlight.Enabled = true
	end

	if GunDropLabel then
		local dist = (Cam.CFrame.Position - anchor.Position).Magnitude
		local sp, onScreen = Cam:WorldToViewportPoint(anchor.Position + Vector3.new(0, 1.2, 0))
		if onScreen and sp.Z > 0.1 and IsFiniteNumber(dist) then
			GunDropLabel.Text = string.format("[GUN DROP] %dm", math.floor(dist * 0.28))
			GunDropLabel.Position = Vector2.new(sp.X, sp.Y)
			GunDropLabel.Visible = true
		else
			GunDropLabel.Visible = false
		end
	end
end

-- ============================================================================
-- 9. MOTORES DE APUNTADO: AIMBOT (MOUSEMOVEREL + CAMERALATE) & SILENT AIM
-- ============================================================================
local function IsCombatTeammate(player, char)
	if IsLocalPlayer(player) then return true end
	if IsErlcActive() then
		local localInfo = CachedErlcState.LocalInfo
		local targetInfo = ClassifyErlcRole(player, char)
		if localInfo then
			return AreErlcAllies(localInfo, targetInfo)
		end
	elseif IsDaHoodActive() then
		return AreDaHoodCrewAllies(player)
	elseif IsAr2Active() then
		return AreAr2SquadAllies(player)
	elseif IsFsActive() then
		return AreFsAllies(player)
	end
	return IsTeammate(player)
end

local function GetClosestAimbotTarget()
	if not Cam then return nil end
	-- En Da Hood, si hay un objetivo bloqueado por Target Lock / Camlock, seguirlo prioritariamente
	if IsDaHoodActive() and Config.DhTargetLockEnabled and CachedDaHoodState.LockedPart and CachedDaHoodState.LockedPart.Parent then
		local lpChar = CachedDaHoodState.LockedPlayer and ResolvePlayerCharacter(CachedDaHoodState.LockedPlayer) or nil
		if lpChar and (not Config.Wallcheck or IsTargetVisible(CachedDaHoodState.LockedPart, lpChar)) then
			return CachedDaHoodState.LockedPart
		end
	end
	local aimOrigin = GetAimOrigin2D()

	if Config.StickyAim and Config.CurrentAimPlayer and Config.CurrentAimPlayer.Parent then
		local stickyPlr = Config.CurrentAimPlayer
		local stickyChar = ResolvePlayerCharacter(stickyPlr)
		if not IsLocalPlayer(stickyPlr) and (not Config.TeamCheck or not IsCombatTeammate(stickyPlr, stickyChar)) then
			local char = stickyChar
			local allowedSticky = char and EvaluateTargetForActiveModule(stickyPlr, char)
			local hp = allowedSticky and GetCharacterHealth(char) or 0
			local stickyPart = (hp > 0) and GetTargetPart(char, Config.TargetPart) or nil
			if stickyPart then
				local ePos, onScreen = Cam:WorldToViewportPoint(stickyPart.Position)
				if onScreen and ePos.Z > 0.1 then
					local dist = (Vector2.new(ePos.X, ePos.Y) - aimOrigin).Magnitude
					if dist <= Config.FovSize and (not Config.Wallcheck or IsTargetVisible(stickyPart, char)) then
						Config.CurrentAimTarget = stickyPart
						return stickyPart
					end
				end
			end
		end
		Config.CurrentAimTarget = nil
		Config.CurrentAimPlayer = nil
	end

	local nearestPart, nearestPlayer = nil, nil
	local bestPriority, bestDist = -1, Config.FovSize
	for _, player in ipairs(Players:GetPlayers()) do
		if IsLocalPlayer(player) then continue end

		local char = ResolvePlayerCharacter(player)
		if not char then continue end
		if Config.TeamCheck and IsCombatTeammate(player, char) then continue end
		local allowed, priority = EvaluateTargetForActiveModule(player, char)
		if not allowed then continue end

		local hp = GetCharacterHealth(char)
		local targetPart = GetTargetPart(char, Config.TargetPart)
		if not targetPart or hp <= 0 then continue end

		local ePos, onScreen = Cam:WorldToViewportPoint(targetPart.Position)
		if not onScreen or ePos.Z <= 0.1 then continue end

		local screenDist = (Vector2.new(ePos.X, ePos.Y) - aimOrigin).Magnitude
		if screenDist <= Config.FovSize and (priority > bestPriority or (priority == bestPriority and screenDist < bestDist)) then
			if Config.Wallcheck and not IsTargetVisible(targetPart, char) then continue end
			bestPriority = priority
			bestDist = screenDist
			nearestPart = targetPart
			nearestPlayer = player
		end
	end

	-- En AR2: si no hay jugador válido en FOV y Ar2TargetZombies está ON, buscar zombie vivo más cercano
	if not nearestPart and IsAr2Active() and Config.Ar2TargetZombies and not CachedAr2State.CombatSuppressed then
		local bestZDist = Config.FovSize
		for _, zChar in ipairs(CollectAr2LivingZombies(45)) do
			local zPart = GetTargetPart(zChar, Config.TargetPart)
			if zPart then
				local zp, zOn = Cam:WorldToViewportPoint(zPart.Position)
				if zOn and zp.Z > 0.1 then
					local sd = (Vector2.new(zp.X, zp.Y) - aimOrigin).Magnitude
					if sd < bestZDist and (not Config.Wallcheck or IsTargetVisible(zPart, zChar)) then
						bestZDist = sd
						nearestPart = zPart
					end
				end
			end
		end
	end

	-- En Fallen Survival: si no hay jugador válido en FOV y FsTargetNpcs está ON, buscar NPC hostil vivo más cercano
	if not nearestPart and IsFsActive() and Config.FsTargetNpcs and not CachedFsState.CombatSuppressed then
		local bestNpcDist = Config.FovSize
		for _, npcChar in ipairs(CollectFsHostileNpcs(40)) do
			local npcPart = GetTargetPart(npcChar, Config.TargetPart)
			if npcPart then
				local np, nOn = Cam:WorldToViewportPoint(npcPart.Position)
				if nOn and np.Z > 0.1 then
					local sd = (Vector2.new(np.X, np.Y) - aimOrigin).Magnitude
					if sd < bestNpcDist and (not Config.Wallcheck or IsTargetVisible(npcPart, npcChar)) then
						bestNpcDist = sd
						nearestPart = npcPart
					end
				end
			end
		end
	end

	if Config.StickyAim then
		Config.CurrentAimTarget = nearestPart
		Config.CurrentAimPlayer = nearestPlayer
	end
	return nearestPart
end

local function GetClosestSilentTarget()
	if not Cam then return nil end
	if IsDaHoodActive() and Config.DhTargetLockEnabled and Config.DhSilentUseTargetLock and CachedDaHoodState.LockedPlayer then
		local lpChar = ResolvePlayerCharacter(CachedDaHoodState.LockedPlayer)
		if lpChar then
			local okLock = EvaluateTargetForActiveModule(CachedDaHoodState.LockedPlayer, lpChar)
			local hp = okLock and GetCharacterHealth(lpChar) or 0
			local lockedSilentPart = (hp > 0) and GetTargetPart(lpChar, Config.SilentTargetPart) or nil
			if lockedSilentPart and (not Config.SilentWallCheck or IsTargetVisible(lockedSilentPart, lpChar)) then
				CachedDaHoodState.SilentPartAirborne = CachedDaHoodState.LockedAirborne
				return lockedSilentPart
			end
		end
	end
	local aimOrigin = GetAimOrigin2D()
	local nearest = nil
	local bestPriority, bestDist = -1, Config.SilentFovSize

	for _, player in ipairs(Players:GetPlayers()) do
		if IsLocalPlayer(player) then continue end

		local char = ResolvePlayerCharacter(player)
		if not char then continue end
		if Config.SilentTeamCheck and IsCombatTeammate(player, char) then continue end
		local allowed, priority = EvaluateTargetForActiveModule(player, char)
		if not allowed then continue end

		local hp = GetCharacterHealth(char)
		local targetPart = GetTargetPart(char, Config.SilentTargetPart)
		if not targetPart or hp <= 0 then continue end

		local ePos, onScreen = Cam:WorldToViewportPoint(targetPart.Position)
		if not onScreen or ePos.Z <= 0.1 then continue end

		local screenDist = (Vector2.new(ePos.X, ePos.Y) - aimOrigin).Magnitude
		if screenDist <= Config.SilentFovSize and (priority > bestPriority or (priority == bestPriority and screenDist < bestDist)) then
			if Config.SilentWallCheck and not IsTargetVisible(targetPart, char) then continue end
			bestPriority = priority
			bestDist = screenDist
			nearest = targetPart
		end
	end
	if not nearest and IsAr2Active() and Config.Ar2TargetZombies and not CachedAr2State.CombatSuppressed then
		local bestZDist = Config.SilentFovSize
		for _, zChar in ipairs(CollectAr2LivingZombies(45)) do
			local zPart = GetTargetPart(zChar, Config.SilentTargetPart)
			if zPart then
				local zp, zOn = Cam:WorldToViewportPoint(zPart.Position)
				if zOn and zp.Z > 0.1 then
					local sd = (Vector2.new(zp.X, zp.Y) - aimOrigin).Magnitude
					if sd < bestZDist and (not Config.SilentWallCheck or IsTargetVisible(zPart, zChar)) then
						bestZDist = sd
						nearest = zPart
					end
				end
			end
		end
	end

	if not nearest and IsFsActive() and Config.FsTargetNpcs and not CachedFsState.CombatSuppressed then
		local bestNpcDist = Config.SilentFovSize
		for _, npcChar in ipairs(CollectFsHostileNpcs(40)) do
			local npcPart = GetTargetPart(npcChar, Config.SilentTargetPart)
			if npcPart then
				local np, nOn = Cam:WorldToViewportPoint(npcPart.Position)
				if nOn and np.Z > 0.1 then
					local sd = (Vector2.new(np.X, np.Y) - aimOrigin).Magnitude
					if sd < bestNpcDist and (not Config.SilentWallCheck or IsTargetVisible(npcPart, npcChar)) then
						bestNpcDist = sd
						nearest = npcPart
					end
				end
			end
		end
	end

	if IsDaHoodActive() and nearest and nearest.Parent then
		local hum = nearest.Parent:FindFirstChildOfClass("Humanoid")
		local st = hum and hum:GetState() or nil
		CachedDaHoodState.SilentPartAirborne = (st == Enum.HumanoidStateType.Freefall or st == Enum.HumanoidStateType.Jumping)
	else
		CachedDaHoodState.SilentPartAirborne = false
	end
	return nearest
end

local function ShouldRunAimbotNow()
	if not Config.AimbotEnabled or not IsWindowFocused then return false end
	if ListeningKeybind or IsDraggingUI then return false end
	if UserInputService:GetFocusedTextBox() ~= nil then return false end
	-- En ER:LC / AR2 pausar Aimbot al conducir (o usar herramientas no letales en ER:LC)
	if CachedErlcState.Active and CachedErlcState.CombatSuppressed then return false end
	if CachedAr2State.Active and CachedAr2State.CombatSuppressed then return false end
	if CachedFsState.Active and CachedFsState.CombatSuppressed then return false end
	-- En Da Hood Camlock puede seguir al objetivo bloqueado sin mantener AimKey
	if CachedDaHoodState.Active and Config.DhTargetLockEnabled and Config.DhCamlockHoldFree and CachedDaHoodState.LockedPart then
		return true
	end
	-- Consulta directa: funciona incluso cuando AR2/ER:LC/DaHood consume MouseButton2 para ADS (gameProcessed = true)
	return IsKeyPressed(Config.AimKey)
end

local function UseMouseMoveRelMode()
	if Config.AimMethod == "MouseMoveRel" then
		return Capabilities.MouseMoveRel
	elseif Config.AimMethod == "CameraLate" then
		return false
	end
	return Capabilities.MouseMoveRel
end

local function ResetAimAccumulator()
	AimAccumX, AimAccumY = 0, 0
end

local function StepAimbot(dt)
	if not Cam or not ShouldRunAimbotNow() then
		Config.CurrentAimTarget = nil
		Config.CurrentAimPlayer = nil
		LastAimTargetPart = nil
		ResetAimAccumulator()
		return
	end

	local targetPart = GetClosestAimbotTarget()
	if not targetPart or not targetPart.Parent then
		LastAimTargetPart = nil
		ResetAimAccumulator()
		return
	end

	if targetPart ~= LastAimTargetPart then
		LastAimTargetPart = targetPart
		ResetAimAccumulator()
	end

	local aimPos = ComputeAimWorldPosition(targetPart, false)
	if not aimPos or not IsFiniteVector3(aimPos) or (aimPos - Cam.CFrame.Position).Magnitude <= 0.1 then
		ResetAimAccumulator()
		return
	end

	local clampedDt = math.min(dt or (1 / 60), 0.1)
	local alpha = (Config.Smoothing >= 0.99) and 1 or (1 - math.exp(-clampedDt * 60 * math.clamp(Config.Smoothing, 0.05, 1)))

	if UseMouseMoveRelMode() then
		local screenPos, onScreen = Cam:WorldToViewportPoint(aimPos)
		if not onScreen or screenPos.Z <= 0.1 then
			ResetAimAccumulator()
			return
		end

		local aimOrigin = GetAimOrigin2D()
		local dx = (screenPos.X - aimOrigin.X) * Config.AimMouseSens * alpha
		local dy = (screenPos.Y - aimOrigin.Y) * Config.AimMouseSens * alpha

		-- Limpiar residuo sub-píxel si cambia de sentido
		if (dx > 0 and AimAccumX < 0) or (dx < 0 and AimAccumX > 0) then AimAccumX = 0 end
		if (dy > 0 and AimAccumY < 0) or (dy < 0 and AimAccumY > 0) then AimAccumY = 0 end

		-- Limitar antes de extraer enteros para evitar windup/overshoot
		local totalX = math.clamp(AimAccumX + dx, -Config.AimMaxStep, Config.AimMaxStep)
		local totalY = math.clamp(AimAccumY + dy, -Config.AimMaxStep, Config.AimMaxStep)

		local moveX = (totalX >= 0) and math.floor(totalX) or math.ceil(totalX)
		local moveY = (totalY >= 0) and math.floor(totalY) or math.ceil(totalY)

		AimAccumX = totalX - moveX
		AimAccumY = totalY - moveY

		if moveX ~= 0 or moveY ~= 0 then
			pcall(mousemoverel, moveX, moveY)
		end
	else
		local targetCF = CFrame.lookAt(Cam.CFrame.Position, aimPos)
		Cam.CFrame = Cam.CFrame:Lerp(targetCF, alpha)
	end
end

local function IsSilentAimActive()
	if not Config.SilentAimEnabled then return false end
	-- En ER:LC / AR2 no interceptar raycasts cuando el combate está suprimido (ej. conduciendo)
	if CachedErlcState.Active and CachedErlcState.CombatSuppressed then return false end
	if CachedAr2State.Active and CachedAr2State.CombatSuppressed then return false end
	if CachedFsState.Active and CachedFsState.CombatSuppressed then return false end
	if Config.SilentOnlyWhileFiring and not IsMouseButton1Down then
		return false
	end
	if Config.SilentAimKey == Enum.KeyCode.Unknown then return true end
	return Config.SilentAimHolding
end

local function RefreshSilentHitRoll()
	if Config.SilentHitChance >= 100 then
		SilentRollPassed = true
	else
		SilentRollPassed = (math.random(1, 100) <= Config.SilentHitChance)
	end
	if Config.SilentTargetPart == "Random" then
		RollSilentRandomPartName()
	end
	LastSilentRollTime = os.clock()
end

local function GetCurrentSilentAimData()
	if not SilentRollPassed then return nil, nil end
	local part = Config.CurrentSilentPart
	if not part or not part.Parent then return nil, nil end
	local pos = ComputeAimWorldPosition(part, true)
	if not pos or not IsFiniteVector3(pos) then return nil, nil end
	return part, pos
end

local function ShouldRedirectUtilityRay(direction)
	if not IsFiniteVector3(direction) then return false end
	local mag = direction.Magnitude
	if mag < 1e-4 then return false end
	if mag < 14 and (direction.Y / mag) < -0.90 then
		return false
	end
	return true
end

-- ============================================================================
-- 10. HOOKS METAMETHOD EXPANDIDOS (CLONEREF-SAFE Y SIN APILAMIENTO)
-- ============================================================================
env.__UT_v6_HookState = {
	active = true,
	config = Config,
	localPlayer = LocalPlayer,
	rawLocalPlayer = RawLocalPlayer,
	mouse = Mouse,
	rawMouse = RawMouse,
	workspace = Workspace,
	rawWorkspace = RawWorkspace,
	sameInstance = SameInstance,
	isSilentActive = IsSilentAimActive,
	getSilentData = GetCurrentSilentAimData,
	shouldRedirectRay = ShouldRedirectUtilityRay,
	getCamera = function() return Cam end,
	isFiring = function()
		return IsMouseButton1Down
	end,
	getMm2State = function()
		return CachedMm2State
	end,
	redirectMm2RemoteArgs = RedirectMm2ToolRemoteArgs,
	getDaHoodState = function()
		return CachedDaHoodState
	end,
	redirectDaHoodMainEventArgs = RedirectDaHoodMainEventArgs,
}

if Capabilities.HookMetamethod and not env.__UT_v6_HooksInstalled then
	local oldNamecall
	oldNamecall = hookmetamethod(game, "__namecall", wrapClosure(function(self, ...)
		local state = env.__UT_v6_HookState
		if not state or not state.active or isExecutorCall() then
			return oldNamecall(self, ...)
		end

		local method = getnamecallmethod()
		local same = state.sameInstance

		if state.config.AntiClientKick and (method == "Kick" or method == "kick") then
			if same(self, state.rawLocalPlayer) or same(self, state.localPlayer) then
				return nil
			end
		end

		if state.isSilentActive() then
			if same(self, state.rawWorkspace) or same(self, state.workspace) then
				if method == "Raycast" then
					local _, targetPos = state.getSilentData()
					if targetPos then
						local argCount = select("#", ...)
						local args = { ... }
						local origin, direction = args[1], args[2]
						if typeof(origin) == "Vector3" and typeof(direction) == "Vector3" and state.shouldRedirectRay(direction) then
							local delta = targetPos - origin
							if delta.Magnitude > 1e-4 then
								args[2] = delta.Unit * direction.Magnitude
								return oldNamecall(self, table.unpack(args, 1, argCount))
							end
						end
					end
				elseif method == "Spherecast" then
					local _, targetPos = state.getSilentData()
					if targetPos then
						local argCount = select("#", ...)
						local args = { ... }
						local origin, direction = args[1], args[3]
						if typeof(origin) == "Vector3" and typeof(direction) == "Vector3" and state.shouldRedirectRay(direction) then
							local delta = targetPos - origin
							if delta.Magnitude > 1e-4 then
								args[3] = delta.Unit * direction.Magnitude
								return oldNamecall(self, table.unpack(args, 1, argCount))
							end
						end
					end
				elseif method == "Blockcast" then
					local _, targetPos = state.getSilentData()
					if targetPos then
						local argCount = select("#", ...)
						local args = { ... }
						local cf, direction = args[1], args[3]
						if typeof(cf) == "CFrame" and typeof(direction) == "Vector3" and state.shouldRedirectRay(direction) then
							local delta = targetPos - cf.Position
							if delta.Magnitude > 1e-4 then
								args[3] = delta.Unit * direction.Magnitude
								return oldNamecall(self, table.unpack(args, 1, argCount))
							end
						end
					end
				elseif method == "FindPartOnRay" or method == "FindPartOnRayWithIgnoreList" or method == "FindPartOnRayWithWhitelist" then
					local _, targetPos = state.getSilentData()
					if targetPos then
						local argCount = select("#", ...)
						local args = { ... }
						local ray = args[1]
						if typeof(ray) == "Ray" and state.shouldRedirectRay(ray.Direction) then
							local delta = targetPos - ray.Origin
							if delta.Magnitude > 1e-4 then
								args[1] = Ray.new(ray.Origin, delta.Unit * ray.Direction.Magnitude)
								return oldNamecall(self, table.unpack(args, 1, argCount))
							end
						end
					end
				end
			elseif method == "ScreenPointToRay" or method == "ViewportPointToRay" then
				local cam = state.getCamera()
				if cam and (same(self, cam) or (typeof(self) == "Instance" and self.ClassName == "Camera")) then
					local _, targetPos = state.getSilentData()
					if targetPos then
						local depth = select(3, ...)
						local origin = cam.CFrame.Position
						local delta = targetPos - origin
						if delta.Magnitude > 1e-4 then
							local unit = delta.Unit
							if type(depth) == "number" and depth ~= 0 then
								origin = origin + (unit * depth)
							end
							return Ray.new(origin, unit)
						end
					end
				end
			elseif method == "FireServer" or method == "InvokeServer" then
				-- MM2: Remotes de herramienta equipada Gun/Knife
				if state.config.Mm2RemoteRedirect then
					local mm2St = state.getMm2State and state.getMm2State() or nil
					if mm2St and mm2St.Active and mm2St.Mode ~= "None" and #mm2St.ToolRemotes > 0 then
						local isToolRemote = false
						for _, rem in ipairs(mm2St.ToolRemotes) do
							if same(self, rem) then
								isToolRemote = true
								break
							end
						end
						if isToolRemote then
							local _, targetPos = state.getSilentData()
							if targetPos then
								local argCount = select("#", ...)
								if argCount > 0 then
									local args = { ... }
									if state.redirectMm2RemoteArgs(args, argCount, mm2St.OriginPos, targetPos) then
										return oldNamecall(self, table.unpack(args, 1, argCount))
									end
								end
							end
						end
					end
				end
				-- Da Hood: ReplicatedStorage.MainEvent ("UpdateMousePos" / "MOUSE")
				if method == "FireServer" and state.config.DhMainEventRedirect then
					local dhSt = state.getDaHoodState and state.getDaHoodState() or nil
					if dhSt and dhSt.Active and dhSt.MainEvent and same(self, dhSt.MainEvent) then
						local _, targetPos = state.getSilentData()
						if targetPos then
							local argCount = select("#", ...)
							if argCount >= 2 then
								local args = { ... }
								if state.redirectDaHoodMainEventArgs(args, argCount, targetPos) then
									return oldNamecall(self, table.unpack(args, 1, argCount))
								end
							end
						end
					end
				end
			end
		end

		return oldNamecall(self, ...)
	end))

	local oldIndex
	oldIndex = hookmetamethod(game, "__index", wrapClosure(function(self, key)
		local state = env.__UT_v6_HookState
		if not state or not state.active or isExecutorCall() then
			return oldIndex(self, key)
		end

		if state.isSilentActive() then
			local same = state.sameInstance

			if key == "Hit" or key == "Target" or key == "UnitRay" then
				if same(self, state.rawMouse) or same(self, state.mouse) or (typeof(self) == "Instance" and self.ClassName == "PlayerMouse") then
					local targetPart, targetPos = state.getSilentData()
					if targetPart and targetPos then
						if key == "Hit" then
							return CFrame.new(targetPos)
						elseif key == "Target" then
							return targetPart
						elseif key == "UnitRay" then
							local c = state.getCamera()
							if c then
								local origin = c.CFrame.Position
								local delta = targetPos - origin
								if delta.Magnitude > 1e-4 then
									return Ray.new(origin, delta.Unit)
								end
							end
						end
					end
				end
			elseif key == "CFrame" and state.config.SilentCamSpoof and state.isFiring() then
				local c = state.getCamera()
				if c and same(self, c) then
					local _, targetPos = state.getSilentData()
					if targetPos then
						local realCF = oldIndex(self, "CFrame")
						if typeof(realCF) == "CFrame" and (targetPos - realCF.Position).Magnitude > 0.1 then
							return CFrame.lookAt(realCF.Position, targetPos)
						end
					end
				end
			end
		end

		return oldIndex(self, key)
	end))

	env.__UT_v6_HooksInstalled = true
	env.__UT_v7_4_RemoteHookInstalled = true
	env.__UT_v7_6_DhHookInstalled = true
elseif Capabilities.HookMetamethod and not env.__UT_v7_4_RemoteHookInstalled then
	-- Actualización segura si ya existía un hook v6/v7.3 en la misma sesión de Roblox
	local oldRemoteNamecall
	oldRemoteNamecall = hookmetamethod(game, "__namecall", wrapClosure(function(self, ...)
		local state = env.__UT_v6_HookState
		if not state or not state.active or isExecutorCall() then
			return oldRemoteNamecall(self, ...)
		end
		local method = getnamecallmethod()
		if (method == "FireServer" or method == "InvokeServer") and state.config.Mm2RemoteRedirect and state.isSilentActive() then
			local mm2St = state.getMm2State and state.getMm2State() or nil
			if mm2St and mm2St.Active and mm2St.Mode ~= "None" and #mm2St.ToolRemotes > 0 then
				local same = state.sameInstance
				local isToolRemote = false
				for _, rem in ipairs(mm2St.ToolRemotes) do
					if same(self, rem) then
						isToolRemote = true
						break
					end
				end
				if isToolRemote then
					local _, targetPos = state.getSilentData()
					if targetPos then
						local argCount = select("#", ...)
						if argCount > 0 then
							local args = { ... }
							if state.redirectMm2RemoteArgs(args, argCount, mm2St.OriginPos, targetPos) then
								return oldRemoteNamecall(self, table.unpack(args, 1, argCount))
							end
						end
					end
				end
			end
		end
		return oldRemoteNamecall(self, ...)
	end))
	env.__UT_v7_4_RemoteHookInstalled = true
end

if Capabilities.HookMetamethod and not env.__UT_v7_6_DhHookInstalled then
	-- Actualización segura de MainEvent si ya existían hooks v7.4/v7.5 en la misma sesión
	local oldDhNamecall
	oldDhNamecall = hookmetamethod(game, "__namecall", wrapClosure(function(self, ...)
		local state = env.__UT_v6_HookState
		if not state or not state.active or isExecutorCall() then
			return oldDhNamecall(self, ...)
		end
		if getnamecallmethod() == "FireServer" and state.config.DhMainEventRedirect and state.isSilentActive() then
			local dhSt = state.getDaHoodState and state.getDaHoodState() or nil
			if dhSt and dhSt.Active and dhSt.MainEvent and state.sameInstance(self, dhSt.MainEvent) then
				local _, targetPos = state.getSilentData()
				if targetPos then
					local argCount = select("#", ...)
					if argCount >= 2 then
						local args = { ... }
						if state.redirectDaHoodMainEventArgs(args, argCount, targetPos) then
							return oldDhNamecall(self, table.unpack(args, 1, argCount))
						end
					end
				end
			end
		end
		return oldDhNamecall(self, ...)
	end))
	env.__UT_v7_6_DhHookInstalled = true
end

-- ============================================================================
-- 11. MANEJO CENTRALIZADO DE INPUT Y TECLAS
-- ============================================================================
TrackConnection(UserInputService.InputBegan:Connect(function(input, _gameProcessed)
	if Unloaded then return end

	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		IsMouseButton1Down = true
	end

	if ListeningKeybind then
		local bound = nil
		if input.UserInputType == Enum.UserInputType.Keyboard then
			if input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.Backspace then
				bound = Enum.KeyCode.Unknown
			else
				bound = input.KeyCode
			end
		elseif input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.MouseButton2
			or input.UserInputType == Enum.UserInputType.MouseButton3 then
			bound = input.UserInputType
		end

		if bound ~= nil then
			ListeningKeybind.Button.Text = FormatBindText(bound)
			ListeningKeybind.Button.BackgroundColor3 = Color3.fromRGB(50, 50, 75)
			local cb = ListeningKeybind.Callback
			ListeningKeybind = nil
			cb(bound)
		end
		return
	end

	local typingInBox = UserInputService:GetFocusedTextBox() ~= nil
	if typingInBox then return end

	if MatchesBind(input, Config.MenuKey) then
		MainFrame.Visible = not MainFrame.Visible
		return
	end
	if MatchesBind(input, Config.EspKey) then
		EspMainToggle.SetState(not Config.EspEnabled, true)
	end
	if MatchesBind(input, Config.XRayKey) then
		XRayToggle.SetState(not Config.XRayEnabled, true)
	end
	if MatchesBind(input, Config.NightVisionKey) then
		NightVisionToggle.SetState(not Config.NightVisionEnabled, true)
	end
	if MatchesBind(input, Config.NoclipKey) then
		NoclipToggle.SetState(not Config.NoclipEnabled, true)
	end
	if MatchesBind(input, Config.DhTargetLockKey) then
		ToggleDaHoodTargetLock()
	end
	if Config.SilentAimKey ~= Enum.KeyCode.Unknown and MatchesBind(input, Config.SilentAimKey) then
		Config.SilentAimHolding = true
	end
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		if Config.SilentAimEnabled then
			RefreshSilentHitRoll()
		end
		-- Funciona incluso cuando el juego consume LMB (gameProcessed=true), bloqueando clics dentro del menú
		if IsWindowFocused and not IsDraggingUI and not IsPointInsideMainFrame(UserInputService:GetMouseLocation()) then
			if IsKeyPressed(Config.DeleteKey) then
				LocalDeleteUnderCursor()
			elseif IsKeyPressed(Config.TeleportKey) then
				TeleportUnderCursor()
			end
		end
	end
end))

TrackConnection(UserInputService.InputEnded:Connect(function(input)
	if Unloaded then return end
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		IsMouseButton1Down = false
	end
	if MatchesBind(input, Config.AimKey) then
		Config.CurrentAimTarget = nil
		Config.CurrentAimPlayer = nil
		LastAimTargetPart = nil
		ResetAimAccumulator()
	end
	if Config.SilentAimKey ~= Enum.KeyCode.Unknown and MatchesBind(input, Config.SilentAimKey) then
		Config.SilentAimHolding = false
	end
end))

TrackConnection(UserInputService.WindowFocused:Connect(function()
	IsWindowFocused = true
end))

TrackConnection(UserInputService.WindowFocusReleased:Connect(function()
	IsWindowFocused = false
	IsMouseButton1Down = false
	IsDraggingUI = false
	Config.CurrentAimTarget = nil
	Config.CurrentAimPlayer = nil
	LastAimTargetPart = nil
	ResetAimAccumulator()
	if Config.SilentAimKey ~= Enum.KeyCode.Unknown then
		Config.SilentAimHolding = false
	end
end))

-- ============================================================================
-- 12. BUCLE PRINCIPAL (VISUALS EN RENDERSTEPPED + AIMBOT EN PRIORIDAD LAST+1)
-- ============================================================================
TrackConnection(RunService.RenderStepped:Connect(function()
	if Unloaded then return end
	if not Cam or not Cam.Parent then
		Cam = Workspace.CurrentCamera
		if not Cam then return end
	end

	-- Sincronizar estado de disparo, balística TWW y roles/armas MM2 fuera de los metamethod hooks
	IsMouseButton1Down = UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
	RefreshCachedGameStates()
	if GamePage.Visible then
		if CachedTwwActive and Config.TwwBallisticsEnabled then
			TwwBallisticsBanner.Text = string.format(
				"TWW: %s [%s] %.0f st/s g=%.1f (%s)",
				CachedWeaponBallistics.WeaponClass,
				CachedWeaponBallistics.WeaponName,
				CachedWeaponBallistics.Speed,
				CachedWeaponBallistics.Gravity,
				CachedWeaponBallistics.Source
			)
			TwwBallisticsBanner.TextColor3 = (CachedWeaponBallistics.Source == "LiveTool")
				and Color3.fromRGB(90, 220, 140)
				or Color3.fromRGB(235, 185, 80)
		elseif CachedErlcState.Active then
			local roleStr = CachedErlcState.LocalInfo and CachedErlcState.LocalInfo.Role or "Unknown"
			TwwBallisticsBanner.Text = string.format(
				"ER:LC: %s | Weapon=%s | State=%s",
				roleStr,
				CachedErlcState.WeaponName,
				CachedErlcState.SuppressReason
			)
			TwwBallisticsBanner.TextColor3 = CachedErlcState.CombatSuppressed
				and Color3.fromRGB(235, 185, 80)
				or Color3.fromRGB(90, 220, 140)
		elseif CachedDaHoodState.Active then
			local lockStr = CachedDaHoodState.LockedPlayer and CachedDaHoodState.LockedPlayer.Name or "None"
			TwwBallisticsBanner.Text = string.format(
				"Da Hood: %.0fms | Pred=%.3fs | Res=%s | Lock=%s",
				CachedDaHoodState.PingMs,
				CachedDaHoodState.EffectivePrediction,
				Config.DhResolverMode,
				lockStr
			)
			TwwBallisticsBanner.TextColor3 = CachedDaHoodState.LockedPlayer
				and Color3.fromRGB(225, 110, 255)
				or Color3.fromRGB(90, 220, 140)
		elseif CachedAr2State.Active then
			local b = CachedAr2State.Ballistics
			TwwBallisticsBanner.Text = string.format(
				"AR2: %s [%s] %.0f st/s g=%.1f%s",
				b.WeaponClass,
				b.WeaponName,
				b.Speed,
				b.Gravity,
				CachedAr2State.CombatSuppressed and " | DRIVING" or ""
			)
			TwwBallisticsBanner.TextColor3 = CachedAr2State.CombatSuppressed
				and Color3.fromRGB(235, 185, 80)
				or Color3.fromRGB(165, 255, 95)
		elseif CachedFsState.Active then
			local b = CachedFsState.Ballistics
			TwwBallisticsBanner.Text = string.format(
				"Fallen: %s [%s] %.0f st/s g=%.1f%s",
				b.WeaponClass,
				b.WeaponName,
				b.Speed,
				b.Gravity,
				CachedFsState.CombatSuppressed and " | DRIVING" or ""
			)
			TwwBallisticsBanner.TextColor3 = CachedFsState.CombatSuppressed
				and Color3.fromRGB(235, 185, 80)
				or Color3.fromRGB(255, 195, 85)
		elseif CachedMm2State.Active then
			TwwBallisticsBanner.Text = string.format(
				"MM2: Role=%s | Mode=%s | Tool=%s | Rem=%d",
				CachedMm2State.LocalRole,
				CachedMm2State.Mode,
				CachedMm2State.WeaponName,
				#CachedMm2State.ToolRemotes
			)
			TwwBallisticsBanner.TextColor3 = (CachedMm2State.Mode ~= "None")
				and Color3.fromRGB(90, 220, 140)
				or Color3.fromRGB(165, 195, 255)
		else
			TwwBallisticsBanner.Text = "Combat Module: Inactive (Module=" .. GetActiveGameModule() .. ")"
			TwwBallisticsBanner.TextColor3 = Color3.fromRGB(165, 195, 255)
		end
	end

	local aimOrigin = GetAimOrigin2D()

	if FOVring then
		FOVring.Position = aimOrigin
		FOVring.Radius = Config.FovSize
		FOVring.Visible = Config.AimbotEnabled and Config.ShowFov
	end
	if SilentFOVring then
		SilentFOVring.Position = aimOrigin
		SilentFOVring.Radius = Config.SilentFovSize
		SilentFOVring.Visible = Config.SilentAimEnabled and Config.ShowSilentFov
	end

	UpdateESP()
	UpdateWorldESP()
	UpdateMm2GunDropESP()
	StepXRayIncrementalRefresh()

	if Capabilities.HookMetamethod and Config.SilentAimEnabled then
		local silentTarget = GetClosestSilentTarget()
		Config.CurrentSilentPart = silentTarget
		if os.clock() - LastSilentRollTime > 0.12 then
			RefreshSilentHitRoll()
		end
		if SilentTargetDot then
			if Config.ShowSilentTargetDot and silentTarget and silentTarget.Parent and IsSilentAimActive() then
				local p, onScreen = Cam:WorldToViewportPoint(silentTarget.Position)
				if onScreen and p.Z > 0.1 then
					SilentTargetDot.Position = Vector2.new(p.X, p.Y)
					SilentTargetDot.Visible = true
				else
					SilentTargetDot.Visible = false
				end
			else
				SilentTargetDot.Visible = false
			end
		end
	else
		Config.CurrentSilentPart = nil
		if SilentTargetDot then SilentTargetDot.Visible = false end
	end
end))

-- Aimbot ligado al final de la cadena de render (después de controladores de cámara del juego)
RunService:BindToRenderStep(LateAimStepTag, Enum.RenderPriority.Last.Value + 1, function(dt)
	if Unloaded then return end
	if not Cam or not Cam.Parent then
		Cam = Workspace.CurrentCamera
		if not Cam then return end
	end
	StepAimbot(dt)
end)

-- ============================================================================
-- 13. LIMPIEZA TOTAL (UNLOAD / RE-INYECCIÓN SEGURA) Y AUTO-LOAD INICIAL
-- ============================================================================
local function Cleanup()
	if Unloaded then return end
	Unloaded = true

	CancelListeningKeybind()
	CancelActiveTeleportTween()
	Config.CurrentAimTarget = nil
	Config.CurrentAimPlayer = nil
	Config.CurrentSilentPart = nil
	LastAimTargetPart = nil
	ResetAimAccumulator()

	pcall(function()
		RunService:UnbindFromRenderStep(LateAimStepTag)
	end)

	if env.__UT_v6_HookState then
		env.__UT_v6_HookState.active = false
	end

	Config.NightVisionEnabled = false
	ToggleNightVision(false)
	Config.XRayEnabled = false
	ToggleXRay(false)
	Config.NoclipEnabled = false
	ManageNoclip(false)
	RestoreDeletedParts()

	for _, conn in ipairs(Connections) do
		pcall(function() conn:Disconnect() end)
	end
	table.clear(Connections)

	SafeRemoveDrawing(FOVring)
	SafeRemoveDrawing(SilentFOVring)
	SafeRemoveDrawing(SilentTargetDot)
	SafeRemoveDrawing(GunDropLabel)
	if GunDropHighlight then
		pcall(function()
			GunDropHighlight.Adornee = nil
			GunDropHighlight:Destroy()
		end)
	end
	CachedGunDropInstance = nil
	table.clear(CachedMm2State.ToolRemotes)
	CachedErlcState.Active = false
	CachedErlcState.LocalInfo = nil
	CachedErlcState.CombatSuppressed = false
	DaHoodLockedPlayer = nil
	CachedDaHoodState.Active = false
	CachedDaHoodState.LockedPlayer = nil
	CachedDaHoodState.LockedPart = nil
	CachedDaHoodState.MainEvent = nil
	CachedAr2State.Active = false
	CachedAr2State.IsDriving = false
	CachedAr2State.CombatSuppressed = false
	CachedFsState.Active = false
	CachedFsState.IsDriving = false
	CachedFsState.CombatSuppressed = false
	for _, lbl in ipairs(WorldEspPool) do
		SafeRemoveDrawing(lbl)
	end
	table.clear(WorldEspPool)
	table.clear(CachedWorldTargets)
	for player in pairs(ESP_Objects) do
		RemoveESP(player)
	end

	pcall(function() ScreenGui:Destroy() end)
end

env.__UT_v7_Cleanup = Cleanup
env.__UT_v7_1_Cleanup = Cleanup
env.__UT_v7_2_Cleanup = Cleanup
env.__UT_v7_3_Cleanup = Cleanup
env.__UT_v7_4_Cleanup = Cleanup
env.__UT_v7_5_Cleanup = Cleanup
env.__UT_v7_6_Cleanup = Cleanup
env.__UT_v7_7_Cleanup = Cleanup
env.__UT_v7_8_Cleanup = Cleanup
CreateActionButton(MiscPage, "Unload & Cleanup Script", Color3.fromRGB(165, 45, 45), Cleanup)

-- Auto-carga segura: primero intenta perfil del juego (Place_<PlaceId>) si existe en Auto-Load o el configurado
pcall(function()
	local autoName = GetAutoLoadProfileName()
	if autoName then
		local ok, msg = LoadProfileByName(autoName)
		if ok then
			SelectedProfileName = autoName
			ProfileNameBox.Text = autoName
			RebuildProfileListUI()
			SetProfileStatus("Auto-Load OK: " .. autoName, false)
		else
			SetProfileStatus("Auto-Load fallo: " .. tostring(msg), true)
		end
	end
end)
