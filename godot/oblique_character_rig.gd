class_name ObliqueCharacterRig
extends Node2D

## 《鬼谷八荒》同款 2.5D 战场人物视角：
## 修长挺拔的唐宋工笔 3/4 侧正面立绘骨骼（复用《归鞘》离线烘焙部件 + 左右镜像翻转 + 脚底动态墨影）

const SHADER_CHAR := preload("res://assets/shaders/ink_character.gdshader")
const SHADER_RIBBON := preload("res://assets/shaders/ink_wash/ink_ribbon_verlet.gdshader")

var archetype: String = "hero"
var weapon_kind: String = "hanjian"
var _custom_profile: Dictionary = {}
var facing_x: float = 1.0
var _walk_phase: float = 0.0
var _attack_swing: float = 0.0
var _attack_dir: float = 1.0
var _action_style: String = "blade"  # sword | blade | wine_fire
var _hit_flash_t: float = 0.0

var _visual_root: Node2D
var _hip_pivot: Node2D
var _torso_pivot: Node2D
var _head_pivot: Node2D
var _coat_tail: Node2D
var _leg_b: Node2D
var _shin_b: Node2D
var _leg_f: Node2D
var _shin_f: Node2D
var _arm_b: Node2D
var _forearm_b: Node2D
var _arm_f: Node2D
var _forearm_f: Node2D
var _weapon_pivot: Node2D
var _weapon_spr: Sprite2D
var _scabbard_node: Node2D
var _realm_layer: Node2D
var _realm_ring: Polygon2D
var _realm_orb: Node2D
var _realm_seal: Polygon2D
var _wuxing_sigil: Polygon2D
var _torso_spr: Sprite2D
var _head_spr: Sprite2D

var _cloak_line: Line2D
var _cloak_pts: PackedVector2Array = PackedVector2Array()
var _char_mat: ShaderMaterial

static var _tex_cache: Dictionary = {}


func setup(p_archetype: String, p_weapon: String = "hanjian", scale_mult: float = 1.45) -> void:
	archetype = p_archetype
	weapon_kind = p_weapon
	_custom_profile = {}
	scale = Vector2(scale_mult, scale_mult)
	if is_inside_tree():
		_build_rig()


func setup_profile(profile: Dictionary, scale_mult: float = 1.55) -> void:
	archetype = String(profile.get("id", "bandit"))
	weapon_kind = "custom"
	_custom_profile = profile
	scale = Vector2(scale_mult, scale_mult)
	if is_inside_tree():
		_build_rig()


func _ready() -> void:
	if _visual_root == null:
		_build_rig()


func _load_tex(path: String) -> Texture2D:
	if _tex_cache.has(path):
		return _tex_cache[path] as Texture2D
	if ResourceLoader.exists(path):
		var t := load(path) as Texture2D
		if t != null:
			_tex_cache[path] = t
		return t
	return null


func _attach_part(parent: Node2D, path: String, pivot_logical: Vector2, z: int = 0, tint: Color = Color.WHITE) -> Sprite2D:
	var tex := _load_tex(path)
	if tex == null:
		return null
	var spr := Sprite2D.new()
	spr.texture = tex
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	spr.centered = false
	spr.offset = -pivot_logical * 2.0
	spr.scale = Vector2(0.125, 0.125)
	spr.z_index = z
	var prof_tint: Color = _custom_profile.get("tint", Color.WHITE)
	spr.modulate = Color(tint.r * prof_tint.r, tint.g * prof_tint.g, tint.b * prof_tint.b, tint.a)
	spr.material = _char_mat
	parent.add_child(spr)
	return spr


