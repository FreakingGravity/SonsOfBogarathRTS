# Bogarath World Generator

Makes nation-sized campaign maps for Sons of Bogarath from a seed. Needs Godot 4.8.

## Use it

1. Open `project.godot` in Godot 4.8.
2. Click the **World** tab at the top of the editor, set the sliders and press **Generate world**.
3. Look around in 3D. Drag to move, right-drag to turn and scroll to zoom. After a click on the map,
   WASD or the arrow keys fly, Q and E turn, Shift goes faster and Home shows the whole map.
   Double-click a spot to go there, and hover to read it. From far away the world turns into an inked war map,
   with a flag for each town, a half inked block for each army and dots along its way. Armies can be picked up and
   sent from there too. Untick **War map** to keep the 3D view.
4. The menu at the top left switches between the surface, height, routes and each underground layer.
   Zoom in over the sea or a lake to dive below the surface. Turn **Water** off to see the bed dry, or
   **3D** off for the flat map.
5. **Look** switches between the hand-drawn Sons of Bogarath style and a plain one. **Pixels** sets
   how many art pixels fit across the view.
6. **Drive** puts a car where you are looking. WASD drives, Shift boosts, Space brakes, dragging looks
   around, the wheel moves the camera and Esc gets out. At speed, hold Space and steer to drift, steer
   against it to catch the tail, and let go for a push. Standing still, hold gas and brake for a burnout, steer to
   spin round, and let go of the brake to shoot off. The number keys fold out the car's gear, and the same
   key folds it back in:
   - **2 Wings**: get up to speed, then gas and Space to take off. Space climbs, C goes down, Shift lights
     the afterburner. To land, slow down with S or hold C.
   - **3 Floaties**: fast on water, slow on land.
   - **4 Submarine**: drive into deep water to dive. Space goes up, C goes down.

7. **Edit** turns the left mouse button into a brush. The keys [ and ] change its size, Ctrl+Z and
   Ctrl+Y undo and redo, right-drag turns the view and middle-drag moves it. Ground below sea level
   floods, lakes run out through trenches, and problems are listed under the fairness scores.

8. **World deck** opens the deck's bar. **Draw 3 cards** pauses the world, shuffles and draws. You can
   also play one card, fly to a card at work, or end it. "2 left" means it ends after two more draws.
   With **Choose places** on, you pick where each card lands. Its area follows the mouse, the darker parts
   of the map are not allowed, and the line at the bottom says why. Dashes show how far it will grow.
   Click to place it, press Enter to let the world pick, or Esc to let it pick them all. **Spare home
   bases** keeps cards away from where nations start.
   With **Cutscenes** on, the camera flies to every card and you watch it happen. A click goes on to the
   next card and Esc skips them all. In the game, **Cutscenes** in Settings does the same.

9. Under the deck's bar, pick a nation and press **Build tower**, **Distill sphere** and **Take to
   shrine**. You see the tower draw power from its crystal and the workshop fill the sphere. **Upgrade
   tower** makes it better, and **Gather power** takes what is left by hand. The third sphere makes the world draw. **Let nations work** does it for every nation, 60
   times faster than in the game. The three dots under each start show its shrine.

10. **Creatures** opens the row for them. **Make creature** lets the chosen nation pick a body, draws its
   cards and lays them out. Click a card, or drop it on the creature, to play it. Click a played card to take
   it back. **Let it loose!** puts the creature beside the nation's home base, and **Visit** goes there.
   The people of that nation, in its town and its armies, look like it too. While the towns are played, they are the
   only ones and the herd beside the base is gone.
   Drag the creature to turn it, poke it, or pull its brass pins to change its shape.
   **Practice** opens the card book, where any body, animal and card is there to pick. **Set it loose!** then
   puts copies wherever you click on the map, a herd at a time or with Shift just one. **Clear practice** takes
   them away. **Give to nation** hands the creature to the chosen nation.
   Wild animals live near the resources all over the map. Zoom in to see them move, and hover to read what
   they are. **Animals** hides them.
11. Under **Creatures**, a second row is for the large ones. Giants come and go by themselves while **Giants roam**
	is on. **Call it** brings the one in the menu and **Follow** goes along with the nearest. **Talk to the dragon**
	is for the nation picked in the row above. **Lair** shows its hoard, and **Wake it up** makes it do something
	now. From far away their names stand over them, and pointing at one tells more.
12. **Town** starts the game itself, in the Stone Age. There are no buttons to play it: the pointer is a hand.
	Pick up a goblin and drop it on berries, trees or stone to gather, on a half built house to build, or on a
	Storage Camp to haul. Take a building from the shelf and set it down inside the border stones. Drag the land
	itself to move the view, as always. Goods count once they reach the hearth, and what lies at a camp has to be
	hauled there along its supply line. The number under each good is how much it grows or shrinks in a minute, and pointing
	at them shows what is brought home and what gets eaten. Beds and food bring more goblins, and finished buildings push the border
	out. The other nations run their own towns.
	In a game from the menu, every island begins with the hearth in your hand: carry it around inside the ring and click
	to set it down. Paths wear into the ground where goblins walk, and buildings go up inside a scaffold.
	While a building is in the hand, the template of your nation's kind of town lies on the ground: gold plots for what
	you hold, grey outlines for the rest, dashes for the streets to come. The building jumps to a plot nearby. Shift
	switches that off, and you can build anywhere else as well.
	Goblins of the town never fight. That is what armies are for. A red mark shows where something of yours is in
	trouble. Click it to go there. Once a town has more than eight goblins it grows into a **city**: houses, streets, fields and a
	wall, laid out by the habits of your nation's creature and built in the way of the age. They are only looks and
	cost nothing. The row on top is for testing: which nation you play, speed and
	pause. Time only passes for towns while **Town** is on.
