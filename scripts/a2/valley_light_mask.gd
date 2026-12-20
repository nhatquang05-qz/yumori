extends RefCounted
## Orthographic UV in metres. R = contact, G = canopy, B = warm light,
## A = broad eave shade. Only the ground shader samples this texture.
const SIZE := Vector2i(512, 768)
const DENSITY := 8.0
var texture: ImageTexture
var _base := Image.create(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8)
var _active := {}


# Soft ellipse or rounded footprint. Overlapping marks use the strongest value.
func _stamp(image: Image, center: Vector2, radii: Vector2, channel: int,
		strength := 1.0, flat := 0.0) -> void:
	var origin := center * DENSITY + Vector2(SIZE) * 0.5
	var extent := radii * DENSITY
	var first := Vector2i((origin-extent).floor()).max(Vector2i.ZERO)
	var end := Vector2i((origin+extent).ceil()).min(SIZE)
	for y in range(first.y,end.y):
		for x in range(first.x,end.x):
			var p := ((Vector2(x+0.5,y+0.5)-origin)/extent).abs()
			var d := p.length() if flat == 0.0 else Vector2(maxf(p.x-flat,0.0)/(1.0-flat),p.y).length()
			if d >= 1.0:
				continue
			var pixel := image.get_pixel(x,y)
			pixel[channel] = maxf(pixel[channel],strength*(1.0-smoothstep(0.06,1.0,d)))
			image.set_pixel(x,y,pixel)


# These five lanterns previously cost five distances per pixel on every frame.
func _init() -> void:
	for uv: Vector2 in [Vector2(3.28,-11.62), Vector2(-4.75,34.1), Vector2(6.32,25.8),
			Vector2(0.0,31.35), Vector2(-16.0,-27.95)]:
		_stamp(_base,uv,Vector2.ONE*2.35,2)


func contact(center: Vector2, width: float, depth: float, strength := 1.0) -> void:
	_stamp(_base,center,Vector2(width,depth)*0.5,0,strength)


func tree(at: Vector3, radius: float) -> void:
	var trunk := Vector2(at.x,at.z)
	contact(trunk+Vector2(0.05,0.06),radius*0.98,radius*0.48)
	_stamp(_base,trunk+Vector2(0.44,0.46),Vector2(radius*1.30,radius),1)


func stairs(center: Vector2, half_width: float, run: float) -> void:
	_stamp(_base,center+Vector2(0,run*0.5+0.04),Vector2(half_width+0.18,0.36),0,0.78,0.82)


func wall(start: float, end: float, v: float) -> void:
	_stamp(_base,Vector2((start+end)*0.5,v+0.51),Vector2((end-start)*0.5+0.18,0.50),0,0.93,0.96)


func _porch(image: Image, uv: Vector2, width: float, depth: float) -> void:
	_stamp(image,uv+Vector2(0,0.12),Vector2(width*0.58,0.69),0,1.0,0.74)
	_stamp(image,uv+Vector2(0.29,0.48),Vector2(width*0.68,depth*0.60),3,0.92,0.48)
	_stamp(image,uv+Vector2(0,0.69),Vector2(width*0.58,2.18),2,0.84)
	for side in [-1.0,1.0]:
		_stamp(image,uv+Vector2(width*0.33*side,0.20),Vector2(1.29,1.59),2,1.0)


func update(layout: Dictionary, active: Dictionary) -> void:
	if texture != null and active == _active:
		return
	_active = active.duplicate()
	var image := _base.duplicate() as Image
	for id: String in layout.sites:
		if not active.get(id,false):
			continue
		var site: Dictionary = layout.sites[id]
		var uv := Vector2(site.center[0],site.center[1])
		var width: float = site.size[0]
		if id.begins_with("private_bath"):
			_stamp(image,uv+Vector2(0,0.04),Vector2(2.13,0.89),0)
			_stamp(image,uv+Vector2(0.2,0.24),Vector2(2.52,1.52),3,0.68)
		elif id.begins_with("main_onsen"):
			_stamp(image,uv,Vector2(width*0.59,site.size[1]*0.49),0,0.80)
			if site.local.has("backdrop"):
				var backdrop: Array = site.local.backdrop
				# Transparent padding below the bathhouse stones lifts their painted base.
				_porch(image,uv+Vector2(backdrop[0],backdrop[1]-0.86),4.5,2.6)
		else:
			_porch(image,uv,width,site.size[1])
	if texture == null:
		texture = ImageTexture.create_from_image(image)
	else:
		texture.update(image)
