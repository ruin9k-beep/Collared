# Collared

A roleplay addon for WoW Forever and 1.12 (Octo / Turtle WoW): collars and leashes between players. A master offers a collar; once a slave accepts it, the master can leash, command, gag, strip, dress, spank and inspect them, take their things, and give their collar scripted emotes.

- **Open it** with `/collared` or the minimap button.
- **Both players need Collared**, the same version if possible (Collared warns when a partner's is older). Collared's emotes are only seen by other Collared users: WoW Forever doesn't let addons post `/e` by themselves.
- **Total RP 3: Extended** is optional. With it, the collar can be a real TRP3 item and Take can move TRP3 items.
- **Off in battlegrounds and arenas**, always: the game blocks what Collared needs there. In raids too if you tick *Turn Collared off in raids* (Options, General). While off, Collared sends and hears nothing, leaves your chat alone (no gag, rules or chat filters: the client refuses addon chat in battlegrounds), stops its timers, hooks and TRP3 item checks, closes its windows, hides its bars, and the Obey key does nothing; it comes back on when you leave. Options still open with `/collared options`.
- **"Collared by ..."** shows on a collared player's tooltip: on TRP3's character tooltip when TRP3's tooltips are on, otherwise on the game's tooltip.

## Installing with WowUp

In WowUp, open *Get Addons*, choose *Install from URL* and paste `https://github.com/ruin9k-beep/Collared`. WoW Forever needs WowUp 2.26 or later. For 1.12, first add the client in WowUp's options by picking its `WoW.exe`; WowUp lists it as Retail, and Collared installs and updates there the same way.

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
- **Offers** stay open for three minutes. Until they're answered they're listed under your slaves in the main window, where **Take back offer** withdraws one. Offers from strangers can be declined automatically (Options); party members are always allowed, and guild and friends by default. There's also a block list.

## The collar

- **TRP3 item mode.** Collared brings a default Leather Collar, or the master picks one of their own TRP3 items. It's put straight into the slave's TRP3 inventory when they accept. Each collar copy belongs to one bond. Right-click it to open Collared.
- **Worn rule.** *Equipped only*: the collar must sit in one of the 16 character slots of the TRP3 inventory. *Equipped or carried*: anywhere in the TRP3 inventory.
- **Plain mode** (or a slave without TRP3 Extended): no item, and the collar is always on.
- **While the collar is off**, nothing the master orders reaches the slave.

## What the master can do

- **Leash.** Clip it on or off, set its length, and tug it. When the slave strays past the length the leash pulls taut: they're warned, and their Obey follows the master.
- **Leash pauses** while either side is offline, on a flight, dead, or in a dungeon or raid (the master can turn that last one off). Tugs and taut warnings wait, and start again 10 seconds after the pause ends.
- **Commands.** Come, Sit, Kneel, Bow, Sleep, Lay down, Dance, and the master's own commands (each plays an emote, follows, or just shows the command). They're obeyed at once; Come waits for the slave's Obey press. If one can't be done (in combat, the leash paused, not done in time), the master is told why.
- **Forced emotes**, such as /dance, /kneel, /beg or /cry, optionally aimed at the master. They play at once, or the master is told why not.
- **Gag.** The master picks the channels (including whispers) and the style: *Muffled*, *Mmph*, or *Blocked* (nothing is said; a Collared emote mumbles instead). Text with `((`, `))` or `OOC:` at the start or end, or wrapped in `(( ))`, always gets through. The slave sees a gag badge. On Forever the gag and the rules check what's sent from the chat box (macros included); another addon's own chat isn't checked.
- **Inspect**: the slave's gold, bags, TRP3 inventory and visible gear, and how tired and how sore they are right now (in words).
- **Strip**: one piece of gear, or everything visible (weapons, head, back, shoulders, hands, wrists, waist, feet, legs, chest, tabard, shirt). The slave's Collared first counts the free space in ordinary bags (not profession bags) and takes off only what fits, outer pieces first; the master is told what stayed on and why. Not in combat, while dead or on a flight.
- **Dress**: from the Strip menu, **Put it all back on** has the slave put back on everything Collared took off them (by Strip or Pants down), from their bags. **Dress from their bags...** opens the Dress panel, listing every piece of gear in the slave's bags; click one to have them put it on (rings, trinkets and one-handed weapons ask which slot). What it replaces goes into their bags; a two-hander needs room there for the off-hand. Not in combat, while dead or on a flight. If the game wants a keypress, the slave's Obey button finishes it.
- **Spank**: the Spank panel shows the slave's portrait, how much it stings in a word (Untouched, Warm, Stinging, Burning, Sore, Overwhelmed) on a bar that deepens from rose to crimson, and how they took the last spank, word for word as it showed in chat. Pick a power: Light (a playful swat), Medium (a firm smack), Hard (a stinging spank) or Brutal (all your strength). The slave sees a small sting meter with the same word; the sting fades a few seconds after the spanking stops. The slave's Collared posts a reaction that fits the power (one of three, at random) as a Collared emote; no game emote or animation plays. Once the slave is sore, reactions come out a step harsher, and past that they're overwhelmed. Spanking an overwhelmed slave keeps building sting out of sight, so they stay overwhelmed longer while it fades. **Pull her pants down** (worded with the slave's pronouns) takes off their leg armor into their bags (checking for room first, as Strip does), and **Let her pull her pants up** puts the very same piece back on, including leggings Strip took off. The master's spanks, the pants emotes and every reaction can be reworded or turned off in Options, where the sting numbers live.
- **Weights**: the Weights panel (main window or control bar) makes the slave hold a Small, Medium, Large or Oversized weight. Tiredness builds every second they hold it, shown in words on both sides (Rested, Steady, Straining, Failing, Spent), and fades a few seconds after it's set down. At the give-up point they drop it on their own. While they hold, the master's **weight scripts** play: like collar scripts, each has a trigger (reaches a tier, lands a jump, takes a blow in combat, sits down, now and then while running), a tier it plays at, a chance and a cooldown. The hold ends by itself if the collar comes off, the master logs out or goes offline, or the slave dies; a /reload keeps it.
  - **The master's settings** (Options > Weights, sent to every slave of theirs, whose Collared plays by them): for each size whether it's offered, its tiredness rate (its own number, whatever the item weighs) and its TRP3 item (Collared's own, or any TRP3 item of the master's, sent across the way a master's own collar is); where straining and failing start, the give-up point (up to the cap), the **tiredness cap** (100-1000: tiredness can build past 100, but every meter and word stops at 100, Spent, just like sting; the hidden part makes the fade take longer), how soon and how fast it fades, how often weight scripts may play and how often while running; and the TRP3 rules below.
  - **Where it's held.** The Weights panel's *Held* menu picks the place before you pick a size: held out at arm's length, left hand, right hand, both hands, teeth, foot, tail or head. Picking another place while they hold moves the weight there (taken up again, tiredness kept). The slave's emotes and scripts follow it: `{place}` is the phrase ("between her teeth"), `{placename}` the name ("Teeth"), and `{arm}` `{arms}` `{hand}` become that place's body words ("jaw", "jaw", "teeth"), so a script written for arms reads right for a tail. Every place's name, phrase and three body words are the master's to change in Options > Words (*where it's held*) (tokens work in the phrase, like `{slavehis}`); each is a token too (`{placeteeth}`, `{placeteethphrase}`, `{placeteetharm}`...). The Tokens window lists them all with their current values.
  - **Freeze and set.** The Weights panel can freeze a slave's tiredness where it stands (no building, no fading, no giving up until it's unfrozen) and set it to any number up to the cap.
  - **Words.** Every word the game uses is the master's to change in Options > Words: the weight itself ("bucket", "brick"...), the four sizes and their phrases, "tiredness", the five tier words, the body and place words (arm, arms, hand, ground), every verb in all its forms (hold, take up, set down, drop, give up: "carry / carries / carrying / carried"), "without leave", the TRP3 aura and item texts, and the panel's lines. They travel to the slave with the bond's settings, and every one is a token too: `{weight}` `{holds}` `{arm}` `{setsdown}`... plus `{weightsize}` `{weightname}` `{tier}`.
  - **Scripts.** Options > Scripts holds the default weight scripts every new bond starts with (and **Send to my slaves** puts them on every bond); each bond's own copy is edited in Bond settings next to its collar scripts. Weight script triggers: takes it up, sets it down, drops it (gives up), lets go without leave, reaches a tier, lands a jump, takes a blow, sits down, now and then running, and every so often (min-max seconds). A take / set down / drop / let go script that goes out replaces Collared's own emote for it.
