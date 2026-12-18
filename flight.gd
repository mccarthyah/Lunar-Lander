extends Node3D

const ICE = Color('60fff0')
const GOLD = Color('ffad47')
const INK = Color('101830')
var ship = Node3D.new()
var cam = Camera3D.new()
var hud = Node2D.new()
var plume: MeshInstance3D
var drift = Vector2.ZERO
var stick = Vector2.ZERO
var pilot = -1
var burner = -1
var vertical = 0.0
var fuel = 100.0
var state = 'READY'
var left: Vector2
var right: Vector2
var screen: Vector2
var level = 1

func part(parent, p, bottom, top, h, color, lit=true, sides=8):
	var m = MeshInstance3D.new()
	var c = CylinderMesh.new()
	c.radial_segments = sides
	c.bottom_radius = bottom
	c.top_radius = top
	c.height = h
	m.mesh = c
	var mat = StandardMaterial3D.new()
	mat.albedo_color = color
	if not lit: mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.material_override = mat
	parent.add_child(m)
	m.position = p
	return m

func _ready():
	add_child(ship)
	add_child(canyon)
	add_child(cam)
	add_child(hud)
	hud.draw.connect(display)
	var sun = DirectionalLight3D.new()
	add_child(sun)
	sun.rotation_degrees = Vector3(-35,-50,0)
	sun.light_energy = 1.65
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 56
	var fill = DirectionalLight3D.new()
	add_child(fill)
	fill.rotation_degrees = Vector3(-60,125,0)
	fill.light_color = Color('adbfff')
	fill.light_energy = 0.72
	landscape()
	setup_effects()
	for row in [[0.65,0.48,0.27,0.52,INK],[1.05,1.04,1.04,0.46,GOLD],[1.36,1.09,1.09,0.16,INK],[1.72,1,0.86,0.62,Color.WHITE],[2.17,0.87,0.76,0.34,INK],[2.4,0.78,0.53,0.16,Color.WHITE],[2.55,0.32,0.32,0.15,GOLD]]:
		part(ship,Vector3.UP*row[0],row[1],row[2],row[3],row[4])
	for i in 4:
		var d = Vector3.RIGHT.rotated(Vector3.UP,PI/4+i*PI/2)
		var leg = part(ship,d*1.17+Vector3.UP*0.62,0.065,0.09,1.4,Color.WHITE)
		leg.quaternion = Quaternion(Vector3.UP,(Vector3.UP-d*0.68).normalized())
		part(ship,d*1.55+Vector3.UP*0.07,0.26,0.19,0.14,GOLD)
		part(ship,d*0.94+Vector3.UP*1.42,0.15,0.15,0.5,INK)
		part(ship,d*0.94+Vector3.UP*1.7,0.13,0.13,0.08,ICE,false)
	part(ship,Vector3(-0.48,2.77,0),0.025,0.025,0.85,Color.WHITE)
	part(ship,Vector3(-0.48,3.2,0),0.07,0.07,0.12,GOLD,false)
	plume = part(ship,Vector3.DOWN*0.56,0,0.4,2,GOLD,false)
	reset()

func regolith(cliff: bool) -> ShaderMaterial:
	var surface = ShaderMaterial.new()
	surface.shader = preload('res://lunar.gdshader')
	surface.set_shader_parameter('rock_color',Color('9596aa') if cliff else Color('858799'))
	surface.set_shader_parameter('cliff',float(cliff))
	return surface

const WIDTH = 105
const ORIGIN = Vector2(-26,-10)
var heights = PackedFloat32Array()
var expedition = RandomNumberGenerator.new()
var generated_level = 0
var route: PackedVector2Array
var radar_points = []

