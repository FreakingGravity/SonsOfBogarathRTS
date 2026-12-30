# Changelog

## Unreleased

- **Claw Brutes no longer float.** Second Nature taught sea creatures that can already walk ashore to fly, without wings,
  so they crossed the sky above their own town. Now nobody learns to fly without wings. Whoever knows every other way
  gets 20% faster instead. Serpents, and cave creatures that dig and swim, had the same fault.
- **Roads belong to the ground.** Streets are worn paths in the color of the land around them, and flow into each other where they
  meet. They stay that way until a nation learns something that gives `paving`, which comes with the medieval research. Then its
  streets and Stone Roads are paved. Streets used to turn into flat strips in the Iron Age. Sea towns no longer have blue canals on the
  seabed, but paths like everybody else. Canal towns on land keep their canals. The stones beside bogarite roads are less purple.
  Sledges are as fast as before.
- **Every race grows its own crop, and every region its own strain.** Two-legged goblins keep their mushrooms. Four-legged ones
  grow grain, winged ones sunflowers, gloomwings berries, serpents gourds, many-legged ones bean pods, diggers roots, swimmers kelp
  and Claw Brutes clams. In dry, cold, wet, burnt, cave and sea regions the plants, the beds, the fence and the name change: grain is
  Barley on grassland and Red Millet in the savanna. The large fields around a city show the same crop. Only looks and names follow
  from it, the food stays the same. See `73_crops.json`.
- **Fog of war.** The island starts under mist, on the land and on the war map. Your buildings, goblins, armies, spy and bogarite
  nodes lift it around them. Explored land stays visible in shade, but foreign goblins, armies and new buildings only show
  while somebody of yours is near. The leaderboard and the sea chart call a nation "Unknown" until you find it. Settings can turn
  the fog off. The distances are `fog` in `70_towns.json`.
- **A leaderboard.** A slab beside the card book ranks every nation on the island by points for bogarite nodes, goblins, stolen
  embers and beaten nations. Arrows show who went up or down lately. Point at a nation to see where its points come from, click
  it for the sea chart, and fold the slab up when it is in the way. The points are `scores` in `90_campaign.json`.
- **See what your towers cover.** The Defense shelf shows the reach of your Ballista Towers in orange and Net Cages in blue, and
  the land your Watch Fires watch inside a dashed yellow line. Areas of one color flow together, so gaps stand out. You also
  see it while placing a new one, and when pointing at one. A dotted line means that it is unfinished or has no crew.
- **Nations learn only from what happens to them.** A world card teaches a nation something only if it changed that nation's
  land, and only what is of use to its people. Under water that leaves the cards that freeze the sea, and in the caves none so far. Those
  who swim or fly learn no raft. This counts for all nations, and also for the pieces of mounts and siege engines.
- **Houses in the sea stand on the seabed.** Nations of swimmers and Claw Brutes built every house on legs, with a ladder and a boat,
  even under water. They only do so on land now.
- **Towns under water come back down.** A saved nation that has pieces it can't use where it lives, such as stilts under the
  sea, loses them when the save is loaded, and gets back what it paid.
- **New ways to win an island.** Control more than half of all bogarite nodes for 90 seconds, or beat every other nation by
  taking all embers of its hearth and its other cities. The wins by three embers, by a great city and by time on crystals
  are gone. An army takes a node by standing on it for 15 seconds, and the node stays yours when the army leaves. Banners
  and the map show who controls what. A beaten nation no longer marches, and its nodes go to whoever beat it.
- **Playing alone is a sandbox.** The world no longer ends after 35 minutes, there are no omens, and the other nations can't
  win. Rules for a match of two players, with a clock, are prepared as `modes` in `90_campaign.json`. There is no
  multiplayer yet.
- **The great reset and the Medieval Age.** A victory skips ahead to a new age between iron and powder, with houses of its
  own. Only the great reset leads there. Saved campaigns stay in the age they were in.
- **Computer nations are side characters.** They aim for half to two thirds of your goblins, buildings, research and gangs,
  each nation with a share of its own, and still grow slowly if you do nothing. They march on you 14 minutes into a match at the
  earliest, one nation at a time, with at least 6 minutes between two of them. Your bogarite nodes get the same peace. If you attack them, they strike back at once.
  Among each other they fight as before. The numbers are `visit_after` and `calm_seconds` in `80_battles.json` and `behind` in
  `70_towns.json`; without them, every nation grows as fast as it can, as before.
- **No nation stays without an army.** Two of the six ways to build an army could get stuck for a whole match, waiting for
  hides that the nation could already pay with.
- **Supply lines charge your research.** An Extraction Tower now fills a vat, and goblins haul the bogarite to a hearth.
  Only there does it count. The builder of a tower stays as its first hauler, and you can drop more goblins on it. Studies use
  up bogarite bit by bit instead of costing it at once, and most ideas need some. Without any, a study creeps along at a
  fifth of its pace.