- **Spanking settings** (Options > Spanking, sent to every slave of the master's, whose Collared plays by them): how much sting each power adds, where Stinging, Burning and Sore start (from Sore on, reactions come a step harsher), the **sting cap** (100-1000: past 100 it's hidden and only makes the fade longer; meters stop at Overwhelmed), and how soon and how fast it fades.
- **Spanking words and scripts** (words in Options > Words, default scripts in Options > Scripts): every word the spanking game uses is the master's to change and travels to their slaves: the verb (spank, spanks, spanking, spanked), sting, rear, backside, pants, the four powers and their phrases, the six sting words and the panel's lines. Each is a token (`{spank}` `{rear}` `{stingwarm}`...), plus `{power}` (the spank's power) and `{stingword}` (how much it stings now). **Spank scripts** run on the slave at a sting level (warm, stinging, burning, sore, overwhelmed): reacts to a spank (replaces Collared's own reaction when it goes out), the sting reaches a level, the sting fades away, pants pulled down, pants back up. New bonds get the master's default set; **Send to my slaves** replaces it on every bond.
  - **With TRP3 Extended** (Forever; the master can turn the item and the aura off): the weight is a real TRP3 item in one of the slave's 16 character slots (or, if the master says so, anywhere in their TRP3 inventory). Moving it out lets it go without leave, counts as setting it down, or changes nothing, as the master chose; the item is taken back when it's set down unless the master lets them keep it. A TRP3 aura, *Holding the weight*, shows anyone who inspects the slave with TRP3 Extended what they're holding and how tired they are, even without Collared; after it's set down an *Aching arms* aura lasts while the tiredness fades. **Encumbrance** (off until the master sets it): while they hold, each 10 kg in their TRP3 bags past a free allowance adds tiredness a second (Options > Weights > TRP3 Extended). Everything in the bags counts, the weight item too.