func _part_paths() -> Dictionary:
	if not _custom_profile.is_empty():
		var pv: Dictionary = _custom_profile.get("pivots", {})
		return {
			"head": _custom_profile["head"], "head_p": pv.get("head", Vector2(50, 72)),
			"torso": _custom_profile["torso"], "torso_p": pv.get("torso", Vector2(52, 74)),
			"tail": _custom_profile["tail"], "tail_p": pv.get("tail", Vector2(48, 14)),
			"arm_u": _custom_profile["arm_u"], "arm_f": _custom_profile["arm_f"], "hand": _custom_profile["hand"],
			"thigh": _custom_profile["thigh"], "shin": _custom_profile["shin"],
			"wpn": _custom_profile["wpn"], "wpn_p": pv.get("wpn", Vector2(28, 42)),
			"has_scabbard": false,
		}
	var c := "res://assets/textures/ink_library/chars/"
	var e := c + "enemies/"
	match archetype:
		"hero_sword":
			return {
				"head": c + "sword_hero_head.png", "head_p": Vector2(64, 74),
				"torso": c + "sword_hero_torso.png", "torso_p": Vector2(52, 74),
				"tail": c + "sword_hero_coat_tail.png", "tail_p": Vector2(48, 14),
				"arm_u": c + "sword_hero_arm_upper.png", "arm_f": c + "sword_hero_arm_forearm.png", "hand": c + "sword_hero_arm_fingers.png",
				"thigh": c + "sword_hero_thigh.png", "shin": c + "sword_hero_shin.png",
				"wpn": c + "sword_hero_hanjian.png", "wpn_p": Vector2(18, 36),
				"scabbard": c + "sword_hero_scabbard.png", "has_scabbard": true,
			}
		"hero_wine":
			return {
				"head": c + "wine_hero_head.png", "head_p": Vector2(64, 74),
				"torso": c + "wine_hero_torso.png", "torso_p": Vector2(52, 74),
				"tail": c + "wine_hero_coat_tail.png", "tail_p": Vector2(48, 14),
				"arm_u": c + "wine_hero_arm_upper.png", "arm_f": c + "wine_hero_arm_forearm.png", "hand": c + "wine_hero_arm_fingers.png",
				"thigh": c + "wine_hero_thigh.png", "shin": c + "wine_hero_shin.png",
				"wpn": c + "wine_hero_gourd.png", "wpn_p": Vector2(28, 38),
				"has_scabbard": false,
			}
		"boss":
			return {
				"head": c + "boss_head.png", "head_p": Vector2(64, 88),
				"torso": c + "boss_torso.png", "torso_p": Vector2(64, 76),
				"tail": c + "boss_coat_tail.png", "tail_p": Vector2(58, 14),
				"arm_u": c + "boss_arm_upper.png", "arm_f": c + "boss_arm_forearm.png", "hand": c + "boss_arm_fingers.png",
				"thigh": c + "boss_thigh.png", "shin": c + "boss_shin.png",
				"wpn": c + "boss_blade.png", "wpn_p": Vector2(24, 42),
				"has_scabbard": false,
			}
		"bandit":
			return {
				"head": e + "head_bandit_scarf.png", "head_p": Vector2(48, 68),
				"torso": e + "torso_bandit_vest.png", "torso_p": Vector2(52, 74),
				"tail": e + "tail_bandit_hem.png", "tail_p": Vector2(48, 14),
				"arm_u": e + "bandit_arm_upper.png", "arm_f": e + "bandit_forearm.png", "hand": e + "bandit_hand_open.png",
				"thigh": e + "bandit_thigh.png", "shin": e + "bandit_shin.png",
				"wpn": e + "wpn_bandit_saber.png", "wpn_p": Vector2(28, 34),
				"has_scabbard": false,
			}
		"archer":
			return {
				"head": e + "head_archer_strawhood.png", "head_p": Vector2(50, 72),
				"torso": e + "torso_archer_cloak.png", "torso_p": Vector2(50, 74),
				"tail": e + "tail_archer_cloak.png", "tail_p": Vector2(48, 14),
				"arm_u": e + "archer_arm_upper.png", "arm_f": e + "archer_forearm.png", "hand": e + "archer_hand_draw.png",
				"thigh": e + "archer_thigh.png", "shin": e + "archer_shin.png",
				"wpn": e + "wpn_enemy_bow_idle.png", "wpn_p": Vector2(32, 72),
				"has_scabbard": false,
			}
		"brute":
			return {
				"head": e + "head_axe_demonmask.png", "head_p": Vector2(54, 74),
				"torso": e + "torso_axe_barechest.png", "torso_p": Vector2(59, 76),
				"tail": e + "tail_axe_pelt.png", "tail_p": Vector2(52, 14),
				"arm_u": e + "axe_arm_upper.png", "arm_f": e + "axe_forearm.png", "hand": e + "axe_hand_grip.png",
				"thigh": e + "axe_thigh.png", "shin": e + "axe_shin.png",
				"wpn": e + "wpn_heavy_axe.png", "wpn_p": Vector2(46, 72),
				"has_scabbard": false,
			}
		_:
			return {
				"head": c + "hero_head.png", "head_p": Vector2(64, 74),
				"torso": c + "hero_torso.png", "torso_p": Vector2(52, 74),
				"tail": c + "hero_coat_tail.png", "tail_p": Vector2(48, 14),
				"arm_u": c + "hero_arm_upper.png", "arm_f": c + "hero_arm_forearm.png", "hand": c + "hero_arm_fingers.png",
				"thigh": c + "hero_thigh.png", "shin": c + "hero_shin.png",
				"wpn": c + "hero_tangdao.png", "wpn_p": Vector2(18, 36),
				"has_scabbard": true,
			}


