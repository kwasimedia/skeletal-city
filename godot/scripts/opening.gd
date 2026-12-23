extends RefCounted
## A Morning That Never Was. Times in seconds against the 72.619s master.
## Layout uses native canvas pixels. Skew the cuts, never the illustration.
const SIZE := Vector2(1152,648)
const ICE := Color("#85edff")
const PAPER := Color("#ffe5b4")
const RED := Color("#ff727b")
const INK := Color("#070910")
const LINES := [
	[0.85,5.55,"ward","WARD NINE","In Ward Nine, it hadn't stopped raining in eleven years.",PAPER],
	[6.1,9.1,"late","ZAEDEN","You're gonna be late again, Krall.",PAPER],
	[9.7,11.3,"what","TOBIN","For what?",ICE],
	[12.0,13.5,"work","ZAEDEN","Work.",PAPER],
	[14.65,18.3,"sun","NARRATOR","So where was the sunlight coming from?",PAPER],
	[20.2,22.4,"zaeden","TOBIN","Zaeden...?",ICE],
	[23.6,26.7,"founder1","UNKNOWN SIGNAL","You were happier here, Tobin.",RED],
	[27.4,30.8,"founder2","UNKNOWN SIGNAL","Why do you keep trying to leave?",RED],
	[31.0,33.75,"guard","OSTRANDER-KIEL SECURITY","They'd stood guard together.",PAPER],
	[34.0,35.45,"shout","ZAEDEN","TOBIN!",PAPER],
	[35.55,41.0,"choir","NARRATOR","Three nights ago, the Choirmaster sang. The lower wards never woke.",PAPER],
	[42.6,44.2,"wake","UNKNOWN SIGNAL","Wake up.",RED],
	[47.4,49.6,"hell","TOBIN","What the hell...?",ICE],
	[52.05,55.15,"coffee","NARRATOR","He could still taste the coffee.",PAPER],
	[55.6,58.1,"dead","TOBIN","Zaeden's dead.",ICE],
	[58.35,62.85,"tower","THE SPIRE  /  OSTRANDER-KIEL HQ","The last time he walked through that gate, he wore a badge.",PAPER],
	[63.0,65.9,"call","SEREYA  /  COMMS","Mr. Krall. Are you there?",PAPER],
	[67.0,69.7,"here","TOBIN","Yeah. I'm here.",ICE],
]
const FOLEY := [[40.9,"heart"],[43.8,"rain"]]
# Start each soft page stroke just ahead of the visible cut.
const CUTS := [1.95,5.6,8.9,11.65,15.4,16.65,19.02,23.0,25.4,27.15,
	31.0,32.45,35.2,37.2,44.0,44.48,46.95,50.4,51.6,54.0,57.15,60.0]
var art := {}
var font := ThemeDB.fallback_font

func cues(audio: GameAudio, previous: float, t: float) -> void:
	var duck := 0.0
	for line in LINES:
		var start: float = line[0]
		var end: float = line[1]
		if previous < start and t >= start: audio.sfx("open_" + line[2])
		var level := 12.0 if start >= 19 and start < 42 else 7.0
		duck = maxf(duck, level * smoothstep(start-0.32,start,t) * (1-smoothstep(end,end+0.55,t)))
	for fx in FOLEY:
		if previous < fx[0] and t >= fx[0]: audio.sfx("open_" + fx[1])
	for i in CUTS.size():
		var cue: float = CUTS[i] - 0.055
		if previous < cue and t >= cue: audio.sfx("open_page%d" % (i % 3))
	audio._music.volume_db = -6.0 - duck - 48.0*smoothstep(70.6,72.6,t)

func _image(id: String) -> Texture2D:
	if not art.has(id): art[id] = load("res://assets/opening/" + id + ".jpg")
	return art[id]

func _panel(c: CanvasItem, id: String, left: float, right: float, slant: float, age: float,
		zoom := 1.0, focus := 0.35, tint := Color.WHITE) -> void:
	if age < 0: return
	var tex := _image(id)
	var offset := (1.0-smoothstep(0,0.26,age))*36.0
	var l := left + offset
	var r := right + offset
	var a := slant if left > 0 else 0.0
	var b := slant if right < SIZE.x else 0.0
	var pts := PackedVector2Array([Vector2(l+a,0),Vector2(r+b,0),Vector2(r-b,648),Vector2(l-a,648)])
	var bounds := Rect2(l-absf(a),0,r-l+absf(a)+absf(b),648)
	var scale := maxf(bounds.size.x/tex.get_width(),648.0/tex.get_height())
	var shown := tex.get_size()*scale*(zoom+0.009*minf(age,10))
	var origin := bounds.position + (bounds.size-shown)*Vector2(0.5,focus)
	var uv := PackedVector2Array()
	for pt in pts: uv.append((pt-origin)/shown)
	tint.a *= smoothstep(0,0.2,age)
	c.draw_polygon(pts,PackedColorArray([tint]),uv,tex)

# A dim full-page crop underneath the inking panels keeps the page alive
# while the next beat is still hidden.
func _page(c: CanvasItem, t: float, ids: Array, starts: Array, slant := 27.0) -> void:
	_panel(c,ids[0],0,1152,0,t-starts[0],1.08,0.32,Color(0.26,0.25,0.31))
	for i in 3:
		var x := i*384.0
		var age: float = t-starts[i]
		if age < 0: continue
		if i > 0:
			c.draw_line(Vector2(x+slant,0),Vector2(x-slant,648),INK,15,true)
		_panel(c,ids[i],x+(6 if i else 0),x+384-(6 if i<2 else 0),slant,age)

