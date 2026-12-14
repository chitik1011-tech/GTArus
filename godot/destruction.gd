extends Node3D
## Shared transient rigid bodies. The parked instance owns its crash history.
const CAP := 18
const TREE_SWITCH := 45.0
const LIMITS := {"glass":2.6, "fence":4.5, "lamp":7.0, "tree":11.0}
var debris:Array[RigidBody3D]=[]
var rng:=RandomNumberGenerator.new()
var shard:=StandardMaterial3D.new()
var absent:=StandardMaterial3D.new()

func _ready() -> void:
	rng.seed=1608
	shard.albedo_color=Color("a4ddedaa")
	shard.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	shard.roughness=0.08
	absent.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	absent.albedo_color=Color.TRANSPARENT

func _physics_process(dt:float) -> void:
	for i in range(debris.size()-1,-1,-1):
		var item:=debris[i]
		var left:=float(item.get_meta("life"))-dt
		if left<=0 or item.position.y< -6:
			item.queue_free()
			debris.remove_at(i)
		else:
			item.set_meta("life",left)

func _box(size:Vector3,material:Material) -> MeshInstance3D:
	var mesh:=BoxMesh.new()
	mesh.size=size
	mesh.material=material
	var part:=MeshInstance3D.new()
	part.mesh=mesh
	part.visibility_range_end=125
	return part

func prop(city,kind:String,base:Vector3,size:Vector3,turn:float,chunk:Node3D) -> StaticBody3D:
	var body:=StaticBody3D.new()
	body.position=base
	body.rotation.y=turn
	body.set_meta("fragile",kind)
	body.set_meta("size",size)
	var col:=CollisionShape3D.new()
	var shape:=BoxShape3D.new()
	shape.size=size
	col.shape=shape
	col.position.y=size.y*0.5
	body.add_child(col)
	var visual:=Node3D.new()
	visual.name="Visual"
	body.add_child(visual)
	if kind=="tree":
		# Attach both LODs to the same body so the trunk and crown fall together.
		for near in [false,true]:
			var model:Node3D=city._visual("district_tree_near" if near else "district_tree_far",size.y)
			visual.add_child(model)
			for part:MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
				part.visibility_range_begin=0.0 if near else TREE_SWITCH
				part.visibility_range_end=TREE_SWITCH if near else 130.0
				if not near:
					part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	elif kind=="lamp":
		var model:Node3D=city._visual("street_lamp_02",size.y)
		visual.add_child(model)
		for part:MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
			part.visibility_range_end=130
		body.add_to_group("street_lamps")
	else:
		var is_glass:=kind=="glass"
		var mat:Material=city._material("shop_glass",Color("bbdeeb77"),0.13) if is_glass else city._material("yard_timber",Color("a87348"))
		var count:=1 if is_glass else 6
		for i in count:
			var panel:=_box(Vector3(size.x/count-(0.0 if is_glass else 0.035),size.y,size.z),mat)
			panel.position=Vector3(size.x*((i+0.5)/count-0.5),size.y*0.5,0)
			visual.add_child(panel)
	chunk.add_child(body)
	return body

func _throw(part:Node3D,center:Vector3,size:Vector3,velocity:Vector3,seconds:float) -> void:
	if debris.size()>=CAP:
		var old:RigidBody3D=debris.pop_front()
		old.collision_mask=0
		old.queue_free()
	var body:=RigidBody3D.new()
	body.collision_layer=0
	body.collision_mask=1
	body.set_meta("life",seconds)
	var shape:=BoxShape3D.new()
	shape.size=size
	var col:=CollisionShape3D.new()
	col.shape=shape
	body.add_child(col)
	add_child(body)
	body.global_transform=Transform3D(part.global_basis.orthonormalized(),center)
	part.reparent(body,true)
	body.linear_velocity=velocity+Vector3(rng.randf_range(-1,1),rng.randf_range(1,3),rng.randf_range(-1,1))
	body.angular_velocity=Vector3(rng.randf_range(-3,3),rng.randf_range(-2,2),rng.randf_range(-3,3))
	debris.append(body)

func _shatter(at:Vector3,velocity:Vector3) -> void:
	for i in 8:
		var size:=Vector3(rng.randf_range(0.05,0.22),rng.randf_range(0.06,0.23),0.025)
		var part:=_box(size,shard)
		add_child(part)
		part.global_position=at+Vector3(rng.randf_range(-0.38,0.38),rng.randf_range(-0.3,0.4),rng.randf_range(-0.32,0.32))
		_throw(part,part.global_position,size,velocity,2.8)

