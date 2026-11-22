> **INNOMINATE 1.6.6 — wariant BEZ GUILDMAP.** Ta paczka nie zawiera wbudowanego GuildMap,
> jego bibliotek ani panelu ustawien mapy. Ponizsza dokumentacja opisuje rowniez
> niektore starsze funkcje projektu; opisy mapy gildyjnej nie dotycza tego wariantu.
> Wlasny przycisk INNOMINATE na minimapie pozostaje dostepny.

# ForeverGuild+

The guild roster with everyone's role (tank, healer, DPS) and alts, the
raid teams and who is on them, a raid builder that exports the teams
for the site, raid signups with an alert before each raid, attendance,
bounties on enemy players, the guild's excommunication list and each
player's own blocklist (both hide their players' chat and group
invites), and a Call to Arms button that brings the guild to you. For
WoW: Forever only. In English, or in Spanish on a Spanish client (esES
or esMX; Settings, **Language**, chooses either on any client).

Members set their own
role, link their alts, sign up for raids, claim bounties and keep a
blocklist of their own; officers get the builder, the raid events and
their attendance, the bounty approvals and the excommunication list, as
the Guild Master hands them out; the settings stay the Guild Master's.
Everyone reads the
same data, apart from each player's blocklist, which never leaves their
computer.

## Using it

| Command | |
|---|---|
| `/fg` | Open or close the window |
| `/fg roster` | **Guild Roster**: every member, their role and their alts |
| `/fg alts` | **Your characters**, on the Guild Roster: this WoW account's characters in the guild and their alt links |
| `/fg characters` | **My Characters**: this WoW account's characters with their professions, cooldowns, attunements and loot (also `/fg chars`) |
| `/fg prof` | **Professions**: who in the guild can craft what, and craft requests (also `/fg professions`) |
| `/fg finder` | **Group Finder**: guildmates looking for the same dungeon as you (also `/fg lfg`) |
| `/fg layers` | **Layers**: which layer you and the guild are on, hopping to another, Olympus warnings (`/fg layers help` lists the rest; also `/layers`, where Systematic Layers is not installed) |
| `/fg hop` *n or name* | Hop to layer *n*, or to a guildmate's layer (two-word names whole); `safe` for any layer not flagged Olympus; end with `anyway` to go onto a flagged one |
| `/fg groups` | **Raid Groups**: the raid teams and who is on each (also `/fg teams`) |
| `/fg builder` | **Raid Builder**: create, name, size and fill raid groups (raid builders) |
| `/fg raids` | **Raid Signups**: the raid events, and signing up for them (also `/fg signups`) |
| `/fg attendance` | **Attendance**: who came to each raid, and everyone's attendance (also `/fg att`) |
| `/fg loot` | **Loot History**: what dropped in each raid and who got it (recorded by master looters; edited by Raid leaders) |
| `/fg bank` | **Guild Bank**: what is in each bank tab, as the last member to open the bank saw it (also `/fg guildbank`) |
| `/fg bounties` | **Bounties**: post a bounty, claim one, see who was paid |
| `/fg claims` | **Manage Bounties**: approve or reject claims (bounty managers) |
| `/fg bg` | **BG Finder**: guildmates queued for the same battleground, and Form premade (also `/fg battlegrounds`) |
| `/fg excom` | **Excommunication**: the guild's excommunication list (everyone sees it; those allowed to keep it add and lift) and your own blocklist (anyone) |
| `/fg cta` *note* | **Call to Arms**: your location to guild chat and an alert to everyone online with the addon who turned alerts on (those the Guild Master allows; once every 15 minutes) |
| `/fg manager` | **Guild Manager**: the Guild Master's settings |
| `/fg settings` | **Settings**: this computer's own options: the language, raid alerts, Call to Arms, chat lines, hiding, the minimap button (also `/fg options`) |
| `/fg export` | The raid groups as JSON for the site |
| `/fg exportall` | **Export**: the guild's data as JSON for forevercommunity.org (Raid leaders) |
| `/fg import` | **Import**: changes made on forevercommunity.org, checked, then applied (Raid leaders) |
| `/fg audit` | **Addon Audit**: which version of the addon each member runs, or none (Raid leaders) |
| `/fg invite` *N* | Invite raid group N's online members, and say so in guild chat (raid builders). N is the group's number, 1 to 9, which the window shows only on a group with no name ("Group 3"); **Invite online** in Raid Builder, or a right-click on the group in Raid Groups, does the same |
| `/fg refresh` | Re-read the roster and compare with the guild |
| `/fg comms` | What the addon has sent and heard, and what its copy holds |
| `/fg minimap` | Show or hide the minimap button |

`/foreverguild` also works, and so do a few other words for the same
tabs (`/fg approve`, `/fg blocklist` or the old `/fg blacklist`, `/fg options`);
anything else lists the commands. The minimap button opens the window
on left-click and the Guild Manager on right-click; its tooltip adds
your next raid (when it starts on the realm's clock, and where you
stand), how many bounties are open and, for bounty managers, how many
claims wait.

**The sidebar.** The tabs are listed down the window's left side, in
five groups:
**Guild** (My Characters, Guild Roster, Guild Bank, Group Finder, Professions, Layers),
**Raids** (Raid Signups, Raid Groups, Raid Builder, Attendance, Loot History),
**PvP** (BG Finder, Bounties, Manage Bounties),
**Rules** (Excommunication) and
**Admin** (Addon Audit, Export, Guild Manager, Import),
Guild and Raids in that order, the tabs inside the other groups A to Z
by their label, and **Settings** alone below them, in no group.
A group's caption shows while one of its tabs does. A label too long
for the sidebar ends in an ellipsis, with the whole one on hover. In a
window too short for every entry at 28 px (the Guild Master's twenty
at the smallest size), the entries get shorter, down to 16 px. The
window is 900 × 620 the first time. Drag
its corner to resize it, and it keeps its size and place.

Everyone who has a role shows the game's tank, healer or DPS icon (the
group finder's) just before their name, in every list of members but
Attendance's, and beside the label in the Role column. The icons have a narrow column of their own,
so names line up whether or not a member has one. A client without the
icon file draws nothing there, and the coloured label still says the
role.

- **Guild Roster.** Set your own role with the buttons at the top.
  Anyone allowed to set other people's roles clicks a member's row.
  Saved at once. Click **Name**, **Level**, **Rank** or **Zone** to sort
  (again to reverse; remembered). Right-click a member to invite or
  whisper them. A linked alt says whose it is ("alt of Mirelle Hart"),
  a main how many alts it has ("+2 alts"), and the tooltip of either
  lists the player's characters. **Mains only** shows one row per
  player, online when any of their characters is (the zone then says
  which: "Durotar · on Ostrik Fell"), and a search finds them by any of
  their characters' names. **Your characters** (or `/fg alts`)
  lists this WoW account's characters in the guild: which is the main,
  whether each one's link has settled or whose login it waits for, and
  **Make main** on the others.
- **Raid Groups.** Each group with its members by role, and counts
  against its size, A to Z by name. Hidden groups are shown to raid
  builders only. A member's tooltip says whose alt they are, or lists
  their alts (links both characters agree on). Raid builders
  right-click a group to invite its online members:
  four first, and the rest once the party becomes a raid; a line in
  guild chat says invites are going out for that group. **Invite
  online** in Raid Builder does the same. Each player is invited once,
  on the first of their characters that is online (the main, then the
  alts); nobody already in your group is invited again, and those not
  online are named.
