local ADDON, H = ...
-- Registered last: every holiday file has added its event types and guild achievements by now
local API = H.API
if not API then return end
local MOD = H.MOD

API.RegisterModule({
  id = MOD, nameKey = "HOL_MOD", version = 1, addon = "GuildEventManager_Holidays",
  requires = { api = 7 },
  areas = { "pvp", "pve" },
  eventTypes = H.TYPES,
  guildAchievements = H.GACH,
  about = { descKey = "HOL_ABOUT", points = { "HOL_ABOUT_1", "HOL_ABOUT_2", "HOL_ABOUT_3" }, get = "CurseForge: GuildEventManager Holidays" },
})
