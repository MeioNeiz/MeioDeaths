# Meio Deaths

Keep dying at the same level? See where, what killed you, and the potion or Healthstone you had in your bags.

For WoW Forever. Does one job: a log of every death. Works alongside Death Tracker Forever.

![The death log: 62 deaths, most at level 33, on a chart per level and by zone; the last deaths with killer and what was ready but unused; hovering a level 33 death shows its last hits and that the Healthstone would have saved you](docs/recap.png)

## What it does

Every death is written down quietly: no popup, nothing in chat unless you want it. `/deaths` opens the log.

Unlike a death recap, it keeps every death, so you see which level and zone keep killing you.

- Deaths per level on a chart, and the zones you die in most
- The killer and the last hits, from the game's own death recap
- What you had ready but didn't use: Healthstones, potions, your class's defensives
- "Would have lived": when a heal you had covered the killing blow
- Who has killed you most, and how many times
- Point at a level on the chart, or at a zone, for who killed you there, where it was and what
  you had ready but didn't use. Off by default: turn it on with `/deaths hover on` or Killers
  on the chart in Settings

![The mouse on level 33 in the chart, 10 deaths: killed by Bloodscalp Berserker 4, Bloodscalp Headhunter 2 and Kurzen Commando 1, all 7 recorded in Stranglethorn Vale, with a Healing Potion ready but unused 3 times and a Healthstone twice](docs/hover.png)

- Share a death: click it to copy a plain line for Discord, Shift-click or `/deaths share` to post it to your group
- Optional: a mob or player that killed you says so on its tooltip, "Killed you 3 times"
- Picks up the death counts RestedXP Guides already kept, so the chart is full from day one

Settings: Esc > Options > AddOns > MeioDeaths, or `/deaths settings`. New extras start off. With another addon on `/deaths` (Death Tracker Forever), use `/meiodeaths` instead; it always works.

- `/deaths` - open the death log
- `/deaths last` - the last death in chat: killer, last hits, what was ready
- `/deaths share` - post your last death to group chat
- `/deaths chat on|off` - one chat line when you die (off by default)
- `/deaths tooltip on|off` - "Killed you N times" on the killer's tooltip (off by default)
- `/deaths hover on|off` - point at a level or zone in the log for who killed you there (off by default)
- `/deaths reset` - put the window back in the middle

## Install

Use your addon manager (CurseForge, Wago), or unzip a GitHub release into
`World of Warcraft\_forever_\Interface\AddOns` and restart WoW fully.

## Feedback

Bugs, ideas or just a thumbs up: leave a comment on the CurseForge or Wago page you got it from. [GitHub issues](https://github.com/MeioNeiz/MeioDeaths/issues) are welcome too.

## More Meio addons

[Meio Trainer Compare](https://www.curseforge.com/wow/addons/trainercompare) | [Meio Next Stop](https://www.curseforge.com/wow/addons/leavebutton) | [Meio Auto Rank](https://www.curseforge.com/wow/addons/meio-autorank) | [Meio Meter Hover](https://www.curseforge.com/wow/addons/meterhover) | [Meio Map](https://addons.wago.io/addons/meiomap) | [Meio Alts](https://addons.wago.io/addons/meioalts) | [Meio DPS](https://addons.wago.io/addons/meiodps) | [Meio Nameplates](https://addons.wago.io/addons/meioplates) | [Meio Hub](https://addons.wago.io/addons/meiohub) | [Meio Pets](https://addons.wago.io/addons/meiopets) | [Meio Stats](https://addons.wago.io/addons/meiostats) | [Meio Bags](https://addons.wago.io/addons/meiobags) | [Meio Fixes](https://addons.wago.io/addons/meiofixes) | [Meio Flight Times](https://addons.wago.io/addons/meioflighttimes) | [Meio Tooltips](https://addons.wago.io/addons/meiotooltipfold) | [Meio Autorun](https://addons.wago.io/addons/meioautorunturn) | [Meio Mail](https://addons.wago.io/addons/meiomail) | [Meio QoL](https://addons.wago.io/addons/meioqol) | [Meio TSM Browse](https://addons.wago.io/addons/tsmbrowse) | [Meionomics](https://www.curseforge.com/wow/addons/meionomics) | [Meio Spike Check](https://addons.wago.io/addons/meiospikecheck) | [Meio BiS Extras](https://addons.wago.io/addons/meiobisextras) | [Meio Buff Thanks](https://addons.wago.io/addons/meiobuffthanks) | [Meio Flare Fixes](https://addons.wago.io/addons/meioflarefixes) | [Meio Flare Questie](https://addons.wago.io/addons/meioflarequestie) | [Meio Shards](https://addons.wago.io/addons/meioshards) | [Meio Ding](https://addons.wago.io/addons/meioding) | [Meio Dungeons](https://addons.wago.io/addons/meiodungeons) | [Meio Errors](https://addons.wago.io/addons/meioerrors) | [Meio Escort](https://addons.wago.io/addons/meioescort) | [Meio Guild Race](https://addons.wago.io/addons/meioguildrace) | [Meio Quests](https://addons.wago.io/addons/meioquests) | [Meio Rares](https://addons.wago.io/addons/meiorares) | [Meio Rolls](https://addons.wago.io/addons/meiorolls)

## Licence

[MIT](LICENSE)