- **Raid Builder.** Raid builders only. The roster on the left (a role
  filter, a search box and **Hide players already on a team**); on the
  right a board of up to nine raid teams, A to Z by name, 1 to 40
  players each, each visible to members or hidden. Drag a player from
  the roster onto a team's card to add them, from one card onto another
  to move them, or back onto the roster to take them off; click a card
  to open it (its players by role; its name, size, visible or hidden,
  Delete). While you drag, the board scrolls near its top and bottom,
  and a right-click cancels. Clicks still work too: a roster row puts
  the player on the open team, and one of its players takes them off.
  Every drop and click edits a draft, and a gold dot marks a
  team with unsaved changes; nothing is saved until **Save**, and
  **Revert** drops the edits.
  Save stores each changed group (name, size, visibility and
  members) at once. It is one message every client takes whole; a team
  that can't be saved (more members than places) stays in the draft,
  and so does the team a player moves to it from, so nobody drops off
  every team. **Export to website** and **Invite online** are here too.
- **My Characters.** Everyone's. This WoW account's characters in the
  guild, the main first: level, class, rank and last seen; professions
  with their skill, and a reminder to open the window of one not
  scanned yet; cooldowns (Ready, or the time left); attunements (done,
  not done, or unknown until that character has logged in with the
  addon: each one checks its own at login, by quest or key item); the
  loot each was given in Loot History; and **Make main**. Raid leaders
  also get **Guild attunements**: who is attuned to what (Yes, No or ?,
  with counts), filtered by raid team.
- **Professions.** Everyone's. The recipes any guildmate can craft
  (search by recipe or what it makes, a profession menu, **Online
  only**), who can craft the one picked (online first, a player's alts
  folded in, with skill and, for a recipe with a cooldown, Ready or the
  time left), its reagents, and a click to whisper; hovering a recipe or
  its name shows the tooltip of the item it makes (shift-click the name
  to link it in chat); and craft requests:
  post one (a recipe or an item, how many, I have the mats or need
  mats, a tip in gold, a note), say **I'll make it**, mark it **Done**
  or **Cancel** it. Five open at a time; they expire after 7 days.
  Guildmates who know the recipe get a line in chat (a Settings
  option). Each character shares what it knows when it opens a
  profession window, as a few bytes over the recipe list the addon
  ships.
- **Group Finder.** Everyone's, guild only. A checklist of every
  dungeon (Forever's new ones too) with its levels, filtered to yours
  (**Show all levels** for the rest): tick any number, and your roles
  (Tank, Healer, DPS). For each one ticked, the guildmates who ticked it
  too, by role, with level and class ("1 tank, 1 healer, 2 DPS — you're
  the 5th"); click a name to whisper or invite them. Nothing is stored:
  your addon repeats your list every two minutes while you're queued,
  and you leave a dungeon's queue when your group is big enough for
  it, or with **Leave all**. A line in chat says when a guildmate ticks
  a dungeon you're looking for (a Settings option).
- **Layers.** Everyone's. Which layer you are on and which every guildmate
  running the addon (or Systematic Layers) is on: Systematic Layers built
  in, on the same wire. The card at the top says "You're on layer 2 ·
  Orgrimmar" (or that your layer is not read yet, or that you are in an
  instance), with **Flag Olympus** for the layer you stand on (**Clear
  Olympus** on a flagged one), **Get off this layer** when it is flagged,
  and **Stop hop**. Under it, a header for each layer (its number and how
  many are on it) with **Hop** at the right: a click asks a guildmate on
  it for an invite, and joining their group moves you onto it. The
  guildmates under a header open a menu with **Hop to their layer** and
  **Whisper**; those whose layer is not read yet are last. A flagged layer
  is red and says **avoid** in place of Hop: a click offers **Hop
  anyway**. How a layer is read, numbered and hopped to is the code of
  the Systematic Layers addon (the same files, listed below), and nothing
  of it is kept in the guild's shared copy. The badge on screen, the hop requests you take and
  the chat switches are **Layers** in Settings; landing on an Olympus
  layer says so once in chat, on screen and with a sound, and turns the
  minimap button's ring red.
- **Guild Bank.** Everyone's. The guild bank as the last member to open
  it saw it, readable anywhere (the game shows a bank only at the
  banker). One button for each bank tab along the top, the tab's 98
  slots below as the game lays them out (icons and counts; the item's
  own tooltip on hover), the bank's gold with when and by whom it was
  seen, and under the slots **Seen by** *name*, *when*: a snapshot is
  only as true as its last opener. A search box finds an item in every
  tab at once ("Mooncloth: 14 in Tab 2, 6 in Tab 4"); a click on a
  match opens the first tab holding it with its slots lit. Whoever
  opens the bank shares every tab their rank can view, with the whole
  guild (the ranks the game limits a tab to included); a tab they can't
  view stays as the last member who could saw it. The newest snapshot of
  a tab wins, and only what changed is sent. **Share the guild bank
  when I open it** in Settings turns that off for this computer. No
  transaction log, and nothing can be withdrawn or deposited from here.
- **Raid Signups.** Everyone's. On the left the raids coming up, a line
  each under its day (cards in a wide window), each with where you
  stand: Confirmed, Bench, Coming, Tentative, Late or Can't (Cancelled
  for one called off); **Past raids** lists those that are over. On the
  right the raid picked (your next one until you pick another): when it
  starts on the realm's clock, how long, how many, the team (a hidden
  team's name for raid builders only), who set it up and the note; your
  signup (Coming, Tentative, Late or Can't, your role, the character you
  bring, a note, **Save**); who has signed up, by status and role, with
  the raid team's members who haven't answered under **No answer**
  (click it to show them); and the lineup, Confirmed above the Bench
  (a place whose player then said they can't come is open, marked in
  red). Your own rows say "(you)". Those with Raid leader have
  **New event** (title, day, time, length, size, team, note, Repeat
  weekly up to 8; the title's menu offers recent titles and the raids
  open on Forever, Barrow Deeps, Hyjal Summit and Onyxia's Lair, each
  setting its size, 10, 20 or 40) and the **Event** menu: change a raid (this one, or
  this and the later ones of a series: only what was changed), cancel
  it (kept, shown as cancelled), delete it (its signups, lineup and
  attendance with it), announce it in guild chat, or
  **Confirm all Coming** or **Confirm Coming + Late** (those not placed
  yet: Confirmed up to the size, the rest to the Bench, in signup
  order). They drag players between the signups and the lineup, or
  click a row for the same as a menu, each change saved at once, and
  **Invite N online** invites those confirmed (while nobody is, those
  coming or late). Until the guild has answered the login compare,
  nothing can be changed. The rules: "Raid events and attendance"
  below.
