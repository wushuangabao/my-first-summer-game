extends RefCounted

func run(t: RefCounted) -> void:
    t.check("test harness reports passes", true)
