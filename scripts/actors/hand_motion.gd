class_name HandMotion
extends Resource
## Baked from the M4 animation pack. Everything is in gun space: origin at the
## pistol grip, barrel along -Z. Hand transforms are wrist bones of the arms rig.

const FPS := 30.0

## Eye to gun at rest.
@export var rest_view: Transform3D
## Shoulder-to-finger bone poses of the arms rig at rest, by bone name.
@export var arms_rest: Dictionary
@export var arms_root: Transform3D
@export var right_hand: Transform3D
## Left hand mirrored onto the same grip, for pistols.
@export var left_on_grip: Transform3D
@export var left_on_grip_fingers: Dictionary
## clip name -> {gun, left, magazine: Array[Transform3D], fingers: Array[Dictionary]}
@export var clips: Dictionary
## Turns an arms-rig wrist basis into the soldier rig's, per side ("R", "L").
@export var soldier_wrist: Dictionary
## Soldier finger rotations: "rest", "grip" -> {bone: Quaternion}
@export var soldier_fingers: Dictionary
