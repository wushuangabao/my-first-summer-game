class_name ProceduralMeshFactory
extends RefCounted

static func hex_prism(radius: float, height: float) -> CylinderMesh:
    var mesh := CylinderMesh.new()
    mesh.top_radius = radius
    mesh.bottom_radius = radius
    mesh.height = height
    mesh.radial_segments = 6
    mesh.rings = 1
    return mesh

static func tapered_rock(radius: float, height: float) -> CylinderMesh:
    var mesh := CylinderMesh.new()
    mesh.top_radius = radius * 0.12
    mesh.bottom_radius = radius
    mesh.height = height
    mesh.radial_segments = 6
    mesh.rings = 1
    return mesh

static func rounded_blob(radius: float, height: float) -> SphereMesh:
    var mesh := SphereMesh.new()
    mesh.radius = radius
    mesh.height = height
    mesh.radial_segments = 8
    mesh.rings = 4
    return mesh

static func box(size: Vector3) -> BoxMesh:
    var mesh := BoxMesh.new()
    mesh.size = size
    return mesh