func _caption(c: CanvasItem, speaker: String, words: String, color: Color, pos: Vector2) -> void:
	var w := ceilf(font.get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,24).x)+42
	var tag := ceilf(font.get_string_size(speaker,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x)+26
	c.draw_rect(Rect2(pos+Vector2(5,5),Vector2(w,52)),Color(0,0,0,0.7))
	c.draw_rect(Rect2(pos,Vector2(w,52)),INK)
	c.draw_rect(Rect2(pos,Vector2(4,52)),color)
	c.draw_rect(Rect2(pos-Vector2(0,26),Vector2(tag,26)),color)
	c.draw_string(font,pos+Vector2(12,-7),speaker,HORIZONTAL_ALIGNMENT_LEFT,-1,15,INK)
	c.draw_string(font,pos+Vector2(20,34),words,HORIZONTAL_ALIGNMENT_LEFT,-1,24,Color.WHITE)

func _rain(c: CanvasItem, t: float) -> void:
	for i in 160:
		var y := fposmod(i*251.7+t*(430+i%7*65),714)-40
		var p := Vector2(fposmod(i*171.23-y*0.18,1160),y)
		c.draw_line(p,p+Vector2(-0.18,1)*(9+i%5*6),Color(0.7,0.85,1,0.09+i%3*0.04),1,true)

func draw(ctx: Ctx, t: float, skip: float, pad: bool) -> void:
	var c := ctx.ci
	c.draw_set_transform_matrix(Transform2D.IDENTITY)
	c.draw_rect(Rect2(Vector2.ZERO,SIZE),INK)
	if t < 5.6:
		_panel(c,"memory0",0,1152,0,t,1.0,0.51,Color(0.45,0.38,0.4))
		_panel(c,"memory0",68,462,29,t+0.1)
		_panel(c,"diner",475,1090,29,t-1.95,1.0,0.28)
	elif t < 15.4:
		_page(c,t,["memory1","memory2","memory0"],[5.3,8.9,11.65])
		if t > 13.25: _caption(c,"DINER  /  LOCAL TIME","03:12",PAPER,Vector2(887,119))
	elif t < 23:
		_page(c,t,["wrong0","wrong1","wrong2"],[15.1,16.65,19.02],-24)
	elif t < 31:
		_page(c,t,["signal0","signal1","signal2"],[22.7,25.4,27.15])
	elif t < 37.2:
		_page(c,t,["fire0","fire1","fire2"],[30.7,32.45,35.2],-32)
		for i in 56:
			var ember := Vector2(fposmod(i*215.7+t*32,1152),fposmod(i*82.5-t*(54+i%9*12),648))
			c.draw_line(ember,ember+Vector2(2,-5),Color(1,0.52,0.18,0.68),1.4,true)
	elif t < 41.0:
		_panel(c,"pods",0,1152,0,t-36.9,1.05)
		c.draw_rect(Rect2(Vector2.ZERO,SIZE),Color(0,0,0,smoothstep(40.15,41,t)))
	elif t < 44:
		c.draw_rect(Rect2(Vector2.ZERO,SIZE),Color.BLACK)
	elif t < 50.4:
		_page(c,t,["alley0","awake","alley1"],[43.7,44.48,46.95])
	elif t < 60:
		_page(c,t,["alley1","alley2","spire"],[50.1,51.6,57.15],-24)
		if t < 54.1: _caption(c,"NEURAL LINK RESTORED  /  03:12","Memory integrity unknown.",ICE,Vector2(54,94))
		if t >= 54 and t < 55.25:
			_panel(c,"memory0",0,378,-24,t-54,1.0,0.4,Color(1,1,1,1-smoothstep(54.82,55.25,t)))
	else:
		_panel(c,"gate",0,1152,0,t-59.7,1.0,0.12)
	if t >= 44: _rain(c,t)
	for cut in [19.0,23.0,31.0,37.2,54.0]:
		if absf(t-cut) < 0.115:
			for i in 12:
				var y := fposmod(i*79+floorf(t*30)*43,648)
				c.draw_rect(Rect2(0,y,1152,2+i%4*3),Color(0.2,0.87,1,0.16))
	for line in LINES:
		if t >= line[0] and t < line[1]:
			_caption(c,line[3],line[4],line[5],Vector2(48,540))
	if t < 0.95 or t > 71:
		c.draw_rect(Rect2(Vector2.ZERO,SIZE),Color(0,0,0,1-smoothstep(0,0.95,t)+smoothstep(71,72.55,t)))
	if (t > 1 and t < 71) or skip > 0:
		c.draw_rect(Rect2(979,591,149,32),Color(0.02,0.03,0.06,0.8))
		c.draw_string(font,Vector2(979,613),"HOLD %s TO SKIP" % ("START" if pad else "ESC"),HORIZONTAL_ALIGNMENT_CENTER,149,14,Color.WHITE)
		if skip > 0: c.draw_rect(Rect2(979,622,149*skip,3),ICE)