- **Rules and favor**: the control bar's **Rules** button shows the slave's favor level and gives **Praise**, **Scold** and the slave's **Rules panel** (the main window's Rules button opens the panel too). In the panel, tick **Rules on**, then the master sets standing rules: **forbidden words** (whole words or phrases, commas between; end one with `*` for any word starting so, e.g. `damn*`; `I, me, my` makes them speak in the third person), whether their `/e` emotes are checked too, and **honorifics** (`{mastertitle}, ma'am`: tokens work) they must use in whispers to the master and/or whenever they say the master's name. The slave's Collared checks what they send as they send it (out-of-character text and slash commands always pass), and when a rule is broken it posts the slave's emote for it (or the master's "breaks a rule" script), tells the slave, and tells the master. With **A broken rule stops the message**, the message isn't sent at all. The master's Collared keeps the slave's **favor** (-100 to 100, shown only in words: In disgrace, On thin ice, Tolerated, In good standing, Favored, Cherished): broken rules and weights let go without leave cost it, obeyed commands and played forced emotes earn it, **Praise** and **Scold** move it (with an emote), and it drifts back toward neutral by the hour. The panel shows a favor meter and what moved it lately (press **Save rules** to send changes). The slave gets a favor meter at the top of the screen while a master has rules on (drag to move, right-click to hide; Options > Rules turns it back on), and their main-window panel lists their rules. What each thing is worth, where the levels start and the drift are the master's settings (Options > Rules); every word ("rule", "favor", the level names, the messages) is in Options > Words and is a token (`{favor}` `{rule}` `{favorword}` `{ruleword}`...). **Rule scripts** run on the slave when they break a rule, are praised or scolded, or their favor reaches a level, each keepable to one favor level.
- **Ambient flavor**: now and then, while nothing much is happening, the slave's Collared posts one of the master's **ambient scripts** that fits how the slave is right now: any time, leashed, gagged, pants down, holding a weight, tired after holding, stinging, the master close by, the master far away, or at a favor level (holding, tired, sting and favor scripts can be kept to one tier or level). Per bond, in Bond settings > **Ambient**: on or off, and how often (a random wait between two numbers of minutes). Each script's chance is how likely it is to be in the draw when it fits; its cooldown keeps it from repeating. Nothing goes out in combat, while dead, on a flight, or right after another script. Options > Scripts > Ambient holds the defaults new bonds get.
- **Take**: items and gold through a game trade (stand close; it finishes when the slave presses Obey, up to 6 items a trade). TRP3 items come straight across, with their item data, and leave the slave's TRP3 inventory once they've arrived in the master's.
- **Collar scripts**: emotes the slave's collar posts by chance (with a cooldown) when something happens: they land, start moving, enter an inn or city or a new zone, enter or leave combat, mount, dismount, swim, drop to low health, die, come back to life, say something, get their leash tugged, someone emotes at them, their master comes close, or every few minutes.
- **The log.** Each bond keeps a log of everything (5000 entries by default). The slave panel's *Recent* box and the *Log* tab both scroll back with the mouse wheel or the scroll bar; new lines keep coming in at the bottom unless you've scrolled up to read.

