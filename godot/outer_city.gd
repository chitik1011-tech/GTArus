extends RefCounted

# Streets meet the original boulevard at its exact graph vertices in XZ metres.
const X := [-975,-835,-720,-570,-440,-320,-150,-8,150,270,425,540,705,835,975]
const Z := [-975,-820,-675,-545,-380,-265,-150,38,150,315,465,590,705,870,975]
const CELL := 128.0
const MAX_LIVE := 44
var junctions := {}
var lots: Array = []
var cells := {}
var live := {}
var queue: Array = []
var last_quality := -1

func _cell(point: Vector2) -> Dictionary:
	var key := Vector2i((point/CELL).floor())
	if not cells.has(key):
		cells[key] = {"roads":[],"buildings":[],"props":[],"center":(Vector2(key)+Vector2.ONE*0.5)*CELL}
	return cells[key]

func layout(roads: Array) -> void:
	var random := RandomNumberGenerator.new()
	for x in X.size():
		for z in Z.size():
			var a := Vector2(X[x],Z[z])
			if x+1<X.size():
				_street(roads,a,Vector2(X[x+1],a.y),12 if z%4==0 or a.y==38 else 8)
			if z+1<Z.size():
				_street(roads,a,Vector2(a.x,Z[z+1]),12 if x%4==0 or a.x==-8 else 8)
			if x+1<X.size() and z+1<Z.size():
				_block(a,Vector2(X[x+1],Z[z+1]),random)

func _street(roads: Array, a: Vector2, b: Vector2, width: int) -> void:
	var mid := (a+b)*0.5
	if maxf(absf(mid.x),absf(mid.y))<=150:
		return
	var axis := (b-a).normalized()
	var side := axis.orthogonal()
	var span := a.distance_to(b)
	var bend := 0.0
	if width==8 and span>=130 and maxf(absf(mid.x),absf(mid.y))>270:
		# Deterministic shape with straight tangents at the two junctions.
		bend = float(posmod(int(a.x)*31+int(a.y)*17,5)-2)*2.6
	var n := ceili(span/(24.0 if bend!=0 else 55.0))
	var start := a
	var last_pole := Vector2.INF
	for i in n:
		var t := float(i+1)/n
		var end := b if i==n-1 else a.lerp(b,t)+side*bend*sin(PI*t)*sin(PI*t)
		var local_axis := (end-start).normalized()
		var angle := atan2(local_axis.x,local_axis.y)
		var segment := [start.x,start.y,end.x,end.y,width,1,"residential","asphalt",0]
		roads.append(segment)
		var c := (start+end)*0.5
		_cell(c).roads.append(segment)
		start = end
		var edge := local_axis.orthogonal()*(width*0.5+3.2)
		if bend==0 or i%2==0:
			_prop("street_lamp_02",c+edge,5.8,angle)
			_prop("tree",c-edge,7.0+i%4,angle)
		if (mid.x < -440 or mid.x > 425) and (bend==0 or i%2==0):
			var pole := c+edge+local_axis*4.5
			_prop("utility_pole",pole,7.0,angle)
			if last_pole.is_finite():
				var wire := pole-last_pole
				_prop("wire",(pole+last_pole)*0.5,wire.length(),atan2(wire.x,wire.y))
			last_pole=pole
		if width>8 and i==1:
			_prop("bus_stop",c-edge+axis*9,2.9,angle+PI/2)
			_prop("litter_bin",c-edge+axis*13,0.9,angle)
		if i==0:
			_prop("speed_sign" if width>8 else "street_name_sign",a+axis*12+edge,2.7,angle)

func _prop(kind: String, p: Vector2, h: float, angle := 0.0) -> void:
	_cell(p).props.append([kind,Vector3(p.x,0,p.y),h,angle])

