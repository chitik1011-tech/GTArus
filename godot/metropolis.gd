extends RefCounted

# Full extents in metres. Only arterial links persist outside the old district.
# Building, furnishing and terrain descriptors live for one 128 m chunk.
const LIMIT := 5000.0
const RIVER := 1536.0
const RIDGE := 3328.0
const XS := [-4975,-4608,-4096,-3584,-3072,-2560,-2048,-1536,-975,-570,-8,540,975,1280,1792,2048,2304,2560,2816,3072,3584,4096,4608,4975]
const ZS := [-4975,-4608,-4096,-3584,-3072,-2560,-2048,-1536,-975,-545,38,465,975,1536,2048,2560,3072,3584,4096,4608,4975]
const SHOP_TITLES := ["ПРОДУКТЫ","КОФЕ","МАРКЕТ"]
var office_glass: ShaderMaterial
var granite: StandardMaterial3D
var stone: StandardMaterial3D

func outside_core(center: Vector2) -> bool:
	return maxf(absf(center.x),absf(center.y))>1024.0

func district(p: Vector2) -> String:
	if maxf(absf(p.x),absf(p.y))<975:
		return "Старый город"
	if absf(p.x-RIVER)<180:
		return "Синие причалы"
	if absf(p.x-RIDGE)<350:
		return "Каменный хребет"
	if p.x>RIDGE+350 or p.x<-2900:
		return "Сосновый бор"
	if p.x>1700 and absf(p.y)<1680:
		return "Деловой берег"
	if p.x< -975 or p.y>3090:
		return "Заречные дачи"
	if p.y< -1600:
		return "Северная промзона"
	return "Южный парк" if p.y>975 else "Университетская"

func _width(axis: float) -> int:
	if axis in [-8.0,38.0] or absf(axis)==4975:
		return 16
	return 12 if fmod(absf(axis),1024.0)==0 else 9

func extend_roads(outer, roads: Array) -> void:
	for x in XS.size():
		for z in ZS.size():
			var a := Vector2(XS[x],ZS[z])
			if x+1<XS.size():
				_link(outer,roads,a,Vector2(XS[x+1],a.y),_width(a.y))
			if z+1<ZS.size():
				_link(outer,roads,a,Vector2(a.x,ZS[z+1]),_width(a.x))

func _link(outer, roads: Array, a: Vector2, b: Vector2, width: int) -> void:
	var mid := (a+b)*0.5
	if maxf(absf(mid.x),absf(mid.y))<=975:
		return
	# Short spans keep road tiles inside the existing draw distance. Explicit
	# endpoints avoid even sub-millimetre gaps between traffic graph keys.
	var count := ceili(a.distance_to(b)/104.0)
	var start := a
	for i in count:
		var end := b if i==count-1 else a.lerp(b,float(i+1)/count)
		var segment := [start.x,start.y,end.x,end.y,width,1,"trunk" if width>=16 else "secondary","asphalt",0]
		roads.append(segment)
		outer._cell((start+end)*0.5).roads.append(segment)
		start=end