func _build_rig() -> void:
	for ch in get_children():
		ch.queue_free()

	InkTheme.add_ground_shadow(self, Vector2(38.0, 16.0), 1.0)

	_char_mat = ShaderMaterial.new()
	_char_mat.shader = SHADER_CHAR
	_char_mat.set_shader_parameter("sumi_grade", 0.22)
	_char_mat.set_shader_parameter("brush_edge", 0.14)
	_char_mat.set_shader_parameter("hit_flash", 0.0)
	_char_mat.set_shader_parameter("aura_strength", 0.0)

	_visual_root = Node2D.new()
	add_child(_visual_root)

	if not _custom_profile.is_empty():
		var single_path := String(_custom_profile.get("sprite_path", ""))
		if not single_path.is_empty():
			var single_tex := _load_tex(single_path)
			if single_tex != null:
				_hip_pivot = Node2D.new()
				_hip_pivot.position = Vector2(0.0, -18.0)
				_visual_root.add_child(_hip_pivot)
				_torso_pivot = Node2D.new()
				_hip_pivot.add_child(_torso_pivot)
				var spr := Sprite2D.new()
				spr.texture = single_tex
				spr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
				spr.centered = true
				var tex_h := maxf(1.0, float(single_tex.get_height()))
				var target_h := 64.0 if String(_custom_profile.get("role", "")) == "boss" else 52.0
				var sc := target_h / tex_h
				spr.scale = Vector2(sc, sc)
				spr.position = Vector2(0.0, 18.0 - target_h * 0.48)
				spr.material = _char_mat
				_torso_pivot.add_child(spr)
				_torso_spr = spr
				return

	if archetype == "hero" or archetype == "boss":
		_cloak_line = Line2D.new()
		_cloak_line.top_level = true
		_cloak_line.width = 4.2
		_cloak_line.z_index = 2
		var c_curve := Curve.new()
		c_curve.add_point(Vector2(0.0, 0.85))
		c_curve.add_point(Vector2(0.45, 1.0))
		c_curve.add_point(Vector2(1.0, 0.15))
		_cloak_line.width_curve = c_curve
		var rmat := ShaderMaterial.new()
		rmat.shader = SHADER_RIBBON
		var scarf_col := Color(0.62, 0.19, 0.14, 0.85) if archetype == "boss" else Color(0.19, 0.38, 0.48, 0.85)
		rmat.set_shader_parameter("core_silk_col", scarf_col)
		rmat.set_shader_parameter("ink_edge_col", Color(0.09, 0.10, 0.12, 0.65))
		_cloak_line.material = rmat
		add_child(_cloak_line)
		_cloak_pts.resize(7)
		for i in range(7):
			_cloak_pts[i] = global_position + Vector2(0, -34.0 + float(i) * 4.0)

	var p := _part_paths()
	var back_tint := Color(0.84, 0.85, 0.87, 1.0)

	_hip_pivot = Node2D.new()
	_hip_pivot.position = Vector2(0.0, -18.0)
	_visual_root.add_child(_hip_pivot)

	# 后腿
	_leg_b = Node2D.new()
	_leg_b.position = Vector2(-2.0, 0.0)
	_hip_pivot.add_child(_leg_b)
	_attach_part(_leg_b, p["thigh"], Vector2(22, 6), -2, back_tint)
	_shin_b = Node2D.new()
	_shin_b.position = Vector2(0.0, 9.0)
	_leg_b.add_child(_shin_b)
	_attach_part(_shin_b, p["shin"], Vector2(22, 6), -2, back_tint)

	# 下摆
	_coat_tail = Node2D.new()
	_hip_pivot.add_child(_coat_tail)
	_attach_part(_coat_tail, p["tail"], p["tail_p"], -1, Color.WHITE)

	# 前腿
	_leg_f = Node2D.new()
	_leg_f.position = Vector2(2.0, 0.0)
	_hip_pivot.add_child(_leg_f)
	_attach_part(_leg_f, p["thigh"], Vector2(22, 6), 0, Color.WHITE)
	_shin_f = Node2D.new()
	_shin_f.position = Vector2(0.0, 9.0)
	_leg_f.add_child(_shin_f)
	_attach_part(_shin_f, p["shin"], Vector2(22, 6), 0, Color.WHITE)

	# 躯干
	_torso_pivot = Node2D.new()
	_hip_pivot.add_child(_torso_pivot)
	_torso_spr = _attach_part(_torso_pivot, p["torso"], p["torso_p"], 1, Color.WHITE)

	# 主角背鞘 / 剑匣
	if p["has_scabbard"]:
		_scabbard_node = Node2D.new()
		_scabbard_node.position = Vector2(-1.8, -14.8)
		_scabbard_node.rotation_degrees = -44.0
		_torso_pivot.add_child(_scabbard_node)
		var scab_path: String = p.get("scabbard", "res://assets/textures/ink_library/chars/hero_scabbard.png")
		_attach_part(_scabbard_node, scab_path, Vector2(52, 16), 0)

	# 后臂
	_arm_b = Node2D.new()
	_arm_b.position = Vector2(-3.8, -12.0)
	_torso_pivot.add_child(_arm_b)
	_attach_part(_arm_b, p["arm_u"], Vector2(18, 10), -1, back_tint)
	_forearm_b = Node2D.new()
	_forearm_b.position = Vector2(0.0, 7.0)
	_arm_b.add_child(_forearm_b)
	_attach_part(_forearm_b, p["hand"], Vector2(18, 6), -1, back_tint)

	# 头颅（竹斗笠 / 敌将首级）
	_head_pivot = Node2D.new()
	_head_pivot.position = Vector2(0.4, -14.5)
	_torso_pivot.add_child(_head_pivot)
	_head_spr = _attach_part(_head_pivot, p["head"], p["head_p"], 3, Color.WHITE)

	# 前臂 + 兵器
	_arm_f = Node2D.new()
	_arm_f.position = Vector2(3.8, -12.0)
	_torso_pivot.add_child(_arm_f)
	_attach_part(_arm_f, p["arm_u"], Vector2(18, 10), 3, Color.WHITE)
	_forearm_f = Node2D.new()
	_forearm_f.position = Vector2(0.0, 7.0)
	_arm_f.add_child(_forearm_f)
	_attach_part(_forearm_f, p["arm_f"], Vector2(18, 6), 3, Color.WHITE)

	_weapon_pivot = Node2D.new()
	_weapon_pivot.position = Vector2(0.0, 7.2)
	_forearm_f.add_child(_weapon_pivot)
	_weapon_spr = _attach_part(_weapon_pivot, p["wpn"], p["wpn_p"], 3, Color.WHITE)
	_refresh_hero_weapon()

	if archetype.begins_with("hero"):
		_build_realm_visuals()
		refresh_gear_and_realm_visuals()


