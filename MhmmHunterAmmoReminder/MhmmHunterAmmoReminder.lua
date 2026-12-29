-- MhmmHunterAmmoReminder: shows an icon of your equipped ammo, with the remaining
-- count, glowing, whenever that count drops below a configurable threshold.

local ADDON = ...

local AMMO_SLOT = 0   -- INVSLOT_AMMO
local RANGED_SLOT = 18
local BASE_SIZE = 48 -- icon size in pixels at 100% scale
local FALLBACK_ICON = "Interface\\Icons\\INV_Ammo_Arrow_02"
local ICON_INSET = 2 -- icon art sits this many pixels inside the border
local PLAIN_QUALITY = 1 -- border colour (Common/white) when rarity is hidden
local DEFAULTS = {
    showRarity = true, -- colour the border by the ammo's rarity
    locked = false,
    scale = 100, -- percent, 0-200
    threshold = 200, -- warn when ammo count is below this
    onlyHunter = true,
    point = { "CENTER", "CENTER", 0, -150 },
}

-- Session-only (not saved): force the icon to show, glowing, regardless of ammo.
local testMode = false

local GetItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant

local db
local icon, lockButton
local optionsRefresh, createOptionsPanel, openOptions -- defined in the options section

local function copyDefaults(src, dst)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            copyDefaults(v, dst[k])
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
end

local function say(msg) print("|cff33ff99Mhmm Hunter Ammo Reminder:|r " .. msg) end

---------------------------------------------------------------------------
-- Icon frame
---------------------------------------------------------------------------

local function pulseAnim(region, lowAlpha)
    local ag = region:CreateAnimationGroup()
    ag:SetLooping("BOUNCE")
    local a = ag:CreateAnimation("Alpha")
    a:SetFromAlpha(1)
    a:SetToAlpha(lowAlpha)
    a:SetDuration(0.5)
    return ag
end

local function setBorderQuality(frame, quality)
    local r, g, b = 1, 1, 1
    local color = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    if color then r, g, b = color.r, color.g, color.b end
    frame.border:SetVertexColor(r, g, b)
end

-- The border lives on its own child frame so it draws over the glow's child
-- frame (child frames draw over their parent's textures).
local function addBorder(frame)
    local host = CreateFrame("Frame", nil, frame)
    host:SetAllPoints(frame)
    host:SetFrameLevel(frame:GetFrameLevel() + 3)
    frame.border = host:CreateTexture(nil, "OVERLAY", nil, 6)
    frame.border:SetAllPoints(frame)
    frame.border:SetTexture("Interface\\Common\\WhiteIconFrame")
    setBorderQuality(frame, nil)
end

local function createIcon()
    local f = CreateFrame("Frame", "MhmmHunterAmmoReminderIcon", UIParent)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")

    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetPoint("TOPLEFT", ICON_INSET, -ICON_INSET)
    f.icon:SetPoint("BOTTOMRIGHT", -ICON_INSET, ICON_INSET)
    f.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    addBorder(f)

    -- Glow: pulsing additive border around the icon. The glow art is lopsided
    -- and oversized, so it lives in a clipping frame the size of the icon.
    f.glowClip = CreateFrame("Frame", nil, f)
    f.glowClip:SetAllPoints(f)
    if f.glowClip.SetClipsChildren then f.glowClip:SetClipsChildren(true) end
    local glowHost = CreateFrame("Frame", nil, f.glowClip)
    glowHost:SetAllPoints(f.glowClip)
    f.glow = glowHost:CreateTexture(nil, "OVERLAY")
    f.glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    f.glow:SetBlendMode("ADD")
    f.glow:SetPoint("CENTER")
    f.glow:SetVertexColor(0.4, 1, 0.2)
    f.glow:Hide()
    f.glowAnim = pulseAnim(f.glow, 0.25)

    -- Shine: soft inner flash pulsing with the border.
    f.shine = f:CreateTexture(nil, "OVERLAY")
    f.shine:SetAllPoints()
    f.shine:SetColorTexture(0.5, 1, 0.3, 0.3)
    f.shine:SetBlendMode("ADD")
    f.shine:Hide()
    f.shineAnim = pulseAnim(f.shine, 0.1)

    -- Round the glow and shine so they stay inside the border's corners.
    if f.CreateMaskTexture and f.glow.AddMaskTexture then
        local function maskFor(host, region)
            local mask = host:CreateMaskTexture()
            mask:SetTexture("Interface\\Common\\common-iconmask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            mask:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
            mask:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 1)
            region:AddMaskTexture(mask)
        end
        maskFor(glowHost, f.glow)
        maskFor(f, f.shine)
    end

    -- Remaining ammo count.
    f.count = f:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    f.count:SetPoint("BOTTOMRIGHT", -2, 2)

    -- Label shown while unlocked.
    f.label = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.label:SetPoint("CENTER")
    f.label:SetText("Ammo")
    f.label:Hide()

    f:SetScript("OnDragStart", function(self)
        if db.locked then return end
        self:StartMoving()
    end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relPoint, x, y = self:GetPoint(1)
        db.point = { point, relPoint, x, y }
    end)

    -- Hover highlight.
    f.highlight = f:CreateTexture(nil, "HIGHLIGHT")
    f.highlight:SetAllPoints()
    f.highlight:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
    f.highlight:SetBlendMode("ADD")

    -- Ammo tooltip on hover.
    f:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if GameTooltip:SetInventoryItem("player", AMMO_SLOT) then
            GameTooltip:Show()
        else
            GameTooltip:Hide() -- no ammo equipped (placeholder icon)
        end
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)

    return f
