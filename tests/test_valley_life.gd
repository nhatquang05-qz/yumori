extends SceneTree
func _initialize():
    var acts = preload("res://scripts/a2/life/quiet_actions.gd").new()
    var mot = preload("res://scripts/a2/life/valley_motion.gd").new()
    var r = preload("res://scripts/a2/life/bath_rings.gd").new()
    assert(not acts.begin("staff","water",1.0,true))
    assert(acts.begin("staff","water",3.0,true))
    acts.tick(1.0)
    assert(acts.pose("staff").pour)
    acts.cancel("staff")
    assert(acts.pose("staff").is_empty())
    assert(not acts.begin("staff","water",3.0,true))
    acts.forget("staff")
    for a in acts.DURATION:
        assert(acts.begin(a,a,4.0,true))
        acts.tick(0.8)
        assert(acts.pose(a).weight > 0)
        acts.tick(3.0)
        assert(acts.pose(a).is_empty())
    for i in 7:
        r.trigger(Vector2(.2+i*.1,.5))
    assert(r.advance(0.5,null,false)==4)
    assert(r.advance(1.2,null,false)==0)
    r.trigger(Vector2.ONE*0.5)
    assert(r.advance(0.1,null,true)==0)
    for i in 4:
        r.trigger(Vector2(0.2+0.1*i,0.5))
    r.limit_two()
    assert(r.advance(0.0,null,false)==2)
    assert(r.advance(1.65,null,false)==0)
    var frames = {}
    for i in range(1800):
        mot.advance(1.0/60)
        var b = mot.sparrow(Vector3.ZERO,Vector3(4,1,1),0.0)
        frames[b.frame]=true
        assert(b.pos.is_finite())
        assert(mot.insect(Vector3.ZERO,0.15,true).pos.is_finite())
        assert(mot.leaf(Vector3.ZERO,2.5,0.18,false).is_finite())
    assert(frames.size()==4)
    mot.night=1.0
    assert(mot.insect(Vector3.ZERO,0.15,false).alpha==0.0)
    print("PASS 7 actions, cancel, cooldown, ring pool, reduced, 1800 steps, 4 poses, night")
    quit()