func _build_realm_visuals() -> void:
	_realm_layer = Node2D.new()
	add_child(_realm_layer)

	# 筑基期：脚底淡墨石青八卦虚环
	_realm_ring = Polygon2D.new()
	var rpts := PackedVector2Array()
	for i in range(16):
		var a := TAU * float(i) / 16.0
		rpts.append(Vector2(cos(a) * 24.0, sin(a) * 10.5))
	_realm_ring.polygon = rpts
	_realm_ring.color = Color(InkVFX.INK_AZURE.r, InkVFX.INK_AZURE.g, InkVFX.INK_AZURE.b, 0.24)
	_realm_ring.z_index = -3
	_realm_ring.visible = false
	_realm_layer.add_child(_realm_ring)

	# 金丹期：背后悬浮旋转矿彩内丹/剑丸
	_realm_orb = Node2D.new()
	_realm_orb.position = Vector2(-14, -36)
	_realm_orb.visible = false
	var orb_poly := Polygon2D.new()
	orb_poly.polygon = PackedVector2Array([Vector2(0, -5), Vector2(4, 0), Vector2(0, 5), Vector2(-4, 0)])
	orb_poly.color = InkVFX.INK_GOLD
	_realm_orb.add_child(orb_poly)
	_realm_layer.add_child(_realm_orb)

	# 元婴期：眉心朱砂灵印
	_realm_seal = Polygon2D.new()
	_realm_seal.polygon = PackedVector2Array([Vector2(0, -3), Vector2(2.2, 0), Vector2(0, 3), Vector2(-2.2, 0)])
	_realm_seal.color = InkVFX.INK_CINNABAR
	_realm_seal.visible = false
	if _head_pivot != null:
		_realm_seal.position = Vector2(2.5, -6.0)
		_realm_seal.z_index = 5
		_head_pivot.add_child(_realm_seal)

	# 玉佩五行灵印（身侧慢转矿彩菱印）
	_wuxing_sigil = Polygon2D.new()
	_wuxing_sigil.polygon = PackedVector2Array([Vector2(0, -6), Vector2(4.5, 0), Vector2(0, 6), Vector2(-4.5, 0)])
	_wuxing_sigil.position = Vector2(15.0, -28.0)
	_wuxing_sigil.z_index = 4
	_wuxing_sigil.visible = false
	_realm_layer.add_child(_wuxing_sigil)