- **Nodes and towers.** A tower can stand on any node you control, also outside your border if the land is nobody's. A
  tower on a node that somebody else controls stands still until its owner takes the node back.
- **No more stalled nations.** A nation that runs itself, yours too, could end up with every goblin beside an empty camp or a
  full hearth and nobody gathering wood. Now some go back to gathering when a line has no work for them.
- **Roads.** Click a tower or a camp twice to build a Packed Road, then a Stone Road. Sledges on them are faster.
- **Raids cut lines.** Whoever wins an ambush takes the sledges and the vat, and the line stays closed for 45 seconds. Nations
  that run themselves guard their lines, improve them and raid others, but together they raid each nation at most once every 8 minutes.
- **Armies carry bogarite home.** An army on a crystal fills its sacks and unloads them at home. Whoever beats it takes them.
- Bogarite roads are purple in the world and on the war map, and red while raiders block them. Saved campaigns still load, but
  towers in them need a goblin to haul.
- **Battles are far larger.** A gang has about four times as many goblins, and all armies nearby fight in the same battle. Send
  several armies to storm the same town and they attack together. Every army at home defends it. Three armies against three are
  more than 700 goblins. Other nations bring more than one army too.
- **Battles are fought around your base.** The fight for a town now begins outside its outermost mines, trenches and towers, not
  at the hearth, and the attackers have to get past all of it. An army that goes out to meet them fights beside its walls as well.
  The field is larger, and walls and towers are stronger. An open town is about an even fight. One with a wall, towers and traps
  holds against more armies than it has.
- Hold Shift in a battle to place or order a whole army. The cards at the side use more columns when there are many gangs.
- For later: a battle notes everything its players do (`WGBattle.deeds`), and `follow()` plays it the same way on another
  computer. Both sides can have a player.
- **Your world cards wait for you while Runs itself is on.** Your nation used to choose and play them at once. Now the table
  opens, the game waits, and you choose the card and where it lands. That goes for the cards of your shrine too. Esc puts a
  card beside the map for later.
- **The dragon looks where it flies.** It circled a town tail first and snapped round when it left. Now it glides into the
  circle and out of it, head first all the way. On the war map its drawing looks to the side it flies to.
- **A new race for the sea: the Claw Brute.** Half crab, half lobster, with one claw that crushes and one that cuts. Slow, very
  strong and tough. It starts under water, builds a canal town, digs stone 20% faster and can walk ashore. It draws six
  cards instead of eight. The other nations can be Claw Brutes as well. Its shell is the first creature model with flat,
  sharp planes, and every creature card fits it. The Miner's Claws make its own claws larger.
- **Bases with cleaner, finer models.** The hearth, the huts and the watchtower are built anew: a floor of laid stones around
  a stone fire ring, smooth roped tusks, huts of stretched hide panels over bent ribs, and towers of squared beams lashed
  with rope. With the smooth picture, buildings and creatures have flat, clean colors without speckles, and the edges of
  buildings are worn bright.
- **The Shady Guy of the Small Farm game.** He now stands in the cellar before a match as the same 3D model as over there,
  without the fedora. He breathes and turns to what the hand does.
- **Bogarite crystals are real crystals.** Wild bogarite grows out of its rocks as sharp, clear spires instead of a pile of
  balls. You see the back edges and the land behind through them, sunlight falls through and lands as a colored patch, and
  a used-up crystal turns to plain glass from the top down. They have far fewer triangles than before. Refined
  bogarite is still kept in glass spheres, and nothing about gathering it changed.
- **Draw trenches and minefields.** Click a trench or a mine on the shelf, hold the mouse button and draw a line across a
  pass, along the border or in front of a cave. The line shows its price while you draw. A few goblins dig one stretch after
  the other, up to 220 m past the border, and an army digs anywhere it stands. Each stretch costs about half as much as
  before, there can be 60 of each, and they fit between trees. Other nations dig lines too, where the way to their town is
  narrowest.
- **Research is a tree.** Three branches, Tech, Evolution and Bogarite, each studied in its own building: the Elder Stone,
  the Brood Pool and the Bogarite Refinery. Click one, or the Research page, to open the tree. Pull it around, zoom, and
  drop a scholar on an idea. The Second Circle allows one more of each building. The more a nation learns, the more the
  world stirs. At the top waits The Next Age, which takes the nation into the next age in the middle of a match.
- **Bogarite in matches.** The ready-made bogarite buildings are gone from the map. Research Tapping the Crystals, then
  build an Extraction Tower on a crystal. Bogarite pays for research and warships. An Orb Assembly turns it into spheres,
  and three spheres in a World Shrine let you play a world card. The shelf has a third tab for all of this.