13. **Armies** are cards in the book at the right side of the town view. A nation starts without any. Every
	commander you pick makes one, up to three. Drag a unit card onto an army to train it. That takes a Training Ground,
	goods and one goblin. An army has three slots, all of them for gangs, and large units take two. Drag the head of an army onto the map to send it: onto a hearth to storm the town, onto a Storage
	Camp to ambush its sledges, onto a crystal to hold it, onto another army to fight it, or onto your own hearth to
	come home. The second page of the book holds research. It takes an **Elder Stone** and gives more slots, a
	fourth army, and better ways to give orders.
	**Commanders** come from your own goblins. Set down a **Guild Hall** and click it, or click any goblin, to see
	everybody by name and skill, to rename them, and to pick commanders. You can also drop a goblin on the line for a new army in
	the book. A commander takes no slot, and an army with neither a commander nor gangs is gone. Gangs grow loyal to their commander.
	Before you put one off duty or retire them, you see how likely it is that they found a rival nation with the loyal
	gangs, that part of the army leaves, or that nothing happens.
	Under the armies is the slot of your **spy**. Drop its card there, then drag the spy onto somebody's town to
	steal one relic, or a sack of goods if they have nothing rare. Drop it anywhere else to watch from there, and
	point at the slot to read what it sees. Nobody else can see it, but true sight, noses, webs, creaking floors,
	tracks in the snow, beasts and other spies can give it away. The eye over it is open while somebody has noticed
	it. Then it can't take anything, and an army can catch it. Drop an army on a spy you have noticed.
	A **Market** trades with other nations. Drop up to three goblins on it as traders, and click it to open or close it,
	to choose what to sell, keep and buy, and to shut out single nations.
14. **Battles** open on a field cut from the place where the armies meet. Set your gangs down and blow the horn.
	They fight by themselves. Pick one up, on the field or from the list on the left, and drop it where it should go or
	on whom it should hit. Shouting only carries as far as the ring around your chief. **Talking Drums** and
	**Hive Mind** carry further and allow more. Drop battle cards on the field from the bottom. The hourglass (or
	Space) stops the time, the hammock leaves it all to the chief, and the white rag gives up. A gang that is wiped
	out is gone for good, and one that runs away limps home.

15. **A campaign** goes over five islands, and whoever wins three first has won. Click on the rolled chart under your
	goods to see who is how far. There are two ways to win an island: control more than
	half of all bogarite nodes for 90 seconds, or beat every other nation by taking all embers of its hearth. An army
	takes a node by standing on it for 15 seconds. Playing alone is a sandbox without a time limit, and the other nations
	can't win. A victory sets off the great reset, which skips ahead to the Medieval Age. Drag the boat to the next island. It lies in the next age and
	remembers how the last ones ended.
16. **Relics** are earned through great feats in battle and rare strokes of luck. They are on the
	Relics page of the book. Drop one on a gang that is at home. Gangs with an item sail along to the next island. If
	such a gang is wiped out, the winner has the item.

Edits, cards, creatures and towns come back when you generate the same seed again, also with other sliders or detail, until Godot
closes. **Save world** keeps them for good, together with the world as it was generated.

## Play it

Press F5. **New Game** asks for the island, then opens the lobby, where everybody builds a creature, and
puts you in your town. **Continue** goes on with the saved campaign. Esc
pauses, and F1 shows and hides the dev tools, which are the panel and the toolbar described above. **Dev stuff** in
the main menu opens the world generator on its own. The town, armies, battles and campaign are played without the
toolbar. The World deck, driving and editing still need it.

**Runs itself**, the switch under the chart, sets `auto` of the player's nation, so it decides for itself like the others. Its
battles are then settled without the battle screen, after `WGArmies.FAR_BATTLE` seconds. Until then a plate offers to watch
them: `WGArmies.watch()` hands the battle to the screen, which plays the same one with the chief in charge. World cards are the exception:
the table opens and the game waits for the player, unless `asks` of the World tab is off. The same switch is in the dev tools, for any nation.

**Pixelated look** in Settings turns the large pixels off and draws everything smoothly in full resolution.

Campaigns are saved every three minutes and when you leave, but not during a battle or while a card is out. The save
is `campaign.bgw` in the game's user data folder, and the one from before the last new game is `campaign_before.bgw`.

**Your nation**, in New Game and in the pause menu, is where the player picks a color, a flag and what the goblins say. It
is kept in `nation.json` in the user data folder and goes along into every campaign. Saved campaigns don't hold it. The
ways of speaking are in `tables/96_voices.json`. Each has a `town` and a `battle` part with the same moments as
`town_lines` and `battle_lines`, and a moment that is missing uses those. `WGNation` has the patterns and signs of the flag.

**H** opens the handbook, which explains how to play. It is also in the main menu and the pause menu. Its words are in
`addons/world_generator/handbook/handbook.json`. A number in `{ }`, such as `{campaign.city_folk}`, is read from the roll tables.

To use the tool in another project, copy
`addons/world_generator` there and enable it in Project Settings > Plugins.

## Add to the roll tables

Put a `.json` file in `world_tables/`. Files load in name order after the built-in
`addons/world_generator/tables/00_base.json`, and later files win. This example adds a biome,
changes one number on another, and retires a third:

