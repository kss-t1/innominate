-- Spanish (esES and esMX): the shared copy, the Guild Manager, the Settings tab and the Addon Audit (Config.lua, TabManager.lua, TabSettings.lua, TabAddonAudit.lua).
-- Keys are the English strings exactly as the code writes them; the
-- values keep their %-placeholders in the same order. How, and the words
-- to use: docs/localization.md and docs/localization-glossary.md.
-- tests/guild/check_locale.js --area Config checks this file.

local _, ns = ...
local ES = ns.Locale.es

-- Settings: Language (TabSettings.lua)
ES["Language"] = "Idioma"
ES["Automatic"] = "Automático"
ES["Language: %s"] = "Idioma: %s"
ES["/reload applies it everywhere"] = "/reload lo aplica en todo"
ES["Tabs drawn after the change follow it; type /reload to apply it everywhere."] = "Las pestañas que se dibujen después del cambio lo siguen; escribe /reload para aplicarlo en todas partes."
ES["The game client's language: Spanish on a Spanish client (esES or esMX), English on any other."] = "El idioma del cliente del juego: español en un cliente en español (esES o esMX), inglés en cualquier otro."
ES["The addon in English, whatever the client's language."] = "El addon en inglés, sea cual sea el idioma del cliente."
ES["The addon in Spanish, whatever the client's language."] = "El addon en español, sea cual sea el idioma del cliente."