- **Warships.** In the next age a Shipyard builds four kinds of ship: airship, burrower, warboat and submarine. Every
  nation chooses freely, one ship for each army. An army with a ship reaches nations on land, under water and underground.
  The numbers of all of this are in `88_research.json`.
- **Armies walk between the land and the caves.** From the start they go through the cave entrances, slowly and where
  everybody can attack them. An army dropped on an entrance holds it. Diving Bells, a new idea in the Tech branch, let
  armies walk between the land and the sea. Nations that run themselves use these ways too.
- **The ladder.** A plate beside Runs itself, or L, switches between the caves and the surface. The hand now works on both,
  and an army held over the ladder comes along. Before, a nation in the caves could not send armies to the surface at all.
- **Check the game with one click.** `check_my_pc.bat` plays a short match, runs all tests and leaves a report with frame
  rates, errors and pictures in `check_reports`. `tests/run_fast.gd` runs several test groups at once and picks those that
  a change can break. The game itself is unchanged.
- **Your creature is on the cards.** The game takes the pictures itself. In the lobby, every card shows your creature
  as it would be with that card, and changes when you play one. In the game, your creature stands in the pictures
  of world cards, battle cards, research, relics and ages. New cards get a picture without anybody drawing one.
- **Found new cities.** The New Hearth is built on free land, far from every other hearth. Three goblins walk there and
  settle. Each city gives room for one more army and 15 more goblins, and armies can live there. An enemy who storms it
  takes the city with everything around it. A first hearth can't be taken.
- **Scarce goods.** Flint, hides and bone come only from a few deposits, which the map marks. Shields, sneaks, ragers,
  drums, tuskers and many bases and pieces need them. Every nation has one deposit nearby, and more lie toward its
  neighbors. They are worked from a Flint Pit, a Hunting Lodge or a Bone Dig, and can be traded on the Market.
- **Claim and take land.** An army on free land can build a Border Totem, a Watch Fire, a Thorn Fence or a War Camp.
  An army that is dropped on such a building of an enemy pulls it down, and puts up a totem of its own where one fell.
  An Ancestor Mound makes the buildings around it harder to pull down. The other nations play by the same rules.
- The shelf has two tabs, **Town** and **Land**, and there are three new steps in What to do next. Saved campaigns still
  load, and their islands get deposits too.
- **Cutscenes can be turned off** in Settings, from the main menu or the pause menu. Cards still land and change the
  island, but the camera stays where it is. The choice is remembered.
- **Cutscenes run smoothly.** Every card stopped the game three times for about half a second, before, right after and a
  moment after its cutscene, while towns and herds looked at the changed land. That now happens in the background, also
  after edits with the brush. The flight to a card does less work in each frame.
- **Towns no longer make the game stutter.** A finished building made every city on the island plan its streets and houses
  again in the same moment. Now only the cities near it do, one in each frame. Maps for marching and building are worked
  out while the match loads. Large towns late in a match and at high speed stop the game far less too. The rules are
  unchanged: the same match goes the same way.
- **Mounts, vehicles and siege engines.** Two new unit cards, Riders and Siege Crew, use a body that you choose under
  Crafting, War machines, and improve with pieces. A mount is an animal from the region around your hearth, and its riders
  gain its speed and toughness. The Wheel opens the buggy and the bike, with a magic bogarite drive or a loud gas drive.
  Siege Craft opens the catapult and the ballista. The Falling Star, the last research of the Stone Age, opens the Star
  Mortar. It shells the whole battlefield, and an army that has one can shell a town from 900 m away: every star turns a
  building into a ruin. Riders and crews are your own creature. The other nations use all of it by the same rules. All
  numbers are in `82_engines.json`. Saved campaigns still load.
- **Markets and trade.** A new building, the Market, lets nations swap goods. Drop goblins on it to make them traders, and
  click it to open or close it, to choose what you sell, keep and buy, and to shut out single nations. Traders walk to other
  markets with loaded sledges and bring goods back. The other nations build markets and trade by the same rules, also
  between land and water. A battle stops the trade of two nations for four minutes. The table beside your goods shows what
  trading brings in a minute. All numbers are in `72_trade.json`. Saved campaigns still load.
- **Walls that stop attackers.** The new Mason's Yard puts a palisade around your first town. Click it to build a Stone Wall
  and then a Great Wall. Attackers on foot have to break a gate or a stretch of wall first. Climbers, diggers and those with
  wings get past it.
- **Ballista Towers, Net Cages, Trenches and Spore Mines.** Towers with a crew shoot at enemy armies on the map and in
  battles, nets pull flying armies and spies to the ground, trenches slow enemies down and give cover, and hidden mines go
  off under the first enemies who step on them. Other nations build and use all of this too. The numbers are in
  `78_defenses.json`.
