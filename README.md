# Collared

A roleplay addon for WoW Forever and 1.12 (Octo / Turtle WoW). A master offers a collar. A slave who accepts it can be leashed, commanded, gagged, stripped, dressed, spanked and made to hold weights.

Open it with `/collared` or the minimap button. Both players need Collared and must be in the same party or raid. Only Collared users in your group see its emotes.

## Installing

- **OctoWoW Launcher** (1.12): choose *Add custom git addon* and paste `https://github.com/ruin9k-beep/Collared`. The capital C matters.
- **WowUp**: open *Get Addons*, choose *Install from URL* and paste the same link. WoW Forever needs WowUp 2.26 or later. For 1.12, first add your `WoW.exe` in WowUp's options; it shows up as Retail.
- **By hand**: unzip the latest release into `Interface\AddOns`. The same zip works on both clients.

## Optional addons

**WoW Forever**
- **Total RP 3**: its names are used in emotes, and "Collared by ..." appears on its tooltip.
- **Total RP 3: Extended**: collars and weights can be real TRP3 items, and Take can move TRP3 items.

**1.12**
- **TurtleRP**: its names are used in emotes.
- **SuperWoW** (recommended): accurate leash distance, and jumps and walking are noticed. Without it, distance is estimated from the zone map.
- **[ClassicAPI](https://github.com/brues-code/ClassicAPI)**: scripts can react to landing from a fall as well as a jump, and to swimming and mounting. Without ClassicAPI or SuperWoW, landing isn't noticed.
- **UnitXP_SP3**: exact distance to a partner you have targeted or grouped.

1.12 has no TRP3, so collars there have no item and Take moves only bag items and gold.

## Bonds

- Accepting a collar lets the master use every feature below. The offer has no separate permissions.
- The slave can remove the collar, and either side can end the bond.
- You can have several masters and slaves, and wear several collars.
- Offers expire after three minutes. Options has a block list.
- A bond stays when one of you leaves the group. Commands, the leash and emotes don't reach the other person until you're grouped again; changes to the bond's settings are sent then.
- A TRP3 collar goes into the slave's TRP3 inventory. The master chooses whether it has to be equipped or can be carried. If the slave takes it off, the master's orders stop working.
- The master can change titles, collar, leash, gag, commands and scripts later in Bond settings.
- To change the collar's item, pick one from the Item list there and click Save. The list has the default collar, the items you made in TRP3 Extended and the ones in your TRP3 inventory. The new item takes the old one's slot in the slave's inventory.

## Mutual bonds

In a mutual bond, two players wear each other's collars, and each is the other's master. Everything below works in both directions at once.

- **Starting one**: tick "Offer a mutual bond" when you offer a collar. Accepting puts both collars on. On a bond that goes one way, "Make mutual" asks for the collar that's missing.
- Two players who collared each other separately have a mutual bond already.
- Mutual bonds have their own tab in the main window. Two buttons there switch between the collar you gave and the collar you wear. Either player can change the Bond settings and emote text of both collars. Changing the settings of the collar you wear needs the other player online in your group, and 0.8.7 or later on both sides.
- If you're leashed to each other, one line on screen shows both leashes. When they pull taut, both players' Obey keys follow the other.
- You can end one side and keep the other, or end both.
- Both players need 0.8.2 or later to start one in a single step.

## What the master can do

- **Leash**: set its length and tug it. Past that length, the slave is warned and their Obey key follows the master. It pauses while either side is offline, out of the group, dead, on a flight, or in a dungeon or raid (the dungeon and raid pause is optional).
- **Commands**: Come, Sit, Kneel, Bow, Sleep, Lay down, Dance, and your own.
- **Walk and Run** (in the Command menu): the order stands until the master changes it. The slave has to press a key, and the master is told if they don't keep to it (on 1.12, only if the slave has SuperWoW). The slave list shows the pace ordered, in red while it's being broken, and the slave has a badge on screen. Pace is left alone in combat. The order is paused while the two of you aren't in a group together.
- **Messages**: show the slave a message in your own words, like the one for a leash tug. It can ask them to press Obey, and you're told whether they obeyed it, ignored it or never answered. Tokens work, and you can save messages to reuse. The Message window sets how long a message stays up and how long they have to answer. Both players need 0.8.3 or later.
- **Forced emotes**: `/dance`, `/beg`, `/cry` and so on, optionally aimed at the master.
- **Gag**: muffled, "mmph" or blocked, on the channels the master picks. Text marked `((`, `))` or `OOC:` gets through.
- **Strip and Dress**: take off one piece or everything visible, put it back on, or dress the slave from their bags. Strip only removes what fits in the slave's bags. Neither works in combat, while dead or on a flight.
- **Buffs**: make the slave dismiss one buff or all of them, out of combat. On WoW Forever, shapeshifts and stances stay, and a buff the game won't drop by itself waits for Obey.
- **Spank**: four strengths. Sting builds with each one, changes the slave's reactions, and fades after you stop. Pants can come down first.
- **Weights**: the slave holds a weight in one of four sizes, in their hands, teeth, tail or elsewhere. Tiredness builds until they drop it. The master can freeze it or set it.
- **Rules and favor**: forbid words or require honorifics. Breaking a rule costs favor and can block the message. Breaking an order to walk or run costs favor too. Obeying earns favor, and the master can praise or scold.
- **Inspect**: see the slave's gold, bags, TRP3 inventory, gear, tiredness and soreness.
- **Take**: items and gold through a trade the slave accepts with Obey. TRP3 items transfer directly.
- **Scripts**: emotes the slave's Collared posts when something happens, such as landing, entering an inn, dropping to low health or getting tired. Each has a chance and a cooldown. Ambient scripts play at random while nothing else is going on.

## Obey

WoW doesn't let an addon follow a player or accept a trade without a keypress, and it can't switch between walking and running. A master's message can ask for one too. When one is waiting, a banner appears and the slave presses **Obey**, either the on-screen button or a key set in Options. Walking and running need a key: on WoW Forever, the Obey key works as the game's own Toggle Run/Walk key while that order waits. On 1.12 the slave presses the Toggle Run/Walk key, and without SuperWoW also presses Obey to confirm. If nothing is waiting, Obey follows the nearest master holding the slave's leash, or the nearest master if nobody is.

## Customizing

- **Options > Weights, Spanking, Rules**: the numbers behind each game, such as tiredness rates, sting per spank and what costs favor. They apply to all your slaves.
- **Options > Words**: reword or turn off any emote, yours and your slaves', for every bond where you're the master, and rename nearly anything in the games, including "weight" and "favor".
- **Emote text** (main window, pick a bond): either of you can reword any emote in the bond or turn it on or off, no matter who sends it. Changes sync to the other person. If you both change the same emote, the later change wins. Emotes neither of you changed use the master's Options > Words. Both players need 0.8.6 or later.
- **Options > Scripts**: the default scripts for new bonds. Edit one bond's scripts in Bond settings.
- **Scenes** (Bond settings): save a bond's gag, leash, scripts, commands, ambient flavor, rules and its own emotes under a name, then load them on any bond.
- **Packs** (`/collared packs`): share scripts, words, emotes and scenes as a line of text.

### Tokens

Emotes and scripts can use tokens like these. The Tokens window in Options lists them all with their current values.

| Token | Gives |
| --- | --- |
| `{master}` `{slave}` `{other}` | names |
| `{mastertitle}` `{slavetitle}` | titles |
| `{slavehe}` `{slavehim}` `{slavehis}` `{slavehers}` `{slavehimself}` | pronouns (`{masterhe}` and so on for the master, `{otherhe}` for `{other}`) |
| `{slaveis}` `{slavehas}` `{slaves}` | verbs that match the pronoun; `{slaves}` is an ending, as in `land{slaves}` |
| `{mutual}` | your name for a mutual bond |
| `{tag}` | the collar's inscription |
| `{weight}` `{place}` `{tier}` | the weight, where it's held, how tired the slave is |
| `{power}` `{stingword}` | the spank's strength, how much it stings |
| `{pace}` `{buff}` | the pace ordered, the buff to give up |
| `{popuptext}` | what a pop-up message says |
| `{favorword}` `{ruleword}` | the slave's favor level, the word that broke a rule |

## Battlegrounds, arenas and raids

Collared turns itself off in battlegrounds and arenas because the game blocks addon chat there. Options can turn it off in raids too.

## Test mode

`/collared test` adds a pretend slave and a pretend master, so you can try everything alone.

## Slash commands

- `/collared`: main window
- `/collared options`: Options
- `/collared packs`: share or import packs
- `/collared test`: test mode on or off
- `/collared minimap`: show or hide the minimap button
- `/collared net`: network status
- `/collared debug`: debug messages
- `/collared help`: list the commands in chat
- `/ce <text>`: send your own emote to Collared users in your party or raid, such as `/ce kneels at {master}'s feet.` Tokens use your bond with the partner you're targeting, or else the slave on your control bar, or else your master. `{other}` is your target.
- `/cpop <text>`: show a message on your slave's screen and ask for Obey, such as `/cpop Kneel, {slave}.` It goes to the slave you're targeting, or else the one on your control bar. Use the name of a saved message in place of the text to send that one.
- `/cnote <text>`: the same, without asking for Obey.

Both work in macros.

## License

[PolyForm Noncommercial 1.0.0](LICENSE.md): free to use, change and share for noncommercial purposes. Selling it is not allowed.
The third-party addons in `dev/refs` stay under their own terms: see [dev/refs/THIRD-PARTY.md](dev/refs/THIRD-PARTY.md).