func _block(a: Vector2, b: Vector2, random: RandomNumberGenerator) -> void:
	var c := (a+b)*0.5
	if maxf(absf(c.x),absf(c.y))<150:
		return
	# Keep the layout of neighbouring blocks stable when a yard changes.
	random.seed = 7321 + int(a.x+975)*2000 + int(a.y+975)
	var park := (c.x<-440 and c.y<-380) or random.randf()<0.08
	var industrial := c.x>425 and c.y>150
	var cottages := not industrial and (c.x<-440 or c.y>705)
	var market := absf(c.x)<320 and c.y<-265
	var panel := not market and (c.x>270 or c.y>315)
	var span := b-a-Vector2(28,28)
	var columns := maxi(1,floori(span.x/(22 if cottages else 35)))
	var rows := maxi(2,floori(span.y/(24 if cottages else 32)))
	var step := span/Vector2(columns,rows)
	var promenade := not (industrial or cottages or market) and columns>=3 and random.randf()<0.48
	var path_column := random.randi_range(1,maxi(1,columns-2))
	for x in columns:
		for z in rows:
			var p := a+Vector2(14,14)+step*Vector2(x+0.5,z+0.5)
			if park and x==columns/2 and z==rows/2:
				_prop("skate",p,1)
				# Consume the usual tree draws so the neighbouring paths are stable.
				for draw in 16:
					random.randf()
				continue
			if park or (promenade and x==path_column):
				_green_lane(p,step,z,park,random)
				continue
			if random.randf()<0.08:
				if z==0 or z==rows-1:
					var access := p.y-a.y if z==0 else b.y-p.y
					_prop("parking",p,access,0.0 if z==0 else PI)
					continue
				_prop("tree",p-Vector2(6,0),8)
				_prop("shrub",p+Vector2(5,1),1.1)
				_prop("seat" if market else "garden",p,0.85)
				continue
			var facing := 0 if z%2 else 180
			if market and z==rows-1:
				facing = 0
			elif promenade and x!=path_column:
				facing = 0 if z<rows*0.5 else 180
			var sign_z := 1 if facing==0 else -1
			var kind := "panel" if panel else "stalinka"
			var height := random.randi_range(6,10)*3 if panel else random.randi_range(3,5)*3
			var size := Vector2(step.x-random.randf_range(6,12),random.randf_range(12,16))
			if industrial:
				kind = "garage"
				height = random.randi_range(4,6)
				size = Vector2(step.x-6,random.randf_range(15,19))
			elif cottages:
				kind = "house"
				height = random.randi_range(5,7)
				size = Vector2(random.randf_range(11,15),random.randf_range(8,11))
				p.x += random.randf_range(-1.5,1.5)
			var lo := p-size*0.5
			var hi := p+size*0.5
			var lot := {"p":[[lo.x,lo.y],[hi.x,lo.y],[hi.x,hi.y],[lo.x,hi.y]],"k":kind,"material":"concrete" if industrial or kind=="panel" else "brick","front":facing,"h":height,"index":lots.size()}
			if market and height>7 and (z==0 or z==rows-1):
				lot.shop = ["КОФЕ","АПТЕКА","КНИГИ","ПЕКАРНЯ"][random.randi_range(0,3)]
			lots.append(lot)
			_cell(p).buildings.append(lot)
			var yard := p+Vector2(0,sign_z*(size.y/2+3))
			if industrial:
				_prop("dumpster",yard+Vector2(9,0),1.6)
				_prop("utility_pole",yard-Vector2(10,0),7)
			elif cottages:
				_prop("garden",yard-Vector2(4,0),1)
				_prop("tree",yard+Vector2(6,0),random.randf_range(5,8))
			else:
				if lot.has("shop"):
					_prop("bike_rack",yard-Vector2(7,0),0.9)
					_prop("litter_bin",yard+Vector2(7,0),0.8)
				else:
					_prop("seat" if z%2 else "bike_rack",yard-Vector2(5,0),0.9,deg_to_rad(facing))
					_prop("tree",yard+Vector2(8,0),random.randf_range(6,9))
					_prop("shrub",yard-Vector2(10,0),0.85)

func _green_lane(p: Vector2, step: Vector2, row: int, park: bool, random: RandomNumberGenerator) -> void:
	# Adjacent path segments share endpoints. Keep furniture off the walkway.
	_prop("path",p,step.y)
	var side := 1 if row%2 else -1
	var activity: String = ["seat","pergola","garden"][row%3] if park else ["sandbox","bars","seat"][row%3]
	_prop(activity,p+Vector2(side*4,0),0.88)
	_prop("street_lamp_02" if row%2 else "shrub",p-Vector2(side*3,0),4.6 if row%2 else 1.0)
	for i in (4 if park else 2):
		var offset := Vector2(-1 if i%2 else 1,-1 if i<2 else 1)*step*0.31
		offset += Vector2(random.randf_range(-1,1),random.randf_range(-1,1))
		_prop("tree",p+offset,random.randf_range(6,11),random.randf()*TAU)

func stream(city, here: Vector2, initial: bool) -> void:
	var radius: float = [245,285,330,380][city.quality]
	for key in live.keys():
		var chunk: Node3D = live[key]
		if here.distance_squared_to(cells[key].center)>(radius+36)*(radius+36):
			chunk.queue_free()
			live.erase(key)
		elif last_quality!=city.quality:
			for child in chunk.get_children():
				if child is MultiMeshInstance3D:
					city._apply_batch_quality(child)
	last_quality = city.quality
	queue.clear()
	var lo := Vector2i(((here-Vector2.ONE*radius)/CELL).floor())
	var hi := Vector2i(((here+Vector2.ONE*radius)/CELL).floor())
	for x in range(lo.x,hi.x+1):
		for z in range(lo.y,hi.y+1):
			var key := Vector2i(x,z)
			if cells.has(key) and not live.has(key) and here.distance_squared_to(cells[key].center)<radius*radius:
				queue.append(key)
	queue.sort_custom(func(a,b): return here.distance_squared_to(cells[a].center)>here.distance_squared_to(cells[b].center))
	if initial:
		for i in mini(8,queue.size()):
			load_next(city)

