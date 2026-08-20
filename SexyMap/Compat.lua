--[[--------------------------------------------------------------------------
  SexyMap - WotLK 3.3.5a compatibility shim
  ---------------------------------------------------------------------------
  The bundled SexyMap is the retail/Wrath-Classic build. Its "Wrath" codepath
  actually targets Wrath Classic (interface 30405), which has a far newer API
  than the 3.3.5a (build 12340) client used by Warmane.

  This file is loaded FIRST (see SexyMap.toc). It polyfills the missing global
  namespaces and frame methods so both SexyMap's own code AND its bundled
  retail Ace3 libraries can run on 3.3.5a. Every polyfill is guarded so it only
  defines things that are actually missing - it never clobbers a newer/other
  implementation another addon may have already installed.
----------------------------------------------------------------------------]]

local _G = _G
local noop = function() end

--##############################################################################
-- C_Timer  (C_Timer.After / NewTimer / NewTicker)
--##############################################################################

if not _G.C_Timer then
	local Timer = {}
	local driver = CreateFrame("Frame")
	local afters = {}
	local tickers = {}

	driver:SetScript("OnUpdate", function(_, elapsed)
		if #afters > 0 then
			for i = #afters, 1, -1 do
				local t = afters[i]
				t.delay = t.delay - elapsed
				if t.delay <= 0 then
					table.remove(afters, i)
					local ok, err = pcall(t.callback)
					if not ok then geterrorhandler()(err) end
				end
			end
		end

		if #tickers > 0 then
			for i = #tickers, 1, -1 do
				local t = tickers[i]
				if t.cancelled then
					table.remove(tickers, i)
				else
					t.elapsed = t.elapsed + elapsed
					if t.elapsed >= t.duration then
						t.elapsed = t.elapsed - t.duration
						local ok, err = pcall(t.callback, t)
						if not ok then geterrorhandler()(err) end
						if t.iterations then
							t.iterations = t.iterations - 1
							if t.iterations <= 0 then t.cancelled = true end
						end
					end
				end
			end
		end
	end)

	function Timer.After(delay, callback)
		afters[#afters + 1] = { delay = delay or 0, callback = callback }
	end

	local tickerMeta = {
		__index = {
			Cancel = function(self) self.cancelled = true end,
			IsCancelled = function(self) return self.cancelled == true end,
		},
	}

	local function newTicker(duration, callback, iterations)
		local t = setmetatable({
			duration = duration or 0,
			elapsed = 0,
			callback = callback,
			iterations = iterations,
		}, tickerMeta)
		tickers[#tickers + 1] = t
		return t
	end

	function Timer.NewTicker(duration, callback, iterations)
		return newTicker(duration, callback, iterations)
	end

	function Timer.NewTimer(duration, callback)
		return newTicker(duration, callback, 1)
	end

	_G.C_Timer = Timer
end

--##############################################################################
-- C_CVar
--##############################################################################

if not _G.C_CVar then
	local getCVarBool = _G.GetCVarBool or function(name)
		local v = GetCVar(name)
		return v ~= nil and v ~= "0" and v ~= ""
	end

	_G.C_CVar = {
		GetCVar = _G.GetCVar,
		SetCVar = _G.SetCVar,
		GetCVarBool = getCVarBool,
		GetCVarDefault = _G.GetCVarDefault or noop,
		RegisterCVar = noop,
	}
end

--##############################################################################
-- C_AddOns  (namespaced wrappers over the old global functions)
--##############################################################################

if not _G.C_AddOns then
	_G.C_AddOns = {
		IsAddOnLoaded = _G.IsAddOnLoaded,
		EnableAddOn = _G.EnableAddOn,
		DisableAddOn = _G.DisableAddOn,
		LoadAddOn = _G.LoadAddOn,
		GetAddOnInfo = _G.GetAddOnInfo,
		GetAddOnMetadata = _G.GetAddOnMetadata,
		GetNumAddOns = _G.GetNumAddOns,
		IsAddOnLoadOnDemand = _G.IsAddOnLoadOnDemand,
		GetAddOnDependencies = _G.GetAddOnDependencies,
		GetAddOnEnableState = _G.GetAddOnEnableState,
	}
end

--##############################################################################
-- C_Calendar  (only GetNumPendingInvites is used, by the button collector)
--##############################################################################

if not _G.C_Calendar then
	_G.C_Calendar = {
		GetNumPendingInvites = _G.CalendarGetNumPendingInvites or function() return 0 end,
	}
end

--##############################################################################
-- C_EventUtils.IsEventValid  (used by the Ping module). MINIMAP_PING is a
-- valid event on 3.3.5a, so treating events as valid is correct here.
--##############################################################################

if not _G.C_EventUtils then
	_G.C_EventUtils = {
		IsEventValid = function() return true end,
	}
end

--##############################################################################
-- C_Map  (coordinates module). 3.3.5a returns x,y directly from the global
-- GetPlayerMapPosition, and has no uiMapIDs, so we fake a map id and adapt the
-- return shape to the { x =, y = } table the retail code expects.
--##############################################################################

if not _G.C_Map then
	local GetPlayerMapPosition = _G.GetPlayerMapPosition
	local SetMapToCurrentZone = _G.SetMapToCurrentZone

	_G.C_Map = {
		GetBestMapForUnit = function()
			return 1 -- non-nil sentinel so the caller proceeds to fetch coords
		end,
		GetPlayerMapPosition = function(_, unit)
			unit = unit or "player"
			local x, y = GetPlayerMapPosition(unit)
			-- If the world map isn't synced to the current zone we get 0,0.
			-- Re-sync it (only while the map is closed, to avoid disrupting a
			-- player browsing the map) and try once more.
			if (not x or (x == 0 and y == 0)) and SetMapToCurrentZone
					and not (WorldMapFrame and WorldMapFrame:IsShown()) then
				SetMapToCurrentZone()
				x, y = GetPlayerMapPosition(unit)
			end
			if not x or (x == 0 and y == 0) then
				return nil
			end
			return { x = x, y = y }
		end,
	}
end

--##############################################################################
-- securecallfunction  (used by the modern CallbackHandler-1.0)
--##############################################################################

if not _G.securecallfunction then
	_G.securecallfunction = function(func, ...)
		return func(...)
	end
end

--##############################################################################
-- Settings  (retail canvas options API -> 3.3.5a InterfaceOptions panels)
--
-- The bundled AceConfigDialog-3.0 is the retail 12.0 build and registers its
-- panels exclusively through Settings.RegisterCanvasLayoutCategory et al. We
-- bridge those to the old InterfaceOptions_AddCategory system so that option
-- registration succeeds (and thus module loading is never aborted) and the
-- panel opens from the Blizzard interface options / slash command.
--##############################################################################

if not _G.Settings then
	local categoriesByID = {}

	local function addPanel(frame, name, parentName)
		frame.name = name
		if parentName then
			frame.parent = parentName
		end
		if _G.InterfaceOptions_AddCategory then
			_G.InterfaceOptions_AddCategory(frame)
		end
	end

	_G.Settings = {
		GetCategory = function(id)
			return categoriesByID[id]
		end,
		RegisterCanvasLayoutCategory = function(frame, name)
			return { ID = name, frame = frame, name = name }
		end,
		RegisterCanvasLayoutSubcategory = function(category, frame, name)
			local sub = { ID = name, frame = frame, name = name, parent = category }
			categoriesByID[name] = sub
			addPanel(frame, name, category and (category.name or category.ID))
			return sub
		end,
		RegisterAddOnCategory = function(category)
			categoriesByID[category.ID] = category
			addPanel(category.frame, category.name or category.ID,
				category.parent and (category.parent.name or category.parent.ID))
		end,
		OpenToCategory = function(id)
			local category = categoriesByID[id]
			local target = (category and category.frame) or id
			if _G.InterfaceOptionsFrame_OpenToCategory then
				-- Known 3.3.5a quirk: the first call only expands the tree, so
				-- call twice to actually select and show the panel.
				pcall(_G.InterfaceOptionsFrame_OpenToCategory, target)
				pcall(_G.InterfaceOptionsFrame_OpenToCategory, target)
			end
		end,
	}
end

--##############################################################################
-- Mixin / CreateFromMixins / BackdropTemplateMixin
--##############################################################################

if not _G.Mixin then
	function _G.Mixin(object, ...)
		for i = 1, select("#", ...) do
			local mixin = select(i, ...)
			if type(mixin) == "table" then
				for k, v in pairs(mixin) do
					object[k] = v
				end
			end
		end
		return object
	end
end

if not _G.CreateFromMixins then
	function _G.CreateFromMixins(...)
		return _G.Mixin({}, ...)
	end
end

-- 3.3.5a frames have SetBackdrop natively, so an empty mixin is enough to keep
-- Mixin(frame, BackdropTemplateMixin) calls harmless. The "BackdropTemplate"
-- inherited frame itself is registered as a virtual template in Compat.xml.
if _G.BackdropTemplateMixin == nil then
	_G.BackdropTemplateMixin = {}
end

--##############################################################################
-- MinimapCompassTexture  (retail-only frame the rotate/north-tag code pokes)
--##############################################################################

if not _G.MinimapCompassTexture then
	local compass = CreateFrame("Frame")
	compass:Hide()
	_G.MinimapCompassTexture = compass
end

--##############################################################################
-- No-op frame methods that don't exist on 3.3.5a.
--
-- Methods are added to the shared method tables (__index) of the Frame, Button
-- and Minimap widget types, which covers every frame SexyMap touches. They are
-- only added when missing, so nothing real is overwritten.
--##############################################################################

-- Real replacement methods that some retail code / the bundled AceGUI expect.
local realMethods = {
	SetShown = function(self, shown)
		if shown then self:Show() else self:Hide() end
	end,
	SetSize = function(self, width, height)
		self:SetWidth(width)
		self:SetHeight(height)
	end,
}

local function getIndex(object)
	local mt = getmetatable(object)
	local index = mt and mt.__index
	if type(index) == "table" then
		return index
	end
end

local function addNoops(object, methods)
	local index = getIndex(object)
	if index then
		for i = 1, #methods do
			local name = methods[i]
			if index[name] == nil then
				index[name] = noop
			end
		end
	end
end

local function addReal(object, methods)
	local index = getIndex(object)
	if index then
		for name, fn in pairs(methods) do
			if index[name] == nil then
				index[name] = fn
			end
		end
	end
end

local genericNoops = {
	"SetFixedFrameStrata",
	"SetFixedFrameLevel",
	"SetIgnoreParentScale",
	"SetPropagateMouseClicks",
	"SetPassThroughButtons",
}

local minimapNoops = {
	"SetArchBlobRingScalar",
	"SetArchBlobRingAlpha",
	"SetArchBlobInsideAlpha",
	"SetArchBlobOutsideAlpha",
	"SetQuestBlobRingScalar",
	"SetQuestBlobRingAlpha",
	"SetQuestBlobInsideAlpha",
	"SetQuestBlobOutsideAlpha",
	"SetStaticPOIArrowTexture",
	"SetPOIArrowTexture",
}

local scratchFrame = CreateFrame("Frame")
local scratchButton = CreateFrame("Button")
local scratchTexture = scratchFrame:CreateTexture()
local scratchFontString = scratchFrame:CreateFontString()

addNoops(scratchFrame, genericNoops)
addNoops(scratchButton, genericNoops)
addNoops(Minimap, genericNoops)
addNoops(Minimap, minimapNoops)

-- SetShown / SetSize were added after 3.3.5a; give every relevant widget type a
-- working implementation (only if the client doesn't already provide one).
addReal(scratchFrame, realMethods)
addReal(scratchButton, realMethods)
addReal(Minimap, realMethods)
addReal(scratchTexture, realMethods)
addReal(scratchFontString, realMethods)
