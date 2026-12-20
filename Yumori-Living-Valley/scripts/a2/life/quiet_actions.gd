extends RefCounted
## Visual overlay only. Actor and prop are owned by the host. One scheduler per world.
const DURATION := {"photo":1.8,"tea":2.4,"chat":2.1,"watch":2.2,"sweep":2.65,"water":2.55,"wipe":2.1}
const REST := {"photo":26.0,"tea":20.0,"chat":16.0,"watch":14.0,"sweep":38.0,"water":42.0,"wipe":32.0}
var _live := {}
var _ready_at := {}
var _clock := 0.0
var low := false
var reduced := false

func begin(id: String, action: String, available_s: float, eligible: bool) -> bool:
    if not eligible or reduced or id.is_empty() or not DURATION.has(action):
        return false
    if _live.size() >= (1 if low else 3) or _live.has(id):
        return false
    if available_s < float(DURATION[action]) + 0.12 or _clock < float(_ready_at.get(id,0.0)):
        return false
    for state: Dictionary in _live.values():
        if state.action == action:
            return false
    _live[id] = {"action":action,"elapsed":0.0}
    _ready_at[id] = _clock + float(REST[action])
    return true

func cancel(id: String) -> void:
    _live.erase(id)

func forget(id: String) -> void:
    cancel(id)
    _ready_at.erase(id)

func tick(delta: float) -> void:
    _clock += maxf(delta,0.0)
    for id: String in _live.keys():
        var state: Dictionary = _live[id]
        state.elapsed += maxf(delta,0.0)
        if reduced or state.elapsed >= DURATION[state.action] or (low and _live.size() > 1):
            cancel(id)

func pose(id: String) -> Dictionary:
    if not _live.has(id) or reduced:
        return {}
    var state: Dictionary = _live[id]
    var a: String = state.action
    var u: float = state.elapsed / DURATION[a]
    var ease := smoothstep(0.0,0.24,u)*(1.0-smoothstep(0.72,1.0,u))
    var offset := Vector2.ZERO
    var roll := 0.0
    var wave := sin(TAU*3.0*u)*ease
    match a:
        "sweep":
            offset.x = wave*0.11
            roll = -wave*0.38
        "wipe":
            offset.x = wave*0.21
            offset.y = ease*0.025*cos(TAU*3.0*u)
        "water":
            roll = 0.55*ease
            offset.y = 0.05*ease
        "photo","tea":
            offset.y = (0.22 if a == "photo" else 0.14)*ease
            roll = -0.16*ease if a == "tea" else 0.0
    return {"action":a,"u":u,"offset_m":offset,"roll_rad":roll,"weight":ease,
        "pour":a=="water" and u>0.27 and u<0.68,"shutter":a=="photo" and u>=0.50 and u<0.60}