- **Attendance.** Everyone's. **Players**: each player's attendance
  over the last 30, 60 or 90 days, of every raid or of one raid team's:
  raids, present, late, left early, absent, no answer, excused, and the
  share they were there (present, late or left early; excused raids
  don't count, no answer counts as absent), highest first. A player's
  linked alts count as theirs. **Raids**: the raid going on now at the
  top (from 15 minutes before its start), then those of the last 90
  days, newest first; for the one picked, who recorded it, how many
  samples and how much of it they covered, and each player's mark
  (final, from the records so far, or **Not recorded**) beside how they
  signed up. A pill at the top says **Recording attendance** while this
  client records, or why it doesn't while you're in a raid's group.
  Those with Raid leader click a player to correct the mark (Present,
  Late, Left early, Absent, Excused, or **Clear correction**), use
  **Add player…** for a guild member the records missed, and
  **Finalize** once the raid is over (a recorder's client finalizes it
  by itself half an hour after the end; **Finalize again** takes in a
  record that came after the final); a raid nobody recorded can be
  marked **Confirmed present** once it is over. How it is recorded and
  how a mark is worked out: "Raid events and attendance" below.
- **Loot History.** Everyone's. What dropped in each raid and who got
  it, recorded by the raid's master looter's addon (with Loot set to
  Master looter and a master looter who holds Raid leader; otherwise
  nothing is recorded, and the tab says why): every drop at the guild's
  threshold (Rare unless a Raid leader sets another) from each corpse,
  with its boss, Assigned through master loot or Traded inside the
  instance after the master looter looted it, else Undistributed, and
  sent when the instance is left. Views by **Raids**, **Players** (alts
  under their main) and **Items**, and a **Log** of every change;
  filters for a search, the period and which drops. Click a drop for
  its history. Raid leaders right-click one to change who got it, mark
  it Disenchanted, Banked or Rotted, or delete it, each with an
  optional reason, add a missed drop, and set the threshold; every
  change is signed by its author in the audit log. A recorded item
  traded after leaving the instance (against the guild's rule) is
  flagged and stays Undistributed. Kept 180 days. **Export** writes the
  drops in the site's loot import format (a drop given to someone new
  says who had it before, since the site keeps an award it already
  imported).
- **Bounties.** Everyone's. The open bounties (target, reward, who
  posted it, whether anyone has claimed it, a note), biggest reward
  first, and under them the claimed ones, newest first, with who
  claimed each and who approved it. Right-click a bounty to claim it:
  the addon asks first, then says, in a box Escape doesn't close and
  again in chat, to post your screenshot of the kill in the guild's
  bounty channel on Discord with your character name and the target's
  name. Until a bounty manager approves it, a line at the top of the
  tab says the claim is pending. You can withdraw your own claim while
  it waits, and claim again after a rejection. Those allowed to post
  get a strip at the top: the target's full name (**Use target** fills
  it from an enemy player you have targeted), the reward in gold and a
  note; a poster can remove their own bounty.
- **Manage Bounties.** Bounty managers only. The claims waiting for a
  verdict, longest waiting first: click one, check the screenshot in
  Discord, then **Approve** or **Reject** it, or **Withdraw claim**.
  Below, every bounty, removed with a right-click, and **Clear claimed
  history** for once the rewards are paid.
- **BG Finder.** Everyone's, guild only. Tick battlegrounds (Warsong
  Gulch, Arathi Basin, Alterac Valley and Forever's own), and **Healer**
  if you heal. For each one ticked, the guildmates queued for it,
  counted against its team ("Warsong Gulch: 7 of 10", healers counted);
  click a name to whisper or invite them. **Form premade** (anyone who
  can invite: on your own, leading the group, or its assistant) invites
  everyone queued and converts to a raid. A line in chat when a battleground's queue reaches
  a full team (a Settings option). Like the Group Finder, nothing is
  stored.
- **Excommunication.** Everyone's, in a guild or not. The form: a
  player's full name (**Use target** fills it, and their character too,
  so they are matched whatever name they show), **Blocklisted** (the
  default) for good or for 1, 7 or 30 days, or **Excommunicated**, for
  good, which only those allowed to keep the guild's list can pick (for
  anyone else it is greyed, and its tip says who keeps the list); a
  reason; **Add** saves it at once. Under it, one list in two parts:
  **the guild's excommunication list**, who added each player, why and
  until when, where a right-click **shows their messages anyway**
  (their chat and invites come through for you alone; everyone else
  still has them hidden), again hides them, and for those allowed to
  keep the list lifts; then **your blocklist, only on this computer**,
  where a right-click removes a player at once. Under the list: how many
  messages were hidden this session (by either), and how many of the
  guild's players you see anyway.
- **Guild Manager.** Everyone can read it, so "why can't I set my role?"
  is answered there; only the Guild Master can change it. Which ranks may
  set others' roles, build raid groups, post bounties, manage bounties,
  excommunicate, set up raid events and call to arms; whether members may set their
  own role; the bounty channel's name (`#bounties` unless the Guild
  Master names another); personal grants (**Grant…** gives one member
  any of the seven rights, whatever their rank, and clicking a grant takes
  one back); under them, each right holder's linked alts that lack one
  of its rights (rights stay with each character), and for the Guild
  Master **Give the same rights**: one click adds every right the main
  holds to the alt's own grant; the **Addon request message** the
  Addon Audit whispers to a member asked to get the addon (**Save
  message**, or **Use the default**); who last changed anything; and **Remove
  all ForeverGuild data**. Nothing else is here: what belongs to this
  computer alone is in Settings.
- **Export.** Raid leaders only (`/fg exportall`). The guild's data as
  JSON for forevercommunity.org: tick any of **Guild Bank**, **Roster**,
  **Raid Groups**, **Loot History** and **Raid Signups** (all ticked to
  begin with), then **Export**. It asks the server for a fresh roster
  first, then builds from the guild's saved copy into a copy box, selected
  whole for Ctrl+C (**Select all** again after a click), with its size
  ("214 KB") and a line on what is in it. The format is
  `docs/forevercommunity-format.md` (see "Exporting to the site").
- **Import.** Raid leaders only (`/fg import`). Paste the JSON from
  forevercommunity.org and **Check**: a summary ("3 raids new, 1 changed,
  1 cancelled; 12 signups; 2 raid groups; 5 roles; 4 loot edits") and a
  preview by kind, every change a row and every refusal a row with its
  reason (not your right, raid over, can't be read, not a guild member,
  too many), whole on hover. Nothing is written until **Apply**, which
  checks again and writes the raid groups, the roles, then the raid
  events, signups and loot corrections, each an ordinary change by you
  that every client checks as if made in game. A paste for another
  guild, another format or another version is refused whole. **Clear**
  empties the box.
- **Addon Audit.** Raid leaders only (`/fg audit`). Every member on the
  roster and which version of the addon their client runs: green on the
  newest heard, gold on an older one, **No addon** in red for someone
  online whose client hasn't said a word in 15 minutes (with what it last
  ran, if it ever did), the version an offline member last ran and when,
  or **Never heard**. Two tabs, **Without the addon** (online without
  it, and never heard; shown first) and **With the addon** (up to date
  or older), each with its count, and a count of each kind at the top.
  It shows only
  what this computer heard (every client says its version at login and
  every five minutes, kept here for 180 days); **Ask again** asks
  everyone online for theirs. Right-click a member to **Whisper** them
  or, on the Without tab, **Ask to get the addon**: the Guild Manager's
  addon request message, whispered to them at once (both need them
  online).
- **Settings.** Everyone's, in a guild or not, last in the sidebar and
  in no group: every option that belongs to this computer, none of which
  changes anything for anyone else. Under headings, scrolling when they
  outgrow the window: **Language** (Automatic, the game's own: Spanish on a
  Spanish client, esES or esMX, English on any other; or English, or
  Español: tabs drawn after the change follow it, and a /reload applies
  it everywhere); **Raid alerts** (Full, Chat only or Off) with
  **First alert** 30, 15, 10 or 5 minutes before the start (another
  comes at the start); **Call to Arms**: **Show the Call to Arms
  button** (for those allowed to call), **Call to Arms alerts** (the
  raid warning, sound and popup; off until you turn them on, and you
  still get the line in chat) and **Call to Arms map pin** (off until
  you turn it on);
  **Chat lines**: **Craft requests**, the **Group Finder** and the
  **BG Finder** (the Professions, Group Finder and BG Finder tabs have a
  box of their own for the same setting); **Excommunication**:
  **Hide messages and invites from excommunicated players** (on unless
  you turn it off; the guild's list only, since your own blocklist
  always hides), with a count of the guild's list and its names on
  hover; **Guild Bank**: **Share the guild bank when I open it** (on
  unless you turn it off); **Layers**: **Let guildmates hop to my layer**,
  **Invite them without asking** (off), **Show the layer badge** and the
  three chat switches (**Hide any mention of Olympus**, **Block invites
  from Olympus guilds**, **Hide Korean, Japanese, Russian and Chinese**,
  all on) with a count of what they hid this session; and **Minimap**: the
  minimap button. `/fg settings` (or
  `/fg options`) opens it.

