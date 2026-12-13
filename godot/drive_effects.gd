extends Node3D

# Fixed-size ring shared by all player cars. World-space segments survive dismounts.
const CAPACITY := 256
var marks := MultiMesh.new()
var cursor := 0
var previous: Array[Vector3] = []
var emitters: Array[CPUParticles3D] = []
var lamps: Array[SpotLight3D] = []
var headlight_basis:=Basis(Vector3.UP,PI)*Basis(Vector3.RIGHT,-0.095)
var axle: Array[Vector3] = []

func _ready() -> void:
	var strip:=PlaneMesh.new()
	strip.size=Vector2(0.18,1.0)
	var rubber:=StandardMaterial3D.new()
	rubber.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	rubber.albedo_color=Color(0.045,0.04,0.036,0.48)
	strip.material=rubber
	marks.mesh=strip
	marks.transform_format=MultiMesh.TRANSFORM_3D
	marks.instance_count=CAPACITY
	marks.visible_instance_count=0
	var tracks:=MultiMeshInstance3D.new()
	tracks.multimesh=marks
	tracks.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(tracks)
	var mist:=QuadMesh.new()
	var mat:=StandardMaterial3D.new()
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode=BaseMaterial3D.BILLBOARD_ENABLED
	mat.vertex_color_use_as_albedo=true
	var cloud:=GradientTexture2D.new()
	cloud.fill=GradientTexture2D.FILL_RADIAL
	cloud.fill_from=Vector2(0.5,0.5)
	cloud.fill_to=Vector2(1.0,0.5)
	cloud.gradient=Gradient.new()
	cloud.gradient.colors=PackedColorArray([Color(0.85,0.85,0.86,0.3),Color(0.85,0.85,0.86,0)])
	mat.albedo_texture=cloud
	mist.material=mat
	for i in 2:
		var puff:=CPUParticles3D.new()
		puff.mesh=mist
		puff.emitting=false
		puff.amount=14
		puff.lifetime=0.85
		puff.gravity=Vector3(0,0.55,0)
		puff.direction=Vector3.UP
		puff.initial_velocity_min=0.4
		puff.initial_velocity_max=1.3
		puff.scale_amount_min=0.5
		puff.scale_amount_max=1.6
		puff.color_ramp=Gradient.new()
		puff.color_ramp.colors=PackedColorArray([Color.WHITE,Color(1,1,1,0)])
		puff.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(puff)
		emitters.append(puff)
		var light:=SpotLight3D.new()
		light.visible=false
		light.light_color=Color("#ffeccb")
		light.light_energy=4.0
		light.spot_range=28.0
		light.spot_angle=27.0
		add_child(light)
		lamps.append(light)

func attach(car:Node3D,wheels:Array) -> void:
	detach()
	for wheel in wheels:
		var local:=car.to_local(wheel.global_position)
		if local.z<0:
			axle.append(Vector3(local.x,0,local.z))

func detach() -> void:
	previous.clear()
	axle.clear()
	for light in lamps:
		light.visible=false
	for puff in emitters:
		puff.visible=false
		puff.restart()
		puff.emitting=false
		puff.process_mode=Node.PROCESS_MODE_DISABLED

func update_car(car:Node3D,sliding:bool,wet:bool,night:bool,level:int) -> void:
	if axle.size()!=2:
		return
	var smoke:=sliding and level>0 and not wet
	if not smoke:
		previous.clear()
	var size:Vector3=car.get_meta("body_size") if night else Vector3.ZERO
	var point:=car.global_transform
	for i in 2:
		var light:=lamps[i]
		light.visible=night and (level>=2 or i==0)
		if light.visible:
			var x:=size.x*(i-0.5)*0.64 if level>=2 else 0.0
			light.global_transform=point*Transform3D(headlight_basis,Vector3(x,size.y*0.42,size.z*0.5+0.02))
		var puff:=emitters[i]
		if not smoke:
			if puff.emitting:
				puff.emitting=false
			continue
		var pos:=point*axle[i]
		puff.global_position=pos+Vector3.UP*0.16
		if not puff.emitting:
			puff.process_mode=Node.PROCESS_MODE_INHERIT
			puff.visible=true
			puff.emitting=true
		pos.y=0.042
		if previous.size()<=i:
			previous.append(pos)
			continue
		var diff:=pos-previous[i]
		var length:=diff.length()
		if length<0.23:
			continue
		if length<1.8:
			var basis:=Basis(Vector3.UP,atan2(diff.x,diff.z))*Basis.from_scale(Vector3(1,1,length+0.015))
			marks.set_instance_transform(cursor,Transform3D(basis,(previous[i]+pos)*0.5))
			cursor=(cursor+1)%CAPACITY
			marks.visible_instance_count=mini(marks.visible_instance_count+1,CAPACITY)
		previous[i]=pos
