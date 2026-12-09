# PlootS

WoW 3.3.5a addon for Whitemane Rebuffed (or any WotLK server with personal loot). Want **P**ersonal **loot** **S**hare with the group? But keeping track is tedious? PlootS/pls makes it easier.

- Announces in chat who dropped what.
- Two modes: Only Show Loot, and Roll Loot with rolls of 1-100.
- Keeps a loot history.

`/pls` opens the panel, `/pls log` the loot history.

## Chat announce

One line per drop in raid or party chat.

![Chat announce](images/announce.png)

## Only Show Loot

If the raid leader has PlootS, the raid leader sets Roll Loot or Only Show Loot; only the raid leader can change the settings. If the raid leader does not have PlootS, you can still use it to announce the drops.

<table><tr>
<td valign="top"><img alt="Only Show Loot, raid leader" src="images/show-loot-leader.png" width="390"><br>Raid leader</td>
<td valign="top"><img alt="Only Show Loot, member" src="images/show-loot-member.png" width="390"><br>Member</td>
</tr></table>

## Roll Loot

Everyone picks BIS, Upgrade, OS or Pass per item and rolls 1-100. BIS beats Upgrade beats OS, then the higher roll wins. The bar under each item shows the time left; then each item names its winner, or "nobody needs it" when everyone passed.

If there is a tie, the tied players roll again automatically.  
The new roll stands beside the first: e.g. `11 | 24` and `11 | 68`.

<table><tr>
<td valign="top"><img alt="Roll Loot, raid leader" src="images/roll-loot-leader.png" width="390"><br>Raid leader, roll open: the buttons switch the mode, the chat announce and open the history.</td>
<td valign="top"><img alt="Roll Loot, member" src="images/roll-loot-member.png" width="390"><br>Member, roll closed: the same board without the settings. If you looted or won the item, it names the player to trade with.</td>
</tr></table>

## Only show winner

The small square left of History, for everyone: one line per item instead of all rolls. While the roll runs it shows the time left and your choice; then the winner, and who to trade with if it is yours. Click again for all rolls.

![Only show winner](images/only-show-winner.png)

Click once more for the X: only the items you still have to act on, a roll to answer or an item to trade. A finished trade ticks its item off; when nothing is left, the panel closes. Each player picks their own view.

## Loot history

`/pls log`: each drop with its looter and result, grouped by date and time. "Boss only" switches to all loot, "C" clears the log.

![Loot history](images/history.png)

## Install

Copy the folder `PlootS` into `<WoW folder>\Interface\AddOns`.