func refresh_gear_and_realm_visuals() -> void:
	if not archetype.begins_with("hero"):
		return
	var r_idx := GameState.get_realm_index()
	if _realm_ring != null:
		_realm_ring.visible = r_idx >= 1
		if r_idx >= 4:
			_realm_ring.color = Color(InkVFX.INK_GOLD.r, InkVFX.INK_GOLD.g, InkVFX.INK_GOLD.b, 0.36)
		elif r_idx >= 2:
			_realm_ring.color = Color(InkVFX.INK_AZURE.r, InkVFX.INK_AZURE.g, InkVFX.INK_AZURE.b, 0.30)
	if _realm_orb != null:
		_realm_orb.visible = r_idx >= 2
	if _realm_seal != null:
		_realm_seal.visible = r_idx >= 3

	# 四槽位装备换装外显（品阶改变兵器/道袍/冠冕的矿彩晕染与高光）
	var wpn_item: Dictionary = GameState.equipped_gear.get("weapon", {})
	var forge_tier := MetaSave.get_weapon_tier(GameState.selected_school)
	var wpn_rarity := maxi(forge_tier, int(wpn_item.get("rarity", 0)))
	if _weapon_spr != null:
		var wcols := [Color.WHITE, Color(0.72, 0.88, 0.96), Color(1.0, 0.90, 0.65), Color(1.0, 0.72, 0.65)]
		_weapon_spr.modulate = wcols[clampi(wpn_rarity, 0, 3)]

	var robe_item: Dictionary = GameState.equipped_gear.get("robe", {})
	if _torso_spr != null:
		var rcols := [Color.WHITE, Color(0.84, 0.92, 0.96), Color(0.96, 0.90, 0.76), Color(0.96, 0.78, 0.74)]
		_torso_spr.modulate = rcols[clampi(int(robe_item.get("rarity", 0)), 0, 3)]

	var crown_item: Dictionary = GameState.equipped_gear.get("crown", {})
	if _head_spr != null:
		var ccols := [Color.WHITE, Color(0.86, 0.94, 0.98), Color(0.98, 0.92, 0.78), Color(0.98, 0.82, 0.78)]
		_head_spr.modulate = ccols[clampi(int(crown_item.get("rarity", 0)), 0, 3)]

	if _wuxing_sigil != null:
		var pnd_item: Dictionary = GameState.equipped_gear.get("pendant", {})
		var wx := String(pnd_item.get("wuxing", ""))
		if wx == "" and not pnd_item.is_empty():
			wx = VFXContext.infer_pendant_wuxing(String(pnd_item.get("title", "")))
		_wuxing_sigil.visible = (wx != "")
		if wx != "":
			_wuxing_sigil.color = VFXContext.get_wuxing_color(wx)


