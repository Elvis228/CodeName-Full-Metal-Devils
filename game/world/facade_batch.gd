extends RefCounted
## Bake the opaque kit surfaces of one building into material batches. Keep transparent surfaces
## on their original instances so windows still sort independently.


static func bake(block: Node3D) -> void:
	var surfaces: Dictionary[Material, Array] = {}
	var from_world := block.global_transform.affine_inverse()
	for child in block.find_children("*", "MeshInstance3D", true, false):
		var instance := child as MeshInstance3D
		var mesh := instance.mesh
		var transform := from_world * instance.global_transform
		var normal_basis := transform.basis.inverse().transposed()
		var separate := ArrayMesh.new()
		for i in mesh.get_surface_count():
			var material := instance.get_active_material(i)
			var arrays := mesh.surface_get_arrays(i)
			if not _is_opaque_kit_material(material):
				separate.add_surface_from_arrays(mesh.surface_get_primitive_type(i), arrays)
				separate.surface_set_material(separate.get_surface_count() - 1, material)
				continue
			if not surfaces.has(material):
				var batch := []
				batch.resize(Mesh.ARRAY_MAX)
				batch[Mesh.ARRAY_VERTEX] = PackedVector3Array()
				batch[Mesh.ARRAY_NORMAL] = PackedVector3Array()
				batch[Mesh.ARRAY_INDEX] = PackedInt32Array()
				surfaces[material] = batch
			_append(surfaces[material], arrays, transform, normal_basis)
		if separate.get_surface_count() > 0:
			instance.mesh = separate
			for i in separate.get_surface_count():
				instance.set_surface_override_material(i, separate.surface_get_material(i))
		else:
			instance.free()

	var visible_mesh := ImporterMesh.new()
	var shadow_mesh := ImporterMesh.new()
	var shadow_positions := PackedVector3Array()
	var shadow_normals := PackedVector3Array()
	var shadow_indices := PackedInt32Array()
	for material: Material in surfaces:
		var batch: Array = surfaces[material]
		visible_mesh.add_surface(Mesh.PRIMITIVE_TRIANGLES, batch, [], {}, material)
		var vertex_offset := shadow_positions.size()
		for index: int in batch[Mesh.ARRAY_INDEX]:
			shadow_indices.append(vertex_offset + index)
		shadow_positions.append_array(batch[Mesh.ARRAY_VERTEX])
		shadow_normals.append_array(batch[Mesh.ARRAY_NORMAL])
	if surfaces.is_empty():
		return
	visible_mesh.generate_lods(60.0, 0.0, [])
	var render_instance := MeshInstance3D.new()
	render_instance.name = "OpaqueFacade"
	render_instance.mesh = visible_mesh.get_mesh()
	render_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	block.add_child(render_instance)

	# The same opaque triangles can be submitted as one draw per light/cascade.
	var shadow_arrays := []
	shadow_arrays.resize(Mesh.ARRAY_MAX)
	shadow_arrays[Mesh.ARRAY_VERTEX] = shadow_positions
	shadow_arrays[Mesh.ARRAY_NORMAL] = shadow_normals
	shadow_arrays[Mesh.ARRAY_INDEX] = shadow_indices
	shadow_mesh.add_surface(Mesh.PRIMITIVE_TRIANGLES, shadow_arrays)
	shadow_mesh.generate_lods(60.0, 0.0, [])
	var shadow_instance := MeshInstance3D.new()
	shadow_instance.name = "FacadeShadow"
	shadow_instance.mesh = shadow_mesh.get_mesh()
	shadow_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	block.add_child(shadow_instance)


static func _is_opaque_kit_material(material: Material) -> bool:
	if material is ShaderMaterial:
		return material.shader == MaterialLibrary.TRI_SHADER
	return material is StandardMaterial3D and material.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED


static func _append(batch: Array, arrays: Array, transform: Transform3D, normal_basis: Basis) -> void:
	var positions: PackedVector3Array = batch[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = batch[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = batch[Mesh.ARRAY_INDEX]
	var vertex_offset := positions.size()
	for vertex: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
		positions.append(transform * vertex)
	for normal: Vector3 in arrays[Mesh.ARRAY_NORMAL]:
		normals.append((normal_basis * normal).normalized())
	if arrays[Mesh.ARRAY_INDEX] == null:
		for i in range(vertex_offset, positions.size()):
			indices.append(i)
	else:
		for index: int in arrays[Mesh.ARRAY_INDEX]:
			indices.append(vertex_offset + index)
	batch[Mesh.ARRAY_VERTEX] = positions
	batch[Mesh.ARRAY_NORMAL] = normals
	batch[Mesh.ARRAY_INDEX] = indices
