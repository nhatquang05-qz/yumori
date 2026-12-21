extends Control
## Lives next to the replaceable HUD canvas. All stored positions are viewport centers.
const MONEY := ["coins", "gems", "hearts", "sakura_petals"]
var origins := {}
var ads := {}
var _recent_transactions: Array[String] = []
var flights: Array[Dictionary] = []
var flashes := {}


func _ready() -> void:
	name = "RewardFlights"
	mouse_filter = MOUSE_FILTER_IGNORE
	z_index = 100
	set_process(false)


static func center(node: Control) -> Vector2:
	return node.get_global_transform_with_canvas() * (node.size * 0.5)


static func key(item: Dictionary) -> String:
	if item.has("ticket_id"):
		return "ticket:" + str(item.ticket_id)
	var kind := str(item.get("kind", item.get("resource_type", "")))
	if kind == "coins_seconds":
		return "coins"
	if kind in MONEY:
		return kind
	return kind + ":" + str(item.get("id", item.get("icon_id", "")))


func accept_transaction(tx: String) -> bool:
	if tx.is_empty():
		return true
	if tx in _recent_transactions:
		return false
	_recent_transactions.append(tx)
	if _recent_transactions.size() > 32:
		_recent_transactions.pop_front()
	return true


func invoke(button: Control, callback: Callable) -> void:
	origins = {"": center(button)}
	var sources: Dictionary = button.get_meta("reward_sources", {})
	for id in sources:
		var source = sources[id]
		if is_instance_valid(source) and source.is_visible_in_tree():
			origins[id] = center(source)
	callback.call()
	origins = {}


func _target(id: String) -> Control:
	var refs: Dictionary = get_parent()._live_refs
	var node = refs.get("avatar")
	if id in MONEY:
		var label = refs.get("val_" + id)
		node = label.get_meta("currency_icon", null) if is_instance_valid(label) else null
	if is_instance_valid(node) and node.is_inside_tree() and node.is_visible_in_tree() and node.size.x > 0:
		return node
	return null


func play(items: Array, points: Dictionary = origins) -> void:
	if points.is_empty() or not is_visible_in_tree():
		return
	var unique := {}
	for item: Dictionary in items:
		var amount = item.get("amount_bn", item.get("quantity", item.get("amount", 1)))
		if not (amount.is_positive() if amount is BigNumber else amount > 0):
			continue
		unique[key(item)] = item
	var reduced: bool = get_parent().settings_vm.get("reduced_motion", false)
	var low: bool = get_parent().settings_vm.get("graphics_quality", "") == "LOW"
	var index := 0
	for copy in (1 if reduced or low else 3):
		for id: String in unique:
			if flights.size() >= 8 or (copy > 0 and id not in MONEY):
				continue
			flights.append({"id": id, "source": points.get(id, points[""]), "art": unique[id].get("icon_id", ""),
				"time": -0.045 * index, "wait": 0, "icon": null, "reduced": reduced})
			index += 1
	set_process(true)


func _icon(f: Dictionary, target: Control) -> TextureRect:
	var icon := TextureRect.new()
	icon.mouse_filter = MOUSE_FILTER_IGNORE
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture = target.texture if f.id in MONEY else ShopAssetRegistry.get_texture(f.art)
	if not icon.texture:
		icon.texture = ShopAssetRegistry.get_texture("gift_free")
	icon.size = Vector2.ONE * (40 if f.id in MONEY else 54)
	icon.pivot_offset = icon.size * 0.5
	icon.set_meta("reward_id", f.id)
	icon.name = "Flying_" + str(f.id).replace(":", "_")
	add_child(icon)
	return icon


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		clear()
		return
	for id in flashes.keys():
		var target := _target(id)
		flashes[id] -= delta
		if target:
			target.self_modulate = Color.WHITE.lerp(Color(1.28, 1.23, 1.12), clampf(flashes[id] / 0.15, 0, 1))
		if flashes[id] <= 0:
			flashes.erase(id)
	for i in range(flights.size() - 1, -1, -1):
		var f := flights[i]
		var target := _target(f.id)
		if not target:
			f.wait += 1
			if f.wait > 3:
				_finish(i)
			continue
		f.time += delta
		if f.time < 0 and not f.reduced:
			continue
		if not f.reduced:
			if not f.icon:
				f.icon = _icon(f, target)
				f.time = 0.0
			var t := clampf(f.time / 0.60, 0, 1)
			var start: Vector2 = f.source
			var point := start.lerp(center(target), t) + Vector2(38, -36) * sin(PI * t)
			f.icon.position = get_global_transform_with_canvas().affine_inverse() * point - f.icon.pivot_offset
			f.icon.scale = Vector2.ONE * (1.0 - 0.32 * smoothstep(0.65, 1.0, t))
			if t < 1:
				continue
		flashes[f.id] = 0.15
		_finish(i)
	set_process(not flights.is_empty() or not flashes.is_empty())


func _finish(i: int) -> void:
	if flights[i].icon:
		flights[i].icon.queue_free()
	flights.remove_at(i)


func clear() -> void:
	while not flights.is_empty():
		_finish(flights.size() - 1)
	for id in flashes:
		var target := _target(id)
		if target:
			target.self_modulate = Color.WHITE
	flashes.clear()
	set_process(false)
