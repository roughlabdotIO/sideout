extends SceneTree
## Runs every tests/test_*.gd suite and exits with code 1 if a test fails.
##
##   godot --headless --path godot --import                  (once, or after adding classes)
##   godot --headless --path godot -s res://tests/run_tests.gd
##
## Pass a name filter after `--` to run only matching tests:
##   godot --headless --path godot -s res://tests/run_tests.gd -- flight


func _initialize() -> void:
	var filter := ""
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		filter = args[0]

	var passed := 0
	var failed := 0
	var files := Array(DirAccess.get_files_at("res://tests"))
	files.sort()
	for file: String in files:
		if not (file.begins_with("test_") and file.ends_with(".gd")) or file == "test_case.gd":
			continue
		var script: GDScript = load("res://tests/" + file)
		var suite: TestCase = script.new()
		for m in script.get_script_method_list():
			var name: String = m["name"]
			if not name.begins_with("test_") or (filter != "" and not name.contains(filter)):
				continue
			suite.failures.clear()
			suite.call(name)
			var label := "%s :: %s" % [file.get_basename(), name]
			if suite.failures.is_empty():
				passed += 1
				print("  ok    ", label)
			else:
				failed += 1
				print("  FAIL  ", label)
				for i in mini(suite.failures.size(), 8):
					print("          ", suite.failures[i])
				if suite.failures.size() > 8:
					print("          ... and %d more" % (suite.failures.size() - 8))

	print("\n%d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 or passed == 0 else 0)
