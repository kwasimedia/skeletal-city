class_name Items
## Item / equipment database and character stat helpers (port of items.js).

## Story items Tobin carries (shown under KEY ITEMS): [flag, name, note].
const KEY_ITEMS := [["got_guard_id", "OLD GUARD ID", "Tobin's old Ward Nine ID. Zaeden's squad photo on the back."], ["got_override_badge", "OVERRIDE BADGE", "Charlez's executive badge. Opens the private core lift."]]

const ITEMS := {
	"whip_mk1": {"name": "Mono-Whip Mk.I", "slot": "weapon", "atk": 6, "len": 46, "col": "#38f4ff", "desc": "Standard-issue monofilament chain."},
	"whip_mk2": {"name": "Mono-Whip Mk.II", "slot": "weapon", "atk": 9, "len": 60, "col": "#9ff8ff", "desc": "Extended filament. Longer reach."},
	"arc_chain": {"name": "Arc Chain", "slot": "weapon", "atk": 15, "len": 54, "col": "#ffa040", "desc": "Charged links. Heavy damage."},
	"coat_contractor": {"name": "Contractor Rig", "slot": "armor", "def": 3, "desc": "Segmented steel plates over a flight suit."},
	"coat_plated": {"name": "Plated Duster", "slot": "armor", "def": 7, "desc": "Coat lined with trooper plates."},
	"vestment": {"name": "Choir Vestment", "slot": "armor", "def": 5, "mp": 20, "desc": "Woven conductor thread. +20 MP."},
	"signet": {"name": "Toll Signet", "slot": "acc", "atk": 3, "def": 2, "desc": "Ostrander-Kiel executive ring."},
	"archivist_band": {"name": "Archivist's Band", "slot": "acc", "atk": 5, "def": 4, "mp": 10, "desc": "Bronze records-clearance band. +10 MP."},
	"lumen": {"name": "Lumen Lens", "slot": "acc", "def": 1, "light": 1, "desc": "Ocular implant. See in the dark."},
	"coolant": {"name": "Coolant Charm", "slot": "acc", "swim": 1, "night_vision": 1, "desc": "No water slowdown. Clears all darkness."},
	"dividend_band": {"name": "Dividend Band", "slot": "acc", "atk": 2, "def": 3, "cell_bonus": 2, "desc": "+2 cells from every cell pickup."},
	"clutch": {"name": "Foreman's Clutch", "slot": "acc", "atk": 5, "def": 2, "crit": 0.2, "desc": "+20% whip critical chance."},
	"index_seal": {"name":"Index Seal","slot":"acc","atk":6,"def":6,"parry_mp":6,"desc":"Perfect parries restore 6 MP."},
	"audit_pin": {"name":"Auditor's Pin","slot":"acc","atk":7,"def":6,"credit_bonus":.5,"desc":"+50% credits from defeated enemies."},
	"triad": {"name":"Triad Link","slot":"acc","atk":10,"def":8,"parry_mp":3,"chain":.35,"desc":"Parry: +3 MP. Whip arcs for 35% damage."},
	"phase_cuff": {"name":"Phase Cuff","slot":"acc","atk":11,"def":10,"dash_discount":2,"desc":"Dash costs 2 MP instead of 4."},
	"vale_step": {"name":"Vale's Step","slot":"acc","atk":13,"def":11,"dash_discount":2,"parry_mp":4,"desc":"Dash costs 2 MP. Parry restores 4 MP."},
	# per-floor gear (one step up each floor so Tobin keeps pace with the scaled enemies)
	"coat_hazard": {"name": "Intake Hazard Jacket", "slot": "armor", "def": 9, "hp": 20, "desc": "Onboarding safety shell. +20 max HP."},
	"live_lash": {"name": "Live-Wire Lash", "slot": "weapon", "atk": 21, "len": 62, "col": "#7fe8ff", "chain": 0.5, "desc": "Charged cable. Hits arc to a second enemy."},
	"coat_hood": {"name": "Night Market Hood", "slot": "armor", "def": 12, "hp": 30, "desc": "Ward Nine courier jacket. +30 max HP."},
	"coat_archive": {"name": "Archivist's Greatcoat", "slot": "armor", "def": 15, "hp": 35, "mp": 30, "desc": "Records-clearance wool. +35 max HP, +30 MP."},
	"exec_wire": {"name": "Executive Monowire", "slot": "weapon", "atk": 30, "len": 70, "col": "#ffd060", "crit": 0.18, "desc": "Gold filament. Longest reach. Critical hits."},
	"coat_ward9": {"name": "Ward Nine Guard Jacket", "slot": "armor", "def": 19, "hp": 50, "desc": "Your own jacket, taken back. +50 max HP."},
	"board_ring": {"name": "Board Seal Ring", "slot": "acc", "atk": 8, "def": 7, "bossdmg": 0.3, "desc": "The Chair's seal. +30% damage to bosses."},
	"hypo": {"name": "Med-Hypo", "use": "hp", "amt": 40, "desc": "Restores 40 HP."},
	"tonic": {"name": "Neural Tonic", "use": "mp", "amt": 30, "desc": "Restores 30 MP."},
	"recall": {"name":"Reclamation Pass","use":"recall","desc":"One way to the workshop."},
	"relay_loop": {"name":"Relay Loop","slot":"acc","atk":5,"def":5,"cell_bonus":1,"parry_mp":2,"desc":"+5 ATK/DEF. Cells +1. Parry: +2 MP."},
	"slip_ring": {"name":"Slip Ring","slot":"acc","atk":6,"def":4,"dash_discount":1,"desc":"+6 ATK, +4 DEF. Dash costs 3 MP."},
	"glass_core": {"name":"Glass Core","slot":"acc","atk":10,"def":-3,"crit":.10,"desc":"+10 ATK, -3 DEF. +10% critical chance."},
	"trauma_kit": {"name":"Trauma Kit","use":"hp","amt":100,"desc":"Restores 100 HP."},
	"deep_charge": {"name":"Deep Charge","use":"mp","amt":80,"desc":"Restores 80 MP."},
}
const SUBWEAPONS := {
	"dagger": {"name": "Arc-Dagger", "cost": 1, "col": "#38f4ff", "desc": "Thrown straight and fast. Cheap."},
	"grenade": {"name": "EMP Grenade", "cost": 3, "col": "#9cff6a", "desc": "Lobbed pulse blast. Stuns machines."},
	"disc": {"name": "Razor Disc", "cost": 2, "col": "#ff3fd8", "desc": "Saw disc that cuts through and comes back."},
	"flask": {"name": "Coolant Flask", "cost": 2, "col": "#9fe0ff", "desc": "Shatters into a freezing pool. Slows what it chills."},
	"chakram": {"name": "Keycard Chakram", "cost": 2, "col": "#3ff0e0", "desc": "Hex keycard. Curves out and back, hits twice."},
	"rivet": {"name": "Rivet Driver", "cost": 3, "col": "#ff8a3a", "desc": "Heavy hot rivet in a high arc. Hits fliers, sparks on landing."},
	"drones": {"name": "Guard Drones", "cost": 4, "col": "#4fd8ff", "desc": "Three drones circle you and zap what comes close."},
	"stasis": {"name": "Stasis Stamp", "cost": 6, "col": "#5aa8ff", "desc": "Hex seal. Freezes every enemy on screen."},
}