func load_next(city) -> void:
	if queue.is_empty() or live.size()>=MAX_LIVE:
		return
	var key: Vector2i = queue.pop_back()
	var cell: Dictionary = cells[key]
	var chunk := Node3D.new()
	# Reuse shared GLB parts and materials. Temporary batch descriptors and
	# generated physics/render nodes belong to this cell alone.
	var original: Dictionary = city.batches
	city.batches = {}
	city.district_chunk = chunk
	city._draw_roads(cell.roads,junctions,true)
	for lot in cell.buildings:
		city._building(lot,lot.index)
		_facade(city,lot)
	for prop in cell.props:
		if prop[0]=="wire":
			_cable(city,prop[1],prop[2],prop[3])
		elif prop[0]=="parking":
			_parking(city,prop[1],prop[2],prop[3])
		elif prop[0]=="skate":
			_skate(city,prop[1])
		elif prop[0] in ["tree","garden","bars","pergola","seat","path","sandbox","shrub","bike_rack"]:
			city._yard_item(prop[0],prop[1],prop[2],prop[3])
		else:
			city._prop(prop[0],prop[1],prop[2],prop[3],95.0)
	for batch in city.batches:
		city._make_batch(batch)
	city.district_chunk = null
	city.batches = original
	city.add_child(chunk)
	live[key] = chunk

func _facade(city, lot: Dictionary) -> void:
	if lot.h<8:
		return
	var width: float = lot.p[2][0]-lot.p[0][0]
	var dir := 1 if lot.front==0 else -1
	var wall := Vector3(lot.p[0][0],0,lot.p[2 if dir>0 else 0][1])
	var turn := deg_to_rad(float(lot.front))
	for i in mini(3,int(lot.h/6)):
		var x := width*(0.13+0.23*posmod(int(lot.index)+i,4))
		city._prop("aircon",wall+Vector3(x,3.65+3*i,dir*0.23),0.54,turn,52.0)
	var steel: Material = city._material("yard_steel",Color("#365859"),0.56)
	var pipe := wall+Vector3(width-0.75,0,dir*0.15)
	city._detail_box(pipe+Vector3.UP*lot.h*0.5,Vector3(0.11,lot.h-0.35,0.12),steel)
	for i in range(1,int(lot.h),3):
		city._detail_box(pipe+Vector3.UP*i,Vector3(0.19,0.055,0.21),steel)

func _cable(city, p: Vector3, span: float, turn: float) -> void:
	var mat: Material = city._material("cable",Color("#292c32"))
	var basis := Basis(Vector3.UP,turn)
	for offset in [-0.18,0.18]:
		var prev := p+basis*Vector3(offset,6.55,-span*0.5)
		for i in range(1,7):
			var t := i/6.0
			var end := p+basis*Vector3(offset,6.55-span*0.06*t*(1.0-t),span*(t-0.5))
			var d := end-prev
			var shape := Basis.looking_at(d)*Basis.from_scale(Vector3(0.036,0.036,d.length()+0.01))
			city._instance(city.unit_box,mat,Transform3D(shape,(end+prev)*0.5),"wire",85.0)
			prev=end

const PARKED := ["sedan","coupe","compact","suv","tourer","fastback"]

func _parking(city, p: Vector3, access: float, turn: float) -> void:
	var basis := Basis(Vector3.UP,turn)
	var asphalt: Material = city._material("asphalt")
	var paint: Material = city._material("paint")
	city._surface(p+Vector3.UP*0.021,Vector2(17,13),asphalt,0,4.0)
	city._surface(p+basis*Vector3(0,0.019,-(access+6.5)/2),Vector2(5.5,access-6.5),asphalt,0,4.0)
	var seed_index := posmod(int(p.x*7+p.z),PARKED.size())
	for i in 6:
		city._box(p+basis*Vector3((i-2.5)*3,0.029,3),Vector3(0.10,0.008,5.6),paint,0,false,"markings")
		if i==5 or i==(seed_index%3+1):
			continue
		var name: String = PARKED[(seed_index+i)%PARKED.size()]
		var at := p+basis*Vector3((i-2)*3,0.024,3.05)
		var angle := turn+PI*((seed_index+i)%2)
		var size: Vector3 = city.CAR_SIZE[name]
		if city._prop(name,at,size.y,angle,115.0):
			city._solid(at+Vector3.UP*size.y*0.5,size*Vector3(0.91,1,0.97),angle)
	city._prop("parking_meter",p+basis*Vector3(7.9,0.022,-4),1.25,turn,64.0)