```json
{
	"biomes": [
		{"id": "salt_flat", "name": "Salt Flat", "zone": "land", "weight": 5, "color": "#e8e2d8",
		 "temperature": [0.6, 1.0], "moisture": [0.0, 0.3], "move_cost": 1.0, "fertility": 0.0,
		 "resources": {"none": 8, "stone": 2}},
		{"id": "swamp", "weight": 9},
		{"id": "badlands", "weight": 0}
	]
}
```

- `zone` is `land`, `coast`, `mountain`, `ocean` (shallow), `deep_ocean`, `underground` or
  `flooded_cave`.
- `weight` is how likely the entry is against others that fit the same climate.
- `temperature` and `moisture` run from 0 to 1. Leave them out to allow any climate.
- `layers` limits an underground biome, for example `[1, 9]` for the second layer and deeper.
- `resources` is a second roll table: resource id and weight, with `none` for an empty spot.
- `props` is what the 3D view draws there, as a share of the ground from 0 to 1. Choose from
  `conifer`, `broadleaf`, `jungle`, `acacia`, `dead_tree`, `cactus`, `rock`, `spire`, `mushroom`,
  `kelp`, `coral` and `tuft` (grass, close up only). It is scenery and does not affect the world.
- `weight` 0 keeps a biome out of generation. Cards and the paint brush can still use it.
- New resources go in a `"resources"` list with `id`, `name`, `color`, `amount`, `value` and
  `starter` (how many each nation gets near its start). Set `home` to `land` or `sea` to give the
  starter nodes only to those nations. Keep the two kits worth the same.

On an old seed, a new entry only changes the regions it wins. Saved worlds never change.
When you export the game, add `*.json` to the export preset's non-resource include filter.

## Add cards to the world deck

Cards go in the same files, in a `"cards"` list. The built-in ones are in
`addons/world_generator/tables/20_world_deck.json`.

```json
{"cards": [
	{"id": "slow_thaw", "name": "The Slow Thaw", "kind": "weather", "where": "river", "radius": 2000,
	 "lasts": 2, "color": "#6fa3b8", "text": "Shown on the card.", "rule": "What it does, in short.",
	 "effects": [{"do": "water", "metres": 6}]}
]}
```

- `kind` is `biome`, `weather` or `disaster`. It is only a label.
- `where` is `land`, `coast`, `mountain`, `forest`, `dry`, `river` (or lake), `sea`, `deep`, `cave`,
  `flooded_cave`, `any` or a biome id.
- `radius` is in metres. `lasts` counts draws, and 0 stays for good. `grow` is how many draws it takes
  to reach full size. `once` takes the card out of the deck after use. `copies` 0 retires a card.
- `effects` can hold several of these, each with an optional `size` against the radius:
  - `biome`: a new `biome` spreads.
  - `turn`: `biomes` lists which biomes, or whole zones, become which.
  - `water`: rivers, lakes and sea go up or down by `metres`.
  - `freeze`: water turns to ice.
  - `ground`: a `shape` of `rift`, `volcano`, `crater`, `island` or `hill`, with its `metres`.
  - `pits`: shell holes, `metres` deep.
- The game takes the picture itself: the player's creature on paper in the card's `color`. This goes for every kind of
  card. A drawing of the scene can go behind it as `addons/world_generator/cards/<id>.png`, 232 x 144 pixels.
  `"photo": {"look": "away", "at": "right", "size": 0.5}` sets how the creature stands (`look` is `front` or `away`, `at`
  is `left`, `middle` or `right`), and `"photo": false` leaves it out. A picture in `world_cards/<id>.png` is always
  shown as it is. To see all cards at once, run
  `godot --path . -s res://tests/card_pictures.gd -- two_legged ricochet_pot,winter_coat user://cards.png`.
- `scene` picks the cutscene: `meteor`, `volcano`, `rift`, `island`, `quake`, `rain`, `drought`, `frost`,
  `snow`, `fire`, `spores`, `golden_rain`, `moon` or `growth`.
  Without it, the card gets one that fits its effects.

## The lobby

`ui/lobby.gd` is the table before a match. Bodies say in `spawn` where their nation starts: `land`, `sea` or `deep`,
which is the cave layer under the island. The lobby ends with `started`, and what it brings goes to
`WGGameShell.start_game()`: `homes` and `tempers` by nation, for `WGConfig`, and `creatures`. With `homes`, the number
of nations and of those underwater is not used. The moods of the others are `tempers` under `army` in
`tables/80_battles.json`. A seat that no person sits on is played by `_others_play()`.

A confirmed creature is added to `WGAlbum` (`core/wg_album.gd`) with its name and picture. The handbook shows the
album in its last chapter. It is kept in the folder `creature_book` in the game's user data folder.

## Add bodies, animals and creature cards

They are in `addons/world_generator/tables/40_creatures.json`. Add your own in a file in `world_tables/`, or
change one by writing its `id` again with the fields you want to change. A card's `copies` 0 takes it out of the deck
and the book. What creatures say when poked or changed is under `creature_lines`.

