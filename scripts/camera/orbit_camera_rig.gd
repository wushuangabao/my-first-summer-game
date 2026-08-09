class_name OrbitCameraRig
extends Node3D

const DEFAULT_DISTANCE: float = 8.5
const MIN_DISTANCE: float = 5.5
const MAX_DISTANCE: float = 13.0
const DEFAULT_PITCH_RADIANS: float = deg_to_rad(-48.0)
const MIN_PITCH_RADIANS: float = deg_to_rad(-72.0)
const MAX_PITCH_RADIANS: float = deg_to_rad(-28.0)

@export_category("相机")
@export var camera: Camera3D
@export var target_offset: Vector3 = Vector3.ZERO

@export_category("轨道参数")
@export_range(5.5, 13.0, 0.1) var initial_distance: float = DEFAULT_DISTANCE
@export_range(-72.0, -28.0, 0.1) var initial_pitch_degrees: float = -48.0
@export_range(-180.0, 180.0, 0.1) var initial_yaw_degrees: float = 0.0
@export_range(0.001, 0.02, 0.001) var rotation_sensitivity: float = 0.006
@export_range(0.1, 2.0, 0.05) var zoom_step: float = 0.75
@export_range(1.0, 30.0, 0.5) var damping_speed: float = 12.0

var _dragging: bool = false
var _yaw: float = 0.0
var _pitch: float = DEFAULT_PITCH_RADIANS
var _distance: float = DEFAULT_DISTANCE
var _target_yaw: float = 0.0
var _target_pitch: float = DEFAULT_PITCH_RADIANS
var _target_distance: float = DEFAULT_DISTANCE


func _ready() -> void:
    _target_yaw = deg_to_rad(initial_yaw_degrees)
    _target_pitch = clamp_pitch(deg_to_rad(initial_pitch_degrees))
    _target_distance = clamp_distance(initial_distance)
    _yaw = _target_yaw
    _pitch = _target_pitch
    _distance = _target_distance

    _resolve_camera()
    if camera == null:
        push_warning("OrbitCameraRig 未找到 Camera3D 子节点，轨道控制已停用。")
        set_process(false)
        return

    camera.current = true
    _update_camera_transform()


func _input(event: InputEvent) -> void:
    if not _dragging:
        return

    if event is InputEventMouseMotion:
        var motion_event: InputEventMouseMotion = event as InputEventMouseMotion
        _target_yaw = wrapf(
            _target_yaw - motion_event.relative.x * rotation_sensitivity,
            -PI,
            PI
        )
        _target_pitch = clamp_pitch(
            _target_pitch - motion_event.relative.y * rotation_sensitivity
        )
        get_viewport().set_input_as_handled()
        return

    if event is InputEventMouseButton:
        var button_event: InputEventMouseButton = event as InputEventMouseButton
        if button_event.button_index == MOUSE_BUTTON_RIGHT and not button_event.pressed:
            _dragging = false
            get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
    if not event is InputEventMouseButton:
        return

    var button_event: InputEventMouseButton = event as InputEventMouseButton
    if button_event.button_index == MOUSE_BUTTON_RIGHT and button_event.pressed:
        _dragging = true
        get_viewport().set_input_as_handled()
        return

    if not button_event.pressed:
        return

    if button_event.button_index == MOUSE_BUTTON_WHEEL_UP:
        _target_distance = clamp_distance(_target_distance - zoom_step)
        get_viewport().set_input_as_handled()
    elif button_event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
        _target_distance = clamp_distance(_target_distance + zoom_step)
        get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
    if camera == null:
        return

    var blend: float = 1.0 - exp(-damping_speed * maxf(delta, 0.0))
    _yaw = lerp_angle(_yaw, _target_yaw, blend)
    _pitch = lerpf(_pitch, _target_pitch, blend)
    _distance = lerpf(_distance, _target_distance, blend)
    _update_camera_transform()


func clamp_distance(value: float) -> float:
    return clampf(value, MIN_DISTANCE, MAX_DISTANCE)


func clamp_pitch(value: float) -> float:
    return clampf(value, MIN_PITCH_RADIANS, MAX_PITCH_RADIANS)


func _resolve_camera() -> void:
    if camera != null:
        return

    camera = get_node_or_null("Camera3D") as Camera3D
    if camera == null:
        camera = find_child("Camera3D", true, false) as Camera3D


func _update_camera_transform() -> void:
    var cos_pitch: float = cos(_pitch)
    var orbit_offset := Vector3(
        sin(_yaw) * cos_pitch,
        -sin(_pitch),
        cos(_yaw) * cos_pitch
    ) * _distance
    camera.position = target_offset + orbit_offset
    camera.look_at(to_global(target_offset), Vector3.UP)
