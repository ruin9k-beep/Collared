# Collared

A roleplay addon for WoW Forever and 1.12 (Octo / Turtle WoW): collars and leashes between players. A master offers a collar; once a slave accepts it, the master can leash, command, gag, strip, dress, spank and inspect them, take their things, and give their collar scripted emotes.

- **Open it** with `/collared` or the minimap button.
- **Both players need Collared**, the same version if possible (Collared warns when a partner's is older). Collared's emotes are only seen by other Collared users: WoW Forever doesn't let addons post `/e` by themselves.
- **Total RP 3: Extended** is optional. With it, the collar can be a real TRP3 item and Take can move TRP3 items.

## Installing with WowUp

In WowUp, open *Get Addons*, choose *Install from URL* and paste `https://github.com/ruin9k-beep/Collared`. WoW Forever needs WowUp 2.26 or later. For 1.12, first add the client in WowUp's options by picking its `WoW.exe`; WowUp lists it as Retail, and Collared installs and updates there the same way.

## Two clients, one folder

The same Collared folder works in both games: WoW Forever reads `Collared_Mainline.toc` and the 1.12 client (Octo / Turtle WoW) reads `Collared.toc`. Everything plays the same on both, including the Obey presses: following and handing things over wait for Obey on 1.12 too, even though 1.12 could do them without a keypress. Players on different clients can't meet, so each only ever talks to its own kind.

On 1.12:
- **Messages between players.** 1.12 addons can't whisper hidden messages, so Collared reaches a partner through the group when you're grouped, and otherwise through its hidden channel, addressed to them; other players' Collared ignore what isn't theirs, and nothing shows in chat or in whisper windows. If a server does allow addon whispers, Collared notices at login and uses them.
- **SuperWoW** (recommended) gives real positions, so the leash measures distance as on Forever. Without it, distances are rough guesses from the zone map.
- **UnitXP_SP3** gives an exact distance to a partner the game can see (targeted or grouped).
- **TurtleRP** names stand in for TRP3 names in emotes.
- **No TRP3 on 1.12:** collars are plain, so they can't be taken off, and Take moves bag items and gold only.
- **Text can't hold pictures on 1.12**, so menus show "v" instead of an arrow, and Collared's emotes start with a gold "~" instead of the little collar.
- **Portraits** don't move (1.12 models can't play animations).
- Nampower changes spell casting only, which Collared doesn't use.

## Bonds

- **Offering a collar.** The master clicks "+ Offer a collar" and picks one or more nearby Collared players, both titles (such as Mistress and Pet), the collar and its worn rule, and an inscription. Each slave who accepts gets their own bond.
- **Accepting accepts everything.** There are no powers to pick and none the slave can turn off: while the collar is on, the master can order anything Collared can do.
- **The slave's way out** is removing the collar (or, for an item collar, taking the item off). Either side can end the bond.
- **Many-to-many.** Any number of masters and slaves; several collars can be worn at once.
- **The master stays in charge.** Titles, the collar, the leash, the gag, commands and scripts can be changed at any time in Bond settings; the slave is told privately.
- **Offers** stay open for three minutes. Offers from strangers can be declined automatically (Options); party members are always allowed, and guild and friends by default. There's also a block list.

## The collar

- **TRP3 item mode.** Collared brings a default Leather Collar, or the master picks one of their own TRP3 items. It's put straight into the slave's TRP3 inventory when they accept. Each collar copy belongs to one bond. Right-click it to open Collared.
- **Worn rule.** *Equipped only*: the collar must sit in one of the 16 character slots of the TRP3 inventory. *Equipped or carried*: anywhere in the TRP3 inventory.
- **Plain mode** (or a slave without TRP3 Extended): no item, and the collar is always on.
- **While the collar is off**, nothing the master orders reaches the slave.

## What the master can do