func _skate(city, p: Vector3) -> void:
	var paving: Material = city._material("pavement")
	var steel: Material = city._material("yard_steel",Color("#365859"),0.56)
	var trim: Material = city._material("yard_ochre",Color("#da913d"))
	city._surface(p+Vector3.UP*0.03,Vector2(18,18),paving,0,2.0)
	for side in [-1,1]:
		var deck := p+Vector3(-3,0.82,side*7.7)
		city._box(deck,Vector3(6,1.6,1.65),steel,0,true,"skate")
		city._box(deck+Vector3(0,0.83,-side*0.82),Vector3(6.1,0.08,0.09),trim,0,false,"skate")
		# Chord segments follow a parabolic quarter ramp. Tilt colliders with the deck.
		var prev := p+Vector3(-3,0.03,side*3.9)
		for i in range(1,7):
			var t := i/6.0
			var end := p+Vector3(-3,0.03+1.59*t*t,side*(3.9+3*t))
			var d := end-prev
			var pitch: float = -atan2(d.y,absf(d.z))*side
			var size := Vector3(6,0.12,d.length()+0.025)
			var center := (prev+end)*0.5-Vector3.UP*0.06
			var basis := Basis(Vector3.RIGHT,pitch)*Basis.from_scale(size)
			city._instance(city.unit_box,paving,Transform3D(basis,center),"skate",125.0)
			city._solid(center,size)
			city.district_chunk.get_child(-1).rotation.x=pitch
			prev=end
		city._detail_box(p+Vector3(3,0.32,side*1.9),Vector3(0.09,0.6,0.09),steel)
	city._box(p+Vector3(3,0.65,0),Vector3(0.09,0.09,4.8),trim,0,true,"skate")
	city._box(p+Vector3(6,0.26,1),Vector3(1.1,0.48,5),paving,0,true,"skate")
	city._prop("bench",p+Vector3(4,0.03,-7.5),0.85,0,65.0)
	city._prop("bike_rack",p+Vector3(6,0.03,7.5),0.85,0,65.0)

var lanes := {}
var lane_rng := RandomNumberGenerator.new()

func index_lane(edge: Dictionary) -> void:
	var a: Vector2 = edge.from
	var b: Vector2 = edge.to
	if a.distance_to(b)<11:
		return
	var key := Vector2i(((a+b)/(2*CELL)).floor())
	if not lanes.has(key):
		lanes[key] = []
	lanes[key].append(edge)

# Reassign only distant actors, retaining models, animation players and bodies.
func recycle(city, here: Vector2) -> void:
	var nearby := []
	var key := Vector2i((here/CELL).floor())
	for x in range(-2,3):
		for z in range(-2,3):
			for edge in lanes.get(key+Vector2i(x,z),[]):
				var distance := here.distance_to((Vector2(edge.from)+Vector2(edge.to))*0.5)
				if distance>35 and distance<135:
					nearby.append(edge)
	if nearby.is_empty():
		return
	var origin := Vector3(here.x,0,here.y)
	for data in city.moving_cars:
		var car: Node3D = data.node
		if car.position.distance_to(origin)<165:
			continue
		for attempt in 36:
			var edge: Dictionary = nearby[lane_rng.randi_range(0,nearby.size()-1)]
			var axis := (Vector2(edge.to)-Vector2(edge.from)).normalized()
			var t := lane_rng.randf_range(0.26,0.74) if Vector2(edge.from).distance_to(edge.to)>34 else 0.5
			var p := Vector2(edge.from).lerp(edge.to,t)+axis.orthogonal()*float(edge.width)*0.24
			if here.distance_to(p)<32:
				continue
			if not city._traffic_clear(Vector3(p.x,0.03,p.y),atan2(axis.x,axis.y),car,0.6):
				continue
			data.edge = edge
			data.t = t
			data.actual_speed = 0.0
			data.erase("transition")
			city._place_traffic(data)
			break
	for data in city.pedestrians:
		var person: Node3D = data.node
		if person.position.distance_to(origin)<125:
			continue
		var edge: Dictionary = nearby[lane_rng.randi_range(0,nearby.size()-1)]
		var a: Vector2 = edge.from
		var b: Vector2 = edge.to
		var offset := (b-a).normalized().orthogonal()*(float(edge.width)*0.5+1.15)
		var trim := minf(0.4,8.4/a.distance_to(b))
		data.a = a.lerp(b,trim)+offset
		data.b = a.lerp(b,1-trim)+offset
		data.t = lane_rng.randf()