func ground(city, grass: Material) -> void:
	# Two real banks. Only bridge decks carry the player across the channel.
	for side: float in [-1.0,1.0]:
		var bank := RIVER+side*64.0
		var width := LIMIT-side*bank
		var middle := (bank+side*LIMIT)*0.5
		city._solid(Vector3(middle,-0.5,0),Vector3(width,1,2*LIMIT))
		city._surface(Vector3(middle,-0.015,0),Vector2(width,2*LIMIT),grass,0,3.0)
		city._solid(Vector3(side*(LIMIT+0.5),4,0),Vector3(1,12,2*LIMIT+1))
		city._solid(Vector3(0,4,side*(LIMIT+0.5)),Vector3(2*LIMIT+1,12,1))
		city._box(Vector3(bank,-3.0,0),Vector3(0.6,6,2*LIMIT),city._material("pavement"),0,false,"quay")
	for z in ZS:
		city._solid(Vector3(RIVER,-0.65,z),Vector3(128,1.3,_width(z)+5))
	var water := ShaderMaterial.new()
	water.shader=Shader.new()
	water.shader.code="""
shader_type spatial;
render_mode world_vertex_coords;
varying vec2 world;
void vertex() { world = VERTEX.xz; }
void fragment() {
	vec2 wave = sin(world*vec2(2.42,1.46)+vec2(0.76,-0.92)*TIME+sin(world.yx*1.67+TIME));
	NORMAL=normalize((VIEW_MATRIX * vec4(wave.x*0.13,1.0,wave.y*0.08,0.0)).xyz);
	ALBEDO=vec3(0.021,0.086,0.12)+0.012*wave.x;
	METALLIC=0.32;
	ROUGHNESS=0.15;
}"""
	city._instance(city.surface_meshes.unit,water,Transform3D(Basis.from_scale(Vector3(128,1,2*LIMIT)),Vector3(RIVER,-4.2,0)),"ground")
	stone=city._material("pavement").duplicate()
	stone.uv1_triplanar=true
	stone.uv1_world_triplanar=true
	stone.uv1_scale=Vector3.ONE*0.31
	granite=city._material("concrete",Color.WHITE).duplicate()
	granite.uv1_triplanar=true
	granite.uv1_world_triplanar=true
	granite.uv1_scale=Vector3.ONE*0.07
	granite.vertex_color_use_as_albedo=true
	granite.vertex_color_is_srgb=true
	office_glass=ShaderMaterial.new()
	office_glass.shader=Shader.new()
	office_glass.shader.code="""
shader_type spatial;
render_mode world_vertex_coords;
uniform float darkness = 0.0;
varying vec3 world;
varying vec3 dir;
void vertex() { world=VERTEX; dir=NORMAL; }
void fragment() {
	vec2 uv=vec2(abs(dir.z)>0.5?world.x:world.z,world.y)/vec2(1.75,3.45);
	vec2 pane=abs(fract(uv)-0.5);
	vec2 aa=clamp(fwidth(uv),vec2(0.01),vec2(0.18));
	vec2 edge=smoothstep(vec2(0.46,0.39)-aa,vec2(0.46,0.39)+aa,pane);
	float frame=max(max(edge.x,edge.y),abs(dir.y));
	float seed=fract(sin(dot(floor(uv),vec2(0.27,1.24)))*1381.23);
	ALBEDO=mix(vec3(0.055,0.115,0.17)+seed*0.043,vec3(0.29,0.33,0.36),frame);
	ROUGHNESS=mix(0.12,0.48,frame);
	METALLIC=0.53;
	EMISSION=vec3(0.56,0.38,0.20)*smoothstep(0.93,0.96,seed+0.34*darkness)*(1.0-frame)*(1.0+darkness);
}"""

func _nearest(coords: Array, p: float) -> float:
	var index := coords.bsearch(p)
	if index==0 or index<coords.size() and absf(coords[index]-p)<absf(coords[index-1]-p):
		return coords[index]
	return coords[index-1]