func relief(p: Vector2, features: Array, noise: FastNoiseLite) -> float:
	var distance = INF
	for i in range(1,route.size()):
		distance = minf(distance,p.distance_to(Geometry2D.get_closest_point_to_segment(p,route[i-1],route[i])))
	var n = noise.get_noise_2dv(p)
	var height = 0.0
	for f in features:
		var d = p.distance_to(f[0])/f[1]
		if d>=1: continue
		var shape = 0.0
		match f[3]:
			0: shape = pow(1-d*d,2) # mound
			1: shape = 1-smoothstep(0,1,d) # hill
			2: shape = (1-d)*(1+0.42*n) # mountain
			3: shape = smoothstep(0.06,0.25,d)*0.48+0.52 if d<0.25 else (1-d)/0.75
			4: shape = (1-smoothstep(0.64,1,d))*(0.87+0.24*n) # canyon rim
		height = maxf(height,shape*f[2])
	var clearance = 2.65-minf(level-1,5)*0.1
	var cut = smoothstep(clearance,clearance+2.5,distance+0.32*n)
	return -0.38+height*cut*smoothstep(4.5,6.5,p.length())

func sculpt(rng: RandomNumberGenerator):
	var features = []
	var noise = FastNoiseLite.new()
	noise.seed = rng.randi_range(1,9999999)
	noise.frequency = 0.29
	var shift = rng.randi_range(0,4)
	for side in [-1,1]:
		for i in 5:
			var kind = (i+shift+side+5)%5
			var center = Vector2(side*rng.randf_range(7,13),i*5.8+rng.randf_range(-1,1))
			var radius = [4,7,8,6,9][kind]*rng.randf_range(0.85,1.14)
			var altitude = [3,5,14,9,12][kind]*rng.randf_range(0.8,1.1)
			features.append([center,radius,altitude,kind])
	for gate in passes:
		for side in [-1,1]:
			features.append([gate+Vector2(side*6,0),5.5,rng.randf_range(5,10),[1,2,4][rng.randi_range(0,2)]])
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	heights.clear()
	radar_points.clear()
	for z in WIDTH:
		for x in WIDTH:
			var p = ORIGIN+Vector2(x,z)*0.5
			var h = relief(p,features,noise)
			var idx = heights.size()
			heights.append(h)
			if x%4==0 and z%4==0 and h>1: radar_points.append(Vector3(p.x,p.y,h))
			if idx>0 and x and z:
				st.set_normal(Vector3(heights[idx-1]-h,0.5,heights[idx-WIDTH]-h).normalized())
			else: st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(p.x,h,p.y))
			if x and z:
				for j in [idx-WIDTH-1,idx-WIDTH,idx,idx,idx-1,idx-WIDTH-1]: st.add_index(j)
	var terrain = MeshInstance3D.new()
	terrain.mesh = st.commit()
	terrain.material_override = regolith(true)
	canyon.add_child(terrain)

# Interpolate the same two triangles used by the surface mesh.
func elevation(p: Vector2) -> float:
	var grid = (p-ORIGIN)*2
	if grid.x<0 or grid.y<0 or grid.x>=WIDTH-1 or grid.y>=WIDTH-1: return -1
	var i = int(grid.y)*WIDTH+int(grid.x)
	var f = grid-grid.floor()
	return heights[i]*(1-maxf(f.x,f.y))+heights[i+1]*maxf(0,f.x-f.y)+heights[i+WIDTH]*maxf(0,f.y-f.x)+heights[i+WIDTH+1]*minf(f.x,f.y)