end

local function setGlow(f, on)
    if on then
        if not f.glow:IsShown() then
            f.glow:Show() f.shine:Show()
            f.glowAnim:Play() f.shineAnim:Play()
        end
    elseif f.glow:IsShown() then
        f.glowAnim:Stop() f.shineAnim:Stop()
        f.glow:Hide() f.shine:Hide()
    end
end

-- Slider says 0-200%; the game rejects a scale of exactly 0, so 0% is clamped
-- to 1% (effectively invisible).
local function effectiveScale()
    return math.max(db.scale, 1) / 100
end

local function layout()
    icon:SetSize(BASE_SIZE, BASE_SIZE)
    icon.glow:SetSize(BASE_SIZE * 1.9, BASE_SIZE * 1.9)
    icon:SetScale(effectiveScale())
    icon:ClearAllPoints()
    local p = db.point
    icon:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    icon:EnableMouse(true) -- needed for the tooltip; dragging is gated by db.locked

    lockButton:ClearAllPoints()
    lockButton:SetPoint("TOP", icon, "BOTTOM", 0, -20)
    lockButton:SetShown(not db.locked)
end

-- Changes scale while keeping the icon's centre where it is on screen.
local function setScale(pct)
    pct = math.max(0, math.min(200, math.floor(pct + 0.5)))
    if db.scale == pct then return end
    local x, y = icon:GetCenter()
    if x then
        local newScale = math.max(pct, 1) / 100
        local oldScale = icon:GetScale()
        db.point = { "CENTER", "BOTTOMLEFT", x * oldScale / newScale, y * oldScale / newScale }
    end
    db.scale = pct
    layout()
end

---------------------------------------------------------------------------
-- State
---------------------------------------------------------------------------

-- Weapon item subclasses that consume ammo: bow, gun, crossbow.
local AMMO_WEAPONS = { [2] = true, [3] = true, [18] = true }

-- True if the equipped ranged weapon uses ammo (so an empty ammo slot is a problem).
local function usesAmmo()
    local id = GetInventoryItemID("player", RANGED_SLOT)
    if not id or not GetItemInfoInstant then return false end
    local _, _, _, _, _, classID, subClassID = GetItemInfoInstant(id)
    return classID == 2 and AMMO_WEAPONS[subClassID] == true
end

local function update()
    if not db then return end
    if db.onlyHunter and select(2, UnitClass("player")) ~= "HUNTER" then
        icon:Hide() lockButton:Hide()
        return
    end

    local tex = GetInventoryItemTexture("player", AMMO_SLOT)
    local count = tex and (GetInventoryItemCount("player", AMMO_SLOT) or 0) or 0
    icon.label:SetShown(not db.locked)
    setBorderQuality(icon, tex and db.showRarity and GetInventoryItemQuality("player", AMMO_SLOT) or PLAIN_QUALITY)

    if testMode then
        icon:Show()
        icon.icon:SetTexture(tex or FALLBACK_ICON)
        icon.icon:SetDesaturated(false)
        icon.icon:SetAlpha(1)
        icon.count:SetText(count)
        setGlow(icon, true)
    elseif (tex and count < db.threshold) or (not tex and usesAmmo()) then
        -- Low (or no) ammo for the equipped ranged weapon: show it glowing.
        icon:Show()
        icon.icon:SetTexture(tex or FALLBACK_ICON)
        icon.icon:SetDesaturated(false)
        icon.icon:SetAlpha(1)
        icon.count:SetText(count)
        setGlow(icon, true)
    elseif not db.locked then
        -- Unlocked: keep a dimmed placeholder visible so the icon can be positioned.
        icon:Show()
        icon.icon:SetTexture(tex or FALLBACK_ICON)
        icon.icon:SetDesaturated(true)
        icon.icon:SetAlpha(0.5)
        icon.count:SetText(tex and count or "")
        setGlow(icon, false)
    else
        if GameTooltip:IsOwned(icon) then GameTooltip:Hide() end
        icon:Hide()
        setGlow(icon, false)
    end
