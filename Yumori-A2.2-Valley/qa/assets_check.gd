extends SceneTree
func _initialize():
 var list=JSON.parse_string(FileAccess.get_file_as_string("res://props.json"))
 var keys={}
 var px=0
 for a in list:
  assert(not keys.has(a.id))
  keys[a.id]=true
  var t=load(a.texture_path) as Texture2D
  assert(t!=null)
  var im=t.get_image()
  var r=im.get_used_rect()
  assert(r.size.x>140 and r.size.y>140 and r.position.x>=2 and r.position.y>=2 and r.end.x<=im.get_width()-2 and r.end.y<=im.get_height()-2)
  px+=im.get_width()*im.get_height()
 assert(keys.size()==24)
 print("PASS ",keys.size()," textures, decoded RGBA8 bytes ",px*4)
 quit()