-- The shared copy's refusals (Config.lua): the reasons a change is refused
ES["The guild roster hasn't loaded yet. Try again in a moment."] = "La lista de la hermandad aún no ha cargado. Inténtalo en un momento."
ES["Waiting for the guild roster to show a change in rank."] = "Esperando a que la lista de la hermandad muestre un cambio de rango."
ES["Only the Guild Master can change these settings."] = "Solo el maestro de la hermandad puede cambiar estas opciones."
ES["That isn't a guild member."] = "Ese jugador no es miembro de la hermandad."
ES["That isn't a role."] = "Eso no es un rol."
ES["You can't set other members' roles."] = "No puedes asignar el rol de otros miembros."
ES["The Guild Master has turned off setting your own role."] = "El maestro de la hermandad no permite elegir tu propio rol."
ES["You can't build raid groups."] = "No puedes organizar grupos de banda."
ES["Raid groups are numbered 1 to 9."] = "Los grupos de banda van numerados del 1 al 9."
ES["A raid group holds 1 to 40 players."] = "Un grupo de banda admite de 1 a 40 jugadores."
ES["That raid group has more members than places."] = "Ese grupo de banda tiene más miembros que plazas."
ES["That raid group couldn't be read."] = "No se pudo leer ese grupo de banda."
ES["Someone else has just made raid group %d."] = "Otro jugador acaba de crear el grupo de banda %d."
ES["Someone else has changed raid group %d since you opened it."] = "Otro jugador ha cambiado el grupo de banda %d desde que lo abriste."
ES["You can't post bounties."] = "No puedes publicar recompensas."
ES["You can't manage bounties."] = "No puedes gestionar recompensas."
ES["Only the claimer or a bounty manager can change a claim."] = "Solo quien la reclamó o un gestor de recompensas puede cambiar una reclamación."
ES["Only the poster or a bounty manager can remove this bounty."] = "Solo quien la publicó o un gestor de recompensas puede quitar esta recompensa."
ES["Another officer has to approve your own claim."] = "Otro oficial tiene que aprobar tu propia reclamación."
ES["Still checking the guild's bounties — try again in a moment."] = "Aún se comprueban las recompensas de la hermandad — inténtalo en un momento."
ES["That bounty isn't posted any more."] = "Esa recompensa ya no está publicada."
ES["Type the name of the player the bounty is on."] = "Escribe el nombre del jugador sobre el que es la recompensa."
ES["The reward is a whole number of gold, 1 to 999999."] = "La recompensa es un número entero de oro, de 1 a 999999."
ES["You have 25 bounties posted already. Remove one first."] = "Ya tienes 25 recompensas publicadas. Quita una primero."
ES["You can't claim your own bounty."] = "No puedes reclamar tu propia recompensa."
ES["You've already claimed this bounty."] = "Ya has reclamado esta recompensa."
ES["That bounty has already been claimed."] = "Esa recompensa ya ha sido reclamada."
ES["There's no claim to withdraw."] = "No hay ninguna reclamación que retirar."
ES["That claim has already been judged."] = "Esa reclamación ya tiene veredicto."
ES["That claim isn't waiting for approval."] = "Esa reclamación no está pendiente de aprobación."
ES["You can't manage excommunications."] = "No puedes gestionar excomuniones."
ES["You can't excommunicate the Guild Master."] = "No puedes excomulgar al maestro de la hermandad."
ES["You can't excommunicate yourself."] = "No puedes excomulgarte a ti mismo."
ES["The list holds 300 players already. Lift someone first."] = "La lista ya tiene 300 jugadores. Quita a alguien de la lista primero."
ES["Type the player's full name (2 to 40 characters)."] = "Escribe el nombre completo del jugador (de 2 a 40 caracteres)."
ES["Blocklisting is personal now: it goes on your own blocklist."] = "El bloqueo ahora es personal: va a tu propia lista de bloqueo."
ES["That player isn't excommunicated or blocklisted."] = "Ese jugador no está excomulgado ni bloqueado."
ES["Only a Raid leader can sign someone else up from forevercommunity.org."] = "Solo un líder de banda puede inscribir a otro jugador desde forevercommunity.org."
ES["They signed up in game, and their own signup stands."] = "Se inscribió en el juego, y su propia inscripción se mantiene."
ES["You can't set up raid events."] = "No puedes crear eventos de banda."
ES["Only that character can change its own signup or alt link."] = "Solo ese personaje puede cambiar su propia inscripción o su vínculo de alter."
ES["Only the officer who recorded it can change an attendance record."] = "Solo el oficial que lo registró puede cambiar un registro de asistencia."
ES["That couldn't be saved: something in it is missing or out of range."] = "No se pudo guardar: falta algún dato o está fuera de rango."
ES["That raid event is over or deleted, so it can't be changed any more."] = "Ese evento de banda ya terminó o se borró, así que ya no se puede cambiar."
ES["The same thing is changed twice in one save."] = "Se cambia lo mismo dos veces en un solo guardado."
ES["Only the master looter who recorded it can change a loot record."] = "Solo el maestro despojador que lo registró puede cambiar un registro de botín."
ES["Only a Raid leader can record or edit loot, or set the loot threshold."] = "Solo un líder de banda puede registrar o editar el botín, o fijar el umbral de botín."
ES["Only the one who wrote it can change an audit entry."] = "Solo quien la escribió puede cambiar una entrada de auditoría."
ES["Only the Guild Master can name someone else as having seen a bank."] = "Solo el maestro de la hermandad puede indicar que otro jugador vio el banco."
ES["Only that character can change its own attunements or professions."] = "Solo ese personaje puede cambiar sus propias sintonizaciones o profesiones."
ES["Only the member who asked can change a craft request."] = "Solo el miembro que la pidió puede cambiar una petición de fabricación."
ES["Only the crafter can change their own claim."] = "Solo el artesano puede cambiar su propia reclamación."
ES["That loot is past the 180 days kept, so it can't be changed any more."] = "Ese botín supera los 180 días que se guardan, así que ya no se puede cambiar."
ES["That craft request has expired, so it can't be changed any more."] = "Esa petición de fabricación ha caducado, así que ya no se puede cambiar."
ES["An audit entry is written once and never changed."] = "Una entrada de auditoría se escribe una vez y nunca se cambia."
ES["You have 5 craft requests open already. Mark one Done or Cancel it first."] = "Ya tienes 5 peticiones de fabricación abiertas. Marca una como hecha o cancélala primero."

-- ---------------------------------------------------------------------
-- Settings: Call to Arms (TabSettings.lua, 1.3.5)
-- ---------------------------------------------------------------------

ES["Only members the Guild Master allows can call to arms (the Guild Manager tab); nobody else sees the button."] =
    "Solo los miembros que el maestro de la hermandad autoriza pueden llamar a las armas (la pestaña Gestor de la hermandad); nadie más ve el botón."