```json
{
"bodies": [{"id": "blob", "name": "Blob", "text": "Shown on the card.", "draw": 9, "play": 4, "size": 2.0,
	"moves": ["land"], "traits": {"speed": 0.6}, "shape": {"length": 0.4, "waist": 0.4, "pairs": 0}, "paint": {"main": "#7fae24"}}],
"animals": [{"id": "gate_goat", "name": "Gate Goat", "body": "four_legged", "text": "Shown on the card.",
	"near": ["wood", "food"], "home": ["land"], "size": 1.8, "herd": [3, 6], "mind": "roam",
	"shape": {"leg": 0.4, "foot": "hoof"}, "paint": {"main": "#d8c9a4", "pattern": "patches"}, "parts": [{"part": "horn"}]}],
"creature_cards": [{"id": "tall_story", "name": "A Tall Story", "slot": "head", "word": "Long-Necked", "color": "#c49a62",
	"text": "Shown on the card.", "rule": "What it does, in short.",
	"effects": [{"do": "shape", "times": {"neck": 2.5}}, {"do": "trait", "sight": 1.5}]}]
}
```

- `draw` and `play` balance a body: how many cards it gets, and how many it may play.
- `near` lists resources, and `home` is `land`, `sea`, `cave` or `flooded`. Every resource should keep at least
  one animal in each place it is found, and the tests check that.
- `slot` is `size`, `skin`, `head`, `back`, `limbs`, `tail`, `element` or `mind`. One card of each fits on a
  creature. `word` goes in front of its name, or behind it if it starts with "of".
- `effects` can hold several of these:
  - `shape`: `set`, `add` or `times` for anything in `SHAPE` in `view3d/wg_creature_mesh.gd`. `most` only makes larger.
  - `part`: one of the parts in `PARTS` in `core/wg_creatures.gd`, with a `size` and a `color`.
  - `legs`: `add` pairs of legs, or `times` their length.
  - `paint`: `main`, `belly`, `mark`, `eye`, `glow` and `pattern`, mixed in by `mix`.
  - `trait`: multiplies `speed`, `strength`, `toughness`, `sight` or `stealth`, or sets `healing`.
  - `moves`: `add` `land`, `sea` or `air`. `size` and `herd`: by `times`. `element`: a name. `mind`: `graze`,
	`shy`, `guard`, `roam`, `hunt` or `hide`, which sets how it wanders.
- `carapace`, `claws`, `stalk` and `feelers` in a `shape` give any body the hard shell of the Claw Brute, see
  `view3d/wg_shell_meshes.gd`. `claws` needs `arms`, and `"tail_tip": "paddles"` is a lobster's tail fan.
- For a picture, add `world_cards/<id>.png`, or `world_cards/body_<id>.png` for a body or an animal.

## Add giants, or change the dragon

Giants are in `tables/50_giants.json` and are built like bodies, with some fields of their own. A file in
`world_tables/` can add more:

```json
{
	"giants": [{
		"id": "mud_uncle", "name": "Mud Uncle", "text": "He was a hill once. It was quieter.",
		"body": "four_legged", "shape": {"leg": 0.3, "nose": "bulb"}, "paint": {"main": "#6f4629"}, "parts": [{"part": "mushrooms"}],
		"home": "land", "via": ["cave", "edge"], "size": 75, "speed": 15,
		"arrives": "The ground clears its throat.", "leaves": "Mud Uncle has gone back to bed."
	}]
}
```

`home` is `land`, `sea` or `air`. `via` says how it comes: `edge` (out of the sea at the rim), `cave` or `sky`.
`size` is in meters and `speed` in meters a second. `weight` 0 keeps it from coming by itself. `giant_rules`
sets how often they come and how long they stay.

The dragon is in `tables/60_dragon.json`: its looks, everything it says, and the numbers under `rules`, such as
how much a gift is liked and what a raid takes. Write only what you want to change under `"dragon"`.

## Change the towns

`tables/70_towns.json` has everything about towns. `town` holds the rules: goods to begin with, seconds to gather,
walking speed, what a villager eats, how many metres a hearth may be carried at the start (`settle`, 0 for not at all), and the `plan` that nations follow when they run themselves.
`behind` keeps those nations clearly smaller than yours: `share` is how much of your size they aim for (lowest and highest,
each nation has its own), `slowest` and `fastest` limit their speed, `pull` is how sharply they react, and `alone` is what
they reach in every minute whatever you do, for `alone_minutes`. Leave `behind` out and they grow as fast as they can.
In `80_battles.json`, `visit_after` is when they first march on a person, and `calm_seconds` how long all of them wait after that.
`town_buildings` lists what can be built. `cost` is in any of the six goods, `border` and `radius` in metres.
`beds`, `farm`, `gather` (how much faster everybody works), `drop` (goods can be left there) and `line` (they have to
be hauled on) `train` (armies and spies train there) and `muster` (commanders are picked there) say what it does. `plot` says where it belongs on
the template of a town: `home`, `work`, `store` (near places to gather) or `edge` (by a road out of town). A new building needs a model in `view3d/wg_town_meshes.gd`, or it looks like a
hut. `town_lines` is what goblins say, unless the player has picked another way of speaking.

Cities and land: `shelf` is the tab a building lies on (`shelves` names them). `found` makes a building the hearth of a
new city, with `settlers`. `on` is the good whose deposit it stands on, `much` what a worker brings from there. `field`
lets armies build it on free land, `claims` marks land, and `topple` is how many seconds an army needs to pull it down
(without it, nobody can). `sight`, `slow`, `base`, `firm` and `guard` are what the watch fire, the fence, the war camp and
the mound do. In `town`, `stuff` describes the goods, `ground_near` and `ground_out` say how many metres from a hearth
the deposits lie, `city_apart` how far cities stay from each other and `city_folk` how many goblins each one makes room for.