end

---------------------------------------------------------------------------
-- Setup, events, slash commands
---------------------------------------------------------------------------

local function createLockButton()
    local b = CreateFrame("Button", "MhmmHunterAmmoReminderLockButton", UIParent, "UIPanelButtonTemplate")
    b:SetSize(120, 24)
    b:SetText("Lock position")
    b:SetPoint("TOP", icon, "BOTTOM", 0, -20)
    b:SetScript("OnClick", function()
        db.locked = true
        layout() update()
        say("locked. Use /mhmmammo unlock to move again.")
    end)
    return b
end

---------------------------------------------------------------------------
-- Options panel (Esc > Options > AddOns)
---------------------------------------------------------------------------

local PANEL_NAME = "Mhmm Hunter Ammo Reminder"
local optionsCategory

function optionsRefresh() end -- replaced once the panel exists

function createOptionsPanel()
    local panel = CreateFrame("Frame")
    panel.name = PANEL_NAME

    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText(PANEL_NAME)

    -- Everything is placed from the panel's top-left so edges line up:
    -- controls at x=16 (sliders x=20, as their bar has a small inset).
    local function place(frame, x, y)
        frame:SetPoint("TOPLEFT", panel, "TOPLEFT", x, y)
    end

    local refreshing = false

    local slider = CreateFrame("Slider", "MhmmHunterAmmoReminderScaleSlider", panel, "OptionsSliderTemplate")
    place(slider, 20, -110)
    slider:SetWidth(260)
    slider:SetMinMaxValues(0, 200)
    slider:SetValueStep(1)
    if slider.SetObeyStepOnDrag then slider:SetObeyStepOnDrag(true) end
    _G[slider:GetName() .. "Low"]:SetText("0%")
    _G[slider:GetName() .. "High"]:SetText("200%")
    local sliderText = _G[slider:GetName() .. "Text"]
    slider:SetScript("OnValueChanged", function(_, value)
        if refreshing then return end
        setScale(value)
        sliderText:SetText("Icon scale: " .. db.scale .. "%")
    end)

    local thresh = CreateFrame("Slider", "MhmmHunterAmmoReminderThresholdSlider", panel, "OptionsSliderTemplate")
    place(thresh, 20, -210)
    thresh:SetWidth(260)
    thresh:SetMinMaxValues(10, 2000)
    thresh:SetValueStep(10)
    if thresh.SetObeyStepOnDrag then thresh:SetObeyStepOnDrag(true) end
    _G[thresh:GetName() .. "Low"]:SetText("10")
    _G[thresh:GetName() .. "High"]:SetText("2000")
    local threshText = _G[thresh:GetName() .. "Text"]
    thresh:SetScript("OnValueChanged", function(_, value)
        if refreshing then return end
        db.threshold = math.floor(value + 0.5)
        threshText:SetText("Warn when ammo is below: " .. db.threshold)
        update()
    end)

    local lock = CreateFrame("CheckButton", "MhmmHunterAmmoReminderLockCheck", panel, "UICheckButtonTemplate")
    place(lock, 16, -48)
    _G[lock:GetName() .. "Text"]:SetText("Lock icon position")
    lock:SetScript("OnClick", function(self)
        db.locked = self:GetChecked() and true or false
        layout() update()
    end)

    local rarity = CreateFrame("CheckButton", "MhmmHunterAmmoReminderRarityCheck", panel, "UICheckButtonTemplate")
    place(rarity, 16, -256)
    _G[rarity:GetName() .. "Text"]:SetText("Show ammo rarity on the icon border")
    rarity:SetScript("OnClick", function(self)
        db.showRarity = self:GetChecked() and true or false
        update()
    end)

    local reset = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    reset:SetSize(160, 24)
    reset:SetText("Reset position and scale")
    place(reset, 20, -150)
    reset:SetScript("OnClick", function()
        db.point = CopyTable(DEFAULTS.point)
        db.scale = DEFAULTS.scale
        layout() optionsRefresh()
    end)

    function optionsRefresh()
        refreshing = true
        slider:SetValue(db.scale)
        thresh:SetValue(db.threshold)
        refreshing = false
        sliderText:SetText("Icon scale: " .. db.scale .. "%")
        threshText:SetText("Warn when ammo is below: " .. db.threshold)
        lock:SetChecked(db.locked)
        rarity:SetChecked(db.showRarity)
    end
    panel:SetScript("OnShow", optionsRefresh)

    if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
        optionsCategory = Settings.RegisterCanvasLayoutCategory(panel, PANEL_NAME)
        Settings.RegisterAddOnCategory(optionsCategory)
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(panel)
        optionsCategory = panel
    end
