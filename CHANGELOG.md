# Changelog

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
