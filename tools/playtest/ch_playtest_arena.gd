class_name ChPlaytestArena extends RefCounted

# What a playtest agent is told about an arena before it fights there (spec §3): the blueprint image
# it can look at, and the landmarks in it as cell rects, so a plan can name places.

const MATERIALS := ["tnt", "gunpowder", "oil", "acid", "lava", "water", "ice", "battery", "steel", "wood"]
const MIN_WOOD := 20  # wood is everywhere in small bits; only planks and bridges are landmarks


static func landmarks(def: ChArenaDef) -> Array[Dictionary]:
	# 4-connected components of each landmark material, as {material, rect, cells}, sorted by x.
	var out: Array[Dictionary] = []
	var img: Image = ChArenaBuilder._load_blueprint_image(def.blueprint_path)
	if img == null:
		return out
	var w := img.get_width()
	var h := img.get_height()
	var mats := PackedStringArray()
	mats.resize(w * h)
	for y in h:
		for x in w:
			mats[y * w + x] = String(ChArenaPalette.material_for(img.get_pixel(x, y)))
	var seen := PackedByteArray()
	seen.resize(w * h)
	for start in w * h:
		var mat := mats[start]
		if seen[start] or not MATERIALS.has(mat):
			continue
		var lo := Vector2i(w, h)
		var hi := Vector2i(-1, -1)
		var cells := 0
		var stack := [start]
		seen[start] = 1
		while not stack.is_empty():
			var at: int = stack.pop_back()
			var p := Vector2i(at % w, at / w)
			cells += 1
			lo = Vector2i(mini(lo.x, p.x), mini(lo.y, p.y))
			hi = Vector2i(maxi(hi.x, p.x), maxi(hi.y, p.y))
			for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var q: Vector2i = p + d
				if q.x < 0 or q.y < 0 or q.x >= w or q.y >= h:
					continue
				var qi := q.y * w + q.x
				if not seen[qi] and mats[qi] == mat:
					seen[qi] = 1
					stack.append(qi)
		if mat == "wood" and cells < MIN_WOOD:
			continue
		out.append({"material": mat, "rect": Rect2i(lo, hi - lo + Vector2i.ONE), "cells": cells})
	out.sort_custom(func(a, b): return a.rect.position.x < b.rect.position.x)
	return out


static func rect_text(r: Rect2i) -> String:
	return "(%d,%d) %dx%d" % [r.position.x, r.position.y, r.size.x, r.size.y]


static func describe(def: ChArenaDef) -> String:
	var lines := PackedStringArray()
	lines.append("ARENA %s (%s): %s" % [def.display_name, def.tier, def.tagline])
	lines.append("blueprint: %s" % ProjectSettings.globalize_path(def.blueprint_path))
	lines.append("  480x240 cells, 1 px = 1 cell, x right, y down. View the image to see the pit.")
	lines.append("you spawn at (%d,%d); the enemy at (%d,%d)" % [def.spawn_left.x, def.spawn_left.y,
		def.spawn_right.x, def.spawn_right.y])
	if def.enemy_perch.size != Vector2i.ZERO:
		lines.append("enemy perch %s: the enemy won't drive off it while you are below, unless %d s pass with no HP lost on either side; then it comes down to you" % [
			rect_text(def.enemy_perch), int(ChBattle.PERCH_PATIENCE)])
	var legend := PackedStringArray()
	for mat in ChArenaPalette.COLORS:
		legend.append("%s #%s" % [mat, ChArenaPalette.COLORS[mat].to_html(false)])
	lines.append("legend: " + ", ".join(legend) + ", transparent = air")
	lines.append("landmarks:")
	for mark in landmarks(def):
		lines.append("  %-9s %s, %d cells" % [mark.material, rect_text(mark.rect), mark.cells])
	return "\n".join(lines)