-- ---------------------------------------------------------------------
-- Addon Audit (TabAddonAudit.lua, 1.3.5)
-- ---------------------------------------------------------------------

ES["Still checking the guild's settings with everyone online. Try again in a moment."] =
    "Aún se están comprobando las opciones de la hermandad con todos los conectados. Inténtalo de nuevo en un momento."
ES["Addon Audit"] = "Auditoría"
ES["%d members: %d on %s, the newest · %d on an older version · %d online without the addon · %d never heard"] =
    "%d miembros: %d con %s, la más reciente · %d con una versión anterior · %d conectados sin el addon · %d sin noticias"
ES["Asking everyone online which version they run…"] = "Preguntando a todos los conectados qué versión usan…"
ES["No addon"] = "Sin addon"
ES["No addon (last ran %s)"] = "Sin addon (la última: %s)"
ES["Never heard"] = "Sin noticias"
ES["%s (you)"] = "%s (tú)"
ES["Online"] = "Conectado"
ES["Addon"] = "Addon"
ES["Last heard"] = "Última noticia"
ES["Ask again"] = "Preguntar otra vez"
ES["Only Raid leaders and the Guild Master can open the Addon Audit."] =
    "Solo los líderes de banda y el maestro de la hermandad pueden abrir la Auditoría."

-- 1.3.6: the Addon Audit's two tabs and right-click, and the Guild
-- Manager's addon request message (TabAddonAudit.lua, TabManager.lua,
-- Config.lua)
ES["With the addon (%d)"] = "Con el addon (%d)"
ES["Without the addon (%d)"] = "Sin el addon (%d)"
ES["Nobody has been heard running the addon yet."] = "Aún no se ha oído a nadie usar el addon."
ES["Everyone on the roster has been heard running the addon."] = "Se ha oído a todos los de la lista usar el addon."
ES["Right-click a member to whisper them or ask them to get the addon."] =
    "Clic derecho en un miembro para susurrarle o pedirle que instale el addon."
ES["Ask to get the addon"] = "Pedir que instale el addon"
ES["Asked %s to get the addon."] = "Se ha pedido a %s que instale el addon."
ES["The default message."] = "El mensaje predeterminado."
ES["Addon request message"] = "Mensaje para pedir el addon"
ES["Whispered from the Addon Audit to a member asked to get the addon. Up to 200 characters."] =
    "Se susurra desde la Auditoría al miembro al que se pide instalar el addon. Hasta 200 caracteres."
ES["What a Raid leader's right-click on the Addon Audit whispers to a member without the addon (Ask to get the addon)."] =
    "Lo que el clic derecho de un líder de banda en la Auditoría susurra a un miembro sin el addon (Pedir que instale el addon)."
ES["Save message"] = "Guardar mensaje"
ES["Use the default"] = "Usar el predeterminado"
ES["Hey, Could you download ForeverGuild+ from curseforge its a required addon and it has a built in view of professions, group finder, bg finder and raid signups."] =
    "¡Hola! ¿Podrías descargar ForeverGuild+ de CurseForge? Es un addon obligatorio e incluye profesiones, buscador de grupo, buscador de campos de batalla e inscripciones a bandas."

-- 1.4.0: the guild map's settings (TabSettings.lua)
ES["Guild map"] = "Mapa de la hermandad"
ES["Show me on guildmates' world maps"] = "Mostrarme en el mapa del mundo de mis compañeros"
ES["Your place goes to guildmates who run the addon, as a class icon on their world map, every few seconds while you move. Never from inside a dungeon, raid or battleground. Untick it and you are taken off their maps at once."] =
    "Tu posición llega a los compañeros que usan el addon, como un icono de clase en su mapa del mundo, cada pocos segundos mientras te mueves. Nunca desde dentro de una mazmorra, banda o campo de batalla. Desmárcalo y desapareces de sus mapas al momento."
ES["Show guildmates on my world map"] = "Mostrar a mis compañeros en mi mapa del mundo"
ES["A class icon for each guildmate outside your group who shares their place. Hover one for their name, level and zone."] =
    "Un icono de clase por cada compañero fuera de tu grupo que comparte su posición. Pasa el ratón por encima para ver su nombre, nivel y zona."
