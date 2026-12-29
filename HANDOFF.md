# Handoff: battles (unfinished, does not compile yet)

The commit before this one is 0.18.0 exactly as it is in Yellow's game folder. It is playable and every test
group passed. This commit adds unfinished battle work. Nothing in it is wired into the game, but the
errors below also stop the rest of the project from compiling, because WGTables now refers to WGBattle.

## What Yellow asked for (their words, 2026-12-29)

- "Battles will be on simulated playing fields based on the location it takes place. and has its own deck of
  effects. the fight types are, kingdom, town, Bogarite ( king of the hill ). There should be unique battle types
  for deferent scenarios."
- "groups will automatically fight but you can command actively and intervein. Things like better communication and
  hive mind can affect how much control you have and what types."
- "greatly differing the units behaviors to make different strats"
- "units count as a card that can be kept in a card book on the side of the screen, and players can have 3 cards per
  army to start and a max of 3 armies and can research more card slots and eventually more armies. and larger units
  can take up more slots"
- Later stages: ages progress only after a world-ending event or a win scenario. A won or drawn round moves to a
  new island, best 3/5 islands win. Islands are affected by, and carry rare items from, previous ones. Rare
  items reward amazing luck or units that do insanely well.

Not confirmed by Yellow: single-player or multiplayer, and "3/5" read as first to three.

## Written, never run

- `core/wg_battle_field.gd` (WGBattleField): cuts the land out of the world around a cell, 2048 m wide on a
  256 grid, with the same trees as the map, ways, start places and tags for the deck.
- `core/wg_battle.gd` (WGBattle): the simulation. One gang per unit card plus a chief. Ten ways of fighting,
  orders by talk level (shout, drums, hive), battle cards, four types (kingdom, town, bogarite, ambush), simple
  computer player, `result()`.
- `tables/80_battles.json`: rules, units with slots and prices, plans, 16 cards, lines. All numbers are
  first guesses and nothing is balanced.
- `core/wg_tables.gd`: loads and checks the new tables.
- `tests/scratch_battle.gd`: throwaway script that plays armies against each other. Arguments: seed, type,
  `single` or `plans`. Remove it before a release.

## Known errors from the first compile

`Cannot infer the type of ...` (needs an explicit type instead of `:=`):

- `wg_battle.gd` lines 669 (`to`), 731 (`far`), 869 (`to`)
- `wg_battle_field.gd` line 46 (`at`)

Only the first few errors of each run were printed, so there may be more.

## Not started

- Card book on the side of the screen, armies with 3 slots, at most 3 armies
- Research for more card slots, and later more armies
- Better communication as something a nation can get. The idea was two town buildings, for drums and for
  the hive mind. That is Claude's idea, not Yellow's.
- Battle screen and 3D models for the units, played by hand (no menu buttons during play)
- Sending armies on the map, starting a battle from it, and what winning or losing does
- Tests, README, CHANGELOG and version number for the next version

## Ideas that were planned, not decided

- One trained fighter on the map stands for one unit card.
- A gang that is wiped out is lost for good. One that ran away limps home. Yellow was told that real losses are
  being saved for battles.
- The battle view is a second WGView3D with its own small world, while the map stands still.