- **What to do next.** A slab at the left shows up to three useful steps, from the first gathering to the last push for
  the win, and never runs out. Click a step to see the building, the page of the book or the place on the map it
  needs. Below it are bars for every way to win the island, with a mark for the best rival, the minutes until the
  world ends and who is clearly ahead. It can be folded up. The line at the top now only tells what can't wait.
  All steps are in `98_goals.json`, and other tables can add their own.
- **All in-game text is rewritten** in a plainer, more serious voice: menus, tips, news, the handbook, cards, relics,
  what goblins and the dragon say, and the names on the war map. Some names changed. Ideas are Research, Finds and
  rare items are Relics, Makes is Crafting, the Clubbing Ground is the Training Ground and the Thinking Rock is the
  Elder Stone. Nothing changed in the rules, and saved campaigns still load.
- **Creatures use their natural abilities**, in every nation. Winged people fly on long trips, 60% faster and straight over
  water and cliffs, and walk on short ones. Webbed feet and fins swim, the Many-Legged climbs cliffs, the Digger and the
  Miner's Claws tunnel through rock, and the Serpent crosses land. The Four-Legged carries more, the Two-Legged gathers
  and builds faster, and the Swimmer is quicker on long trips.
- **Traits count.** Speed, strength, toughness, stealth and healing change how people walk, carry, fight, hide and
  recover. All numbers are in "nature" under "town" in `70_towns.json`, and in "skills" of the bodies.
- **Commanders make armies.** A nation starts without armies. Every commander you pick makes one, in the Guild Hall or by
  dropping a goblin on the new line in the book, and takes none of its slots. There is room for three armies, and for
  one more with Spare Hat. An army with neither a commander nor gangs is gone. In older saves, empty armies
  are gone too.
- **Name your creature.** After the cards, write a name on the tag that hangs on the pot, or leave it empty, and ring
  the bell to confirm. The game takes a picture of the creature and adds it to **Creatures you made**, a new chapter
  at the back of the handbook. The collection is kept between games.
- The pictures of the Digger and the Gloomwing show them from the front.
- **Homes, tools and weapons work like the creatures.** Every nation has a base for each, and changes it with pieces, on
  the new Crafting page of the book. The Stone Age has nine bases: Bone Hut, Hide Tent and Mud Den, Hand Axe, Digging Stick
  and Hammer Stone, Heavy Club, Long Spear and Throwing Stick. Later ages can add their own to the pool in the tables.
  Huts, villagers and gangs show what their nation chose.
- **The world teaches the pieces.** When a world card lands, every nation may take one of the three pieces that answer
  it. There are twelve: Stilts, Reed Raft and Fish Hook for floods, Fur Walls, Fur Mittens and Ice Tooth for snow, Smoke
  Pots, Cap Knife and Spore Bag for blight, Deep Well, Water Skin and Dust Cloth for drought.
- **The two players change the world.** Every eight minutes, you and nation 2 each get one world card. Yours waits beside
  the map until you pick it up and choose where it lands. That of nation 2 lands while you play on, mostly on land where
  nobody lives. The other nations get none. Two new rare items each give one more card to choose from.
- **The land matters to towns.** Floods leave ruins, which can be put up again for half the price once the ground is dry.
  Snow, blight and drought slow down the work until a piece makes them harmless. Hearths always stay dry and nobody dies.
- Armies with rafts cross rivers and lakes. Nobody fights on the water.
- **Choose where your town starts.** At the start of every island your hearth is in your hand. Carry it around the land
  inside the ring, read how level the ground is and what lies in reach, and click to set it down. Time waits for you. The
  other nations pick their own places, and a nation that runs itself does too.
- **Towns follow the land.** Streets and places for buildings bend around hills, cliffs and shores, on any kind of town. Where
  the land leaves too little room, slopes and the plain plan are used, so nobody gets fewer places to build.
- **Towns wear into the ground.** Paths appear where goblins walk, and get wider the more is carried along them. The
  ground is bare around buildings and dug level under them. Trees make way for streets, and leave stumps next to buildings.
  In the first two ages, streets are trodden earth. This only changes how the land looks.
- **Buildings go up in steps**, from the ground, inside a scaffold and out of heaps that get smaller.
- **Gather rates.** Under your food, wood and stone stands how much each of them grows or shrinks in a minute. Point at
  them to see what is brought home, what is eaten, what new goblins take, what waits at camps and how long the food
  lasts. Pointing at a goblin, a Storage Camp or a Mushroom Patch shows what it brings in a minute.