func landscape():
	seed(48)
	var noise = FastNoiseLite.new()
	noise.frequency = 0.055
	var craters = []
	for i in 65:
		var center = Vector2(randf_range(-30,30),randf_range(-24,36))
		var radius = randf_range(1.1,4.2)
		if center.length()>radius+5: craters.append(Vector3(center.x,center.y,radius))
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var last = []
	for iz in range(-88,84):
		var line = []
		for ix in range(-88,89):
			var pos = Vector2(ix,iz)*0.5+Vector2(randf(),randf())*0.18
			var outer = maxf(absf(pos.x)-19,absf(pos.y-9)-23)
			var n = noise.get_noise_2dv(pos)
			var y = -0.24 + n*0.13 + randf_range(-0.04,0.04)
			y += smoothstep(0,19,outer)*(9+13*n)
			for crater in craters:
				var d = pos.distance_to(Vector2(crater.x,crater.y))/crater.z
				if d<1.3:
					y += crater.z*(0.085*exp(-52*pow(d-0.96,2))-0.23*(1-smoothstep(0.2,1,d)))
			line.append(Vector3(pos.x,y,pos.y))
			var i = line.size()-1
			if last and i:
				for j in [last[i-1],last[i],line[i],line[i],line[i-1],last[i-1]]: st.add_vertex(j)
			if outer<0 and pos.length()>5 and randf()<0.009:
				var s = randf_range(0.08,0.42)
				part(self,line[i],s,s*0.42,s,Color('656678'),true,5).rotation.z = randf_range(-0.45,0.45)
		last = line
	st.generate_normals()
	var ground = MeshInstance3D.new()
	ground.mesh = st.commit()
	ground.material_override = regolith(false)
	add_child(ground)
	var stars = ImmediateMesh.new()
	var sky = MeshInstance3D.new()
	sky.mesh = stars
	add_child(sky)
	var mat = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	stars.surface_begin(Mesh.PRIMITIVE_TRIANGLES,mat)
	for i in 1500:
		var p = Vector3(randf_range(-240,240),randf_range(0,130),-200)
		var s = randf_range(0.08,0.36)
		for v in [Vector3.LEFT,Vector3.UP,Vector3.RIGHT]: stars.surface_add_vertex(p+v*s)
	stars.surface_end()
	for row in [[4.2,-0.14,INK],[3.9,-0.09,ICE],[3.73,-0.075,INK],[2.6,-0.06,ICE],[2.51,-0.045,Color('344662')]]:
		part(self,Vector3.UP*row[1],row[0],row[0],0.09,row[2],false,48)
	for i in 12:
		var p = Vector3.RIGHT.rotated(Vector3.UP,i*PI/6)*4.1
		part(self,p,0.13,0.13,0.55,INK)
		part(self,p+Vector3.UP*0.33,0.1,0.1,0.15,ICE,false)

var canyon = Node3D.new()

var passes: Array[Vector2] = []
var cleared = 0

# Signed lateral offsets, from launch through each pass. Mirror and jitter each run.
const COURSES = {
	'Wide crossing': [-7, 8, -9],
	'Switchbacks': [-6, 7, -8, 7],
	'Double sweep': [-11, 1, 12, -7],
	'Chicane': [-8, 6, -5, 7, -6],
	'Rim traverse': [-12, 10, -4, -12],
	'Serpentine': [-10, 2, 12, -7, 5]
}
var course = ''
var gap = 0.0
var burn_rate = 1.0

func build_canyon():
	if generated_level==level: return
	generated_level=level
	for child in canyon.get_children(): child.free()

	passes.clear()
	var choices = COURSES.keys()
	choices.erase(course)
	course = choices[expedition.randi_range(0,choices.size()-1)]
	var layout = COURSES[course]
	var side = 1 if expedition.randf()>0.5 else -1
	gap = 3.6 - minf(level-1,5)*0.16
	route = PackedVector2Array([Vector2(side*layout[0],25)])
	for i in range(1,layout.size()):
		var z = 25.0*(1.0-float(i)/layout.size())+expedition.randf_range(-0.65,0.65)
		var center = side*layout[i]+expedition.randf_range(-0.9,0.9)
		passes.append(Vector2(center,z))
		route.append(Vector2(center,z))
		for sign_x in [-1,1]:
			var beacon = Vector3(center+sign_x*gap,0,z)
			part(canyon,beacon+Vector3.UP*6,0.09,0.09,12,ICE,false)
			for y in [1,6,11]: part(canyon,beacon+Vector3.UP*y,0.25,0.25,0.45,GOLD,false)
	route.append(Vector2.ZERO)
	var length_m = 0.0
	for i in range(1,route.size()):
		length_m += route[i].distance_to(route[i-1])
	# Longer slaloms need more hover time and braking at reversals.
	burn_rate = 40.0/(length_m+passes.size()*4)
	sculpt(expedition)

