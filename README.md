# Adapt

A survival and discovery game set on a dramatic, truly three-dimensional Earth-like planet. This is the first test: one coast to walk around, playable in a phone browser.

## What is here

- `game/` is the Godot 4.8 project. `coast.gd` builds the world, `walker.gd` is you, `hud.gd` is the touch controls, `life.gd` is what lies about, your bag, your hands and your thirst, `words.json` holds every thing, recipe and line of text, `main.gd` wakes you on the beach and runs sound and beauty levels, and `shaders/` holds the light, sea and rock.
- `game/world/` is the baked world the game loads. Do not edit it by hand.
- `worldgen/` makes that world. Land shape is in `common.py` and `coast.py`, mountains in `far.py`, clouds in `clouds.py`, the old forest's trees and undergrowth in `plants.py`, things to pick up in `things.py`, short sounds in `effects.py`, and `bake.py` adds the light, plants the forest, and writes which trunks and thickets stand in your way. The forest closes in everywhere except along the trails and in the glades named in `common.py`. `region()` there divides the coast into areas, each with its own plants, colour and floor, and `LANDMARKS` holds the one thing to steer by in each. The things to pick up (`FINDS` in `life.gd`) lie where nature would put them, among more of the same.
- `tools/build-web.sh` builds the browser version into `build/web`.
- `tools/build-hosted.sh` does the same on a clean Linux machine, such as a web host: it fetches Godot 4.8, checks it, then builds. `tools/web/` holds the Home Screen icon and manifest.

## Rebuild the world

    pip install -r worldgen/requirements.txt    # sound also needs ffmpeg
    cd worldgen && for s in coast far clouds textures sound effects things bake; do python3 $s.py; done

## Checks

    godot --headless --path game -- walk                    # walks the whole path, beach to lookout
    godot --headless --path game -- hands                   # finds everything, tries the recipes, drinks, dries out
    godot --path game -- out.png -30,4,8 47,45,-38          # picture from one point towards another
    godot --path game -- out.png life bag:flint,stone:0:1    # picture of the bag with two things in your hands