`tables/75_makes.json` has the homes, tools and weapons. `make_bases` are the bases: what they are `for` (home, tool or
weapon), the `age` that adds them to the pool, their `slots`, their `cost` and what they give. Homes also have `beds` and
the `price` of a hut. `make_parts` are the pieces: the `slot` they go in, the world cards they come `from`, and what they
do: `gives` anywhere, more `on` some ground, `proof` against a woe, or `does` (`floats` and `rafts`). A nation only learns from a card that changed its land: a building, or
`touch_share` of the rest. `homes` says where a piece is of use (land, sea or deep, all if it is missing), and `unless` which ways to get
around make it useless. `makes.woes` says
which cards and biomes slow down a town and by how much, and `card_seconds` (how often) and `world_cards` are for the cards that the two players get.
`card_size` makes them smaller than omens, `card_town_share` is how often the computer aims at a town, `card_wild_metres`
how far it stays from towns otherwise, and `card_lasts` the seconds that one `lasts` of a card stands for. The shapes
of new bases and pieces are built in `view3d/wg_make_meshes.gd`. See `core/wg_makes.gd` for the rules.

`tables/82_engines.json` has what armies ride and shoot with. Its bases are for `ride` or `siege` and carry a `rig`: the
rules of the gang that uses them, in the same words as `gangs`. `needs` names the research that opens a base, and `age`
the age. `makes.mount` makes one more base out of every animal, with the pace and health for the slowest and fastest,
frailest and toughest. Pieces with an empty `from` are always for sale, the others after one of those world cards has
changed the land of the nation. A `siege` gang shoots as far as `far`, not closer than `near`, hurts everyone within `splash`, and needs `load`
seconds for each shot. A rig with `shells` can shell towns, see `army.shell`. The models are in
`view3d/wg_engine_meshes.gd`.

`tables/73_crops.json` says what every race grows. A crop lists the `bodies` that eat it, and under `strains` its name and
colors in each of the seven regions. `crop_rules` puts every biome into a region, by its own name or else by its zone. The shapes
are in `view3d/wg_crop_meshes.gd`. Crops change how gardens and fields look and what they are called, never how much food they give.

`tables/95_cities.json` says how towns grow into cities. `city` has the houses for each goblin and the kind of wall,
one for each age. `habits` says which bodies and creature cards lead to which layout, and with `sense` what that
nation notices spies with: `eyes`, `nose`, `web` or `steps`. `grows` is what the player reads about the template while
building. The templates themselves are in `plots()` in `core/wg_city.gd`.

`tables/78_defenses.json` has walls, towers and traps. `defense.walls` are the steps of the wall with their price and `health`,
and `turret`, `net_cage`, `trench` and `mine` hold the numbers on the map and in battles (metres and seconds). `breaks` is how well
gangs break walls, and a gang can have a `breaks` of its own. A town building with `works` is one of the four. See `core/wg_defense.gd`.

Buildings with `row` are drawn as lines, with a stretch every so many metres, and `slim` is the room they need instead of
`radius`. `line` holds the rules: the `longest` line in stretches, how far `out` of the border goblins go, how close an `army`
has to stand to dig, how many `hands` work on a line, and the widest gap (`choke`) that other nations close.

### Research, bogarite and warships

`charge` of an idea is the bogarite it uses up while it is studied, and `uncharged` in `research` is the pace without any. What
a tower draws waits in its vat (`vat` in the `match` numbers of `bogarite`) until goblins haul it to a hearth, `haul_liquid` (in
`town`) at a time. `roads` in `town` are the steps of `WGTowns.pave(player, building)`: `pace` for the sledges and `cost` for
every 100 m. `cut_seconds` and `rob_every` in `army` say how long a raid closes a line, and how often the nations that run
themselves raid the same nation.

`tables/88_research.json` has the research tree, the bogarite buildings and the warships. An idea in any file finds its own
place in the tree: `branch` is `tech`, `evolution` or `bogarite`, `needs` is one idea or a list, `last` puts it at the end of
the tree, just before the next age, and `icon` names a building or good to show while there is no picture in `cards/`. A
building with `study` and `branch` studies that branch. Buildings and gangs with an `idea` or an `age` wait for it.
An idea that gives `paving` turns the worn streets and Stone Roads of a nation into paved ones, which only changes how they
look.
`age_in_match` decides whether The Next Age takes effect during a match, and `stir_every` after how many ideas of all
nations together the world stirs.

An idea that gives `crossing` lets armies walk between the land and the sea. How fast armies are away from their own ground,
under water and in the mouth of a cave is at the top of `core/wg_ships.gd`, which also finds their ways. `kind_of` there
picks the warship of a nation that runs itself.

## Change trade

Everything is in `72_trade.json`. `worth` says what goods are swapped for (what is missing counts as 1), `load` how much
worth one trader carries, `pace` how much faster than on foot traders travel, `least` the smallest trade worth a walk and `quarrel_seconds` how long a
battle stops trade. `aim` is what nations that run themselves like to have in stock, and `traders` how many of them walk
at how many goblins. A building with `"trade": true` is a market, and its `workers` are its traders. The rules are in `WGTrade` (`core/wg_trade.gd`), which
`WGTowns.trade` holds, and the screen in `ui/market_hud.gd`.

## Change battles and armies

`tables/80_battles.json` has all of it. `gangs` are the unit cards: `slots`, price, people, health, pace in metres
a second, `hit` (how often a blow lands), `every` (seconds between blows), `steady` (courage) and `act`, one of ten
ways to behave. `battle_cards` are the deck of effects. `place` or `types` limit a card to some places or battles.
`battle` holds the four types, the three ways to give orders and the `speed` on the screen, `spy` the price of a spy, how long it takes to
steal and from how far it is noticed, `army` the number of armies and slots and what
winning brings, `ideas` what an Elder Stone can find out, and `battle_plans` the armies that other nations like.
Pictures are `cards/<id>.png`, 232 by 144 pixels.

