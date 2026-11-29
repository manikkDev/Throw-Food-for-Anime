--!strict
-- glow_down.luau - the whole game's glow a little lower (owner, 2026-11-30: "the items which glow like lantern vfx
-- and other stuffs, they are glowing a lot and make my character glow too, we can't see properly; reduce them all a
-- lil"). Rerunnable: it writes TARGETS, and remembers every light's original brightness once (attribute
-- `GlowBase`), so a rerun never dims twice. Run in Studio edit mode.
--
--   Lighting.MapBloom  Intensity 0.50 -> 0.38, Threshold 0.92 -> 0.98. Bloom is what made the character glow: under a
--                      threshold below 1, white cloth and skin in the sun bloomed with the lanterns' Neon. 0.98 still
--                      lets Neon, lanterns and effects shine; ordinary lit surfaces mostly stop blooming.
--   every PointLight / SpotLight / SurfaceLight in Workspace: LIGHT_KEEP of its original brightness (the lamps next
--                      to a player lit them up). Effects, Neon colours and particles are not touched here: the bloom
--                      change is most of what makes them glare.
--
-- Dry run: `_G.GlowDown = { apply = false }`.

local BLOOM_INTENSITY = 0.38
local BLOOM_THRESHOLD = 0.98
local LIGHT_KEEP = 0.85

local options = (_G :: any).GlowDown or {}
local apply = options.apply ~= false

local lighting = game:GetService("Lighting")
local bloom = lighting:FindFirstChild("MapBloom")
local report = {}
if bloom and bloom:IsA("BloomEffect") then
	table.insert(
		report,
		`MapBloom Intensity {bloom.Intensity} -> {BLOOM_INTENSITY}, Threshold {bloom.Threshold} -> {BLOOM_THRESHOLD}`
	)
	if apply then
		bloom.Intensity = BLOOM_INTENSITY
		bloom.Threshold = BLOOM_THRESHOLD
	end
else
	table.insert(report, "no Lighting.MapBloom")
end

local lights = 0
for _, item in workspace:GetDescendants() do
	if item:IsA("PointLight") or item:IsA("SpotLight") or item:IsA("SurfaceLight") then
		lights += 1
		local base = item:GetAttribute("GlowBase")
		if typeof(base) ~= "number" then
			base = item.Brightness
			if apply then
				item:SetAttribute("GlowBase", base)
			end
		end
		if apply then
			item.Brightness = (base :: number) * LIGHT_KEEP
		end
	end
end
table.insert(report, `{lights} lights at {LIGHT_KEEP} of their original brightness`)

local text = (if apply then "glow_down: " else "glow_down (dry run): ") .. table.concat(report, "; ")
print(text)
return text
