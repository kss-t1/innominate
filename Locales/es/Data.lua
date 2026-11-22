-- Spanish (esES and esMX): the dungeon, attunement and recipe data, and the forevercommunity.org export and import (DataAttunements.lua, DataDungeons.lua, DataRecipes.lua, CommunityExport.lua, CommunityImport.lua, TabExportAll.lua, TabImport.lua).
-- Keys are the English strings exactly as the code writes them; the
-- values keep their %-placeholders in the same order. How, and the words
-- to use: docs/localization.md and docs/localization-glossary.md.
-- tests/guild/check_locale.js --area Data checks this file.

local _, ns = ...
local ES = ns.Locale.es

-- Dungeons, battlegrounds and raids (DataDungeons.lua, DataAttunements.lua,
-- and the raid title suggestions in Raids.lua): the Spanish client's
-- names. Forever's new ones and names that read the same in Spanish
-- (Gnomeregan, Scholomance, Naxxramas...) have no entry and show as they
-- are.
ES["Ragefire Chasm"] = "Sima Ígnea"
ES["Deadmines"] = "Minas de la Muerte"
ES["Wailing Caverns"] = "Cuevas de los Lamentos"
ES["Shadowfang Keep"] = "Castillo de Colmillo Oscuro"
ES["Blackfathom Deeps"] = "Cavernas de Brazanegra"
ES["Stormwind Stockade"] = "Las Mazmorras de Ventormenta"
ES["Razorfen Kraul"] = "Horado Rajacieno"
ES["Scarlet Monastery: Graveyard"] = "Monasterio Escarlata: Cementerio"
ES["Scarlet Monastery: Library"] = "Monasterio Escarlata: Biblioteca"
ES["Scarlet Monastery: Armory"] = "Monasterio Escarlata: Armería"
ES["Scarlet Monastery: Cathedral"] = "Monasterio Escarlata: Catedral"
ES["Razorfen Downs"] = "Zahúrda Rajacieno"
ES["Sunken Temple"] = "El Templo de Atal'Hakkar"
ES["Blackrock Depths"] = "Profundidades de Roca Negra"
ES["Lower Blackrock Spire"] = "Cumbre de Roca Negra Inferior"
ES["Upper Blackrock Spire"] = "Cumbre de Roca Negra Superior"
ES["Dire Maul"] = "La Masacre"
ES["Dire Maul: Warpwood Quarter (East)"] = "La Masacre: Barrio Alabeo (Este)"
ES["Dire Maul: Capital Gardens (West)"] = "La Masacre: Jardines de la Capital (Oeste)"
ES["Dire Maul: Gordok Commons (North)"] = "La Masacre: Ejido Gordok (Norte)"
ES["Stratholme: Live (Main Gate)"] = "Stratholme: Vivos (Puerta principal)"
ES["Stratholme: Undead (Service Gate)"] = "Stratholme: No-muertos (Entrada de servicio)"
ES["Warsong Gulch"] = "Garganta Grito de Guerra"
ES["Arathi Basin"] = "Cuenca de Arathi"
ES["Alterac Valley"] = "Valle de Alterac"
ES["Molten Core"] = "Núcleo de Magma"
ES["Onyxia's Lair"] = "Guarida de Onyxia"
ES["Blackwing Lair"] = "Guarida Alanegra"
ES["Ruins of Ahn'Qiraj"] = "Ruinas de Ahn'Qiraj"
ES["Temple of Ahn'Qiraj"] = "Templo de Ahn'Qiraj"