**Working with Systematic Layers.** The Layers tab sends and reads the
same `SysLayers` messages (protocol 2) as the Systematic Layers addon,
so a guild with some members on one and some on the other sees one set
of layers and hops between them. A client runs one engine of the two.
With Systematic Layers 1.5.0 or later installed beside this addon,
Systematic Layers stands down: it detects and sends nothing, and its
`/layers`, `/layer` and minimap button open the Layers tab here (take
it out of the addon list whenever you like). With an older Systematic
Layers, this addon's engine stands down instead: the Layers tab says
so, with a button that opens the old addon's window and a line asking
you to update it, and `/fg hop` and the other layer commands are
handed to the old addon's `/layers`. The first time this addon runs it
takes the choices Systematic Layers had saved (hop requests, invite
without asking, the badge, the three chat switches). The engine is
`Layers.lua` (this addon's side of it) and four files that are the same
bytes as Systematic Layers' Detect, Graph, Comms and Chat:
`LayersDetect.lua`, `LayersGraph.lua`, `LayersComms.lua` and
`LayersChat.lua`; `tests/luatools/sync_layers.js` copies them across and
`tests/guild/check_layers_shared.js` fails if they differ. It lives in
the client and the addon channel only, never in the shared copy, so it
adds nothing to its size.

**Raid alerts.** For each raid you're going to (signed up coming,
tentative or late, or placed on Confirmed or the Bench, unless your
latest answer is Can't, whenever you gave it), on whichever of your characters
you're on: an alert as many minutes before the start as
**First alert** says (15 unless you change it), and another at the
start. Logging in, or a /reload, between the first alert and half an
hour after the start still gives one. **Full** (the default) is a
line in chat, a raid warning with its sound, the game's icon flashing
and a popup ("Molten Core starts in 15 minutes. You're confirmed as
Healer, bringing Mirelle Hart.") with **Open Raid Signups**; in a
fight, the popup waits for its end. **Chat only** is the line alone,
and **Off** nothing. Each alert comes once for the whole WoW account,
and again if the raid is moved. In a guild, alerts wait for the login
compare, so a raid moved or cancelled while you were offline is never
announced at its old time. On a character outside that guild, the
alert comes from the copy this account last saved there, "(from your
last session on Mirelle Hart)". Apart from the alerts, a line in chat
tells everyone of a new raid (a weekly series in one line), and those
going of a raid cancelled or moved, as it happens, whatever the Raid
alerts setting.

**Alts.** Each character tells the guild who its main is, and a main
lists its alts: log in once on each character for its own link to go
out. A link counts only when both characters' links agree and both are
on the roster, so nobody can claim someone else's character, and a
link from a deleted or renamed character (another GUID under that
name) counts for nothing. Your main in each guild is decided once: the
highest-level character this WoW account has there (on a tie, the one
seen first). After that only **Make main** changes it, and the links
settle again as each character logs in. Characters on two WoW accounts
are two players. A player's signups, lineup places, attendance and raid
alerts follow them onto their alts; rights don't: each character has
only its own.

**Call to Arms.** Only those the Guild Master allows can call: the
Guild Master, the ranks ticked under Call to Arms in Guild Manager, and
members given it personally. Nobody else has the button, the key or
`/fg cta`, and a call from anyone else (an older or modified addon) is
dropped where it arrives. A small button on screen, under the minimap at first
(below SystematicLayers' layer badge) and wherever it is dragged after:
red while ready, dim with the time left while it cools down. Click it,
`/fg cta`, or a key bound under Key Bindings, AddOns: it asks first
(with room for a note), then posts `[Call to Arms] <you> needs aid at
<zone> - <subzone> (x, y)!` in guild chat, which everyone in the guild
sees, addon or not, and every guildmate online with the addon gets the
line in chat, and, once they turn on **Call to Arms alerts** in
Settings, a raid warning, a sound, and a popup that can put a waypoint
on their map (the alerts start off; 1.3.5 turned them off once for
everyone, however they were set). `/fg cta <note>` sends at once, note included. Once every 15
minutes per character, kept over a /reload; each guildmate's client also
drops a second call from the same player inside 14 minutes, so a
modified addon can't spam it. Coordinates come from the map when the
game gives them (it doesn't in most instances, so the zone goes alone).
A call from someone you hide is dropped: on your blocklist, or on the
guild's excommunication list while you hide it and haven't chosen to
see them anyway. Everyone not in an instance or a raid group also gets
the game's map pin where the caller is, for 15 minutes, once they turn
on **Call to Arms map pin** under Settings; their own pin is put back
afterwards, unless they set a new one meanwhile.

**Hidden tabs.** Raid Builder and Manage Bounties are in the sidebar
only for those who hold the right, and Export, Import and Addon Audit
only for Raid leaders (Excommunication is everyone's:
anyone may blocklist, and only its Excommunicated button is
limited; Raid Signups and Attendance are everyone's too: signing up
needs no right, and only setting raids up, the lineup and recording,
correcting or finalizing attendance need Raid leader). Until the guild roster
has been read nobody's rank is known, so they are there meanwhile,
saying "Reading the guild roster…" instead of opening. A slash command
for a tab you can't open says why in chat and opens the roster; if your
rank is still loading it says so, and opens the tab once it is known.
Asked for (or clicked) before the roster has been read, the tab waits,
then opens, or says why once your rank is known.
Losing a right while its tab is on screen closes it with a line in chat
(an unsaved Raid Builder draft is kept).

## Who may do what

| | Who |
|---|---|
| Set your own role | Everyone, unless the Guild Master turns it off; then role editors only |
| Set someone else's role | The Guild Master, ranks ticked "Edit others' roles", and members granted it personally |
| Build raid groups | The Guild Master, ranks ticked "Build raid groups", and members granted it personally |
| See every raid, its signups and lineup, and everyone's attendance | Every member |
| Sign up for a raid | Every member, for their own characters (bringing one of their others in the guild, if they like) |
| Set up raid events: create, change, cancel and delete them (after the start, the Guild Master only), place players in the lineup, invite for them; record attendance, correct and finalize it | The Guild Master, ranks ticked "Raid leader", and members granted it personally. Rights stay with each character: an alt needs its own (**Give the same rights** in Guild Manager) |
| Link your alts, and choose your main | Every member, for their own WoW account's characters; a link counts once both characters' links agree |
| Claim a bounty | Every member, on anyone's bounty but their own |
| Post bounties | The Guild Master, ranks ticked "Post bounties", members granted it personally, and every bounty manager. A poster can remove their own bounty while they may still post |
| Approve or reject claims, remove any bounty, clear claimed history | The Guild Master, ranks ticked "Manage bounties", and members granted it personally. Never on their own claim: another manager approves it (the Guild Master excepted) |
| Withdraw a claim | The claimer while it waits, or a bounty manager |
| See the excommunication list, and choose to see a listed player anyway (for yourself) | Every member |
| Keep the excommunication list | Add players and lift them (guild blocklistings of the older kind too): the Guild Master, ranks ticked "Excommunicate", and members granted it personally. Nobody can put the Guild Master on it |
| Keep a blocklist of your own | Everyone, in a guild or not, about anyone but themselves (the Guild Master included, as with /ignore). Nobody else sees it |
| Call to Arms | The Guild Master, ranks ticked "Call to Arms", and members granted it personally; once every 15 minutes. A call from anyone else is dropped |
| Settings, grants, remove all | The Guild Master only (rank index 0) |
| Export | Anyone in the guild (`/fg export`); the button is in Raid Builder |
| Export to forevercommunity.org, and import from it | Raid leaders, as for setting up raid events: the Export and Import tabs. Each imported change still needs its own right: raid groups the builder's, others' roles the role editor's |
| See which version of the addon each member runs | Raid leaders: the Addon Audit tab |

Nobody's word for it is taken. Every client checks every change it
receives against its own read of the guild roster, where every member
can see every member's rank, and against the Guild Master's permissions
it holds.

**Changes in leadership.** The rule is: *a change counts if the person
who made it had the right at the moment they made it.* Rights follow the
guild roster as it is now; nobody needs to /reload.

- When the Guild Master passes the guild on, the new Guild Master gets
  every Guild Master power at once (saving settings, approving their own
  bounty claim, deleting a raid that has started, remove all), and the
  old one loses them, on every client. It doesn't matter which server of
  the realm either of them is on, or whether the new one is online.
- Everything someone made while they had the right stays: the old Guild
  Master's settings, groups and raids, a demoted officer's raids,
  approvals and excommunications, the bank tabs or bounties of someone
  who has left. That holds on every client, including a first install
  and a member who was away during the change and logs in with an old
  copy. Nothing is taken over in the new Guild Master's name, unless
  someone in the guild is still on 1.2.0 (see the last point).
- What they make after losing the right is refused, as it would be for
  anyone without it, and so is anything stamped with an earlier time
  than it was really made: a change counts as made when it reaches the
  guild. Settings the new Guild Master saves replace the old Guild
  Master's.
- To know who held which rank when, each client keeps a short history
  of rank changes and shares it with the guild, so a client that missed
  a change (offline, or a first install) learns when it happened. When
  the moment of a change is only known to within a few seconds, a change
  made in that gap counts as allowed.
- Anyone could send a made-up history, so a client takes a guildmate's
  word only for a time it wasn't watching the roster itself (while it
  was offline, or before it was installed), never from someone about
  themselves, and the Guild Master's always. When a guildmate says a
  rank changed just now, a client that hasn't seen it on its own roster
  yet asks the game for the roster again, and holds back what that
  person makes until it has (a minute at most).
- Renaming a rank changes nothing. Moving a rank up or down in Guild
  Control takes its rights with it, as the game's own permissions do,
  and the Guild Master's client saves the settings again so that
  guildmates on 1.2.0 read the same rights.
- Guildmates still on 1.2.0 judge by ranks as they are now. While one of
  them is online, the Guild Master's client takes over in its own name
  whatever their client would otherwise refuse, as 1.2.0 itself did, so
  they keep seeing it too. While the Guild Master is offline, a 1.2.0
  client drops what a demoted officer made (it comes back when the Guild
  Master logs in), and comparing copies with it keeps finding that
  difference until then.

## Where the data lives

**On members' computers, and nowhere else.** WoW: Forever doesn't let addons
write the guild information text (found 2026-10-01) or officer
notes (2026-10-02: `GuildRosterSetOfficerNote` is gone and
`C_GuildInfo.SetNote` is kept for the Blizzard UI; even `/run` is
blocked). So `Config.lua` keeps everything the addon shares, and every
member running it holds a copy in its saved variables:

- the Guild Master's **permissions** and **personal grants**, one item:
  the ranks holding each of the seven rights, whether members may set
  their own role, the bounty channel's name, and who holds which right
  personally (Call to Arms, 1.3.5's, in an item of its own, which an
  older client skips);
- each **raid group**: name, size, visibility and members, one item per
  group;
- each **bounty** (target, reward, note, who posted it and when), each
  **claim** on it (who, and when they claimed) and each **verdict** on a
  claim (approved or rejected, by whom, when), one item each;
- each entry on the **excommunication list** (the player's name, their
  character's GUID when it was known, excommunicated, or blocklisted for
  the guild (the older kind) and until when, the reason, who added them and
  when), one item per player;
- each **raid event** (title, start, length, size, team,
  note, whether it is cancelled, and for one imported from
  forevercommunity.org the site's id), each **signup** (by its own
  character: coming, tentative, late or can't, the role, the character
  it brings and a note; or one a Raid leader imported from
  forevercommunity.org for the player, marked as from the site, which
  the player's own signup in game always wins over), each player's **place in an event's lineup**
  (Confirmed or the Bench), each recorder's **attendance record** (how
  many samples, the minutes they covered, and when each character was
  seen) and each event's **final** attendance (its marks and the
  corrections), and each character's **alt link** (its main, and on a
  main its alts; by that character, and counting only where both
  characters agree), one item each;