- **Runs itself.** A switch under the sea chart lets your nation gather, build, train and go to war without you, by the same
  rules as the others. It glows while it is on, and another click gives you everything back. You can still step in at any
  time. Battles are then fought without you, and the news tells how they went. While one goes on, a plate at the top lets
  you go and watch it with your chief in charge, and take over with the hammock if you like. The switch is saved, and stays on when you
  sail to the next island.
- **Your people look like your creature.** Villagers, commanders, gangs and spies are made from the creature their nation
  built in the lobby: body, skin, cards and stretched parts. So are those of the other nations and of rebels, in
  town, on the march, in battle and on the unit cards. Baskets, sledges, clubs, shields, drums and hats fit any body, and
  a belt shows the nation's color. New bodies and cards need no extra models. Whoever made no creature still has
  goblins.
- **Guild Hall and commanders.** An army now needs a commander, picked from your own goblins in a new building, the
  Guild Hall. Commanders lead in battle as the chief, and four skills say how well: brawn, voice, nerve and charm.
  Up to three can wait off duty, and a retired one goes back to work.
- **Loyalty.** Gangs grow loyal to whoever commands them. Take that commander away, and they may found a small
  rival nation together, part of the army may walk out, or nothing happens. The game shows all three with
  their chances before you decide. Rebels can storm you and be stormed, but can't win an island.
- **Every goblin has a name, skills and a record.** Click one to see them, and give it a name of your own. Named
  goblins and commanders sail along to the next island. The other nations follow the same rules, and armies
  in older saves get a commander for free.
- **Your nation, your way.** New Game and the pause menu lead to a page where you choose the color of your nation, a flag
  (ten patterns, eleven signs, any colors) and how your goblins speak. Five ways of speaking, and every line can be
  replaced with your own. The color and flag show in town, on armies, borders, battles, the war map and the sea chart. If
  another nation had your color, it takes a different one.
- **Banners face you.** They used to be invisible edges when the view was turned, as in every battle.
- **A lobby before the match.** New Game opens a table in a cellar with a bubbling cauldron. Choose the other nations
  and their moods, scroll through the bodies in the bar at the top, draw your cards, redraw the ones you don't keep
  once, and drop the best into the pot. At the end all creatures stand side by side. Yours can stay under a cloth, and
  some of the others do too. Somebody watches from the dark.
- **Bodies decide where a nation starts**: on the land, on the seabed or in the **Deep Dark**, the caves under the
  island. Towns, armies, battles and spies work down there. The paper war map only shows what lies under the sky.
- Two new bodies that start in the Deep Dark, the **Digger** and the **Gloomwing**, and a new creature card, **The
  Second Lunchbox**, which takes no room and lets you play one more card.
- The other nations have moods: steady, sleepy, grumpy and greedy.
- **Templates for building.** Take a building from the shelf and the plan of your kind of town appears on the ground:
  gold plots where it belongs, grey outlines for the other kinds, and dashes where the streets will run. The building
  jumps to a plot when the hand is close, and turns to face its street. You can still build anywhere, and Shift
  switches the jumping off. Each of the seven kinds of town has its own plan. Streets lead to the plots from the
  first hut on, and the wall later goes around them. The other nations build by the same plans.
- **Pixelated look** in the settings turns the large pixels off. The world, battles, creatures, the dragon and the
  buildings on the shelf are then drawn smoothly in full resolution, still with ink outlines and pencil shading. The
  game remembers it. Card pictures, and the signs and lettering on cards, were made as pixel art and stay that way.
- **A handbook** in the game: 21 chapters on how to play and on everything there is, from the first goblin to the end
  of the world, with pictures and all the cards. It opens from the main menu, the pause menu and with H, and the
  game stands still while you read. Its numbers come from the roll tables, so they stay right when those change.
- **Towns grow into cities** with houses, streets, fields and walls. Seven layouts follow the habits of your nation's
  creature: ring, farmstead, tower, spiral, canal, web and burrow towns. They look different in each of the five ages.
- **Only armies fight now.** Single goblins with clubs, their raids and patrols are gone. Fighters in older saves go
  back to work. The Clubbing Ground trains the gangs of your armies.
- **Spies.** Every nation has one slot for a spy beside its armies. It is unseen, steals one rare item or watches
  a town. True sight, smell, webs, creaking floors, tracks in the snow, beasts and other spies give it away, and an
  army can catch it. The others send theirs too. The new idea **The Third Eye** gives your town true sight.
- **The war map.** Zoom far out and ink soaks through the world until it is an old map on a table: hatched mountains,
  little woods, wavy sea lines, ships, a compass, a list of signs and a scroll with the name of the island. Every
  world gets its own names, always the same ones for the same seed. Towns, armies with their marching lines,
  bogarite, giants and the dragon move on it, and armies can be picked up and sent from there. Nothing in 3D is
  drawn underneath, so it is also lighter on the computer. **War map** in the top row turns it off.
