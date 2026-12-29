extends CharacterBody3D
# Walk with W A S D or the arrow keys, look with the mouse, Shift to run, Space to jump, F to fly.
@export var walk_speed := 2.6
@export var run_speed := 7.0
@export var jump_speed := 4.2
@export var mouse_speed := 0.0022

var flying := false
var start: Vector3
@onready var head: Node3D = $Head

func _ready() -> void:
	start = global_position
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-e.relative.x * mouse_speed)
		head.rotation.x = clampf(head.rotation.x - e.relative.y * mouse_speed, -1.5, 1.5)
	elif e is InputEventMouseButton and e.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif e is InputEventKey and e.pressed and not e.echo:
		if e.physical_keycode == KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		elif e.physical_keycode == KEY_F:
			flying = not flying

func pressed(a: Key, b: Key) -> float:
	return 1.0 if Input.is_physical_key_pressed(a) or Input.is_physical_key_pressed(b) else 0.0

func _physics_process(delta: float) -> void:
	var stick := Vector2(pressed(KEY_D, KEY_RIGHT) - pressed(KEY_A, KEY_LEFT), pressed(KEY_S, KEY_DOWN) - pressed(KEY_W, KEY_UP)).limit_length()
	var speed := run_speed if Input.is_physical_key_pressed(KEY_SHIFT) else walk_speed
	if flying:
		velocity = head.global_basis * Vector3(stick.x, 0, stick.y) * speed * (12.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 4.0)
		global_position += velocity * delta
		return
	var way := global_basis * Vector3(stick.x, 0, stick.y) * speed
	velocity.x = move_toward(velocity.x, way.x, 30.0 * delta)
	velocity.z = move_toward(velocity.z, way.z, 30.0 * delta)
	if is_on_floor():
		velocity.y = jump_speed if Input.is_physical_key_pressed(KEY_SPACE) else 0.0
	else:
		velocity.y -= 9.8 * delta
	move_and_slide()
	if global_position.y < -60.0: # fell off the edge of the world
		global_position = start
		velocity = Vector3.ZERO
