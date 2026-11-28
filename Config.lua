--[=[---------------------------------------------------------------------
  Config — everything the guild shares through the addon: the Guild
  Master's permissions and personal grants, the raid groups and who is
  on them, every member's role, the raid events with their signups,
  lineup, attendance records and finals, every character's alt link, the
  bounties with their claims and verdicts, and the excommunication list.

  WHY THE ADDON KEEPS IT ITSELF

  The game keeps addons out of every guild-wide store: the guild
  information text can't be written, and on Forever neither can officer
  notes (C_GuildInfo.SetNote is for the Blizzard UI alone; the old
  GuildRosterSetOfficerNote is gone). So every client running the addon
  keeps a copy, saved in SavedVariables, and the copies are kept in step
  over addon messages: a change goes to the guild at once, and a client
  that logs in compares its copy with everyone online and is sent what
  it lacks.

  ITEMS

  Each stamped with the server time it was last changed and by whom
  (full name), keyed:

    P            ranksEdit, ranksBuild, ranksBounty, ranksBountyMgr,
                 ranksExcom, ranksRaids, ownRole, discord (the bounty
                 channel's name, "#bounties" when none is set), the
                 personal grants (name -> any of b e m p r x), and resetAt
    G1 ... G9    a raid group: name, size, visible, members; or a
                 tombstone once deleted, so a client that missed the
                 delete cannot bring it back
    R:<name>     one member's role: T, H, D, or none
    B:<id>       a bounty: reward (gold), poster, target, note; or a
                 tombstone once removed (it keeps the poster). The id is
                 <created>.<hhhh>: the stamp it was first posted at, and
                 four hex digits of a hash of the poster's name without
                 realm, so an id belongs to its poster for good
    H:<id>:<who> a claim on that bounty, <who> the claimer's name without
                 realm (as the claimer is spelt): claimer, claimT (when
                 claimed); or withdrawn
    V:<id>:<who> a verdict on that claim: a(pproved) or r(ejected), the
                 claimT it judged, judge and judgedAt
    X:<name>     an excommunication (kind e) of a player who need not be
                 a member, or a blocklisting (kind b, until expires, 0
                 for good): a blocklisting shared by 1.1.0; 1.2.0 never
                 creates one (blocklisting is personal now: Blacklist.lua,
                 never shared). Name as typed, guid when known, reason,
                 addedBy, addedAt; or lifted (the name kept). <name> is
                 the name without realm, case-folded (Store.fold)
    E:<id>       a raid event: creator, title, start (at, server time),
                 duration in minutes, size, team (a raid group's id, or
                 none), note, series (the first event's id, on each one
                 Repeat weekly made), cancelled, and (1.1.0) site: the
                 forevercommunity.org id of an event imported from there
                 (1 to 32 of A-Z a-z 0-9 _ -, kept through every edit);
                 or a tombstone once
                 deleted (it keeps the creator). The id is <created>.
                 <hhhh> as a bounty's is, the hash of its creator's name
    N:<id>:<who> a signup for that event, <who> the character's name
                 without realm: status (y coming, m tentative, l late,
                 n can't), role, the character it brings (itself, or
                 another of the player's), note, the event's start as it
                 was when it signed (at), and when it first said coming,
                 tentative or late (signed, kept through every edit).
                 (1.1.0) Or one made on forevercommunity.org, via =
                 "site": written by a Raid leader for the character the
                 key names (char), bringing itself. The player's own
                 signup always wins over such a one, whatever the stamps
                 (newer)
    M:<id>:<who> a lineup place, <who> the player's name without realm:
                 lane (c confirmed, b bench, - back to signed up) and the
                 event's start (at)
    W:<id>:<who> an attendance record, <who> its recorder's name without
                 realm: the event's start (at), how many samples (n), the
                 minutes from the start its samples covered (cover = {
                 first, last }), and for each character seen, by name
                 without realm, its first and last minute and how often
                 (seen, at most 80: a raid of 40 and everyone who swapped
                 in or out of it)
    F:<id>       an event's attendance once finalized (final), or being
                 corrected before that: its start (set once, never copied
                 from the event again), title and team, the marks derived
                 when it was finalized and the corrections, by player name
                 without realm (at most 80 each): p present, l late, e left
                 early, a absent, x excused; n (marks only) a team member
                 who never answered
    L:<who>      a character's alt link, <who> its name without realm:
                 its GUID, its main (name without realm, itself on a
                 main), and on a main the alts it lists (at most 20).
                 Linked only when both agree (Alts.lua)

  2.0.1 (design/2.0.1.md) adds the guild's loot history, attunements,
  professions, craft requests and bank. A <sid> is a loot session's id,
  <created>:<the master looter's name without realm>; a <rid> a craft
  request's, <created>:<the requester's>:

    D:<sid>      a loot session, recorded by the raid's master looter
                 alone: the raid event it belongs to (or none: an ad-hoc
                 session, named by its instance and date), the instance,
                 whether it is closed, the bosses (sources) in order, and
                 every drop at or above the threshold in order (at most
                 150): its item, its boss (a place in that list, 0 when
                 not known), and undistributed (-), assigned (a) or traded
                 inside the instance (t), to whom (a name without realm)
    U:<sid>:<ref> an edit of one drop by a Raid leader: the drop as shown
                 from then on (item, boss, state, to). A state is also
                 given (g, a Raid leader's choice), disenchanted (d),
                 banked (b), rotted (r) or deleted (x). <ref> is the
                 drop's place in the session (1, 2, ...), or for a missed
                 drop a Raid leader added, an id <created>.<hhhh> (the
                 hash of the adder's name)
    Z:<sid>:<ref>:<at>:<who>
                 an audit entry, written once by <who> (without realm),
                 the editor or the master looter's client raising a flag,
                 at <at>: the drop's state before (none for an added one)
                 and after, the flag (l: traded after leaving the
                 instance, not counted) and the reason
    Q            the guild's loot threshold: a quality, Rare (3) when unset
    T:<who>      a character's attunements: two sets of bits over the
                 shipped list (DataAttunements.lua), done and known (an
                 attunement it hasn't checked yet is unknown)
    S:<who>:<prof> a character's profession (prof: its skill line id):
                 skill and its cap, the recipes it knows as bits over the
                 shipped catalogue (DataRecipes.lua) and the ids of any
                 outside it (none until its window has been opened:
                 scanned), and when each cooldown is ready; or dropped
    O:<rid>      a craft request: the recipe or item, how many, "I have
                 the mats" (h) or "need mats" (n), a tip in gold, a note,
                 open (o), done (d) or cancelled (c)
    I:<rid>:<who> a claim on it, "I'll make it", by <who> (without realm):
                 made (c) or withdrawn (w)
    K:<n>        a guild bank tab (n: 1 to 8) as it was last seen: its name,
                 its icon (a file id, or the name of one in Interface\Icons)
                 and its slots (up to 98: place, item id, count); who saw it
                 (any member who had it open and could view the tab) and when
    K:g          the bank's gold (copper), seen the same way

  1.3.5 adds one, the Guild Master's alone:

    J            who may call to arms: the ranks (as the perms' sets, laid
                 out again by the rank history), and members by full name

  1.3.6 adds another, the Guild Master's alone:

    A            the message the Addon Audit whispers to a member asked to
                 get the addon, as the Guild Master typed it (commas and
                 all); empty for each client's own default, in its
                 language
                 (the Guild Manager's c grants). Not in P, whose wire form
                 a 1.3.0 client reads field by field: an item of its own
                 kind, which such a client skips (it decodes item by item),
                 so it still takes the perms. Its bucket then differs from
                 theirs until they update, once anyone has the right; none
                 is made while nobody has it (Config.setPerms). Wiped by a
                 remove all, as any item stamped before it is

  Lists and sets of names inside items (a lineup place's player, the
  characters an attendance record saw, the marks and corrections, a
  link's main and alts) hold names without realm, sorted on the wire:
  half the bytes, and nothing for two clients to disagree on (each holds
  a name from another internal server with that server's name, and its
  own server's without: Realms.lua). The tabs show them through
  Store.canonical. Two members who share a name on two servers share it
  there too; only a signup's, claim's and verdict's key tells them apart
  (Realms.key).

  History shown in the window is stored, never read off t and by: a
  claim's claimT, a verdict's judge and judgedAt, an entry's addedBy and
  addedAt, a bounty's and an event's created (the id), an event's
  creator, a signup's signed, a final's start. So the Guild Master's
  client can make an item over in its own name (below) without changing
  what it says, or breaking the match between a verdict and its claim.

  Newer wins, item by item: the later stamp, and on the same second the
  greater author name (then the greater wire form), so every client that
  holds the same items resolves them the same way. A received stamp more
  than two minutes ahead of the server is refused: each client would
  hold it to its own moment of receipt, and no longer agree on which
  copy is newer.

  resetAt is the Guild Master's "remove all": every group, role,
  excommunication and alt link stamped at or before it is gone, and
  every bounty created at or before it with its claims and verdicts, and
  every raid event created at or before it with its signups, lineup,
  records and final, and every loot session opened at or before it with
  its edits and audit entries, and every craft request with its claims
  (attunements, professions, the threshold and the bank by their own stamp), on
  every client, as soon as that client holds the
  perms carrying it. One field does what a tombstone per item would, and
  covers items this client never heard of. A character logged in when it
  takes such perms publishes its alt link again (Config.onReset).

  WHAT IS DROPPED

  The same on every client, on receipt, on a retry, at load and before
  every digest, so copies still compare equal:

    a claim or verdict whose bounty is a tombstone (and one arriving
    while the tombstone is held is refused)
    a bounty, claim or verdict whose bounty was created 180 days ago
    a blocklisting seven days after it ended: not dropped but made a
    lift, in its own stamp and author's name (and taken as that lift
    when it arrives). Every version of an entry shares its key but not
    its end, so dropping it would leave nothing newer than a version it
    replaced, and a client offline since (still holding that one, an
    excommunication for good, say) would bring it back on every client.
    All versions of a bounty share their id's created, so the horizon
    takes them together and leaves none to come back.
    a raid event 210 days after its id's created, every version and the
    tombstone alike (its start is at most 120 days after created, so this
    is 90 days past the start at least), and with it what is left of it
    a raid event's signups, lineup places, attendance records and final
    once the event is a tombstone (and one arriving while it is held is
    refused)
    a signup, lineup place or attendance record seven days past the
    event's start: the start the event says while it is held, else its
    own (an edit can move the start, and the event's word is the
    newest); and in any case with the event, by its id's created
    a final 90 days past its own start, set once and the same in every
    version for that reason
    a loot session, its edits and its audit entries 180 days after the
    session's created (the key holds it); a craft request and its claims
    7 days after the request's. Nothing of either is ever a tombstone, so
    a whole family goes at once, by its key, and nothing needs a cascade
    (a deleted drop is an edit that says so, its audit entries kept)
    attunements, professions and the threshold: never by age; with
    their author (set aside) or by a remove all
    a bank tab and the gold: never by age (a snapshot is as old as its
    last opener); a remove all, or made over in the Guild Master's name
    once its author leaves

  Every horizon is read off the items themselves (an event, and an item
  of that event), never off anything this client alone knows, so every
  client holding the same copy drops the same items at the same moment.

  The API refuses a 26th live bounty by one poster and a 301st entry on
  the excommunication list. The raid events' own limits (40 events not
  yet over, how far a start may move, signing up for an event that is
  over or cancelled, whom a signup may bring) are Raids.lua's and
  Attendance.lua's, for their own edits: never checked on receipt (WHO
  MAY CHANGE WHAT).

  WHO MAY CHANGE WHAT

  Checked by every client, for its own edits and for every item it
  receives, against its own read of the roster:

    P      the Guild Master only
    G      a builder: the GM, a rank the perms make builders, or a
           personal "b" grant
    R      a role editor (the GM, a rank, or an "e" grant), or the member
           themselves while the perms let members set their own role
    B      its poster, while they may post bounties (a rank, a "p"
           grant, or managing them); or a bounty manager (the GM, a
           rank, an "m" grant)
    H      the claimer themselves, any member; or a bounty manager
    V      a bounty manager, and never on their own claim unless they
           are the Guild Master
    X      whoever may excommunicate (the GM, a rank, an "x" grant)
    E M F  whoever may set up raid events (the GM, a rank, an "r" grant)
    W      its recorder themselves, while they may set up raid events
    N L    the character the key names, any member; (1.1.0) a signup
           via "site" whoever may set up raid events, for the character
           the key names (never themselves)
    D      the master looter the key names, while they hold Raid leader
           (the Raid leader right, as for attendance records)
    U Q    any Raid leader
    Z      the author the key names, while they hold Raid leader
    T S    the character the key names, any member
    O      the requester the key names; I the crafter it names
    K      any member: the newest snapshot of a tab wins (by its stamp,
           the one who saw it kept inside the item as who and at, so the
           Guild Master's client making one over keeps them)

  Whether an item is well formed and who may author it is read off the
  item, its key, the roster and the perms, and nothing else: never
  another item, and the clock only for a stamp ahead of it. Two clients
  that heard the same items in another order, or at another time, must
  still take the same ones. (The horizons, WHAT IS DROPPED, read the
  clock, and for an event's parts the event: the same for every client
  holding the same copy, and settled as the copies are.) Whether a raid
  event is open, cancelled or over, whether a signup came late or may
  bring that character, how many events there are: Raids.lua's and
  Attendance.lua's to check, for their own edits. A signup or record for
  an event this client has not heard of is taken as it is.

  Every writer here builds its item the way a receiver rebuilds it from
  the wire (normalize) and commits exactly that: one byte of difference
  and the author's digest would never match anyone's again.

  An author is judged by the rank they held when the item was made (its
  stamp; the rank history, CHANGES IN LEADERSHIP in Store.lua), with
  the perms in force now: what a Guild Master, an officer or anyone made
  while they had the right stays good after they lose it or leave the
  guild, on every client, a first install's and a stale copy's included;
  what they make after is refused. A stamp is the author's word, so an
  item counts as made no earlier than it could have reached us
  (Raid.arrived: a change, just now; one passed on, at its stamp unless
  we were reading the roster then and it should have come), and that
  moment is kept with the saved copy. What a guildmate says its author
  just lost a rank for waits for our own roster read (Store.unsettled). An item whose key names its only
  author (FIXED, below) is theirs while they are on our roster. An
  author we know nothing of is refused. A refused item is not taken, but
  kept aside (one per key, until a newer copy replaces it) and tried
  again when the roster, the rank history or the perms change: at login
  the answers can arrive before the roster has been read, and a
  builder's group would otherwise be lost to this client.

  The Guild Master's client keeps every item takeable: one whose author
  would no longer pass (a rank losing a right, members no longer setting
  their own role; and while a client of 1.2.0 or before is online, which
  judges by the roster now, a new Guild Master, a demoted officer, a
  builder leaving: Comms.oldPeers) is made
  over in the GM's name, unchanged. Otherwise a client with no copy yet
  would refuse what everyone else keeps. Where a newer copy of that item
  is held aside, that one is made over instead, so a removal, a
  withdrawn claim, a lift or a delete is never undone. So is any newer
  copy held aside whose own author no longer passes: where the GM's
  copy's author still would (a manager who took down someone else's
  bounty, then lost the right), and where the GM's client holds none at
  all (an officer who listed someone, approved a claim or built a group
  while the GM was offline, then left the guild or lost the right). Not
  the perms, nor a role (heldNewer says why). Every other client has
  set such a copy aside by then, so each passes on what it holds aside
  at the end of its answers (in no digest, and even after another's
  answer that lacked it), and answers the Guild Master's Y in every
  bucket where it holds something aside, even where the two digests
  agree (both copies lacking the item); and none takes an older copy
  over one it holds aside, or that copy would go round as everyone's.
  These live only in the memory of the clients that saw them, so they
  reach the GM's client only while one of those is online, and are lost
  once all of them have logged off first. A guildmate running a
  modified addon could have an item of its own held aside everywhere,
  and so made over by the GM's client; it could as well pass that item
  on in an officer's name (WHO SENT IT), so this gives it nothing more.
  A role of someone who left the guild is set aside, as everyone else's
  client does. So is, whatever the reason its author fails (left the
  guild, lost the right), every item whose key names its only author: a
  signup (N), an attendance record (W), an alt link (L), and since 2.0.1
  a loot session (D), an audit entry (Z), attunements (T), a profession
  (S), a craft request (O) and a claim (I). The GM can't
  write those, so a copy in the GM's name would be refused everywhere
  and never match; and none of them is passed on at the end of an
  answer, or kept from being taken by an older one (heldNewer). Raid
  events, lineup places and finals are made over as raid groups are,
  and so are loot edits and the loot threshold.
  Only once the session's first compare has had its answers, or a copy
  saved last session would be stamped over newer versions still on
  their way; the GM's own Save settings does it at once.

  WHO SENT IT

  The author's name is written inside the item, so anyone could write
  any name there. A C is a change, broadcast by its author: an item in
  it under someone else's name is dropped. An A passes on what its
  sender holds, so it carries other people's items, ours included (from
  another computer, or before our saved variables were lost), and those
  are taken on the roster check alone. A guildmate running a modified
  addon could therefore pass on items in someone else's name; nobody can
  do more without one. So a verdict is a record for the officer who pays
  out, never proof: they check the screenshot in Discord first.

  ON THE WIRE (Comms carries all three, in chunks when long; GUILD only)

    C;<item>^<item>...              a change, its author's own items
    Y;<digests>                     "compare with me": this client's
                                    sixteen bucket digests
    A;<to>^<bucket>^<digest>^<item>^<item>...
                                    one bucket of the sender's copy, for
                                    the asker <to>, and the sender's
                                    digest of that bucket; then the
                                    copies it holds aside there

    P,<t>,<by>,<e>,<b>,<p>,<m>,<x>,<r>,<1|0>,<resetAt>,<discord>,<grants>
                                    e b p m x r: the ranks (digits) that
                                    edit roles, build, post bounties,
                                    manage them, excommunicate, set up
                                    raid events; grants:
                                    Name-Realm=be~Name-Realm=bmpr
                                    (letters in bemprx order)
    G,<id>,<t>,<by>,<size>,<v|h>,<members>,<name>
                                    members: Name-Realm~Name-Realm; the
                                    group name last, cleaned
    G,<id>,<t>,<by>,-               a tombstone
    R,<t>,<by>,<T|H|D|->,<name>     the member's full name last
    B,<id>,<t>,<by>,<reward>,<poster>,<target>,<note>
    B,<id>,<t>,<by>,-,<poster>      removed
    H,<id>,<t>,<by>,<claimT>,<claimer>
    H,<id>,<t>,<by>,-,<claimer>     withdrawn
    V,<id>,<t>,<by>,<a|r>,<claimT>,<judgedAt>,<judge>,<claimer>
    X,<t>,<by>,<e|b>,<expires>,<addedAt>,<guid|->,<addedBy>,<name>,<reason>
    X,<t>,<by>,-,<name>             lifted
    E,<id>,<t>,<by>,<start>,<dur>,<size>,<team|->,<c|o>,<series|->[~<site>],<creator|->,<title>,<note>
                                    c: cancelled; title and note last;
                                    ~<site> (1.1.0) only on an event from
                                    forevercommunity.org
    E,<id>,<t>,<by>,-,<creator|->   deleted
    N,<id>,<t>,<by>,<y|m|l|n>,<T|H|D|->,<start>,<t-signed|->,<bring|->,<note>
                                    (1.1.0) a site signup's <by> is
                                    <by>=<the character, without realm>
    M,<id>,<t>,<by>,<c|b|->,<start>,<player>
    W,<id>,<t>,<by>,<start>,<n>,<first:last|->,<seen>
                                    seen: Name=first:last:count~...; the
                                    cover "-" only for a record of no
                                    samples (n 0)
    F,<id>,<t>,<by>,<start>,<team|->,<1|0>,<marks>,<fixes>,<title>
                                    marks, fixes: p=Name~Name/l=Name
                                    (a group per letter, p l e a x n)
    L,<t>,<by>,<guid|->,<main|->,<alts>
                                    alts: Name~Name; the GUID without
                                    its "Player-"
    D,<created>,<t>,<by>,<instance|->,<event|->,<o|c>,<drops>,<bosses>
                                    drops: <drop>~<drop>, in order;
                                    bosses: Name~Name, in order, last
    U,<created>,<looter>,<ref>,<t>,<by>,<drop>
    Z,<created>,<looter>,<ref>,<at>,<t>,<by>,<l|->,<drop|->,<drop>,<reason>
                                    before and after; the reason last
                                    a drop: <item>:<boss>:<state><to>,
                                    e.g. 16800:3:aMirelle Hart, 18205:0:-
    Q,<t>,<by>,<quality>
    T,<t>,<by>,<done>,<known>       bits: six to a digit, 0-9 A-Z a-z + /
    S,<t>,<by>,<prof>,<skill>,<max>,<known|->,<extra>,<cooldowns>
                                    known "-": not scanned; extra:
                                    id~id; cooldowns: spell:<ready>~...
    S,<t>,<by>,<prof>,-             dropped
    O,<created>,<t>,<by>,<o|d|c>,<prof|->,<recipe|->,<item|->,<qty>,<h|n>,<tip>,<note>
    I,<created>,<requester>,<t>,<by>,<c|w>
    K,<t>,<by>,<n>,<age>,<icon|->,<slots>,<name>
    K,<t>,<by>,g,<age>,<copper>
                                    age: how long before t it was seen
                                    (usually 0); <by> is <by>=<who> once
                                    the Guild Master's client has made it
                                    over (no one else may name a seer but
                                    themselves); slots: <place>:<item>[:<count>]~...
                                    (empty places left out); name last
    J,<t>,<by>,<ranks>,<names>      ranks: digits; names: Name-Realm~...
                                    (1.3.5)
    A,<t>,<by>,<text>               the text last, its % , ^ ~ = [ and ]
                                    written %XX (1.3.6)

  A signup's character, a record's recorder and a link's character are
  their author, so they travel once, as <by>, and the key is made from
  it; so are a loot session's looter, an audit entry's author, a
  sheet's character (T, S), a request's requester and a claim's crafter.
  A 2.0.1 <t> is the seconds after the session's or request's <created>
  (an audit entry's <at> after <created>, its <t> after <at>), and a
  cooldown's <ready> the seconds after the profession's t.
  "-" for an event's creator is its author again, for a signup's
  bring the character itself, for a link's main the character itself.
  <start> is at as the seconds after the event's created (the id's
  first part), and <t-signed> how long before its t a signup first said
  coming, tentative or late: short numbers, where a whole guild's worth
  of them goes in every first sync. Names inside lists are without
  realm, sorted.

  Text (targets, notes, the channel name, names on the list, reasons,
  event titles and notes, signup notes, boss names, audit reasons, craft
  request notes) is cleaned by Store.clean, which
  takes out every separator, so a field never holds one. The addon
  request message (A) is the one exception: Store.cleanMessage keeps
  them, and its wire form writes them as %XX.

  BUCKETS

  Every key falls in one of sixteen buckets, by a hash of the key, and
  each bucket has a digest: a hash of its items' wire forms in key
  order. Two clients holding the same items agree on all sixteen.

  A client asks at login, on Refresh, and every quarter of an hour (Y).
  Whoever differs in a bucket answers that bucket (A), on the guild
  channel, so everyone online takes it in. The answers are spread out,
  because the game lets a client send only about one message a second,
  and a first install can need dozens: the first addon user online by
  name answers within a second, the second after twelve, everyone else
  after half a minute. Each sends one bucket at a time, the next only
  once the last has left, and drops a bucket it was going to send once
  it hears an answer for the same asker whose digest matches its own
  (and that carried every copy it holds aside there); so the later
  ones answer only what the first could not. The Guild Master's Y is
  answered in every bucket where the answerer holds a copy aside too,
  its digest the same or not (see WHO MAY CHANGE WHAT). The perms bucket
  goes first, since the perms decide whether the rest are taken; then
  the first answerer goes up the buckets, the second down, and the rest
  start at a place of their own, so they do not follow one another. An answer of
  nothing still goes: it tells the asker that bucket holds something its
  sender lacks. The asker then sends its own copy of every bucket an
  answer to its Y showed different, once per Y; nobody answers that in
  turn.

  NOTICES

  Config.onTaken(fn) hears every received item this client takes:
  fn(key, before, after, live), before the item it replaced (or nil),
  live true when it came in a C. Bounty.lua turns that into chat lines.
  Config.onTakenBatch(fn) hears the same once per message (or retry):
  fn(events), each { key, before, after, live }, for notices grouped one
  line per change. Config.onReset(fn) hears a remove all: fn(resetAt),
  once the copy holds perms with a later resetAt than before, received
  or the Guild Master's own.
  Claims and verdicts made here wait for this session's first compare to
  have had its answers (Config.compared): a copy saved last session can
  show a bounty open that the guild has since seen claimed. That is
  counted from when the Y actually left, not from when it was queued:
  in messaging lockdown (a relog inside an instance, say) it can wait
  in Comms' queue for minutes, and nothing can answer it before it has
  gone. So are Config.synced, the window for sending back, and the
  Guild Master's adoptions.

  FOR THE RAID MODULES

  Raids.lua, Attendance.lua and Alts.lua keep their rules on top of a
  small layer here, and never reach into the items themselves:

    Config.eventKey(id), signupKey(id, char), musterKey(id, player),
    recordKey(id, recorder), finalKey(id), linkKey(char): the keys
    Config.keyKind(key)       kind, which, who of any key
    Config.newEventIds(n)     n fresh event ids for ns.me()
    Config.item(key)          a copy of the item held, or nil
    Config.each(kind, fn, id) every item held of a kind (of one event)
    Config.put(key, item, cb, opts), Config.putMany(list, cb)
                              our own edits, as one change (C)
    Config.sizes()            what the copy weighs on the wire, by kind

  put fills in what is ours to fill (by, t, the event's creator, a
  signup's character and signed), checks the author as every receiver
  will, normalizes, and commits exactly that. Each is described where it
  is defined, below.

  FOR THE FOREVERCOMMUNITY.ORG IMPORT (1.1.0, CommunityImport.lua)

    Config.roleChange(name, role), groupChange(id, def, expected)
                              what setRole and setGroup would do, done
                              nowhere: a change, true (nothing to send),
                              or nil and why
    Config.setRoles(list, answer)
                              many roles in one change, as setGroups
    Config.siteOk(id), Config.OWN_SIGNUP
                              an event's site id, and why a site signup
                              is refused over the player's own

  FOR THE 2.0.1 MODULES

  Loot.lua, Attunements.lua and Professions.lua the same way, through
  the same Config.item, Config.each, Config.put and Config.putMany, and:

    Config.lootId(created, looter), requestId(created, requester),
    splitId(id)               a session's or request's id, and back
    Config.lootKey(sid), lootEditKey(sid, ref), auditKey(sid, ref, at,
    author), thresholdKey(), attunementKey(char), professionKey(char,
    prof), requestKey(rid), craftClaimKey(rid, crafter): the keys
    Config.newLootSession(), newRequest(), newDropRef(sid),
    newAuditKey(sid, ref)     fresh ids and keys for ns.me()
    Config.lootThreshold()    the quality recorded from (Rare unset)
    Config.bankKey(n), bankGoldKey()
                              the keys of a bank tab (1 to 8) and the gold
    Config.bits(value, max), bitSet(bits, i), bitList(bits)
                              the bitsets
    Config.limits             the caps and horizons

  The rules of their own (who is the master looter, the loot window, a
  trade after leaving, which requests reach which crafters, what the
  shown state of a drop is) are those modules'; put refuses only what a receiver
  would, plus a sixth open craft request and an audit entry written
  again.

  The budget (design/2.0.1.md §8): the whole copy stays under 350 KB on
  the wire for the fixture guild of 150 members (375 characters) with
  180 days of loot, every character's attunements, two professions a
  main, a week of craft requests and the guild bank in eight full tabs
  (2026-10-25: 339.4 KB, of it 2.0's 181.7 and the bank's 7.6; the loot
  about 47 B a drop with its edits and audit entries).
-----------------------------------------------------------------------]=]

local _, ns = ...
local L = ns.L

local Config = {}
ns.Config = Config

local PERMS       = "P"
local MAX_GROUPS  = 10
local MAX_SIZE    = 40
local CLOCK_SLACK = 120         -- seconds a stamp may be ahead of the server
local MAX_ITEMS   = 2000        -- in one message: past any guild, so anything past it is junk
local MAX_HELD    = 500
local MAX_GRANTS  = 200
local BUCKETS     = 16

local DAY             = 24 * 60 * 60
local MAX_REWARD      = 999999
local MAX_TARGET      = 40          -- characters
local MAX_BOUNTY_NOTE = 60
local MAX_DISCORD     = 32
local MAX_REASON      = 60
local MAX_XNAME       = 40
local MAX_POSTED      = 25          -- live bounties per poster
local MAX_EXCOM       = 300         -- entries on the excommunication list
local MAX_DAYS        = 400         -- the longest a blocklisting can run
local HORIZON         = 180 * DAY   -- a bounty older than this is dropped
local EXPIRED_KEEP    = 7 * DAY     -- an ended blocklisting is kept this long
local DEFAULT_DISCORD = "#bounties"
local ID_PATTERN      = "^([1-9]%d*)%.([0-9a-f][0-9a-f][0-9a-f][0-9a-f])$"
local GUID_PATTERN    = "^Player%-%d+%-%x+$"
local GRANT_LETTERS   = { "b", "e", "r" }   -- the wire's order

-- Raid events and what hangs off them (E N M W F), and alt links (L):
-- their limits, letters, reasons and state here, and their helpers below
-- (function Raid.x), all in this one table. This file is at Lua's limit
-- of 200 locals in one chunk: anything new goes in a table like this
-- one, never in a local of its own.
local Raid = {
    HORIZON     = 210 * DAY,    -- an event, every version, past its id's created
    EARLY       = DAY,          -- a start no earlier than this before created
    AHEAD       = 120 * DAY,    -- ...and no later than this after it
    SIGNUP_KEEP = 7 * DAY,      -- signups, lineup places, records: past the start
    FINAL_KEEP  = 90 * DAY,     -- a final: past its own start
    TITLE       = 32,           -- characters
    EVENT_NOTE  = 80,
    SIGNUP_NOTE = 60,
    MIN_DUR     = 30,           -- minutes
    MAX_DUR     = 600,
    DUR         = 180,          -- when none is given
    SIZE        = 25,           -- players, when none is given
    SEEN        = 80,           -- characters one attendance record names (40 and their swaps)
    MARKS       = 80,           -- players a final marks, and corrects
    ALTS        = 20,           -- alts one main lists
    SAMPLES     = 9999,
    MIN_MINUTE  = -60,          -- attendance minutes, from the start
    MAX_MINUTE  = 720,
    NEW_IDS     = 40,           -- event ids handed out at once (Repeat weekly takes 8)

    STATUS = { y = true, m = true, l = true, n = true },
    LANES  = { c = true, b = true, ["-"] = true },
    MARK   = { p = true, l = true, e = true, a = true, x = true, n = true },   -- a final's marks
    FIX    = { p = true, l = true, e = true, a = true, x = true },             -- and its corrections
    MARK_ORDER = { "p", "l", "e", "a", "x", "n" },                             -- their groups on the wire
    -- Past MARKS, which marks a final keeps: those that say most first
    -- (who came, then who didn't), excused last (it counts for nothing).
    MARK_KEEP  = { p = 1, l = 2, e = 3, a = 4, n = 5, x = 6 },
    -- Kinds whose key names their only author (a signup, an attendance
    -- record, an alt link): never made over by the Guild Master's client.
    -- 2.0.1 adds a loot session, an audit entry, an attunement set, a
    -- profession, a craft request and a claim (Raid.More).
    FIXED    = { N = true, W = true, L = true, D = true, Z = true, T = true, S = true, O = true, I = true },
    -- Of those, the loot history's: a session and an audit entry whose
    -- author left or lost Raid leader are vouched for by the Guild
    -- Master's client instead, signed in its name with the key still
    -- naming their author, so the guild's history stays (the owner,
    -- 2026-10-25). Nobody else may sign one in another's name.
    VOUCHED  = { D = true, Z = true },
    -- Kinds keyed by a raid event's id: wiped and dropped with the event.
    OF_EVENT = { E = true, N = true, M = true, W = true, F = true },

    -- 1.1.0 (design/forevercommunity.md): an event made on
    -- forevercommunity.org keeps the site's id (site), at most this many of
    -- [A-Za-z0-9_-]; a signup made there is written by a Raid leader for
    -- the player (via = "site").
    SITE_ID      = 32,
    -- The refusals below are keys (ns.Lkey), shown in the player's
    -- language where they leave this file (fail, and the calls that
    -- answer with a reason), never compared once translated.
    NOT_SITE     = ns.Lkey("Only a Raid leader can sign someone else up from forevercommunity.org."),
    OWN_SIGNUP   = ns.Lkey("They signed up in game, and their own signup stands."),

    NOT_RAIDS    = ns.Lkey("You can't set up raid events."),
    NOT_OWN_CHAR = ns.Lkey("Only that character can change its own signup or alt link."),
    NOT_RECORDER = ns.Lkey("Only the officer who recorded it can change an attendance record."),
    BAD_ITEM     = ns.Lkey("That couldn't be saved: something in it is missing or out of range."),
    -- 1.3.5: who may call to arms, saved before the guild's copy could come.
    -- The addon request message when the Guild Master has set none (1.3.6).
    ASK_DEFAULT = ns.Lkey("Hey, Could you download ForeverGuild+ from curseforge its a required addon and it has a built in view of professions, group finder, bg finder and raid signups."),
    NOT_COMPARED = ns.Lkey("Still checking the guild's settings with everyone online. Try again in a moment."),
    GONE_ITEM    = ns.Lkey("That raid event is over or deleted, so it can't be changed any more."),
    TWICE        = ns.Lkey("The same thing is changed twice in one save."),
    WAIT_ROSTER  = ns.Lkey("Waiting for the guild roster to show a change in rank."),

    -- Config.onTakenBatch's and Config.onReset's listeners, a later
    -- resetAt taken but not told yet, and the event ids
    -- Config.newEventIds handed out this session.
    batchHooks  = {},
    resetHooks  = {},
    resetToTell = nil,
    issued      = {},
}

-- 2.0.1's kinds (design/2.0.1.md): loot sessions (D), loot edits (U),
-- audit entries (Z), the loot threshold (Q), attunements (T),
-- professions (S), craft requests (O), claims on them (I) and the guild
-- bank's tabs and gold (K). Their
-- limits, letters, reasons and helpers (function Raid.More.x), in this
-- table hung off Raid: no local is left for them.
Raid.More = {
    LOOT_KEEP    = 180 * DAY,   -- a loot session and its edits and audit entries, past its created
    CRAFT_KEEP   = 7 * DAY,     -- a craft request and its claims, past its created
    DROPS        = 150,         -- drops one session records
    BOSSES       = 40,          -- bosses (sources) one session names
    BOSS_NAME    = 40,          -- characters
    ITEM_MAX     = 9999999,     -- item, recipe and spell ids
    INSTANCE_MAX = 9999999,
    REASON       = 60,          -- an audit entry's reason
    QUALITY_MAX  = 7,
    THRESHOLD    = 3,           -- the loot threshold when none is set: Rare
    ASK_MAX      = 200,         -- the addon request message, characters (and at most 255 bytes)
    ATTUNE_BITS  = 64,          -- attunements the shipped list may ever hold
    RECIPE_BITS  = 1536,        -- recipes one profession's catalogue may ever hold
    EXTRA        = 40,          -- recipes a profession lists outside the catalogue
    COOLDOWNS    = 10,          -- cooldowns one profession shares
    COOLDOWN_MAX = 30 * DAY,    -- the furthest a cooldown's ready-at may be
    SKILL_MAX    = 1000,
    PROF_MAX     = 99999,       -- a profession's skill line id
    QTY          = 200,         -- a craft request's quantity
    TIP          = 999999,      -- gold
    CRAFT_NOTE   = 60,
    OPEN         = 5,           -- craft requests one member may have open (put's own rule)
    BANK_TABS    = 8,           -- guild bank tabs (the game sells eight)
    BANK_SLOTS   = 98,          -- slots in a bank tab
    BANK_COUNT   = 99999,       -- a stack in a bank slot
    BANK_NAME    = 24,          -- a bank tab's name, characters
    BANK_ICON    = 40,          -- an icon given by name, characters
    ICON_MAX     = 99999999,    -- an icon given by file id
    BANK_GOLD    = 10000000000000,  -- the bank's gold, in copper (a billion gold)

    -- The 64 digits of a bitset (attunements, a recipe catalogue): six
    -- bits each, the first digit holding bits 1 to 6; "0" is none set.
    DIGITS = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz+/",

    -- Every kind here; those whose key names their only author; the loot
    -- family and the craft family (wiped and dropped by the created
    -- stamp their key holds); those Config.each finds by a whole key.
    -- (1.3.5's J, who may call to arms, and 1.3.6's A, the addon request
    -- message, ride here too: keys of one letter, as the threshold's is.)
    KINDS = { D = true, U = true, Z = true, Q = true, T = true, S = true, O = true, I = true, K = true, J = true, A = true },
    LOOT  = { D = true, U = true, Z = true },
    CRAFT = { O = true, I = true },
    EXACT = { D = true, O = true, T = true, Q = true, K = true, J = true, A = true },

    -- A drop's state: undistributed, assigned (master loot), traded
    -- inside the instance, given (a Raid leader's choice), disenchanted,
    -- banked, rotted, deleted. A session records the first three only.
    STATES   = { ["-"] = true, a = true, t = true, g = true, d = true, b = true, r = true, x = true },
    RECORDED = { ["-"] = true, a = true, t = true },
    TO_NEEDED = { a = true, t = true, g = true },       -- a recipient required
    TO_NONE   = { ["-"] = true, r = true, x = true },   -- and none allowed
    FLAGS    = { l = true },                            -- traded after leaving the instance
    REQUEST  = { o = true, d = true, c = true },        -- open, done, cancelled
    MATS     = { h = true, n = true },                  -- I have the mats, need mats

    NOT_LOOTER    = ns.Lkey("Only the master looter who recorded it can change a loot record."),
    NOT_LOOT_LEAD = ns.Lkey("Only a Raid leader can record or edit loot, or set the loot threshold."),
    NOT_AUDITOR   = ns.Lkey("Only the one who wrote it can change an audit entry."),
    NOT_SEER      = ns.Lkey("Only the Guild Master can name someone else as having seen a bank."),
    NOT_OWN_SHEET = ns.Lkey("Only that character can change its own attunements or professions."),
    NOT_REQUESTER = ns.Lkey("Only the member who asked can change a craft request."),
    NOT_CRAFTER   = ns.Lkey("Only the crafter can change their own claim."),
    GONE_LOOT     = ns.Lkey("That loot is past the 180 days kept, so it can't be changed any more."),
    GONE_CRAFT    = ns.Lkey("That craft request has expired, so it can't be changed any more."),
    WRITTEN       = ns.Lkey("An audit entry is written once and never changed."),
    TOO_MANY_OPEN = ns.Lkey("You have 5 craft requests open already. Mark one Done or Cancel it first."),

    -- Keys handed out this session (Config.freshStamp), so the calls
    -- before a commit never clash.
    issued = {},
}

local ASK_DELAY     = 8         -- after login: the roster read, the guild known
local ASK_RETRY     = 2         -- ...and again this often while the roster is still empty
local ASK_TRIES     = 11        -- 8 + 11 * 2: half a minute, then ask regardless
local ASK_REPEAT    = 1         -- a second Y this soon is the same request (Refresh clicked twice)
local ASK_EVERY     = 30 * 60   -- a fresh compare, in case a change was missed
local ASK_JITTER    = 10 * 60
local ANSWER_FIRST  = 1         -- the first answerer waits this long
local ANSWER_SECOND = 12        -- the second, in case the first is held up
local ANSWER_REST   = 30        -- everyone else, when the first two had nothing
local ANSWER_STEP   = 3         -- ...plus this much per place past the second
local ANSWER_SLOTS  = 10        -- past the tenth, everyone waits the same
local ANSWER_SPREAD = 2         -- plus up to this much, at random
local ANSWER_POLL   = 1.25       -- a bucket on its way: look again this often
local ANSWER_GIVEUP = 60        -- ...and stop waiting for it after this long
local ASK_WINDOW    = 90        -- answers to our Y, and our sends back, this long after it
local SYNCED_AFTER  = 12        -- with nothing heard by now, there was nothing to hear
local ASK_IGNORE    = 20        -- another Y from the same player this soon is not answered again

-- Refusals: keys (ns.Lkey), translated where they leave this file.
local NOT_ON_ROSTER = ns.Lkey("The guild roster hasn't loaded yet. Try again in a moment.")
local ONLY_GM       = ns.Lkey("Only the Guild Master can change these settings.")
local NOT_BUILDER   = ns.Lkey("You can't build raid groups.")
local NOT_EDITOR    = ns.Lkey("You can't set other members' roles.")
local NOT_OWN       = ns.Lkey("The Guild Master has turned off setting your own role.")
local BAD_ID        = ns.Lkey("Raid groups are numbered 1 to 9.")
local BAD_SIZE      = ns.Lkey("A raid group holds 1 to 40 players.")
local TOO_MANY      = ns.Lkey("That raid group has more members than places.")
local BAD_DEF       = ns.Lkey("That raid group couldn't be read.")
local BAD_ROLE      = ns.Lkey("That isn't a role.")
local BAD_NAME      = ns.Lkey("That isn't a guild member.")
local TAKEN         = ns.Lkey("Someone else has just made raid group %d.")
local CHANGED       = ns.Lkey("Someone else has changed raid group %d since you opened it.")

local NOT_POSTER     = ns.Lkey("You can't post bounties.")
local NOT_MANAGER    = ns.Lkey("You can't manage bounties.")
local NOT_CLAIMER    = ns.Lkey("Only the claimer or a bounty manager can change a claim.")
local NOT_REMOVER    = ns.Lkey("Only the poster or a bounty manager can remove this bounty.")
local SELF_VERDICT   = ns.Lkey("Another officer has to approve your own claim.")
local STILL_CHECKING = ns.Lkey("Still checking the guild's bounties — try again in a moment.")
local NO_BOUNTY      = ns.Lkey("That bounty isn't posted any more.")
local BAD_TARGET     = ns.Lkey("Type the name of the player the bounty is on.")
local BAD_REWARD     = ns.Lkey("The reward is a whole number of gold, 1 to 999999.")
local TOO_MANY_POSTS = ns.Lkey("You have 25 bounties posted already. Remove one first.")
local OWN_BOUNTY     = ns.Lkey("You can't claim your own bounty.")
local CLAIMED_ONCE   = ns.Lkey("You've already claimed this bounty.")
local ALREADY_TAKEN  = ns.Lkey("That bounty has already been claimed.")
local NO_CLAIM       = ns.Lkey("There's no claim to withdraw.")
local CLAIM_JUDGED   = ns.Lkey("That claim has already been judged.")
local NOT_PENDING    = ns.Lkey("That claim isn't waiting for approval.")
local NOT_EXCOM      = ns.Lkey("You can't manage excommunications.")
local EXCOM_GM       = ns.Lkey("You can't excommunicate the Guild Master.")
local EXCOM_SELF     = ns.Lkey("You can't excommunicate yourself.")
local EXCOM_FULL     = ns.Lkey("The list holds 300 players already. Lift someone first.")
local BAD_XNAME      = ns.Lkey("Type the player's full name (2 to 40 characters).")
local BAD_KIND       = ns.Lkey("Blocklisting is personal now: it goes on your own blocklist.")
local NOT_LISTED     = ns.Lkey("That player isn't excommunicated or blocklisted.")

local ROLES = { T = true, H = true, D = true }

-- For /fg comms. rejected counts every item refused on receipt,
-- malformed and forged ones included; stale is an item no newer than
-- ours (or one that is gone: wiped or dropped); forged, one in a change
-- whose sender is not its author.
Config.stats = {
    accepted = 0, rejected = 0, lastFrom = nil, lastAt = nil,
    stale = 0, malformed = 0, forged = 0, asked = 0, answers = 0, suppressed = 0,
    sentBack = 0, sent = 0, held = 0,
}

local stats = Config.stats

-- The items in use: the saved table of the guild we are in (ns.db.cache
-- [guildKey].shared), or a table of our own while the guild is not
-- known yet, merged into the saved one once it is.
local items     = {}
local loadedFor             -- guild key items belongs to; nil while transient

local held      = {}        -- key -> { item, from, live }: refused, tried again later
local heldCount = 0
-- Local generation for safety of the cooperative GM orphan scan.
Raid.heldEpoch = 0
local askedAt               -- GetTime() our last Y was queued
-- Our Ys still on their way out (Comms items), and the GetTime() the
-- last and this session's first actually left. Messaging lockdown can
-- hold a Y in Comms' queue for minutes, and nothing can answer it
-- before it has gone: what waits for a compare counts from then.
local asking    = { queued = {}, sentAt = nil, firstSentAt = nil }
local askSeq    = 0
local sentBack  = {}        -- bucket -> true: sent back once already for our last Y
local pending   = {}        -- asker -> { buckets = { [b] = true }, theirs = digests, queued }
local askedBy   = {}        -- asker -> GetTime() of the last Y of theirs we took up
local heardAny  = false     -- any item or answer this session
local registered = false
local takenHooks = {}       -- Config.onTaken listeners

-- Derived, rebuilt when items change.
local digests               -- bucket -> number; nil when stale
local nextPrune             -- ns.now() at which an item next crosses a horizon
local groupsOf              -- full name -> { [id] = true }; nil when stale
local guidIndex             -- GUID -> X keys of entries not lifted, in key order; nil when stale

local function noop() end

--- Take note of our Ys that have gone (or been dropped) since we last
--- looked: Comms stamps sentAt on one that went.
function asking.look()
    local queued = asking.queued
    for i = #queued, 1, -1 do
        local item = queued[i]
        if item.done then
            table.remove(queued, i)
            local at = item.sentAt
            if at then
                asking.sentAt = math.max(asking.sentAt or at, at)
                asking.firstSentAt = math.min(asking.firstSentAt or at, at)
            end
        end
    end
end

-- ---------------------------------------------------------------------
-- Keys, names, hashes
-- ---------------------------------------------------------------------

local function groupKey(id)
    return "G" .. id
end

local function roleKey(name)
    return "R:" .. name
end

--- "P", "G", "R", "B", "H", "V", "X", "E", "N", "M", "W", "F", "L", and
--- what the key holds: the group's id, the member's name, the bounty id
--- (and for H and V the claimer's name without realm), the excommunicated
--- name's fold; the event id (and for N, M and W the character's, the
--- player's or the recorder's name without realm), the linked
--- character's name without realm.
local function keyKind(key)
    if key == PERMS then
        return "P"
    end

    local id = key:match("^G([1-9]%d*)$")
    if id and tonumber(id) <= MAX_GROUPS then
        return "G", tonumber(id)
    end

    local name = key:match("^R:(.+)$")
    if name then
        return "R", name
    end

    -- Removed in 1.9.9: B (bounties), H (claims), V (verdicts), X (exclusions)
    -- are not valid shared-data keys any longer. This also removes old
    -- SavedVariables records on load via sanitize().

    local event = key:match("^E:(.+)$")
    if event then
        return "E", event
    end

    local letter, eid, ewho = key:match("^([NMW]):([^:]+):(.+)$")
    if letter then
        return letter, eid, ewho
    end

    local final = key:match("^F:(.+)$")
    if final then
        return "F", final
    end

    local linked = key:match("^L:(.+)$")
    if linked then
        return "L", linked
    end

    return Raid.More.keyKind(key)
end

--- "Name Surname-Realm": the full name every client keys by. The
--- comparison that breaks ties is on this string, so it is taken exactly
--- as sent and never completed with a realm of our own. None of the
--- wire's separators may be in it.
local function validName(name)
    return type(name) == "string" and #name <= 64 and not name:find("[,%^|~=%c]")
        and name:match("^[^%-]+%-[^%-]*$") ~= nil
end

local function isInt(value, low, high)
    return type(value) == "number" and value == math.floor(value) and value >= low and value <= high
end

-- A 32-bit string hash. Exact in a double: h stays below 2^32, and
-- h * 33 + 255 below 2^38.
local function hash(s, h)
    h = h or 5381
    for i = 1, #s do
        h = (h * 33 + s:byte(i)) % 4294967296
    end

    return h
end

--- A name without its internal server (Realms.lua). A client holds a
--- name from another server with that server's name, and one it learnt
--- from an item may be spelt otherwise, so what is compared between
--- clients (digests, the tie-break) uses names without it; each client
--- stores and shows them as its own roster has them (canon, below).
local function bare(name)
    return ns.Realms.bare(name)
end

--- Two names for the same character, whatever server spelling each has
--- (Realms.same); two members who share a name are not.
local function sameName(a, b)
    return ns.Realms.same(a, b)
end

--- A role's key as compared between clients: the name by Realms.key
--- (without its server, or with it when two members share the name), not
--- the full name each client spells its own way.
local function bareKey(key)
    local name = key:match("^R:(.+)$")

    return name and ("R:" .. ns.Realms.key(name)) or key
end

--- The bucket a key's item is compared in: by its name without any
--- server, as 1.2.0 has it, so that a key two members who share a name
--- each have (with the server: Realms.key) sits in the bucket where a
--- 1.2.0 client holds it. Such a bucket still differs between the two
--- versions (1.2.0 keeps one of the pair, a newer client both) until
--- everyone has updated: one resend of it per compare, no more.
local function bucketOf(key)
    local kind, which, who = keyKind(key)
    if kind == "R" then
        key = "R:" .. bare(which)
    elseif (kind == "N" or kind == "H" or kind == "V") and who then
        key = kind .. ":" .. which .. ":" .. bare(who)
    end

    return math.floor(hash(key) % BUCKETS)
end

--- A digest as eight hex digits. In halves: %x takes the number as a C
--- long, which on Windows is 32 bits and signed, so anything from 2^31
--- up would come out wrong.
local function hex8(h)
    return ("%04x%04x"):format(math.floor(h / 65536), math.floor(h % 65536))
end

--- Eight hex digits back to a digest, or nil.
local function unhex8(text)
    if type(text) ~= "string" or not text:match("^%x%x%x%x%x%x%x%x$") then
        return nil
    end

    -- 65536.0: a Lua whose integers are 32 bits would overflow otherwise.
    return tonumber(text:sub(1, 4), 16) * 65536.0 + tonumber(text:sub(5, 8), 16)
end

--- A set of rank indexes 0-9, from a set table or a string of digits.
local function rankSet(value)
    local set = {}

    if type(value) == "string" then
        for d in value:gmatch("%d") do
            set[tonumber(d)] = true
        end
    elseif type(value) == "table" then
        for k, v in pairs(value) do
            if v and isInt(k, 0, 9) then
                set[k] = true
            end
        end
    end

    return set
end

local function digitsOf(set)
    local out = {}

    for i = 0, 9 do
        if set and set[i] then
            out[#out + 1] = tostring(i)
        end
    end

    return table.concat(out)
end

--- One member's grant letters, cleaned: { b, e, m, p, r, x = true? }, or nil
--- when none is set.
local function grantOf(g)
    if type(g) ~= "table" then
        return nil
    end

    local out, any = {}, false
    for _, letter in ipairs(GRANT_LETTERS) do
        if g[letter] then
            out[letter] = true
            any = true
        end
    end

    return any and out or nil
end

--- Personal grants, cleaned: full name -> { b, e, m, p, r, x = true? }, only
--- names that hold at least one.
local function grantSet(value)
    local out, n = {}, 0

    if type(value) ~= "table" then
        return out
    end

    for name, g in pairs(value) do
        local flags = grantOf(g)
        if validName(name) and flags and n < MAX_GRANTS then
            out[name] = flags
            n = n + 1
        end
    end

    return out
end

local function sortedKeys(set)
    local out = {}
    for k in pairs(set) do
        out[#out + 1] = k
    end
    table.sort(out)

    return out
end

local function same(name)
    return name
end

--- Names mapped by nm (bare for comparing, same for the wire), sorted
--- by the mapped form.
local function mappedNames(set, nm)
    local out = {}
    for name in pairs(set) do
        out[#out + 1] = nm(name)
    end
    table.sort(out)

    return out
end

local function grantsText(grants, nm)
    nm = nm or same
    local parts = {}
    local byMapped = {}
    for name, g in pairs(grants or {}) do
        byMapped[nm(name)] = g
    end

    for _, name in ipairs(sortedKeys(byMapped)) do
        local g = byMapped[name]
        local letters = {}
        for _, letter in ipairs(GRANT_LETTERS) do
            if g[letter] then
                letters[#letters + 1] = letter
            end
        end
        parts[#parts + 1] = name .. "=" .. table.concat(letters)
    end

    return table.concat(parts, "~")
end

--- A member set, cleaned: full name -> true.
local function memberSet(value)
    local out, n = {}, 0

    if type(value) ~= "table" then
        return out
    end

    for k, v in pairs(value) do
        -- A set ({ [name] = true }) or a list ({ name, name }).
        local name = (v == true) and k or v
        if validName(name) and not out[name] and n < MAX_SIZE then
            out[name] = true
            n = n + 1
        end
    end

    return out
end

local function countOf(set)
    local n = 0
    for _ in pairs(set) do
        n = n + 1
    end

    return n
end

-- ---------------------------------------------------------------------
-- Text, bounty ids, excommunication keys
-- ---------------------------------------------------------------------

local function clean(s, max)
    return ns.Store.clean(s, max)
end

local function fold(s)
    return ns.Store.fold(s)
end

--- How many UTF-8 characters s holds.
local function charCount(s)
    local n = 0
    for i = 1, #s do
        local b = s:byte(i)
        if b < 0x80 or b >= 0xC0 then
            n = n + 1
        end
    end

    return n
end

--- A bounty id's created stamp and hash digits, or nil if it isn't one.
local function idParts(id)
    if type(id) ~= "string" then
        return nil
    end

    local created, digits = id:match(ID_PATTERN)
    if not created then
        return nil
    end

    return tonumber(created), digits
end

--- The four hex digits that tie a bounty id to its poster.
local function posterHash(poster)
    return ("%04x"):format(hash(bare(poster)) % 65536)
end

local function bountyKey(id)
    return "B:" .. id
end

-- A claim, its verdict and a signup are a character's own: their keys
-- hold the name by Realms.key, so two members who share a name on two
-- servers each have their own (Raid.rekey moves them when that starts).

local function claimKey(id, claimer)
    return "H:" .. id .. ":" .. ns.Realms.key(claimer)
end

local function verdictKey(id, claimer)
    return "V:" .. id .. ":" .. ns.Realms.key(claimer)
end

local function excomKey(name)
    return "X:" .. fold(bare(name))
end

-- Raid events, what hangs off them, and alt links. The names in the
-- keys are without realm (a signup's by Realms.key, above), so every
-- client keys them alike whatever it calls the realm, and needs no
-- bareKey of its own.

function Raid.eventKey(id)
    return "E:" .. id
end

function Raid.signupKey(id, char)
    return "N:" .. id .. ":" .. ns.Realms.key(char)
end

function Raid.musterKey(id, player)
    return "M:" .. id .. ":" .. bare(player)
end

function Raid.recordKey(id, recorder)
    return "W:" .. id .. ":" .. bare(recorder)
end

function Raid.finalKey(id)
    return "F:" .. id
end

function Raid.linkKey(char)
    return "L:" .. bare(char)
end

--- A name without its realm, as the lists inside items hold them: "Name
--- Surname". Nothing the wire or a key uses to cut a field on.
function Raid.validBare(name)
    return type(name) == "string" and name ~= "" and #name <= 64 and not name:find("[,%^|~=:/%-%c]")
end

--- A forevercommunity.org id for an event: 1 to Raid.SITE_ID characters,
--- each a letter, a digit, "_" or "-" (none of the wire's separators).
function Raid.siteOk(id)
    return type(id) == "string" and #id >= 1 and #id <= Raid.SITE_ID and id:match("^[A-Za-z0-9_%-]+$") ~= nil
end

-- 2.0.1's keys. A loot session's id is "<created>:<the looter's name
-- without realm>", a craft request's "<created>:<the requester's>": the
-- moment it was opened and who opened it, which no later version
-- changes. Every name in a key is without realm.
--
--   D:<sid>                         a loot session (who = the looter)
--   U:<sid>:<ref>                   an edit of one of its drops
--   Z:<sid>:<ref>:<at>:<author>     an audit entry for one (who = author)
--   Q                               the guild's loot threshold
--   T:<char>                        a character's attunements
--   S:<char>:<prof>                 a character's profession (who = prof)
--   O:<rid>                         a craft request (who = the requester)
--   I:<rid>:<crafter>               a claim on it (who = the crafter)
--   K:<n>                           guild bank tab n (1 to 8), as last seen
--   K:g                             the guild bank's gold
--
-- A drop's ref is its place in the session's list (1, 2, ...), or for a
-- drop a Raid leader added the id "<created>.<hhhh>" (the hash of the
-- adder's name, as a bounty's id has its poster's).

--- created (a number) and the name of a session's or request's id
--- "<created>:<name>", or nil.
function Raid.More.idParts(id)
    if type(id) ~= "string" then
        return nil
    end

    local created, name = id:match("^([1-9]%d*):([^:]+)$")
    if not created or not Raid.validBare(name) or #created > 12 then
        return nil
    end

    return tonumber(created), name
end

--- A drop's ref: "n" for the session's own nth drop (1 to DROPS), or a
--- drop id "<created>.<hhhh>"; true, and the id's created, or nil.
function Raid.More.refOk(ref)
    if type(ref) ~= "string" then
        return nil
    end

    local n = ref:match("^([1-9]%d*)$")
    if n then
        return #n <= 3 and tonumber(n) <= Raid.More.DROPS, nil
    end

    local created = ref:match(ID_PATTERN)

    return created ~= nil, created and tonumber(created)
end

--- kind, which, who (and for Z the ref and at) of a 2.0.1 key, or nil.
---   D: which = the session id, who = the looter
---   U: which = the session id, who = the drop's ref
---   Z: which = the session id, who = the author; then ref, at
---   Q: nothing more
---   T: which = the character
---   S: which = the character, who = the profession (its skill line id)
---   O: which = the request id, who = the requester
---   I: which = the request id, who = the crafter
---   K: which = the tab, "1" to "8", or "g" for the gold
function Raid.More.keyKind(key)
    local More = Raid.More
    if key == "Q" or key == "J" or key == "A" then
        return key
    end

    local letter, rest = key:match("^([DUZOISTK]):(.+)$")
    if not letter then
        return nil
    end

    if letter == "K" then
        if rest ~= "g" and not (rest:match("^[1-9]$") and tonumber(rest) <= More.BANK_TABS) then
            return nil
        end

        return "K", rest
    end

    if letter == "D" or letter == "O" then
        local _, name = More.idParts(rest)
        if not name then
            return nil
        end

        return letter, rest, name
    end

    if letter == "U" or letter == "I" then
        local id, tail = rest:match("^([^:]+:[^:]+):([^:]+)$")
        if not id or not More.idParts(id) then
            return nil
        end
        if (letter == "U" and not More.refOk(tail)) or (letter == "I" and not Raid.validBare(tail)) then
            return nil
        end

        return letter, id, tail
    end

    if letter == "Z" then
        local id, ref, at, author = rest:match("^([^:]+:[^:]+):([^:]+):([1-9]%d*):([^:]+)$")
        if not id or not More.idParts(id) or not More.refOk(ref) or not Raid.validBare(author) or #at > 12 then
            return nil
        end

        return "Z", id, author, ref, tonumber(at)
    end

    if letter == "T" then
        if not Raid.validBare(rest) then
            return nil
        end

        return "T", rest
    end

    -- S
    local char, prof = rest:match("^([^:]+):([1-9]%d*)$")
    if not char or not Raid.validBare(char) or tonumber(prof) > More.PROF_MAX then
        return nil
    end

    return "S", char, prof
end

--- Names without realm from a list ({ name, ... }) or a set ({ [name] =
--- true }), cleaned: valid ones only, once each, never self, sorted, at
--- most max (the first by name).
function Raid.bareList(value, self, max)
    local seen, out = {}, {}
    if type(value) ~= "table" then
        return out
    end

    for k, v in pairs(value) do
        local name = (v == true) and k or v
        if Raid.validBare(name) and name ~= self and not seen[name] then
            seen[name] = true
            out[#out + 1] = name
        end
    end
    table.sort(out)

    for i = #out, max + 1, -1 do
        out[i] = nil
    end

    return out
end

--- A mark per player (name without realm -> one of allowed's letters),
--- cleaned: valid ones only, at most MAX_MARKS: by MARK_KEEP (present
--- before excused), then by name. Read off the item alone, so every
--- client keeps the same ones; a final of more players than that (an
--- event far oversubscribed) loses its least telling marks, never a
--- present player's for a name late in the alphabet.
function Raid.markSet(value, allowed)
    local out = {}
    if type(value) ~= "table" then
        return out
    end

    local names = {}
    for name, mark in pairs(value) do
        if Raid.validBare(name) and allowed[mark] then
            names[#names + 1] = name
        end
    end
    table.sort(names, function(a, b)
        local ka, kb = Raid.MARK_KEEP[value[a]], Raid.MARK_KEEP[value[b]]
        if ka ~= kb then
            return ka < kb
        end

        return a < b
    end)

    for i = 1, math.min(#names, Raid.MARKS) do
        out[names[i]] = value[names[i]]
    end

    return out
end

function Raid.minute(value)
    value = tonumber(value)

    return (value and isInt(value, Raid.MIN_MINUTE, Raid.MAX_MINUTE)) and value or nil
end

--- { first, last } minutes, first <= last (from those fields or [1] and
--- [2]), or nil.
function Raid.span(value)
    if type(value) ~= "table" then
        return nil
    end

    local first, last = Raid.minute(value.first or value[1]), Raid.minute(value.last or value[2])
    if not first or not last or first > last then
        return nil
    end

    return { first = first, last = last }
end

--- The characters an attendance record saw, cleaned: name without realm
--- -> { first, last, count }, valid ones only, at most Raid.SEEN (80):
--- the most often seen, then by name.
function Raid.seenSet(value)
    local list = {}
    if type(value) == "table" then
        for name, s in pairs(value) do
            local when = Raid.validBare(name) and Raid.span(s)
            local count = when and tonumber(s.count or s[3])
            if count and isInt(count, 1, Raid.SAMPLES) then
                list[#list + 1] = { name = name, first = when.first, last = when.last, count = count }
            end
        end
    end

    table.sort(list, function(a, b)
        if a.count ~= b.count then
            return a.count > b.count
        end

        return a.name < b.name
    end)

    local out = {}
    for i = 1, math.min(#list, Raid.SEEN) do
        local s = list[i]
        out[s.name] = { first = s.first, last = s.last, count = s.count }
    end

    return out
end

-- ---------------------------------------------------------------------
-- Items: shape, wire form, order
-- ---------------------------------------------------------------------

--- A clean item for key from raw fields, or nil if it cannot be one.
--- wire: received, so a stamp past the slack is refused (see ITEMS);
--- otherwise a saved table, whose stamp is held to the slack instead.
--- Text is cleaned (Store.clean), never refused; only a missing field,
--- an empty one that is required or a number out of range makes an item
--- malformed. normalize(key, normalize(key, x)) is the same item.
local function normalize(key, raw, wire)
    if type(key) ~= "string" or type(raw) ~= "table" then
        return nil
    end

    local kind, which, who = keyKind(key)
    if not kind then
        return nil
    end

    local t = tonumber(raw.t)
    -- NaN compares false against everything and would never be older.
    if not t or t ~= t or t < 0 or not validName(raw.by) then
        return nil
    end
    t = math.floor(t)

    if wire then
        if t > ns.now() + CLOCK_SLACK then
            return nil
        end
    else
        t = math.min(t, ns.now() + CLOCK_SLACK)
    end

    if kind == "P" then
        local resetAt = tonumber(raw.resetAt) or 0
        if resetAt ~= resetAt or resetAt < 0 then
            resetAt = 0
        end

        -- Never "" on the wire: every client stores the default instead.
        local discord = clean(raw.discord, MAX_DISCORD)
        if discord == "" then
            discord = DEFAULT_DISCORD
        end

        -- Perms saved before 1.1 have no bounty or excommunication sets,
        -- and before 2.0 no raid events set: empty ones, then.
        return {
            ranksEdit      = rankSet(raw.ranksEdit),
            ranksBuild     = rankSet(raw.ranksBuild),
            ranksBounty    = {}, -- retired
            ranksBountyMgr = {}, -- retired
            ranksExcom     = {}, -- retired
            ranksRaids     = rankSet(raw.ranksRaids),
            ownRole        = raw.ownRole ~= false,
            discord        = DEFAULT_DISCORD,
            grants         = grantSet(raw.grants),
            resetAt        = math.min(math.floor(resetAt), t),
            t = t, by = raw.by,
        }
    end

    if kind == "R" then
        if not validName(which) then
            return nil
        end

        local role = raw.role
        if role ~= nil and not ROLES[role] then
            return nil
        end

        return { name = which, role = role, t = t, by = raw.by }
    end

    if kind == "B" then
        -- The id names its poster (the hash digits) and the moment it was
        -- first posted, which no later version may come before.
        local created, digits = idParts(which)
        if not created or created > t or not validName(raw.poster) or digits ~= posterHash(raw.poster) then
            return nil
        end

        if raw.removed then
            return { id = which, created = created, removed = true, poster = raw.poster, t = t, by = raw.by }
        end

        local reward = tonumber(raw.reward)
        local target = clean(raw.target, MAX_TARGET)
        if not reward or not isInt(reward, 1, MAX_REWARD) or target == "" then
            return nil
        end

        return {
            id = which, created = created, reward = reward, poster = raw.poster,
            target = target, note = clean(raw.note, MAX_BOUNTY_NOTE), t = t, by = raw.by,
        }
    end

    if kind == "H" or kind == "V" then
        -- The key holds the claimer: a claim can only ever be its own.
        local created = idParts(which)
        if not created or created > t or not validName(raw.claimer) or not ns.Realms.fits(raw.claimer, who) then
            return nil
        end

        local claimT = tonumber(raw.claimT)

        if kind == "H" then
            if raw.withdrawn then
                return { id = which, claimer = raw.claimer, withdrawn = true, t = t, by = raw.by }
            end

            if not claimT or not isInt(claimT, 0, t) then
                return nil
            end

            return { id = which, claimer = raw.claimer, claimT = claimT, t = t, by = raw.by }
        end

        local judgedAt = tonumber(raw.judgedAt)
        if (raw.verdict ~= "a" and raw.verdict ~= "r") or not claimT or not isInt(claimT, 0, t)
            or not judgedAt or not isInt(judgedAt, 0, t) or not validName(raw.judge) then
            return nil
        end

        return {
            id = which, claimer = raw.claimer, verdict = raw.verdict, claimT = claimT,
            judge = raw.judge, judgedAt = judgedAt, t = t, by = raw.by,
        }
    end

    if kind == "X" then
        -- Not a member's name, so not made a full one: kept as typed.
        local name = clean(raw.name, MAX_XNAME)
        if charCount(name) < 2 or bare(name) == "" or fold(bare(name)) ~= which then
            return nil
        end

        if raw.lifted then
            return { name = name, lifted = true, t = t, by = raw.by }
        end

        local xkind = raw.kind
        if xkind ~= "e" and xkind ~= "b" then
            return nil
        end

        local addedAt = tonumber(raw.addedAt)
        if not addedAt or not isInt(addedAt, 1, t) or not validName(raw.addedBy) then
            return nil
        end

        -- An end is bound to when the entry was added, not to t: the Guild
        -- Master's client may make it over later (a new t), unchanged.
        local expires = xkind == "b" and (tonumber(raw.expires) or 0) or 0
        if expires ~= 0 and not isInt(expires, addedAt + 1, addedAt + MAX_DAYS * DAY) then
            return nil
        end

        local guid = raw.guid
        if type(guid) ~= "string" or not guid:match(GUID_PATTERN) then
            guid = nil
        end

        return {
            name = name, kind = xkind, expires = expires, guid = guid, reason = clean(raw.reason, MAX_REASON),
            addedBy = raw.addedBy, addedAt = addedAt, t = t, by = raw.by,
        }
    end

    if Raid.OF_EVENT[kind] then
        -- Everything of an event comes after the event was first made, and
        -- every start it carries is within the event's own bounds.
        local created, digits = idParts(which)
        if not created or created > t then
            return nil
        end

        local at = tonumber(raw.at)
        local atOk = at ~= nil and isInt(at, created - Raid.EARLY, created + Raid.AHEAD)

        if kind == "E" then
            -- The id names its creator (the hash digits), as a bounty's
            -- names its poster. One spelling for one character: the
            -- author's, when the author made it.
            local creator = raw.creator == nil and raw.by or raw.creator
            if not validName(creator) or posterHash(creator) ~= digits then
                return nil
            end
            if sameName(creator, raw.by) then
                creator = raw.by
            end

            if raw.removed then
                return { id = which, created = created, creator = creator, removed = true, t = t, by = raw.by }
            end

            local dur = raw.dur == nil and Raid.DUR or tonumber(raw.dur)
            local size = raw.size == nil and Raid.SIZE or tonumber(raw.size)
            local team = raw.team ~= nil and tonumber(raw.team) or nil
            local title = clean(raw.title, Raid.TITLE)
            if not atOk or not dur or not isInt(dur, Raid.MIN_DUR, Raid.MAX_DUR) or not size or not isInt(size, 1, MAX_SIZE)
                or (raw.team ~= nil and not (team and isInt(team, 1, MAX_GROUPS))) or title == "" then
                return nil
            end
            -- (1.1.0) The site's id, for an event made on forevercommunity.org.
            if raw.site ~= nil and not Raid.siteOk(raw.site) then
                return nil
            end

            return {
                id = which, created = created, creator = creator,
                series = (type(raw.series) == "string" and idParts(raw.series)) and raw.series or nil,
                site = raw.site,
                title = title, at = at, dur = dur, size = size, team = team,
                note = clean(raw.note, Raid.EVENT_NOTE), cancelled = raw.cancelled and true or false,
                t = t, by = raw.by,
            }
        end

        if not atOk then
            return nil
        end

        if kind == "N" then
            -- The key holds the character, and only it signs itself up:
            -- stored in its author's spelling. (1.1.0) Or a signup made on
            -- forevercommunity.org (via "site"), written by a Raid leader
            -- for the player: the key's character is never its author
            -- then, may be named without realm, and brings itself.
            local site = raw.via == "site"
            local char = raw.char == nil and raw.by or raw.char
            if site then
                if not (validName(char) or Raid.validBare(char)) or not ns.Realms.fits(char, who) or sameName(char, raw.by) then
                    return nil
                end
            elseif not validName(char) or not ns.Realms.fits(char, who) or not sameName(char, raw.by) then
                return nil
            else
                char = raw.by
            end

            local status, role = raw.status, raw.role
            local signed = raw.signed ~= nil and tonumber(raw.signed) or nil
            local bring = (raw.bring == nil or site) and char or raw.bring
            if not Raid.STATUS[status] or (role ~= nil and not ROLES[role]) or not (validName(bring) or bring == char)
                or (raw.signed ~= nil and not (signed and isInt(signed, created, t)))
                or (status ~= "n" and signed == nil) then
                return nil
            end
            if sameName(bring, char) then
                bring = char
            end

            return {
                id = which, char = char, at = at, signed = signed, status = status, role = role,
                bring = bring, note = clean(raw.note, Raid.SIGNUP_NOTE), via = site and "site" or nil, t = t, by = raw.by,
            }
        end

        if kind == "M" then
            if not Raid.validBare(who) or not Raid.LANES[raw.lane] or (raw.player ~= nil and bare(raw.player) ~= who) then
                return nil
            end

            return { id = which, player = who, lane = raw.lane, at = at, t = t, by = raw.by }
        end

        if kind == "W" then
            -- The key holds the recorder, and only they write it. Samples
            -- are taken at minutes: a record of any has the span they
            -- cover, and only one of none goes without.
            local recorder = raw.recorder == nil and raw.by or raw.recorder
            local n = tonumber(raw.n)
            local cover = Raid.span(raw.cover)
            if not validName(recorder) or bare(recorder) ~= who or not sameName(recorder, raw.by)
                or not n or not isInt(n, 0, Raid.SAMPLES) or (raw.cover ~= nil and not cover) or (n >= 1 and not cover) then
                return nil
            end

            return {
                id = which, recorder = raw.by, at = at, n = n, cover = cover, seen = Raid.seenSet(raw.seen),
                t = t, by = raw.by,
            }
        end

        -- F: its start is its own, set once.
        local team = raw.team ~= nil and tonumber(raw.team) or nil
        if raw.team ~= nil and not (team and isInt(team, 1, MAX_GROUPS)) then
            return nil
        end

        return {
            id = which, at = at, title = clean(raw.title, Raid.TITLE), team = team, final = raw.final and true or false,
            marks = Raid.markSet(raw.marks, Raid.MARK), fixes = Raid.markSet(raw.fixes, Raid.FIX), t = t, by = raw.by,
        }
    end

    if kind == "L" then
        -- The key holds the character, and only it says whose alt it is.
        local name = raw.name == nil and raw.by or raw.name
        if not Raid.validBare(which) or not validName(name) or bare(name) ~= which or not sameName(name, raw.by) then
            return nil
        end

        local main = raw.main == nil and which or raw.main
        if not Raid.validBare(main) then
            return nil
        end

        local guid = raw.guid
        if type(guid) ~= "string" or not guid:match(GUID_PATTERN) then
            guid = nil
        end

        -- Only a main lists alts.
        local alts = main == which and Raid.bareList(raw.alts, which, Raid.ALTS) or {}

        return { name = raw.by, guid = guid, main = main, alts = alts, t = t, by = raw.by }
    end

    if Raid.More.KINDS[kind] then
        return Raid.More.normalize(key, kind, which, who, raw, t)
    end

    if raw.deleted then
        return { id = which, deleted = true, t = t, by = raw.by }
    end

    local size = tonumber(raw.size)
    if not size or not isInt(size, 1, MAX_SIZE) then
        return nil
    end

    local members = memberSet(raw.members)
    if countOf(members) > size then
        return nil
    end

    return {
        id      = which,
        name    = ns.Store.cleanGroupName(raw.name, which),
        size    = size,
        visible = raw.visible and true or false,
        members = members,
        t = t, by = raw.by,
    }
end

--- A mark per player as the wire has it: Name=p~Name=l, by name.
--- Marks per player as the wire has them, a group per letter (in
--- Raid.MARK_ORDER), the names in each by name: p=Name~Name/l=Name.
function Raid.marksText(marks)
    local groups = {}
    for _, letter in ipairs(Raid.MARK_ORDER) do
        local names = {}
        for name, mark in pairs(marks or {}) do
            if mark == letter then
                names[#names + 1] = name
            end
        end

        if #names > 0 then
            table.sort(names)
            groups[#groups + 1] = letter .. "=" .. table.concat(names, "~")
        end
    end

    return table.concat(groups, "/")
end

--- The wire form of a raid event, one of its parts or an alt link (t and
--- by already written as encodeItem writes them). Names that are the
--- author's own go as "-": the item's author, or the character itself. A
--- start goes as the seconds after the event's created (the id holds
--- it), a signup's signed as the seconds before its own t, a link's GUID
--- without "Player-": the same item in fewer bytes, a whole guild's
--- worth of them in every first sync.
function Raid.encodeRaid(kind, item, t, by, nm)
    if kind == "L" then
        local alts = {}
        for i, name in ipairs(item.alts or {}) do
            alts[i] = name
        end
        table.sort(alts)

        return table.concat({ "L", t, by, item.guid and item.guid:sub(8) or "-",
            item.main == bare(item.name) and "-" or item.main, table.concat(alts, "~") }, ",")
    end

    local created = idParts(item.id)

    if kind == "E" then
        local creator = item.creator == item.by and "-" or nm(item.creator)
        if item.removed then
            return table.concat({ "E", item.id, t, by, "-", creator }, ",")
        end

        -- (1.1.0) The site's id follows the series after a "~".
        return table.concat({ "E", item.id, t, by, ("%d"):format(item.at - created), ("%d"):format(item.dur),
            ("%d"):format(item.size), item.team and ("%d"):format(item.team) or "-", item.cancelled and "c" or "o",
            (item.series or "-") .. (item.site and ("~" .. item.site) or ""), creator, item.title, item.note or "" }, ",")
    end

    if kind == "N" then
        -- (1.1.0) A site signup's author signs as <by>=<the character>:
        -- the character as our roster has it, server and all, so that every
        -- client keys it as the same one of two members who share a name
        -- (1.2.0 takes the server off). Without it in what is compared.
        local signed = by
        if item.via and not sameName(item.char, item.by) then
            signed = by .. "=" .. nm(item.char)
        end
        return table.concat({ "N", item.id, t, signed, item.status,
            item.role or "-", ("%d"):format(item.at - created),
            item.signed and ("%d"):format(item.t - item.signed) or "-", item.bring == item.char and "-" or nm(item.bring),
            item.note or "" }, ",")
    end

    if kind == "M" then
        return table.concat({ "M", item.id, t, by, item.lane, ("%d"):format(item.at - created), item.player }, ",")
    end

    if kind == "W" then
        local seen = {}
        for _, name in ipairs(sortedKeys(item.seen or {})) do
            local s = item.seen[name]
            seen[#seen + 1] = ("%s=%d:%d:%d"):format(name, s.first, s.last, s.count)
        end

        return table.concat({ "W", item.id, t, by, ("%d"):format(item.at - created), ("%d"):format(item.n),
            item.cover and ("%d:%d"):format(item.cover.first, item.cover.last) or "-", table.concat(seen, "~") }, ",")
    end

    return table.concat({ "F", item.id, t, by, ("%d"):format(item.at - created),
        item.team and ("%d"):format(item.team) or "-", item.final and "1" or "0", Raid.marksText(item.marks),
        Raid.marksText(item.fixes), item.title or "" }, ",")
end

--- The wire form, or with nm = bare the form clients compare (see bare).
local function encodeItem(key, item, nm)
    nm = nm or same
    local t = ("%d"):format(item.t)
    local kind = keyKind(key)
    local by = nm(item.by)

    if kind == "P" then
        return table.concat({ "P", t, by, digitsOf(item.ranksEdit), digitsOf(item.ranksBuild),
            digitsOf(item.ranksBounty), digitsOf(item.ranksBountyMgr), digitsOf(item.ranksExcom),
            digitsOf(item.ranksRaids),
            item.ownRole and "1" or "0", ("%d"):format(item.resetAt or 0), item.discord or DEFAULT_DISCORD,
            grantsText(item.grants, nm) }, ",")
    end

    if kind == "E" or kind == "N" or kind == "M" or kind == "W" or kind == "F" or kind == "L" then
        return Raid.encodeRaid(kind, item, t, by, nm)
    end

    -- (Here, not in Raid.More.encode: its names compare as the grants'
    -- do, through nm.)
    if kind == "J" then
        local names = {}
        for name in pairs(item.names) do
            names[#names + 1] = nm(name)
        end
        table.sort(names)

        return table.concat({ "J", t, by, digitsOf(item.ranks), table.concat(names, "~") }, ",")
    end

    if Raid.More.KINDS[kind] then
        return Raid.More.encode(kind, item, t, by)
    end

    if kind == "R" then
        return table.concat({ "R", t, by, item.role or "-", nm(item.name) }, ",")
    end

    if kind == "B" then
        if item.removed then
            return table.concat({ "B", item.id, t, by, "-", nm(item.poster) }, ",")
        end

        return table.concat({ "B", item.id, t, by, ("%d"):format(item.reward), nm(item.poster),
            item.target, item.note or "" }, ",")
    end

    if kind == "H" then
        return table.concat({ "H", item.id, t, by, item.withdrawn and "-" or ("%d"):format(item.claimT),
            nm(item.claimer) }, ",")
    end

    if kind == "V" then
        return table.concat({ "V", item.id, t, by, item.verdict, ("%d"):format(item.claimT),
            ("%d"):format(item.judgedAt), nm(item.judge), nm(item.claimer) }, ",")
    end

    if kind == "X" then
        if item.lifted then
            return table.concat({ "X", t, by, "-", item.name }, ",")
        end

        return table.concat({ "X", t, by, item.kind, ("%d"):format(item.expires or 0), ("%d"):format(item.addedAt),
            item.guid or "-", nm(item.addedBy), item.name, item.reason or "" }, ",")
    end

    if item.deleted then
        return table.concat({ "G", tostring(item.id), t, by, "-" }, ",")
    end

    return table.concat({ "G", tostring(item.id), t, by, ("%d"):format(item.size),
        item.visible and "v" or "h", table.concat(mappedNames(item.members, nm), "~"), item.name }, ",")
end

--- text cut at every sep (one plain character); "" is no parts at all.
local function splitList(text, sep, from)
    local out, start = {}, from or 1
    if text == "" or start > #text then
        return out
    end

    while true do
        local i = text:find(sep, start, true)
        if not i then
            out[#out + 1] = text:sub(start)

            return out
        end

        out[#out + 1] = text:sub(start, i - 1)
        start = i + 1
    end
end

--- key, item from a bounty's, claim's or verdict's wire form, or nil.
local function decodeBounty(kind, rest)
    if kind == "B" then
        local id, t, by, tail = rest:match("^([^,]+),(%d+),([^,]+),(.+)$")
        if not id or not idParts(id) then
            return nil
        end
        local key = bountyKey(id)

        local poster = tail:match("^%-,([^,]+)$")
        if poster then
            return key, normalize(key, { t = t, by = by, removed = true, poster = poster }, true)
        end

        -- The note is last and taken whole: cleaning removes any separator.
        local reward, who, target, note = tail:match("^(%d+),([^,]+),([^,]*),(.*)$")
        if not reward then
            return nil
        end

        return key, normalize(key, { t = t, by = by, reward = reward, poster = who, target = target, note = note }, true)
    elseif kind == "H" then
        local id, t, by, claimT, claimer = rest:match("^([^,]+),(%d+),([^,]+),([^,]+),(.+)$")
        if not id or not idParts(id) or not validName(claimer) then
            return nil
        end
        local key = claimKey(id, claimer)

        if claimT == "-" then
            return key, normalize(key, { t = t, by = by, withdrawn = true, claimer = claimer }, true)
        end
        if not claimT:match("^%d+$") then
            return nil
        end

        return key, normalize(key, { t = t, by = by, claimT = claimT, claimer = claimer }, true)
    end

    local id, t, by, verdict, claimT, judgedAt, judge, claimer =
        rest:match("^([^,]+),(%d+),([^,]+),([ar]),(%d+),(%d+),([^,]+),(.+)$")
    if not id or not idParts(id) or not validName(claimer) then
        return nil
    end
    local key = verdictKey(id, claimer)

    return key, normalize(key, {
        t = t, by = by, verdict = verdict, claimT = claimT, judgedAt = judgedAt, judge = judge, claimer = claimer,
    }, true)
end

--- key, item from an excommunication's wire form, or nil.
local function decodeExcom(rest)
    local t, by, tail = rest:match("^(%d+),([^,]+),(.+)$")
    if not t then
        return nil
    end

    local liftedName = tail:match("^%-,(.+)$")
    if liftedName then
        local name = clean(liftedName, MAX_XNAME)
        local key = excomKey(name)

        return key, normalize(key, { t = t, by = by, lifted = true, name = name }, true)
    end

    -- The reason is last and taken whole.
    local xkind, expires, addedAt, guid, addedBy, name, reason =
        tail:match("^([eb]),(%d+),(%d+),([^,]+),([^,]+),([^,]*),(.*)$")
    if not xkind then
        return nil
    end

    name = clean(name, MAX_XNAME)
    local key = excomKey(name)

    return key, normalize(key, {
        t = t, by = by, kind = xkind, expires = expires, addedAt = addedAt,
        guid = guid ~= "-" and guid or nil, addedBy = addedBy, name = name, reason = reason,
    }, true)
end

--- Marks per player from their wire form (Name=p~Name=l), each one of
--- allowed's letters, or nil if any is not.
function Raid.decodeMarks(text, allowed)
    local out, n, letters = {}, 0, {}
    for _, group in ipairs(splitList(text, "/")) do
        local mark, list = group:match("^(%a)=(.+)$")
        if not mark or not allowed[mark] or letters[mark] then
            return nil
        end
        letters[mark] = true

        for _, name in ipairs(splitList(list, "~")) do
            if not Raid.validBare(name) or out[name] then
                return nil
            end
            out[name] = mark
            n = n + 1
        end
    end

    if n > Raid.MARKS then
        return nil
    end

    return out
end

--- A start as the wire has it, seconds after the event's created, back to
--- server time; nil if it isn't a whole number.
function Raid.startOf(text, id)
    local created = idParts(id)
    local after = type(text) == "string" and text:match("^%-?%d+$") and tonumber(text)

    return (created and after) and created + after or nil
end

--- key, item from a raid event's wire form (or a signup's, a lineup
--- place's, a record's, a final's), or an alt link's; or nil. The key is
--- made from what the item says: a signup's, a record's and a link's from
--- its author.
function Raid.decodeRaid(kind, rest)
    if kind == "L" then
        local t, by, guid, main, list = rest:match("^(%d+),([^,]+),([^,]+),([^,]+),(.*)$")
        if not t or not validName(by) then
            return nil
        end

        local alts = splitList(list, "~")
        if #alts > Raid.ALTS then
            return nil
        end
        for _, name in ipairs(alts) do
            if not Raid.validBare(name) then
                return nil
            end
        end

        local key = Raid.linkKey(by)

        return key, normalize(key, {
            t = t, by = by, guid = guid ~= "-" and ("Player-" .. guid) or nil, main = main ~= "-" and main or nil,
            alts = alts,
        }, true)
    end

    local id, t, by, tail = rest:match("^([^,]+),(%d+),([^,]+),(.+)$")
    if not id or not idParts(id) then
        return nil
    end

    if kind == "E" then
        local key = Raid.eventKey(id)

        local deleted = tail:match("^%-,([^,]+)$")
        if deleted then
            return key, normalize(key, {
                t = t, by = by, removed = true, creator = deleted ~= "-" and deleted or nil,
            }, true)
        end

        -- The title, cleaned of every comma, then the note, last and whole.
        local at, dur, size, team, state, series, creator, title, note =
            tail:match("^(%-?%d+),(%d+),(%d+),([1-9%-]),([co]),([^,]+),([^,]+),([^,]*),(.*)$")
        if not at then
            return nil
        end

        -- (1.1.0) The series, then "~" and the site's id when it has one.
        local site
        series, site = series:match("^([^~]+)~?(.*)$")
        if not series then
            return nil
        end

        return key, normalize(key, {
            t = t, by = by, at = Raid.startOf(at, id), dur = dur, size = size, team = team ~= "-" and team or nil,
            cancelled = state == "c", series = series ~= "-" and series or nil, site = site ~= "" and site or nil,
            creator = creator ~= "-" and creator or nil, title = title, note = note,
        }, true)
    end

    if kind == "N" then
        local status, role, at, before, bring, note =
            tail:match("^([ymln]),([THD%-]),(%-?%d+),([^,]+),([^,]+),(.*)$")
        -- (1.1.0) A site signup: <by>=<the character>, a Raid leader's for
        -- the player; the key is the character's. The character comes
        -- with its server (1.2.0 sends it without), so a leader who shares
        -- a name with the player on another server is told apart: only a
        -- signer with no "=" (or "=" its own name alone) signs itself up.
        -- A shared name sent without its server stays without
        -- (Realms.key), never taken for our own server's namesake.
        local named
        by, named = Raid.More.unsigner(by)
        local site = named ~= bare(by)
        if not status or not validName(by) or (before ~= "-" and not before:match("^%d+$")) then
            return nil
        end

        local key = Raid.signupKey(id, site and named or by)

        return key, normalize(key, {
            t = t, by = by, status = status, role = role ~= "-" and role or nil, at = Raid.startOf(at, id),
            signed = before ~= "-" and (tonumber(t) - tonumber(before)) or nil, bring = bring ~= "-" and bring or nil,
            note = note, via = site and "site" or nil, char = site and named or nil,
        }, true)
    end

    if kind == "M" then
        local lane, at, player = tail:match("^([cb%-]),(%-?%d+),(.+)$")
        if not lane or not Raid.validBare(player) then
            return nil
        end

        local key = Raid.musterKey(id, player)

        return key, normalize(key, { t = t, by = by, lane = lane, at = Raid.startOf(at, id) }, true)
    end

    if kind == "W" then
        local at, n, cover, list = tail:match("^(%-?%d+),(%d+),([^,]+),(.*)$")
        if not at or not validName(by) then
            return nil
        end

        local first, last
        if cover ~= "-" then
            first, last = cover:match("^(%-?%d+):(%-?%d+)$")
            if not first then
                return nil
            end
        end

        local entries = splitList(list, "~")
        if #entries > Raid.SEEN then
            return nil
        end

        local seen = {}
        for _, entry in ipairs(entries) do
            local name, f, l, c = entry:match("^([^=]+)=(%-?%d+):(%-?%d+):(%d+)$")
            if not name or not Raid.validBare(name) or seen[name] then
                return nil
            end
            seen[name] = { first = f, last = l, count = c }
        end

        local key = Raid.recordKey(id, by)

        return key, normalize(key, {
            t = t, by = by, at = Raid.startOf(at, id), n = n, cover = first and { first = first, last = last } or nil,
            seen = seen,
        }, true)
    end

    if kind == "F" then
        -- The title is last and taken whole.
        local at, team, final, marks, fixes, title = tail:match("^(%-?%d+),([1-9%-]),([01]),([^,]*),([^,]*),(.*)$")
        local m = at and Raid.decodeMarks(marks, Raid.MARK)
        local f = m and Raid.decodeMarks(fixes, Raid.FIX)
        if not f then
            return nil
        end

        local key = Raid.finalKey(id)

        return key, normalize(key, {
            t = t, by = by, at = Raid.startOf(at, id), team = team ~= "-" and team or nil, final = final == "1",
            marks = m, fixes = f, title = title,
        }, true)
    end

    return nil
end

-- ---------------------------------------------------------------------
-- 2.0.1's kinds: shape and wire form (Raid.More)
-- ---------------------------------------------------------------------

--- A bitset, cleaned: its digits (Raid.More.DIGITS, six bits each, bit 1
--- the lowest of the first), at most maxBits bits (any past them cleared),
--- trailing "0"s dropped, so "" is none set. From its digits, or from a
--- list ({ 3, 5 }) or set ({ [3] = true }) of 1-based indexes; nil when a
--- digit isn't one.
function Raid.More.bits(value, maxBits)
    local More, digits, top = Raid.More, {}, 0

    if type(value) == "string" then
        for i = 1, #value do
            local at = More.DIGITS:find(value:sub(i, i), 1, true)
            if not at then
                return nil
            end
            digits[i] = at - 1
        end
        top = #value
    elseif type(value) == "table" then
        for k, v in pairs(value) do
            local index = (v == true) and k or v
            if isInt(index, 1, maxBits) then
                local d, b = math.floor((index - 1) / 6) + 1, (index - 1) % 6
                local cur = digits[d] or 0
                if math.floor(cur / 2 ^ b) % 2 == 0 then
                    digits[d] = cur + 2 ^ b
                end
                top = math.max(top, d)
            end
        end
    elseif value ~= nil then
        return nil
    end

    local n, out = math.ceil(maxBits / 6), {}
    for d = 1, math.min(top, n) do
        local v = digits[d] or 0
        if d == n and maxBits % 6 ~= 0 then
            v = v % 2 ^ (maxBits % 6)
        end
        out[d] = More.DIGITS:sub(v + 1, v + 1)
    end

    return (table.concat(out):gsub("0+$", ""))
end

--- Is bit i (1-based) of a cleaned bitset set?
function Raid.More.bitSet(bits, i)
    if type(bits) ~= "string" or type(i) ~= "number" or i < 1 or i ~= math.floor(i) then
        return false
    end

    local d, b = math.floor((i - 1) / 6) + 1, (i - 1) % 6
    local at = d <= #bits and Raid.More.DIGITS:find(bits:sub(d, d), 1, true)

    return at ~= nil and at ~= false and math.floor((at - 1) / 2 ^ b) % 2 == 1
end

--- The 1-based indexes a cleaned bitset holds, in order.
function Raid.More.bitList(bits)
    local out = {}
    if type(bits) ~= "string" then
        return out
    end

    for i = 1, #bits * 6 do
        if Raid.More.bitSet(bits, i) then
            out[#out + 1] = i
        end
    end

    return out
end

--- a and b together (both cleaned).
function Raid.More.bitsOr(a, b, maxBits)
    local set = {}
    for _, i in ipairs(Raid.More.bitList(a)) do
        set[i] = true
    end
    for _, i in ipairs(Raid.More.bitList(b)) do
        set[i] = true
    end

    return Raid.More.bits(set, maxBits)
end

--- A drop's state, cleaned: { item, boss, state, to }, or nil. item:
--- its id; boss: the index of its source in the session's bosses (0
--- when not known; past bosses, when the session's list is given, 0);
--- state: one of allowed's; to: who has it, a name without realm,
--- required when assigned, traded or given, dropped when undistributed,
--- rotted or deleted, either way when disenchanted or banked.
function Raid.More.dropState(value, allowed, bosses)
    local More = Raid.More
    if type(value) ~= "table" then
        return nil
    end

    local item, boss = tonumber(value.item), value.boss == nil and 0 or tonumber(value.boss)
    local state, to = value.state, value.to
    if not item or not isInt(item, 1, More.ITEM_MAX) or not boss or not isInt(boss, 0, More.BOSSES)
        or not allowed[state] then
        return nil
    end
    if bosses and boss > bosses then
        boss = 0
    end

    if More.TO_NONE[state] then
        to = nil
    elseif to ~= nil and not Raid.validBare(to) then
        return nil
    elseif More.TO_NEEDED[state] and to == nil then
        return nil
    end

    return { item = item, boss = boss, state = state, to = to }
end

--- A drop's state on the wire: <item>:<boss>:<state><to>.
function Raid.More.stateText(s)
    return ("%d:%d:%s%s"):format(s.item, s.boss, s.state, s.to or "")
end

--- ...and back (checked by dropState in normalize), or nil.
function Raid.More.stateOf(text)
    local item, boss, state, to = text:match("^([1-9]%d*):(%d+):([%-atgdbrx])(.*)$")
    if not item then
        return nil
    end

    return { item = item, boss = boss, state = state, to = to ~= "" and to or nil }
end

--- Whole numbers 1..ITEM_MAX from a list or set, once each, ascending, at
--- most max (the lowest).
function Raid.More.idList(value, max)
    local seen, out = {}, {}
    if type(value) ~= "table" then
        return out
    end

    for k, v in pairs(value) do
        local id = tonumber((v == true) and k or v)
        if id and isInt(id, 1, Raid.More.ITEM_MAX) and not seen[id] then
            seen[id] = true
            out[#out + 1] = id
        end
    end
    table.sort(out)

    for i = #out, max + 1, -1 do
        out[i] = nil
    end

    return out
end

--- A profession's cooldowns, cleaned: spell id -> ready-at (server time),
--- valid ones only; one already ready at t is ready at t; one ready more
--- than COOLDOWN_MAX after t is dropped; at most COOLDOWNS, the lowest ids.
function Raid.More.cooldownSet(value, t)
    local More, ids, out = Raid.More, {}, {}
    if type(value) ~= "table" then
        return out
    end

    for id, at in pairs(value) do
        id, at = tonumber(id), tonumber(at)
        if id and at and isInt(id, 1, More.ITEM_MAX) and at == math.floor(at) and at <= t + More.COOLDOWN_MAX then
            ids[#ids + 1] = id
            out[id] = math.max(at, t)
        end
    end
    table.sort(ids)

    for i = More.COOLDOWNS + 1, #ids do
        out[ids[i]] = nil
    end

    return out
end

--- A bank tab's icon, cleaned: a file id (a number, or its digits), or
--- the name of one in Interface\Icons (that prefix cut off; letters,
--- digits and underscores). nil for none given; false when it isn't one.
function Raid.More.bankIcon(value)
    local More = Raid.More
    if value == nil then
        return nil
    end

    if type(value) == "number" or (type(value) == "string" and value:match("^%d+$")) then
        local id = tonumber(value)

        return (id and isInt(id, 1, More.ICON_MAX)) and id or false
    end

    if type(value) ~= "string" then
        return false
    end

    local name = value:match("^[Ii]nterface[\\/][Ii]cons[\\/](.*)$") or value
    if #name > More.BANK_ICON or not name:match("^[%w_]+$") then
        return false
    end

    return name
end

--- A bank tab's slots, cleaned: place (1 to BANK_SLOTS) -> { item, count },
--- the item an id and the count a whole number (1 when not given). nil when
--- anything in it isn't one: a tab is taken whole or not at all.
function Raid.More.bankSlots(value)
    local More, out = Raid.More, {}
    if value == nil then
        return out
    end
    if type(value) ~= "table" then
        return nil
    end

    for place, slot in pairs(value) do
        local item = type(slot) == "table" and tonumber(slot.item) or nil
        local count = type(slot) == "table" and (slot.count == nil and 1 or tonumber(slot.count)) or nil
        if not isInt(place, 1, More.BANK_SLOTS) or not item or not isInt(item, 1, More.ITEM_MAX)
            or not count or not isInt(count, 1, More.BANK_COUNT) then
            return nil
        end
        out[place] = { item = item, count = count }
    end

    return out
end

--- The clean item for a 2.0.1 key (normalize's part for them): t and by
--- already checked. Everything is read off raw, the key and t alone.
function Raid.More.normalize(key, kind, which, who, raw, t)
    local More = Raid.More

    if kind == "K" then
        -- Any member's snapshot of a bank tab (or the gold), as last seen:
        -- the key says which, and nothing but the item says whose. who is
        -- the one who looked and at when; the Guild Master's client making
        -- an item over in its own name changes by and t, never these.
        local seer = raw.who == nil and raw.by or raw.who
        local at = raw.at == nil and t or tonumber(raw.at)
        if type(seer) ~= "string" or not Raid.validBare(bare(seer)) or not at or not isInt(at, 0, t) then
            return nil
        end
        seer = sameName(seer, raw.by) and raw.by or bare(seer)

        if which == "g" then
            local gold = tonumber(raw.gold)
            if not gold or not isInt(gold, 0, More.BANK_GOLD) then
                return nil
            end

            return { gold = gold, who = seer, at = at, t = t, by = raw.by }
        end

        local icon, slots = More.bankIcon(raw.icon), More.bankSlots(raw.slots)
        if icon == false or not slots then
            return nil
        end

        return {
            tab = tonumber(which), name = clean(raw.name, More.BANK_NAME), icon = icon, slots = slots,
            who = seer, at = at, t = t, by = raw.by,
        }
    end

    if kind == "Q" then
        local quality = tonumber(raw.quality)
        if not quality or not isInt(quality, 0, More.QUALITY_MAX) then
            return nil
        end

        return { quality = quality, t = t, by = raw.by }
    end

    if kind == "J" then
        -- Who may call to arms: the ranks, and members by full name as the
        -- perms' grants are. More names than a grant list holds refuse it.
        local names, n = {}, 0
        for name, on in pairs(type(raw.names) == "table" and raw.names or {}) do
            if on then
                if not validName(name) then
                    return nil
                end
                names[name] = true
                n = n + 1
            end
        end
        if n > MAX_GRANTS then
            return nil
        end

        return { ranks = rankSet(raw.ranks), names = names, t = t, by = raw.by }
    end

    if kind == "A" then
        -- The addon request message, commas and all; empty: each client's
        -- own default.
        return { text = ns.Store.cleanMessage(raw.text, More.ASK_MAX), t = t, by = raw.by }
    end

    if kind == "T" or kind == "S" then
        -- The key holds the character, and only it says what it has.
        local name = raw.name == nil and raw.by or raw.name
        if not validName(name) or bare(name) ~= which or not sameName(name, raw.by) then
            return nil
        end

        if kind == "T" then
            local done, known = More.bits(raw.done, More.ATTUNE_BITS), More.bits(raw.known, More.ATTUNE_BITS)
            if not done or not known then
                return nil
            end

            -- What is done is known.
            return { name = raw.by, done = done, known = More.bitsOr(known, done, More.ATTUNE_BITS), t = t, by = raw.by }
        end

        local prof = tonumber(who)
        if raw.removed then
            return { name = raw.by, prof = prof, removed = true, t = t, by = raw.by }
        end

        local skill = tonumber(raw.skill)
        local max = raw.max == nil and skill or tonumber(raw.max)
        if not skill or not isInt(skill, 0, More.SKILL_MAX) or not max or not isInt(max, 0, More.SKILL_MAX) then
            return nil
        end

        -- Not scanned yet (its window never opened here): what it knows
        -- isn't known, only its skill.
        local scanned = raw.scanned == true
        local known = scanned and More.bits(raw.known, More.RECIPE_BITS) or ""
        if not known then
            return nil
        end

        return {
            name = raw.by, prof = prof, skill = skill, max = math.max(max, skill), scanned = scanned, known = known,
            extra = scanned and More.idList(raw.extra, More.EXTRA) or {}, cooldowns = More.cooldownSet(raw.cooldowns, t),
            t = t, by = raw.by,
        }
    end

    if kind == "D" then
        -- The key holds the looter, and only they record their session,
        -- unless the Guild Master's client vouches for it (signed by the
        -- GM, the looter still the key's).
        local created = More.idParts(which)
        local looter = raw.looter == nil and (sameName(raw.by, who) and raw.by or who) or raw.looter
        if created > t or not validName(raw.by) or bare(looter) ~= who then
            return nil
        end
        if sameName(looter, raw.by) then
            looter = raw.by
        end

        local instance = raw.instance ~= nil and tonumber(raw.instance) or nil
        local event = raw.event
        if (raw.instance ~= nil and not (instance and isInt(instance, 1, More.INSTANCE_MAX)))
            or (event ~= nil and not (type(event) == "string" and idParts(event)))
            or (raw.bosses ~= nil and type(raw.bosses) ~= "table") or (raw.drops ~= nil and type(raw.drops) ~= "table") then
            return nil
        end

        -- Places count (a drop names its boss by place, an edit its drop):
        -- the first BOSSES and DROPS kept, and nothing left out between.
        local bosses = {}
        for i, name in ipairs(raw.bosses or {}) do
            if i > More.BOSSES then
                break
            end
            bosses[i] = clean(name, More.BOSS_NAME)
            if bosses[i] == "" then
                return nil
            end
        end

        local drops = {}
        for i, d in ipairs(raw.drops or {}) do
            if i > More.DROPS then
                break
            end
            drops[i] = More.dropState(d, More.RECORDED, #bosses)
            if not drops[i] then
                return nil
            end
        end

        return {
            created = created, looter = looter, instance = instance, event = event, closed = raw.closed and true or false,
            drops = drops, bosses = bosses, t = t, by = raw.by,
        }
    end

    if kind == "U" then
        -- Any Raid leader's: the drop as it is shown from now on.
        local created, looter = More.idParts(which)
        local _, refMade = More.refOk(who)
        local s = More.dropState(raw, More.STATES)
        if created > t or (refMade and (refMade < created or refMade > t)) or not s then
            return nil
        end

        return {
            created = created, looter = looter, ref = who, item = s.item, boss = s.boss, state = s.state, to = s.to,
            t = t, by = raw.by,
        }
    end

    if kind == "Z" then
        -- The key holds its author and the moment it was written.
        local created, looter = More.idParts(which)
        local _, _, _, ref, at = keyKind(key)
        local _, refMade = More.refOk(ref)
        -- (Or vouched for, as a session is: signed by the GM.)
        local author = raw.author == nil and (sameName(raw.by, who) and raw.by or who) or raw.author
        if created > at or at > t or (refMade and (refMade < created or refMade > at))
            or not validName(raw.by) or bare(author) ~= who then
            return nil
        end
        if sameName(author, raw.by) then
            author = raw.by
        end

        local after = More.dropState(raw.after, More.STATES)
        local before = raw.before ~= nil and More.dropState(raw.before, More.STATES) or nil
        if not after or (raw.before ~= nil and not before) or (raw.flag ~= nil and not More.FLAGS[raw.flag]) then
            return nil
        end

        return {
            created = created, looter = looter, ref = ref, at = at, author = author, before = before, after = after,
            flag = raw.flag, reason = clean(raw.reason, More.REASON), t = t, by = raw.by,
        }
    end

    if kind == "O" then
        -- The key holds the requester, and only they change it.
        local created = More.idParts(which)
        local requester = raw.requester == nil and raw.by or raw.requester
        if created > t or not validName(requester) or bare(requester) ~= who or not sameName(requester, raw.by) then
            return nil
        end

        local state = raw.state == nil and "o" or raw.state
        local prof = raw.prof ~= nil and tonumber(raw.prof) or nil
        local recipe = raw.recipe ~= nil and tonumber(raw.recipe) or nil
        local item = raw.item ~= nil and tonumber(raw.item) or nil
        local qty = raw.qty == nil and 1 or tonumber(raw.qty)
        local tip = raw.tip == nil and 0 or tonumber(raw.tip)
        if not More.REQUEST[state] or not More.MATS[raw.mats]
            or (raw.prof ~= nil and not (prof and isInt(prof, 1, More.PROF_MAX)))
            or (raw.recipe ~= nil and not (recipe and isInt(recipe, 1, More.ITEM_MAX)))
            or (raw.item ~= nil and not (item and isInt(item, 1, More.ITEM_MAX))) or (recipe == nil and item == nil)
            or not qty or not isInt(qty, 1, More.QTY) or not tip or not isInt(tip, 0, More.TIP) then
            return nil
        end

        return {
            created = created, requester = raw.by, state = state, prof = prof, recipe = recipe, item = item, qty = qty,
            mats = raw.mats, tip = tip, note = clean(raw.note, More.CRAFT_NOTE), t = t, by = raw.by,
        }
    end

    -- I: the key holds the crafter, and only they claim (never their own
    -- request).
    local created, requester = More.idParts(which)
    local crafter = raw.crafter == nil and raw.by or raw.crafter
    if created > t or who == requester or not validName(crafter) or bare(crafter) ~= who or not sameName(crafter, raw.by) then
        return nil
    end

    return { created = created, requester = requester, crafter = raw.by, withdrawn = raw.withdrawn and true or false, t = t, by = raw.by }
end

--- The wire form of a 2.0.1 item (t and by already written as encodeItem
--- writes them). A session's, request's or claim's stamp goes as the
--- seconds after its created (the key holds it), an audit entry's moment
--- as the seconds after the session's and its stamp as the seconds after
--- that, a cooldown as the seconds after the stamp: short numbers, where
--- a guild's 180 days of loot goes in every first sync. The author's own
--- name goes once, as <by>; every other name is without realm.
--- A session or audit entry the Guild Master vouches for goes as
--- <by>=<its author>, the author without realm: the key is made from it
--- (no name holds "=", see validName).
function Raid.More.signer(by, named)
    if named == nil or sameName(named, by) then
        return by
    end

    return by .. "=" .. bare(named)
end

--- The signer and the name the key gets from a <by> or <by>=<name>.
function Raid.More.unsigner(field)
    local by, named = field:match("^([^=]+)=([^=]+)$")
    if by then
        return by, named
    end

    return field, bare(field)
end

--- Free text on the wire (the addon request message, A): every
--- character the wire gives a meaning (% , ^ ~ = [ ]) written %XX, and
--- read back. unescape leaves a % that starts no pair as it is.
function Raid.More.escape(text)
    return (tostring(text or ""):gsub("[%%,%^~=%[%]]", function(c) return ("%%%02X"):format(c:byte()) end))
end

function Raid.More.unescape(text)
    return (tostring(text or ""):gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end))
end

function Raid.More.encode(kind, item, t, by)
    local More = Raid.More

    if kind == "K" then
        -- (The one who looked goes once, as <by>, or <by>=<name> once the
        -- Guild Master's client has made it over.)
        local signed, age = More.signer(by, item.who), ("%d"):format(item.t - item.at)
        if item.gold then
            return table.concat({ "K", t, signed, "g", age, ("%.0f"):format(item.gold) }, ",")
        end

        local list = {}
        for _, place in ipairs(sortedKeys(item.slots)) do
            local slot = item.slots[place]
            list[#list + 1] = ("%d:%d"):format(place, slot.item) .. (slot.count > 1 and (":%d"):format(slot.count) or "")
        end
        local icon = item.icon
        if icon == nil then
            icon = "-"
        elseif type(icon) == "number" then
            icon = ("%d"):format(icon)
        end

        return table.concat({ "K", t, signed, ("%d"):format(item.tab), age, icon, table.concat(list, "~"),
            item.name or "" }, ",")
    end

    if kind == "Q" then
        return table.concat({ "Q", t, by, ("%d"):format(item.quality) }, ",")
    end

    if kind == "A" then
        return table.concat({ "A", t, by, Raid.More.escape(item.text) }, ",")
    end

    if kind == "T" then
        return table.concat({ "T", t, by, item.done, item.known }, ",")
    end

    if kind == "S" then
        if item.removed then
            return table.concat({ "S", t, by, ("%d"):format(item.prof), "-" }, ",")
        end

        local extra, cooldowns = {}, {}
        for _, id in ipairs(More.idList(item.extra, More.EXTRA)) do
            extra[#extra + 1] = ("%d"):format(id)
        end
        for _, id in ipairs(sortedKeys(item.cooldowns or {})) do
            cooldowns[#cooldowns + 1] = ("%d:%d"):format(id, item.cooldowns[id] - item.t)
        end

        return table.concat({ "S", t, by, ("%d"):format(item.prof), ("%d"):format(item.skill), ("%d"):format(item.max),
            item.scanned and item.known or "-", table.concat(extra, "~"), table.concat(cooldowns, "~") }, ",")
    end

    if kind == "D" then
        local drops, bosses = {}, {}
        for i, s in ipairs(item.drops or {}) do
            drops[i] = More.stateText(s)
        end
        for i, name in ipairs(item.bosses or {}) do
            bosses[i] = name
        end

        return table.concat({ "D", ("%d"):format(item.created), ("%d"):format(item.t - item.created), More.signer(by, item.looter),
            item.instance and ("%d"):format(item.instance) or "-", item.event or "-", item.closed and "c" or "o",
            table.concat(drops, "~"), table.concat(bosses, "~") }, ",")
    end

    if kind == "U" then
        return table.concat({ "U", ("%d"):format(item.created), item.looter, item.ref,
            ("%d"):format(item.t - item.created), by, More.stateText(item) }, ",")
    end

    if kind == "Z" then
        return table.concat({ "Z", ("%d"):format(item.created), item.looter, item.ref,
            ("%d"):format(item.at - item.created), ("%d"):format(item.t - item.at), More.signer(by, item.author), item.flag or "-",
            item.before and More.stateText(item.before) or "-", More.stateText(item.after), item.reason or "" }, ",")
    end

    if kind == "O" then
        return table.concat({ "O", ("%d"):format(item.created), ("%d"):format(item.t - item.created), by, item.state,
            item.prof and ("%d"):format(item.prof) or "-", item.recipe and ("%d"):format(item.recipe) or "-",
            item.item and ("%d"):format(item.item) or "-", ("%d"):format(item.qty), item.mats, ("%d"):format(item.tip),
            item.note or "" }, ",")
    end

    return table.concat({ "I", ("%d"):format(item.created), item.requester, ("%d"):format(item.t - item.created), by,
        item.withdrawn and "w" or "c" }, ",")
end

--- key, item from a 2.0.1 item's wire form, or nil. The key is made from
--- what the item says: a session's, an audit entry's, a sheet's, a
--- request's and a claim's from its author.
function Raid.More.decode(kind, rest)
    local More = Raid.More

    -- A list of at most max entries, each given to fn (nil refuses the
    -- whole item): nil when there are more, or one is refused.
    local function listOf(text, max, fn)
        local parts = splitList(text, "~")
        if #parts > max then
            return nil
        end

        local out = {}
        for i, part in ipairs(parts) do
            out[i] = fn(part)
            if out[i] == nil then
                return nil
            end
        end

        return out
    end

    local function digits(text, maxBits)
        return #text <= math.ceil(maxBits / 6) and More.bits(text, maxBits) and text or nil
    end

    if kind == "K" then
        local t, field, tab, age, tail = rest:match("^(%d+),([^,]+),([1-8g]),(%d+),(.*)$")
        local at = t and tonumber(t) - tonumber(age)
        if not at or at < 0 then
            return nil
        end
        local by, seer = More.unsigner(field)
        local key = "K:" .. tab
        -- (A name without its realm: the wire never says another.)
        if seer:find("-", 1, true) then
            return nil
        end

        if tab == "g" then
            local gold = tail:match("^(%d+)$")
            if not gold then
                return nil
            end

            return key, normalize(key, { t = t, by = by, who = seer, at = at, gold = gold }, true)
        end

        local icon, list, name = tail:match("^([^,]*),([^,]*),(.*)$")
        local parts = icon and splitList(list, "~")
        if not parts or #parts > More.BANK_SLOTS then
            return nil
        end

        local slots = {}
        for _, part in ipairs(parts) do
            local place, item, count = part:match("^(%d+):(%d+):(%d+)$")
            if not place then
                place, item = part:match("^(%d+):(%d+)$")
            end
            place = tonumber(place)
            if not place or slots[place] then
                return nil
            end
            slots[place] = { item = item, count = count }
        end

        return key, normalize(key, {
            t = t, by = by, who = seer, at = at, icon = icon ~= "-" and icon or nil, slots = slots, name = name,
        }, true)
    end

    if kind == "Q" then
        local t, by, quality = rest:match("^(%d+),([^,]+),(%d+)$")
        if not t then
            return nil
        end

        return "Q", normalize("Q", { t = t, by = by, quality = quality }, true)
    end

    if kind == "A" then
        local t, by, text = rest:match("^(%d+),([^,]+),(.*)$")
        if not t then
            return nil
        end

        return "A", normalize("A", { t = t, by = by, text = More.unescape(text) }, true)
    end

    if kind == "J" then
        local t, by, ranks, list = rest:match("^(%d+),([^,]+),(%d*),(.*)$")
        if not t then
            return nil
        end

        local names = listOf(list, MAX_GRANTS, function(name) return validName(name) and name or nil end)
        if not names then
            return nil
        end

        local set = {}
        for _, name in ipairs(names) do
            set[name] = true
        end

        return "J", normalize("J", { t = t, by = by, ranks = ranks, names = set }, true)
    end

    if kind == "T" then
        local t, by, done, known = rest:match("^(%d+),([^,]+),([^,]*),([^,]*)$")
        if not t or not digits(done, More.ATTUNE_BITS) or not digits(known, More.ATTUNE_BITS) then
            return nil
        end
        local key = "T:" .. bare(by)

        return key, normalize(key, { t = t, by = by, done = done, known = known }, true)
    end

    if kind == "S" then
        local t, by, prof, tail = rest:match("^(%d+),([^,]+),([1-9]%d*),(.+)$")
        if not t then
            return nil
        end
        local key = "S:" .. bare(by) .. ":" .. prof

        if tail == "-" then
            return key, normalize(key, { t = t, by = by, removed = true }, true)
        end

        local skill, max, known, extra, cooldowns = tail:match("^(%d+),(%d+),([^,]*),([^,]*),([^,]*)$")
        local scanned = known ~= "-"
        local ids = skill and listOf(extra, More.EXTRA, function(id) return id:match("^[1-9]%d*$") end)
        local cds = ids and listOf(cooldowns, More.COOLDOWNS, function(cd)
            local id, after = cd:match("^([1-9]%d*):(%d+)$")
            return id and { id = tonumber(id), at = tonumber(t) + tonumber(after) } or nil
        end)
        if not cds or (scanned and not digits(known, More.RECIPE_BITS)) or (not scanned and #ids > 0) then
            return nil
        end

        local set = {}
        for _, cd in ipairs(cds) do
            if set[cd.id] then
                return nil
            end
            set[cd.id] = cd.at
        end

        return key, normalize(key, {
            t = t, by = by, skill = skill, max = max, scanned = scanned, known = scanned and known or nil, extra = ids,
            cooldowns = set,
        }, true)
    end

    if kind == "D" then
        local created, after, by, instance, event, state, drops, bosses =
            rest:match("^([1-9]%d*),(%d+),([^,]+),([^,]+),([^,]+),([oc]),([^,]*),(.*)$")
        local list = created and listOf(drops, More.DROPS, More.stateOf)
        local names = list and listOf(bosses, More.BOSSES, function(name) return name end)
        if not names or (instance ~= "-" and not instance:match("^[1-9]%d*$")) or (event ~= "-" and not idParts(event)) then
            return nil
        end
        local named
        by, named = More.unsigner(by)
        local key = "D:" .. created .. ":" .. named

        return key, normalize(key, {
            t = tonumber(created) + tonumber(after), by = by, instance = instance ~= "-" and instance or nil,
            event = event ~= "-" and event or nil, closed = state == "c", drops = list, bosses = names,
        }, true)
    end

    if kind == "U" then
        local created, looter, ref, after, by, text = rest:match("^([1-9]%d*),([^,]+),([^,]+),(%d+),([^,]+),([^,]+)$")
        local s = created and More.stateOf(text)
        if not s then
            return nil
        end
        local key = "U:" .. created .. ":" .. looter .. ":" .. ref

        return key, normalize(key, {
            t = tonumber(created) + tonumber(after), by = by, item = s.item, boss = s.boss, state = s.state, to = s.to,
        }, true)
    end

    if kind == "Z" then
        local created, looter, ref, atAfter, tAfter, by, flag, before, after, reason =
            rest:match("^([1-9]%d*),([^,]+),([^,]+),(%d+),(%d+),([^,]+),([%-%a]),([^,]+),([^,]+),(.*)$")
        local was = created and (before == "-" or More.stateOf(before))
        local now = was and More.stateOf(after)
        if not now then
            return nil
        end
        local at = tonumber(created) + tonumber(atAfter)
        local named
        by, named = More.unsigner(by)
        local key = "Z:" .. created .. ":" .. looter .. ":" .. ref .. ":" .. ("%d"):format(at) .. ":" .. named

        return key, normalize(key, {
            t = at + tonumber(tAfter), by = by, flag = flag ~= "-" and flag or nil, before = before ~= "-" and was or nil,
            after = now, reason = reason,
        }, true)
    end

    if kind == "O" then
        local created, after, by, state, prof, recipe, item, qty, mats, tip, note =
            rest:match("^([1-9]%d*),(%d+),([^,]+),(%a),([^,]+),([^,]+),([^,]+),(%d+),(%a),(%d+),(.*)$")
        if not created then
            return nil
        end
        for _, field in ipairs({ prof, recipe, item }) do
            if field ~= "-" and not field:match("^[1-9]%d*$") then
                return nil
            end
        end
        local key = "O:" .. created .. ":" .. bare(by)

        return key, normalize(key, {
            t = tonumber(created) + tonumber(after), by = by, state = state, prof = prof ~= "-" and prof or nil,
            recipe = recipe ~= "-" and recipe or nil, item = item ~= "-" and item or nil, qty = qty, mats = mats,
            tip = tip, note = note,
        }, true)
    end

    -- I
    local created, requester, after, by, state = rest:match("^([1-9]%d*),([^,]+),(%d+),([^,]+),([cw])$")
    if not created then
        return nil
    end
    local key = "I:" .. created .. ":" .. requester .. ":" .. bare(by)

    return key, normalize(key, { t = tonumber(created) + tonumber(after), by = by, withdrawn = state == "w" }, true)
end

--- Received names as our roster has them: the author's own name is the
--- item's author's (canon has made it the roster's); the rest are without
--- realm.
function Raid.More.canon(kind, item)
    -- (Vouched for, the looter or author is not the signer: kept.)
    if kind == "D" then
        if sameName(item.looter, item.by) then
            item.looter = item.by
        end
    elseif kind == "Z" then
        if sameName(item.author, item.by) then
            item.author = item.by
        end
    elseif kind == "T" or kind == "S" then
        item.name = item.by
    elseif kind == "K" then
        -- (Made over by the Guild Master's client, it names another's.)
        if sameName(item.who, item.by) then
            item.who = item.by
        end
    elseif kind == "O" then
        item.requester = item.by
    elseif kind == "I" then
        item.crafter = item.by
    end
end

--- The created stamp a 2.0.1 key's family goes by (a loot session's, a
--- craft request's), or nil for those that go by their own stamp.
function Raid.More.familyOf(kind, which)
    local More = Raid.More
    if More.LOOT[kind] or More.CRAFT[kind] then
        return (More.idParts(which))
    end

    return nil
end

--- Dropped by age: a loot session, its edits and audit entries 180 days
--- after the session's created; a craft request and its claims 7 days
--- after the request's. Attunements, professions and the threshold go
--- only with their author (set aside) or a remove all.
function Raid.More.pruned(kind, which, now)
    local More = Raid.More
    local made = More.familyOf(kind, which)
    if not made then
        return false
    end

    return made < now - (More.LOOT[kind] and More.LOOT_KEEP or More.CRAFT_KEEP)
end

--- When an item of this key crosses its horizon, or nil.
function Raid.More.crossing(kind, which)
    local More = Raid.More
    local made = More.familyOf(kind, which)

    return made and made + (More.LOOT[kind] and More.LOOT_KEEP or More.CRAFT_KEEP) + 1 or nil
end

--- key, item from one item's wire form, or nil.
local function decodeItem(text)
    local kind, rest = text:match("^([PGRBHVXENMWFLDUZQTSOIKJA]),(.*)$")

    if kind == "P" then
        local t, by, e, b, p, m, x, rr, o, r, discord, grants =
            rest:match("^(%d+),([^,]+),(%d*),(%d*),(%d*),(%d*),(%d*),(%d*),([01]),(%d+),([^,]*),(.*)$")
        if not t then
            return nil
        end

        local set = {}
        for _, entry in ipairs(splitList(grants, "~")) do
            local name, flags = entry:match("^(.+)=([bemprx]+)$")
            if not name then
                return nil
            end
            local g = {}
            for _, letter in ipairs(GRANT_LETTERS) do
                g[letter] = flags:find(letter, 1, true) and true or nil
            end
            set[name] = g
        end

        return PERMS, normalize(PERMS, {
            t = t, by = by, ranksEdit = e, ranksBuild = b, ranksBounty = p, ranksBountyMgr = m, ranksExcom = x,
            ranksRaids = rr, ownRole = o == "1", resetAt = r, discord = discord, grants = set,
        }, true)
    elseif kind == "R" then
        local t, by, role, name = rest:match("^(%d+),([^,]+),([THD%-]),(.+)$")
        if not t then
            return nil
        end

        local key = roleKey(name)

        return key, normalize(key, { t = t, by = by, role = role ~= "-" and role or nil }, true)
    elseif kind == "G" then
        local id, t, by, tail = rest:match("^([1-9]),(%d+),([^,]+),(.+)$")
        if not id then
            return nil
        end
        local key = groupKey(id)

        if tail == "-" then
            return key, normalize(key, { t = t, by = by, deleted = true }, true)
        end

        -- The name is last and taken whole: cleaning removes anything a
        -- name may not hold.
        local size, vis, list, name = tail:match("^(%d+),([vh]),([^,]*),(.*)$")
        if not size then
            return nil
        end

        local names = splitList(list, "~")
        if #names > MAX_SIZE then
            return nil
        end
        for _, n in ipairs(names) do
            if not validName(n) then
                return nil
            end
        end

        return key, normalize(key, { t = t, by = by, size = size, visible = vis == "v", members = names, name = name }, true)
    elseif Raid.More.KINDS[kind] then
        return Raid.More.decode(kind, rest)
    elseif kind ~= nil then
        return Raid.decodeRaid(kind, rest)
    end

    return nil
end

--- Is a newer than b (both items for key)? Every client answers the same.
local function newer(key, a, b)
    if not b then
        return true
    end

    -- (1.1.0) A signup its player made in game always wins over one a
    -- Raid leader imported for them from forevercommunity.org, whatever
    -- their stamps. (Only a signup has via.)
    if a.via ~= b.via then
        return a.via == nil
    end

    if a.t ~= b.t then
        return a.t > b.t
    end

    if bare(a.by) ~= bare(b.by) then
        return bare(a.by) > bare(b.by)
    end

    return encodeItem(key, a, bare) > encodeItem(key, b, bare)
end

local function resetAt()
    local p = items[PERMS]

    return p and p.resetAt or 0
end

--- Gone by a remove all at at: a group, role, excommunication or alt
--- link stamped at or before it; a bounty, claim or verdict whose bounty
--- was created at or before it, whatever its own stamp; and so a raid
--- event, and every signup, lineup place, record and final of it, by the
--- event's created: a reset takes whole families.
local function wipedBy(key, item, at)
    if key == PERMS then
        return false
    end

    local kind, which = keyKind(key)
    if kind == "B" or kind == "H" or kind == "V" then
        local created = idParts(which)

        return created ~= nil and created <= at
    end

    if Raid.OF_EVENT[kind] then
        local made = idParts(which)

        return made ~= nil and made <= at
    end

    -- 2.0.1: a loot session and its edits and audit entries by the
    -- session's created, a craft request and its claims by the request's.
    local family = Raid.More.familyOf(kind, which)
    if family then
        return family <= at
    end

    return item.t <= at
end

--- Gone by the Guild Master's remove all.
local function wiped(key, item)
    return wipedBy(key, item, resetAt())
end

--- Dropped by age or with its bounty (WHAT IS DROPPED in the header),
--- judged against tbl, the copy the item is in or joining.
local function prunedIn(tbl, key, item, now)
    local kind, which = keyKind(key)

    if kind == "B" or kind == "H" or kind == "V" then
        local created = idParts(which)
        if created and created < now - HORIZON then
            return true
        end

        if kind ~= "B" then
            local b = tbl[bountyKey(which)]
            if b and b.removed then
                return true
            end
        end
    end

    if Raid.OF_EVENT[kind] then
        -- Every version of an event, its tombstone too, and everything of
        -- it, by the id's created: nothing older can come back.
        local made = idParts(which)
        if made and made < now - Raid.HORIZON then
            return true
        end
        if kind == "E" then
            return not item.removed and type(item.at) == "number" and item.at < now - Raid.FINAL_KEEP
        end

        -- With its event: a tombstone takes it at once. While the event is
        -- held its start decides (an edit may have moved it since this
        -- signed); else the start it carries.
        local e = tbl[Raid.eventKey(which)]
        if e and e.removed then
            return true
        end
        if kind == "F" then
            return item.at < now - Raid.FINAL_KEEP
        end

        return ((e and e.at) or item.at) < now - Raid.SIGNUP_KEEP
    end

    if Raid.More.KINDS[kind] then
        return Raid.More.pruned(kind, which, now)
    end

    return false
end

--- A blocklisting seven days past its end, as the lift it becomes (WHAT
--- IS DROPPED in the header); else nil. Its own stamp and author: every
--- client turns the same version into the same bytes at the same moment,
--- and the lift still wins over every version that one replaced.
local function endedLift(key, item, now)
    if item.lifted or item.kind ~= "b" or item.expires == 0 or item.expires >= now - EXPIRED_KEEP
        or keyKind(key) ~= "X" then
        return nil
    end

    return normalize(key, { name = item.name, lifted = true, t = item.t, by = item.by }, false)
end

--- Gone: wiped, or dropped. Refused on receipt and on a retry.
local function gone(key, item)
    return wiped(key, item) or prunedIn(items, key, item, ns.now())
end

--- The stamp for an edit of current: now, or just past current if that
--- is not behind us, so our own edit always wins over what we hold; and
--- past the last remove all, which would otherwise take it at once.
local function stampAfter(current, key)
    local t = ns.now()

    if current and current.t >= t then
        t = current.t + 1
    end

    if key ~= PERMS and t <= resetAt() then
        t = resetAt() + 1
    end

    return t
end

-- ---------------------------------------------------------------------
-- Holding aside
-- ---------------------------------------------------------------------

local function unhold(key)
    if held[key] then
        held[key] = nil
        heldCount = heldCount - 1
        Raid.heldEpoch = Raid.heldEpoch + 1
    end
end

local function hold(key, item, from, live)
    local h = held[key]
    if h then
        if newer(key, item, h.item) then
            held[key] = { item = item, from = from, live = live }
            Raid.heldEpoch = Raid.heldEpoch + 1
            stats.held = stats.held + 1
        end

        return
    end

    if heldCount >= MAX_HELD then
        return
    end

    held[key] = { item = item, from = from, live = live }
    Raid.heldEpoch = Raid.heldEpoch + 1
    heldCount = heldCount + 1
    stats.held = stats.held + 1
end

--- The copy held aside for key, if it is newer than what we hold there
--- (or we hold nothing) and not gone; else nil. A removal (a deleted
--- group, a removed bounty, a withdrawn claim, a lift) or a live item
--- alike: its author left or lost the right, so it is in nobody's copy
--- but held aside on every client that saw it. Such a copy is passed on
--- at the end of our answers, keeps an older copy from being taken here,
--- and is what the Guild Master's client makes over. Never the perms
--- (only ever the Guild Master's own: one held aside is a former GM's,
--- or junk), nor a role: one of someone off our roster is set aside on
--- every client, the Guild Master's included, and the GM's client keeps
--- the role it holds over one a member held aside (a role is the
--- member's to set again; a role item from someone who never could set
--- it, held aside everywhere, must not become the GM's).
local function heldNewer(key)
    local h = held[key]
    local item = h and h.item
    if not item or h.wait or key == PERMS or keyKind(key) == "R" then
        return nil
    end
    -- Nor an item whose key names its only author (FIXED): a signup, a
    -- record or a link of someone who left or lost the right is set aside
    -- everywhere, and nobody else may write it. The loot history's
    -- (VOUCHED) are passed on: the Guild Master's client vouches for them.
    if Raid.FIXED[keyKind(key)] and not Raid.VOUCHED[keyKind(key)] then
        return nil
    end

    if newer(key, item, items[key]) and not gone(key, item) then
        return item
    end

    return nil
end

--- Is a copy heldNewer passes on held aside in bucket b?
local function heldIn(b)
    for key in pairs(held) do
        if bucketOf(key) == b and heldNewer(key) then
            return true
        end
    end

    return false
end

-- ---------------------------------------------------------------------
-- Derived views
-- ---------------------------------------------------------------------

function Config.performanceRevision() return Raid.performanceRevision or 0 end

-- v1.8.0: independent revision for the target-reminder index. Unrelated
-- raid, craft and roster updates must not cause a bounty list rebuild.
function Raid.invalidateBounties(key)
    if not key or key == PERMS then
        Raid.bountyRevision = (Raid.bountyRevision or 0) + 1
        return
    end
    local prefix = key:sub(1, 2)
    if prefix == "B:" or prefix == "H:" or prefix == "V:" then
        Raid.bountyRevision = (Raid.bountyRevision or 0) + 1
    end
end
-- v1.9.25: caches are session-local, never written to SavedVariables.
-- Derived key lists are invalidated on every mutation; callbacks may
-- mutate Config while iterating, so callers always receive a stable list.
Raid.readCache = {
    kinds = {}, pruneRevision = nil, pruneHeld = nil, nextExpiry = nil,
    stats = { kindBuilds = 0, kindHits = 0, pruneChecks = 0, pruneSkipped = 0 },
}
local function invalidate()
    Raid.performanceRevision = (Raid.performanceRevision or 0) + 1
    digests, groupsOf, guidIndex = nil, nil, nil
    Raid.readCache.kinds = {}
    Raid.readCache.pruneRevision = nil
    -- The on-demand answer index contains keys from a specific Config
    -- revision. Never reuse it after an item was added, changed or removed.
    Raid.answerBucketIndex = nil
end

--- Take everything gone out of items and out of held, and turn the
--- ended blocklistings we hold past their keep into lifts (one held
--- aside is turned once it is taken). True if any item went or changed.
local function prune()
    local now, at, any = ns.now(), resetAt(), false

    for key, item in pairs(items) do
        if key ~= PERMS then
            if wipedBy(key, item, at) or prunedIn(items, key, item, now) then
                Raid.invalidateBounties(key)
                items[key] = nil
                any = true
            else
                local lift = endedLift(key, item, now)
                if lift then
                    items[key] = lift
                    any = true
                end
            end
        end
    end

    for key, h in pairs(held) do
        if key ~= PERMS and (wipedBy(key, h.item, at) or prunedIn(items, key, h.item, now)) then
            unhold(key)
        end
    end

    if any then
        invalidate()
    end

    return any
end

-- v1.9.38: a digest may be requested from a coroutine while a large
-- guild snapshot needs expiration cleanup. The old prune() executes its
-- entire table walk without yielding. Plan removal/lift changes first,
-- then commit only if the exact revision and held epoch are unchanged.
-- Main-thread callers retain the original synchronous prune() semantics.
Raid.pruneFlow = { rounds = 0, retries = 0, scanYields = 0,
    expiryYields = 0, calls = 0, maxPlanned = 0 }
function Config.pruneFlowStats()
    local m = Raid.pruneFlow
    return m.calls, m.rounds, m.retries, m.scanYields, m.expiryYields, m.maxPlanned
end
local function pruneCooperative()
    local flow = Raid.pruneFlow
    while true do
        flow.rounds = flow.rounds + 1
        local source, heldSource = items, held
        local revision, heldEpoch = Raid.performanceRevision or 0, Raid.heldEpoch
        local now, at = ns.now(), resetAt()
        local removes, lifts = {}, {}
        local started = ns.Performance.begin()
        local seen, stale = 0, false
        local function shouldPause()
            seen = seen + 1
            if Raid.maySlice() and seen % 12 == 0 then
                ns.Performance.finish("Config prune scan batch", started)
                flow.scanYields = flow.scanYields + 1
                coroutine.yield()
                started = ns.Performance.begin()
                return items ~= source or held ~= heldSource
                    or (Raid.performanceRevision or 0) ~= revision
                    or Raid.heldEpoch ~= heldEpoch
            end
            return false
        end
        for key, item in pairs(source) do
            if key ~= PERMS then
                if wipedBy(key, item, at) or prunedIn(source, key, item, now) then
                    removes[#removes + 1] = {key, item}
                else
                    local lift = endedLift(key, item, now)
                    if lift then lifts[#lifts + 1] = {key, item, lift} end
                end
            end
            if shouldPause() then stale = true; break end
        end
        ns.Performance.finish("Config prune scan batch", started)
        if not stale then
            stale = items ~= source or held ~= heldSource
                or (Raid.performanceRevision or 0) ~= revision
                or Raid.heldEpoch ~= heldEpoch
        end
        if stale then
            flow.retries = flow.retries + 1
            if Raid.maySlice() then coroutine.yield() end
        else
            -- No yield while publishing the consistent plan. The follow-up
            -- digest and expiry scan then see the final, current state.
            local count = #removes + #lifts
            if count > flow.maxPlanned then flow.maxPlanned = count end
            local any = false
            for _, entry in ipairs(removes) do
                Raid.invalidateBounties(entry[1])
                source[entry[1]] = nil
                any = true
            end
            for _, entry in ipairs(lifts) do
                source[entry[1]] = entry[3]
                any = true
            end
            -- IMPORTANT: the original cleanup processes held records only
            -- after removing expired items. Keep that exact dependency:
            -- held expiry can inspect an event that has just been deleted.
            for key, h in pairs(held) do
                if key ~= PERMS and (wipedBy(key, h.item, at) or prunedIn(items, key, h.item, now)) then
                    unhold(key)
                end
            end
            if any then invalidate() end
            return any
        end
    end
end

--- When the next item we hold crosses a horizon, or nil.
local function firstCrossing()
    local first
    -- A large guild may have thousands of archived records. This scan
    -- also runs cooperatively for Config compare/receive/prepare workers.
    local revision, epoch, source, heldSource =
        Raid.performanceRevision or 0, Raid.heldEpoch, items, held
    local seen, started = 0, ns.Performance.begin()
    local function pause()
        seen = seen + 1
        if Raid.maySlice() and seen % 12 == 0 then
            ns.Performance.finish("Config expiry scan batch", started)
            Raid.pruneFlow.expiryYields = Raid.pruneFlow.expiryYields + 1
            coroutine.yield()
            started = ns.Performance.begin()
            return (Raid.performanceRevision or 0) ~= revision
                or Raid.heldEpoch ~= epoch or items ~= source or held ~= heldSource
        end
        return false
    end
    -- Items held aside have retention rules too. Include their deadlines
    -- so pruning remains timely even without fresh guild messages.
    local function consider(key, item)
        local kind, which = keyKind(key)
        local at
        if kind == "B" or kind == "H" or kind == "V" then
            local created = idParts(which)
            at = created and created + HORIZON + 1
        elseif kind == "X" and not item.lifted and item.kind == "b" and item.expires ~= 0 then
            at = item.expires + EXPIRED_KEEP + 1
        elseif Raid.OF_EVENT[kind] then
            local made = idParts(which)
            at = made and made + Raid.HORIZON + 1
            local own
            if kind == "E" and not item.removed and item.at then
                own = item.at + Raid.FINAL_KEEP + 1
            elseif kind == "F" then
                own = item.at + Raid.FINAL_KEEP + 1
            elseif kind ~= "E" then
                local e = items[Raid.eventKey(which)]
                own = ((e and not e.removed and e.at) or item.at) + Raid.SIGNUP_KEEP + 1
            end
            if own and (not at or own < at) then at = own end
        elseif Raid.More.KINDS[kind] then
            at = Raid.More.crossing(kind, which)
        end
        if at and (not first or at < first) then first = at end
    end
    local stale = false
    for key, item in pairs(source) do
        consider(key, item)
        if pause() then stale = true; break end
    end
    if not stale then
        for key, record in pairs(heldSource) do
            if key ~= PERMS and type(record.item) == "table" then
                consider(key, record.item)
            end
            if pause() then stale = true; break end
        end
    end
    ns.Performance.finish("Config expiry scan batch", started)
    if stale or (Raid.performanceRevision or 0) ~= revision
        or Raid.heldEpoch ~= epoch or items ~= source or held ~= heldSource then
        return nil, true
    end
    return first, false
end

-- Inspect expiration only after a mutation, a held-item change, or a
-- real time crossing. Previously every Config.item / each did a full
-- scan; this keeps the same expiration decisions but avoids repetition.
function Raid.pruneIfDue()
    local cache = Raid.readCache
    local flow = Raid.pruneFlow
    flow.calls = flow.calls + 1
    local anyChanged = false
    while true do
        local rev = Raid.performanceRevision or 0
        if cache.pruneRevision == rev and cache.pruneHeld == Raid.heldEpoch
            and (not cache.nextExpiry or ns.now() < cache.nextExpiry) then
            cache.stats.pruneSkipped = cache.stats.pruneSkipped + 1
            return anyChanged
        end
        cache.stats.pruneChecks = cache.stats.pruneChecks + 1
        local changed
        if Raid.maySlice() then changed = pruneCooperative()
        else changed = prune() end
        if changed then anyChanged = true end
        local stableRev, stableEpoch = Raid.performanceRevision or 0, Raid.heldEpoch
        local expiry, stale = firstCrossing()
        if not stale and stableRev == (Raid.performanceRevision or 0)
            and stableEpoch == Raid.heldEpoch then
            cache.pruneRevision = stableRev
            cache.pruneHeld = stableEpoch
            cache.nextExpiry = expiry
            return anyChanged
        end
        flow.retries = flow.retries + 1
        -- Something changed during the cooperative expiry walk: rescan
        -- rather than publishing a deadline for an out-of-date snapshot.
        if Raid.maySlice() then coroutine.yield() end
    end
end

-- Digest checksums remain exactly the same wire format and key order.
-- When processing a historical answer in a coroutine, limit both record
-- count and elapsed CPU time in each slice to reduce single-frame spikes.
-- Never publish a partial set;
-- a concurrent live update invalidates the revision and restarts safely.
local function buildDigests()
    if Raid.pruneIfDue() then ns.notify() end
    local revision = Raid.performanceRevision or 0
    local sliceAt = (type(debugprofilestop) == "function" and debugprofilestop()) or GetTime() * 1000
    local lists = {}
    for b = 0, BUCKETS - 1 do lists[b] = {} end
    local collected = 0
    for key in pairs(items) do
        local list = lists[bucketOf(key)]
        list[#list + 1] = key
        collected = collected + 1
        if collected % 48 == 0 and Raid.maySlice() then
            coroutine.yield()
            if (Raid.performanceRevision or 0) ~= revision then return false end
        end
    end

    local calculated = {}
    for b = 0, BUCKETS - 1 do
        local start = ns.Performance.begin()
        local list = lists[b]
        local bareOrder = {}
        for i = 1, #list do
            local k = list[i]
            bareOrder[k] = bareKey(k)
        end
        table.sort(list, function(x, y)
            local bx, by = bareOrder[x], bareOrder[y]
            if bx ~= by then return bx < by end
            return x < y
        end)
        local h = #list > 0 and 5381 or 0
        for i, key in ipairs(list) do
            if i > 1 and i % 6 == 0 and Raid.maySlice() then
                local nowMs = (type(debugprofilestop) == "function" and debugprofilestop()) or GetTime() * 1000
                if i % 12 == 0 or nowMs - sliceAt >= 0.65 then
                    ns.Performance.finish("Config digest work", start)
                    coroutine.yield()
                    if (Raid.performanceRevision or 0) ~= revision then return false end
                    sliceAt = (type(debugprofilestop) == "function" and debugprofilestop()) or GetTime() * 1000
                    start = ns.Performance.begin()
                end
            end
            local item = items[key]
            if not item then return false end
            h = hash(encodeItem(key, item, bare) .. "^", h)
        end
        calculated[b] = h
        ns.Performance.finish("Config digest work", start)
        if Raid.maySlice() then
            local nowMs = (type(debugprofilestop) == "function" and debugprofilestop()) or GetTime() * 1000
            -- At most two buckets between yields, fewer if costly.
            if b % 2 == 1 or nowMs - sliceAt >= 0.65 then
                coroutine.yield()
                if (Raid.performanceRevision or 0) ~= revision then return false end
                sliceAt = (type(debugprofilestop) == "function" and debugprofilestop()) or GetTime() * 1000
            end
        end
    end
    if (Raid.performanceRevision or 0) ~= revision then return false end
    -- Expiry was already checked once for this revision and held epoch.
    -- Reuse its deadline instead of rescanning the entire configuration.
    if (Raid.performanceRevision or 0) ~= revision then return false end
    digests, nextPrune = calculated, Raid.readCache.nextExpiry
    return true
end

local function digestOf(b)
    -- Old clients rely on deterministic bucket hashes; do not change them.
    if digests and nextPrune and ns.now() >= nextPrune then
        digests = nil
    end
    while not digests do
        buildDigests()
    end
    return digests[b]
end

--- Sixteen digests from their wire form, or nil.
local function parseDigests(text)
    if type(text) ~= "string" or #text ~= BUCKETS * 8 or text:find("[^0-9a-f]") then
        return nil
    end

    local out = {}
    for b = 0, BUCKETS - 1 do
        out[b] = unhex8(text:sub(b * 8 + 1, b * 8 + 8))
    end

    return out
end

local function buildGroupsOf()
    groupsOf = {}

    for id = 1, MAX_GROUPS do
        local g = items[groupKey(id)]
        if g and not g.deleted then
            for name in pairs(g.members) do
                local set = groupsOf[name] or {}
                groupsOf[name] = set
                set[id] = true
            end
        end
    end
end

--- GUID -> every X key on the list carrying it, in key order: a
--- character keeps its GUID through a rename, so an ended entry for the
--- old name and one in force for the new can share it, and the one in
--- force must be found whatever order pairs() walks in.
local function buildGuidIndex()
    guidIndex = {}

    for key, item in pairs(items) do
        if item.guid and not item.lifted and keyKind(key) == "X" then
            local list = guidIndex[item.guid]
            if not list then
                list = {}
                guidIndex[item.guid] = list
            end
            list[#list + 1] = key
        end
    end

    for _, list in pairs(guidIndex) do
        table.sort(list)
    end
end

-- ---------------------------------------------------------------------
-- Loading and saving
-- ---------------------------------------------------------------------

--- A saved table, cleaned: SavedVariables are a file anyone can edit,
--- and one bad entry must not break every tab.
local function sanitize(saved)
    local out = {}

    if type(saved) ~= "table" then
        return out
    end

    for key, raw in pairs(saved) do
        local item = normalize(key, raw, false)
        if item then
            out[key] = item
        end
    end

    -- What a remove all has taken, and what is dropped by age or with
    -- its bounty; an ended blocklisting past its keep is the lift it
    -- became.
    local p = out[PERMS]
    local at, now = p and p.resetAt or 0, ns.now()
    for key, item in pairs(out) do
        if key ~= PERMS and ((at > 0 and wipedBy(key, item, at)) or prunedIn(out, key, item, now)) then
            out[key] = nil
        elseif key ~= PERMS then
            out[key] = endedLift(key, item, now) or item
        end
    end

    return out
end

local function clearHeld()
    wipe(held)
    heldCount = 0
    Raid.heldEpoch = Raid.heldEpoch + 1
end

--- The character a signup, claim or verdict is of (full name, as held),
--- or nil.
function Raid.ownerOf(key, item)
    local kind = keyKind(key)
    local name
    if kind == "N" then
        name = item.char
    elseif kind == "H" or kind == "V" then
        name = item.claimer
    end

    return type(name) == "string" and name or nil
end

--- Are a and b, two items for one key, of two different characters: both
--- named with a server, and not the same name and server however spelt?
function Raid.twoCharacters(key, a, b)
    local x, y = Raid.ownerOf(key, a), Raid.ownerOf(key, b)
    local Realms = ns.Realms
    if not x or not y or not Realms.serverOf(x) or not Realms.serverOf(y) then
        return false
    end

    return Realms.bare(x) ~= Realms.bare(y) or Realms.fold(Realms.serverOf(x)) ~= Realms.fold(Realms.serverOf(y))
end

--- Every signup, claim and verdict under the key it belongs under now
--- (Realms.key: with the server when two members share the name): when
--- two members come to share a name on two servers (or stop), every
--- client moves the same items the same way. Where two items meet under
--- one key, two characters' (one of the pair has left the guild): the one
--- still on the roster stays, whatever the stamps, so a departed
--- member's newer signup or claim never becomes the other's; one
--- character's two: the newer. Nothing moves before a roster with anyone
--- on it has been read (Realms.ready): until then nobody is known to
--- share a name, and every pair would meet and lose one. True if
--- anything moved.
function Raid.rekey()
    if not ns.Realms.ready() then
        return false
    end

    local function wins(key, item, current)
        if current and Raid.twoCharacters(key, item, current) then
            local mine, theirs = ns.Realms.onRoster(Raid.ownerOf(key, item)), ns.Realms.onRoster(Raid.ownerOf(key, current))
            if mine ~= theirs then
                return mine
            end
        end

        return newer(key, item, current)
    end

    local function ownKey(key, item)
        local kind, which = keyKind(key)
        if kind == "N" and type(item.char) == "string" then
            return Raid.signupKey(which, item.char)
        elseif kind == "H" and type(item.claimer) == "string" then
            return claimKey(which, item.claimer)
        elseif kind == "V" and type(item.claimer) == "string" then
            return verdictKey(which, item.claimer)
        end

        return nil
    end

    local moves = {}
    for key, item in pairs(items) do
        local want = type(item) == "table" and ownKey(key, item)
        if want and want ~= key then
            moves[#moves + 1] = { from = key, to = want }
        end
    end
    if #moves == 0 then
        return false
    end
    table.sort(moves, function(a, b) return a.from < b.from end)

    for _, m in ipairs(moves) do
        local item = items[m.from]
        Raid.invalidateBounties(m.from)
        items[m.from] = nil
        if wins(m.to, item, items[m.to]) then
            items[m.to] = item
        end
    end

    return true
end

--- Make items the guild's saved copy, if the guild is known. Called by
--- everything here first: the guild can become known, or change, at any
--- moment (PLAYER_GUILD_UPDATE may come late at login).
local function ensureLoaded()
    local key   = ns.guildKey()
    local cache = ns.db and ns.db.cache

    if not key or type(cache) ~= "table" then
        -- Left the guild: its copy stays saved for if we come back. Still
        -- in one whose name the client has not given yet: keep what we have.
        if loadedFor and not IsInGuild() then
            items, loadedFor = {}, nil
            Raid.invalidateBounties()
            clearHeld()
            invalidate()
            ns.Store.retag()
            ns.notify()
        end

        return
    end

    local entry = cache[key]
    if type(entry) ~= "table" then
        entry = {}
        cache[key] = entry
    end

    if loadedFor == key then
        if entry.shared == items then
            return
        end

        -- The cache entry was cleared under us: what we hold still stands.
        if entry.shared == nil then
            entry.shared = items
            return
        end
    end

    -- What 1.0 test builds kept here (settings, and tags copied from the
    -- officer notes Forever no longer lets addons write): replaced by this copy.
    entry.config, entry.tags, entry.at, entry.asOf, entry.from, entry.dumpAt = nil, nil, nil, nil, nil, nil

    local saved = sanitize(entry.shared)

    -- Items taken before the guild was known (it can lag the first
    -- messages at login) join the saved copy, newer winning.
    if loadedFor == nil then
        for k, mine in pairs(items) do
            if newer(k, mine, saved[k]) then
                saved[k] = mine
            end
        end
    else
        clearHeld()
    end

    entry.shared = saved
    items, loadedFor = saved, key
    Raid.invalidateBounties()

    -- When each item counted as made, where that was not its stamp
    -- (Raid.noteMade): for the version still held.
    if type(entry.made) ~= "table" then
        entry.made = {}
    end
    for k, rec in pairs(entry.made) do
        local item = saved[k]
        if type(rec) == "table" and item and tonumber(rec[1]) == tonumber(item.t) and tonumber(rec[2]) then
            Raid.made[item] = tonumber(rec[2])
        else
            entry.made[k] = nil
        end
    end
    -- The rest at their stamps, set aside later or not.
    for _, item in pairs(saved) do
        if type(item) == "table" and not Raid.made[item] and tonumber(item.t) then
            Raid.made[item] = tonumber(item.t)
        end
    end

    Raid.rekey()
    invalidate()
    ns.Store.retag()
    ns.notify()
end

-- The roster's names two members share changed (Realms.index): their
-- signups, claims and verdicts move to the keys that tell them apart.
ns.Realms.onShared(function()
    if Raid.rekey() then
        invalidate()
        ns.notify()
    end
end)

-- ---------------------------------------------------------------------
-- Who may author an item
-- ---------------------------------------------------------------------

--- Store's rights as they stood at server time at: the rank then (the
--- rank history, Store.lua), the perms in force now.
function Raid.rightsAt(at)
    local S = ns.Store

    return {
        isGM   = function(name) return S.isGMAt(name, at) end,
        can    = function(name, action) return S.canAt(name, action, at) end,
        member = function(name) return S.memberAt(name, at) end,
    }
end

--- Was item made before the perms we hold were saved? Then it may have
--- passed under the ones before (a right since taken from its author's
--- rank), and the Guild Master's client keeps it, making it over. After
--- them, by the rank its author held then (mayAuthor), its verdict under
--- these perms is the one it always had.
function Raid.underOlderPerms(item)
    local p = items[PERMS]
    local pt, it = p and tonumber(p.t), type(item) == "table" and tonumber(item.t) or nil

    return pt ~= nil and it ~= nil and pt >= it
end

--- One of perms p's rank sets as the ranks are laid out now: a rank moved
--- in Guild Control since p was saved takes its rights along
--- (Store.rankSetNow). nil where p has none.
function Raid.ranksNow(p, field)
    local set = p and p[field]
    if type(set) ~= "table" then
        return set
    end

    return ns.Store.rankSetNow(set, tonumber(p.t) or 0)
end

-- The moment each item this client received or took counts as made
-- (Raid.arrived, setItem), by the item itself; kept with the saved copy
-- (entry.made, by key and stamp), so a /reload judges it the same.
Raid.made = setmetatable({}, { __mode = "k" })

-- A change reaches the guild within LIVE_SKEW seconds of being made, or
-- counts as made then (Raid.arrived); the perms, small and sent at once,
-- within PERMS_SKEW.
Raid.LIVE_SKEW, Raid.PERMS_SKEW = 120, 10

--- The moment item counts as made, as it reaches us (live: in a change,
--- C; else passed on in an answer). Never after now: a stamp a moment
--- ahead of the clock, as a quick second edit gets, must not put it
--- after a change that came later. A change was made just now, whatever
--- its stamp says, give or take how long a message can take: a backdated
--- stamp does not take its author back to when they had the right. An
--- item passed on counts at its stamp, as made while we were away; but
--- if this client was reading the roster then, and long enough after for
--- it to have come (Store.watched), it could have been made at any time
--- since, and counts as made now. Only an author who has lost a right
--- since then is refused for it.
function Raid.arrived(key, item, live)
    local now = math.floor(ns.now())
    local t = type(item) == "table" and tonumber(item.t) or nil
    if not t then
        return now
    end

    t = math.min(t, now)
    if live then
        return math.max(t, now - (key == PERMS and Raid.PERMS_SKEW or Raid.LIVE_SKEW))
    end
    if t < now and ns.Store.watched and ns.Store.watched(t) then
        return now
    end

    return t
end

--- The moment item counts as made, for mayAuthor: when it reached us
--- (Raid.made); its stamp for an item of the saved copy kept from before
--- that was noted; one judged before it is taken, as passed on.
function Raid.madeAt(key, item)
    if type(item) == "table" and Raid.made[item] then
        return Raid.made[item]
    end
    if type(item) == "table" and items[key] == item and tonumber(item.t) then
        return tonumber(item.t)
    end

    return Raid.arrived(key, item, false)
end

--- Note when item, taken for key, counts as made (Raid.made), here and
--- in the saved copy.
function Raid.noteMade(key, item)
    local made = Raid.made[item]
    if not made then
        made = math.min(tonumber(item.t) or math.floor(ns.now()), math.floor(ns.now()))
        Raid.made[item] = made
    end

    local entry = loadedFor and ns.db and type(ns.db.cache) == "table" and ns.db.cache[loadedFor]
    if type(entry) == "table" and tonumber(item.t) then
        if type(entry.made) ~= "table" then
            entry.made = {}
        end
        entry.made[key] = (made ~= tonumber(item.t)) and { item.t, made } or nil
    end
end

--- May this full name author item for key, as this client sees the
--- perms now and the roster at the moment the item counts as made
--- (Raid.madeAt: its stamp, but never before it could have reached us;
--- at instead, when given; now, without either)? So an item stays good
--- when its author later loses the right, or leaves the guild, and one
--- made after that is refused (CHANGES IN LEADERSHIP, Store.lua). An
--- item only its own character may write (FIXED) is theirs while they
--- are in the guild. The item is needed for B, H and V (whose poster or
--- claimer decides), and its absence refuses them; for the raid kinds
--- and alt links the key and the rights decide alone. The reason is
--- worded for our own edits.
local function mayAuthor(key, by, item, at)
    at = at or Raid.madeAt(key, item)
    local Store = Raid.rightsAt(at)
    local kind, which, who = keyKind(key)

    local inGuild
    if Raid.FIXED[kind] then
        inGuild = ns.Store.member(by) ~= nil
    else
        inGuild = Store.member(by)
    end
    if not inGuild then
        return false, NOT_ON_ROSTER
    end

    if kind == "P" then
        if Store.isGM(by) then
            return true
        end

        return false, ONLY_GM
    end

    if kind == "G" then
        if Store.can(by, "build") then
            return true
        end

        return false, NOT_BUILDER
    end

    if kind == "R" then
        if Store.can(by, "editOthers") then
            return true
        end

        if sameName(which, by) then
            if Store.can(by, "setOwn") then
                return true
            end

            return false, NOT_OWN
        end

        return false, NOT_EDITOR
    end

    if kind == "B" or kind == "H" or kind == "V" then
        if type(item) ~= "table" then
            return false, BAD_DEF
        end

        if kind == "B" then
            if Store.can(by, "manageBounty") then
                return true
            end
            if sameName(by, item.poster) and Store.can(by, "postBounty") then
                return true
            end

            return false, NOT_POSTER
        end

        if kind == "H" then
            if sameName(by, item.claimer) or Store.can(by, "manageBounty") then
                return true
            end

            return false, NOT_CLAIMER
        end

        if not Store.can(by, "manageBounty") then
            return false, NOT_MANAGER
        end
        -- Judged by another officer: the screenshot check is the point.
        if sameName(by, item.claimer) and not Store.isGM(by) then
            return false, SELF_VERDICT
        end

        return true
    end

    if kind == "X" then
        if Store.can(by, "excom") then
            return true
        end

        return false, NOT_EXCOM
    end

    -- Raid events, lineup places and finals: the Raid leader right. A
    -- signup and an alt link: the character the key names, and nobody
    -- else. An attendance record: its recorder, while they hold the
    -- right. Rights are the author's own character's: never widened by
    -- an alt link.
    if kind == "E" or kind == "M" or kind == "F" then
        if Store.can(by, "raids") then
            return true
        end

        return false, Raid.NOT_RAIDS
    end

    -- (1.1.0) A signup made on forevercommunity.org: a Raid leader's, for
    -- the player the key names.
    if kind == "N" and type(item) == "table" and item.via == "site" then
        if Store.can(by, "raids") then
            return true
        end

        return false, Raid.NOT_SITE
    end

    if kind == "N" or kind == "L" then
        if ns.Realms.fits(by, kind == "N" and who or which) then
            return true
        end

        return false, Raid.NOT_OWN_CHAR
    end

    if kind == "W" then
        if bare(by) ~= who then
            return false, Raid.NOT_RECORDER
        end
        if Store.can(by, "raids") then
            return true
        end

        return false, Raid.NOT_RAIDS
    end

    if Raid.More.KINDS[kind] then
        return Raid.More.mayAuthor(kind, which, who, by, item, Store)
    end

    return false, BAD_DEF
end

--- mayAuthor for 2.0.1's kinds (the author is on our roster already):
---   D      the looter the key names, while they hold Raid leader; or the
---          Guild Master, vouching for it (Raid.VOUCHED)
---   U Q    any Raid leader
---   Z      the author the key names, while they hold Raid leader (the
---          editor, or the master looter's client raising a flag); or the
---          Guild Master, vouching for it
---   T S    the character the key names
---   O      the requester the key names
---   I      the crafter the key names
---   K      any member, naming only themselves as the seer (the Guild
---          Master may name another, making it over)
---   J      the Guild Master (1.3.5: who may call to arms)
--- Rights are the author's own character's, never widened by an alt link.
--- rights: mayAuthor's (as they stood when the item was made); Store's
--- now without.
function Raid.More.mayAuthor(kind, which, who, by, item, rights)
    local More, Store = Raid.More, rights or ns.Store
    local own = who
    if kind == "T" or kind == "S" then
        own = which
    end

    if kind == "J" or kind == "A" then
        if Store.isGM(by) then
            return true
        end

        return false, ONLY_GM
    end

    -- The guild bank as someone last saw it: any member's, the newest
    -- winning. (Never one whose key names its author: it stays good if its
    -- author leaves, and the Guild Master's client may make one over.) Whom it says saw
    -- it is the author's own name unless the Guild Master made it over;
    -- the seer need not be on the roster, for one who left is named.
    if kind == "K" then
        if item and item.who and not sameName(item.who, by) and not Store.isGM(by) then
            return false, More.NOT_SEER
        end

        return true
    end

    if kind == "D" or kind == "Z" then
        if bare(by) ~= own then
            -- Vouched for (Raid.VOUCHED): the Guild Master alone.
            if Store.isGM(by) then
                return true
            end

            return false, kind == "D" and More.NOT_LOOTER or More.NOT_AUDITOR
        end
    elseif kind == "T" or kind == "S" or kind == "O" or kind == "I" then
        if bare(by) == own then
            return true
        end

        return false, (kind == "O" and More.NOT_REQUESTER) or (kind == "I" and More.NOT_CRAFTER) or More.NOT_OWN_SHEET
    end

    if Store.can(by, "raids") then
        return true
    end

    return false, More.NOT_LOOT_LEAD
end

--- After the perms change: a remove all takes what it covers.
local function applyReset()
    local at = resetAt()
    if at <= 0 then
        return
    end

    for key, item in pairs(items) do
        if key ~= PERMS and wipedBy(key, item, at) then
            items[key] = nil
        end
    end

    for key, h in pairs(held) do
        if key ~= PERMS and wipedBy(key, h.item, at) then
            unhold(key)
        end
    end
end

--- A bounty taken down: its claims and verdicts go with it.
local function dropClaims(id)
    local hp, vp = "H:" .. id .. ":", "V:" .. id .. ":"

    for key in pairs(items) do
        if key:sub(1, #hp) == hp or key:sub(1, #vp) == vp then
            items[key] = nil
        end
    end

    for key in pairs(held) do
        if key:sub(1, #hp) == hp or key:sub(1, #vp) == vp then
            unhold(key)
        end
    end
end

--- Is key one of raid event id's own: a signup, lineup place, record or
--- final of it?
function Raid.ofEvent(key, id)
    local kind, which = keyKind(key)

    return which == id and Raid.OF_EVENT[kind] == true and kind ~= "E"
end

--- A raid event deleted: its signups, lineup, records and final go with
--- it, held aside or not.
function Raid.dropEventChildren(id)
    for key in pairs(items) do
        if Raid.ofEvent(key, id) then
            items[key] = nil
        end
    end

    for key in pairs(held) do
        if Raid.ofEvent(key, id) then
            unhold(key)
        end
    end
end

local function setItem(key, item)
    local before = key == PERMS and resetAt() or nil
    items[key] = item
    if key == PERMS then
        if resetAt() ~= before then Raid.invalidateBounties() end
    else
        Raid.invalidateBounties(key)
    end
    Raid.noteMade(key, item)
    invalidate()

    if key == PERMS then
        applyReset()
    elseif item.removed and keyKind(key) == "B" then
        dropClaims(item.id)
    end

    if item.removed and keyKind(key) == "E" then
        Raid.dropEventChildren(item.id)
    end

    -- A later remove all: Config.onReset hears it once the change is in.
    if before and resetAt() > before then
        Raid.resetToTell = resetAt()
    end
end

--- Tell Config.onReset's listeners of the remove all just taken, if any.
function Raid.tellReset()
    local at = Raid.resetToTell
    if not at then
        return
    end
    Raid.resetToTell = nil

    for _, fn in ipairs(Raid.resetHooks) do
        local ok, err = pcall(fn, at)
        if not ok then
            local handler = geterrorhandler and geterrorhandler()
            if handler then
                handler(err)
            else
                error(err, 0)
            end
        end
    end
end

local function accept(key, item, from)
    setItem(key, item)

    stats.accepted = stats.accepted + 1
    stats.lastFrom = from
    stats.lastAt   = ns.now()
    heardAny = true

    -- A refused copy no newer than this one has nothing left to offer.
    local h = held[key]
    if h and not newer(key, h.item, item) then
        unhold(key)
    end
end

--- A received item with every name as our roster has it (Store.canonical),
--- and its key to match. Called again on retry: the roster may not have
--- been read when it first came. Only the realm can change, so a claim's,
--- verdict's or signup's key (which holds the name without it) stays as
--- it is, unless two members share the name: then it holds the name as
--- our roster has it, server and all (Realms.key).
--- The name on an excommunication is nobody's on the roster: as typed.
local function canon(key, item)
    local c = ns.Store.canonical
    item.by = c(item.by) or item.by

    local kind, which = keyKind(key)
    if kind == "R" then
        item.name = c(item.name) or item.name
        key = roleKey(item.name)
    elseif kind == "G" and item.members then
        local set = {}
        for name in pairs(item.members) do
            set[c(name) or name] = true
        end
        item.members = set
    elseif kind == "P" and item.grants then
        local set = {}
        for name, g in pairs(item.grants) do
            set[c(name) or name] = g
        end
        item.grants = set
    elseif kind == "J" and item.names then
        -- Who may call to arms, by name, as the grants are (1.3.5).
        local set = {}
        for name in pairs(item.names) do
            set[c(name) or name] = true
        end
        item.names = set
    elseif kind == "B" then
        item.poster = c(item.poster) or item.poster
    elseif kind == "H" then
        item.claimer = c(item.claimer) or item.claimer
        key = claimKey(which, item.claimer)
    elseif kind == "V" then
        item.claimer = c(item.claimer) or item.claimer
        item.judge = c(item.judge) or item.judge
        key = verdictKey(which, item.claimer)
    elseif kind == "X" and item.addedBy then
        item.addedBy = c(item.addedBy) or item.addedBy
    elseif kind == "E" and item.creator then
        item.creator = c(item.creator) or item.creator
    elseif kind == "N" and item.via then
        -- (1.1.0) A site signup: the player as our roster spells them;
        -- a name two members share, sent without its server (by 1.2.0),
        -- as it came: completing it would make it our own server's
        -- namesake's here and another's elsewhere.
        if not (ns.Realms.serverOf(item.char) == nil and ns.Realms.shared(item.char)) then
            item.char = c(item.char) or item.char
        end
        item.bring = item.char
        key = Raid.signupKey(which, item.char)
    elseif kind == "N" then
        -- The character is the author, in the author's spelling.
        item.char = item.by
        item.bring = c(item.bring) or item.bring
        key = Raid.signupKey(which, item.char)
    elseif kind == "W" then
        item.recorder = item.by
    elseif kind == "L" then
        item.name = item.by
    elseif Raid.More.KINDS[kind] then
        Raid.More.canon(kind, item)
    end

    return key, item
end

--- One received item: taken, held aside, or no newer than ours. Taken:
--- true, its key, the item it replaced, and the item as taken.
local function receive(key, item, from, live)
    key, item = canon(key, item)
    local current = items[key]

    -- Before a roster read nobody is known to share a name, so two
    -- members' items can meet under one key: the one that came is held
    -- aside (canon keys it apart once the roster is read), never taking
    -- the other's place.
    if current and not ns.Realms.ready() and Raid.twoCharacters(key, item, current) then
        hold(key, item, from, live)

        return false
    end

    -- An ended blocklisting past its keep is the lift every client that
    -- holds it has turned it into: taken as that, never refused as gone,
    -- or a first install would hold nothing where everyone holds a lift.
    item = endedLift(key, item, ns.now()) or item
    if (current and not newer(key, item, current)) or gone(key, item) then
        stats.stale = stats.stale + 1

        return false
    end

    -- Passed on (not a change), and older than a copy we hold aside (a
    -- removal or a live item): its author no longer passes, but taking
    -- this would undo that copy here and pass this one round as ours, so
    -- that the Guild Master's client never hears it differs. A change
    -- is stamped as it is made, after anything held aside but a copy
    -- stamped ahead of the clock (a forged one, say): never refused here.
    local newest = not live and heldNewer(key)
    if newest and newer(key, newest, item) then
        stats.stale = stats.stale + 1

        return false
    end

    -- One in our own name, newer than ours, is taken too: it is what we
    -- saved from another computer, or before our saved variables were
    -- lost, and refusing it would leave us the one client without our own
    -- role (or, for the Guild Master, the permissions). It can only reach
    -- us passed on in an A; a C under our name is never from us (Comms
    -- drops our own messages) and is refused as forged in decodeAll.

    -- When it counts as made: as it reaches us (Raid.arrived).
    Raid.made[item] = Raid.made[item] or Raid.arrived(key, item, live)

    -- A guildmate saw its author lose a rank that our roster doesn't show
    -- yet: neither taken nor refused until our own read has (retryHeld).
    if ns.Store.unsettled and ns.Store.unsettled(item.by) then
        hold(key, item, from, live)
        if held[key] and held[key].item == item then
            held[key].wait = true
            Raid.heldEpoch = Raid.heldEpoch + 1
        end

        return false
    end

    if not mayAuthor(key, item.by, item) then
        stats.rejected = stats.rejected + 1
        hold(key, item, from, live)

        return false
    end

    accept(key, item, from)

    return true, key, current, item
end

--- Tell Config.onTaken's listeners what was taken: { key, before,
--- after, live } each. One listener's error is reported, and the others
--- still hear.
local function tell(events)
    for _, e in ipairs(events) do
        for _, fn in ipairs(takenHooks) do
            local ok, err = pcall(fn, e.key, e.before, e.after, e.live)
            if not ok then
                local handler = geterrorhandler and geterrorhandler()
                if handler then
                    handler(err)
                else
                    error(err, 0)
                end
            end
        end
    end

    -- Config.onTakenBatch: the same, the whole message at once.
    if #events > 0 then
        for _, fn in ipairs(Raid.batchHooks) do
            local ok, err = pcall(fn, events)
            if not ok then
                local handler = geterrorhandler and geterrorhandler()
                if handler then
                    handler(err)
                else
                    error(err, 0)
                end
            end
        end
    end
end

--- What we hold that its author may not have made, as this client sees
--- the perms now and the rank history (an author who has since lost the
--- right still passes for what they made before), set aside as if it
--- had just arrived:
--- the saved copy is never checked when it is loaded (the roster is not
--- read yet), and a copy made under other perms, or in another guild's
--- test, would otherwise show here alone and keep our digests from ever
--- matching anyone's. Not on the Guild Master's client, which adopts
--- such items instead (adoptOrphans), and not before a roster read.
local changed
local function revalidate()
    local Store, me = ns.Store, ns.me()
    if #Store.members() == 0 or not me or not Store.member(me) or Store.isGM(me) then
        return
    end

    local any = false
    -- Perms first: they decide who may author the rest.
    local keys = sortedKeys(items)
    table.sort(keys, function(a, b)
        if (a == PERMS) ~= (b == PERMS) then
            return a == PERMS
        end

        return a < b
    end)

    for _, key in ipairs(keys) do
        local item = items[key]
        if item and not mayAuthor(key, item.by, item) then
            Raid.invalidateBounties(key)
            items[key] = nil
            invalidate()
            hold(key, item, "saved")
            stats.setAside = (stats.setAside or 0) + 1
            any = true
        end
    end

    if any then
        changed()
    end
end

--- After items changed: the derived views, Store's tags, the window.
--- An items round (ns.notify): the authors were checked as they came.
-- LITE: most Config records never affect the roster's role/permission
-- tags. Rebuilding 400+ tags for each profession or history update made
-- otherwise small sync batches occasionally block a whole frame.
-- Keep the conservative full retag when callers have no key list, or
-- when a role/permission item is affected. Full addon behaviour unchanged.
local function changeTouchesTags(events)
    if type(events) ~= "table" then return true end
    for _, event in ipairs(events) do
        local key = event.key
        if type(key) ~= "string" or key == PERMS or key == "J"
            or key:sub(1, 2) == "R:" or key:match("^G%d+$") then
            return true
        end
    end
    return false
end
changed = function(events)
    invalidate()
    if changeTouchesTags(events) then ns.Store.retag() end
    ns.notify("items")
end

--- Try the refused items again: the roster or the perms may have
--- changed since. Each stays held until a newer copy is taken: the data
--- that would let it in can come at any time. Perms first, since they
--- decide who may author the rest.
local function retryHeld()
    if heldCount == 0 then
        return
    end

    ensureLoaded()

    local any, again, events = false, true, {}
    local clock = Raid.answerClockMs or function()
        return (type(debugprofilestop) == "function" and debugprofilestop()) or GetTime() * 1000
    end
    local sliceStart = ns.Performance.begin()
    local sliceClock = clock()
    local visited = 0

    while again do
        again = false

        for _, oldKey in ipairs(sortedKeys(held)) do
            local h = held[oldKey]
            local key = oldKey
            if h then
                key = canon(oldKey, h.item)
                if key ~= oldKey then
                    unhold(oldKey)
                    hold(key, h.item, h.from, h.live)
                    h = held[key]
                end
            end
            -- Another character's item under the same key before the
            -- roster is read (receive): it waits for the read.
            if h and not ns.Realms.ready() and items[key] and Raid.twoCharacters(key, h.item, items[key]) then
                h = nil
            end
            if h then
                local current = items[key]

                local waits = h.wait and ns.Store.unsettled and ns.Store.unsettled(h.item.by)
                if (current and not newer(key, h.item, current)) or gone(key, h.item) then
                    unhold(key)
                elseif waits then
                    -- Still waiting for our roster read (receive).
                elseif mayAuthor(key, h.item.by, h.item) then
                    unhold(key)
                    accept(key, h.item, h.from)
                    events[#events + 1] = { key = key, before = current, after = h.item, live = h.live == true }
                    any = true
                    -- New perms can let others in.
                    if key == PERMS then
                        again = true
                    end
                elseif h.wait then
                    -- Our read is in, and it is refused after all.
                    h.wait = nil
                    Raid.heldEpoch = Raid.heldEpoch + 1
                    stats.rejected = stats.rejected + 1
                end
            end
            visited = visited + 1
            if Raid.maySlice() and (visited >= 2 or clock() - sliceClock >= 0.35) then
                ns.Performance.finish("Config held retry slice", sliceStart)
                coroutine.yield()
                sliceStart, sliceClock, visited = ns.Performance.begin(), clock(), 0
            end
        end
    end
    ns.Performance.finish("Config held retry slice", sliceStart)

    if any then
        changed(events)
    end

    tell(events)
    Raid.tellReset()
end

-- ---------------------------------------------------------------------
-- Sending
-- ---------------------------------------------------------------------

--- slot (optional): Comms keeps at most one message of that slot queued
--- (Comms.sendLarge): a newer one replaces what is left of the older.
local function send(tag, payload, urgent, slot)
    local comms = ns.Comms
    if not comms or not comms.sendLarge or not IsInGuild() then
        return nil
    end

    stats.sent = stats.sent + 1

    return comms.sendLarge(tag, payload, "GUILD", nil, urgent, slot)
end

local function encodeKeys(keys)
    local parts = {}

    -- Perms first: a message that makes someone a builder and carries
    -- their group is taken whole.
    if keys[PERMS] and items[PERMS] then
        parts[1] = encodeItem(PERMS, items[PERMS])
    end

    for _, key in ipairs(sortedKeys(keys)) do
        if key ~= PERMS and items[key] then
            parts[#parts + 1] = encodeItem(key, items[key])
        end
    end

    return table.concat(parts, "^")
end

--- A change made here: in place, saved, and told to the guild. opts
--- (optional): { urgent = false } queues it behind what waits already;
--- { slot = s } replaces a message of slot s still waiting in Comms'
--- queue (a record committed again before the last copy could leave).
local function commit(changes, opts)
    local keys = {}

    for _, c in ipairs(changes) do
        setItem(c.key, c.item)
        keys[c.key] = true

        local h = held[c.key]
        if h and not newer(c.key, h.item, c.item) then
            unhold(c.key)
        end
    end

    -- Urgent: a change is what someone is waiting to see.
    opts = type(opts) == "table" and opts or {}
    send("C", encodeKeys(keys), opts.urgent ~= false, opts.slot)
    -- LITE: unrelated local updates (e.g. professions) must not force
    -- a rebuild of all guild-member role tags.
    changed(changes)
    Raid.tellReset()
end

--- item made over in by's name, unchanged otherwise: every history field
--- (claimT, judge, judgedAt, addedBy, addedAt, the bounty's id) as it was.
local function remade(key, item, by)
    local copy = {}
    for k, v in pairs(item) do
        copy[k] = v
    end

    -- Who may call to arms holds rank indexes, as the perms do: under a
    -- new stamp they must be the ranks as laid out now.
    if key == "J" then
        copy.ranks = Raid.ranksNow(item, "ranks")
    end

    copy.by, copy.t = by, stampAfter(item, key)

    return normalize(key, copy, false) or copy
end

--- changes, plus every item we hold whose author would no longer pass,
--- made over in our name. The GM's alone: the GM may author anything.
--- Where a newer copy is held aside, that is the one made over: a
--- removal, a withdrawn claim, a lift or a delete must never be undone.
--- So is any newer copy held aside whose author fails (heldNewer: a
--- removal or a live item), whoever wrote the copy we hold, or if we
--- hold none.
--- A role of someone no longer on the roster is set aside instead, as
--- every member's client does (revalidate): nobody sees it. So is any
--- item whose key names its only author (FIXED: a signup, a record, a
--- link), whatever the reason its author fails: nobody else may write it.
--- Except the loot history's (VOUCHED: a session, an audit entry): made
--- over like the rest, the key still naming their author.
--- An author who has since lost the right, or left, still passes for
--- what they made before (mayAuthor), so nothing of theirs is made over:
--- except while a client of 1.2.0 or before is online (Comms.oldPeers),
--- which judges by the roster now and would set it aside. For it, what
--- fails by the roster now is made over too (never set aside here).
--- So is an item that passes here only for when we took it (Raid.made:
--- before its stamp, a quick re-edit's a moment ahead of the clock), and
--- not by its stamp, as a client that took it later judges it.
--- And after a rank moved in Guild Control the perms are saved again, as
--- the ranks are laid out now: a client of 1.2.0 reads their rank sets
--- by index.
local function orphans(changes, pause, deferAside)
    local Store, me = ns.Store, ns.me()
    if not me or not Store.isGM(me) then
        return changes
    end

    local taken = {}
    local asides = deferAside and {} or nil
    for _, c in ipairs(changes) do
        taken[c.key] = true
    end

    local p = items[PERMS]
    if p and not taken[PERMS] and Store.movedSince and Store.movedSince(tonumber(p.t) or 0) and mayAuthor(PERMS, p.by, p) then
        local copy = remade(PERMS, p, me)
        for _, field in ipairs({ "ranksEdit", "ranksBuild", "ranksBounty", "ranksBountyMgr", "ranksExcom", "ranksRaids" }) do
            copy[field] = Raid.ranksNow(p, field)
        end
        changes[#changes + 1] = { key = PERMS, item = normalize(PERMS, copy, false) or copy,
            source = deferAside and p or nil }
        taken[PERMS] = true
    end

    -- Who may call to arms, the same (remade lays its ranks out as now).
    local j = items.J
    if j and not taken.J and Store.movedSince and Store.movedSince(tonumber(j.t) or 0) and mayAuthor("J", j.by, j) then
        changes[#changes + 1] = { key = "J", item = remade("J", j, me),
            source = deferAside and j or nil }
        taken.J = true
    end

    local old = ns.Comms and ns.Comms.oldPeers and ns.Comms.oldPeers()
    local now = ns.now()

    for _, key in ipairs(sortedKeys(items)) do
        local item = items[key]
        local kind, which = keyKind(key)
        local fails = item and not taken[key] and item.by ~= me and not mayAuthor(key, item.by, item)
        local forOld = item and not fails and old and not taken[key] and item.by ~= me
            and not (Raid.FIXED[kind] and not Raid.VOUCHED[kind]) and not (kind == "R" and not Store.member(which))
            and not mayAuthor(key, item.by, item, now)
        local stamp = item and tonumber(item.t)
        local early = item and not fails and not forOld and not taken[key] and item.by ~= me
            and not (Raid.FIXED[kind] and not Raid.VOUCHED[kind]) and stamp and Raid.made[item]
            and Raid.made[item] < stamp and not mayAuthor(key, item.by, item, stamp)

        if fails or forOld or early then
            local aside = fails and Raid.FIXED[kind] == true and not Raid.VOUCHED[kind]
            if fails and kind == "R" and not Store.member(which) then
                aside = true
            end
            -- Made under the perms we hold, by its author's rank then: it
            -- never passed (made after they lost the right), and is set
            -- aside here as everywhere, never made over. Perms that fail
            -- were saved by someone who was not the Guild Master then.
            if fails and (key == PERMS or not Raid.underOlderPerms(item)) then
                aside = true
            end
            if aside then
                if asides then
                    -- Plan only: do not change the shared DB while suspended.
                    asides[#asides + 1] = { key = key, item = item }
                else
                    Raid.invalidateBounties(key)
                    items[key] = nil
                    invalidate()
                    hold(key, item, "saved")
                    stats.setAside = (stats.setAside or 0) + 1
                end
            else
                local h = held[key]
                local base = (h and newer(key, h.item, item) and not gone(key, h.item) and Raid.underOlderPerms(h.item))
                    and h.item or item
                changes[#changes + 1] = { key = key, item = remade(key, base, me),
                    source = deferAside and item or nil }
                taken[key] = true
            end
        end
        if pause then pause() end
    end

    -- A copy held aside, newer than what we hold for its key (if
    -- anything), by an author who no longer passes, though our own copy's
    -- author still does, or we hold none: a manager's removal of someone
    -- else's bounty, withdrawal of someone else's claim or lift of
    -- someone else's entry, a builder's delete of another builder's
    -- group; or an entry, an approval, a group or a claim whose author
    -- left or lost the right, made while we were offline. Every other
    -- client has set it aside, so ours would go round and undo it (or it
    -- would be lost when the last of them logs off): it is made over.
    -- Only one made before the perms we hold (a rank since losing a right
    -- they gave): one made after its author lost the right, under these
    -- perms, never passed.
    for _, key in ipairs(sortedKeys(held)) do
        local copy = not taken[key] and heldNewer(key)
        if copy and not mayAuthor(key, copy.by, copy) and Raid.underOlderPerms(copy) then
            changes[#changes + 1] = { key = key, item = remade(key, copy, me),
                source = deferAside and items[key] or nil }
            taken[key] = true
        end
        if pause then pause() end
    end

    return changes, asides
end

--- On the GM's client, after anything that can change who passes (the
--- roster, our own rank, the perms): adopt what would be refused. Not
--- before this session's first compare has had its answers: adopting
--- re-stamps an item now, and a copy saved last session could otherwise
--- be stamped over a newer version still on its way to us.
-- 1.9.24: bounded and deduplicated background GM adoption audit.
-- Routine roster-status or Config traffic must NOT cancel an in-flight scan
-- or restart a full scan every 0.5 seconds. Real authority changes still
-- invalidate a running plan. Manual permissions edits keep the synchronous
-- orphans() path, unchanged.
Raid.adoptionRunning = false
Raid.adoptionScheduled = false
Raid.adoptionScanCache = nil
Raid.adoptionMetrics = { started = 0, complete = 0, cancelled = 0,
    unchanged = 0, postponed = 0, accepted = 0 }
function Raid.adoptionReady()
    asking.look()
    local me = ns.me()
    return loadedFor and me and ns.Store.isGM(me)
        and #asking.queued == 0 and asking.sentAt
        and GetTime() - asking.sentAt >= ASK_WINDOW
end

local function adoptOrphans()
    if Raid.adoptionRunning or not Raid.adoptionReady() then return end
    local metric = Raid.adoptionMetrics
    local now = GetTime()
    local me = ns.me()
    local authorization = ns.Store.authorizationRevision and ns.Store.authorizationRevision() or
        (ns.Store.rosterRevision and ns.Store.rosterRevision() or 0)
    local peers = ns.Comms and ns.Comms.oldPeers and ns.Comms.oldPeers() or false
    local perms = items[PERMS]
    local revision = Raid.performanceRevision or 0
    local last = Raid.adoptionScanCache

    -- A completed scan covers its snapshot. Online changes should not
    -- re-run it. Ordinary new Config items get a periodic follow-up scan;
    -- changed membership/permissions/held copies bypass the cooldown.
    local sameAuthority = last and last.guild == loadedFor and last.items == items
        and last.me == me and last.perms == perms and last.auth == authorization
        and last.held == Raid.heldEpoch and last.peers == peers
    if sameAuthority and last.revision == revision then
        metric.unchanged = metric.unchanged + 1
        return
    end
    local due = sameAuthority and last.at + 60 or 0
    if Raid.adoptionRetryAt and Raid.adoptionRetryAt > due then
        due = Raid.adoptionRetryAt
    end
    if now < due then
        metric.postponed = metric.postponed + 1
        if not Raid.adoptionScheduled then
            Raid.adoptionScheduled = true
            C_Timer.After(math.max(0.05, due - now), function()
                Raid.adoptionScheduled = false
                adoptOrphans()
            end)
        end
        return
    end

    Raid.adoptionRunning = true
    metric.started = metric.started + 1
    local watchedGuild, watchedItems, watchedMe = loadedFor, items, me
    local watchedPerms, watchedAuth, watchedHeld, watchedPeers =
        perms, authorization, Raid.heldEpoch, peers
    local watchedRevision = revision

    local function stillAuthorized()
        return loadedFor == watchedGuild and items == watchedItems and ns.me() == watchedMe
            and items[PERMS] == watchedPerms
            and (ns.Store.authorizationRevision and ns.Store.authorizationRevision() or
                (ns.Store.rosterRevision and ns.Store.rosterRevision() or 0)) == watchedAuth
            and Raid.heldEpoch == watchedHeld
            and (ns.Comms and ns.Comms.oldPeers and ns.Comms.oldPeers() or false) == watchedPeers
            and Raid.adoptionReady()
    end
    local processed, sliceStarted = 0, 0
    local function nowMs()
        return (type(debugprofilestop) == "function" and debugprofilestop()) or GetTime() * 1000
    end
    local worker = coroutine.create(function()
        local function pause()
            processed = processed + 1
            if processed >= 3 or nowMs() - sliceStarted >= 0.40 then
                processed = 0
                coroutine.yield()
            end
        end
        return orphans({}, pause, true)
    end)

    local step
    local function cancel()
        Raid.adoptionRunning = false
        metric.cancelled = metric.cancelled + 1
        -- Coalesce bursts of rank/permission changes rather than
        -- repeatedly scanning the first rows of the same snapshot.
        Raid.adoptionRetryAt = GetTime() + 3
        adoptOrphans() -- only schedules one delayed retry
    end
    step = function()
        if not stillAuthorized() then cancel(); return end
        -- 1.9.35: Run small audit slices during combat as well; never
        -- accumulate a batch for PLAYER_REGEN_ENABLED.
        sliceStarted = nowMs()
        local started = ns.Performance and ns.Performance.begin and ns.Performance.begin()
        if ns.Performance.inCombat() then Raid.combatFlow.audit = Raid.combatFlow.audit + 1 end
        local ok, changes, asides = coroutine.resume(worker)
        if started and ns.Performance and ns.Performance.finish then
            ns.Performance.finish("Config adopt scan batch", started)
        end
        if not ok then
            Raid.adoptionRunning = false
            local handler = geterrorhandler and geterrorhandler()
            if handler then handler(changes) end
            return
        end
        if coroutine.status(worker) ~= "dead" then
            Raid.scheduleSync(step, "adopt")
            return
        end
        if not stillAuthorized() then cancel(); return end

        -- Never replay a stale plan over another player's newer message.
        -- The per-record source reference protects unrelated Config edits
        -- that arrived while this scan was running.
        local safe = {}
        for _, change in ipairs(changes or {}) do
            if items[change.key] == change.source then
                safe[#safe + 1] = { key = change.key, item = change.item }
            end
        end
        local externalChanges = (Raid.performanceRevision or 0) ~= watchedRevision
        for _, c in ipairs(asides or {}) do
            if items[c.key] == c.item then
                Raid.invalidateBounties(c.key)
                items[c.key] = nil
                invalidate()
                hold(c.key, c.item, "saved")
                stats.setAside = (stats.setAside or 0) + 1
            end
        end
        Raid.adoptionRunning = false
        Raid.adoptionRetryAt = nil
        metric.complete = metric.complete + 1
        metric.accepted = metric.accepted + #safe
        if #safe > 0 then commit(safe) end
        Raid.adoptionScanCache = { guild = loadedFor, items = items, me = ns.me(),
            perms = items[PERMS],
            auth = ns.Store.authorizationRevision and ns.Store.authorizationRevision() or
                (ns.Store.rosterRevision and ns.Store.rosterRevision() or 0),
            held = Raid.heldEpoch,
            peers = ns.Comms and ns.Comms.oldPeers and ns.Comms.oldPeers() or false,
            -- New unrelated Config records that arrived mid-scan will be
            -- considered in a later audit, never treated as already checked.
            -- The GM's own commit is already accounted for. Only an
            -- unrelated concurrent update needs a follow-up audit.
            revision = externalChanges and watchedRevision or
                (Raid.performanceRevision or 0), at = GetTime() }
        if externalChanges then
            adoptOrphans() -- schedules a cooldown; doesn't loop right away
        end
    end
    Raid.scheduleSync(step, "adopt")
end
function Config.adoptionDiagnostics()
    local m = Raid.adoptionMetrics
    return m.started, m.complete, m.cancelled, m.unchanged, m.postponed, m.accepted
end

--- Every item we hold in bucket b, as an A for asker; and after them the
--- copies we hold aside there, newer than what we hold for their key
--- (heldNewer). Those come last and count in no digest: a client that
--- may not take them holds them aside as we do, and the Guild Master's
--- client makes them over in its own name. Its own copy may be from
--- before them, or it may have none (it was offline, and everyone else
--- has since set them aside as their author left or lost the right):
--- without them, it would make over the item a removal took down, and
--- undo the removal everywhere, or never hear of a live item at all.
-- v1.9.36: Build a cached, sorted per-bucket key index only when a reply
-- needs it. It is local to this client's session and never sent or saved.
-- Old clients keep the exact same bucket choice, key order and wire format.
Raid.answerBucketIndex = nil
Raid.answerBuild = {
    indexes = 0, indexHits = 0, encoded = 0, wireHits = 0,
    completed = 0, restarts = 0, cancelled = 0,
    indexYields = 0, encodeYields = 0, heldYields = 0,
    peakKeys = 0, peakBytes = 0,
}
function Config.answerBuildStats()
    local m = Raid.answerBuild
    return m.indexes, m.indexHits, m.encoded, m.wireHits,
        m.completed, m.restarts, m.cancelled,
        m.indexYields, m.encodeYields, m.heldYields,
        m.peakKeys, m.peakBytes
end
function Config.resetAnswerBuildStats()
    for key in pairs(Raid.answerBuild) do
        Raid.answerBuild[key] = 0
    end
end

-- The timing ends before every yield. It must never include time waiting
-- until the worker is resumed on a later frame.
function Raid.answerYield(metric, label, started)
    ns.Performance.finish(label, started)
    Raid.answerBuild[metric] = Raid.answerBuild[metric] + 1
    coroutine.yield()
    return ns.Performance.begin()
end

function Raid.answerIndex()
    while true do
        local revision = Raid.performanceRevision or 0
        local cache = Raid.answerBucketIndex
        if cache and cache.revision == revision and cache.items == items then
            Raid.answerBuild.indexHits = Raid.answerBuild.indexHits + 1
            return cache
        end

        local buckets = {}
        for b = 0, BUCKETS - 1 do buckets[b] = {} end
        local scanned, stale = 0, false
        local started = ns.Performance.begin()
        for key in pairs(items) do
            local group = buckets[bucketOf(key)]
            group[#group + 1] = key
            scanned = scanned + 1
            if scanned % 16 == 0 and Raid.maySlice() then
                started = Raid.answerYield("indexYields", "Config bucket index", started)
                if revision ~= (Raid.performanceRevision or 0) then
                    stale = true
                    break
                end
            end
        end
        ns.Performance.finish("Config bucket index", started)

        if not stale then
            -- One bucket per slice. Sort lexicographically, just like
            -- sortedKeys(keys) used by the original encodeKeys().
            for b = 0, BUCKETS - 1 do
                started = ns.Performance.begin()
                table.sort(buckets[b])
                ns.Performance.finish("Config bucket sort", started)
                if Raid.maySlice() and b < BUCKETS - 1 then
                    coroutine.yield()
                    if revision ~= (Raid.performanceRevision or 0) then
                        stale = true
                        break
                    end
                end
            end
        end

        if not stale and revision == (Raid.performanceRevision or 0) then
            cache = {revision = revision, items = items,
                buckets = buckets, wire = {}}
            Raid.answerBucketIndex = cache
            Raid.answerBuild.indexes = Raid.answerBuild.indexes + 1
            return cache
        end
        Raid.answerBuild.restarts = Raid.answerBuild.restarts + 1
        -- Keep the worker cooperative when guild data changes repeatedly.
        if Raid.maySlice() then coroutine.yield() end
    end
end

--- Same A wire protocol as 1.9.35, but the expensive key scan and
--- serialization are cooperative. Do not send stale partial snapshots.
local function sendBucket(asker, b)
    local guild = ns.guildKey()
    while guild == ns.guildKey() and ns.Access.allowed() do
        -- Keep the original digest/pruning semantics. It can yield itself.
        local digest = hex8(digestOf(b))
        local revision = Raid.performanceRevision or 0
        local heldEpoch = Raid.heldEpoch
        local cache = Raid.answerIndex()
        local stale = cache.revision ~= revision or cache.items ~= items
        local parts, count = {}, 0
        local keys = cache.buckets[b]
        local started

        if not stale then
            started = ns.Performance.begin()
            -- Permission record is ALWAYS first, as in encodeKeys().
            if b == bucketOf(PERMS) and items[PERMS] then
                local item = items[PERMS]
                local entry = cache.wire[PERMS]
                if not entry or entry.item ~= item then
                    entry = {item = item, text = encodeItem(PERMS, item)}
                    cache.wire[PERMS] = entry
                    Raid.answerBuild.encoded = Raid.answerBuild.encoded + 1
                else
                    Raid.answerBuild.wireHits = Raid.answerBuild.wireHits + 1
                end
                parts[#parts + 1] = entry.text
                count = count + 1
            end
            for i = 1, #keys do
                local key = keys[i]
                if key ~= PERMS then
                    local item = items[key]
                    if item then
                        local entry = cache.wire[key]
                        if not entry or entry.item ~= item then
                            entry = {item = item, text = encodeItem(key, item)}
                            cache.wire[key] = entry
                            Raid.answerBuild.encoded = Raid.answerBuild.encoded + 1
                        else
                            Raid.answerBuild.wireHits = Raid.answerBuild.wireHits + 1
                        end
                        parts[#parts + 1] = entry.text
                        count = count + 1
                    end
                end
                -- Yield after at most two encoded records or 0.55 ms.
                -- Even one atomic encodeItem() cannot be interrupted.
                if Raid.maySlice() and
                    ((i % 2 == 0) or Raid.syncClockMs() - started >= 0.55) then
                    started = Raid.answerYield("encodeYields", "Config bucket encode", started)
                    if revision ~= (Raid.performanceRevision or 0) then
                        stale = true
                        break
                    end
                end
            end
            ns.Performance.finish("Config bucket encode", started)
        end

        if not stale then
            -- Held copies must follow normal items, in sorted key order.
            -- They intentionally do NOT count toward the digest.
            local heldKeys, scanned = {}, 0
            started = ns.Performance.begin()
            for key in pairs(held) do
                heldKeys[#heldKeys + 1] = key
                scanned = scanned + 1
                if scanned % 16 == 0 and Raid.maySlice() then
                    started = Raid.answerYield("heldYields", "Config bucket held", started)
                    if revision ~= (Raid.performanceRevision or 0)
                        or heldEpoch ~= Raid.heldEpoch then
                        stale = true
                        break
                    end
                end
            end
            ns.Performance.finish("Config bucket held", started)
            if not stale then
                started = ns.Performance.begin()
                table.sort(heldKeys)
                ns.Performance.finish("Config bucket sort", started)
                started = ns.Performance.begin()
                for i = 1, #heldKeys do
                    local key = heldKeys[i]
                    local copy = bucketOf(key) == b and heldNewer(key)
                    if copy then
                        parts[#parts + 1] = encodeItem(key, copy)
                        count = count + 1
                    end
                    if Raid.maySlice() and
                        (i % 2 == 0 or Raid.syncClockMs() - started >= 0.55) then
                        started = Raid.answerYield("heldYields", "Config bucket held", started)
                        if revision ~= (Raid.performanceRevision or 0)
                            or heldEpoch ~= Raid.heldEpoch then
                            stale = true
                            break
                        end
                    end
                end
                ns.Performance.finish("Config bucket held", started)
            end
        end

        -- A new live change or held-copy update during a yield invalidates
        -- the prepared snapshot. Restart before sending (no data dropped).
        if stale or revision ~= (Raid.performanceRevision or 0)
            or heldEpoch ~= Raid.heldEpoch or guild ~= ns.guildKey() then
            Raid.answerBuild.restarts = Raid.answerBuild.restarts + 1
            if Raid.maySlice() then coroutine.yield() end
        else
            started = ns.Performance.begin()
            local payload = asker .. "^" .. ("%x"):format(b) .. "^" .. digest
            if #parts > 0 then
                payload = payload .. "^" .. table.concat(parts, "^")
            end
            ns.Performance.finish("Config bucket assemble", started)
            -- No coroutine yields during final assembly; same revision.
            Raid.answerBuild.completed = Raid.answerBuild.completed + 1
            Raid.answerBuild.peakKeys = math.max(Raid.answerBuild.peakKeys, count)
            Raid.answerBuild.peakBytes = math.max(Raid.answerBuild.peakBytes, #payload)
            return send("A", payload)
        end
    end
    Raid.answerBuild.cancelled = Raid.answerBuild.cancelled + 1
    return nil
end

-- ---------------------------------------------------------------------
-- Answering
-- ---------------------------------------------------------------------

--- How long we wait before answering: by our place among the addon
--- users online, so the first answer is usually in before the second is
--- due, and whoever would only repeat it says nothing.
local function answerDelay(asker)
    local me = ns.me() or ""
    local names = { me }

    if ns.Comms and ns.Comms.peers then
        for name in pairs(ns.Comms.peers()) do
            if name ~= asker then
                names[#names + 1] = name
            end
        end
    end
    table.sort(names)

    local place = 0
    for i, name in ipairs(names) do
        if name == me then
            place = i - 1
            break
        end
    end

    local wait
    if place == 0 then
        wait = ANSWER_FIRST
    elseif place == 1 then
        wait = ANSWER_SECOND
    elseif place <= ANSWER_SLOTS then
        wait = ANSWER_REST + (place - 2) * ANSWER_STEP
    else
        -- The old cap sent every peer past position 10 after ~54-56s.
        -- Spread late responders over a wider window (54-78s), still
        -- inside ASK_WINDOW, without making extra comparison requests.
        wait = ANSWER_REST + (ANSWER_SLOTS - 2) * ANSWER_STEP
            + math.random() * 22
    end

    return wait + math.random() * ANSWER_SPREAD, place
end

--- The buckets in the order an answerer in this place sends them: the
--- perms bucket first, then up from 0, down from 15, or round from a
--- starting point of its own (see BUCKETS in the header).
local function bucketOrder(place)
    local first = bucketOf(PERMS)
    local out = { first }

    for i = 0, BUCKETS - 1 do
        local b
        if place == 0 then
            b = i
        elseif place == 1 then
            b = BUCKETS - 1 - i
        else
            b = (i + place * 5) % BUCKETS
        end

        if b ~= first then
            out[#out + 1] = b
        end
    end

    return out
end

--- Send asker the next bucket we still differ in, then wait for it to
--- leave before the next: an answer heard meanwhile may make the rest
--- unnecessary (onAnswer takes them out of p.buckets).
-- 1.9.35 LITE: One cooperative scheduler for the three historical Config
-- synchronization lanes (incoming answers, incoming asks, outgoing answers),
-- plus the GM adoption-audit coroutine.
-- Always runs in combat; no post-combat burst, catch-up multiplier or drops.
-- One timer tick processes at most three coroutine resumes total, with a
-- soft shared CPU budget. Each job joins the FIFO again after yielding; this
-- prevents multiple independent 5 ms timers all running in one frame.
-- Live changes are NOT queued here and retain their existing priority.
Raid.syncScheduler = { jobs = {}, lanes = {}, head = 1, tail = 0, active = false,
    ticks = 0, resumes = 0, budgetStops = 0, peak = 0,
    maxTickMs = 0, maxJobMs = 0, peakPerTick = 0,
    -- Diagnostic counters are local-only and never sent or persisted.
    byLane = {}, slowLane = nil, slowMs = 0, slowAt = 0 }
Raid.syncMaxJobs = 3
Raid.syncBudgetMs = 1.10
-- Shared FIFO also accepts deferred roster, history and UI preparation.
Raid.syncLaneEstimate = {}
Raid.syncTickDelay = 0.012
-- Local counters only. Nothing is transmitted or written to SavedVariables.
Raid.combatFlow = { answer=0, ask=0, prepare=0, compare=0, audit=0, maintenance=0 }
function Config.combatFlowStats()
    local m = Raid.combatFlow
    return m.answer, m.ask, m.prepare, m.compare, m.audit, m.maintenance
end
function Raid.syncClockMs()
    if type(debugprofilestop) == "function" then return debugprofilestop() end
    return GetTime() * 1000
end
function Raid.runSyncTick()
    local q = Raid.syncScheduler
    local begin = Raid.syncClockMs()
    local executed = 0
    -- Keep the proven throughput budget under backlog. When both queues
    -- are short and FPS is low, avoid stacking optional work in one tick.
    -- The first job always runs; no combat pause or dropped records.
    local budget = Raid.syncBudgetMs
    local aq = Raid.cpuAnswerQueue
    local waiting = aq and math.max(0, aq.tail - aq.head + 1) or 0
    if q.tail - q.head < 3 and waiting <= 2 and GetFramerate then
        local fps = GetFramerate()
        if type(fps) == "number" and fps > 0 and fps < 90 then
            budget = 0.75
        end
    end
    while q.head <= q.tail and executed < Raid.syncMaxJobs do
        local fn = q.jobs[q.head]
        local lane = q.lanes[q.head] or "other"
        -- Do not start a likely expensive atomic task on top of work
        -- already performed in this tick. First job always runs: FIFO
        -- progress is guaranteed, even during combat or under load.
        local remaining = budget - (Raid.syncClockMs() - begin)
        local predicted = Raid.syncLaneEstimate[lane] or 0.20
        if executed > 0 and (lane == "roster" or lane == "alts" or lane == "ui" or predicted > remaining) then
            q.budgetStops = q.budgetStops + 1
            break
        end
        q.jobs[q.head], q.lanes[q.head] = nil, nil
        q.head = q.head + 1
        if fn then
            -- Separate lane labels avoid allocating a table for every
            -- coroutine resume; preserve the exact FIFO and scheduling.
            local taskAt = Raid.syncClockMs()
            local ok, err = pcall(fn)
            local jobMs = math.max(0, Raid.syncClockMs() - taskAt)
            -- React immediately to slower work, decay gradually on cheap turns.
            Raid.syncLaneEstimate[lane] = math.max(jobMs, predicted * 0.85)
            if jobMs > q.maxJobMs then q.maxJobMs = jobMs end
            local row = q.byLane[lane]
            if not row then
                row = { calls = 0, sum = 0, max = 0, over3 = 0, over8 = 0 }
                q.byLane[lane] = row
            end
            row.calls, row.sum = row.calls + 1, row.sum + jobMs
            if jobMs > row.max then row.max = jobMs end
            if jobMs >= 3 then row.over3 = row.over3 + 1 end
            if jobMs >= 8 then row.over8 = row.over8 + 1 end
            if jobMs > q.slowMs then
                q.slowMs, q.slowLane, q.slowAt = jobMs, lane, GetTime()
            end
            if not ok then
                local handler = geterrorhandler and geterrorhandler()
                if handler then handler(err) end
            end
        end
        executed = executed + 1
        -- Atomic roster/alt work gets its own turn even when unusually cheap.
        -- Other FIFO lanes retain the previous resume count and time budget.
        if lane == "roster" or lane == "alts" or lane == "ui" or Raid.syncClockMs() - begin >= budget then
            if q.head <= q.tail then q.budgetStops = q.budgetStops + 1 end
            break
        end
    end
    q.ticks = q.ticks + 1
    q.resumes = q.resumes + executed
    if executed > q.peakPerTick then q.peakPerTick = executed end
    local elapsed = Raid.syncClockMs() - begin
    if elapsed > q.maxTickMs then q.maxTickMs = elapsed end
    if q.head <= q.tail then
        -- Prevent numeric queue indices growing indefinitely during a long
        -- online session; never reprocess or drop any waiting task.
        if q.head > 8192 and q.tail - q.head < 256 then
            local fresh, freshLanes, count = {}, {}, 0
            for i = q.head, q.tail do
                count = count + 1
                fresh[count], freshLanes[count] = q.jobs[i], q.lanes[i]
            end
            q.jobs, q.lanes, q.head, q.tail = fresh, freshLanes, 1, count
        end
        -- Exactly one next timer, whether we stopped for count or time.
        C_Timer.After(Raid.syncTickDelay, Raid.runSyncTick)
    else
        q.head, q.tail, q.active = 1, 0, false
    end
end
function Raid.scheduleSync(fn, lane)
    local q = Raid.syncScheduler
    q.tail = q.tail + 1
    q.jobs[q.tail], q.lanes[q.tail] = fn, lane or "other"
    local waiting = q.tail - q.head + 1
    if waiting > q.peak then q.peak = waiting end
    if not q.active then
        q.active = true
        C_Timer.After(Raid.syncTickDelay, Raid.runSyncTick)
    end
end
-- Internal cooperative work entry point. No network or combat gating.
function Config.scheduleFrameWork(fn, lane)
    Raid.scheduleSync(fn, lane)
end
function Config.syncLaneStats()
    -- A read-only snapshot: never mutate queue state while reporting.
    local q, rows = Raid.syncScheduler, {}
    for lane, row in pairs(q.byLane) do
        rows[#rows + 1] = { lane = lane, calls = row.calls, sum = row.sum,
            max = row.max, over3 = row.over3, over8 = row.over8 }
    end
    table.sort(rows, function(a, b) return a.max > b.max end)
    return rows, q.slowLane, q.slowMs, q.slowAt
end
function Config.syncSchedulerStats()
    local q = Raid.syncScheduler
    return math.max(0, q.tail - q.head + 1), q.peak,
        q.ticks, q.resumes, q.budgetStops, q.maxTickMs,
        q.maxJobMs, q.peakPerTick
end

-- Answer preparation (digest lookup, bucket construction and chunking)
-- must not run directly in a timer callback. A single worker per asker
-- runs the existing sequencing logic with coroutine-compatible digests.
Raid.answerWorkers = {}
local function answer(asker)
    local active = Raid.answerWorkers[asker]
    local guild = ns.guildKey()
    if active and active.guild == guild then return end
    local thread = coroutine.create(function() Raid.answerNow(asker) end)
    local worker = { guild = guild, thread = thread }
    Raid.answerWorkers[asker] = worker
    local function step()
        -- An old timer must never clear a newer worker for another guild.
        if Raid.answerWorkers[asker] ~= worker then return end
        if guild ~= ns.guildKey() or not ns.Access.allowed() then
            Raid.answerWorkers[asker] = nil
            pending[asker] = nil
            return
        end
        local started = ns.Performance.begin()
        if ns.Performance.inCombat() then Raid.combatFlow.prepare = Raid.combatFlow.prepare + 1 end
        local ok, err = coroutine.resume(thread)
        ns.Performance.finish("Config answer prepare", started)
        if not ok then
            pending[asker] = nil
            local handler = geterrorhandler and geterrorhandler()
            if handler then handler(err) end
        end
        if not ok or coroutine.status(thread) == "dead" then
            Raid.answerWorkers[asker] = nil
        else
            Raid.scheduleSync(step, "prepare")
        end
    end
    Raid.scheduleSync(step, "prepare")
end
function Raid.answerNow(asker)
    -- Do not suspend historical responses in combat. The answer worker
    -- already runs via the cooperative Smooth Sync queue.
    local p = pending[asker]
    if not p then
        return
    end

    ensureLoaded()

    local b
    for _, k in ipairs(bucketOrder(p.place or 0)) do
        if p.buckets[k] then
            p.buckets[k] = nil
            -- Only if we still differ: an answer we heard since may have
            -- brought us to where the asker is. Or, for the Guild Master,
            -- if we still hold aside there what only we can tell it.
            if digestOf(k) ~= p.theirs[k] or (p.gm and heldIn(k)) then
                b = k
                break
            end
        end
    end

    if not b then
        pending[asker] = nil

        return
    end

    stats.answers = stats.answers + 1
    local item = sendBucket(asker, b)
    local since = GetTime()

    local function later()
        if item and not item.done and GetTime() - since < ANSWER_GIVEUP then
            C_Timer.After(ANSWER_POLL, later)
        else
            answer(asker)
        end
    end

    C_Timer.After(ANSWER_POLL, later)
end

-- ---------------------------------------------------------------------
-- Receiving (Comms hands these over whole, from guild members)
-- ---------------------------------------------------------------------

-- Safe on Lua 5.1 (WoW) as well as Lua builds with a main-thread flag.
function Raid.maySlice()
    local co, main = coroutine.running()
    return co ~= nil and not main
end

local function decodeAll(texts, sender, ownOnly)
    local list = {}
    local sliceAt = (type(debugprofilestop) == "function" and debugprofilestop()) or GetTime() * 1000

    for i, text in ipairs(texts) do
        -- v1.9.29: normally at most 2 records per slice; time-budgeted on every record.
        -- One individual record remains atomic for compatibility.
        -- Never discard or reorder incoming records.
        if i > 1 and Raid.maySlice() then
            local nowMs = (type(debugprofilestop) == "function" and debugprofilestop()) or GetTime() * 1000
            -- Large records are indivisible; start them on their own turn.
            if (i - 1) % 2 == 0 or nowMs - sliceAt >= 0.30 or #text > 512 or #texts[i - 1] > 512 then
                coroutine.yield()
                sliceAt = (type(debugprofilestop) == "function" and debugprofilestop()) or GetTime() * 1000
            end
        end
        if i > MAX_ITEMS then
            break
        end

        -- Drop discontinued records from older clients before decoding or sorting.
        -- An updated client neither stores, sends nor validates them.
        if not text:match("^[BHVX],") then
            local watched = ns.Performance.isWatching and ns.Performance.isWatching()
            local decodingAt = watched and ns.Performance.begin() or nil
            local key, item = decodeItem(text)
            if decodingAt then ns.Performance.finish("Config decode item", decodingAt) end
            if not (key and item) then
                stats.malformed = stats.malformed + 1
                stats.rejected  = stats.rejected + 1
            elseif ownOnly and ns.Store.canonical(item.by) ~= sender then
                stats.forged   = stats.forged + 1
                stats.rejected = stats.rejected + 1
            else
                list[#list + 1] = { key = key, item = item }
            end
        end
    end

    -- Do not append sorting to an already expensive final decode slice.
    if Raid.maySlice() and ns.Performance.begin() - sliceAt >= 0.30 then coroutine.yield() end
    -- Perms first: they decide who may author everything else.
    local sortStarted = ns.Performance.begin()
    table.sort(list, function(a, b)
        local pa, pb = a.key == PERMS, b.key == PERMS
        if pa ~= pb then
            return pa
        end

        return a.key < b.key
    end)
    ns.Performance.finish("Config decode sort", sortStarted)

    return list
end

--- Take a message's items. live: it was a C, a change as it happened.
local function take(list, sender, live)
    local any, events = false, {}
    local sliceAt = (type(debugprofilestop) == "function" and debugprofilestop()) or GetTime() * 1000

    for i, e in ipairs(list) do
        -- Keep large histories spread across frames rather than running
        -- 12 acceptance/permission checks back-to-back in one callback.
        if i > 1 and Raid.maySlice() then
            local nowMs = (type(debugprofilestop) == "function" and debugprofilestop()) or GetTime() * 1000
            if (i - 1) % 2 == 0 or nowMs - sliceAt >= 0.30 then
                coroutine.yield()
                sliceAt = (type(debugprofilestop) == "function" and debugprofilestop()) or GetTime() * 1000
            end
        end
        local watched = ns.Performance.isWatching and ns.Performance.isWatching()
        local acceptingAt = watched and ns.Performance.begin() or nil
        local ok, key, before, after = receive(e.key, e.item, sender, live)
        if acceptingAt then ns.Performance.finish("Config accept item", acceptingAt) end
        if ok then
            any = true
            events[#events + 1] = { key = key, before = before, after = after, live = live }
        end
    end

    if any then
        local stage = ns.Performance.begin()
        changed(events)
        ns.Performance.finish("Config notify changed", stage)
        -- Let WoW draw a frame before processing UI/event listeners.
        if Raid.maySlice() then coroutine.yield() end
    end

    local stage = ns.Performance.begin()
    tell(events)
    ns.Performance.finish("Config notify listeners", stage)
    -- A separate frame for the final reset notification avoids bundling
    -- it with a large listener update; unchanged ordering and contents.
    if Raid.maySlice() then coroutine.yield() end
    stage = ns.Performance.begin()
    Raid.tellReset()
    ns.Performance.finish("Config notify reset", stage)
end

local function usableText(payload, sender, channel)
    return ns.usable(payload) and ns.usable(sender) and type(payload) == "string"
        and type(sender) == "string" and channel == "GUILD"
end

-- Live edits are still prioritized. A large live change reconstructed from
-- K chunks must not decode/authorize every record in CHAT_MSG_ADDON's frame.
-- Once such a message is queued, keep following edits FIFO until drained.
-- Tiny standalone edits keep the original immediate path.
Raid.liveChangeQueue = { jobs = {}, head = 1, tail = 0, active = false, thread = nil }
function Raid.applyLiveChange(payload, sender)
    ensureLoaded()
    take(decodeAll(splitList(payload, "^"), sender, true), sender, true)
end
function Raid.pumpLiveChanges()
    local q = Raid.liveChangeQueue
    local job = q.jobs[q.head]
    if not job then
        q.jobs, q.head, q.tail, q.thread, q.active = {}, 1, 0, nil, false
        return
    end
    if job.guild ~= ns.guildKey() or not ns.Access.allowed() then
        q.jobs[q.head], q.thread, q.head = nil, nil, q.head + 1
    else
        if not q.thread then
            q.thread = coroutine.create(function()
                Raid.applyLiveChange(job.payload, job.sender)
            end)
        end
        local started = ns.Performance.begin()
        local ok, err = coroutine.resume(q.thread)
        ns.Performance.finish("Config live change slice", started)
        if not ok then
            local handler = geterrorhandler and geterrorhandler()
            if handler then handler(err) end
        end
        if not ok or coroutine.status(q.thread) == "dead" then
            q.jobs[q.head], q.thread, q.head = nil, nil, q.head + 1
        end
    end
    if q.head <= q.tail then
        Raid.scheduleSync(Raid.pumpLiveChanges, "live")
    else
        q.jobs, q.head, q.tail, q.thread, q.active = {}, 1, 0, nil, false
    end
end
local function onChange(payload, sender, channel)
    if not usableText(payload, sender, channel) then return end
    local q = Raid.liveChangeQueue
    if #payload <= 240 and not q.active then
        Raid.applyLiveChange(payload, sender)
        return
    end
    q.tail = q.tail + 1
    q.jobs[q.tail] = {payload = payload, sender = sender, guild = ns.guildKey()}
    if not q.active then
        q.active = true
        Raid.scheduleSync(Raid.pumpLiveChanges, "live")
    end
end

-- 1.9.27: Y arrives on CHAT_MSG_ADDON. Never compute all 16 bucket
-- digests in the chat event: that previously produced ~45 ms Comms Y
-- callbacks when the cache was cold. One latest request per sender is
-- kept; each worker coroutine can yield during digest generation.
Raid.askQueue = { jobs = {}, head = 1, tail = 0, bySender = {}, active = false,
    thread = nil, received = 0, coalesced = 0, completed = 0, errors = 0,
    slices = 0, peak = 0, maxWait = 0 }
function Raid.processAsk(job, serial, theirs)
    if job.guild ~= ns.guildKey() or not ns.Access.allowed() then return end
    ensureLoaded()
    local gm = ns.Store.isGM(job.sender)
    local different = {}
    for b = 0, BUCKETS - 1 do
        if digestOf(b) ~= theirs[b] or (gm and heldIn(b)) then
            different[b] = true
        end
        -- 1.9.29: spread digest/held checks over smaller pieces so one
        -- ask-worker resume does not compare four buckets at once.
        if b % 2 == 1 and Raid.maySlice() then coroutine.yield() end
        if job.guild ~= ns.guildKey() then return end
    end
    -- A newer Y from this sender arrived while this one was yielding.
    -- Do not publish an obsolete comparison; the worker will retry the
    -- latest request, without accumulating one job per repeat.
    if job.serial ~= serial then return end
    local p = pending[job.sender]
    if not next(different) and not p then return end
    p = p or { buckets = {} }
    for b in pairs(different) do p.buckets[b] = true end
    p.theirs, p.gm = theirs, gm
    pending[job.sender] = p
    if not p.queued then
        p.queued = true
        local wait, place = answerDelay(job.sender)
        p.place = place
        C_Timer.After(wait, function() answer(job.sender) end)
    end
end
function Raid.pumpAsks()
    local q = Raid.askQueue
    local job = q.jobs[q.head]
    if not job then
        q.jobs, q.head, q.tail, q.bySender, q.thread, q.active = {}, 1, 0, {}, nil, false
        return
    end
    if job.guild ~= ns.guildKey() or not ns.Access.allowed() then
        if q.bySender[job.sender] == job then q.bySender[job.sender] = nil end
        q.jobs[q.head], q.thread, q.head = nil, nil, q.head + 1
        Raid.scheduleSync(Raid.pumpAsks, "ask")
        return
    end
    if not q.thread then
        local serial, theirs = job.serial, job.theirs
        job.runningSerial = serial
        q.thread = coroutine.create(function() Raid.processAsk(job, serial, theirs) end)
    end
    local start = ns.Performance.begin()
    if ns.Performance.inCombat() then Raid.combatFlow.ask = Raid.combatFlow.ask + 1 end
    local ok, err = coroutine.resume(q.thread)
    ns.Performance.finish("Config ask slice", start)
    q.slices = q.slices + 1
    if not ok then
        q.errors = q.errors + 1
        local handler = geterrorhandler and geterrorhandler()
        if handler then handler(err) end
    end
    if not ok or coroutine.status(q.thread) == "dead" then
        q.thread = nil
        if not ok or job.serial == job.runningSerial then
            if q.bySender[job.sender] == job then q.bySender[job.sender] = nil end
            q.jobs[q.head], q.head = nil, q.head + 1
            q.completed = q.completed + 1
            q.maxWait = math.max(q.maxWait, GetTime() - job.arrived)
        end
    end
    -- Exactly one coroutine resume per callback, regardless of backlog.
    Raid.scheduleSync(Raid.pumpAsks, "ask")
end
local function onAsk(payload, sender, channel)
    if not usableText(payload, sender, channel) then return end
    local theirs = parseDigests(payload)
    if not theirs then
        stats.malformed = stats.malformed + 1
        return
    end
    local q, now = Raid.askQueue, GetTime()
    local old = q.bySender[sender]
    local last = askedBy[sender]
    if not old and last and now - last < ASK_IGNORE and not pending[sender] then
        stats.ignoredAsks = (stats.ignoredAsks or 0) + 1
        return
    end
    askedBy[sender] = now
    q.received = q.received + 1
    if old and old.guild == ns.guildKey() then
        -- Repeated identical Y while one is queued needs no new pass.
        -- A genuinely newer digest replaces the prior work, not queues behind it.
        q.coalesced = q.coalesced + 1
        if old.payload ~= payload then
            old.serial = old.serial + 1
            old.theirs, old.payload = theirs, payload
            old.arrived = now
        end
        return
    end
    q.tail = q.tail + 1
    local job = { sender = sender, guild = ns.guildKey(), theirs = theirs,
        serial = 1, runningSerial = 1, arrived = now, payload = payload }
    q.jobs[q.tail] = job
    q.bySender[sender] = job
    q.peak = math.max(q.peak, q.tail - q.head + 1)
    if not q.active then
        q.active = true
        Raid.scheduleSync(Raid.pumpAsks, "ask")
    end
end
function Config.askQueueStats()
    local q = Raid.askQueue
    return math.max(0, q.tail - q.head + 1), q.peak, q.received,
        q.coalesced, q.completed, q.errors, q.slices, q.maxWait
end

local function onAnswer(payload, sender, channel)
    if not usableText(payload, sender, channel) then
        return
    end

    -- Does this answer (its items, decoded) lack a copy we hold aside in
    -- bucket b, one ours would pass on? Its sender may hold the very item
    -- a removal took down, as we would without it, or never have heard
    -- of a live item set aside.
    local function lacksHeld(b, list)
        local carried = {}
        for _, e in ipairs(list) do
            carried[e.key] = e.item
        end

        local checked = 0
        for key in pairs(held) do
            local copy = bucketOf(key) == b and heldNewer(key)
            if copy and not (carried[key] and not newer(key, copy, carried[key])) then
                return true
            end
            checked = checked + 1
            if checked % 8 == 0 and Raid.maySlice() then coroutine.yield() end
        end

        return false
    end

    -- Read three header fields in place; removing the first three
    -- entries of a large split list copied hundreds of records again.
    local parseStarted = ns.Performance.begin()
    local first = payload:find("^", 1, true)
    local second = first and payload:find("^", first + 1, true)
    local third = second and payload:find("^", second + 1, true)
    local asker = first and ns.Store.canonical(payload:sub(1, first - 1))
    local bucketText = second and payload:sub(first + 1, second - 1)
    local digestText = second and payload:sub(second + 1, third and third - 1 or nil)
    local bucket = bucketText and bucketText:match("^%x$") and tonumber(bucketText, 16)
    local digest = digestText and unhex8(digestText)
    if not validName(asker) or not bucket or not digest then
        stats.malformed = stats.malformed + 1
        ns.Performance.finish("Config parse", parseStarted)
        return
    end
    local parts = splitList(payload, "^", third and third + 1 or #payload + 1)
    ns.Performance.finish("Config parse", parseStarted)

    ensureLoaded()
    heardAny = true

    local seq = stats.held
    local list = decodeAll(parts, sender, false)
    -- The decoded records are independent; release the temporary split
    -- table before authorization/acceptance and any following coroutine yields.
    parts = nil
    -- Separate historical answer decode/sort from authorization.
    if Raid.maySlice() then coroutine.yield() end
    take(list, sender, false)
    -- Separate the permission retry from the completed batch, so one
    -- received answer does not chain several large operations in a frame.
    if Raid.maySlice() then coroutine.yield() end
    -- Now, not at the next notify: items held for want of the perms (in
    -- an earlier bucket) count toward the digest compared below.
    retryHeld() -- cooperative when invoked inside historical-answer coroutine

    local mine = digestOf(bucket)

    -- Someone else has answered this bucket for the same asker with what
    -- we hold: ours would only repeat it. Unless theirs lacks a copy we
    -- hold aside there, which ours would pass on at its end.
    local p = pending[asker]
    if p and p.buckets[bucket] and mine == digest and not lacksHeld(bucket, list) then
        p.buckets[bucket] = nil
        stats.suppressed = stats.suppressed + 1
    end

    -- An answer to our own Y that still differs from us: we hold what its
    -- sender lacks, or newer. Once per bucket per Y.
    asking.look()
    if asker == ns.me() and asking.sentAt and GetTime() - asking.sentAt <= ASK_WINDOW
        and mine ~= digest and not sentBack[bucket] then
        sentBack[bucket] = true
        stats.sentBack = stats.sentBack + 1
        sendBucket(sender, bucket)
    end

    -- Something new held aside (a copy passed on at the end of an
    -- answer, its author no longer passing): the Guild Master's client
    -- makes it over now, not at the next roster update.
    if stats.held ~= seq then
        local stage = ns.Performance.begin()
        adoptOrphans()
        ns.Performance.finish("Config adopt orphans", stage)
    end
end

-- ---------------------------------------------------------------------
-- API
-- ---------------------------------------------------------------------

local function copySet(set)
    local out = {}
    for k, v in pairs(set or {}) do
        out[k] = (type(v) == "table") and (grantOf(v) or {}) or v
    end

    return out
end

--- A refusal, told to cb and returned, in the player's language (why is
--- a key; one already translated, or not a string, reads as itself).
local function fail(cb, why)
    why = L[why]
    cb(false, why)

    return false, why
end

--- The settings as the tabs use them. A copy: drafts edit what they get.
---   ranksEdit, ranksBuild   { [rankIndex] = true }
---   ranksBounty             ranks that post bounties
---   ranksBountyMgr          ranks that manage them
---   ranksExcom              ranks that excommunicate
---   ranksRaids              ranks that set up raid events
---   ranksCta                ranks that call to arms (1.3.5: the J item)
---   ownRole                 members may set their own role
---   discord                 the bounty channel ("#bounties" when unset)
---   grants                  full name -> { b, e, m, p, r, x, c }: c from J
---   groups                  id -> { id, name, size, visible, members = { [name] = true } }
---   present                 anything is held at all
function Config.get()
    ensureLoaded()

    local p, j = items[PERMS], items.J
    local cfg = {
        ranksEdit      = rankSet(Raid.ranksNow(p, "ranksEdit")),
        ranksBuild     = rankSet(Raid.ranksNow(p, "ranksBuild")),
        ranksBounty    = rankSet(Raid.ranksNow(p, "ranksBounty")),
        ranksBountyMgr = rankSet(Raid.ranksNow(p, "ranksBountyMgr")),
        ranksExcom     = rankSet(Raid.ranksNow(p, "ranksExcom")),
        ranksRaids     = rankSet(Raid.ranksNow(p, "ranksRaids")),
        ranksCta       = rankSet(Raid.ranksNow(j, "ranks")),
        ownRole        = true,
        discord        = p and p.discord or DEFAULT_DISCORD,
        grants         = copySet(p and p.grants),
        groups         = {},
        present        = next(items) ~= nil,
    }

    if p then
        cfg.ownRole = p.ownRole ~= false
    end

    for name in pairs(j and j.names or {}) do
        cfg.grants[name] = cfg.grants[name] or {}
        cfg.grants[name].c = true
    end

    for id = 1, MAX_GROUPS do
        local g = items[groupKey(id)]
        if g and not g.deleted then
            cfg.groups[id] = { id = id, name = g.name, size = g.size, visible = g.visible, members = copySet(g.members) }
        end
    end

    return cfg
end

--- The live perms item's rights, for Store.can: no copy, so never change
--- what comes back. nil while there are none (the defaults apply).
function Config.permsView()
    ensureLoaded()

    return items[PERMS]
end

--- Who may call to arms (1.3.5), the live J item, for Store.can: no
--- copy. nil while the Guild Master has saved none (the GM alone may).
function Config.ctaView()
    ensureLoaded()

    return items.J
end

--- A live raid group item, for Store: no copy. nil if none or deleted.
function Config.groupView(id)
    ensureLoaded()

    local g = items[groupKey(id)]

    return (g and not g.deleted) and g or nil
end

--- What Store shows for a member: { role, groups = { [id] = true },
--- flags = { b, e, m, p, r, x } }. A fresh table.
local LITE_EMPTY_TAG = { role = nil, groups = {}, flags = {} }
function Config.tagFor(name)
    ensureLoaded()

    if type(name) ~= "string" then return { role = nil, groups = {}, flags = {} } end
    local r = items[roleKey(name)]
    -- Internal shared read-only shape: Store.tagOf deep-copies before
    -- giving it to any editor. Untagged members need no per-member trio
    -- of allocated Lua tables on a 400+ member first roster read.
    if not ns.LITE and not groupsOf then buildGroupsOf() end
    if (not r or not r.role) and (ns.LITE or not groupsOf[name]) then
        local perms = items[PERMS]
        local grants = perms and perms.grants and perms.grants[name]
        local cta = items.J
        if not grants and not (cta and cta.names and cta.names[name]) then
            return LITE_EMPTY_TAG
        end
    end
    local tag = { role = nil, groups = {}, flags = {} }
    if r then tag.role = r.role end

    if not ns.LITE then
        if not groupsOf then
            buildGroupsOf()
        end
        local memberships = groupsOf[name]
        if memberships then
            for id in pairs(memberships) do tag.groups[id] = true end
        end
    end

    local p = items[PERMS]
    local g = p and p.grants[name]
    if g then
        for _, letter in ipairs(GRANT_LETTERS) do
            tag.flags[letter] = g[letter]
        end
    end

    local j = items.J
    if j and j.names[name] then
        tag.flags.c = true
    end

    return tag
end

--- The Guild Master's permissions. grants (optional): the whole set of
--- personal grants, full name -> { b, e, m, p, r, x, c }; nil keeps the
--- current ones. more (optional): { ranksBounty, ranksBountyMgr,
--- ranksExcom, ranksRaids, ranksCta, discord }, each nil to keep what is
--- stored. Who may call to arms (ranksCta, the c grants) is an item of
--- its own (J, 1.3.5), sent in the same message as the perms.
function Config.setPerms(ranksEdit, ranksBuild, ownRole, grants, cb, more)
    if type(grants) == "function" and cb == nil then
        grants, cb = nil, grants
    end
    cb = cb or noop
    ensureLoaded()

    local me = ns.me()
    local ok, reason = mayAuthor(PERMS, me)
    if not ok then
        return fail(cb, reason)
    end

    local current = items[PERMS]
    more = type(more) == "table" and more or {}
    local function kept(value, field)
        if value ~= nil then
            return value
        end
        if field:match("^ranks") then
            return Raid.ranksNow(current, field)
        end

        return current and current[field]
    end

    local item = normalize(PERMS, {
        ranksEdit      = ranksEdit,
        ranksBuild     = ranksBuild,
        ranksBounty    = kept(more.ranksBounty, "ranksBounty"),
        ranksBountyMgr = kept(more.ranksBountyMgr, "ranksBountyMgr"),
        ranksExcom     = kept(more.ranksExcom, "ranksExcom"),
        ranksRaids     = kept(more.ranksRaids, "ranksRaids"),
        ownRole        = ownRole ~= false,
        discord        = kept(more.discord, "discord"),
        grants         = grants ~= nil and grants or (current and current.grants),
        resetAt        = resetAt(),
        by             = me,
        t              = stampAfter(current, PERMS),
    }, false)
    if not item then
        return fail(cb, BAD_DEF)
    end

    -- Who may call to arms: nil when unchanged (or not asked about).
    local cta
    if more.ranksCta ~= nil or grants ~= nil then
        local j = items.J
        local names = j and j.names or {}
        if grants ~= nil then
            names = {}
            for name, g in pairs(grants) do
                if type(g) == "table" and g.c then
                    names[name] = true
                end
            end
        end

        -- None held yet, and the guild not compared with this session: the
        -- guild may have one we haven't been sent, which ours would replace.
        if not j and not Config.compared() then
            local wants = more.ranksCta ~= nil and next(rankSet(more.ranksCta)) ~= nil or next(names) ~= nil
            if wants then
                return fail(cb, Raid.NOT_COMPARED)
            end
        end

        local why
        cta, why = Raid.More.prepare("J", "J", nil, {
            ranks = more.ranksCta ~= nil and more.ranksCta or Raid.ranksNow(j, "ranks"), names = names,
        }, me)
        if not cta and why then
            return fail(cb, why)
        end
        -- None yet, and nobody given it: none still. A client before 1.3.5
        -- can't hold one, so one made for nothing would keep its bucket
        -- different from theirs.
        if cta and not j and next(cta.ranks) == nil and next(cta.names) == nil then
            cta = nil
        end
    end

    -- Saved as it is, by an author every client still takes: a new stamp
    -- would only send it round again.
    if current and mayAuthor(PERMS, current.by, current) then
        local t = item.t
        item.t, item.by = current.t, current.by
        local same = encodeItem(PERMS, item) == encodeItem(PERMS, current)
        item.t, item.by = t, me

        if same then
            if cta then
                commit({ { key = "J", item = cta } })
            end
            cb(true)

            return true
        end
    end

    -- Judged by the perms being saved: an item by someone who loses the
    -- right is made over to us in the same message.
    setItem(PERMS, item)
    local list = { { key = PERMS, item = item } }
    if cta then
        list[2] = { key = "J", item = cta }
    end
    local changes = orphans(list)
    items[PERMS] = current
    invalidate()

    commit(changes)
    cb(true)

    return true
end

--- One member's personal grants, in the GM's perms (and c, who may call
--- to arms, in J). flags: any of { b, e, m, p, r, x, c }; none set clears
--- the member's grants.
function Config.setGrant(name, flags, cb)
    cb = cb or noop
    ensureLoaded()

    if not validName(name) then
        return fail(cb, BAD_NAME)
    end

    local p, j = items[PERMS], items.J
    local grants = copySet(p and p.grants)
    for n in pairs(j and j.names or {}) do
        grants[n] = grants[n] or {}
        grants[n].c = true
    end

    local g = grantOf(flags)
    if type(flags) == "table" and flags.c then
        g = g or {}
        g.c = true
    end
    grants[name] = g

    return Config.setPerms(Raid.ranksNow(p, "ranksEdit"), Raid.ranksNow(p, "ranksBuild"), not p or p.ownRole ~= false,
        grants, cb)
end

--- Does the item held for id still match what the caller saw? expected:
--- false for "no live group" (a new one), { t, by } for the one it edits.
local function stillAsSeen(current, expected)
    if expected == false then
        return not (current and not current.deleted)
    end

    if type(expected) == "table" then
        return current ~= nil and current.t == tonumber(expected.t) and current.by == expected.by
    end

    return true
end

--- One raid group's change as Config.setGroup and Config.setGroups
--- commit it, by me: { key, item }; true when it is what we hold already
--- (nothing to send); or nil and why. Arguments as Config.setGroup's.
function Raid.groupChange(id, def, expected, me)
    id = tonumber(id)
    if not id or not isInt(id, 1, MAX_GROUPS) then
        return nil, BAD_ID
    end

    local key = groupKey(id)
    local ok, reason = mayAuthor(key, me)
    if not ok then
        return nil, reason
    end

    local current = items[key]
    if not stillAsSeen(current, expected) then
        return nil, L[expected == false and TAKEN or CHANGED]:format(id)
    end

    local item

    if def == false then
        if not current or current.deleted then
            return true
        end

        item = { id = id, deleted = true, by = me }
    elseif type(def) == "table" then
        local size = tonumber(def.size)
        if size then
            size = math.floor(size)
        end
        if not size or not isInt(size, 1, MAX_SIZE) then
            return nil, BAD_SIZE
        end

        local members
        if def.members ~= nil then
            members = memberSet(def.members)
        else
            members = copySet(current and not current.deleted and current.members)
        end
        if countOf(members) > size then
            return nil, TOO_MANY
        end

        item = {
            id      = id,
            name    = ns.Store.cleanGroupName(def.name, id),
            size    = size,
            visible = def.visible and true or false,
            members = members,
            by      = me,
        }

        -- The same group by an author every client still takes: a new
        -- stamp would only send it round again.
        if current and not current.deleted and mayAuthor(key, current.by, current) then
            item.t, item.by = current.t, current.by
            local same = encodeItem(key, item) == encodeItem(key, current)
            item.by = me

            if same then
                return true
            end
        end
    else
        return nil, BAD_DEF
    end

    item.t = stampAfter(current, key)

    return { key = key, item = item }
end

--- One raid group: def = { name, size, visible, members } (members a set
--- or list of full names; left out, the current members stay), or def =
--- false to delete it. A builder's. expected (optional): what the caller
--- saw on that number, as stillAsSeen takes it; anything else there now
--- came from someone else meanwhile, and the change is refused rather
--- than written over it.
function Config.setGroup(id, def, cb, expected)
    cb = cb or noop
    ensureLoaded()

    local change, why = Raid.groupChange(id, def, expected, ns.me())
    if not change then
        return fail(cb, why)
    end

    if change ~= true then
        commit({ change })
    end
    cb(true)

    return true
end

--- Several raid groups in one change (C) every client takes whole: Raid
--- Builder's Save. list = { { id =, def =, expected = }, ... }, each as
--- Config.setGroup takes it and checked as it checks it; one refused is
--- left out, and every other goes in the one commit (an id given twice:
--- the second is refused). answer(i, ok, why) for every entry, in order,
--- once the commit is made. Returns how many groups it sent.
function Config.setGroups(list, answer)
    answer = answer or noop
    ensureLoaded()

    local me = ns.me()
    local changes, results, seen = {}, {}, {}

    for i, w in ipairs(type(list) == "table" and list or {}) do
        local id = type(w) == "table" and tonumber(w.id) or nil
        local change, why
        if type(w) ~= "table" then
            why = BAD_DEF
        elseif id and seen[id] then
            why = Raid.TWICE
        else
            change, why = Raid.groupChange(w.id, w.def, w.expected, me)
        end
        if id then
            seen[id] = true
        end

        if type(change) == "table" then
            changes[#changes + 1] = change
        end
        results[i] = { change ~= nil, why }
    end

    if #changes > 0 then
        commit(changes)
    end
    for i, r in ipairs(results) do
        answer(i, r[1], L[r[2]])
    end

    return #changes
end

--- One member's role: "T", "H", "D", or nil for none. Our own, or anyone's
--- for a role editor.
function Config.setRole(name, role, cb)
    cb = cb or noop
    ensureLoaded()

    name = type(name) == "string" and ns.fullName(name) or nil
    if not validName(name) or not ns.Store.member(name) then
        return fail(cb, BAD_NAME)
    end

    if role == "-" or role == "" then
        role = nil
    end
    if role ~= nil and not ROLES[role] then
        return fail(cb, BAD_ROLE)
    end

    local member = ns.Store.member(name)
    name = member.name or name
    local key = roleKey(name)
    local me = ns.me()
    local ok, reason = mayAuthor(key, me)
    if not ok then
        return fail(cb, reason)
    end

    local current = items[key]
    if (current and current.role == role and mayAuthor(key, current.by, current)) or (not current and role == nil) then
        cb(true)

        return true
    end

    commit({ { key = key, item = { name = name, role = role, by = me, t = stampAfter(current, key) } } })
    cb(true)

    return true
end

--- One member's role as Config.setRoles commits it, by me, checked as
--- Config.setRole checks it: { key, item }; true when it is what we hold
--- already (nothing to send); or nil and why.
function Raid.roleChange(name, role, me)
    name = type(name) == "string" and ns.fullName(name) or nil
    if not validName(name) or not ns.Store.member(name) then
        return nil, BAD_NAME
    end

    if role == "-" or role == "" then
        role = nil
    end
    if role ~= nil and not ROLES[role] then
        return nil, BAD_ROLE
    end

    local key = roleKey(name)
    local ok, reason = mayAuthor(key, me)
    if not ok then
        return nil, reason
    end

    local current = items[key]
    if (current and current.role == role and mayAuthor(key, current.by, current)) or (not current and role == nil) then
        return true
    end

    return { key = key, item = { name = name, role = role, by = me, t = stampAfter(current, key) } }
end

--- (1.1.0) Several roles in one change (C), as Config.setGroups does for
--- raid groups: list = { { name =, role = }, ... }, each as Config.setRole
--- takes it; one refused is left out, the rest go in the one commit (a
--- member given twice: the second is refused). answer(i, ok, why) for
--- every entry, in order, once the commit is made. Returns how many it
--- sent. CommunityImport's Apply.
function Config.setRoles(list, answer)
    answer = answer or noop
    ensureLoaded()

    local me = ns.me()
    local changes, results, seen = {}, {}, {}

    for i, w in ipairs(type(list) == "table" and list or {}) do
        local change, why
        local name = type(w) == "table" and type(w.name) == "string" and bare(w.name) or nil
        if not name then
            why = BAD_NAME
        elseif seen[name] then
            why = Raid.TWICE
        else
            change, why = Raid.roleChange(w.name, w.role, me)
        end
        if name then
            seen[name] = true
        end

        if type(change) == "table" then
            changes[#changes + 1] = change
        end
        results[i] = { change ~= nil, why }
    end

    if #changes > 0 then
        commit(changes)
    end
    for i, r in ipairs(results) do
        answer(i, r[1], L[r[2]])
    end

    return #changes
end

--- (1.1.0) What Config.setRole and Config.setGroup would do, without
--- doing it: a change ({ key, item }), true for nothing to send, or nil
--- and why. CommunityImport's Check.
function Config.roleChange(name, role)
    ensureLoaded()

    local change, why = Raid.roleChange(name, role, ns.me())

    return change, L[why]
end

function Config.groupChange(id, def, expected)
    ensureLoaded()

    local change, why = Raid.groupChange(id, def, expected, ns.me())

    return change, L[why]
end

--- (1.1.0) Is id a forevercommunity.org event id an E may keep? And why
--- a site signup is refused where its player signed up in game.
Config.siteOk     = Raid.siteOk
Config.OWN_SIGNUP = Raid.OWN_SIGNUP

--- The Guild Master's "remove all": perms back to the defaults, and every
--- group, role, bounty and excommunication gone, on every client that
--- takes these perms.
function Config.resetAll(cb)
    cb = cb or noop
    ensureLoaded()

    local me = ns.me()
    local ok, reason = mayAuthor(PERMS, me)
    if not ok then
        return fail(cb, reason)
    end

    -- Past every item we hold or hold aside, so all of them are covered.
    local t = stampAfter(items[PERMS], PERMS)
    for _, item in pairs(items) do
        if item.t >= t then
            t = item.t + 1
        end
    end
    -- Held ones too, for keys we hold nothing on: one would otherwise come
    -- back the moment its author gained the right.
    for _, h in pairs(held) do
        if h.item.t >= t then
            t = h.item.t + 1
        end
    end

    local item = normalize(PERMS, { ownRole = true, resetAt = t, by = me, t = t }, false)
    commit({ { key = PERMS, item = item } })
    cb(true)

    return true
end

--- When and by whom things were last changed, for the Guild Manager's
--- storage view: { perms = { t, by }, groups = { [id] = { t, by,
--- deleted } }, roles = n, bounties = n (posted, live), claims = n
--- (live), verdicts = n, excoms = n (on the list, ended or not), events
--- = n (raid events not deleted, cancelled ones included), cancelled =
--- n, signups = n, lineup = n (confirmed or benched), records = n
--- (attendance records), finals = n (finalized), links = n (alt links),
--- lootSessions = n, drops = n (in those sessions), lootEdits = n, audits
--- = n, threshold = the quality set (nil: none, Rare), attunements = n
--- (characters), professions = n (not dropped), requests = n (craft
--- requests), requestsOpen = n, craftClaims = n (not withdrawn), bankTabs
--- = n (bank tabs held), bankGold = { t, by, gold } (nil: none), newest
--- = { t, by } }.
function Config.stamps()
    ensureLoaded()

    local out = {
        perms = nil, groups = {}, roles = 0, bounties = 0, claims = 0, verdicts = 0, excoms = 0, newest = nil,
        events = 0, cancelled = 0, signups = 0, lineup = 0, records = 0, finals = 0, links = 0,
        lootSessions = 0, drops = 0, lootEdits = 0, audits = 0, threshold = nil, attunements = 0, professions = 0,
        requests = 0, requestsOpen = 0, craftClaims = 0, bankTabs = 0, bankGold = nil,
    }

    for key, item in pairs(items) do
        local kind, which = keyKind(key)

        if kind == "P" then
            out.perms = { t = item.t, by = item.by }
        elseif kind == "G" then
            out.groups[which] = { t = item.t, by = item.by, deleted = item.deleted == true }
        elseif kind == "R" and item.role then
            out.roles = out.roles + 1
        elseif kind == "B" and not item.removed then
            out.bounties = out.bounties + 1
        elseif kind == "H" and not item.withdrawn then
            out.claims = out.claims + 1
        elseif kind == "V" then
            out.verdicts = out.verdicts + 1
        elseif kind == "X" and not item.lifted then
            out.excoms = out.excoms + 1
        elseif kind == "E" and not item.removed then
            out.events = out.events + 1
            if item.cancelled then
                out.cancelled = out.cancelled + 1
            end
        elseif kind == "N" then
            out.signups = out.signups + 1
        elseif kind == "M" and item.lane ~= "-" then
            out.lineup = out.lineup + 1
        elseif kind == "W" then
            out.records = out.records + 1
        elseif kind == "F" and item.final then
            out.finals = out.finals + 1
        elseif kind == "L" then
            out.links = out.links + 1
        elseif kind == "D" then
            out.lootSessions = out.lootSessions + 1
            out.drops = out.drops + #item.drops
        elseif kind == "U" then
            out.lootEdits = out.lootEdits + 1
        elseif kind == "Z" then
            out.audits = out.audits + 1
        elseif kind == "Q" then
            out.threshold = item.quality
        elseif kind == "T" then
            out.attunements = out.attunements + 1
        elseif kind == "S" and not item.removed then
            out.professions = out.professions + 1
        elseif kind == "O" then
            out.requests = out.requests + 1
            if item.state == "o" then
                out.requestsOpen = out.requestsOpen + 1
            end
        elseif kind == "I" and not item.withdrawn then
            out.craftClaims = out.craftClaims + 1
        elseif kind == "K" and which == "g" then
            out.bankGold = { t = item.t, by = item.by, gold = item.gold }
        elseif kind == "K" then
            out.bankTabs = out.bankTabs + 1
        end

        -- A tie goes to the greater name, as in newer(): every client
        -- names the same author whatever order pairs() walks in.
        if not out.newest or item.t > out.newest.t or (item.t == out.newest.t and item.by > out.newest.by) then
            out.newest = { t = item.t, by = item.by }
        end
    end

    return out
end

--- Items refused and held aside, for /fg comms: { { key, by, why } },
--- at most limit of them, by key.
function Config.heldReport(limit)
    local out = {}

    for _, key in ipairs(sortedKeys(held)) do
        if #out >= (limit or 5) then
            break
        end

        local h = held[key]
        local _, why = mayAuthor(key, h.item.by, h.item)
        if h.wait then
            why = Raid.WAIT_ROSTER
        end
        out[#out + 1] = { key = key, by = h.item.by, why = why and L[why] or "?" }
    end

    return out, heldCount
end

--- Has this client heard the guild's copy, or waited long enough after
--- asking (since its Y left) to know there was nothing to hear? false:
--- still finding out.
function Config.synced()
    ensureLoaded()

    if next(items) ~= nil or heardAny then
        return true
    end

    asking.look()

    return asking.sentAt ~= nil and GetTime() - asking.sentAt >= SYNCED_AFTER
end

--- Has this session's first compare had time for its answers, counted
--- from when its Y left (see NOTICES in the header)? Claims and verdicts
--- wait for it, and so do the notices Bounty.lua prints at login.
--- Config.synced is not enough: it is true for any saved copy.
function Config.compared()
    asking.look()

    return asking.firstSentAt ~= nil and GetTime() - asking.firstSentAt >= SYNCED_AFTER
end

--- Compare our copy with everyone online (Y). False if nothing was sent.
--- Comms.refresh calls it: the Refresh button, /fg refresh, and
--- joining a guild mid-session.
-- 1.9.35: Prepare full comparisons incrementally even when fighting.
-- Never calculate all 16 bucket digests on the event handler's stack.
Raid.compareWorker = nil
function Config.request()
    ensureLoaded()
    if not IsInGuild() or not (ns.Comms and ns.Comms.sendLarge) then
        return false
    end
    if Raid.compareWorker then return false end
    if askedAt and GetTime() - askedAt < ASK_REPEAT then
        return false
    end

    local requestedAt, guild = GetTime(), ns.guildKey()
    askedAt = requestedAt
    local thread = coroutine.create(function()
        local parts = {}
        for b = 0, BUCKETS - 1 do
            -- digestOf can yield while rebuilding an invalidated digest;
            -- also yield between buckets even when cached.
            parts[#parts + 1] = hex8(digestOf(b))
            if b % 2 == 1 then coroutine.yield() end
        end
        if guild ~= ns.guildKey() or not ns.Access.allowed() then return end
        sentBack = {}
        stats.asked = stats.asked + 1
        local item = send("Y", table.concat(parts))
        if item then
            asking.queued[#asking.queued + 1] = item
        end
        -- Compare timers start after the packet actually leaves, just as
        -- before. Messaging lockdown and rate limits remain unchanged.
        local function watch()
            if item and not item.done then
                C_Timer.After(1, watch)
                return
            end
            C_Timer.After(SYNCED_AFTER, ns.notify)
            C_Timer.After(ASK_WINDOW, ns.notify)
        end
        watch()
    end)
    local worker = { thread = thread, guild = guild }
    Raid.compareWorker = worker
    local function step()
        if Raid.compareWorker ~= worker then return end
        if guild ~= ns.guildKey() or not ns.Access.allowed() then
            Raid.compareWorker = nil
            if askedAt == requestedAt then askedAt = nil end
            return
        end
        local started = ns.Performance.begin()
        if ns.Performance.inCombat() then Raid.combatFlow.compare = Raid.combatFlow.compare + 1 end
        local ok, err = coroutine.resume(thread)
        ns.Performance.finish("Config request prepare", started)
        if not ok then
            if askedAt == requestedAt then askedAt = nil end
            local handler = geterrorhandler and geterrorhandler()
            if handler then handler(err) end
        end
        if not ok or coroutine.status(thread) == "dead" then
            Raid.compareWorker = nil
        else
            Raid.scheduleSync(step, "compare")
        end
    end
    Raid.scheduleSync(step, "compare")
    return true
end

--- Listen for received items taken into the copy: fn(key, before,
--- after, live). before: the item it replaced, or nil; live: it came in
--- a change (C), rather than an answer to a compare or a retry of an
--- item held aside since. Called once the whole message is in.
function Config.onTaken(fn)
    if type(fn) == "function" then
        takenHooks[#takenHooks + 1] = fn
    end
end

--- Listen for the same, a message at a time: fn(events), each { key,
--- before, after, live }, in the order taken, after every onTaken
--- listener has heard them. Never empty; read it, never change it. For
--- notices grouped one line per change (Repeat weekly sends eight
--- events in one).
function Config.onTakenBatch(fn)
    if type(fn) == "function" then
        Raid.batchHooks[#Raid.batchHooks + 1] = fn
    end
end

--- Listen for a remove all: fn(resetAt), once the copy holds perms with
--- a later resetAt than it held before, received or our own (the Guild
--- Master's Remove all). What it covered is gone by then; an alt link is
--- the character's to publish again.
function Config.onReset(fn)
    if type(fn) == "function" then
        Raid.resetHooks[#Raid.resetHooks + 1] = fn
    end
end

-- Deprecated in INNOMINATE 1.9.9: bounty and exclusion subsystems have
-- been removed, including their guild-wide records and event listeners.
-- Local loot/raid/craft data remains unchanged.
-- Keep the general item-pruning helper used by other subsystems.
local function pruneNow()
    if Raid.pruneIfDue() then
        changed()
    end
end

-- ---------------------------------------------------------------------
-- Raid events, signups, the lineup, attendance, alt links
--
-- The layer Raids.lua, Attendance.lua and Alts.lua build on (FOR THE
-- RAID MODULES in the header). They keep every rule of their own (an
-- event open, cancelled or over; a signup late; whom it brings; how
-- many events), read the items through Config.item and Config.each, and
-- write through Config.put, which checks only what every receiver
-- checks.
-- ---------------------------------------------------------------------

function Raid.deepCopy(value)
    if type(value) ~= "table" then
        return value
    end

    local out = {}
    for k, v in pairs(value) do
        out[k] = Raid.deepCopy(v)
    end

    return out
end

--- The key of a raid event (E), a signup for it (N, by the character), a
--- lineup place in it (M, by the player), an attendance record of it (W,
--- by the recorder), its final (F), and a character's alt link (L). A
--- name may come with its realm or without: the key holds it without.
--- nil for an id that isn't an event id, or a name that isn't a string.
function Config.eventKey(id)
    return idParts(id) and Raid.eventKey(id) or nil
end

function Config.signupKey(id, char)
    return (idParts(id) and type(char) == "string") and Raid.signupKey(id, char) or nil
end

function Config.musterKey(id, player)
    return (idParts(id) and type(player) == "string") and Raid.musterKey(id, player) or nil
end

function Config.recordKey(id, recorder)
    return (idParts(id) and type(recorder) == "string") and Raid.recordKey(id, recorder) or nil
end

function Config.finalKey(id)
    return idParts(id) and Raid.finalKey(id) or nil
end

function Config.linkKey(char)
    return type(char) == "string" and Raid.linkKey(char) or nil
end

--- What a key holds: kind ("P", "G", "R", "B", "H", "V", "X", "E", "N",
--- "M", "W", "F", "L"), which (the id, or the name), who (for H, V, N, M
--- and W the name without realm); nil for anything else.
function Config.keyKind(key)
    if type(key) ~= "string" then
        return nil
    end

    return keyKind(key)
end

--- n (1 to 40; 1 when nil) new raid event ids for ns.me(), as a list:
--- <created>.<hhhh>, created now or a second or more after it (past the
--- last remove all), each one held nowhere here, nor held aside, nor
--- handed out before in this session, so the calls before a commit never
--- clash. An empty list while our own full name isn't known (the roster
--- unread): an id names its creator for good.
function Config.newEventIds(n)
    ensureLoaded()

    local me, out = ns.me(), {}
    if not ns.Store.member(me) then
        return out
    end

    n = math.max(1, math.min(math.floor(tonumber(n) or 1), Raid.NEW_IDS))
    local digits = posterHash(me)
    local created = math.max(ns.now(), resetAt() + 1)

    while #out < n do
        local id = ("%d.%s"):format(created, digits)
        local key = Raid.eventKey(id)
        if not items[key] and not held[key] and not Raid.issued[id] then
            Raid.issued[id] = true
            out[#out + 1] = id
        end
        created = created + 1
    end

    return out
end

--- A copy of the item held for key, or nil (what is gone dropped first).
function Config.item(key)
    ensureLoaded()

    if type(key) ~= "string" then
        return nil
    end
    pruneNow()

    return Raid.deepCopy(items[key])
end

--- fn(key, item, which, who) for every item held of kind ("E", "N", "M",
--- "W", "F", "L"; "R", "B", "H", "V", "X" work too), in key order; with
--- id, only those of that raid event (for E and F, that one). What is
--- gone is dropped first. The items are the live ones: read them, never
--- change them, and copy what is kept. fn may put: the keys are taken
--- before the first call. Returns how many there were.
--- 2.0.1's kinds too ("D", "U", "Z", "Q", "T", "S", "O", "I", "K"): with id a
--- loot session's id, its session (D), its edits (U) or its audit
--- entries (Z); a request's id, the request (O) or its claims (I); a
--- character's name without realm, its attunements (T) or professions
--- (S), or a bank tab's number ("1" to "8", or "g" for the gold; K).
--- which and who are keyKind's (Config.keyKind).
-- v1.9.25: keep a sorted key index per kind, like ForeverGuild's
-- Raid.kindKeys; never persist it. Invalidation happens for every edit,
-- expired record, guild switch, and bulk adoption.
function Raid.kindKeys(kind, id)
    local cache = Raid.readCache
    local entry = cache.kinds[kind]
    if not entry then
        local keys = {}
        local prefix = kind .. ":"
        for key in pairs(items) do
            if (key:sub(1, #prefix) == prefix or (key == kind and Raid.More.EXACT[kind]))
                and keyKind(key) == kind then
                keys[#keys + 1] = key
            end
        end
        table.sort(keys)
        entry = { all = keys, byId = {} }
        cache.kinds[kind] = entry
        cache.stats.kindBuilds = cache.stats.kindBuilds + 1
    else
        cache.stats.kindHits = cache.stats.kindHits + 1
    end
    if id == nil then return entry.all end
    local picked = entry.byId[id]
    if picked then return picked end
    local prefix = kind .. ":" .. tostring(id)
    if kind ~= "E" and kind ~= "F" and kind ~= "B" and not Raid.More.EXACT[kind] then
        prefix = prefix .. ":"
    end
    picked = {}
    for _, key in ipairs(entry.all) do
        if key:sub(1, #prefix) == prefix or (key == kind and Raid.More.EXACT[kind]) then
            local _, which = keyKind(key)
            if which == id then picked[#picked + 1] = key end
        end
    end
    entry.byId[id] = picked
    return picked
end

function Config.each(kind, fn, id)
    ensureLoaded()
    if type(kind) ~= "string" or type(fn) ~= "function" then return 0 end
    pruneNow()
    local keys = Raid.kindKeys(kind, id)
    for i = 1, #keys do
        local key = keys[i]
        local item = items[key]
        if item then
            local _, which, who = keyKind(key)
            fn(key, item, which, who)
        end
    end
    return #keys
end

-- Revision for read-only consumers. It changes after any configuration
-- mutation (including a reset and a guild switch), not on UI refresh.
function Config.dataRevision()
    ensureLoaded()
    pruneNow()
    return Raid.performanceRevision or 0
end

function Config.cacheStats()
    return Raid.readCache.stats
end

function Config.resetCacheStats()
    local stats = Raid.readCache.stats
    stats.kindBuilds, stats.kindHits = 0, 0
    stats.pruneChecks, stats.pruneSkipped = 0, 0
end

--- One edit of ours, made ready to commit: the item as normalize makes
--- it, with what is ours to fill in (Config.putMany says what), checked
--- as a receiver checks it; or nil and why. nil and nothing when it is
--- what we hold already (by an author who still passes): nothing to send.
function Raid.prepare(key, raw, me)
    local kind, which = keyKind(key)
    if Raid.More.KINDS[kind] then
        return Raid.More.prepare(key, kind, which, raw, me)
    end
    if not (kind and (Raid.OF_EVENT[kind] or kind == "L")) then
        return nil, Raid.BAD_ITEM
    end

    -- Who may write it is the key's and the rights' to say (another
    -- character's signup, a record of someone else's, no Raid leader
    -- right), before anything in it is looked at: but for a signup's
    -- via, which says whose it may be (1.1.0).
    local may, whyNot = mayAuthor(key, me, { via = raw.via })
    if not may then
        return nil, whyNot
    end

    local current = items[key]
    local item = {}
    for k, v in pairs(raw) do
        item[k] = v
    end

    -- Past what we hold and the last remove all; never before the event.
    local t = stampAfter(current, key)
    local created = Raid.OF_EVENT[kind] and idParts(which)
    if created and t < created then
        t = created
    end
    item.t, item.by = t, me

    if kind == "E" then
        if item.creator == nil then
            item.creator = current and current.creator or me
        end
        -- (1.1.0) An edit made in game keeps the site's id.
        if item.site == nil and current then
            item.site = current.site
        end
    elseif kind == "N" then
        if item.char == nil then
            item.char = me
        end
        -- When it first said coming, tentative or late, kept through every
        -- edit after.
        if item.signed == nil then
            item.signed = (current and current.signed) or (item.status ~= "n" and t or nil)
        end
    elseif kind == "W" then
        if item.recorder == nil then
            item.recorder = me
        end
    elseif kind == "F" then
        -- Its start is set once.
        if current then
            item.at = current.at
        end
    elseif kind == "L" then
        if item.name == nil then
            item.name = me
        end
    end

    local norm = normalize(key, item, false)
    if not norm then
        return nil, Raid.BAD_ITEM
    end

    if gone(key, norm) then
        return nil, Raid.GONE_ITEM
    end

    -- (1.1.0) A player's own signup is never replaced by one imported
    -- for them: no client would take it (newer).
    if norm.via and current and not current.via then
        return nil, Raid.OWN_SIGNUP
    end

    -- The same as we hold, by an author every client still takes: a new
    -- stamp would only send it round again.
    if current and mayAuthor(key, current.by, current) then
        local mineT, mineBy = norm.t, norm.by
        norm.t, norm.by = current.t, current.by
        local same = encodeItem(key, norm) == encodeItem(key, current)
        norm.t, norm.by = mineT, mineBy

        if same then
            return nil
        end
    end

    return norm
end

--- Raid.prepare's part for 2.0.1's kinds: the same steps. Filled in: by
--- and t (past what we hold and the last remove all, never before the
--- session's or request's created, nor an audit entry's own moment); the
--- author's own name (looter, author, name, requester, crafter) is by
--- (normalize). Two rules of put's own, never checked on receipt: an
--- audit entry is written once (none held or held aside for its key),
--- and a member has at most OPEN craft requests open.
function Raid.More.prepare(key, kind, which, raw, me)
    local More = Raid.More
    local may, whyNot = mayAuthor(key, me)
    if not may then
        return nil, whyNot
    end

    local current = items[key]
    if kind == "Z" and (current or held[key]) then
        return nil, More.WRITTEN
    end

    local item = {}
    for k, v in pairs(raw) do
        item[k] = v
    end

    local t = stampAfter(current, key)
    local floor = More.familyOf(kind, which)
    if kind == "Z" then
        floor = select(5, keyKind(key))
    end
    if floor and t < floor then
        t = floor
    end
    item.t, item.by = t, me
    -- A bank tab is always as we saw it just now.
    if kind == "K" then
        item.who, item.at = me, t
    end

    local norm = normalize(key, item, false)
    if not norm then
        return nil, Raid.BAD_ITEM
    end

    if gone(key, norm) then
        return nil, More.CRAFT[kind] and More.GONE_CRAFT or More.GONE_LOOT
    end

    -- Open requests: those held for us, not gone, and this save's own.
    if kind == "O" and norm.state == "o" and not (current and current.state == "o") then
        local open = More.batchOpen or 0
        for k, it in pairs(items) do
            local kk, _, whose = keyKind(k)
            if kk == "O" and whose == bare(me) and it.state == "o" and not gone(k, it) then
                open = open + 1
            end
        end
        if open >= More.OPEN then
            return nil, More.TOO_MANY_OPEN
        end
        More.batchOpen = (More.batchOpen or 0) + 1
    end

    -- (Not a bank tab: it says when it was seen, so it is never the same.
    -- GuildBank.lua decides what is worth sending.)
    if kind ~= "K" and current and mayAuthor(key, current.by, current) then
        local mineT, mineBy = norm.t, norm.by
        norm.t, norm.by = current.t, current.by
        local same = encodeItem(key, norm) == encodeItem(key, current)
        norm.t, norm.by = mineT, mineBy

        if same then
            return nil
        end
    end

    return norm
end

--- The first stamp from max(now, from, the last remove all + 1) whose key
--- (keyOf(stamp)) is held nowhere here, nor held aside, nor handed out
--- before this session: stamp, key. A key's stamp names it for good.
function Raid.More.fresh(keyOf, from)
    local More = Raid.More
    local s = math.max(ns.now(), tonumber(from) or 0, resetAt() + 1)

    while true do
        local key = keyOf(s)
        if not key then
            return nil
        end
        if not items[key] and not held[key] and not More.issued[key] then
            More.issued[key] = true

            return s, key
        end
        s = s + 1
    end
end

--- putMany with Comms' options: sendOpts as commit takes them.
function Raid.putAll(list, cb, sendOpts)
    cb = cb or noop
    ensureLoaded()

    if type(list) ~= "table" then
        return fail(cb, Raid.BAD_ITEM)
    end

    local me = ns.me()
    if not ns.Store.member(me) then
        return fail(cb, NOT_ON_ROSTER)
    end

    local changes, seen = {}, {}
    Raid.More.batchOpen = 0
    for _, entry in ipairs(list) do
        local key = type(entry) == "table" and (entry.key or entry[1]) or nil
        local raw = type(entry) == "table" and (entry.item or entry[2]) or nil
        if type(key) ~= "string" or type(raw) ~= "table" then
            return fail(cb, Raid.BAD_ITEM)
        end
        if seen[key] then
            return fail(cb, Raid.TWICE)
        end
        seen[key] = true

        local item, why = Raid.prepare(key, raw, me)
        if item then
            changes[#changes + 1] = { key = key, item = item }
        elseif why then
            return fail(cb, why)
        end
    end

    if #changes > 0 then
        commit(changes, sendOpts)
    end
    cb(true)

    return true
end

--- Our own edits of raid events (E), signups (N), lineup places (M),
--- attendance records (W), finals (F) and our alt link (L), as one change
--- (C) every client takes alike. list: { { key, item }, ... } (or {
--- key =, item = }); each item a table of fields as normalize takes them
--- (Config.lua's header, ITEMS), copied, never changed.
---
--- Filled in for each, as receivers would rebuild it:
---   by        ns.me(); t: past what we hold and the last remove all, and
---             for an event's parts never before the event's created
---   E         creator (the one held, else us); id and created from the
---             key; a deletion is { removed = true }
---   N         char (us), bring (the character itself when nil), signed
---             (the one held, else this t unless the status is n)
---   M         player, from the key
---   W         recorder (us)
---   F         at, once one is held (a final's start is set once)
---   L         name (us)
--- The author is checked first, as every receiver checks it (mayAuthor:
--- the Raid leader right, or the key's own character), so the reason
--- says who may; then the item is normalized (a field missing or out of
--- range refuses it), and refused if gone (wiped, past its horizon, its
--- event deleted). An entry that is what we hold already, by an author
--- who still passes, is left out. All or nothing: cb(false, why) with
--- nothing sent, or every change in one message, then cb(true). Returns
--- ok, why. Only these six kinds, and 2.0.1's eight (FOR THE 2.0.1
--- MODULES in the header: loot sessions D, loot edits U, audit entries
--- Z, the threshold Q, attunements T, professions S, craft requests O,
--- claims I): anything else is refused (the raid groups, roles, bounties
--- and the list keep their own calls).
--- opts (optional): { urgent = false } queues the change behind what
--- already waits to go (an attendance record), rather than in front.
function Config.putMany(list, cb, opts)
    opts = type(opts) == "table" and opts or {}

    return Raid.putAll(list, cb, { urgent = opts.urgent })
end

--- One edit, as putMany. opts (optional): { urgent = false } as there;
--- { replace = true }: at most one message for this key in Comms' queue,
--- a newer put replacing one still waiting to go, whole or in part (an
--- attendance record, committed again while messaging lockdown holds the
--- last copy).
function Config.put(key, item, cb, opts)
    opts = type(opts) == "table" and opts or {}

    return Raid.putAll({ { key, item } }, cb, {
        urgent = opts.urgent,
        slot = opts.replace and ("C:" .. tostring(key)) or nil,
    })
end

-- Lite 1.10.1: repeat only this character's existing, authorized alt link.
-- In 1.10.0 a local L was sometimes marked as "published" even though
-- pauseTransfersWhenHidden prevented the actual C packet from leaving.
-- A compact rebroadcast makes peers missing this link converge without
-- editing timestamps, resending whole buckets or turning on background jobs.
function Config.announceOwnLink()
    if ns.NetworkControl and not ns.NetworkControl.canSend() then return false end
    ensureLoaded()
    local me = ns.me()
    local key = me and Config.linkKey(me)
    local item = key and items[key]
    if not item or not ns.Access.allowed() or not IsInGuild()
        or not sameName(item.by, me) or not mayAuthor(key, item.by, item) then
        return false
    end
    return send("C", encodeItem(key, item), true, "ALT:" .. key) ~= nil
end

-- ---------------------------------------------------------------------
-- Loot, attunements, professions, craft requests (2.0.1)
--
-- The layer Loot.lua, Attunements.lua and Professions.lua build on (FOR
-- THE 2.0.1 MODULES in the header): keys, fresh ids, and the bitsets.
-- Read through Config.item and Config.each, written through Config.put
-- and Config.putMany, as the raid modules are.
-- ---------------------------------------------------------------------

--- What the shared copy holds of them at most, and how long: read it,
--- never change it.
Config.limits = {
    lootKeep = Raid.More.LOOT_KEEP, craftKeep = Raid.More.CRAFT_KEEP, drops = Raid.More.DROPS,
    bosses = Raid.More.BOSSES, bossName = Raid.More.BOSS_NAME, reason = Raid.More.REASON,
    threshold = Raid.More.THRESHOLD, attunementBits = Raid.More.ATTUNE_BITS, recipeBits = Raid.More.RECIPE_BITS,
    extra = Raid.More.EXTRA, cooldowns = Raid.More.COOLDOWNS, cooldownMax = Raid.More.COOLDOWN_MAX,
    skill = Raid.More.SKILL_MAX, qty = Raid.More.QTY, tip = Raid.More.TIP, note = Raid.More.CRAFT_NOTE,
    openRequests = Raid.More.OPEN, bankTabs = Raid.More.BANK_TABS, bankSlots = Raid.More.BANK_SLOTS,
    bankCount = Raid.More.BANK_COUNT, bankName = Raid.More.BANK_NAME, bankGold = Raid.More.BANK_GOLD,
}

--- A key made from parts, if it is a key of that kind; else nil.
function Raid.More.keyIf(kind, key)
    return (type(key) == "string" and keyKind(key) == kind) and key or nil
end

--- A loot session's id from its created stamp and its looter (full name
--- or without realm), and a craft request's from its created and its
--- requester: "<created>:<name without realm>"; nil if not one.
function Config.lootId(created, looter)
    created = tonumber(created)
    local id = type(looter) == "string" and isInt(created, 1, 1e12) and ("%d:%s"):format(created, bare(looter))

    return (id and Raid.More.idParts(id)) and id or nil
end

Config.requestId = Config.lootId

--- created, name (without realm) of a session's or request's id, or nil.
function Config.splitId(id)
    return Raid.More.idParts(id)
end

--- The keys (nil when a part isn't one). sid: a session's id, rid: a
--- request's; ref: a drop's ("1" to "150", or a drop id); at: an audit
--- entry's moment; prof: a skill line id; names full or without realm.
function Config.lootKey(sid)
    return Raid.More.keyIf("D", "D:" .. tostring(sid))
end

function Config.lootEditKey(sid, ref)
    return Raid.More.keyIf("U", ("U:%s:%s"):format(tostring(sid), tostring(ref)))
end

function Config.auditKey(sid, ref, at, author)
    return type(author) == "string" and isInt(tonumber(at), 1, 1e12)
        and Raid.More.keyIf("Z", ("Z:%s:%s:%d:%s"):format(tostring(sid), tostring(ref), tonumber(at), bare(author))) or nil
end

function Config.thresholdKey()
    return "Q"
end

function Config.attunementKey(char)
    return type(char) == "string" and Raid.More.keyIf("T", "T:" .. bare(char)) or nil
end

function Config.professionKey(char, prof)
    return (type(char) == "string" and isInt(tonumber(prof), 1, Raid.More.PROF_MAX))
        and Raid.More.keyIf("S", ("S:%s:%d"):format(bare(char), tonumber(prof))) or nil
end

function Config.requestKey(rid)
    return Raid.More.keyIf("O", "O:" .. tostring(rid))
end

--- A bank tab's key (1 to 8) and the gold's.
function Config.bankKey(tab)
    tab = tonumber(tab)

    return (tab and isInt(tab, 1, Raid.More.BANK_TABS)) and ("K:%d"):format(tab) or nil
end

function Config.bankGoldKey()
    return "K:g"
end

--- A bank tab's icon as the item keeps it (a file id, or the name of one
--- in Interface\Icons), nil for none, false when it isn't one.
function Config.bankIcon(value)
    return Raid.More.bankIcon(value)
end

function Config.craftClaimKey(rid, crafter)
    return type(crafter) == "string" and Raid.More.keyIf("I", ("I:%s:%s"):format(tostring(rid), bare(crafter))) or nil
end

--- A new loot session's id for ns.me(), opened now (or a second or more
--- after: past the last remove all, held nowhere, never handed out
--- before this session). nil while our own full name isn't known.
function Config.newLootSession()
    ensureLoaded()
    local me = ns.me()
    if not ns.Store.member(me) then
        return nil
    end

    local s = Raid.More.fresh(function(stamp) return Config.lootKey(Config.lootId(stamp, me)) end)

    return s and Config.lootId(s, me)
end

--- A new craft request's id for ns.me(), as newLootSession.
function Config.newRequest()
    ensureLoaded()
    local me = ns.me()
    if not ns.Store.member(me) then
        return nil
    end

    local s = Raid.More.fresh(function(stamp) return Config.requestKey(Config.requestId(stamp, me)) end)

    return s and Config.requestId(s, me)
end

--- A ref for a drop a Raid leader adds to session sid (a missed drop):
--- "<created>.<hhhh>", the hash of ns.me()'s name, its edit's key held
--- nowhere. nil while our own full name isn't known, or sid isn't one.
function Config.newDropRef(sid)
    ensureLoaded()
    local me = ns.me()
    local made = Raid.More.idParts(sid)
    if not ns.Store.member(me) or not made then
        return nil
    end

    local digits = posterHash(me)
    local s = Raid.More.fresh(function(stamp)
        return Config.lootEditKey(sid, ("%d.%s"):format(stamp, digits))
    end, made)

    return s and ("%d.%s"):format(s, digits)
end

--- A new audit entry's key for ns.me() about drop ref of session sid,
--- written now (or a second or more after), held nowhere. nil as above.
function Config.newAuditKey(sid, ref)
    ensureLoaded()
    local me = ns.me()
    local made = Raid.More.idParts(sid)
    if not ns.Store.member(me) or not made then
        return nil
    end

    local _, key = Raid.More.fresh(function(stamp) return Config.auditKey(sid, ref, stamp, me) end, made)

    return key
end

--- The guild's loot threshold: the quality (0 poor ... 3 rare, 4 epic,
--- 5 legendary) at and above which drops are recorded, Rare (3) when no
--- Raid leader has set one; and a copy of the item, or nil.
function Config.lootThreshold()
    local q = Config.item("Q")

    return q and q.quality or Raid.More.THRESHOLD, q
end

--- The message the Addon Audit whispers to a member asked to get the
--- addon (1.3.6): the Guild Master's, or this client's default (in its
--- language) when none is set; then whether it is the default, and the
--- item or nil.
Config.ASK_MAX = Raid.More.ASK_MAX

function Config.addonAsk()
    local a = Config.item("A")
    if a and a.text ~= "" then
        return a.text, false, a
    end

    return L[Raid.ASK_DEFAULT], true, a
end

--- The Guild Master sets the message; empty, or the default's words,
--- goes back to the default. Saved at once, and sent to everyone online.
function Config.setAddonAsk(text, cb)
    cb = cb or noop
    ensureLoaded()

    local ok, reason = mayAuthor("A", ns.me())
    if not ok then
        return fail(cb, reason)
    end

    text = ns.Store.cleanMessage(text, Raid.More.ASK_MAX)
    if text == L[Raid.ASK_DEFAULT] or text == Raid.ASK_DEFAULT then
        text = ""
    end

    -- Unchanged, or the default with none set: nothing to send (a client
    -- before 1.3.6 can't hold one, so one made for nothing would keep its
    -- bucket different from theirs).
    local a = items.A
    if (a and a.text or "") == text then
        cb(true)

        return true
    end

    return Config.put("A", { text = text }, cb)
end

--- Bitsets (an attunement set's done and known, a profession's known
--- recipes): bits(value, maxBits) the clean digits from a list or set of
--- 1-based indexes (or digits), nil if not one; bitSet(bits, i); bitList
--- (bits) -> the indexes, in order.
function Config.bits(value, maxBits)
    return Raid.More.bits(value, tonumber(maxBits) or Raid.More.RECIPE_BITS)
end

function Config.bitSet(bits, i)
    return Raid.More.bitSet(bits, i)
end

function Config.bitList(bits)
    return Raid.More.bitList(bits)
end

--- What the copy weighs on the wire: { total = bytes, [kind] = bytes }
--- for every kind held, each item's wire form and its separator. Roughly
--- what a first install is sent (each answer adds a short header).
function Config.sizes()
    ensureLoaded()
    pruneNow()

    local out = { total = 0 }
    for key, item in pairs(items) do
        local kind = keyKind(key)
        if kind then
            local n = #encodeItem(key, item) + 1
            out[kind] = (out[kind] or 0) + n
            out.total = out.total + n
        end
    end

    return out
end

--- Store.fold, for callers that have Config at hand.
function Config.fold(s)
    return fold(s)
end

--- Counts for /fg comms and the minimap: { open, pending, claimed,
--- waiting (claims waiting for approval), excomActive, excomEnded,
--- raidsUpcoming (raid events not cancelled and not over: started ones
--- included), raidsPast (over), raidsCancelled }.
function Config.summary()
    local out = {
        open = 0, pending = 0, claimed = 0, waiting = 0, excomActive = 0, excomEnded = 0,
        raidsUpcoming = 0, raidsPast = 0, raidsCancelled = 0,
    }

    for _, b in ipairs(Config.bounties()) do
        out[b.status] = out[b.status] + 1
        out.waiting = out.waiting + #b.pending
    end

    for _, e in ipairs(Config.excoms()) do
        if e.active then
            out.excomActive = out.excomActive + 1
        else
            out.excomEnded = out.excomEnded + 1
        end
    end

    local now = ns.now()
    Config.each("E", function(_, e)
        if e.removed then
            return
        elseif e.cancelled then
            out.raidsCancelled = out.raidsCancelled + 1
        elseif e.at + e.dur * 60 < now then
            out.raidsPast = out.raidsPast + 1
        else
            out.raidsUpcoming = out.raidsUpcoming + 1
        end
    end)

    return out
end

-- ---------------------------------------------------------------------
-- Cooperative processing of large Config answers (1.9.28 scheduler).
--
-- A long "A" packet can contain hundreds of records. Running decodeAll
-- and take entirely inside one CHAT_MSG_ADDON event causes visible hitches
-- even though average FPS is unchanged. Serialize answer processing and
-- yield after small record batches. Changes still use the original version
-- and author checks; messages aren't silently discarded.
-- ---------------------------------------------------------------------
Raid.cpuAnswerQueue = { jobs = {}, head = 1, tail = 0, active = false, thread = nil,
    duplicate = 0, peak = 0, bytes = 0, peakBytes = 0, processed = 0,
    errors = 0, maxWait = 0, pendingBySender = {},
    enqueued = 0, slices = 0,
    -- v1.9.28: all measurements below are local only (never put on wire).
    ticks = 0, budgetStops = 0, maxTickMs = 0, maxSliceMs = 0,
    peakSteps = 0, longSlices = 0, completeDuringTick = 0 }

-- A timer callback is allowed several SMALL coroutine resumes, but the
-- combined work has a soft upper bound. This improves throughput without
-- running an arbitrarily long queue of records on one WoW frame.
-- An individual synchronous decode/accept call cannot be preempted, so
-- a single unusually expensive record can still exceed this soft budget.
Raid.answerFrameBudgetMs = 1.75
Raid.answerMaxResumes = 1
Raid.answerLongSliceMs = 3.0
function Raid.answerClockMs()
    if type(debugprofilestop) == "function" then return debugprofilestop() end
    return GetTime() * 1000
end
function Raid.forgetPendingAnswer(q, job)
    if not job then return end
    local bySender = q.pendingBySender[job.sender]
    if bySender and bySender[job.payload] == job then
        bySender[job.payload] = nil
        if not next(bySender) then q.pendingBySender[job.sender] = nil end
    end
end
function Raid.resetAnswerQueue(q)
    q.jobs, q.head, q.tail = {}, 1, 0
    q.pendingBySender = {}
    q.active, q.thread, q.bytes = false, nil, 0
end
-- The shared Config scheduler controls historical answers continuously,
-- including in combat. One coroutine resume per turn, no post-combat burst.
function Raid.pumpAnswers()
    local q = Raid.cpuAnswerQueue
    if q.head > q.tail then
        Raid.resetAnswerQueue(q)
        return
    end
    local tickStarted = Raid.answerClockMs()
    local steps = 0
    local completions = 0
    while q.head <= q.tail and steps < Raid.answerMaxResumes do
        local job = q.jobs[q.head]
        if not job or job.guild ~= ns.guildKey() or not ns.Access.allowed() then
            if job then
                q.bytes = math.max(0, q.bytes - (job.payloadBytes or 0))
                Raid.forgetPendingAnswer(q, job)
            end
            q.jobs[q.head] = nil
            q.head, q.thread = q.head + 1, nil
        else
            if not q.thread then
                q.thread = coroutine.create(function()
                    onAnswer(job.payload, job.sender, job.channel)
                end)
            end
            local sliceStarted = Raid.answerClockMs()
            local started = ns.Performance.begin()
            if ns.Performance.inCombat() then Raid.combatFlow.answer = Raid.combatFlow.answer + 1 end
            local ok, err = coroutine.resume(q.thread)
            ns.Performance.finish("Config sync slice", started)
            local sliceMs = Raid.answerClockMs() - sliceStarted
            q.slices = q.slices + 1
            steps = steps + 1
            if sliceMs > q.maxSliceMs then q.maxSliceMs = sliceMs end
            if sliceMs >= Raid.answerLongSliceMs then q.longSlices = q.longSlices + 1 end
            if not ok then
                local handler = geterrorhandler and geterrorhandler()
                if handler then handler(err) end
            end
            if not ok or coroutine.status(q.thread) == "dead" then
                q.bytes = math.max(0, q.bytes - (job.payloadBytes or 0))
                q.processed = q.processed + 1
                completions = completions + 1
                if not ok then q.errors = q.errors + 1 end
                if job.enqueuedAt then
                    q.maxWait = math.max(q.maxWait, GetTime() - job.enqueuedAt)
                end
                Raid.forgetPendingAnswer(q, job)
                q.jobs[q.head] = nil
                q.head, q.thread = q.head + 1, nil
            end
        end
        -- Stop between resumptions. Never discard records to catch up.
        if Raid.answerClockMs() - tickStarted >= Raid.answerFrameBudgetMs then
            if q.head <= q.tail then q.budgetStops = q.budgetStops + 1 end
            break
        end
    end
    q.ticks = q.ticks + 1
    q.completeDuringTick = q.completeDuringTick + completions
    if steps > q.peakSteps then q.peakSteps = steps end
    local tickMs = Raid.answerClockMs() - tickStarted
    if tickMs > q.maxTickMs then q.maxTickMs = tickMs end
    if q.head > q.tail then
        Raid.resetAnswerQueue(q)
    else
        Raid.scheduleSync(Raid.pumpAnswers, "receive")
    end
end
function Raid.onAnswerSliced(payload, sender, channel)
    if not usableText(payload, sender, channel) then return end
    local q = Raid.cpuAnswerQueue
    local guild = ns.guildKey()
    -- Only identical pending packets from the same peer are redundant.
    -- Check the entire pending queue in O(1), not just its last 64 entries.
    local bySender = q.pendingBySender[sender]
    if not bySender then bySender = {}; q.pendingBySender[sender] = bySender end
    local old = bySender[payload]
    if old and old.guild == guild and old.channel == channel then
        q.duplicate = q.duplicate + 1
        return
    end
    q.tail = q.tail + 1
    q.enqueued = q.enqueued + 1
    local bytes = #payload
    local job = { payload = payload, sender = sender, channel = channel,
        guild = guild, payloadBytes = bytes, enqueuedAt = GetTime() }
    q.jobs[q.tail] = job
    bySender[payload] = job
    q.bytes = q.bytes + bytes
    q.peakBytes = math.max(q.peakBytes, q.bytes)
    q.peak = math.max(q.peak, q.tail - q.head + 1)
    if not q.active then
        q.active = true
        Raid.scheduleSync(Raid.pumpAnswers, "receive")
    end
end
function Config.answerQueueStats()
    local q = Raid.cpuAnswerQueue
    local oldest = q.jobs[q.head]
    local age = oldest and oldest.enqueuedAt and math.max(0, GetTime() - oldest.enqueuedAt) or 0
    -- Payload lengths, not exact heap usage. Constant-time, no queue traversal.
    -- The first nine values retain the old API; the new counters are
    -- local-only diagnostics, not communicated or persisted to guild DB.
    -- Keep the old positional diagnostics contract (paused, pause count).
    -- From 1.9.35 onward both are always zero: combat no longer stalls sync.
    return math.max(0, q.tail - q.head + 1), q.peak, q.duplicate,
        q.bytes, q.peakBytes, q.processed, q.maxWait, age, q.errors,
        q.enqueued, q.slices, 0, 0,
        q.ticks, q.budgetStops, q.maxTickMs, q.maxSliceMs,
        q.peakSteps, q.longSlices, q.completeDuringTick
end

-- ---------------------------------------------------------------------
-- Events and login
-- ---------------------------------------------------------------------

local function askAtLogin(tries)
    -- Answers checked against an empty roster are only held aside, but
    -- waiting a little for it saves trying them all again.
    if #ns.Store.members() == 0 and tries < ASK_TRIES then
        C_Timer.After(ASK_RETRY, function()
            askAtLogin(tries + 1)
        end)

        return
    end

    Config.request()
end

local function askLater(seq)
    C_Timer.After(ASK_EVERY + math.random() * ASK_JITTER, function()
        if seq ~= askSeq then
            return
        end

        -- Alone, there is nobody to compare with.
        if ns.Comms and ns.Comms.peers and next(ns.Comms.peers()) ~= nil then
            Config.request()
        end

        askLater(seq)
    end)
end

-- A new session: whatever was held belonged to the last one, and the
-- saved table is read afresh (ADDON_LOADED has just replaced ns.db).
ns.on("ADDON_LOADED", function(name)
    if name ~= ns.ADDON_NAME then
        return
    end

    items, loadedFor = {}, nil
    Raid.invalidateBounties()
    clearHeld()
    invalidate()
    Raid.issued, Raid.resetToTell = {}, nil
    Raid.More.issued = {}
end)

ns.on("PLAYER_GUILD_UPDATE", function()
    ensureLoaded()
end)

-- The roster or our rights changed: the guild may now be known, a held
-- item's author may now check out, and on the GM's client an item's
-- author may no longer.
--
-- (1.4.1) A round for item changes alone (ns.notifiedItemsOnly) skips
-- the check of every item's author when the copy, the perms and we are
-- the same as at the last check: what came since was checked as it came
-- in, and only the perms among the items decide who may author the
-- rest. The roster, the rank history and our rights notify plainly, and
-- check everything again. (It made 0.7 to 3 MB of garbage per round.)
Raid.checkedFor = {}
function Raid.performanceMaintenance(full)
    ensureLoaded()
    local c = Raid.checkedFor
    if full or c.items ~= items or c.perms ~= items[PERMS]
        or c.loaded ~= loadedFor or c.me ~= ns.me() then
        revalidate()
        c.items, c.perms, c.loaded, c.me = items, items[PERMS], loadedFor, ns.me()
    end
    retryHeld()
    adoptOrphans()
end
Raid.maintenancePending = false
Raid.maintenanceWorker = nil
Raid.maintenanceGuild = nil
function Raid.runMaintenanceSlice()
    if Raid.maintenanceWorker and Raid.maintenanceGuild ~= ns.guildKey() then
        -- A guild transition invalidates a coroutine's captured held/items.
        Raid.maintenanceWorker = nil
        Raid.performanceFull = true
    end
    if not Raid.maintenanceWorker then
        Raid.maintenanceGuild = ns.guildKey()
        local full = Raid.performanceFull
        Raid.performanceFull = nil
        Raid.maintenanceWorker = coroutine.create(function()
            Raid.performanceMaintenance(full)
        end)
    end
    if ns.Performance.inCombat() then
        Raid.combatFlow.maintenance = Raid.combatFlow.maintenance + 1
    end
    local ok, err = coroutine.resume(Raid.maintenanceWorker)
    if not ok then
        local handler = geterrorhandler and geterrorhandler()
        if handler then handler(err) end
    end
    if not ok or coroutine.status(Raid.maintenanceWorker) == "dead" then
        Raid.maintenanceWorker, Raid.maintenanceGuild = nil, nil
        if Raid.performanceFull ~= nil then
            -- A notification arrived during the worker; audit it next,
            -- retaining the full/partial flag and all held records.
            Raid.scheduleSync(Raid.runMaintenanceSlice, "maintenance")
        else
            Raid.maintenancePending = false
        end
    else
        -- retryHeld() yields on record boundaries. Keep the coroutine in
        -- the same Smooth Sync lane, not a new always-on timer.
        Raid.scheduleSync(Raid.runMaintenanceSlice, "maintenance")
    end
end
ns.onChange(function()
    -- Presence-only notifications require no Config audit.
    if ns.notifiedLightOnly and ns.notifiedLightOnly() then return end
    Raid.performanceFull = (Raid.performanceFull == true) or not ns.notifiedItemsOnly()
    -- 1.9.35: Coalesce even outside combat; perform one maintenance pass
    -- in the existing Smooth Sync scheduler. There is no combat gate or
    -- special catch-up after combat ends.
    if Raid.maintenancePending then return end
    Raid.maintenancePending = true
    Raid.scheduleSync(Raid.runMaintenanceSlice, "maintenance")
end)

ns.onReady(function()
    if not registered and ns.Comms and ns.Comms.on then
        registered = true
        ns.Comms.on("C", onChange)
        ns.Comms.on("Y", onAsk)
        ns.Comms.on("A", Raid.onAnswerSliced)
    end

    ensureLoaded()

    C_Timer.After(ASK_DELAY, function()
        askAtLogin(0)
    end)

    askSeq = askSeq + 1
    askLater(askSeq)
end)
