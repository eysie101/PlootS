# PlootS 2

WoW 3.3.5a addon for Whitemane Rebuffed (or any WotLK server with personal loot). Want **P**ersonal **loot** **S**hare with the group? But keeping track is tedious? PlootS/pls makes it easier.

- Announces in chat who dropped what.
- Two modes: Show Loot, and Roll Loot with rolls of 1-100.
- Keeps a loot log.

`/pls` opens the panel, `/pls log` the loot log.

## Chat announce

One line per drop in raid or party chat.

![Chat announce](images/announce.png)

## Show Loot

The raid leader sets the mode, **Roll Loot** or **Show Loot**, while the raid leader runs PlootS. Then only the raid leader can change the settings. Without PlootS on the raid leader's client, every player can still announce the drops.

<table><tr>
<td valign="top"><img alt="Show Loot, raid leader" src="images/show-loot-leader.png" width="390"><br>Raid leader</td>
<td valign="top"><img alt="Show Loot, member" src="images/show-loot-member.png" width="390"><br>Member</td>
</tr></table>

## Roll Loot

Every player picks **BIS**, **Upgrade**, **OS** or **Pass** per item and gets a roll of 1 to 100.

- **BIS** beats **Upgrade**, and **Upgrade** beats **OS**.
- Within one answer the higher roll wins.
- Tied players roll again, and the new roll stands beside the first: `11 | 24`.
- For the first 3 seconds of an item the four buttons do nothing.
- The timer of the item starts after those 3 seconds.
- The bar under each item shows the time left.
- After the timer each item names its winner, or "nobody needs it" when every player passed.

<table><tr>
<td valign="top"><img alt="Roll Loot, raid leader" src="images/roll-loot-leader.png" width="390"><br>Raid leader, roll open. The buttons switch the mode and the chat announce, and open the log.</td>
<td valign="top"><img alt="Roll Loot, member" src="images/roll-loot-member.png" width="390"><br>Member, roll closed. The board names the player to trade with if you looted or won the item.</td>
</tr></table>

## Loot Council (LC)

In **Roll Loot** the raid leader has an **LC** button on every item.

1. Click **LC**. The timer of that item stops for every player, and a name box opens under the button.
2. Click the name box and pick a player.
3. Click the green check. The item goes to that player on every client.

Click **LC** again to let the roll go on. Every answer and roll stays, and the timer gets 5 seconds more.

<table><tr>
<td valign="top"><img alt="LC, pick a player" src="images/lc-names.png" width="390"><br>Step 2: pick a player.</td>
<td valign="top"><img alt="LC, green check" src="images/lc-check.png"><br>Step 3: the green check.</td>
</tr></table>

Every client needs PlootS 2.0.0 or newer for **LC**.

## Display

The small square left of **Log** switches what each item shows. Every player picks their own view.

| View | An item shows |
|---|---|
| Show rolls | every answer and roll |
| Only show winner | one line: the time left and your choice, then the winner and the player to trade with |
| Only show trades | only the items you still act on: a roll to answer or an item to trade |

A finished trade ticks its item off. With nothing left to act on, the panel closes.

![The square and its tooltip](images/view-tip.png)

<table><tr>
<td valign="top"><img alt="Show rolls" src="images/view-rolls.png" width="390"><br>Show rolls</td>
<td valign="top"><img alt="Only show winner" src="images/view-winner.png" width="390"><br>Only show winner</td>
</tr></table>

## Loot log

`/pls log` or **Log** opens the loot log. It lists each drop with its looter and result, grouped by date and boss.

The bottom line counts the entries: `12 entries (4 BIS, 3 Upgrade, 1 OS, 4 Pass, 1 Leggy)`. `Leggy` counts the legendary items. A legendary item is one entry and counts in its answer too: an Embersoul won with **BIS** adds 1 to `BIS` and 1 to `Leggy`. Fragment of Val'anyr and Fragment of the Broken Time appear in the log only.

## Install

Copy the folder `PlootS` into `<WoW folder>\Interface\AddOns`.
