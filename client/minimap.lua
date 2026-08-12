-- Squares off the minimap and reports its exact on-screen rect to the NUI so
-- the frame, location bar and pods line up with it at any resolution.
--
-- The stock health and armour bars are drawn by the game's minimap scaleform,
-- which is why no combination of HideHudComponentThisFrame removes them. The
-- fix is stream/minimap.gfx, a replacement scaleform without those bars, which
-- the game picks up automatically from the stream folder.

local patched = false
local dictLoaded = false

-- The NUI viewport is normally the same size as the screen, but not on every
-- setup, so the page reports its own size and geometry is scaled into it.
local nuiWidth, nuiHeight = 1920.0, 1080.0

local function loadSquaremap()
    if dictLoaded then return true end

    RequestStreamedTextureDict('squaremap', false)

    local waited = 0
    while not HasStreamedTextureDictLoaded('squaremap') do
        Wait(100)
        waited = waited + 100
        if waited >= 5000 then
            print('[lwk_hud] squaremap texture dict timed out')
            return false
        end
    end

    SetMinimapClipType(0)
    AddReplaceTexture('platform:/textures/graphics', 'radarmasksm',
        'squaremap', 'radarmasksm')
    AddReplaceTexture('platform:/textures/graphics', 'radarmask1g',
        'squaremap', 'radarmasksm')

    dictLoaded = true
    return true
end

-- Ultrawide pushes the minimap inward; this pulls it back to the screen edge.
local function baseOffset()
    local aspect = GetAspectRatio(false)
    if aspect > (1920.0 / 1080.0) then
        return ((1920.0 / 1080.0 - aspect) / 3.6) - 0.008, aspect
    end
    return 0.0, aspect
end

local function offsets()
    local resX, resY = GetActiveScreenResolution()
    local off = HudSettings or {}
    return (off.mapOffX or 0.0) / resX, (off.mapOffY or 0.0) / resY
end

local function applyComponentPositions()
    local normX, normY = offsets()
    local base = baseOffset()

    SetMinimapClipType(0)
    SetMinimapComponentPosition('minimap', 'L', 'B',
        0.0 + base + normX, -0.047 + normY, 0.1638, 0.183)
    SetMinimapComponentPosition('minimap_mask', 'L', 'B',
        0.0 + base + normX, 0.0 + normY, 0.128, 0.20)
    SetMinimapComponentPosition('minimap_blur', 'L', 'B',
        -0.01 + base + normX, 0.025 + normY, 0.262, 0.300)
end

-- Geometry maths ported from minimal-hud (github.com/ThatMadCap/minimal-hud)
-- by way of cx-hud; the magic divisors are the game's own minimap proportions.
local function minimapGeometry()
    SetBigmapActive(false, false)

    local resX, resY = GetActiveScreenResolution()
    local base, aspect = baseOffset()
    local offX, offY = offsets()

    SetScriptGfxAlign(string.byte('L'), string.byte('B'))
    local rawX, rawY = GetScriptGfxPosition(0.0, -0.227888)
    ResetScriptGfxAlign()

    local geo = {
        left = (rawX + base + offX) * resX,
        top = (rawY + offY) * resY,
        width = resX / (3.48 * aspect),
        height = resY / 5.55
    }

    local sx = nuiWidth / resX
    local sy = nuiHeight / resY
    geo.left, geo.width = geo.left * sx, geo.width * sx
    geo.top, geo.height = geo.top * sy, geo.height * sy

    return geo
end

local function pushGeometry()
    SendNUIMessage({ action = 'minimap', geo = minimapGeometry() })
end

local function patch()
    if not loadSquaremap() then return end

    applyComponentPositions()
    SetBlipAlpha(GetNorthRadarBlip(), 0)

    -- Toggling the bigmap forces the scaleform to re-read the new component
    -- positions; without it the mask stays where it was.
    SetBigmapActive(true, false)
    Wait(0)
    SetBigmapActive(false, false)

    patched = true
    pushGeometry()
end

-- Re-apply now rather than waiting for the watchdog tick, so dragging the MAP
-- sliders in /hud moves the minimap immediately.
function HudPatchMinimap()
    patched = false
    CreateThread(function()
        Wait(0)
        if not patched then patch() end
    end)
end

function HudPushMinimapGeometry()
    if patched then pushGeometry() end
end

RegisterNUICallback('viewport', function(data, cb)
    local w, h = tonumber(data.width), tonumber(data.height)
    if w and h and w > 0 and h > 0 then
        nuiWidth, nuiHeight = w, h
        if patched then pushGeometry() end
    end
    cb('ok')
end)

-- Safezone and resolution changes move the minimap, so re-patch when they do.
CreateThread(function()
    local lastSafe = GetSafeZoneSize()
    local lastX, lastY = GetActiveScreenResolution()

    while true do
        if not patched then
            patch()
        else
            local safe = GetSafeZoneSize()
            local resX, resY = GetActiveScreenResolution()

            if math.abs(safe - lastSafe) > 0.001 or resX ~= lastX or resY ~= lastY then
                lastSafe, lastX, lastY = safe, resX, resY
                patched = false
            end
        end

        Wait(2000)
    end
end)

-- The bigmap (expanded radar) breaks the square mask, so keep it off.
CreateThread(function()
    while true do
        SetBigmapActive(false, false)
        Wait(1000)
    end
end)