func build(city, center: Vector2, roads: Array) -> void:
	var seed_id := hash(Vector2i(center))
	var dice := RandomNumberGenerator.new()
	dice.seed=seed_id
	var road_z := _nearest(ZS,center.y)
	if absf(center.x-RIVER)==64:
		_quay(city,center,road_z)
	if absf(center.x-RIDGE)<=192:
		_mountain(city,center,road_z)
	for road in roads:
		_decorate(city,road)
	for i in 4:
		for j in 4:
			var p:=center+Vector2(i*32-48,j*32-48)
			if maxf(absf(p.x),absf(p.y))>4960 or absf(p.x-RIVER)<80 or absf(p.x-RIDGE)<210:
				continue
			var x := _nearest(XS,p.x)
			var z := _nearest(ZS,p.y)
			if absf(x-p.x)<25 or absf(z-p.y)<25:
				continue
			var lot:=Vector3(p.x,0,p.y)
			var turn:=PI if z<p.y else 0.0
			var outward:=Vector3(0,0,-1 if turn==PI else 1)
			var kind:=district(p)
			var axis_id:=posmod(floori(p.x/32),8)
			if absf(p.y-z)<57 and axis_id==5 and kind!="Сосновый бор":
				shop(city,lot,turn,posmod(seed_id,3))
			elif kind=="Сосновый бор" or dice.randf()<0.17:
				_grove(city,lot,dice,kind=="Сосновый бор")
			elif kind=="Деловой берег" and posmod(i+j,2)==0:
				_tower(city,lot,dice.randi_range(16,42),i)
			elif absf(p.y-z)<65 and axis_id==2:
				city.suburbs._parking(city,lot,absf(p.y-z),turn+PI)
			elif kind=="Заречные дачи":
				_house(city,lot,turn,outward,dice)
			else:
				var industrial := kind=="Северная промзона"
				var model: String = "garage_building" if industrial else ["urban8/loft","urban8/office","panel_building","brick_building"][dice.randi_range(0,3)]
				var height := 5.5 if industrial else 3.2*dice.randi_range(3,9)
				var size := Vector2(24 if industrial else dice.randf_range(17,26),16)
				_structure(city,model,p,size,height,turn)
				city._prop("dumpster" if industrial else "bench",lot+outward*10.5,1.6 if industrial else 0.9,turn,65)
				city._yard_item("tree",lot+outward*11+Vector3.RIGHT*9,dice.randf_range(6,10),turn)

func _decorate(city, road: Array) -> void:
	var a := Vector3(road[0],0,road[1])
	var b := Vector3(road[2],0,road[3])
	var dir := a.direction_to(b)
	var side := Vector3(dir.z,0,-dir.x)
	var width := float(road[4])
	var turn := atan2(dir.x,dir.z)
	for i in 2:
		var c := a.lerp(b,0.25+0.5*i)
		if absf(c.x-RIVER)<68 or absf(c.x-RIDGE)<204:
			continue
		var edge := side*(width*0.5+3.3)
		if i==0 and city.has_method("_breakable"):
			city._breakable("lamp",c+edge,Vector3(0.2,6,0.2),turn,city.district_chunk)
			city._breakable("tree",c-edge,Vector3(0.5,8,0.5),turn,city.district_chunk)
		else:
			city._prop("street_lamp_02",c+edge,6,turn,110)
			city._yard_item("tree",c-edge,8,turn)
		# Fill wide verges without obstacles on the pavement or at junctions.
		var planted:=c+side*(width*0.5+7.0)+dir*7
		if absf(planted.x-_nearest(XS,planted.x))>11 and absf(planted.z-_nearest(ZS,planted.z))>11:
			city._yard_item("tree",planted,10.0,turn)
			city._yard_item("shrub",planted-dir*2,1,turn)
			city._yard_item("shrub",planted+dir*3,1.35,turn)
		if width>=16 and i==1:
			city._prop("speed_sign",c-edge+dir*7,3.0,turn,85.0)
	if width>=16:
		var paint: Material=city._material("paint")
		for sign_dir: float in [-1,1]:
			for i in 9:
				var c:=a.lerp(b,0.15+0.085*i)+side*4*sign_dir+Vector3.UP*0.025
				city._box(c,Vector3(0.12,0.008,3.6),paint,turn,false,"markings")

func _structure(city, model: String, p: Vector2, size: Vector2, height: float, turn: float) -> void:
	var c := Vector3(p.x,height*0.5,p.y)
	var volume := Vector3(size.x,height,size.y)
	if not city._whole_building(model,p,size,height,rad_to_deg(turn)):
		city._box(c,volume,stone,0,false,"housing")
	city._solid(c,volume)