- **A main menu**, painted: the three brothers over six stone plates. New Game asks for the island and starts in your
  town, Continue goes on with the saved campaign, and Settings has full screen, vertical sync, art pixels and the size
  of the interface. Multiplayer is there but does nothing yet.
- **The World tab's panel and toolbar are dev tools now.** F1 shows and hides them, in the main menu and in the
  game. The **Dev stuff** plate opens the world generator as before. In the Godot editor nothing changes.
- **A pause menu** on Esc, with saving. Campaigns are also saved every three minutes and when you leave. A new
  campaign keeps the last save of the old one as `campaign_before.bgw`.
- **Everything looks like the main menu**: town, card book, battles, sea chart, creatures, dragon and World deck are
  worn stone with a mossy rim. Cards and speech bubbles are still paper.
- **Armies as cards.** A book at the side of the town view holds your unit cards. Three armies with three slots
  each. Clubbers, Slingers, Shellbacks, Sneaks, Ragers, Drummers and Rusthides, which take two slots. Every one
  fights in its own way.
- **Four kinds of battle**, on a field cut from the place on the map: kingdom, town, bogarite (king of the hill) and
  ambush on a supply line. Gangs fight by themselves, and you can step in at any time.
- **Orders depend on how well you communicate.** Shouting is short and often misheard. Talking Drums carry
  further and add guarding and falling back. Hive Mind reaches everybody and lets you steer a gang by hand.
- **A deck of 16 battle cards**, some only in woods, mud, mountains, cold, heat, the sea or towns.
- **Ideas.** Build a **Thinking Rock** to find out about a fourth and fifth slot, a fourth army, drums and the hive
  mind.
- **Campaigns of five islands.** Whoever wins three first has won. An island is won with three embers from the hearths
  of others, as a city with somebody else's ember in the fire, or as king of the hill on wild crystals. If nobody does
  it in 35 minutes, omens come and the world ends. Then whoever is clearly ahead wins, or the island is drawn.
- **Five ages**, one for each island: Stone, Copper, Iron, Powder and Engine Age. They only move on when an island ends.
- **Islands remember.** How an island ended changes all that follow: higher sea, winter, hot ash, old battlefields and
  more.
- **14 rare items** for gangs that do insanely well and for insane luck. A gang takes its item along to the next
  island, and whoever wipes it out takes it.
- **The sea chart**, rolled up under the goods, with a candle that burns down until the world ends. Once an island is
  over, drag the boat to the next one.
- The other nations train armies, have ideas and go to war, with each other and with you.
- Losses count now: a gang that is wiped out is gone. Winners carry goods or bogarite power home.
- Fixed a crash that could close the game right after a world was built.

## 0.18.0 - 2026-12-29

- **Fighters.** Build a **Clubbing Ground** and drop a goblin on it to give it a club, for 10 wood and 10 stone.
  Dropped there again, it hands the club back and works as before.
- **Raids on supply lines.** Drop a fighter on another nation's land. It waits along their supply line, takes the
  load of a hauler and carries it home. Until it gets there, the load can be won back.
- **Guards.** Drop a fighter on your Storage Camp and it walks up and down the supply line and takes on raiders.
- Nobody dies in these fights. Who is beaten limps home, rests and is fit again.
- **The others do it too.** Nations that run themselves train fighters, guard their lines and start raiding after
  about seven minutes. A red mark shows where, and a click on it takes you there.
- What you hold in your hand against the edge of the view pulls the land along.
- Towns saved by 0.17.0 go on.

## 0.17.0 - 2026-12-29

- **Your stone age town.** Press **Town** in the 3D view. Every nation starts with a hearth and six goblins, and
  you play one of them. The others run themselves.
- **Played by hand.** Pick up goblins and drop them on berries, trees, stone, buildings or the ground. Take buildings
  from the shelf and set them down on the map: Bone Hut, Storage Camp, Mushroom Patch, Flint Bench, Border Totem.
- **Borders.** Finished buildings claim land, marked by stones with a rag in the nation's color. Where two nations
  meet, the land is split. You can only build on your own.
- **Supply lines.** Goods at a camp count once a goblin has hauled them to the hearth on its sledge. The game code can
  already take a load on the way. Raiders to do it come with the fighters.
- A camp grows into a hamlet, a village and a town with the number of its goblins. The age stays the Stone Age.
- Towns are kept in saved worlds. Older worlds open as before, with towns at their start.
- Numbers, buildings and what goblins say are in `tables/70_towns.json`.

## 0.16.0 - 2026-12-29

- **Card book.** **Practice** now opens a book with every creature card, a tab for each part of the body. Pick what
  you want, one card for each part. **Draw a hand** goes back to drawing by chance, and **Surprise me** fills it in.
