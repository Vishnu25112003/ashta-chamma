# Writes every item's look for the card photos:  godot --headless --path . --script res://tests/dump_looks.gd
# then:  blender --background --python art/source/build_assets.py -- <project> photos
extends SceneTree


func _initialize() -> void:
	var out := {}
	for it: Dictionary in load("res://scripts/meta/profile.gd").ITEMS:
		var l: Dictionary = ItemLooks.look(it["id"]).duplicate()
		l["trim_metal"] = ItemLooks.trim_metal(l)
		for k: String in l:
			if l[k] is Color:
				l[k] = [l[k].r, l[k].g, l[k].b]
		out[it["id"]] = l
	FileAccess.open("res://art/source/looks.json", FileAccess.WRITE).store_string(JSON.stringify(out, "\t"))
	print("LOOKS ", out.size())
	quit()