## Change commanders

`tables/85_commanders.json` has the rules for commanders and the `names` of goblins. `bond_seconds` is how long a gang
takes to grow fully loyal, `bond_win` and `bond_fight` what a battle adds, and `follow` the loyalty from which a gang
cares. `rest` and `retire` hold the highest chance that the commander defects or the army shrinks, `shrink` the share
of the loyal gangs that leaves then, and `bench` how many can be off duty. `skills` say what each point above three is
worth, and `rebels` how small the nation of a defector starts and stays.

## Change campaigns

`tables/90_campaign.json` has the number of islands, what it takes to win one, the seconds until the world ends
(`doom_seconds`, only where the match has `ends`) and how good or lucky one has to be for a relic (`feats`). `ages` and `items` give boons, as
factors: `battle` and items for a `gang` change the numbers of a unit, `town` and items for a `town` change `gather`,
`grow`, `build`, `march`, `heal`, `train`, `study` and `slots`. `endings` say how an island can end, and what that
does to all later ones: `shift` changes the settings of the world, and `cards` are world cards that lie there for good.

`modes` are the kinds of match: `players` are the nations that can win, and `ends` says whether the world ends by itself.
`claim_seconds` is how long an army needs to take a bogarite node, `reset_seconds` how long most of the nodes have to be kept,
and `least_nodes` how many a world needs for that way to win. An age with `reset` is left out until a victory leads to it.
`scores` is what counts on the leaderboard: points for each of the `nodes`, `goblins`, stolen `embers` and beaten nations (`beat`).
Without it there is no leaderboard. In code, `campaign.ranking()` has every nation in order. `armies.nodes.owner_of(id)` says who controls a crystal, see `core/wg_nodes.gd`.

## Change the fog of war

`fog` in `tables/70_towns.json` says how far everybody sees, in metres: the land known at the `start`, a `hearth`, any other
`building`, goblins (`folk`), an `army`, the `spy` and a bogarite `node`. A building with a `sight` of its own, such as the watch
fire, sees that far. The eyes of the nation's creature change how far goblins, armies and the spy see.

The fog only changes what the player is shown. The other nations and the rules of the match don't know about it. It is saved
with the campaign and can be turned off in the settings. Worlds opened from **Dev stuff** have none, and the **Fog** box in
the toolbar turns it on there. In code, `view.fog` is a `WGFog` (`core/wg_fog.gd`) or null: `hides(cell, layer)` and
`sees(cell, layer)` ask about a place, and `met(nation)` says whether the player has found that nation.

## Change the goals

`tables/98_goals.json` has what the slab "What to do next" says. Any other table file can have `goals` too, so a new
feature brings its own:

```json
{"goals": [{"id": "third_army", "order": 215, "name": "Raise a third army", "text": "Appoint one more commander.",
	"when": {"folk": 30, "armies": 2}, "done": {"armies": 3}, "show": "hall"}]}
```

A goal is on show once all facts under `when` hold, until those under `done` do. A number has to be reached, `[low, high]`
is a range, and the name of another fact stands for its number. The lowest `order` comes first, and three are on show at once.
A goal that was reached stays reached for the island, unless it has `"again": true`. `show` is what a click points at:
`shelf:<building>`, `page:<page of the book>`, `hall`, or a place: `home`, `crystal`, `rival` or `danger`.

Facts that need no code: `built:<building>`, `goods:<good>`, `idea:<research>`, `gang:<unit>`, `base:<home, tool or weapon>`,
`rule:<number of the campaign>`, `way:<way to win>` (1 for the one a nation is furthest on), and the names in `_init()` of `core/wg_goals.gd`,
such as `folk`, `minutes`, `armies` and `embers`. Code adds more with
`goals.facts["markets"] = func(player: int) -> float: ...`, and places with `goals.places["market"] = func(player: int) -> Vector2: ...`.
In texts, `{folk}` is a fact, `{min:rule:doom_seconds}` one in minutes, `{name:camp}` a building and `{rival}` the nation closest to winning.

`ways` are the bars. Each has `steps`, a `fact` and the number it takes (`of`), and `seen`, how far another nation has to be
before everybody knows. They only show the ways to win. The rules for winning are in `core/wg_campaign.gd`.

## Bogarite numbers

Crystals, spheres and shrines are set in `addons/world_generator/tables/30_bogarite.json`. To change
some, put only those in a file in `world_tables/`, for example
`{"bogarite": {"sphere_power": 250, "wild": {"count": 3}}}`.

- `home`: crystals per nation, at the same `distances` in metres. `wild`: per nation, out towards its
  closest rival. `deep`: per nation, spread through every cave layer.
- `power` is what a full crystal holds and `regrow` what comes back each minute.
- `sphere_power` and `distill_seconds` make one sphere. `spheres_per_draw` fill a shrine.
- `rest_seconds` is the shortest time between two draws. A shrine filled earlier waits its turn.
- `towers`: the tiers of the extraction tower. `gather` is the power a minute it draws, and `regrow`
  multiplies how fast its crystal comes back. The list can be shorter, but only four tiers have a look.
- The outer `gather` is the power a minute of the stand-in workers in the World tab.

Counts, power and regrowth apply to newly generated worlds, the rest to every world.

## Use a world in code