func break_prop(body:Node,speed:float,velocity:Vector3) -> bool:
	if not body is StaticBody3D or not body.has_meta("fragile") or body.is_queued_for_deletion():
		return false
	var kind:String=body.get_meta("fragile")
	if speed<LIMITS[kind]:
		return false
	var size:Vector3=body.get_meta("size")
	var center:Vector3=body.global_position+Vector3.UP*size.y*0.5
	var visual:Node3D=body.get_node("Visual")
	body.collision_layer=0
	body.queue_free()
	var kick:=velocity.limit_length(23)*0.32
	match kind:
		"glass": _shatter(center,kick)
		"fence":
			for panel:MeshInstance3D in visual.get_children():
				_throw(panel,panel.global_position,panel.mesh.size,kick,5)
		_:
			_throw(visual,center,size,kick,7)
			debris.back().angular_velocity=Vector3.UP.cross(kick.normalized())*1.8
	return true

func impact(car:Node3D,contact:Dictionary,normal:Vector3,velocity:Vector3) -> bool:
	var speed:float=-velocity.dot(normal)
	if speed<2.5:
		return false
	var collider:=instance_from_id(contact.get("collider_id",0)) if contact.get("collider_id",0)!=0 else null
	var broken:=break_prop(collider,speed,velocity)
	if car.get_meta("scooter",false) or not car.has_meta("body_size"):
		return broken
	var force:=speed*(0.48 if broken else 1.0)
	if force<4.0:
		return broken
	var size:Vector3=car.get_meta("body_size")
	var local:=car.global_basis.inverse()*normal
	var hit:=car.to_local(contact.get("point",car.global_position-normal*size.z*0.5))
	var axial:=absf(local.z)>absf(local.x)
	var zone:="Front" if local.z<0 else "Rear"
	if axial:
		hit.z=-signf(local.z)*size.z*0.49
		hit.x=clampf(hit.x,-size.x*0.36,size.x*0.36)
	else:
		zone="Left" if local.x<0 else "Right"
		hit.x=-signf(local.x)*size.x*0.48
	hit.y=clampf(hit.y,0.44,0.78)
	var depth:=clampf((force-3)*0.023,0.04,0.48)
	var key:="dent_"+zone
	var old:=float(car.get_meta(key,0.0))
	if depth<=old:
		return broken
	car.set_meta(key,depth)
	# Store at most one contact per zone. Older cars unload their detailed body on exit.
	car.set_meta("contact_"+zone,[hit,local])
	if axial and force>=11:
		var bumper:=car.find_child("Bumper_"+zone,true,false) as Node3D
		if bumper:
			_throw(bumper,bumper.global_position,Vector3(size.x*0.8,0.24,0.20),velocity*0.21+normal*2,6)
	if force>=9 and not car.has_meta("shattered"):
		car.set_meta("shattered",true)
		_shatter(car.to_global(Vector3(hit.x,size.y*0.74,hit.z*0.48)),velocity*0.12)
	deform(car,car,hit,local,depth-old)
	return broken

func restore_body(car:Node3D,visual:Node3D) -> void:
	for zone in ["Front","Rear","Left","Right"]:
		if car.has_meta("contact_"+zone):
			var contact:Array=car.get_meta("contact_"+zone)
			deform(car,visual,contact[0],contact[1],car.get_meta("dent_"+zone))

func deform(car:Node3D,visual:Node3D,hit:Vector3,normal:Vector3,depth:float) -> void:
	# Copy only affected surfaces on this instance. Never mutate a cached GLB.
	for part:MeshInstance3D in visual.find_children("*","MeshInstance3D",true,false):
		var source:=part.mesh
		if not source or str(part.name).begins_with("Wheel"):
			continue
		var local:=car.global_transform.affine_inverse()*part.global_transform
		var surfaces:={}
		var mats:=[]
		for i in source.get_surface_count():
			var mat:=part.get_active_material(i)
			var label:=mat.resource_name.to_lower().trim_prefix("traffic_") if mat else ""
			if label.begins_with("glass") and car.has_meta("shattered"):
				part.set_surface_override_material(i,absent)
				mat=absent
			mats.append(mat)
			if not (label.begins_with("paint") or label.begins_with("chrome") or label.begins_with("steel")):
				continue
			var data:=source.surface_get_arrays(i)
			var points:PackedVector3Array=data[Mesh.ARRAY_VERTEX]
			var shift:=local.basis.inverse()*normal*depth
			var changed:=false
			for k in points.size():
				var d:float=(local*points[k]).distance_squared_to(hit)
				if d<2.1:
					points[k]+=shift*pow(1.0-d/2.1,2)
					changed=true
			if changed:
				data[Mesh.ARRAY_VERTEX]=points
				surfaces[i]=data
		if not surfaces.is_empty():
			var dent:=ArrayMesh.new()
			for i in source.get_surface_count():
				var arrays:Array=surfaces[i] if surfaces.has(i) else source.surface_get_arrays(i)
				dent.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
				dent.surface_set_material(i,mats[i])
			part.mesh=dent
