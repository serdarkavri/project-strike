class_name MatchController
extends Node3D
## Runs one match: spawning, scoring, objectives, 6-tier killstreaks, pickups and result.

signal player_killed(victim: Combatant, headshot: bool)
signal kill_logged(killer: Combatant, victim: Combatant, weapon_name: String, headshot: bool)
signal event_logged(text: String, color: Color)
signal reward(text: String, points: int)
signal nuke_started(seconds: float, caller: Combatant)
signal finished(player_won: bool, headline: String)

enum Phase { COUNTDOWN, LIVE, OVER }

const COUNTDOWN := 3.0
const RESPAWN_DELAY := 3.0
const KILL_POINTS := 100
const ASSIST_POINTS := 50
const HEADSHOT_POINTS := 25
const PAYBACK_POINTS := 50
const SAVIOR_POINTS := 25
const LONGSHOT_POINTS := 25
const CAPTURE_POINTS := 150
const MULTIKILL_WINDOW := 4.0
const CAPTURE_RADIUS := 4.5
const CAPTURE_SPEED := 0.25
const UAV_SECONDS := 18.0
const COUNTER_UAV_SECONDS := 18.0
const HASTE_SECONDS := 20.0
const SUPER_SOLDIER_SECONDS := 20.0
const NUKE_COUNTDOWN := 5.0
const MAX_DROPPED_WEAPONS := 12

const STREAK_UAV := 4
const STREAK_COUNTER_UAV := 5
const STREAK_HASTE := 6
const STREAK_AIRSTRIKE := 8
const STREAK_SUPER_SOLDIER := 10
const STREAK_NUKE := 25

const TEAM_NAMES: Array[String] = ["BLUE", "RED"]
const TEAM_COLORS: Array[Color] = [Color(0.2, 0.42, 0.75), Color(0.75, 0.22, 0.18)]
## Uniform tint over the soldier texture: team 0 and every second bot in free for all are
## black, team 1 and the others are green. The HUD colours above stay blue and red.
const UNIFORM_COLORS: Array[Color] = [Color(0.3, 0.3, 0.3), Color(0.4, 0.62, 0.3)]
const BOT_NAMES: Array[String] = [
	"Viper", "Atlas", "Nomad", "Echo", "Rook", "Sable", "Kestrel", "Onyx",
	"Drift", "Cobalt", "Flint", "Cipher", "Vector", "Talon", "Ghost", "spectre",
	"Warden", "Zero", "Maverick",
]
const PLAYER_SCENE := preload("res://scenes/player.tscn")
const BOT_SCENE := preload("res://scenes/bot.tscn")

## Seconds per match and score to win, indexed by Game.Mode.
@export var time_limits: Array[float] = [300.0, 360.0, 420.0, 420.0]
@export var score_limits: Array[int] = [25, 50, 200, 8]

var phase: Phase = Phase.COUNTDOWN
var countdown_left := COUNTDOWN
var time_left := 0.0
var combatants: Array[Combatant] = []
var player: Player
var team_scores: Array[float] = [0.0, 0.0]
## Conquest state per point: -1 = red, 0 = neutral, 1 = blue.
var capture: Array[float] = [0.0, 0.0, 0.0]
var point_owner: Array[int] = [-1, -1, -1]
## Active intel & streak timers.
var uav_left := 0.0
var player_jammed_left := 0.0
var nuke_left := -1.0
var nuke_caller: Combatant = null
var pending_streaks: Array[StringName] = []

var _respawns: Dictionary[Combatant, float] = {}
var _multikill: Dictionary[Combatant, Vector2] = {}  # x = count, y = last kill time
var _last_killer_of: Dictionary[Combatant, Combatant] = {}
var _dropped: Array[DroppedWeapon] = []
var _pending_strikes: Array[Dictionary] = []
var _clock := 0.0
var _point_views: Array[StandardMaterial3D] = []

@onready var arena: Arena = $Arena
@onready var actors: Node3D = $Actors
@onready var effects: Effects = $Effects


func _ready() -> void:
	time_left = time_limits[Game.mode]
	_create_combatants()
	if Game.mode == Game.Mode.CONQUEST:
		_create_point_markers()
	for combatant in combatants:
		_spawn(combatant)


func _exit_tree() -> void:
	_pending_strikes.clear()
	_respawns.clear()
	_multikill.clear()
	_last_killer_of.clear()
	_dropped.clear()
	combatants.clear()
	nuke_caller = null
	_point_views.clear()


func is_live() -> bool:
	return phase == Phase.LIVE