At most two actions a second go to one slave. Game emotes the slave's character plays for Collared (forced emotes, and commands like Sit or Kneel) go one at a time, at least 3 seconds apart; up to three can wait their turn, and any more are refused with the master told why.

## Windows and bars

Collared is for roleplay, so its windows, bars and logs speak in words, not numbers: how close someone is (*at your side*, *leash slack*, *straining at the leash*, *close by*, *in sight*, *far away*), how long a leash is (*a short leash*, *a leash*, *a long leash*) and how much a spanking stings. The numbers are in Options and Bond settings for when you want them.

- **Main window.** Tabs for *My slaves*, *My masters* and the *Log*. A master's slave panel has every action, the slave's state (collar, how long the leash is and how close they are, gag, where they are) and quick commands. A slave's panel shows their master and the collar, and lets them remove it.
- **Control bar** (masters): a small bar to work a slave without opening the main window. Pick the slave, then Tug, Leash, Command, Emote, Gag, Strip, Spank, Weights, Inspect, Take, Bond settings, or open Collared. Drag its grip to move it; right-click the grip to hide it.
- **Leash lines**: one line per leash, with a turning arrow toward the other person and how close they are, or why the leash is paused.
- **Gag badge**: shown while you're gagged.
- **Sting meter**: shown while a spanking stings.
- **Tiredness meter**: shown while holding a weight makes you tired.
- The control bar, leash lines, gag badge and sting meter can be dragged, hidden with a right-click, and turned back on or reset in Options.

## Obey

The game won't let an addon make a character follow someone, or accept a trade, on its own. When something like that is waiting, a banner says so and the slave presses **Obey**: the on-screen button (shift-drag to move it) or its key, set in Options. With nothing waiting, Obey follows the nearest master holding the slave's leash, or else the nearest master whose collar they wear.

## Emotes

Collared's emotes go to Collared users within 60 yards (Options), in emote color with a small collar marker, using TRP3 names when there are any. Each emote can be turned off or reworded in Options > Words; the text follows the actor's name. Tokens:

- **Names:** `{master}` `{slave}` `{other}`
- **Titles:** `{mastertitle}` `{slavetitle}`
- **Pronouns:** `{slavehe}` `{slavehim}` `{slavehis}` `{slavehers}` `{slavehimself}`, and the same for the master (`{masterhe}` and so on)
- **Verbs:** `{slaveis}` `{slavehas}`, and the verb ending `{slaves}` (as in `land{slaves}`)
- **Other:** `{tag}` (the inscription), `{command}`, `{emote}` (what someone did at the slave), `{gear}` (what Strip took off or Dress put on)
- **Rules:** every word of the master's (`{rule}` `{rules}` `{favor}` `{honorific}`...), `{favorword}` / `{favorlevel}` (the slave's favor level now) and `{ruleword}` (the word said, or the honorific missed)
- **Weights:** every word of the master's (Options > Words), such as `{weight}` `{holds}` `{arm}`, and `{weightsize}` ("a heavy weight"), `{weightname}` ("Large"), `{tier}` ("straining"), `{place}` ("between her teeth"), `{placename}` ("Teeth"); `{arm}` `{arms}` `{hand}` follow where it's held

A word starting a sentence gets a capital letter.

**Your own emotes:** `/ce <text>` sends an emote in your own words through Collared's hidden addon chat, as a Collared emote: `/ce kneels at her feet.` shows as *Your Name kneels at her feet.* Players without Collared never see it. It goes to Collared users in range like the others, and to every partner (your masters and slaves) wherever they are. One a second, up to 255 letters; tokens aren't filled in.