func _grove(city, p: Vector3, rng: RandomNumberGenerator, forest: bool) -> void:
	for i in (5 if forest else 2):
		var c:=p+Vector3(rng.randf_range(-12,12),0,rng.randf_range(-12,12))
		city._yard_item("tree",c,rng.randf_range(7,16),rng.randf()*TAU)
		if i<2:
			city._yard_item("shrub",c+Vector3(1,0,1),1,0)
	if not forest:
		city._yard_item("seat",p,0.8,0)

func _house(city, p: Vector3, turn: float, outward: Vector3, rng: RandomNumberGenerator) -> void:
	_structure(city,"private_house",Vector2(p.x,p.z),Vector2(13,10),rng.randf_range(5.5,7.3),turn)
	city._yard_item("tree",p+Vector3.RIGHT*9,9,turn)
	city._yard_item("garden",p+outward*8,0.85,turn)
	for side: float in [-1,1]:
		var base:=p+outward*12+Vector3.RIGHT*side*6.0
		var size:=Vector3(8,1.18,0.12)
		if city.has_method("_breakable"):
			city._breakable("fence",base,size,turn,city.district_chunk)
		else:
			city._box(base+Vector3.UP*0.59,size,city._material("yard_timber",Color("#a87348")),turn,true,"fence")

func _tower(city, p: Vector3, floors: int, variant: int) -> void:
	var h:=floors*3.45
	var w:=24.5-variant
	var crown: Material=city._material("crown",Color("#bad8de"),0.31)
	var start:=0.0
	for i in 3:
		var length: float=h*[0.6,0.27,0.13][i]
		var mid:=p+Vector3(0,start+length/2,0)
		city._box(mid,Vector3(w,length,w-2),office_glass,0,i==0,"tower")
		start+=length
		city._box(p+Vector3.UP*start,Vector3(w+0.4,0.73,w-1.6),crown,0,false,"tower")
		w-=2.5
	city._box(p+Vector3(0,3.2,(21.5-variant)*0.5),Vector3(11,0.32,4.7),stone,0,true,"tower_entrance")
	for x in [-4.7,4.7]:
		city._box(p+Vector3(x,1.52,(24.5-variant)*0.5),Vector3(0.39,3.05,0.39),crown,0,true,"tower_entrance")
	city._surface(p+Vector3.UP*0.016,Vector2(30,30),city._material("pavement"),0,2.5)

func _beam(city, start: Vector3, end: Vector3, radius: float, mat: Material, kind: String) -> void:
	var d:=end-start
	var basis:=Basis.looking_at(d)*Basis.from_scale(Vector3(radius,radius,d.length()))
	city._instance(city.unit_box,mat,Transform3D(basis,(start+end)*0.5),kind)

func _quay(city, c: Vector2, road_z: float) -> void:
	var water_side:=signf(c.x-RIVER)
	var rail: Material=city._material("river_rail",Color("#375465"),0.35)
	var edge:=_width(road_z)*0.5+2.35
	# The portal can lie on a cell seam. Trim both neighbouring walls to it.
	for sign_z in [-1.0,1.0]:
		var start:=maxf(c.y-64,road_z+edge) if sign_z>0 else c.y-64
		var end:=minf(c.y+64,road_z-edge) if sign_z<0 else c.y+64
		if end<=start:
			continue
		var middle:=Vector3(c.x+water_side,0,(start+end)/2)
		city._surface(middle+Vector3(water_side*4,0.021,0),Vector2(10,end-start),city._material("pavement"),0,2.0)
		city._box(middle+Vector3.UP*1.12,Vector3(0.24,0.18,end-start),rail,0,false,"quay_rail")
		city._box(middle+Vector3.UP*0.31,Vector3(0.42,0.62,end-start),stone,0,false,"quay_rail")
		city._solid(middle+Vector3.UP*0.85,Vector3(0.35,1.7,end-start))
		for i in ceili((end-start)/3.5):
			city._box(Vector3(middle.x,0.87,start+i*3.5),Vector3(0.1,0.58,0.1),rail,0,false,"quay_rail")
		if end-start>32:
			city._prop("bench",middle+Vector3.RIGHT*water_side*2.2,0.91,-water_side*PI/2,95)
	if road_z<c.y-64 or road_z>=c.y+64:
		return
	var tower: Material=city._material("river_pylon",Color("#e5e6de"),0.54)
	var cable: Material=city._material("river_cable",Color("#e36a38"),0.32)
	var base:=Vector3(RIVER+32*water_side,0,road_z)
	city._box(base-Vector3.UP*0.66,Vector3(64,1.30,2*edge+0.65),stone,0,false,"bridge")
	city._box(base+Vector3.UP*22,Vector3(1.55,1.65,edge*2),tower,0,false,"bridge")
	for side: float in [-1,1]:
		var foot:=base+Vector3.BACK*edge*side
		city._box(foot+Vector3.UP*12,Vector3(1.6,34,1.2),tower,0,false,"bridge")
		city._box(foot+Vector3.UP*0.38,Vector3(64,0.8,0.43),stone,0,false,"bridge")
		city._box(foot+Vector3.UP*1.14,Vector3(64,0.22,0.31),rail,0,false,"bridge")
		city._solid(foot+Vector3.UP*0.98,Vector3(64,1.96,0.75))
		for direction in [-1,1]:
			for i in 6:
				_beam(city,foot+Vector3.UP*(23.0+i),foot+Vector3(direction*(6+4.8*i),0.72,0),0.105,cable,"stays")