func score_limit() -> int:
	return Game.GUN_GAME_LADDER.size() if Game.mode == Game.Mode.GUN_GAME else score_limits[Game.mode]


func standings() -> Array[Combatant]:
	var order := combatants.duplicate()
	order.sort_custom(func(a: Combatant, b: Combatant) -> bool:
		if Game.mode == Game.Mode.GUN_GAME and a.gun_level != b.gun_level:
			return a.gun_level > b.gun_level
		if Game.mode == Game.Mode.FREE_FOR_ALL and a.kills != b.kills:
			return a.kills > b.kills
		return a.score > b.score)
	return order


func respawn_time(combatant: Combatant) -> float:
	return _respawns.get(combatant, 0.0)


## Where a bot should go, or Vector3.INF when the mode has no objective for it.
func objective_for(bot: Combatant) -> Vector3:
	if Game.mode != Game.Mode.CONQUEST:
		return Vector3.INF
	var best := Vector3.INF
	var best_cost := INF
	for i in arena.conquest_points.size():
		if point_owner[i] == bot.team:
			continue
		# Stable per-bot bias spreads the team over several points.
		var bias := float((bot.get_index() * 7 + i * 13) % 5) * 7.0
		var cost := bot.global_position.distance_to(arena.conquest_points[i]) + bias
		if cost < best_cost:
			best_cost = cost
			best = arena.conquest_points[i]
	return best


## `held` means `at` is the pose of the gun in the hands, so it keeps that pose as it leaves them.
func spawn_dropped_weapon(state: WeaponState, at: Transform3D, throw_vel: Vector3, held := false, spin := Vector3.ZERO) -> void:
	if state == null or state.data == null or not is_inside_tree():
		return
	var valid_list: Array[DroppedWeapon] = []
	for dw in _dropped:
		if is_instance_valid(dw):
			valid_list.append(dw)
	_dropped = valid_list
	while _dropped.size() >= MAX_DROPPED_WEAPONS:
		var oldest: DroppedWeapon = _dropped.pop_front() as DroppedWeapon
		if is_instance_valid(oldest):
			oldest.queue_free()
	if held:
		at = at.orthonormalized() * Transform3D(Basis(Vector3.BACK, -PI * 0.5), Vector3.ZERO)
	var pickup := DroppedWeapon.create(state, at, throw_vel, spin)
	pickup.add_to_group("dropped_weapons")
	effects.add_child(pickup)
	_dropped.append(pickup)


func use_killstreak(user: Combatant) -> void:
	if user != player or pending_streaks.is_empty() or not is_live():
		return
	var streak_id: StringName = pending_streaks.pop_back() as StringName
	_activate_streak(user, streak_id)


func _activate_streak(user: Combatant, streak_id: StringName) -> void:
	match streak_id:
		&"uav":
			if user == player:
				uav_left = UAV_SECONDS
				reward.emit("UAV ONLINE", 0)
			event_logged.emit("%s deployed UAV" % user.display_name, Color(0.35, 0.72, 1.0))
		&"counter_uav":
			if user.is_enemy(player):
				player_jammed_left = COUNTER_UAV_SECONDS
			elif user == player:
				reward.emit("COUNTER-UAV ONLINE", 0)
			event_logged.emit("%s deployed Counter-UAV" % user.display_name, Color(0.95, 0.65, 0.25))
		&"haste":
			user.haste_left = HASTE_SECONDS
			if user == player:
				reward.emit("HASTE ACTIVE", 0)
			event_logged.emit("%s activated Haste" % user.display_name, Color(0.18, 0.9, 0.62))
		&"airstrike":
			if user == player:
				reward.emit("AIRSTRIKE INBOUND", 0)
			event_logged.emit("%s called an Airstrike" % user.display_name, Color(1.0, 0.45, 0.3))
			_airstrike(user)
		&"super_soldier":
			user.super_soldier_left = SUPER_SOLDIER_SECONDS
			user.health = user.max_health()
			user.health_changed.emit(user.health, user.max_health())
			if user == player:
				reward.emit("SUPER SOLDIER", 0)
			event_logged.emit("%s became Super Soldier" % user.display_name, Color(0.18, 0.9, 0.62))
		&"nuke":
			if nuke_left < 0.0:
				nuke_left = NUKE_COUNTDOWN
				nuke_caller = user
				nuke_started.emit(NUKE_COUNTDOWN, user)
				Sfx.play(&"nuke_alarm", 1.0, -3.0, &"UI")
				event_logged.emit("%s LAUNCHED TACTICAL NUKE!" % user.display_name.to_upper(), Color(1.0, 0.22, 0.22))


