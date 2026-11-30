extends SceneTree

# Hand-pixelled sprites for the parts too small for gen_sprite.py (under ~16 px on the short side,
# see README.md). Each grid is the part at 1 px = 1 cell, facing +x; `.` is transparent, so the art keeps
# its own shape. No outline is drawn here: the battle and the garage draw one pixel of navy outside the
# shape (ChTextures.ringed), and the body still collides as the full def.size box (ChTextures.solid).
# Writes res://textures/sprites/<id>.png.
#   godot --headless --path . -s res://tools/sprites/hand_sprites.gd [-- id ...]

const OUT := "res://textures/sprites/"

const PAL := {"k": "1a1c2c", "h": "c2d3dc", "m": "94b0c2", "d": "566c86", "s": "333c57", "W": "f4f4f4", "y": "ffcd75", "O": "ef7d57", "r": "b13e53", "R": "6d2433", "G": "f7e26b", "g": "e09f3e", "b": "9e5a2b", "C": "73eff7", "L": "41a6f6", "B": "3b5dc9", "D": "29366f", "a": "a7f070", "A": "38b764", "e": "257179", "E": "fff04d", "P": "c678dd", "p": "7d3c98", "v": "4a235a", "t": "d9a066", "T": "8f563b", "u": "523322", "x": "262b44"}