- each **guild bank tab** as it was last seen (its name,
  icon and slots, the item and count in each, and who saw it and when)
  and the bank's **gold**, one item each;
- each member's **role**, one item per member.

Each player's own **blocklist** is not in the copy. `Blacklist.lua`
keeps it in that player's saved variables, account-wide rather than per
guild, and nothing about it is ever sent. The same saved variables keep
what is this WoW account's alone: its list of its characters and which
is its main in each guild (the alt links its characters publish are
made from it), a recorder's own attendance records (in full: what goes
to the guild names at most 80 characters), which raid alerts it has
given, and the Settings options.

How the copies stay the same:

- **A change is saved where it is made.** The client making it checks
  the permission, saves it and sends it to the guild at once. Nobody
  else has to be online.
- **Logging in, a client compares** (a few seconds in, every quarter of
  an hour, and on `/fg refresh`). Every item falls in one of sixteen
  buckets, and the client sends a checksum of each. Whoever differs in a
  bucket answers it, on the guild channel, so everyone online catches up
  together. The answers are spread out (the game lets a client send
  about one message a second): the first addon user online by name
  answers at once, the second after twelve seconds, the rest after half
  a minute, each one bucket at a time, dropping any bucket someone else
  has already answered with the same checksum. The client that asked
  then sends back whatever only it had. With nobody online, a client
  works from the copy it saved last time.
- **Newest wins, one item at a time.** Each carries when it was changed
  and by whom. Two changes in the same second are settled by the
  author's name, the same way on every client, so every copy settles on
  the same answer whatever order the changes arrive in. Two builders
  saving the same group within a second or two of each other: the later
  save wins the whole group. Raid Builder's merge keeps another
  builder's changes when the saves are further apart.
- **A deleted group leaves a marker**, so an old copy coming back online
  cannot bring it back. So do a removed bounty, a withdrawn claim, a
  lifted entry and a deleted raid event, whose signups, lineup and
  attendance go with it. **Remove all** is one stamp in the permissions: every
  group, role and excommunication saved before it, and every bounty
  posted before it with its claims and verdicts, is gone on every
  client that holds those permissions, including copies that were
  offline at the time. Every raid event set up before it goes too, with
  its signups, lineup and attendance, and so does every guild bank tab
  and the gold (the next opener shares them again), and so does every alt link, which
  each character publishes again (at once if it is online, else at its
  next login). Each player's own blocklist
  stays: it is theirs, not the guild's.
- **Old bounties drop off by themselves.** A bounty, its claims and
  verdicts go 180 days after it was posted, and a guild blocklisting
  of the older kind a week after it ended, on every client alike, so copies
  still compare equal.
- **Old raids drop off too.** A raid's signups, lineup places and
  attendance records go seven days after its start, its final
  attendance 90 days after the start, and the event itself 210 days
  after it was set up (at least 90 days past its start), on every
  client alike. A raid not finalized within that week loses the records
  its marks come from.