func _refresh_hero_weapon() -> void:
	if archetype != "hero" or _weapon_spr == null:
		return
	var c := "res://assets/textures/ink_library/chars/"
	var e := c + "enemies/"
	match weapon_kind:
		"tangdao":
			_weapon_spr.texture = _load_tex(c + "hero_tangdao.png")
			_weapon_spr.offset = -Vector2(18, 36) * 2.0
			_weapon_spr.scale = Vector2(0.125, 0.125)
		"gourd":
			_weapon_spr.texture = _load_tex("res://assets/textures/topdown/weapon_gourd_td.png")
			_weapon_spr.offset = -Vector2(48, 34)
			_weapon_spr.scale = Vector2(0.24, 0.24)
		_:
			_weapon_spr.texture = _load_tex(e + "wpn_crimson_tangdao.png")
			if _weapon_spr.texture == null:
				_weapon_spr.texture = _load_tex(c + "hero_tangdao.png")
			_weapon_spr.offset = -Vector2(18, 36) * 2.0
			_weapon_spr.scale = Vector2(0.125, 0.125)


func set_weapon_kind(kind: String) -> void:
	weapon_kind = kind
	_refresh_hero_weapon()


func set_aim_direction(dir: Vector2) -> void:
	if absf(dir.x) > 0.06:
		facing_x = 1.0 if dir.x >= 0.0 else -1.0
		if _visual_root != null:
			_visual_root.scale.x = facing_x


func trigger_swing(dir_sign: float = 1.0, style: String = "blade") -> void:
	_attack_swing = 1.0
	_attack_dir = dir_sign
	_action_style = style


func trigger_hit_flash() -> void:
	_hit_flash_t = 1.0


func set_aura(col: Color, strength: float) -> void:
	if _char_mat != null:
		_char_mat.set_shader_parameter("aura_color", col)
		_char_mat.set_shader_parameter("aura_strength", strength)