const SPRITES := {
	&"strut": [{"k": "1a1c2c", "h": "c2d3dc", "m": "94b0c2", "d": "566c86"}, [
		"...",
		"h.d",
		"hmd",
		"hmd",
		"hmd",
		"hmd",
		"h.d",
		"..."]],
	&"cutter_rocket": [{"k": "1a1c2c", "f": "333c57", "n": "566c86", "L": "e65a5a", "r": "b13e53", "d": "6d2433", "W": "f4f4f4", "g": "94b0c2"}, [
		".fLLLLW.",
		"nrrrrrWW",
		".fddddg."]],
	&"corsair_harpoon": [{"k": "1a1c2c", "L": "41a6f6", "B": "3b5dc9", "d": "29366f", "g": "333c57", "s": "94b0c2", "W": "f4f4f4"}, [
		".LLLLLLsW.",
		"gBBBBBBsWW",
		".ddddddss."]],
	&"cutter_chainsaw": [{"k": "1a1c2c", "O": "ef7d57", "y": "ffcd75", "r": "b13e53", "d": "333c57", "h": "c2d3dc", "m": "94b0c2", "x": "1a1c2c"}, [
		".hh.yOOOOy.h.h.h.h.h.h.h.h.h.h.h.h",
		"hrryyOOOOrdhhhhhhhhhhhhhhhhhhhhhhh",
		"drrrrOOOOrdmmmmmmmmmmmmmmmmmmmmmm.",
		".dd.rOOOOd.m.m.m.m.m.m.m.m.m.m.m.m"]],
	&"flamethrower": [{"k": "1a1c2c", "y": "ffcd75", "O": "ef7d57", "r": "b13e53", "h": "94b0c2", "d": "333c57", "f": "ffcd75"}, [
		".yO.....",
		"yOOrhhhf",
		"OOrrddd.",
		".rr....."]],
	&"absolute_zero": [PAL, [
		"..CC..",
		".CWWC.",
		"CWLLWC",
		"CLLWWC",
		".CBBC.",
		"..DD.."]],
	&"acid_cannon": [PAL, [
		".aAh..a.",
		"aAAhhhWa",
		"AAedmmma",
		".eed..e."]],
	&"acid_dripper": [PAL, [
		"hhmm",
		"aWAa",
		"AAee",
		".aA."]],
	&"acid_gas_vent": [PAL, [
		".hhma.",
		"hAAmWa",
		"mAAdaA",
		".mmde."]],
	&"acid_squirter": [PAL, [
		".aA...",
		"aWAhha",
		"AAedda",
		".ee..."]],
	&"adrenaline_injector": [PAL, [
		".rr.",
		"hyOW",
		"mrdd",
		".RR."]],
	&"aegis_mirror": [PAL, [
		".hhmm.",
		"hWWCmm",
		"hWCLmd",
		"hCLLmd",
		"mLLBdd",
		"mLBBdd",
		".mBdd.",
		"..dd.."]],
	&"antifreeze_coat": [PAL, [
		".yOOm.",
		"yCLCOd",
		"OCWWOr",
		"OCLLOr",
		"rCBBdr",
		".rddR."]],
	&"ball_lightning": [PAL, [
		".EW.",
		"EWWC",
		"CWEC",
		".CE."]],
	&"battery_dropper": [PAL, [
		"hhmmdd",
		"hEEymd",
		"hEWydd",
		"mEEydd",
		".h..d.",
		".m..s."]],
	&"bayonet": [PAL, [
		"hh....h.",
		"mmhhhhWW",
		"ddmmmm.."]],
	&"bellows": [PAL, [
		"tTT...",
		"tOOTyh",
		"TuuTrd",
		"Tuu..."]],
	&"bench_warmer": [PAL, [
		"yOOOOy",
		"OrrrrO",
		"t....T",
		"T....u"]],
	&"berserker_chip": [PAL, [
		"g..g",
		"yOOr",
		"OrWR",
		"g..g"]],
	&"blast_amplifier": [PAL, [
		"..hhyO",
		"hhmmOr",
		"mmddrd",
		"..ddRR"]],
	&"blast_shield": [PAL, [
		".hhhhhhmm.",
		"hhmmggmmdd",
		"mmddbbdddd",
		".ddddssss."]],
	&"blood_cell": [PAL, [
		".hhmm.",
		"hWOOmd",
		"hOrrdm",
		"mrrRdd",
		"mRRRdd",
		".mmdd."]],
	&"bloodsaw": [PAL, [
		".rO.r.h.r.h.r.h.r.",
		"rOOhhhhhWWhhhhhhWr",
		"RRdmmmmmrmmmmmmmrm",
		".RR.R.d.R.d.R.d.R."]],
	&"boiler": [PAL, [
		".WCh..",
		"yOObhm",
		"ObbTdm",
		".TTd.."]],
	&"booster_rocket": [PAL, [
		"yO.hhhhmm.",
		"yOOhmmWWmd",
		"OrrdmLLddd",
		"rr.ddddss."]],
	&"bumper": [PAL, [
		"hhmmg.",
		"hmddgy",
		"mdssgb",
		"ddssb."]],
	&"buzzsaw_arm": [PAL, [
		"..............hWh.",
		"yOOhmmhhmmhhWhWmmW",
		"Orddssddssddmdmddm",
		"..............dmd."]],
	&"cannon": [PAL, [
		".yBh....h.",
		"yBBhhhhhWm",
		"bBBdmmmmmd",
		".RRd....d."]],
	&"capacitor": [PAL, [
		".h.h",
		"hLLm",
		"LEWm",
		"LEEd",
		"mBBd",
		".dd."]],
	&"chain_detonator": [PAL, [
		"h.yO.yO.",
		"hhrRrhrR",
		"mmdRdmdR",
		"d....d.."]],
	&"chain_lightning": [PAL, [
		"gE..CE",
		"bCWWEC",
		"uE..CE"]],
	&"cold_snap": [PAL, [
		".hCm.C",
		"hCWWCW",
		"mLBBCL",
		".dBd.B"]],
	&"collectors_shelf": [PAL, [
		"tG.C.r.t",
		"tTTTTTTu",
		"t.g.a.Pt",
		"tTTTTTTu",
		"T......u",
		"u......u"]],
	&"compound_plating": [PAL, [
		".hhhhmm.",
		"hhmmddmd",
		"hmmhhmmd",
		"mddmmddd",
		"mdssssdd",
		".ddssss."]],
	&"condenser": [PAL, [
		".hChC.",
		"hCLCLm",
		"mLBLBd",
		".dBdB."]],
	&"coolant_pump": [PAL, [
		"..hh..",
		".hCCm.",
		"hCWWCm",
		"mCLLCd",
		"mBBBBd",
		".dddd."]],
	&"corroder": [PAL, [
		".hm.",
		"hWAm",
		"aAAa",
		"AAeA",
		"eAAe",
		".ee."]],
	&"cryo_cannon": [PAL, [
		".CWm..C.",
		"CWWmmmWC",
		"LLBdddCL",
		".BBd..B."]],
	&"death_wish": [PAL, [
		".hWWm.",
		"hWrWrW",
		"mWWWWm",
		".mWWm.",
		".r.r.r",
		"..RR.."]],
	&"demolition_charge": [PAL, [
		".yrrE.",
		"srrrrs",
		"sRRRRr",
		".dRRd."]],
	&"detonator": [PAL, [
		".hhmm.",
		"..md..",
		"yOrrrd",
		"OrrrrR"]],
	&"distance_lens": [PAL, [
		"hm.C",
		"hLCW",
		"mLBC",
		"dd.B"]],
	&"drill": [PAL, [
		"hhmm..............",
		"hmhmhmhmhmhmhmhmW.",
		"mdmdmdmdmdmdmdmdWW",
		"ddss.............."]],
	&"dynamite_toss": [PAL, [
		"..yE",
		".rW.",
		"rrR.",
		"rR.."]],
	&"earthquake": [PAL, [
		".tTTTTTTu.",
		"tGgOOOOgTu",
		"Tbbddddbbu",
		".d.d..d.d."]],
	&"emergency_plating": [PAL, [
		".GrrG.",
		"rGhhGr",
		"rhWWhd",
		"rhmmhd",
		"rGddGr",
		".GrrG."]],
	&"etching_ray": [PAL, [
		"hhma....a.",
		"mmAAhhhhWa",
		"ddme....e."]],
	&"eternal_flame": [PAL, [
		".yW.",
		"yOyy",
		"OrrO",
		"gGGg",
		".bb.",
		"bbbb"]],
	&"excavator": [PAL, [
		"GGgg..............",
		"ggbbhhmmddhhmmhhmm",
		"bb....ssddmmddmmdd",
		"..............h.d."]],
	&"fan": [PAL, [
		".hhmm.",
		"hWC.Cm",
		"m.WW.d",
		"mC.WCd",
		"mC..Cd",
		".mmdd."]],
	&"first_aid_kit": [PAL, [
		".hhh.",
		"WWrWW",
		"WrrrW",
		"WWrWW",
		"mmmmm"]],
	&"focus_lens": [PAL, [
		".gC.",
		"gWWC",
		"bCWC",
		".bB."]],
	&"freeze_ray": [PAL, [
		".hC...C.",
		"hCWhhhWC",
		"mLBdddCL",
		".dB...B."]],
	&"frost_sprayer": [PAL, [
		".CW..C",
		"CWLhhW",
		"LLBddC",
		".BB..B"]],
	&"fuel_line": [PAL, [
		".x..x.",
		"yOOOOy",
		"OrrrrO",
		".x..x."]],
	&"fusion_core": [PAL, [
		".hGGm.",
		"hGWWGm",
		"GWEEWG",
		"GEWWEG",
		"mGyyGd",
		".mggd."]],
	&"gear_linkage": [PAL, [
		".g..h.",
		"gGg.hm",
		".gbbmd",
		"h.bb.g",
		"hm.gGg",
		".d..b."]],
	&"gear_train": [PAL, [
		".g.h..",
		"gGghm.",
		".g.md.",
		"..h.g.",
		".hmGGg",
		"..d.b."]],
	&"generator": [PAL, [
		".hhm.",
		"hEEEm",
		"hEWEg",
		"mEEEd",
		".mdd."]],
	&"glacier_engine": [PAL, [
		".CWWC.",
		"CWLLWC",
		"hLBBCh",
		"mBBBBm",
		"mDDDDd",
		".dddd."]],
	&"golden_gear": [PAL, [
		"..G..G..",
		".GGGGgg.",
		"GGWWGGgg",
		"Gggbbggg",
		".ggbbgb.",
		"..b..b.."]],
	&"grinding_engine": [PAL, [
		".hhmmdd.",
		"hrrOOhmd",
		"hrrWWhmd",
		"mRRddmdd",
		"mRRssmdd",
		".ddssss."]],
	&"grounding_spike": [PAL, [
		"gGg",
		"ECE",
		".g.",
		"hgm",
		".b.",
		".h.",
		".m.",
		".d."]],
	&"gunpowder_hopper": [PAL, [
		"hxxxxm",
		"hxxxxm",
		".hssmd",
		"..hm..",
		"..dd.."]],
	&"gust_cannon": [PAL, [
		".....hhC",
		".hhmmhCW",
		"hhmmddCW",
		"mmddssCL",
		".ddsssLB",
		".....ddB"]],
	&"heat_shield": [PAL, [
		".yOOm.",
		"yOrrOd",
		"OrWWOd",
		"OrOOmd",
		"rRRmdd",
		".Rddd."]],
	&"heavy_grinder": [PAL, [
		"hhm.h.h.h.",
		"hmrhhhhhWm",
		"mdRmmmmmmd",
		"dds.d.d.d."]],
	&"heavy_rounds": [PAL, [
		"g.g.g.",
		"G.G.G.",
		"O.O.O.",
		"b.b.b."]],
	&"hot_teeth": [PAL, [
		"y.y.y.y.",
		"OOOOOOOy",
		"rrrrrrOO",
		"R.R.R.R."]],
	&"hub_frame": [PAL, [
		"..hm..",
		".hPPm.",
		"hPWWPm",
		"mPppPd",
		".mppd.",
		"..dd.."]],
	&"ice_pick": [PAL, [
		"hm..CC............",
		"mLCCLLLLCCCCWWWWWC",
		"dd..BB............"]],
	&"ice_scope": [PAL, [
		".hm.",
		"hCWC",
		"mLBC",
		".dd."]],
	&"icebreaker": [PAL, [
		"hLLm.C..",
		"hLWWCWWC",
		"mBBBLLBC",
		"dDDd.B.."]],
	&"igniter": [PAL, [
		".hy.",
		"hmOW",
		"mdrO",
		".dR."]],
	&"incinerator": [PAL, [
		".yOr..y.",
		"yOrrhhWO",
		"OrrRddOr",
		".RRd..r."]],
	&"inferno_core": [PAL, [
		".yOOy.",
		"yOWWOy",
		"OWyyWO",
		"OyOOyO",
		"rOrrOr",
		".RRRR."]],
	&"iron_will": [PAL, [
		".hhhh.",
		"hhGGhh",
		"hmGGmd",
		"mmggdd",
		".mbbdd",
		"..dd.."]],
	&"laser": [PAL, [
		"hhmm....r.",
		"mmddhhhhWW",
		"ddss....R."]],
	&"last_rites": [PAL, [
		"..yE..",
		".srrs.",
		"srOOrs",
		"srWOrs",
		"sRRRRd",
		".ssss."]],
	&"lightning_bolt": [PAL, [
		"hE.EW.",
		"mEWWEW",
		"d.E.E."]],
	&"lightning_rod": [PAL, [
		".EW.",
		"EWWC",
		".gg.",
		".gb.",
		"hgbm",
		".bb.",
		"hhmm",
		"mmdd"]],
	&"long_arm": [PAL, [
		"hh....h.hh",
		"mmhhhhmhmm",
		"dd....d.dd"]],
	&"long_barrel": [PAL, [
		"h..h..h.",
		"hhhhhhWW",
		"mmmmmmdd"]],
	&"matter_eater": [PAL, [
		"pPma....a.",
		"PpAAhhhhWa",
		"vvme....e."]],
	&"mimic_module": [PAL, [
		".hPPm.",
		"hPWWPm",
		"PWpPPm",
		"mPPvPd",
		"mPppPd",
		".mddm."]],
	&"mine_layer": [PAL, [
		"hhmm..",
		"hmrO..",
		"mdRR.d",
		"dd..ds"]],
	&"minigun": [PAL, [
		"hhmhhh.h",
		"hmrdddhm",
		"mddhhhmd",
		"dd.ddd.d"]],
	&"mirror_plating": [PAL, [
		".hWWC.",
		"hWWCLm",
		"hWCLmd",
		"mCLmdd",
		"mLmddd",
		".dddd."]],
	&"molotov": [PAL, [
		".yO.",
		".hO.",
		"hOOr",
		"mrrR"]],
	&"momentum_hammer": [PAL, [
		"....hhmm",
		"....hWWm",
		"yOOhhOmd",
		"Orrddrmd",
		"....mddd",
		"....dddd"]],
	&"napalm_launcher": [PAL, [
		".xxh..y.",
		"xOxhmhWO",
		"xxrdmdOr",
		".xxd..r."]],
	&"oil_sprayer": [PAL, [
		".xx...",
		"xsxhmx",
		"xxxdmx",
		".xx..."]],
	&"overclocker": [PAL, [
		".hGGm.",
		"hGWWGm",
		"hWCWEd",
		"mCCWEd",
		"mBBggd",
		".dddd."]],
	&"overdrive": [PAL, [
		".y..y.",
		"yOy.yO",
		"OrrOOr",
		"OrrOOr",
		"rRRrRR",
		".R..R."]],
	&"overdrive_clutch": [PAL, [
		".hOOm.",
		"hOGGOm",
		"OGWWGd",
		"OrbbOd",
		"mRbbRd",
		".mddm."]],
	&"overflow_valve": [PAL, [
		".gGGg.",
		"..gg..",
		"hLLCCm",
		"hLWWCm",
		"mLBBBd",
		".mddd."]],
	&"permafrost": [PAL, [
		".CW.",
		"CWWC",
		"CWLC",
		"LLBL",
		"LBBB",
		".DD."]],
	&"perpetual_gear": [PAL, [
		".C..G.",
		"CWCgGg",
		"CLCGgg",
		"mBLgbb",
		"mBBbbb",
		".D..b."]],
	&"piercing_railgun": [PAL, [
		"hhmm.C.C.C.h",
		"hmCCWWWWWWCW",
		"mdLLBBBBBBCL",
		"ddss.B.B.B.d"]],
	&"piggy_bank": [PAL, [
		".GO.",
		"yOOO",
		"OOrO",
		"r..r"]],
	&"plating_rig": [PAL, [
		"hhmmdd",
		"h.hh.d",
		"mhmWmd",
		"mdmmdd",
		"m.dd.d",
		"ddssss"]],
	&"pogo_spring": [PAL, [
		"hhmmdd",
		".GGgg.",
		"..gg..",
		".ggbb.",
		"..bb..",
		".ggbb.",
		".hhmm.",
		"mmdddd"]],
	&"power_siphon": [PAL, [
		".PW.",
		"PWWP",
		".CC.",
		"hCEm",
		".CE.",
		"mPPd",
		"hhmm",
		"mmdd"]],
	&"pressure_valve": [PAL, [
		".OC.",
		"OWWC",
		"rBBL",
		".RD."]],
	&"priority_relay": [PAL, [
		".hhmm.",
		"hGWWGm",
		"hGGGGm",
		"mGggGd",
		"mbbbbd",
		".mmdd."]],
	&"pulse_gun": [PAL, [
		"..hhm.C.",
		".hhCmmCW",
		"hhCWmmCW",
		"mmCLddCL",
		".ddBdsLB",
		"..dds.B."]],
	&"pyre": [PAL, [
		".y.W..",
		"yOyyO.",
		"OrrOrr",
		"tTTtTT",
		"TTuuTT",
		".uuuu."]],
	&"railgun": [PAL, [
		"hhmmhhhhh.",
		"hmCCWWWWCW",
		"mdLLBBBBCL",
		"ddssddddd."]],
	&"rainmaker": [PAL, [
		".hWWm.",
		"hWWWWm",
		"mLLLLd",
		".dddd.",
		".C..C.",
		"L..L.."]],
	&"ram_spike": [PAL, [
		"hhmm............",
		"hhmmhhhhhhhhhhW.",
		"mmddmmmmmmmmmmWW",
		"ddss............"]],
	&"rangefinder": [PAL, [
		".hhm.",
		"hmrWW",
		"mdRmm",
		".ddd."]],
	&"reactive_plate": [PAL, [
		"hhOmm.",
		"hmOmdy",
		"mdrdds",
		"ddRss."]],
	&"reinforced_frame": [PAL, [
		"hhhhhhmm",
		"hm.hm.md",
		"md.md.ds",
		"ddddssss"]],
	&"retribution": [PAL, [
		".h.hh.m.",
		"hhrOOhmd",
		"hmOWWrmd",
		"mdrRRmdd",
		"mdRRRddd",
		".d.dd.s."]],
	&"rotary_drill": [PAL, [
		"gGmm..............",
		"gGhhghhhghhhghhhW.",
		"bbddbdbdddbdddbdWW",
		"uuss.............."]],
	&"safe": [PAL, [
		"hhhhmm",
		"hmGGmd",
		"hmGgmd",
		"mmbbdd",
		"mdddds",
		"dd..ss"]],
	&"sandbag": [PAL, [
		".tTTt.",
		"tTTTtu",
		"tTTtuu",
		".Tuuu."]],
	&"scrap_cannon": [PAL, [
		".tTh..g.h.",
		"tTTmhmhGmW",
		"TuuTdmddmd",
		".uuT..b.d."]],
	&"sharpener": [PAL, [
		".hE.",
		"hWmy",
		"mmdd",
		".dd."]],
	&"shield_battery": [PAL, [
		".hLLm.",
		"hCWWCm",
		"mLBBBd",
		".dddd."]],
	&"shield_generator": [PAL, [
		".hhmm.",
		"hLCCmd",
		"hCWCCm",
		"mCCWCd",
		"mCLBdd",
		".mmdd."]],
	&"shock_plate": [PAL, [
		"hhEmm.",
		"hmEWmd",
		"mdWEdd",
		"ddEss."]],
	&"shotgun": [PAL, [
		"tT.hhhhhh.",
		"tTTmmmmmWW",
		"TuuTddddmm",
		"uu........"]],
	&"sinkhole_flask": [PAL, [
		".hm.",
		"aWAm",
		"AAeA",
		".ee."]],
	&"smoke_bomb": [PAL, [
		".WW.",
		"hsmm",
		"msdd",
		".dd."]],
	&"smokestack": [PAL, [
		"WWm.",
		".mW.",
		"hhmm",
		".md.",
		".md.",
		"hrmm",
		"mRdd",
		"ddss"]],
	&"spare_cell": [PAL, [
		".hm.",
		"hEWm",
		"mEEd",
		".dd."]],
	&"spiked_armour": [PAL, [
		"hhmm.h",
		"hmmmWW",
		"mmdd.d",
		"hhmm.h",
		"mmddWW",
		"ddss.d"]],
	&"spiked_shield": [PAL, [
		".hhm..",
		"hLLmh.",
		"hLWWWh",
		"mLBBmd",
		"mBBdd.",
		".ddd.."]],
	&"stabiliser": [PAL, [
		".hhm.",
		"h.G.m",
		"hGWGd",
		"m.g.d",
		".mdd."]],
	&"steam_engine": [PAL, [
		".WW.h.",
		"hOOhmd",
		"OrrWmd",
		"OrrCdd",
		"rRRddd",
		".dddd."]],
	&"steam_vent": [PAL, [
		".hhmW.",
		"hggmWW",
		"mbbdmC",
		".ddd.."]],
	&"stinger": [PAL, [
		"gG....................",
		"GGhhhhhhhhhhhhhhhhhhWW",
		"bbmmmmmmmmmmmm........"]],
	&"storm_core": [PAL, [
		".CEEC.",
		"CEWWEC",
		"EWWWWC",
		"CWWLEC",
		"CLBBEC",
		".DDDD."]],
	&"stormfront": [PAL, [
		".hCCm.",
		"hCWWCm",
		"mWCLCd",
		"mCLWCd",
		"mCBBBd",
		".mddd."]],
	&"superconductor": [PAL, [
		"gCWWCg",
		"GCLLCG",
		"bLBBBb",
		"uDDDDu"]],
	&"surge_cannon": [PAL, [
		".hEEh..E..",
		"hEWWmhhEWW",
		"mEEEdmdECW",
		".dggd..B.."]],
	&"targeting_computer": [PAL, [
		"hhhmm",
		"hArAm",
		"hrrrd",
		"mArAd",
		"mmddd"]],
	&"tesla_coil": [PAL, [
		".CW.",
		"CWWC",
		".CC.",
		"yOOr",
		".Or.",
		"yOOr",
		"hhmm",
		"mmdd"]],
	&"thermal_plating": [PAL, [
		"hhOOmh",
		"hmOOmd",
		"mdrrmd",
		"hhOOmh",
		"mdrrmd",
		"ddRRss"]],
	&"thermal_shock_gun": [PAL, [
		".yOr..y.",
		"yOrrhhWO",
		"CLLBddCW",
		".BBd..B."]],
	&"tnt_launcher": [PAL, [
		".tThhh..r.",
		"tTTmhmhrrW",
		"TuuTdmhRRr",
		".uuTdd..R."]],
	&"toxic_tempest": [PAL, [
		".hhmm.a.",
		"hAAmhmaW",
		"hAWAmmaA",
		"mAAemdaA",
		"meeeddeA",
		".ddss.e."]],
	&"trade_in_coupon": [PAL, [
		"GGGG",
		"GWWG",
		"GrrG",
		"GrrG",
		"gGGg",
		"g.gg"]],
	&"turbine": [PAL, [
		".hhmm.",
		"hG.GGm",
		"m.WW.d",
		"mG.WGd",
		"mGG.gd",
		".mmdd."]],
	&"turbo_booster": [PAL, [
		"y.hm",
		"OOhW",
		"rrdC",
		"r.dd"]],
	&"turret_mount": [PAL, [
		"..hhhh..",
		".hWmmWh.",
		"hmmmmmmh",
		"ddddssss"]],
	&"universal_solvent": [PAL, [
		".hm.",
		".hm.",
		"hWAm",
		"aWAa",
		"AAAe",
		".ee."]],
	&"water_cannon": [PAL, [
		".LLm....",
		"LWWmhhCW",
		"LBBdddLC",
		".DDd...."]],
	&"weather_vane": [PAL, [
		"g.G.",
		"GGGG",
		"..g.",
		".hm.",
		".md.",
		"mmdd"]],
	&"wet_wire": [PAL, [
		"CEgCEg",
		"LBbLBb"]],
	&"zap_gun": [PAL, [
		"gEhhE.",
		"bEWWCW",
		"u.dd.."]],
}

func _init() -> void:
	var only := OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for id: StringName in SPRITES:
		if only.is_empty() or String(id) in only:
			_save(id, _grid(SPRITES[id][0], SPRITES[id][1]))
	quit()

func _grid(palette: Dictionary, rows: Array) -> Image:
	var image := Image.create(rows[0].length(), rows.size(), false, Image.FORMAT_RGBA8)
	for y in rows.size():
		for x in rows[y].length():
			var c: String = rows[y][x]
			image.set_pixel(x, y, Color(0, 0, 0, 0) if c == "." else Color(palette[c]))
	return image

func _save(id: StringName, image: Image) -> void:
	var path := OUT + String(id) + ".png"
	image.save_png(path)
	print(path)
