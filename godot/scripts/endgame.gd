## Discovery credit follows permanent campaign flags, never current inventory,
## currency, temporary Sim observations, ending choices or Crucible results.
const DISCOVERIES := {
	1: ["secret_cat","got_coil","got_mk2","got_guard_id","got_arcchain","got_lumen","got_sub_flask",
		"dispatch_unit_down","lore_relay_dispatch","relay_neural_coil","array_vital_coil","lore_array_crown"],
	2: ["got_sub_chakram","got_sub_rivet","got_f2_signet","lore_black_ledger","got_dividend_band",
		"lore_zero","got_zero_coil","lore_conveyor","foreman_down","got_clutch"],
	4: ["got_f4_secret_hp","lore_f4_unfiled","got_f4_relic","got_sub_stasis","got_sub_drones",
		"redactor_down","lore_redacted","got_index_seal","lore_f4_zfile"],
	5: ["got_coat_ward9","got_exec_wire","lore_clearing","auditor_down","got_audit_pin","lore_ostranders","got_garden_coil"],
	6: ["lore_unlisted","got_exhibit_coil","lore_return_line","convergence_down","lore_three","got_triad","ward_reply"],
	7: ["lore_vale","got_phase_cuff","vale_down","got_vale_step","lore_last_lesson","lore_zaeden_carrier"],
}

static func progress(flags: Dictionary) -> Dictionary:
	var total := 0
	var found := 0
	var rows := []
	for floor_id in DISCOVERIES:
		var keys: Array = DISCOVERIES[floor_id]
		var count := 0
		for key in keys:
			if flags.get(key,false): count += 1
		rows.append("F%d %d/%d" % [floor_id,count,keys.size()])
		total += keys.size()
		found += count
	return {"found":found,"total":total,"percent":floori(100.0*found/total),"rows":rows}

static func unlock_path() -> String:
	return SaveData.dir + "/crucible.clear"

static func unlocked() -> bool:
	if FileAccess.file_exists(unlock_path()): return true
	for i in range(1,SaveData.SLOTS+1):
		var data = SaveData.read(i)
		if data != null and data.get("flags",{}).get("f7_done",false): return true
	return false

static func unlock() -> bool:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SaveData.dir))
	var file := FileAccess.open(unlock_path(),FileAccess.WRITE)
	if file == null: return false
	file.store_line("Campaign cleared")
	file.close()
	return true

const RESCUE := [
	"@TOBIN: Norcana. Put me through to the return address.",
	"@NORCANA: The simulation is closing. I can move one mind out before it goes dark.",
	"@TOBIN: Zae? You get to choose this time.",
	"Two taps. A pause. Then a voice, clear of the loop.",
	"@ZAEDEN: Get me out of this booth, Krall.",
	"@NORCANA: Transfer complete. Zaeden Neal is off the company network. He's free.",
	"@ZAEDEN: Can you turn the camera around?",
	"@TOBIN: What do you want to see?",
	"@ZAEDEN: The sun. I want to see what we were all squinting at."
]

# Arena, activation script, starting X, facing, weapon, armor.
const ROUNDS := [
	["shrine","shrine_boss",562,1,"whip_mk1","coat_contractor"],
	["f2_podbay","warden",448,-1,"whip_mk2","coat_plated"],
	["f4_coldvault","custodian",328,1,"arc_chain","coat_hood"],
	["f5_boardroom","charlez",210,1,"live_lash","coat_archive"],
	["f6_nursery","caretaker",82,1,"exec_wire","coat_ward9"],
	["f7_arbiter","arbiter",116,1,"exec_wire","coat_ward9"],
	["f7_roof","sereya",178,1,"exec_wire","coat_ward9"],
]

static func start_round(g, index: int) -> void:
	var row: Array = ROUNDS[index]
	var health := 1.0
	var energy := 1.0
	if index > 0:
		health = minf(1.0,float(g.stats.hp)/Items.max_hp(g.stats)+0.20)
		energy = minf(1.0,float(g.stats.mp)/Items.max_mp(g.stats)+0.30)
	else:
		g.play_time = 0.0
		g.visited = {}
		g.seen = {}
	g.rush_round = index
	g.flags = {"f2_banner":true}
	var s := Items.new_stats()
	var levels := 2 * (int(Room.get_def(row[0]).get("floor",1))-1)
	s.lvl += levels
	s.baseHp += 8*levels
	s.baseMp += 4*levels
	s.str += levels
	s.con += levels
	s.equip.weapon = row[4]
	s.equip.armor = row[5]
	s.inv = {row[4]:1,row[5]:1}
	s.hp = ceili(health*Items.max_hp(s))
	s.mp = ceili(energy*Items.max_mp(s))
	s.subs = ["dagger"]
	s.sub = "dagger"
	s.cells = 10
	for skill in ["dash","djump","slide","grapple","magboots","phase","updraft"]:
		s[skill] = true
	g.stats = s
	g.seq = null
	g.dialog = null
	g.transition = null
	g.cutscene = false
	g.hitstop = 0
	g.dawn_t = 0
	g.victory_t = 0
	g.music_t = 0
	g.player = Player.new(g)
	g.load_room(row[0],row[2],176,row[3])
	# Start the actual arena directly. No story triggers, lifts or pickups.
	g.ents = g.ents.filter(func(e): return not (e is Ents.Trigger or e.is_pickup or e is Ents.Doorway))
	g.state = "play"
	g.run_script(row[1],null)
	g.grace = 0
	if g.boss == null:
		push_error("Missing Crucible encounter: "+str(row[0]))
		g.to_title()

static func draw_panel(ctx: Ctx, g) -> void:
	var title := "THE CRUCIBLE"
	var detail := "7 DUELS / ONE LIFE / FIXED GEAR"
	var hint := "BETWEEN DUELS: +20% HP / +30% MP"
	var cmd := "CONFIRM: BEGIN     BACK: TITLE"
	match g.state:
		"rush_pause":
			title = "DUEL %d / %d" % [g.rush_round+1,ROUNDS.size()]
			detail = g.boss.name
			hint = "QUITTING ENDS THIS RUN"
			cmd = "CONFIRM: RESUME     BACK: TITLE"
		"rush_clear","rush_failed":
			var won: bool = g.state == "rush_clear"
			title = "CRUCIBLE CLEARED" if won else "SIGNAL LOST"
			detail = "%d / %d DUELS CLEARED" % [ROUNDS.size() if won else g.rush_round,ROUNDS.size()]
			hint = "TIME %02d:%02d" % [int(g.play_time)/60,int(g.play_time)%60]
			cmd = "CONFIRM: RETRY     BACK: TITLE"
	UI.gothic_frame(ctx,42,55,300,108,C.sodium)
	var previous := ctx.text_bounds
	ctx.text_bounds = Rect2(50,63,284,92)
	ctx.text(title,192,71,C.sodium,2,"center")
	ctx.text(detail,192,96,Color.WHITE,1,"center")
	ctx.text(hint,192,112,C.cyan,1,"center")
	ctx.text(cmd,192,141,"#b0a6d0",1,"center")
	ctx.text_bounds = previous