func check_course(previous: Vector3):
	var p = ship.position
	for foot in [Vector2.ZERO,Vector2(1.1,1.1),Vector2(-1.1,1.1),Vector2(1.1,-1.1),Vector2(-1.1,-1.1)]:
		var ground = elevation(Vector2(p.x,p.z)+foot)
		if ground>0 and p.y<=ground:
			state='RIDGE IMPACT'
			return
	if cleared<passes.size():
		var gate = passes[cleared]
		if previous.z>=gate.y and p.z<gate.y:
			if absf(p.x-gate.x)>gap or p.y>12:
				state='MISSED PASS'
			else: cleared+=1

func reset():
	build_canyon()
	ship.rotation=Vector3.ZERO
	cleared = 0
	ship.position = Vector3(route[0].x,8,25)
	drift = Vector2.ZERO
	vertical = 0
	fuel = 100
	state = 'READY'
	pilot = -1
	burner = -1
	stick = Vector2.ZERO

const VIEWS = ['FOLLOW', 'OVERHEAD', 'CHASE']
const CAMERA_OFFSETS = [Vector3(0,16,10), Vector3(0,22,1), Vector3(0,8,12)]
var view_index = 0
var camera_arm = CAMERA_OFFSETS[0]

func camera_button() -> Rect2:
	return Rect2(screen.x-220,96,196,64)

func cycle_view():
	view_index = (view_index+1)%VIEWS.size()

const PAUSE_BUTTON = Rect2(24,96,156,64)

func toggle_pause():
	if state=='FLIGHT':
		state='PAUSED'
		pilot=-1
		burner=-1
		stick=Vector2.ZERO
	elif state=='PAUSED':
		state='FLIGHT'

func _notification(what):
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT and state=='FLIGHT': toggle_pause()

func reroll():
	generated_level=0
	reset()

func _input(e):
	if state=='READY' and e is InputEventKey and e.pressed and not e.echo and e.keycode==KEY_N:
		reroll()
	if e is InputEventKey and e.pressed and not e.echo and e.keycode==KEY_P:
		toggle_pause()
	if e is InputEventKey and e.pressed and not e.echo and e.keycode==KEY_C:
		cycle_view()
	if e is InputEventKey and e.pressed and not e.echo and e.keycode==KEY_ENTER and state=='LANDED':
		level+=1
		reset()
	if e is InputEventKey and e.pressed and e.keycode==KEY_R: reset()
	if e is InputEventScreenTouch:
		if e.pressed:
			if state=='READY' and PAUSE_BUTTON.has_point(e.position):
				reroll()
				return
			if camera_button().has_point(e.position):
				cycle_view()
				return
			if state=='PAUSED' or (state=='FLIGHT' and PAUSE_BUTTON.has_point(e.position)):
				toggle_pause()
				return
			if state not in ['READY','FLIGHT']:
				if state=='LANDED': level+=1
				reset()
				return
			if e.position.distance_to(left)<130: pilot=e.index
			elif e.position.distance_to(right)<112: burner=e.index
		else:
			if e.index==pilot:
				pilot=-1
				stick=Vector2.ZERO
			if e.index==burner: burner=-1
	if (e is InputEventScreenTouch or e is InputEventScreenDrag) and e.index==pilot:
		stick=((e.position-left)/72).limit_length()

func _physics_process(dt):
	var window_size = get_window().size
	get_window().content_scale_size = Vector2i(760,1100) if window_size.x < window_size.y else Vector2i(1152,720)
	screen=get_viewport().get_visible_rect().size
	left=Vector2(130,screen.y-144)
	right=screen-Vector2(130,144)
	var axis = (stick+Input.get_vector('ui_left','ui_right','ui_up','ui_down')).limit_length()
	var fire = (burner!=-1 or Input.is_key_pressed(KEY_SPACE)) and fuel>0
	if state=='READY' and (fire or pilot!=-1 or axis.length()>0): state='FLIGHT'
	if state=='FLIGHT':
		if fuel<=0: axis=Vector2.ZERO
		fuel=maxf(0,fuel-dt*burn_rate*(10*int(fire)+axis.length()*2))
		drift=drift.move_toward(axis*5,dt*8)
		vertical+=dt*(5*int(fire)-1.62)
		var previous = ship.position
		ship.position+=Vector3(drift.x,vertical,drift.y)*dt
		ship.rotation=Vector3(drift.y*0.06,0,-drift.x*0.06)
		check_course(previous)
		if state!='FLIGHT':
			plume.visible=false
			return
		if ship.position.y<=0:
			ship.position.y=0
			touchdown()
		elif absf(ship.position.x)>18 or ship.position.z>29 or ship.position.z< -15 or ship.position.y>17: state='OUT OF RANGE'
	var p=ship.position
	plume.visible=fire and state=='FLIGHT'
	guide(p)
	plume.scale.y=randf_range(0.85,1.15)
	var blend = 1.0-exp(-8.0*dt)
	camera_arm = camera_arm.lerp(CAMERA_OFFSETS[view_index],blend)
	cam.position = p+camera_arm
	cam.look_at(p+Vector3.FORWARD*4.5,Vector3.UP)
	hud.queue_redraw()

