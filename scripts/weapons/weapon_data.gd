class_name WeaponData
extends Resource
## Static tuning for one weapon. Edit the .tres files in res://data/weapons.

enum Slot { PRIMARY, SECONDARY }
enum Reload { MAGAZINE, SHELLS, CYLINDER }

@export var id: StringName
@export var display_name := ""
@export var slot: Slot = Slot.PRIMARY
@export var automatic := true
@export var damage := 25.0
@export var headshot_multiplier := 1.6
@export var pellets := 1
@export var rounds_per_minute := 650.0
@export var magazine := 30
@export var reserve := 120
@export var reload_time := 2.2
## Cone half-angle in degrees.
@export var hip_spread := 2.2
@export var aim_spread := 0.25
## Camera kick per shot in degrees.
@export var recoil := 0.7
@export var max_range := 90.0
@export var aim_fov := 50.0
@export var move_multiplier := 1.0
@export var has_scope := false

@export_group("Model")
## Barrel along -Z, rear end at the origin, real size. Optional child meshes
## "Mag" and "Bolt" are animated.
@export var model: PackedScene
## Points on the gun in metres: x = distance from the rear end, y = height
## above the middle of the model's bounding box.
@export var grip := Vector2(0.268, -0.045)
@export var support := Vector2(0.55, 0.037)
@export var magazine_point := Vector2(0.425, -0.07)
@export var ejector := Vector2(0.4, 0.06)
## Centre of the sight picture; sight_side moves it left or right.
@export var sight_height := 0.14
@export var sight_side := 0.0
## Metres from the rear end of the gun to the rear sight. 0 keeps the old placement.
@export var sight_back := 0.0
## The model already has a front post, so no extra marker is added.
@export var builtin_front_sight := false
@export var muzzle := Vector2(0.86, 0.065)
## Degrees the firing hand is rolled forward on stocks without a pistol grip.
@export var grip_tilt := 0.0
@export var model_scale := 1.0
@export var aim_pitch_deg := 0.0
@export var reload_style: Reload = Reload.MAGAZINE
## Metres the "Bolt" mesh travels: a pump, or a bolt held open when empty.
@export var bolt_travel := 0.0
@export var pump_action := false
## Metres from the eye to the grip while aiming.
@export var aim_distance := 0.2
## Metres the first-person shoulders are lowered, to keep forearms out of view.
@export var arms_drop := 0.0
## Extra first-person offset for bulky guns.
@export var hip_offset := Vector3.ZERO

@export_group("Sound")
@export var shot_sounds := 2
@export var reload_sound: StringName = &"reload_rifle"


func seconds_per_shot() -> float:
	return 60.0 / rounds_per_minute


func is_pistol() -> bool:
	return slot == Slot.SECONDARY
