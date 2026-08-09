extends RefCounted

var passed: int = 0
var failed: int = 0
var scene_root: Node

func _init(value: Node = null) -> void:
    scene_root = value

func check(name: String, condition: bool, details: String = "") -> void:
    if condition:
        passed += 1
        print("[PASS] %s" % name)
        return
    failed += 1
    var suffix: String = "" if details.is_empty() else ": %s" % details
    print("[FAIL] %s%s" % [name, suffix])

func equal(name: String, actual: Variant, expected: Variant) -> void:
    check(name, actual == expected, "expected %s, got %s" % [expected, actual])

func approx(
    name: String,
    actual: float,
    expected: float,
    epsilon: float = 0.0001
) -> void:
    check(
        name,
        absf(actual - expected) <= epsilon,
        "expected %f +/- %f, got %f" % [expected, epsilon, actual]
    )

func summary() -> String:
    return "%d passed, %d failed" % [passed, failed]