func _physics_process(delta: float) -> void:
	_clock += delta
	match phase:
		Phase.COUNTDOWN:
			countdown_left -= delta
			if countdown_left <= 0.0:
				phase = Phase.LIVE
				event_logged.emit("Match started — %s" % Game.MODE_NAMES[Game.mode], Color(0.18, 0.9, 0.62))
		Phase.LIVE:
			time_left = maxf(time_left - delta, 0.0)
			uav_left = maxf(uav_left - delta, 0.0)
			player_jammed_left = maxf(player_jammed_left - delta, 0.0)
			_tick_respawns(delta)
			_tick_strikes(delta)
			if Game.mode == Game.Mode.CONQUEST:
				_tick_conquest(delta)
			if nuke_left >= 0.0:
				nuke_left -= delta
				if nuke_left <= 0.0:
					_detonate_nuke()
					return
			_check_end()


func _detonate_nuke() -> void:
	nuke_left = -1.0
	effects.nuke_flash(Vector3.ZERO)
	Sfx.play_at(&"explosion", Vector3.ZERO, 0.6, 8.0)
	for other in combatants:
		if other.alive and (nuke_caller == null or nuke_caller.is_enemy(other)):
			other._last_hit_impulse = Vector3.UP * 18.0
			other._last_hit_blast = true
			other.take_damage(500.0, nuke_caller, false, "Tactical Nuke", Vector3.ZERO)
	_finish(nuke_caller)


func _create_combatants() -> void:
	player = PLAYER_SCENE.instantiate()
	player.display_name = "You"
	player.perk = Game.perk
	_register(player, 0 if Game.is_team_mode() else -1)
	for i in Game.bot_count:
		var bot: Bot = BOT_SCENE.instantiate()
		bot.display_name = BOT_NAMES[i % BOT_NAMES.size()]
		bot.perk = (randi() % Game.PERK_NAMES.size()) as Game.Perk
		_register(bot, (i + 1) % 2 if Game.is_team_mode() else -1)
		bot.set_body_color(UNIFORM_COLORS[bot.team if bot.team >= 0 else i % 2])


func _register(combatant: Combatant, team: int) -> void:
	combatant.team = team
	combatant.controller = self
	actors.add_child(combatant)
	combatant.died.connect(_on_died)
	combatants.append(combatant)


func _spawn(combatant: Combatant) -> void:
	var loadout_data := _loadout_for(combatant)
	var attach_maps: Array = []
	if combatant == player and Game.mode != Game.Mode.GUN_GAME:
		attach_maps = [Game.primary_attachments, Game.secondary_attachments]
	elif combatant != player and Game.mode != Game.Mode.GUN_GAME:
		attach_maps = [_random_bot_attachments(false), _random_bot_attachments(true)]
	combatant.spawn_at(_pick_spawn(combatant), loadout_data, attach_maps)


func _random_bot_attachments(is_secondary: bool) -> Dictionary:
	if is_secondary:
		return AttachmentData.default_loadout_map(true)
	var optics: Array[StringName] = [&"iron", &"coyote", &"holo", &"acog"]
	var barrels: Array[StringName] = [&"barrel_none", &"barrel_none", &"suppressor", &"muzzle_brake"]
	var rails: Array[StringName] = [&"rail_none", &"laser_green", &"laser_red"]
	var camos: Array[StringName] = [&"camo_default", &"camo_slate", &"camo_desert", &"camo_stealth"]
	return {
		"optic": optics.pick_random(),
		"barrel": barrels.pick_random(),
		"rail": rails.pick_random(),
		"camo": camos.pick_random(),
	}


func _loadout_for(combatant: Combatant) -> Array[WeaponData]:
	if Game.mode == Game.Mode.GUN_GAME:
		return [Game.weapon(Game.GUN_GAME_LADDER[combatant.gun_level])]
	if combatant == player:
		return [Game.weapon(Game.primary), Game.weapon(Game.secondary)]
	return [Game.weapons_in_slot(WeaponData.Slot.PRIMARY).pick_random(),
		Game.weapons_in_slot(WeaponData.Slot.SECONDARY).pick_random()]


## Picks the spawn furthest from living enemies, and not on top of anyone.
func _pick_spawn(combatant: Combatant) -> Transform3D:
	var options: Array = []
	if combatant.team >= 0:
		options = arena.spawns[combatant.team]
	else:
		options = arena.spawns[0] + arena.spawns[1]
	var best: Transform3D = options[0]
	var best_score := -INF
	for option: Transform3D in options:
		var nearest := 40.0
		var penalty := randf() * 4.0
		for other in combatants:
			if not other.alive or other == combatant:
				continue
			var distance := other.global_position.distance_to(option.origin)
			if distance < 1.5:
				penalty += 100.0
			if combatant.is_enemy(other):
				nearest = minf(nearest, distance)
		if nearest - penalty > best_score:
			best_score = nearest - penalty
			best = option
	return best