func _ridge_height(x: float, z: float) -> float:
	var r:=absf(x-RIDGE)
	var profile:=clampf(1.0-pow(r/192.0,1.7),0,1)
	var wave:=sin(z*0.023+x*0.013)*33.0+cos(z*0.046-x*0.065)*25.0+sin(x*0.42+z*0.2)*15.0
	return 9.9+profile*(108.0+wave)

func _mountain(city, c: Vector2, road_z: float) -> void:
	var left:=maxf(RIDGE-192,c.x-64)
	var right:=minf(RIDGE+192,c.x+64)
	var width:=right-left
	var x:=(left+right)*0.5
	var margin:=_width(road_z)*0.5+2.4
	var geo:=SurfaceTool.new()
	geo.begin(Mesh.PRIMITIVE_TRIANGLES)
	geo.set_smooth_group(0)
	for i in range(int(left),int(right),16):
		for j in range(int(c.y)-64,int(c.y)+64,16):
			for uv: Vector2 in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.ZERO,Vector2.ONE,Vector2.DOWN]:
				var p:=Vector2(i,j)+uv*16
				var height:=_ridge_height(p.x,p.y)
				var color:=Color("#56714b").lerp(Color("#998b7d"),smoothstep(10.0,65.0,height))
				geo.set_color(color.lerp(Color("#f7f9fa"),smoothstep(112.0,155.0,height)))
				geo.add_vertex(Vector3(p.x,height,p.y))
	geo.index()
	geo.generate_normals()
	var mesh:=MeshInstance3D.new()
	mesh.mesh=geo.commit()
	mesh.material_override=granite
	city.district_chunk.add_child(mesh)
	# Continuous rock below the ridge with a through-cut on each E/W arterial.
	for side: float in [-1,1]:
		var start:=maxf(c.y-64,road_z+margin) if side>0 else c.y-64
		var end:=minf(c.y+64,road_z-margin) if side<0 else c.y+64
		if end>start:
			city._box(Vector3(x,4.95,(start+end)*0.5),Vector3(width,9.9,end-start),stone,0,true,"tunnel_wall")
	# Tree line and a cast-concrete arch around the tunnel mouth.
	if absf(c.x-RIDGE)==192:
		var face:=RIDGE+signf(c.x-RIDGE)*192
		for i in 9:
			var z:=c.y-60+i*14
			if absf(z-road_z)>margin+4:
				city._yard_item("tree",Vector3(face+signf(c.x-RIDGE)*6,0,z),9.0+posmod(int(z),8),float(i))
		if road_z>=c.y-64 and road_z<c.y+64:
			for side: float in [-1,1]:
				city._box(Vector3(face,4.5,road_z+side*(margin+1.0)),Vector3(6.5,9,2),stone,0,true,"tunnel_mouth")
			city._box(Vector3(face,8.1,road_z),Vector3(7,2.6,margin*2+4.8),city._material("recess",Color("#333c47")),0,true,"tunnel_mouth")
			_label(city,Vector3(face+3.6*signf(c.x-RIDGE),8.2,road_z),signf(c.x-RIDGE)*PI/2,"КАМЕННЫЙ  •  384 м",0.033)
	if road_z<c.y-64 or road_z>=c.y+64:
		return
	var light:=city._material("tunnel_lamp",Color("#ffdf9b")) as StandardMaterial3D
	light.emission_enabled=true
	light.emission=Color("#ffcb81")
	light.emission_energy_multiplier=2.7
	var stripe: Material=city._material("safety_gold",Color("#cd7e21"))
	var shade: Material=city._material("recess",Color("#333c47"))
	var center:=Vector3(x,0,road_z)
	city._box(center+Vector3.UP*8.35,Vector3(width,3.1,margin*2.0),stone,0,true,"tunnel_roof")
	for side: float in [-1,1]:
		var wall:=center+Vector3.BACK*side*margin
		city._box(wall+Vector3.UP*1.2,Vector3(width,0.33,0.06),stripe,0,false,"tunnel_stripe")
		city._box(wall+Vector3.UP*0.51,Vector3(width,1.0,0.07),shade,0,false,"tunnel_stripe")
		var chamfer:=Basis(Vector3.RIGHT,PI*side*0.25)*Basis.from_scale(Vector3(width,2.86,0.35))
		city._instance(city.unit_box,shade,Transform3D(chamfer,wall+Vector3(0,5.78,-side)),"arch")
		for i in range(int(left)+8,int(right),16):
			city._box(Vector3(i,6.67,road_z+side*(margin-2.7)),Vector3(4.5,0.17,0.46),light,0,false,"tunnel_light")
	if city.quality>0:
		for i in range(int(left)+16,int(right),32):
			_lamp(city,Vector3(i,5.9,road_z),21,1.4)