- **Leash.** Clip it on or off, set its length, and tug it. When the slave strays past the length the leash pulls taut: they're warned, and their Obey follows the master.
- **Leash pauses** while either side is offline, on a flight, dead, or in a dungeon or raid (the master can turn that last one off). Tugs and taut warnings wait, and start again 10 seconds after the pause ends.
- **Commands.** Come, Sit, Kneel, Bow, Sleep, Lay down, and the master's own commands (each plays an emote, follows, or just shows the command). They're obeyed at once; Come waits for the slave's Obey press. If one can't be done (in combat, the leash paused, not done in time), the master is told why.
- **Forced emotes**, such as /dance, /kneel, /beg or /cry, optionally aimed at the master. They play at once, or the master is told why not.
- **Gag.** The master picks the channels (including whispers) and the style: *Muffled*, *Mmph*, or *Blocked* (nothing is said; a Collared emote mumbles instead). Text with `((`, `))` or `OOC:` at the start or end, or wrapped in `(( ))`, always gets through. The slave sees a gag badge.
- **Inspect**: the slave's gold, bags, TRP3 inventory and visible gear.
- **Strip**: one piece of gear, or everything visible (weapons, head, back, shoulders, hands, wrists, waist, feet, legs, chest, tabard, shirt). The slave's Collared first counts the free space in ordinary bags (not profession bags) and takes off only what fits, outer pieces first; the master is told what stayed on and why. Not in combat, while dead or on a flight.
- **Dress**: from the Strip menu, **Put it all back on** has the slave put back on everything Collared took off them (by Strip or Pants down), from their bags. **Dress from their bags...** opens the Dress panel, listing every piece of gear in the slave's bags; click one to have them put it on (rings, trinkets and one-handed weapons ask which slot). What it replaces goes into their bags; a two-hander needs room there for the off-hand. Not in combat, while dead or on a flight. If the game wants a keypress, the slave's Obey button finishes it.
- **Spank**: the Spank panel shows the slave's portrait, how much it stings in a word (Untouched, Warm, Stinging, Burning, Sore, Overwhelmed) on a bar that deepens from rose to crimson, and how they took the last spank, word for word as it showed in chat. Pick a power: Light (a playful swat), Medium (a firm smack), Hard (a stinging spank) or Brutal (all your strength). The slave sees a small sting meter with the same word; the sting fades a few seconds after the spanking stops. The slave's Collared posts a reaction that fits the power (one of three, at random) as a Collared emote; no game emote or animation plays. Once the slave is sore, reactions come out a step harsher, and past that they're overwhelmed. Spanking an overwhelmed slave keeps building sting out of sight, so they stay overwhelmed longer while it fades. **Pull her pants down** (worded with the slave's pronouns) takes off their leg armor into their bags (checking for room first, as Strip does), and **Let her pull her pants up** puts the very same piece back on, including leggings Strip took off. The master's spanks, the pants emotes and every reaction can be reworded or turned off in Options, where the sting numbers live.
- **Take**: items and gold through a game trade (stand close; it finishes when the slave presses Obey, up to 6 items a trade). TRP3 items come straight across, with their item data, and leave the slave's TRP3 inventory once they've arrived in the master's.
- **Collar scripts**: emotes the slave's collar posts by chance (with a cooldown) when something happens: they land, start moving, enter an inn or city or a new zone, enter or leave combat, mount, dismount, swim, drop to low health, die, come back to life, say something, get their leash tugged, someone emotes at them, their master comes close, or every few minutes.
- **The log.** Each bond keeps a log of everything (5000 entries by default). The slave panel's *Recent* box and the *Log* tab both scroll back with the mouse wheel or the scroll bar; new lines keep coming in at the bottom unless you've scrolled up to read.

At most two actions a second go to one slave. Game emotes the slave's character plays for Collared (forced emotes, and commands like Sit or Kneel) go one at a time, at least 3 seconds apart; up to three can wait their turn, and any more are refused with the master told why.

## Windows and bars

Collared is for roleplay, so its windows, bars and logs speak in words, not numbers: how close someone is (*at your side*, *leash slack*, *straining at the leash*, *close by*, *in sight*, *far away*), how long a leash is (*a short leash*, *a leash*, *a long leash*) and how much a spanking stings. The numbers are in Options and Bond settings for when you want them.