- **Every client checks the author.** The permissions only from the
  Guild Master; a group only from someone allowed to build; a role from
  the member themselves (while members may set their own) or someone
  allowed to set others'; a bounty from its poster (while they may
  post) or a bounty manager; a claim from the claimer, or a manager
  withdrawing it; a verdict from a bounty manager who isn't the
  claimer; the excommunication list from those allowed to keep it; a
  raid event, a place in its lineup or its final from someone with
  Raid leader; a guild bank tab or the gold from any member; an attendance record from its recorder, while they have
  Raid leader; a signup or an alt link from that character alone. A
  bounty's id and a claim's key carry the poster's and the claimer's
  names, so nobody can move a bounty or a claim to someone else, and
  the key of a signup, an attendance record or an alt link names its
  character the same way.
  Anything else is refused and counted in `/fg comms`. One that
  arrives before that client has read the roster, or before the
  permissions that allow it, is kept aside and tried again. A change
  sent to the guild in someone else's name is
  refused outright: a change comes from its author.
- **The Guild Master's client keeps everything takeable.** When an
  author would no longer pass (a builder demoted, members no longer
  allowed their own role, a bounty manager who left), the Guild
  Master's client takes the item
  over in their name, unchanged, so a first install still accepts it.
  What the window shows as history (when a claim was made, who
  approved it and when, who added someone to the list) is stored in the
  item, not read off its author, so it stays the same. Where a newer
  copy is held aside (a removal its author could no longer make), that
  copy is the one taken over: a bounty manager's removal of someone
  else's bounty, withdrawal of someone else's claim or lift of someone
  else's entry, a builder's delete of another's group, even when the
  copy the Guild Master's client had was by someone who still may. The
  same goes for a newer live item whose author has since left or lost
  the right (an officer's excommunication, approval, group or claim):
  members hold it aside, pass it on when they answer, and answer the
  Guild Master's compare in any bucket where they hold one, so the
  Guild Master's client takes it over even if it never saw it. No
  client takes an older copy over a newer one it holds aside. Copies
  held aside live only in memory: while a client that saw one is
  online, it is never lost or undone; if all of them log off before
  the Guild Master's client hears of it, it is.
- **Some items have one author only.** A signup, an attendance record
  and an alt link can be written only by the character their key names,
  so nobody takes one over: once its author leaves the guild or loses
  the right, every client sets it aside, the Guild Master's too. Raid
  events, lineup places and finals are taken over as raid groups are.
- **What a modified addon could do.** Comparing passes other people's
  items on, and those are checked against the roster but cannot be
  proven to come from their author. A guildmate running a deliberately
  modified addon could pass on a change in someone else's name, a
  role editor's, a bounty manager's or the Guild Master's. So a bounty
  approval is a record, never proof. Nothing in the game can prevent
  that now the officer notes are closed to addons.
- **Only members' computers hold it.** If every copy were lost (every
  member deleting their saved variables), everything would go with
  them. The site's export is the backup.

## Raid events and attendance

- **Times are the realm's clock.** A raid is set up, shown and alerted
  on the realm's clock ("Fri Oct 23, 8:00 PM", or 20:00 when the
  game's clock is set to 24 hours), with your computer's own time in
  the tooltip where it differs. The realm's clock comes from the game's
  calendar. Each date takes its daylight saving from your computer,
  which is right while both follow the US rules (a computer on Europe's
  is an hour out from 25 Oct to 1 Nov 2026); the tabs note this. When
  the calendar can't be read, times are your computer's own, and the
  tabs say that instead. Repeat weekly keeps 8:00 PM at 8:00 PM across
  a change of daylight saving.
- **Limits.** At most 40 raids not over and not cancelled; a start at
  most 120 days ahead; 30 minutes to 10 hours; 1 to 40 players; Repeat
  weekly 1 to 8 raids; a title 32 characters, a raid's note 80, a
  signup's note 60. Picking a team sets the raid's size to the team's.