end

function openOptions()
    if Settings and Settings.OpenToCategory and optionsCategory and optionsCategory.GetID then
        Settings.OpenToCategory(optionsCategory:GetID())
    elseif InterfaceOptionsFrame_OpenToCategory and optionsCategory then
        InterfaceOptionsFrame_OpenToCategory(optionsCategory)
        InterfaceOptionsFrame_OpenToCategory(optionsCategory) -- first call can miss
    else
        say("open Esc > Options > AddOns > " .. PANEL_NAME)
    end
end

local frame = CreateFrame("Frame")
local EVENTS = {
    "PLAYER_ENTERING_WORLD",
    "UNIT_INVENTORY_CHANGED",
    "PLAYER_EQUIPMENT_CHANGED",
    "BAG_UPDATE",
}
local ticker

-- Stay idle (no events, no timer) on classes the addon has nothing to show.
local function applyActive()
    local active = not db.onlyHunter or select(2, UnitClass("player")) == "HUNTER"
    if active and not ticker then
        for _, event in ipairs(EVENTS) do frame:RegisterEvent(event) end
        -- Ammo is consumed as you shoot; poll as a backstop for missed events.
        ticker = C_Timer.NewTicker(0.5, update)
    elseif not active and ticker then
        for _, event in ipairs(EVENTS) do frame:UnregisterEvent(event) end
        ticker:Cancel()
        ticker = nil
    end
    update()
end

frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= ADDON then return end
        MhmmHunterAmmoReminderDB = MhmmHunterAmmoReminderDB or {}
        db = MhmmHunterAmmoReminderDB
        copyDefaults(DEFAULTS, db)

        icon = createIcon()
        lockButton = createLockButton()
        layout()
        createOptionsPanel()

        self:UnregisterEvent("ADDON_LOADED")
        self:RegisterEvent("PLAYER_LOGIN")
    elseif event == "PLAYER_LOGIN" then
        applyActive()
        return
    end
    update()
end)

SLASH_MHMMHUNTERAMMOREMINDER1 = "/mhmmammo"
SlashCmdList.MHMMHUNTERAMMOREMINDER = function(msg)
    if not db then return end
    local cmd, arg = msg:match("^(%S*)%s*(.-)$")
    cmd = cmd:lower()
    if cmd == "lock" then
        db.locked = true layout() update() say("locked.")
    elseif cmd == "unlock" then
        db.locked = false layout() update() say("unlocked - drag the icon, then click Lock.")
    elseif cmd == "scale" then
        local n = tonumber(arg)
        if n and n >= 0 and n <= 200 then
            setScale(n)
            optionsRefresh()
            say("scale " .. db.scale .. "%")
        else
            say("usage: /mhmmammo scale 0-200 (100 = default)")
        end
    elseif cmd == "threshold" or cmd == "low" then
        local n = tonumber(arg)
        if n and n >= 1 and n <= 99999 then
            db.threshold = math.floor(n + 0.5)
            update() optionsRefresh()
            say("warning when ammo is below " .. db.threshold)
        else
            say("usage: /mhmmammo threshold <number> (default " .. DEFAULTS.threshold .. ")")
        end
    elseif cmd == "rarity" then
        local a = arg:lower()
        if a == "on" then db.showRarity = true
        elseif a == "off" then db.showRarity = false
        else db.showRarity = not db.showRarity end
        update() optionsRefresh()
        say(db.showRarity and "border shows ammo rarity." or "border is plain (no rarity colour).")
    elseif cmd == "options" or cmd == "config" then
        openOptions()
    elseif cmd == "reset" then
        db.point = CopyTable(DEFAULTS.point)
        layout() say("position reset.")
    elseif cmd == "test" then
        testMode = not testMode update()
        say(testMode and "test mode ON - icon forced visible (resets on reload)." or "test mode off.")
    elseif cmd == "status" then
        say(("class=%s locked=%s threshold=%d ammo tex=%s count=%s usesAmmo=%s"):format(
            select(2, UnitClass("player")), tostring(db.locked), db.threshold,
            tostring(GetInventoryItemTexture("player", AMMO_SLOT)),
            tostring(GetInventoryItemCount("player", AMMO_SLOT)), tostring(usesAmmo())))
    elseif cmd == "all" then
        db.onlyHunter = not db.onlyHunter applyActive()
        say(db.onlyHunter and "only active on Hunters." or "active on all classes (for testing).")
    else
        say("/mhmmammo options | unlock | lock | scale <0-200> | threshold <n> | rarity [on|off] | reset | test | status | all")
    end
end