func _tick_respawns(delta: float) -> void:
	for combatant: Combatant in _respawns.keys():
		_respawns[combatant] -= delta
		if _respawns[combatant] <= 0.0:
			_respawns.erase(combatant)
			_spawn(combatant)


func _on_died(victim: Combatant, killer: Combatant, headshot: bool, weapon_name: String) -> void:
	victim.deaths += 1
	_respawns[victim] = RESPAWN_DELAY
	if victim == player:
		pending_streaks.clear()
	for helper in victim.damage_log:
		if helper != killer and is_instance_valid(helper) and victim.damage_log[helper] >= 30.0:
			helper.assists += 1
			_award(helper, "ASSIST", ASSIST_POINTS)
	if killer != null and killer != victim:
		_credit_kill(killer, victim, headshot)
		_last_killer_of[victim] = killer
	elif Game.mode == Game.Mode.GUN_GAME:
		victim.gun_level = maxi(victim.gun_level - 1, 0)
	kill_logged.emit(killer, victim, weapon_name, headshot)
	if is_live():
		_check_end()


func _credit_kill(killer: Combatant, victim: Combatant, headshot: bool) -> void:
	killer.kills += 1
	killer.streak += 1
	_award(killer, "ENEMY DOWN", KILL_POINTS)
	if headshot:
		_award(killer, "HEADSHOT", HEADSHOT_POINTS)
	if _last_killer_of.get(killer) == victim:
		_last_killer_of.erase(killer)
		_award(killer, "PAYBACK", PAYBACK_POINTS)
	if killer.global_position.distance_to(victim.global_position) > 35.0:
		_award(killer, "LONGSHOT", LONGSHOT_POINTS)
	# Savior bonus: victim recently damaged an ally of killer.
	for ally in combatants:
		if ally == killer or not ally.alive or killer.is_enemy(ally):
			continue
		var hit_time: float = ally.last_damage_at.get(victim, -100.0)
		if ally.clock - hit_time <= 3.0:
			_award(killer, "SAVIOR", SAVIOR_POINTS)
			break

	var chain: Vector2 = _multikill.get(killer, Vector2(0, -100))
	chain = Vector2(chain.x + 1 if _clock - chain.y <= MULTIKILL_WINDOW else 1.0, _clock)
	_multikill[killer] = chain
	if chain.x >= 2:
		_award(killer, ["DOUBLE KILL", "TRIPLE KILL", "MULTI KILL"][mini(int(chain.x) - 2, 2)], 25 * int(chain.x))
	if Game.mode == Game.Mode.TEAM_DEATHMATCH and killer.team >= 0:
		team_scores[killer.team] += 1
	if Game.mode == Game.Mode.GUN_GAME:
		killer.gun_level += 1
		if killer.gun_level < Game.GUN_GAME_LADDER.size() and killer.alive:
			killer.set_loadout(_loadout_for(killer))

	var shift := 1 if killer.perk == Game.Perk.ACCELERATE else 0
	var granted: StringName = &""
	var label := ""
	if killer.streak == STREAK_UAV - shift:
		granted = &"uav"
		label = "UAV READY"
	elif killer.streak == STREAK_COUNTER_UAV - shift:
		granted = &"counter_uav"
		label = "COUNTER-UAV READY"
	elif killer.streak == STREAK_HASTE - shift:
		granted = &"haste"
		label = "HASTE READY"
	elif killer.streak == STREAK_AIRSTRIKE - shift:
		granted = &"airstrike"
		label = "AIRSTRIKE READY"
	elif killer.streak == STREAK_SUPER_SOLDIER - shift:
		granted = &"super_soldier"
		label = "SUPER SOLDIER READY"
	elif killer.streak == STREAK_NUKE - shift:
		granted = &"nuke"
		label = "TACTICAL NUKE READY"

	if killer == player:
		player_killed.emit(victim, headshot)
		if granted != &"":
			if pending_streaks.size() >= 3:
				pending_streaks.pop_front()
			pending_streaks.append(granted)
			reward.emit(label, 0)
			Sfx.play(&"streak_ready", 1.0, -4.0, &"UI")
	elif granted != &"" and granted != &"nuke":
		# Bots deploy support streaks automatically so players experience Counter-UAV jamming.
		_activate_streak(killer, granted)