func _lamp(city, where: Vector3, radius: float, energy: float) -> void:
	var lamp:=OmniLight3D.new()
	lamp.light_color=Color("#ffe0b5")
	lamp.light_energy=energy
	lamp.omni_range=radius
	lamp.omni_attenuation=0.62
	lamp.position=where
	lamp.distance_fade_enabled=true
	lamp.distance_fade_begin=32
	lamp.distance_fade_length=25
	city.district_chunk.add_child(lamp)

func visit_shop(city) -> bool:
	for chunk in city.suburbs.live.values():
		for register in chunk.get_meta("counters",[]):
			if city.player.position.distance_to(register)<2.3:
				city.life._open()
				city.life.page=1
				return true
	return false

func _label(city, p: Vector3, turn: float, title: String, size: float) -> void:
	var label:=Label3D.new()
	label.text=title
	label.font_size=48
	label.pixel_size=size
	label.modulate=Color("#fef5d9")
	label.outline_size=5
	label.rotation.y=turn
	label.position=p
	label.visibility_range_end=65
	city.district_chunk.add_child(label)

func shop(city, p: Vector3, turn: float, variant: int) -> void:
	var basis:=Basis(Vector3.UP,turn)
	var chunk: Node3D=city.district_chunk
	var checkout:=p+basis*Vector3(0,0.95,-1.95)
	var registers: Array=chunk.get_meta("counters",[])
	registers.append(checkout)
	chunk.set_meta("counters",registers)
	var accents: Array[Color]=[Color("#246950"),Color("#8b4437"),Color("#225778")]
	var tint: Material=city._material("shop_trim"+str(variant),accents[variant],0.45)
	var white: Material=city._material("porcelain",Color("#f8e8ce"),0.50)
	var wood: Material=city._material("yard_timber",Color("#a87348"))
	var black: Material=city._material("recess",Color("#333c47"))
	var glass: StandardMaterial3D=city._material("shop_glass",Color("#bbdeeb77"),0.13)
	glass.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.cull_mode=BaseMaterial3D.CULL_DISABLED
	city._surface(p+Vector3.UP*0.021,Vector2(20,20),city._material("pavement"),0,2.4)
	city._box(p+basis*Vector3(0,2.2,-6),Vector3(16,4.4,0.31),stone,0,true,"shop_wall")
	city._box(p+Vector3.UP*4.3,Vector3(16.5,0.4,12.5),white,0,true,"shop_roof")
	city._box(p+basis*Vector3(0,3.5,6),Vector3(16,1.22,0.37),tint,0,true,"shop_sign")
	city._box(p+basis*Vector3(0,3.01,6.72),Vector3(16,0.12,1.42),white,0,false,"awning")
	_label(city,p+basis*Vector3(0,3.65,6.21),turn,SHOP_TITLES[variant],0.018)
	for side: float in [-1,1]:
		city._box(p+basis*Vector3(side*7.88,2.1,0),Vector3(0.24,4.2,12),stone,0,true,"shop_wall")
		for index in 3:
			var frame:=p+basis*Vector3(side*(1.4+2.2*index),0,6)
			city._box(frame+Vector3.UP*1.45,Vector3(0.11,2.9,0.19),black,0,true,"shop_frame")
			var window:=frame+basis*Vector3(side*1.1,0,0)
			var size:=Vector3(2.10,2.9,0.08)
			if city.has_method("_breakable"):
				city._breakable("glass",window,size,turn,chunk)
			else:
				city._box(window+Vector3.UP*1.45,size,glass,0,true,"shop_glass")
		for z in [-3.8,0.0,3.8]:
			city._box(p+basis*Vector3(side*4,4.01,z),Vector3(2.2,0.13,0.56),white,0,false,"ceiling_light")
		var shelf:=p+basis*Vector3(side*7.22,0,-1.4)
		city._solid(shelf+Vector3.UP,Vector3(1.14,2.0,7))
		for i in 5:
			var level:=shelf+Vector3.UP*(0.35+i*0.41)
			city._detail_box(level,Vector3(1.12,0.10,7),wood)
			for j in 14:
				var h:=0.17+posmod(i*3+j*2,5)*0.04
				city._detail_box(level+Vector3(0,0.05+h/2,j*0.48-3.12),Vector3(0.64,h,0.4),[tint,white,wood][posmod(i+j,3)])
		if variant==1:
			for z in [-2.5,2.3]:
				var table:=p+basis*Vector3(side*4,0,z)
				city._prop("street7/picnic",table,0.78,turn,65)
				city._solid(table+Vector3.UP*0.41,Vector3(2.18,0.82,1.8))
		else:
			var rack:=p+basis*Vector3(side*4,0,-0.8)
			city._box(rack+Vector3.UP*0.46,Vector3(1.14,0.92,4.9),white,0,true,"shop_counter")
			for i in 5:
				city._prop("street7/crate",rack+Vector3(0,0.92,-1.8+0.9*i),0.38,turn,45)
		city._prop("street7/planter",p+basis*Vector3(side*2.32,0,7.1),0.67,turn,60)
	city._box(checkout-Vector3.UP*0.48,Vector3(4.0,0.95,0.91),tint,0,true,"shop_counter")
	city._detail_box(checkout,Vector3(4.2,0.12,1.1),white)
	city._detail_box(checkout+Vector3.UP*0.29,Vector3(0.68,0.51,0.23),black)
	_label(city,checkout+basis*Vector3(0,0.75,0.14),turn,"КАССА  ·  кнопка авто",0.0048)
	city._prop("vending",p+basis*Vector3(3.5,0,-5.2),1.95,turn,65)
	city._prop("street7/bin",p+basis*Vector3(-3.5,0,-5.2),0.87,turn,50)
	if city.quality>0:
		_lamp(city,p+Vector3.UP*3.6,9.6,1.65)