- **Set practice creatures loose.** Press **Set it loose!**, then click the map as often as you like. Shift sets
  down just one. **Clear practice** takes them off again. They are kept in saved worlds.
- **Hands on the creature.** Drag it to turn it, use the wheel to zoom, and poke it to hear what it thinks. Pull
  the brass pins to change its head, neck, belly, legs, tail and wings. This changes its looks, not its strength.
- A card dragged over the creature shows where it will go, then shrinks into that part in a puff of dust.
- **Give to nation** makes the practice creature that nation's own.
- Animals, giants, the dragon, crystals, shrines and the lair stop growing when you zoom out: about twice their
  size is the most.

## 0.15.0 - 2026-12-28

- **Giants roam the map.** Nine giant creatures walk out of the sea, climb out of caves or fly in, wander about
  for some minutes with rests on the way, and leave again. They keep away from home bases and harm nobody yet.
  Under **Creatures**, **Call it** brings one now and the camera goes along.
- **The dragon is a nation of its own.** Orsmolder the Unpaid lives on a hoard in the mountains. It demands tribute,
  takes gifts, signs peace pacts, picks a single ally, and flies out to burn those it can't stand. A raid takes
  spheres and power. **Talk to the dragon** opens a talk for the chosen nation, **Wake it up** makes it act now.
- **The car drifts.** Hold Space and steer at speed. Letting go gives a push.
- Fixed: after paging through the animals in **Practice**, **Make creature** showed an empty wall.
- Saved worlds keep the giants on their way and what the dragon thinks of everybody. Older worlds open as before.

## 0.14.0 - 2026-12-28

- **Creature creator.** Press **Creatures**, then **Make creature**. Each nation chooses one of six bodies, draws
  a hand of creature cards and plays some of them on it. The creature on the table changes with every card.
  Then it is let loose beside the nation's home base.
- A body sets how many cards it draws and plays. Seven and three are the standard. Winged draws 5, many-legged 6,
  serpent and swimmer 8.
- **40 creature cards** in eight kinds: size, skin, head, back, limbs, tail, element and behavior. One of each kind
  fits on a creature.
- **24 base animals** live near the resource they belong with, on land, in the sea and in caves. They wander,
  swim and fly when you come close. **Animals** in the toolbar hides them.
- **Practice** tries cards on any body or animal. **Let the rest choose** gives every other nation a creature.
- Bodies, animals and cards are data in `40_creatures.json`. Traits such as speed are numbers for the game to
  use later. Nothing fights yet.

## 0.13.0 - 2026-12-28

- **The car is a spy car now.** Key 2 folds out wings and a jet, 3 blows up floaties for racing over water,
  and 4 turns it into a slow submarine with fins, propellers and a periscope. The same key folds it away.
- In the air it pulls up before hills by itself. Under water the camera dives along.
- **Burnouts.** Hold gas and brake together: the wheels spin, smoke and leave skid marks, steering swings the
  tail round, and letting go of the brake launches the car. Hard braking leaves skid marks too.
- The view shows the mode, the height or depth, and what Space and C do.
- On plain wheels the car drives as before.

## 0.12.0 - 2026-12-28

- **Choose where cards land.** After the draw, each card's area follows the mouse over the 3D map. Places
  it can't go are darkened, the area turns red there, and a line says why. A click sets it down and its
  cutscene plays. Works for draws and for **Play this card**.
- The area shows its size now, the size it grows to, and the line a rift will split along.
- Enter lets the world pick the place, Esc lets it pick all that are left, and **Choose places** turns it off.
- When a shrine sets off the draw, that nation picks. While **Let nations work** runs, the world does.
- **Spare home bases** keeps cards away from starts, as before. Switch it off to allow hits on them.
- A world generated or opened while cards are in play waits until they are done.

## 0.11.0 - 2026-12-28

- **Extraction towers** stand over the crystals and draw power by themselves. Four tiers: Basic, Refined,
  Arcane and Grand. Better ones draw faster and make the crystal grow back faster.
- **Workshops** beside every home shrine: a refinery that fills with power and boils it down, an orb
  assembly where a claw sets down an orb and fills it, and a storage for the finished spheres.
- New buttons **Build tower** and **Upgrade tower**. **Distill sphere** now shows the sphere being made.
- **Let nations work** builds and upgrades towers too. The first draw comes a little earlier, after about
  15 minutes of game time instead of 21.
- Towers are saved with the world. Tier numbers are in `30_bogarite.json`. What they cost is up to the game.

## 0.10.0 - 2026-12-28

- **Cutscenes for the world deck.** After the cards are read, the camera flies to each one and it happens
  there: a star ricochets and hits, a volcano rises, a rift opens, an island surfaces, water rises and
  falls, frost, snow and fire spread, and strange lands grow. The world stays paused until the last one ends.
