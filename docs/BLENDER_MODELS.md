# Main things are Blender models

Samuel, Dec 24: "Every main component needs to be built in blender." / "The game needs the
realism." / "The idea is good. Just the models look like Roblox." / of the helicopter: "looks like
a bunch of rectangles put together." So a thing that somebody looks at is modelled, with a baked
surface. Flat-coloured boxes are only what stands there until the model is uploaded.

## How it should look
- As a real piece of military or industrial equipment. Look at how the real one is built and keep
  its proportions, then EON's red slit where it is EON's.
- Big shapes flow: one continuous skin (loft, subdivision, lathe) with panel lines *in* the skin.
  Not boxes laid on each other, not a crowd of little plates.
- Detail where the eye goes: hinges, hydraulics, cable runs, hatches, grilles, stencils.
- Used, not wrecked: paint worn at the edges, dirt in the corners, rain streaks. Muted colours.

## The surface: assets/kit/bake.py
Read its head. One atlas (Color, Normal, Roughness, Metalness) for a whole set, 2048 at most, 1024
for small sets. Bolts, seams, rivets, vents' slats, cables lying on a plate and raised letters are
`highs`: baked on, no triangles. (As real geometry they also shred the atlas into thousands of
islands.) What glows is a mesh of its own, `Glow`, outside the atlas: the game lights it.
Moving pieces are meshes of their own, with the origin (centre in parts.json) where the code wants it.

## Limits
- A mesh: under 10,000 triangles. A set: about 25,000, fewer for what stands around often
  (800 to 4,000 for a prop that is there ten times). Phones play this.
- At most 40 meshes for a set. One atlas for a set, two for a large one.
- No new images or meshes are uploaded by anybody but the main session, after Samuel's yes.

## Files
`assets/<set>/build_<set>.py` writes `<set>.glb`, `parts.json` and `renders/`. parts.json as in
assets/tower (`props` with `meshes`: size, center, color, material, triangles) and, new,
`"atlas": "<Name>"` at the top; meshes that are not on it have `"plain": true`. The GLB holds the
textures. tools/make_models.py turns uploaded ids into src/server/Models.

The game asks Props.place / Props.stand (server/Props.luau): the model if it is there, else the
parts that stand there now. Keep the parts as they are for that, and keep all collision, sizes,
attributes and names: the model is only the look. Test both with
`python3 tools/make_models.py --pretend DIR` and `ROGUE_MODELS=DIR`.

## This Mac has 8 GB and several people work on it
Every bake and render goes through `tools/blender.sh` (one at a time; it waits). While you shape,
render small and few: `spp=24`, 900 px, one or two views, no bake. Bake when the shape is right.
Look at your own pictures, hard, before you say it is done: would somebody take it for a photo of
a model kit, or for Roblox parts?

## Before an upload

`python3 tools/one_mesh.py assets/silo/silo.glb OUT.glb`, and OUT is what goes up. Roblox makes a MeshPart of every primitive, and a bake leaves one for each material a mesh had: 21 meshes came in as 74.

Baked surfaces are pale next to plain parts. Lights set for the parts burn them white: about a quarter of the brightness was right at the silos.