func _award(combatant: Combatant, text: String, points: int) -> void:
	combatant.score += points
	if combatant == player:
		reward.emit(text, points)


func _airstrike(user: Combatant) -> void:
	var targets: Array[Vector3] = []
	for other in combatants:
		if other.alive and user.is_enemy(other):
			targets.append(other.global_position)
	targets.shuffle()
	for i in mini(targets.size(), 4):
		_pending_strikes.append({
			"delay": 0.8 * float(i + 1),
			"pos": targets[i] + Vector3.UP * 0.4,
			"user": user,
		})


func _tick_strikes(delta: float) -> void:
	if _pending_strikes.is_empty():
		return
	var remaining: Array[Dictionary] = []
	for strike: Dictionary in _pending_strikes:
		var delay: float = (strike.delay as float) - delta
		if delay <= 0.0:
			var user := strike.user as Combatant
			if is_instance_valid(user):
				Grenade.explode(effects, strike.pos as Vector3, 8.0, 180.0, user, "Airstrike")
		else:
			strike.delay = delay
			remaining.append(strike)
	_pending_strikes = remaining


func _tick_conquest(delta: float) -> void:
	for i in capture.size():
		var presence := [0, 0]
		var occupants: Array[Combatant] = []
		for combatant in combatants:
			var offset := combatant.global_position - arena.conquest_points[i]
			if combatant.alive and absf(offset.y) < 2.5 and Vector2(offset.x, offset.z).length() < CAPTURE_RADIUS:
				presence[combatant.team] += 1
				occupants.append(combatant)
		var push := signi(presence[0] - presence[1])
		capture[i] = clampf(capture[i] + push * CAPTURE_SPEED * delta, -1.0, 1.0)
		var owner_before := point_owner[i]
		if capture[i] >= 1.0:
			point_owner[i] = 0
		elif capture[i] <= -1.0:
			point_owner[i] = 1
		elif (point_owner[i] == 0 and capture[i] <= 0.0) or (point_owner[i] == 1 and capture[i] >= 0.0):
			point_owner[i] = -1
		if point_owner[i] != owner_before and point_owner[i] >= 0:
			for combatant in occupants:
				if combatant.team == point_owner[i]:
					_award(combatant, "POINT %s CAPTURED" % "ABC"[i], CAPTURE_POINTS)
		if point_owner[i] >= 0:
			team_scores[point_owner[i]] += delta
		var color := TEAM_COLORS[point_owner[i]] if point_owner[i] >= 0 else Color(0.8, 0.8, 0.8)
		_point_views[i].albedo_color = Color(color, 0.35)


func _create_point_markers() -> void:
	for point in arena.conquest_points:
		var mesh := CylinderMesh.new()
		mesh.top_radius = CAPTURE_RADIUS
		mesh.bottom_radius = CAPTURE_RADIUS
		mesh.height = 0.04
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mesh.material = material
		_point_views.append(material)
		var view := MeshInstance3D.new()
		view.mesh = mesh
		view.position = point + Vector3.UP * 0.03
		add_child(view)


func _check_end() -> void:
	var limit := float(score_limit())
	var reached := false
	match Game.mode:
		Game.Mode.FREE_FOR_ALL:
			reached = standings()[0].kills >= limit
		Game.Mode.GUN_GAME:
			reached = standings()[0].gun_level >= limit
		_:
			reached = maxf(team_scores[0], team_scores[1]) >= limit
	if reached or time_left <= 0.0:
		_finish()


func _finish(forced_winner: Combatant = null) -> void:
	phase = Phase.OVER
	var won := false
	var headline := ""
	if forced_winner != null:
		won = forced_winner == player or (Game.is_team_mode() and forced_winner.team == player.team)
		headline = "TACTICAL NUKE VICTORY" if won else "%s NUKE VICTORY" % forced_winner.display_name.to_upper()
	elif Game.is_team_mode():
		if int(team_scores[0]) == int(team_scores[1]):
			headline = "DRAW"
		else:
			won = team_scores[0] > team_scores[1]
			headline = "%s TEAM WINS" % TEAM_NAMES[0 if won else 1]
	else:
		var winner := standings()[0]
		won = winner == player
		headline = "YOU WIN" if won else "%s WINS" % winner.display_name.to_upper()
	Game.xp += player.score + (500 if won else 100)
	Game.total_kills += player.kills
	Game.total_deaths += player.deaths
	Game.matches_won += 1 if won else 0
	Game.save_profile()
	finished.emit(won, headline)