- **Main window.** Tabs for *My slaves*, *My masters* and the *Log*. A master's slave panel has every action, the slave's state (collar, how long the leash is and how close they are, gag, where they are) and quick commands. A slave's panel shows their master and the collar, and lets them remove it.
- **Control bar** (masters): a small bar to work a slave without opening the main window. Pick the slave, then Tug, Leash, Command, Emote, Gag, Strip, Spank, Inspect, Take, Bond settings, or open Collared. Drag its grip to move it; right-click the grip to hide it.
- **Leash lines**: one line per leash, with a turning arrow toward the other person and how close they are, or why the leash is paused.
- **Gag badge**: shown while you're gagged.
- **Sting meter**: shown while a spanking stings.
- The control bar, leash lines, gag badge and sting meter can be dragged, hidden with a right-click, and turned back on or reset in Options.

## Obey

The game won't let an addon make a character follow someone, or accept a trade, on its own. When something like that is waiting, a banner says so and the slave presses **Obey**: the on-screen button (shift-drag to move it) or its key, set in Options. With nothing waiting, Obey follows the nearest master holding the slave's leash, or else the nearest master whose collar they wear.

## Emotes

Collared's emotes go to Collared users within 60 yards (Options), in emote color with a small collar marker, using TRP3 names when there are any. Each emote can be turned off or reworded in Options; the text follows the actor's name. Tokens:

- **Names:** `{master}` `{slave}` `{other}`
- **Titles:** `{mastertitle}` `{slavetitle}`
- **Pronouns:** `{slavehe}` `{slavehim}` `{slavehis}` `{slavehers}` `{slavehimself}`, and the same for the master (`{masterhe}` and so on)
- **Verbs:** `{slaveis}` `{slavehas}`, and the verb ending `{slaves}` (as in `land{slaves}`)
- **Other:** `{tag}` (the inscription), `{command}`, `{emote}` (what someone did at the slave), `{gear}` (what Strip took off or Dress put on)

A word starting a sentence gets a capital letter.

**Your own emotes:** `/ce <text>` sends an emote in your own words through Collared's hidden addon chat, as a Collared emote: `/ce kneels at her feet.` shows as *Your Name kneels at her feet.* Players without Collared never see it. It goes to Collared users in range like the others, and to every partner (your masters and slaves) wherever they are. One a second, up to 255 letters; tokens aren't filled in.

## Options

Your pronouns (per character), default titles, offers (strangers, guild and friends, block list), the Obey key and button, screen flashes, the log size, the emote range, muting other people's collars, the collar marker, TRP3 names, the control bar, leash lines, the gag badge, the sting meter, every emote's text (including the spanks and spank reactions), and test mode.

## Test mode

Test mode (Options, or `/collared test`) adds a pretend slave, **Test Pet**, and a pretend master, **Test Mistress**, with a Test panel that plays both. They send and answer the same messages a real player's Collared would.

- **Test Mistress** can do everything a master can do to you: leash and tug, commands, forced emotes, gag, strip, dress, spank, pants down and up, inspect, an emote at you, walking away, a flight, logging out, and another offer. Chat shows what your Collared tells her.
- **Test Pet** answers your own buttons like a real slave (reacting to your spanks with your own reaction texts), and the panel makes them pull the leash taut, take the collar off, fly, log out or set off a collar script.

Everything pretend is gone when test mode ends.

## Slash commands

- `/collared`: the main window
- `/collared options`: Options
- `/collared test`: test mode on or off
- `/collared net`: network status
- `/collared debug`: debug messages
- `/collared help`: the commands, in chat
- `/ce <text>`: an emote in your own words, sent through Collared (see Emotes)

## Between master and slave

Everything one side does that the other needs to know is sent outright in Collared's hidden addon messages, never guessed from chat text, names or silence. That covers commands and how they went, refusals and why, the collar going on or off, the leash going taut, tugs and follows, flights, deaths and dungeons, pronoun changes, and logging out or coming back. Only a disconnect, where nothing can be sent, is noticed by silence.
