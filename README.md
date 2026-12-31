# Adapt

A survival and discovery game set on a dramatic, truly three-dimensional Earth-like planet. This is the first test: one coast to walk around, playable in a phone browser.

## What is here

- `game/` is the Godot 4.8 project. `coast.gd` builds the world, `walker.gd` is you, `hud.gd` is the touch controls, `life.gd` is what lies about, your bag, your hands, your thirst, your health and your injuries, `gate.gd` is the thorn jam that has to be burned and the vines that have to be cut, `campfire.gd` is a fire you make, `dials.gd` is the part of the screen that hardly changes, `words.json` holds every thing, recipe and line of text, `main.gd` wakes you on the beach and runs sound and beauty levels, and `shaders/` holds the light, sea and rock.
- `game/world/` is the baked world the game loads. Do not edit it by hand.
- `worldgen/` makes that world. Land shape is in `common.py` and `coast.py`, mountains in `far.py`, clouds in `clouds.py`, the old forest's trees and undergrowth in `plants.py`, things to pick up in `things.py`, short sounds in `effects.py`, and `bake.py` adds the light, plants the forest, and writes which trunks and thickets stand in your way. The forest closes in everywhere except along the trails and in the glades named in `common.py`. `region()` there divides the coast into areas, each with its own plants, colour and floor, and `LANDMARKS` holds the one thing to steer by in each. The things to pick up (`FINDS` in `life.gd`) lie where nature would put them, among more of the same.
- `tools/build-web.sh` builds the browser version into `build/web`.
- `tools/build-hosted.sh` does the same on a clean Linux machine, such as a web host: it fetches Godot 4.8, checks it, then builds. `tools/web/` holds the Home Screen icon and manifest.

The river and the stream are lines with a water height in `common.py` (`RIVER`, `STREAM`). The land is cut to fit them, and `bake.py` lays the water sheet, the pebble bed and the wet banks along them. After changing `common.py`, delete `worldgen/__pycache__`, because the compiled functions do not notice the change.

## Rebuild the world

    pip install -r worldgen/requirements.txt    # sound also needs ffmpeg
    cd worldgen && for s in coast far clouds textures sound effects things bake slim; do python3 $s.py; done

## Keeping a phone cool

- `slim.py` makes simpler versions of land, stones and things; the engine picks one by how it would look on screen (`coarse` in `main.gd`).
- The engine's first pass, which draws everything once only for depth, is off. Safari hides that it runs on an Apple chip, so the engine would not turn it off by itself.
- `shell.html` drops drawing instructions that change nothing before they reach the browser. Add `#plaingl` to the address to compare without it.
- Check any new scenery with `godot --path game --resolution 960x443 -- tally`, which counts triangles by kind. Aim for 300,000 or fewer.

## Checks

    godot --headless --path game -- walk                    # walks the whole path, beach to lookout
    godot --headless --path game -- hands                   # finds everything, tries the recipes, drinks, dries out
    godot --path game -- out.png -30,4,8 47,45,-38          # picture from one point towards another
    godot --path game -- out.png life bag:flint,stone:0:1    # picture of the bag with two things in your hands
