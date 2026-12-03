class_name TestCase
extends RefCounted
## Base for the test suites run by tests/run_tests.gd: every method whose
## name starts with test_ is a test, and fails when it records a failure.

var failures := PackedStringArray()


func check(cond: bool, msg: String) -> void:
	if not cond:
		failures.append(msg)


func near(actual: float, expected: float, tol: float, msg: String) -> void:
	if absf(actual - expected) > tol:
		failures.append("%s: got %.12f, expected %.12f (diff %s)" % [msg, actual, expected, String.num_scientific(absf(actual - expected))])


func load_json(path: String) -> Variant:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		failures.append("cannot read %s" % path)
		return null
	return JSON.parse_string(text)