- The land, water and trees on the map change live. Nothing is a recorded video, so every place looks different.
- Click for the next card, Esc to skip them all. **Cutscenes** in the deck's bar turns them off.
- New cards get a fitting scene by themselves, or name one with `scene`.

## 0.9.0 - 2026-12-28

- **Bogarite sets off the world deck.** Nations gather power from crystals, distil it into magic spheres
  and take three of them to the shrine in their home base. Then the world draws.
- Crystals are placed fairly for land and sea nations: the same ones near every home, richer ones
  towards the rivals, and the richest in the caves. The fairness list shows how even they are.
- Crystals and shrines in the 3D view and on the flat map. The balls empty and refill with their power.
- The World deck bar has buttons to try it, and **Let nations work** to watch it run.
- Every number is in `30_bogarite.json`. Terrain, starts and resources of old seeds stay the same, and
  worlds saved earlier get crystals and shrines when opened (format 6).

## 0.8.0 - 2026-12-28

- **World deck:** one trigger pauses the world, shuffles its deck and draws three cards that change the
  map. `WGDeckHud` shows the draw on every player's screen.
- 20 cards with pictures: 8 fantasy biomes that spread, 8 kinds of weather that pass, and 4 upheavals
  that stay (rift, volcano, meteor, new island). Cards are JSON files, like the roll tables.
- 10 fantasy biomes. They only appear through cards or the paint brush, so old seeds stay the same.
- Water can rise, fall and freeze. Ice can be crossed on foot.
- Cards avoid nation starts, follow the seed, and are saved with the world (format 5).
- No more ink line on the horizon.

## 0.7.0 - 2026-12-28

- **Edit** in the 3D view: raise, lower, smooth and flatten the ground, paint biomes, and dig or fill
  caves. Works on land, on the seafloor and in every cave layer, with undo and redo.
- Edits are kept apart from the generated world. They come back when the same seed is generated
  again, are saved with the world, and can be erased by brush or by layer.
- Water, cliffs, routes, resources and fairness follow each edit, with warnings for blocked starts,
  entrances, shafts and caves.
- Edited worlds save as format 4. Older saves still open.

## 0.6.0 - 2026-12-28

- The sea, rivers, lakes and flooded caves are real spaces: a bed with a see-through surface above it.
  Shallows are clear and the deep is dark.
- Zoom in over water to dive. Underwater starts, entrances and growth are on the seafloor.
- Narrow rivers keep their depth between high banks.

## 0.5.0 - 2026-12-28

- New default look, **Sons of Bogarath**: pixel filter, ink outlines, pencil hatching and warm late light.
  The 0.4.0 look is still there as **Look: Plain**.
- **Pixels** slider for the size of the art pixels. The default is 370 across.
- Low-poly trees, rocks, cave mushrooms and sea growth in the new look, set per biome with `props`.
- **Drive** a roadster over the surface or through the caves, in eight colours.

## 0.4.0 - 2026-12-28

- 3D view of the surface, the seafloor and every cave layer, from the whole map down to the ground.
- Terrain drawn in one draw call, with detail that follows the camera (`WGTerrain3D`).
- Hand-drawn shading: stepped light, pencil hatching, inked cliff edges and melted biome borders.
- Water can be hidden to see the seafloor, and the height can be exaggerated from 1x to 4x.
- The flat map is still there: switch **3D** off.

## 0.3.0 - 2026-12-28

- Caves are dry, with a few flooded sections. `flooded_amount` sets how much (up to 10% by default).
- The dry part of each layer always stays one connected space.
- Seabed entrances lead into water. Land entrances and shafts are always dry.
- New `flooded_cave` roll table zone with three biomes.
- Worlds saved by 0.1.0 and 0.2.0 still open.

## 0.2.0 - 2026-12-28

- Nations can start under water. `sea_player_count` sets how many (2 of 6 by default).
- The seafloor has shelves, ridges, trenches and cliffs, 11 biomes in the `ocean` and new
  `deep_ocean` zones, resources (including kelp and coral), and cavern entrances.
- Land and sea nations share one fairness score. Rival distance counts travel across both.
- Resources have an optional `home` that decides whose starter kit they go in.
- Default sea depth is 240 m (was 100) and there are 32 entrances by default (was 24).
- Worlds saved by 0.1.0 still open. Generating an old seed again gives the same land, but new
  seafloor, caverns, starts and entrances.

## 0.1.0 - 2026-12-28

- Seeded generation of land, sea, lakes, rivers with fords, cliffs and ramps.
- Biomes and resources rolled from JSON tables that updates can extend.
- Up to three underground layers of large connected caverns, with surface entrances and shafts.
- Start positions scored for fairness, with automatic rerolls.
- World tab in the editor with map views, saving and opening.
