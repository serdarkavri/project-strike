# External Asset Drop-In Guide (Mixamo, Sketchfab, Poly Haven, itch.io)

This project runs **offline and self-contained**. To replace or expand 3D models, animations, textures or sounds from your links, drop files into the conventions below and re-import in Godot 4.8.

## 1. Mixamo Animations (`mixamo.com`)
- Download character animations as **FBX for Unity / Collada / glTF** (`With Skin` or `Without Skin`, `60 fps` or `30 fps`, **In Place** checked for locomotion clips: `Idle`, `Jog_Fwd`, `Sprint`, `Crouch_Idle`, `Crouch_Fwd`, `Jump`, `Death01`).
- Keep standard Mixamo bone names (`Hips`, `Spine`, `Spine1`, `Spine2`, `Head`, `LeftArm`, `LeftForeArm`, `LeftHand`, `RightArm`, `RightForeArm`, `RightHand`, `LeftUpLeg`, `LeftLeg`, `LeftFoot`, `RightUpLeg`, `RightLeg`, `RightFoot`).
- `ArmIK` (`scripts/actors/arm_ik.gd`) and `SoldierRig` ragdoll (`scripts/actors/soldier_rig.gd`) bind directly to these exact Mixamo bone names.
- Export the updated `AnimationLibrary` to `assets/characters/soldier_anims.res` (keeping clip names `Idle`, `Jog_Fwd`, `Sprint`, `Crouch_Idle`, `Crouch_Fwd`, `Jump`, `Death01`).

## 2. Sketchfab Weapons (`ThatJamGuy` Free FPS Weapons / CC BY 4.0)
1. Orient the weapon mesh in Blender so the **barrel points along `-Z`**, **up is `+Y`**, and the **rear end of the stock/frame sits at the origin** (`0, 0, 0`), scaled in real metres.
2. Name the moving parts exactly `Mag` (magazine or revolver cylinder) and `Bolt` (charging handle / pump / slide).
3. Export as `.glb` into `assets/weapons/<id>.glb` (avoid duplicate embedded textures across sub-meshes to keep APK size small).
4. Create `data/weapons/<id>.tres` (copy `data/weapons/ranger.tres` and tune `grip`, `support`, `magazine_point`, `ejector`, `sight_height`, `muzzle`), then register it in `Game.WEAPONS` (`scripts/core/game.gd`).
5. Add gunfire sounds `assets/sounds/shot_<id>_0.ogg` (and `_1`, `_far`) and list them in `Sfx.NAMES` (`scripts/core/sfx.gd`).

## 3. Poly Haven PBR Textures (`polyhaven.com`)
- Download **1K** (or **2K** for hero surfaces) **Albedo (`_color.jpg`)**, **Normal GL (`_normal.jpg`)**, and **ORM (`_orm.jpg` — R=AO, G=Roughness, B=Metal)** maps.
- Drop into `assets/textures/<surface>_color.jpg`, `<surface>_normal.jpg`, `<surface>_orm.jpg` (`floor`, `concrete`, `plaster`, `metal`, `roof`) to automatically skin `Arena` (`scripts/world/arena.gd`).

## 4. itch.io Godot FPS Assets (`itch.io/game-assets/free/tag-fps/tag-godot`)
- Props (crates, barriers, containers, barrels) go into `assets/props/*.glb` and can be wired into `Arena.HALF_BOXES` / `HALF_BARRELS`.
- **License rule:** Record every external author, title, license (CC0 / CC BY 4.0 / MIT) and URL in both `assets/licenses/CREDITS.md` and `scripts/ui/credits.gd`.
