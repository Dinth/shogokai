class_name Banner
extends MeshInstance3D
## Flags. The level file gives half of each side.

func setup(o: Dictionary, stage: Stage) -> bool:
	var picture := stage.picture(o.get("SpriteSurfaceName", ""))
	if picture == null:
		return false
	var unit := LevelBuilder.UNIT
	var half: Vector3 = o["Dims"] * unit
	var m := ShaderMaterial.new()
	m.shader = preload("res://engine/game/banner.gdshader")
	m.set_shader_parameter("image", picture)
	m.set_shader_parameter("bright", LevelBuilder._color(o["Color1"]))
	m.set_shader_parameter("dark", LevelBuilder._color(o["Color2"]))
	m.set_shader_parameter("tile", Vector2(o["XScaleMin"], o["YScaleMin"]))
	m.set_shader_parameter("swing", minf(half.y * 2.5, 0.12))
	m.set_shader_parameter("phase", o["Pos"].x * 0.013 + o["Pos"].z * 0.017)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	const ACROSS := 8
	const DOWN := 20
	for row in DOWN + 1:
		for column in ACROSS + 1:
			var at := Vector2(float(column) / ACROSS, float(row) / DOWN)
			tool.set_uv(at)
			tool.set_normal(Vector3.UP)
			tool.add_vertex(LevelBuilder.to_godot(Vector3((at.x * 2.0 - 1.0) * half.x, 0.0, (at.y * 2.0 - 1.0) * half.z) / unit))
	for row in DOWN:
		for column in ACROSS:
			var a := row * (ACROSS + 1) + column
			for k: int in [a, a + 1, a + ACROSS + 1, a + 1, a + ACROSS + 2, a + ACROSS + 1]:
				tool.add_index(k)
	mesh = tool.commit()
	mesh.surface_set_material(0, m)
	extra_cull_margin = 0.2
	return true

func receive(message: String, _from: Node3D) -> void:
	for order in Events.orders(message):
		if order[0] in ["destroy", "remove"]:
			queue_free()