```gdscript
var config := WGConfig.new()
config.world_seed = 42
var world := WGGenerator.new().generate(config)  # Blocks for seconds. Call it from a Thread.
world.save("user://campaign.bgw")
var again := WGWorld.load_file("user://campaign.bgw")
```

To change terrain by hand or during a game:

```gdscript
var editor := WGEditor.new(world)
editor.begin(-1, WGEditor.Tool.LOWER, cell)  # Layer -1 is the surface.
editor.stamp(cell, 12.0, 40.0)  # Radius in cells, amount in metres. Repeat along a stroke.
var result := editor.rebuild(editor.edits, -1, editor.finish())  # Can run on a Thread.
editor.accept(result)  # editor.world is now the changed world.
terrain.replace_relief(terrain.relief.updated(editor.world, result.areas[-1]))
```

`editor.survey()` then brings resources and fairness up to date. It takes longer, so do it at rest.

Nations earn a draw with bogarite. Units do the gathering and carrying:

```gdscript
var bogarite := WGBogarite.new(world, WGTables.load_default())
bogarite.draw_due.connect(func(player): draw_cards())  # The next example.
bogarite.gather(player, crystal.id, 20.0)  # From world.crystals. Returns what there was.
bogarite.build_tower(player, crystal.id)  # Gathers by itself. upgrade_tower() makes it better.
bogarite.distill(player)  # In the workshop. WGBogarite.workshop_spots() says where it stands.
bogarite.pick_up(player)  # A unit takes a finished sphere...
bogarite.offer(player)  # ...and has reached world.shrines[player].
bogarite.pass_time(delta)  # Every frame.
bogarite.use(editor.world)  # After the map changed.
```

Each nation makes its creature at the start of a match:

```gdscript
var creatures := WGCreatures.new(world, WGTables.load_default())
await $Hud/WGCreatureHud.choose(creatures, player)  # Or choose_for(player) for a nation without a player.
var made := creatures.creature(player)  # name, traits, moves, mind, element, size, and what it looks like.
view.herds.creatures = creatures
view.herds.show_world(world)  # Wild herds, and the finished creatures beside their home bases.
view.towns.creatures = creatures  # Before view.towns.towns. After a change, call view.towns.dress_up().
world.creatures = creatures.to_dict()  # Before world.save(). WGCreatures.from_dict() reads it.
```

`WGPeople` makes a nation's villagers and units from that creature: `WGPeople.new(made)`, then `sculpt()` in a thread and
`finish()`. Bodies and cards in the tables need no models of their own. Loads, clubs, shields and hats are built once,
for a goblin, and `fit()` moves each piece to the head, hand, back or flank of the body at hand. Only a new kind of
`part` has to be drawn once, in `WGCreatureMesh`, and after that every creature and unit can have it.

The same seed gives every nation the same hand for a body, and herds move by `view.herds.clock` alone. Give all
players the same clock and they see the same animals in the same places.

To draw from the world deck:

```gdscript
var deck := WGDeck.new(WGTables.load_default(), world.final_seed)
var draw := deck.trigger(editor.world)  # The same for every player with the same seed.
await $Hud/WGDeckHud.present(draw.drawn)  # Pauses the game until the cards are read.
editor.plays = deck.plays
editor.accept(editor.rebuild_all(editor.edits, draw.areas, deck.plays))
```

A cutscene for one card in a `WGView3D`, before its change is accepted:

```gdscript
var cutscene := WGCutscene.new()
cutscene.view = view
view.stage().add_child(cutscene)

var area: Rect2i = made.areas[play.layer]     # made comes from editor.rebuild_all().
var before := view.terrain.relief             # The card's layer has to be on show.
var after := before.updated(made.world, area)
await cutscene.show_card(deck.cards[play.card], play, WGRelief.bridge(before, after, area), after, made.world, area)
editor.accept(made)
```

To let a player pick the place, do this before the card's change is worked out:

```gdscript
var why := deck.refusal(play, editor.world, cell)  # "" if it may go there.
view.terrain.show_zone(play, cell, Color.RED if why else Color.GOLD, ImageTexture.create_from_image(deck.allowed_map(play, editor.world)))
if deck.move(play, editor.world, cell):  # Send the cell to the other players.
	view.terrain.show_zone({})
```

`deck.spare_starts = false` lets cards hit home bases. `WGDeckTools` does this for three cards in a row and works out each change while the one before plays.

In a match with several players, let the host decide when to go on, for example by setting
`reading_seconds` the same for everyone.

To show a world in 3D in your own scene:

```gdscript
var terrain := WGTerrain3D.new()
add_child(terrain)
terrain.camera = $Camera3D
terrain.relief = WGRelief.build(world, -1)  # -1 is the surface, 0 and up are cave layers.

func _process(_delta):
	terrain.refresh()
```

`WGView3D` is the whole viewer with camera, look, scenery and car. Set `sketch` for the drawn look and
`scenery.world` for the plants.

Each start and entrance has a `home` of `land` or `sea`. `passable` marks usable land and
`sea_passable` marks usable seafloor. In each `underground` layer, `open` marks cavern and `flooded`
marks the parts under water.

`addons/world_generator/core/wg_world.gd` lists everything a world holds.

### Giants and the dragon

