extends SceneTree
## Компилирует шейдеры: godot --headless --path . -s tests/compile_shaders.gd
func _initialize() -> void:
	var s := load("res://scripts/ground.gdshader") as Shader
	print("параметров шейдера земли: ", s.get_shader_uniform_list().size())
	quit(0 if s.get_shader_uniform_list().size() == 4 else 1)