static func xp_for_level(l: int) -> int:
	return int(floor(28.0 * pow(l, 1.55)))

static func new_stats() -> Dictionary:
	return {
		"lvl": 1, "xp": 0, "hp": 80, "baseHp": 80, "mp": 30, "baseMp": 30, "str": 5, "con": 2,
		"equip": {"weapon": "whip_mk1", "armor": "coat_contractor", "acc": null},
		"inv": {"whip_mk1": 1, "coat_contractor": 1, "hypo": 2},
		"cells": 5, "credits": 0, "temper": 0, "buyback": {}, "sub": null, "subs": [], "dash": false, "djump": false,
	}

static func item(k) -> Dictionary:
	if k == null or not ITEMS.has(k):
		return {}
	return ITEMS[k]

static func max_hp(s: Dictionary) -> int: return int(s.baseHp) + int(item(s.equip.armor).get("hp", 0))

## Sum of a special gear property (chain, crit, bossdmg) over everything equipped.
static func gear(s: Dictionary, prop: String) -> float:
	var v := 0.0
	for k in ["weapon", "armor", "acc"]:
		v += float(item(s.equip[k]).get(prop, 0.0))
	return v
static func max_mp(s: Dictionary) -> int: return int(s.baseMp) + int(gear(s, "mp"))

static func atk(s: Dictionary) -> int:
	var v := int(s.str) + int(s.get("temper",0))
	for k in ["weapon", "armor", "acc"]:
		v += int(item(s.equip[k]).get("atk", 0))
	return v

static func def(s: Dictionary) -> int:
	var v := int(s.con)
	for k in ["weapon", "armor", "acc"]:
		v += int(item(s.equip[k]).get("def", 0))
	return v

static func whip_len(s: Dictionary) -> float: return float(item(s.equip.weapon).get("len", 40))
static func whip_col(s: Dictionary) -> Color: return C.col(item(s.equip.weapon).get("col", "#38f4ff"))
static func has_acc(s: Dictionary, prop: String) -> bool: return item(s.equip.acc).has(prop)