```gdscript
var tables := WGTables.load_default()
var giants := WGGiants.new(world, tables)
var dragon := WGDragon.new(world, tables, bogarite)
dragon.people = [0]    # Player 0 answers the dragon. The others answer by themselves.
giants.arrived.connect(func(visit): print(giants.kinds[visit.giant].arrives))
dragon.raided.connect(func(player, loot): print("Nation %d lost %s" % [player + 1, loot]))
dragon.treaty_changed.connect(func(player, treaty): print(player, " ", treaty))

view.visitors.creatures = creatures    # WGView3D draws them.
view.visitors.giants = giants
view.visitors.dragon = dragon
view.landmarks.dragon = dragon

func _process(delta):
	giants.pass_time(delta)
	dragon.pass_time(delta)
	view.visitors.dirty = true
	view.wake()

func talk():
	await dragon_hud.talk(dragon, creatures, 0)    # A WGDragonHud
```

`giants.whereabouts(visit)` and `dragon.whereabouts()` say where they are, for battles or fog of war. The same
seed and the same time give the same visits for every player. `dragon.act(player, id)` does without the screen
what a player can do on it, and `dragon.options(player)` lists what is possible. What a raid or an alliance does
in a battle is left to the game.

### Towns

```gdscript
var towns := WGTowns.new(world, tables)
towns.happened.connect(func(player, what, id): print(player, " ", what))
towns.assign(0, villager_id, {"node": cell})     # Or {"id": building} or {"cell": place}
towns.build(0, "hut", cell)                      # Both return why not, or ""
view.towns.world = world                         # WGView3D draws them.
view.towns.towns = towns

func _process(delta):
	towns.pass_time(delta)
```

Orders are the only thing that changes a town, and time moves in fixed steps without chance. The same orders at
the same time give the same towns on every computer. `towns.owner_at(cell)` says whose land it is,
`towns.supply_lines(player)` gives the way from every camp to the hearth. Only armies can rob them, see below.
`towns.clash` tells when a foreign army is on somebody's land, and where. `towns.hearths(player)` are the cities of a nation,
`towns.grounds` the deposits (`works_on(ground)` is the building on one), and `armies.capture(from, city, by)` hands a city over.

### Armies and battles

```gdscript
var armies := WGArmies.new(towns, tables, bogarite)
armies.recruit(0, army_id, "slings")
armies.order(0, army_id, {"player": 2, "town": true})
armies.battle_due.connect(func(war):             # Only for battles of somebody who plays by hand
	var battle := armies.begin(war)              # Let WGBattleHud show it, or:
	battle.play_out()
	armies.settle(war, battle.result()))
armies.pass_time(delta)                          # Instead of towns.pass_time()
```

A campaign goes on top. It lives as long as the match, while worlds come and go:

```gdscript
var campaign := WGCampaign.new(tables)
campaign.open(armies, world.config)
campaign.ended.connect(func(outcome):            # { winner, how, ending }
	campaign.sail()
	var next := WGGenerator.new(tables).generate(campaign.config())
	var deck := campaign.mark(next, tables)      # World cards the earlier islands left behind
	...                                          # New towns and armies, then campaign.open() again
)
campaign.pass_time(delta)                        # Instead of armies.pass_time()
```

Everything the players do is noted in `WGBattle.deeds` as plain values, which can be sent to another computer. `follow(deeds)`
plays the same battle there, and `do_deed()` does one of them. `settle()` only needs the plain `result()`.
A side of a war has an `army` and `allies`, more armies that fight along: see `join` and `join_storm` under `army` in
`tables/80_battles.json`. `WGDefense.front()` says how far from a hearth the fight for it begins.

`WGBattle` needs no screen. The same orders at the same time give the same battle on every computer. `result()` also
says which gang did best.

Commanders are in `armies.guild`: `guild.raise(0, goblin_id)` picks one and makes an army for them,
`guild.appoint(0, army_id, goblin_id)` gives one to an army that has none, `guild.outlook(0, army_id, "retire")`
lists what can happen and how likely it is, and `guild.relieve(0, army_id, "retire")` does it (`"rest"` for off duty).
`guild.rename(0, goblin_id, "Potato")` names a goblin. Rebels are added at the end of `towns.towns`, with `rebel` for
the nation they left, and `guild.split` tells when that happens.

Spies are in `armies.spies`: `spies.train(0)`, then `spies.order(0, {"steal": 2})` or `spies.order(0, {"cell": spot})`.
`spies.seen_by(2, 0)` says whether nation 3 has noticed the spy of nation 1, and `spies.told` tells about everything
that happens. `armies.order(2, army_id, {"spy": 0})` goes after one that was noticed.

## Test

Double-click `check_my_pc.bat` to check the game on your own PC. Close Godot first. It plays a match of a few minutes in
a window, runs all tests, and leaves a report with frame rates, errors and pictures in `check_reports`. Your campaign
and your settings are not touched. If it can't find Godot, open the project in Godot once, or drag Godot onto the file.

`tests/run_fast.gd` runs the test groups of `tests/run_tests.gd` several at once, each with its own save folder:

```
godot --headless --path . -s res://tests/run_fast.gd                  what changed since the last commit
godot --headless --path . -s res://tests/run_fast.gd -- since main    what changed since a commit or branch
godot --headless --path . -s res://tests/run_fast.gd -- all           everything
godot --headless --path . -s res://tests/run_fast.gd -- failed        what failed in the last run
godot --headless --path . -s res://tests/run_fast.gd -- deck lobby    these groups
```

Add `list` to see what it would run. What each group says is in `.godot/fast_tests/<group>.log`. New tests are written in
`run_tests.gd` as before: a function, and its name in the list of groups at the top. `tests/test_map.json` says which
group uses which function. A group it doesn't know always runs, and `-- learn` brings it up to date.
