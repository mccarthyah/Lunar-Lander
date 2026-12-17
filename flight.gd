extends Node3D

const ICE = Color('60fff0')
const GOLD = Color('ffad47')
const INK = Color('101830')
var ship = Node3D.new()
var cam = Camera3D.new()
var hud = Node2D.new()
var plume: MeshInstance3D
var marker: MeshInstance3D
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
	var fill = DirectionalLight3D.new()
	add_child(fill)
	fill.rotation_degrees = Vector3(-60,125,0)
	fill.light_color = Color('adbfff')
	fill.light_energy = 0.72
	landscape()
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
	marker = part(self,Vector3.ZERO,1,1,0.02,INK,false,32)
	reset()

func landscape():
	seed(48)
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var last = []
	for z in range(-95,42,2):
		var line = []
		for x in range(-110,111,2):
			var r = Vector2(x,z).length()
			var y = -0.18 + randf_range(-0.16,0.12)
			if r>23: y += randf()*minf(12,(r-23)*0.32)
			line.append(Vector3(x+randf(),y,z+randf()))
			var i = line.size()-1
			if last and i:
				for j in [last[i-1],last[i],line[i],line[i],line[i-1],last[i-1]]: st.add_vertex(j)
		last = line
	st.generate_normals()
	var ground = MeshInstance3D.new()
	ground.mesh = st.commit()
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color('797ea4')
	ground.material_override = mat
	add_child(ground)
	var stars = ImmediateMesh.new()
	var sky = MeshInstance3D.new()
	sky.mesh = stars
	add_child(sky)
	mat = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	stars.surface_begin(Mesh.PRIMITIVE_TRIANGLES,mat)
	for i in 1500:
		var p = Vector3(randf_range(-240,240),randf_range(0,130),-200)
		var s = randf_range(0.08,0.36)
		for v in [Vector3.LEFT,Vector3.UP,Vector3.RIGHT]: stars.surface_add_vertex(p+v*s)
	stars.surface_end()
	for i in 110:
		var p = Vector3(randf_range(-22,22),-0.2,randf_range(-21,15))
		if p.length()>5:
			var s = randf_range(0.12,0.72)
			part(self,p,s,s*0.42,s*1.1,Color('555c81'),true,5).rotation.z = randf_range(-0.45,0.45)
	for row in [[4.2,-0.14,INK],[3.9,-0.09,ICE],[3.73,-0.075,INK],[2.6,-0.06,ICE],[2.51,-0.045,Color('344662')]]:
		part(self,Vector3.UP*row[1],row[0],row[0],0.09,row[2],false,48)
	for i in 12:
		var p = Vector3.RIGHT.rotated(Vector3.UP,i*PI/6)*4.1
		part(self,p,0.13,0.13,0.55,INK)
		part(self,p+Vector3.UP*0.33,0.1,0.1,0.15,ICE,false)

var canyon = Node3D.new()
var peaks: Array[Vector4] = [] # x, z, base radius, height
var passes: Array[Vector2] = []
var cleared = 0

func build_canyon():
	for child in canyon.get_children(): child.free()
	peaks.clear()
	passes.clear()
	cleared = 0
	var side = 1 if level%2 else -1
	var gap = 4.8 - minf(level-1,4)*0.3
	for z in [17,8]:
		var center = side*(3.0+minf(level-1,4)*0.45)
		passes.append(Vector2(center,z))
		for sign_x in [-1,1]:
			for i in 5:
				var x = center+sign_x*(gap+3+i*4.3)
				var h = 10+((i*7+z+level)%6)
				peaks.append(Vector4(x,z,3,h))
				for band in 4:
					var tint = ['424467','63658b','505578','9296b5'][band]
					part(canyon,Vector3(x,h*(band+0.5)/4,z),3-band*0.35,2.65-band*0.35,h/4.0,Color(tint),true,7)
			var beacon = Vector3(center+sign_x*gap,0,z)
			part(canyon,beacon+Vector3.UP*6,0.09,0.09,12,ICE,false)
			for y in [1,6,11]: part(canyon,beacon+Vector3.UP*y,0.25,0.25,0.45,GOLD,false)
		side *= -1

func check_course(previous: Vector3):
	var p = ship.position
	for peak in peaks:
		var radius = peak.z-1.4*maxf(p.y,0)/peak.w
		if p.y<=peak.w and Vector2(p.x-peak.x,p.z-peak.y).length()<radius+1.45:
			state='RIDGE IMPACT'
			return
	if cleared<passes.size():
		var gate = passes[cleared]
		if previous.z>=gate.y and p.z<gate.y:
			if absf(p.x-gate.x)>4.8-minf(level-1,4)*0.3 or p.y>12:
				state='MISSED PASS'
			else: cleared+=1

func reset():
	build_canyon()
	ship.rotation=Vector3.ZERO
	ship.position = Vector3(-4 if level%2 else 4,8,25)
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

func _input(e):
	if e is InputEventKey and e.pressed and not e.echo and e.keycode==KEY_C:
		cycle_view()
	if e is InputEventKey and e.pressed and e.keycode==KEY_R: reset()
	if e is InputEventScreenTouch:
		if e.pressed:
			if camera_button().has_point(e.position):
				cycle_view()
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
		fuel=maxf(0,fuel-dt*(10*int(fire)+axis.length()*2))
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
			state='LANDED' if cleared==passes.size() and ship.position.length()<=2.6 and vertical>=-2.5 and drift.length()<=1.5 else 'CRASH'
		elif absf(ship.position.x)>18 or ship.position.z>29 or ship.position.z< -15 or ship.position.y>17: state='OUT OF RANGE'
	var p=ship.position
	marker.position=Vector3(p.x,0.025,p.z)
	plume.visible=fire and state=='FLIGHT'
	plume.scale.y=randf_range(0.85,1.15)
	for rock in canyon.get_children():
		rock.visible = rock.position.z < p.z+3.5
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
	var radar=Vector2(mid,left.y)
	hud.draw_circle(radar,71,panel)
	var target = passes[cleared] if cleared<passes.size() else Vector2.ZERO
	var delta = offset-target
	for peak in peaks:
		var loc = (Vector2(peak.x,peak.y)-target)*5
		if loc.length()<70: hud.draw_circle(radar+loc,14,Color('a65367'))
	for r in [13,70]: hud.draw_arc(radar,r,0,TAU,64,ICE,2,true)
	hud.draw_circle(radar+(delta*5).limit_length(65),6,GOLD)
	text(('PASS %d   '%(cleared+1) if cleared<2 else 'PAD   ')+'%.1f m'%delta.length(),mid,screen.y-42,18)
	if state!='FLIGHT':
		hud.draw_rect(Rect2(mid-236,168,472,78),panel)
		text('Fly between both pairs of cyan posts' if state=='READY' else state,mid,200,23,ICE)
		text('Stay below 12 m  •  Land: vertical ≤ 2.5  •  Drift ≤ 1.5' if state=='READY' else ('Tap for next approach' if state=='LANDED' else 'Tap to retry'),mid,229,17)