func update_pose(delta: float, velocity: Vector2) -> void:
	var spd := velocity.length()
	if spd > 12.0:
		_walk_phase += delta * clampf(spd * 0.055, 6.0, 15.0)
	else:
		_walk_phase += delta * 2.2

	var is_moving := spd > 15.0
	var is_wine := (archetype == "hero_wine")
	var is_sword := (archetype == "hero_sword")
	var bob := absf(sin(_walk_phase)) * (1.8 if is_moving else 0.4)
	if _hip_pivot != null:
		_hip_pivot.position.y = -18.0 - bob
	if _torso_pivot != null:
		if is_wine:
			# 醉仙宗：微醺晃身步态
			_torso_pivot.rotation = sin(_walk_phase * 0.8) * 0.14 + (0.08 if is_moving else 0.0)
		elif is_sword:
			# 御剑宗：身姿挺拔略后仰飘逸
			_torso_pivot.rotation = 0.02 if not is_moving else 0.06
		else:
			var lean := clampf(spd * 0.0005, 0.0, 0.14) if is_moving else 0.04
			_torso_pivot.rotation = lean
	if _head_pivot != null:
		_head_pivot.rotation = (-0.04 + sin(_walk_phase * 0.8) * 0.10) if is_wine else (-0.04 + sin(_walk_phase * 0.5) * 0.02)

	if _leg_f != null and _leg_b != null:
		var stride := sin(_walk_phase) * (0.48 if is_moving else 0.04)
		_leg_f.rotation = stride
		_leg_b.rotation = -stride
		_shin_f.rotation = maxf(0.0, -stride * 0.6)
		_shin_b.rotation = maxf(0.0, stride * 0.6)

	if _coat_tail != null:
		_coat_tail.rotation = (-0.16 if is_moving else -0.03) + sin(_walk_phase * 1.4) * 0.05

	if _attack_swing > 0.0:
		_attack_swing = maxf(0.0, _attack_swing - delta * 5.2)

	if _arm_f != null and _forearm_f != null and _weapon_pivot != null:
		if _attack_swing > 0.0:
			var s := sin(_attack_swing * PI)
			if _action_style == "sword":
				# 剑诀前指：前臂平伸凌空御剑，后臂振袖后扬
				_arm_f.rotation = -1.35 * s
				_forearm_f.rotation = -0.15
				_weapon_pivot.rotation = 0.12 * s
				if _arm_b != null:
					_arm_b.rotation = 0.78 * s
			elif _action_style == "wine_fire":
				# 仰壶泼酒：高举酒葫芦倾倒/挥袖扫掌
				_arm_f.rotation = -1.65 * s + 0.25 * _attack_dir
				_forearm_f.rotation = -0.55 * s
				_weapon_pivot.rotation = -0.95 * s
				if _torso_pivot != null:
					_torso_pivot.rotation -= 0.16 * s
			else:
				# 归鞘拔刀斩：大弧度横扫劈砍
				var sd := s * _attack_dir
				_arm_f.rotation = -0.82 + sd * 1.45
				_forearm_f.rotation = -0.35 + sd * 0.45
				_weapon_pivot.rotation = 0.45 + sd * 1.20
		else:
			var sway := sin(_walk_phase) * (0.28 if is_moving else 0.05)
			_arm_f.rotation = (-0.25 if is_sword else 0.16) - sway
			_forearm_f.rotation = -0.24
			_weapon_pivot.rotation = 0.22 if is_sword else (0.15 if is_wine else 0.42)
			if _arm_b != null:
				_arm_b.rotation = (0.35 if is_sword else 0.22) + sin(_walk_phase) * (0.25 if is_moving else 0.04)

	if _hit_flash_t > 0.0:
		_hit_flash_t = maxf(0.0, _hit_flash_t - delta * 6.5)
		if _char_mat != null:
			_char_mat.set_shader_parameter("hit_flash", _hit_flash_t)

	if _realm_ring != null and _realm_ring.visible:
		_realm_ring.rotation += delta * 1.4
	if _realm_orb != null and _realm_orb.visible:
		var t_s := Time.get_ticks_msec() * 0.004
		_realm_orb.position = Vector2(-14.0 + cos(t_s) * 5.0, -34.0 + sin(t_s * 1.3) * 4.0)
		_realm_orb.rotation += delta * 2.5
	if _wuxing_sigil != null and _wuxing_sigil.visible:
		var t_w := Time.get_ticks_msec() * 0.0032
		_wuxing_sigil.position = Vector2(15.0 + cos(t_w) * 4.0, -28.0 + sin(t_w * 1.4) * 3.5)
		_wuxing_sigil.rotation += delta * 1.8

	if _cloak_line != null and _cloak_pts.size() >= 2:
		var anchor := global_position + Vector2(-facing_x * 6.0, -34.0 * scale.y)
		_cloak_pts[0] = anchor
		for i in range(1, _cloak_pts.size()):
			var target := _cloak_pts[i - 1] + Vector2(-facing_x * 4.5, 4.8) - velocity * 0.012
			target.x += sin(Time.get_ticks_msec() * 0.008 + float(i)) * 1.1
			_cloak_pts[i] = _cloak_pts[i].lerp(target, clampf(delta * 16.0, 0.0, 1.0))
		_cloak_line.points = _cloak_pts