func text(t,x,y,s,c=Color.WHITE):
	hud.draw_string(ThemeDB.fallback_font,Vector2(x-210,y),t,HORIZONTAL_ALIGNMENT_CENTER,420,s,c)

func display():
	var mid=screen.x/2
	var panel=Color('070f25db')
	var offset=Vector2(ship.position.x,ship.position.z)
	for row in [[100,'ALTITUDE','%.1f m'%ship.position.y,false],[260,'VERTICAL','%.1f m/s'%vertical,vertical< -2.5],[screen.x-260,'DRIFT','%.1f m/s'%drift.length(),drift.length()>1.5],[screen.x-100,'FUEL','%d%%'%fuel,fuel<25]]:
		text(row[1],row[0],38,15,ICE)
		text(row[2],row[0],76,29,GOLD if row[3] else Color.WHITE)
	if screen.x>900: text('S E L E N E   /   %02d'%level,mid,49,21)
	for p in [left,right]:
		var col=ICE if p==left else GOLD
		hud.draw_circle(p,98,panel)
		hud.draw_arc(p,98,0,TAU,96,col,3,true)
		hud.draw_arc(p,89,0,TAU,96,Color(col,0.35),1,true)
	for i in 4:
		var d=Vector2.RIGHT.rotated(i*PI/2)
		for side in [-1,1]: hud.draw_line(left+d*78,left+d*67+d.orthogonal()*side*10,ICE,3,true)
	hud.draw_circle(left+stick*56,32,ICE)
	if plume.visible: hud.draw_circle(right,86,GOLD)
	text('↑',right.x,right.y,48,INK if plume.visible else GOLD)
	text('THRUST',right.x,right.y+36,21,INK if plume.visible else GOLD)
	var button = camera_button()
	hud.draw_rect(button,panel)
	hud.draw_rect(button,ICE,false,2)
	text('CAM  /  '+VIEWS[view_index],button.get_center().x,button.get_center().y+7,19,ICE)
	if state in ['FLIGHT','PAUSED']:
		hud.draw_rect(PAUSE_BUTTON,panel)
		hud.draw_rect(PAUSE_BUTTON,ICE,false,2)
		text('PAUSE' if state=='FLIGHT' else 'RESUME',102,135,19,ICE)
	# Stopping distance under full thrust, with a short reaction margin.
	if state=='FLIGHT':
		var warning = ''
		if cleared<passes.size() and ship.position.y>11: warning='DESCEND BELOW 12 m'
		if vertical< -2.5 and ship.position.y<(vertical*vertical-6.25)/6.76-vertical*0.55: warning='THRUST NOW'
		if fuel<=0: warning='FUEL EMPTY'
		if warning:
			hud.draw_rect(Rect2(mid-160,102,320,50),panel)
			text(warning,mid,135,21,GOLD)
	for i in 20:
		hud.draw_rect(Rect2(screen.x-174+i*7.5,83,6,6), (ICE if fuel>25 else GOLD) if i*5<fuel else INK)
	var radar=Vector2(mid,left.y)
	hud.draw_circle(radar,71,panel)
	var target = passes[cleared] if cleared<passes.size() else Vector2.ZERO
	var delta = offset-target
	for point in radar_points:
		var loc = (Vector2(point.x,point.y)-target)*5
		if loc.length()<65: hud.draw_circle(radar+loc,5,Color('a65367') if point.z>=ship.position.y else Color('495376'))
	for r in [13,70]: hud.draw_arc(radar,r,0,TAU,64,ICE,2,true)
	var dot_pos = (delta*5).limit_length(65)
	hud.draw_line(radar+dot_pos,radar+(dot_pos+drift*5).limit_length(69),GOLD,3,true)
	hud.draw_circle(radar+dot_pos,6,GOLD)
	text(('PASS %d/%d   '%[cleared+1,passes.size()] if cleared<passes.size() else 'PAD   ')+'%.1f m'%delta.length(),mid,screen.y-42,18)
	if state=='READY':
		hud.draw_rect(PAUSE_BUTTON,panel)
		hud.draw_rect(PAUSE_BUTTON,ICE,false,2)
		text('NEW MAP',102,135,19,ICE)
	if state!='FLIGHT':
		var detail = {'LANDED':'%d / 1000   •   BEST %d'%[score,best],'CRASH':advice,'RIDGE IMPACT':'Follow the moving lights through the gap','MISSED PASS':'Cross between posts below 12 m','OUT OF RANGE':'Stay near the marked flight path'}.get(state,'')
		if detail:
			hud.draw_rect(Rect2(mid-236,246,472,42),panel)
			text(detail,mid,272,18,GOLD)
		hud.draw_rect(Rect2(mid-236,168,472,78),panel)
		text('%s  •  %d passes'%[course,passes.size()] if state=='READY' else state,mid,200,23,ICE)
		text('Stay below 12 m  •  Land: vertical ≤ 2.5  •  Drift ≤ 1.5' if state=='READY' else ('Tap for next approach' if state=='LANDED' else ('Tap to resume' if state=='PAUSED' else 'Tap to retry')),mid,229,17)

