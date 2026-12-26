# Adapt

A survival and discovery game set on a dramatic, truly three-dimensional Earth-like planet. This is the first test: one coast to walk around, playable in a phone browser.

## What is here

- `game/` is the Godot 4.8 project. `coast.gd` builds the world, `walker.gd` is you, `hud.gd` is the touch controls, `main.gd` runs the opening flight, sound and beauty levels, and `shaders/` holds the light, sea and rock.
- `game/world/` is the baked world the game loads. Do not edit it by hand.
- `worldgen/` makes that world. Land shape is in `common.py` and `coast.py`, mountains in `far.py`, clouds in `clouds.py`, plants in `plants.py`, and `bake.py` adds the light and planting.
- `tools/build-web.sh` builds the browser version into `build/web`.
- `tools/build-hosted.sh` does the same on a clean Linux machine, such as a web host: it fetches Godot 4.8, checks it, then builds. `tools/web/` holds the Home Screen icon and manifest.

## Rebuild the world

    pip install -r worldgen/requirements.txt    # sound also needs ffmpeg
    cd worldgen && for s in coast far clouds textures sound bake; do python3 $s.py; done

## Checks

    godot --headless --path game -- walk                    # walks the whole path, beach to lookout
    godot --path game -- out.png -30,4,8 47,45,-38          # picture from one point towards another