## Options

**Options** has six tabs: **General** (pronouns, titles, offers, Obey, display), **Weights**, **Spanking** and **Rules** (each game's settings, sent to your slaves), **Words** and **Scripts** (the default weight, spank, ambient and rule scripts, and how often new bonds get ambient flavor; collar scripts are per bond, in Bond settings).

**Bond settings** shows a bond's scripts one kind at a time: **Collar**, **Spanking**, **Weights**, **Ambient** and **Rules** tabs, each with its count, its own *+ Add script* and its own set to add (the bell set, or your defaults of that kind); the trigger menu offers only that kind's triggers. The Ambient tab also has the bond's ambient on/off and timing.

**Scenes**: at the bottom of Bond settings, type a name and **Save as scene** to keep this bond's gag channels and style, leash, every script, your own commands, ambient flavor and rules as a named scene (kept for your whole account). **Scenes** loads one into the settings you're editing (press Save to send it; whether the gag and leash are on stays as it is) or deletes one. Switch a bond from playful to strict in two clicks.

**Packs** (button at the bottom of Options, or `/collared packs`): share scripts, words, emote texts and scenes as one line of text to paste anywhere. Pick what to share (every script on one slave's collar, your default scripts, your words, the emote texts you changed, a scene, or everything) and **Make the text**, then copy it. To import, paste a pack in the box: it says what's inside, and **Import** takes it in. Scripts go to your defaults (collar scripts need a collar) or onto one slave's collar; words, emote texts and scenes are always yours (a scene name already taken gets a number). Only well-formed parts of a pack are kept.

**Words** (Options) holds every text and word you can change, one per row, grouped by game (Collar, Spanking, Weights, Rules): all the emote texts, and the spanking and weights games' words, verbs, places and panel texts. Pick a group on the left, or search them all; "Changed only" shows what you've reworded. Each row shows its `{token}`, Collared's own wording, and, for a text, a preview of how it reads in chat. Leave a row blank for Collared's own; the arrow button puts one back, **Reset group** puts a whole list back. Emote rows have a box to turn that emote off.

**Tokens** (button at the bottom of Options) opens a list of every token, what it's for, and what it gives right now for the bond you pick.

Your pronouns (per character), default titles, offers (strangers, guild and friends, block list), the Obey key and button, screen flashes, the log size, the emote range, muting other people's collars, the collar marker, TRP3 names, the control bar, leash lines, the gag badge, the sting meter, turning Collared off in raids, every emote's text (including the spanks and spank reactions), and test mode.

## Test mode

Test mode (Options, or `/collared test`) adds a pretend slave, **Test Pet**, and a pretend master, **Test Mistress**, with a Test panel that plays both. They send and answer the same messages a real player's Collared would.

- **Test Mistress** can do everything a master can do to you: leash and tug, commands, forced emotes, gag, strip, dress, spank, pants down and up, weights, inspect, an emote at you, walking away, a flight, logging out, and another offer. Chat shows what your Collared tells her.
  She can also set rules on you (and lift them), praise or scold you, and have your Collared post an ambient line at once.
- **Test Pet** answers your own buttons like a real slave (reacting to your spanks with your own reaction texts, holding your weights with your weight scripts, and playing your rule scripts when praised or scolded), and the panel makes them pull the leash taut, take the collar off, fly, log out, break one of your rules, post an ambient line, or set off a collar script.

Everything pretend is gone when test mode ends.

## Slash commands

- `/collared`: the main window
- `/collared options`: Options
- `/collared test`: test mode on or off
- `/collared packs`: share or import packs
- `/collared minimap`: hide or show the minimap button
- `/collared net`: network status
- `/collared debug`: debug messages
- `/collared help`: the commands, in chat
- `/ce <text>`: an emote in your own words, sent through Collared (see Emotes)

## Between master and slave

Everything one side does that the other needs to know is sent outright in Collared's hidden addon messages, never guessed from chat text, names or silence. (The rules are checked by the slave's own Collared, on what the slave sends.) That covers commands and how they went, refusals and why, the collar going on or off, the leash going taut, tugs and follows, flights, deaths and dungeons, pronoun changes, and logging out or coming back. Only a disconnect, where nothing can be sent, is noticed by silence.