var best = 0
var score = 0
var advice = ''
var trail = []
var dust = CPUParticles3D.new()

func setup_effects():
	var records = ConfigFile.new()
	if records.load('user://records.cfg')==OK:
		best = records.get_value('flight','best',0)
	add_child(dust)
	dust.emitting=false
	dust.amount=72
	dust.lifetime=0.65
	dust.local_coords=false
	dust.direction=Vector3.UP
	dust.spread=85
	dust.initial_velocity_min=2
	dust.initial_velocity_max=5
	dust.gravity=Vector3.DOWN*4
	dust.scale_amount_min=0.03
	dust.scale_amount_max=0.13
	dust.mesh=BoxMesh.new()
	var mat=StandardMaterial3D.new()
	mat.albedo_color=Color('bab6ad')
	dust.material_override=mat
	for i in 10:
		trail.append(part(self,Vector3.ZERO,0.105,0.105,0.08,ICE,false))

func guide(p: Vector3):
	dust.position=Vector3(p.x,0.12,p.z)
	dust.emitting=plume.visible and p.y<3.5
	var goal = passes[cleared] if cleared<passes.size() else Vector2.ZERO
	var start = route[cleared]
	for i in trail.size():
		var point = start.lerp(goal,(i+1)/11.0)
		trail[i].position=Vector3(point.x,0.11,point.y)
		trail[i].visible=point.y<p.z and point.length()>4.3 and state in ['READY','FLIGHT']
		trail[i].scale=Vector3.ONE*(1.1+0.45*cos(Time.get_ticks_msec()*0.006-i*0.8))

func touchdown():
	state='CRASH'
	var miss=ship.position.length()
	if cleared<passes.size() or miss>2.6: advice='Touch down inside the inner ring'
	elif vertical< -2.5: advice='Brake earlier • descent limit 2.5 m/s'
	elif drift.length()>1.5: advice='Release steering before touchdown'
	else:
		state='LANDED'
		score=roundi(400*(1-miss/2.6)+250*(1-absf(vertical)/2.5)+150*(1-drift.length()/1.5)+2*fuel)
		if score>best:
			best=score
			var records=ConfigFile.new()
			records.set_value('flight','best',best)
			records.save('user://records.cfg')