- **Signing up.** For yourself, on any of your characters: a player's
  newest signup is the one that counts, so one on an alt replaces what
  the main said. Bring yourself or another of your characters in the
  guild (this account's, or one linked to you). The role starts as your
  role on the roster, else the one you last signed up with. A signup
  after the start is marked late. Saying you can't come after being
  placed leaves your place open, in red, and no alert comes for it.
- **Changing a raid.** Any field, of this raid or of it and the later
  ones of its series (a moved start moves them by as many days, to the
  new time). Never the start once the raid has started; once anyone has
  signed up or been placed, at most 72 hours either way. Cancelling
  keeps the raid, shown as cancelled, and those going are told.
  Deleting is for before the start, except for the Guild Master.
- **How attendance is recorded.** By the client of everyone with Raid
  events in the raid group: a look every five minutes from 15 minutes
  before the start to its end, and one 30 seconds after the group
  changes. Only in a raid group of your own (not a battleground's or
  the dungeon finder's, and not in a battleground or an arena), and
  only guild members online in it count, found on the roster by GUID.
  If the game withholds any member (in an encounter, say), that look is
  skipped and tried again at the next one and when the fight ends. One
  raid at a time: of those in their window, the one whose team, signups
  and lineup overlap the group most, with at least 3 of them in it or a
  quarter of the group. The record goes to the guild when someone new
  is seen, every 15 minutes and once at the end (never in combat, in a
  messaging lockdown or before the login compare), and names at most 80
  characters (those a mark depends on most first). It is kept on the
  recorder's computer over a /reload.
- **How a mark is worked out.** From every recorder's record together.
  **Excused**: on the Bench. **Present**: first seen within 15 minutes
  of the start (or of the first sample, if that came later); **late**:
  first seen after that; **left early**: last seen more than 15 minutes
  before the last sample, so a raid that clears early marks nobody.
  **Absent**: Confirmed, or signed up coming or late, and never seen,
  unless they said they can't come before the start. **No answer**: a
  member of the raid's team who never signed up, was never placed and
  was never seen. Absent and no answer need records covering at least
  half the raid. A character someone brings counts as theirs, and an
  alt as its main.
- **Finals and corrections.** A recorder's client finalizes a raid by
  itself half an hour after its end, within 7 days of its start: the
  recorder online with the lowest name first, the others 5 minutes
  later if it still isn't done. A correction outranks the mark,
  Finalize keeps every one, and **Clear correction** takes one away; at
  most 80 a raid. With no record at all, a raid is **Not recorded**
  until someone with Raid leader marks it (**Confirmed present**, or
  one by one).

## Bounties

- **A claim is a promise of a screenshot.** Addons get no combat log on
  Forever, so the addon cannot see a kill. Targeting a player of the
  other faction a bounty is on prints a reminder to screenshot the kill
  (and which key takes one), once per bounty per session; never a
  player of your own faction who shares the target's first name. The claimer posts the screenshot
  in the bounty channel on Discord; a bounty manager checks it there,
  then approves or rejects the claim in Manage Bounties.
- **An approval is a record, not a payment.** It tells the officer who
  pays the reward who earned it; the addon moves no gold. Anyone
  running a modified addon could pass on a verdict in someone else's
  name (above), so whoever pays checks the screenshot first.
- **Several can claim at once.** The bounty is pending until one claim
  is approved; if two are, the earlier claim wins. A rejected claim
  doesn't hold the bounty up, and its claimer may claim again. A
  poster can't claim their own bounty.
- **Claims and verdicts wait for the login compare.** For the first
  twenty seconds or so after logging in, the copy saved last session
  may be out of date (a bounty shown open that the guild has seen claimed), so
  claiming and judging say "Still checking the guild's bounties" until
  the guild has answered.
- **Notices in chat.** A new bounty (everyone), a new claim (bounty
  managers), the verdict on your claim, and your claim withdrawn by a
  manager. Verdicts made while you were offline are told once you log
  in, and a bounty manager hears how many claims are waiting. Only what
  changes what your client shows is told: a bounty passed on again in
  a compare never looks new.
- **Limits.** A reward is 1 to 999999 gold; a target 40 characters, a
  note 60; 25 live bounties per poster.

## Excommunication and your blocklist

Two lists, on one tab. **Excommunication is the guild's**: kept by those
the Guild Master allows, shared with every member, and for good.
**Blocklisting is yours**: anyone can blocklist anyone but themselves,
it hides for you alone, and it never leaves your computer.

- **What it does.** On every client running the addon with **Hide
  messages and invites from excommunicated players** on (Settings; on
  unless turned off), a player on the guild's list has
  their chat kept out of the chat frames (say, yell, emotes, whispers,
  guild, officer, party, raid, instance and channel chat, AFK and DND
  replies), and their group invites are declined with a line in chat
  that says which list it was. A player on your blocklist the same, on
  your client alone, whatever that option says. Nothing is deleted:
  lift them, take them off your blocklist, or turn the option off (for
  the guild's list), and their next line shows. The tab counts the
  lines hidden this session, by either list.
- **Your own choice.** Any member can right-click a player on the
  guild's list and show their messages anyway: their chat and invites
  come through on that member's client only. The choice is kept per
  guild with the entry as it was added, so a player lifted and listed
  again is hidden again until chosen again. It never lets a player on
  your own blocklist through.
- **Your blocklist.** Anyone's, in a guild or out of one: for good, or
  for 1, 7 or 30 days, with a reason if you like. It hides for you
  alone, and nothing about it is sent: no addon message, no chat line,
  nothing in the guild's copy, so nobody else sees it, not even the
  Guild Master, and nobody else's client hides anyone because of it. It
  stays on this computer, in your saved variables (account-wide, so it
  outlasts a /reload and a change of guild). The Guild Master can be on
  it, as with /ignore. Blocklisting someone already on it replaces their
  entry; right-click removes them at once. An ended blocklisting stays,
  dimmed, for a week, then goes. At most 300 players at a time.
- **Speech bubbles still show.** They are drawn by the game, not by the
  chat frames, and no filter reaches them.
- **How a player is matched.** By their character's GUID when **Use
  target** filled it in, whatever name they show; otherwise by name
  without realm, in any case. A one-word entry (Forever often shows
  only a first name) matches everyone with that first name. Never the
  Guild Master by the guild's list, whatever it says (your blocklist
  may hold them), and never your own lines. Until the guild roster has
  been read at login, nobody on the guild's list is hidden: who the
  Guild Master is comes from the roster. Your blocklist doesn't wait.
- **The guild's list.** An excommunication is for good, until it is
  lifted. The list holds at most 300 players.
- **Guild blocklistings of the older kind.** The guild's list can hold a
  blocklisting for the whole guild, for good or for a number of days.
  No client makes new ones (blocklisting is personal), but the addon
  keeps, passes on and hides any already on the guild's list, until they
  end or are lifted: they show in the guild's part of the tab as
  Blocklisted, those allowed to keep the list can lift them, and members
  can see them anyway. Once one has ended it stays on the list, dimmed,
  for a week.
- **Not secret.** Every member sees the guild's list in the tab, names
  and reasons included, and it is in the saved variables of every member
  running the addon anyway. Adding and lifting are for those allowed to
  keep the list.

## Exporting to the site

`/fg export`, or **Export to website** in Raid Builder, opens a copy
box holding every raid group (hidden ones included) with when and by
whom it was last changed, who is on each, and every member's role, as
JSON. The format is `docs/14-raid-groups-export-format.md` in the
site's repository.
It is always the saved data, never the builder's unsaved draft.

**The site's import is not built yet.** The format is fixed now so the
import can be written against it later; docs/14 says how it maps onto
`raid_groups` and `raid_comp_members` and what the import must refuse.
When the import is switched on, change `HINT` at the top of `Export.lua`
to say where to paste it.

**forevercommunity.org.** The **Export** and **Import** tabs (Admin, Raid
leaders) exchange the guild's data with forevercommunity.org as plain JSON,
copied and pasted: an addon cannot make web requests. The contract is
`docs/forevercommunity-format.md` in this repository, with JSON Schemas
(`docs/schema/`) and examples (`docs/examples/`) the test harness holds the
addon to byte for byte; the site is written against the document. The
export carries the guild bank, the roster, the raid groups, the loot history
and the raid signups (times in Unix seconds, UTC; only the addon's own codes
become words). An import brings raid events (created, updated or cancelled,
each keeping the site's id so a re-import updates the same event), signups
made on the site (written by the Raid leader for the player, marked as from
the site; the player's own signup in game always wins over one), raid
groups, roles and loot corrections (each with its audit entry, the reason
starting `forevercommunity.org: `). Only the site's id on raid events and the
site mark on signups are new in the shared copy; a 1.0.0 client sees an
imported raid without its id and does not see site signups, so the guild
updates together.

## On Forever

- **Forever only.** The addon has one TOC, `ForeverGuild.toc`,
  interface 16001. Forever loads the plain TOC whichever suffix it
  reads, since a client falls back to it.
- **An addon cannot write the guild information or officer notes.** See
  "Where the data lives". Nothing is read from either: anything in
  the guild information or in officer notes is ignored.
- **Names on Forever:** keys
  are full names (`Malietho Solin-ClassicBetaPvP2`), a name is never
  split at a space, and your own name comes from your GUID (`ns.me()`),
  not `UnitName`.
- **One realm is several servers.** The realm a player picks (PvP, PvE,
  RP, RP-PvP) is several internal servers joined together ("CAMWOW US1
  Realm 2 PvP", "CAMWOW US2 Realm 6 PvP"...), and one guild has members
  on several of them; guild addon messages reach them all. The game
  gives a name without its server when the character is on your own
  server, and with it otherwise, so the same guildmate is `Name` on one
  client and `Name-CAMWOWUS1Realm2PvP` on another, and each client
  completes a bare name with its own server. `Realms.lua` answers every
  question about servers: which belong to one realm (the server name's
  own words, "RP PvP" before "RP" before "PvP", then Hardcore, then PvE
  or Normal, else the realm number, odd PvE and even PvP, as
  forevercommunity.org reads them; for a name that says neither, such as
  the beta's ClassicBetaPvP2, the guild's own roster; Oceania's servers,
  "CAMWOW AU1 ...", are a realm of their own), whether two names
  are one character (`Realms.same`, used by Store.canonical and every
  comparison), and the key a name goes into (`Realms.key`: without its
  server, or with it when two members share a name on two servers, which
  keeps their signups, bounty claims and verdicts apart; their alt links,
  attunements, professions, lineup places and loot are still kept by the
  name alone). This account's saved data for a guild is kept per realm
  (`PvP realms/<guild>`), not per server, so your characters on two
  servers share their list, main, saved copy and choices; what 1.2.0 and
  older saved per server is merged into it at load. The layer graph is
  per realm too: the servers a guild spans share one world. The
  forevercommunity.org import accepts a guild named by any server of
  your realm. `/fg comms` shows your server, your realm and the servers
  your guild's roster shows. While anyone still runs 1.2.0 in a guild
  with two members of one name, the compare bucket holding that pair's
  signups, claims and verdicts never agrees between the versions (1.2.0
  keeps one of the pair): it is sent again on each compare, no more,
  until everyone has updated.
- **Addon messages can be held back** (messaging lockdown) or arrive
  late. The send queue waits out a lockdown and retries a message the
  client refuses, as Systematic Layers does. An item carries its own
  stamp, so one that arrives late cannot overwrite a newer one. A claim
  made during a lockdown reaches the officers when it ends, and the
  Bounties tab says so. An attendance record waits out combat and a
  lockdown, and a newer one takes the place of one still waiting in the
  queue.
- **Values the game withholds** (secret values, in a restricted state)
  are never compared: every name, GUID and faction the chat filter, an
  invite, **Use target** or an attendance look is handed goes through
  `ns.usable` first, and a look with any raid member withheld is
  skipped whole. A chat line whose sender is withheld goes through.
- **`UnitName` gives a target's first name only.** **Use target** takes
  the full name from the guild roster by GUID, else from
  `GetPlayerInfoByGUID` when it has a surname, and otherwise fills in the
  first name and asks for the surname. Attendance and invites find raid
  members by GUID for the same reason.

## Notes for anyone editing it

**1.4.1 has run in a fake client only.** It makes the addon far lighter on memory and on the game's garbage collector
(the guild's key and realm worked out once, names folded without a table per letter, the check of every shared item's
author skipped when only items changed, the Professions index a fraction of its size and its tab counting crafters
rather than listing them, and the heavier tabs redrawn every 30 seconds while nobody is using the window). Check in
game: `/dump collectgarbage("count")` before and after a minute on the Professions and Raid Signups tabs, the
crafter counts on the Professions tab, and a status line clearing after a click. **1.4.0** adds the guild map (class icons on the world map for guildmates who share
their place, off until each player turns it on) and makes the Professions tab cheap: item loads it didn't ask for no
longer rebuild it, those it asked for are gathered into one pass, names are kept for the session, and one pass checks
the guild's copy once. Check in game: the pins on a zone and on its continent, at both zooms, and the Professions tab
while hovering recipes and typing a search. **1.3.6** shows the crafted item's tooltip in Professions, offers only the raids
open on Forever as raid titles, splits the Addon Audit into With and Without tabs with a right-click to whisper or ask
for the addon, and adds the Guild Manager's addon request message. Check in game: an item tooltip on a recipe row, the
whisper the Ask sends, and the message box at the window's smallest size. **1.3.5** puts the sidebar's Guild and Raids groups in an order of their own (Raid
Groups and Raid Builder under Raids), makes Call to Arms a right the Guild Master gives (its alerts and map pin off
until each member turns them on), and adds the Addon Audit. Check in game: the Guild Manager's seven rank columns and
seven grant columns at the window's smallest size (in Spanish too), the sidebar with the Guild Master's twenty tabs at
16 px each, and a call from a 1.3.0 client reaching nobody on 1.3.5. 1.3.0 added guildmates on several servers of one
realm syncing as one guild, and authority that follows changes in leadership; nobody has tried either in game yet: guildmates on two servers of a realm
(US1 Realm 2 and US2 Realm 6, say) seeing each other's signups and changes, and the Guild Master passing the guild on
to someone on another server. 1.2.0 added the Spanish translation, which nobody has seen in game yet either: every
tab in Spanish at the window's smallest size (Spanish runs about a fifth longer than English, and some buttons, column
headings and labels are tight), and the Language setting switched both ways. 1.1.2 renamed the personal list the
blocklist, and 1.1.1 added the professions to
1.1.0's Export; the Export and Import tabs are still unchecked in game: a paste of some 200 KB into the Import box and
the copy box's text copied out whole (how long each takes, and what the
client's edit box does with that much), both boxes at the window's
smallest size, and the sidebar with the Guild Master's tabs at their
shortest. Nothing of 1.0.0 has been seen in
game yet either, apart from Call to Arms and the personal blocklist, which an
earlier build of this code showed working on 2026-10-06 (the guild chat
line, the alert, the button's countdown; the members' view of the
excommunication list; a blocklisted player's chat hidden for that
client alone, kept with the hiding option off and over a /reload,
right-click removes it). Before it goes to the guild, check: drag and
drop (onto, between and off Raid Builder's cards, and between Raid
Signups' columns; a right-click cancels; letting go must not also click
the row under the cursor); the new checkbox (its hover tint), the gold
gradients (the header bar) and the icons (the sidebar's, and the round
minimap icon); the raid times from Forever's calendar
(`C_DateAndTime.GetCurrentCalendarTime` and its `monthDay` and `minute`:
a raid set for 8:00 PM must read 8:00 PM on the realm's clock, whatever
the computer's time zone); and the invite flow (**Invite N online**,
and a raid group's invites now that they find alts: four first, the
rest once the party is a raid). Also worth a look: the sidebar at the
window's smallest size, with and without the gated tabs; and whether
`UnitIsConnected` gives false or nil for a raid member who is offline
(attendance handles both).

**Several servers (unreleased) has run in a fake client only**
(`tests/guild/test_v9_cross_server.lua`, `tests/guild/test_v9_realms.lua`), which
assumes the game hands another server's names as `Name-Server`, spelt as
`GetNormalizedRealmName` gives it there. Check in game, on two
guildmates' clients on two servers of one realm: what
`GetNormalizedRealmName()` returns on each; the raw roster names and
addon-message senders each is handed for the other (`/fg comms` shows
the servers the roster gives and the last sender); a whisper and a group
invite across servers; that both servers' calendar clocks agree (raid
times are shown on your own server's); and, for the layer graph, that
two guildmates in one Orgrimmar read the same layer.

**Languages.** English and Spanish (`Locales/`): every string shown goes
through `L["English"]`, and the Spanish is in `Locales/es/`, a file per
area. How to add a string, and what must never be translated:
`docs/localization.md`; the Spanish words to use:
`docs/localization-glossary.md`; `node tests/guild/check_locale.js` checks
the translation against the code.

**Protocol.** Prefix `ForeverGuild`, protocol `4`, GUILD only:
nothing is whispered. `Comms.lua` lists its own tags (status, query,
chunks); `CallToArms.lua` adds `T`, a call to arms (not stored, nothing
to sync); `Config.lua` adds three: `C` carries a change, `Y` sends a
client's sixteen bucket checksums, `A` answers one bucket. The items in
them are `P` (the permissions), `G` (a raid group), `R` (a role), `B`,
`H` and `V` (a bounty, a claim, a verdict), `X` (an entry on the
excommunication list), `E` (a raid event), `N` (a
signup), `M` (a place in an event's lineup), `W` (an officer's
attendance record), `F` (an event's final attendance) and `L` (a
character's alt link), `D` (a master looter's loot
session), `U` (a Raid leader's edit of a drop), `Z` (an audit entry),
`Q` (the loot threshold), `T` (a character's attunements), `S` (a
character's profession), `O` (a craft request), `I` (a claim on one),
`K` (a guild bank tab, or the bank's gold), `J` (who may call to
arms, 1.3.5: an item of its own, so a 1.3.0 client, which skips it,
still reads the permissions) and `A` (the addon request message, 1.3.6,
the Guild Master's: its commas and the like kept, written `%XX` on the
wire);
`Config.lua`'s header has their wire forms. A
player's own blocklist has no message: it is never sent. A message can
take a slot in the send queue: a newer attendance record
takes the place of the same record still waiting there (`Comms.lua`).
A message under another protocol is ignored apart from the version
number in its sender's status, so someone on a newer build is still told
to update. The guild prefix is this addon's own: no other addon's messages
are heard, and none of this addon's are heard by another. (The Layers engine
keeps its own prefix, `SysLayers`, shared with Systematic Layers.)

