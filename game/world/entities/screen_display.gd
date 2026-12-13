class_name ScreenDisplay
extends Node3D
## In-world screen rendered from a small SubViewport (WaveOS terminals, the cafe public board).

var viewport: SubViewport
var title_label: Label
var body_label: Label
var footer_label: Label
var accent_bar: ColorRect
var quad: MeshInstance3D
var bg: ColorRect
var _mat: StandardMaterial3D


func setup(size_m: Vector2, px: Vector2i, energy: float = 1.4) -> void:
	viewport = SubViewport.new()
	viewport.size = px
	viewport.transparent_bg = false
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.disable_3d = true
	add_child(viewport)
	# Explicit position/size, no anchors: anchored rects inside a SubViewport created from code get
	# their size overridden to zero before the first draw, which left the default grey clear showing.
	var root := Control.new()
	root.position = Vector2.ZERO
	root.size = Vector2(px)
	viewport.add_child(root)
	bg = ColorRect.new()
	bg.color = Color(0.012, 0.02, 0.024)
	bg.position = Vector2.ZERO
	bg.size = Vector2(px)
	root.add_child(bg)
	accent_bar = ColorRect.new()
	accent_bar.position = Vector2(0, 0)
	accent_bar.size = Vector2(px.x, maxi(4, px.y / 60))
	root.add_child(accent_bar)
	var mono := load("res://assets/runtime/fonts/JetBrainsMono-Regular.ttf")
	var bold := load("res://assets/runtime/fonts/JetBrainsMono-Bold.ttf")
	title_label = _label(root, bold, int(px.y / 11.0), Vector2(px.x * 0.05, px.y * 0.06), Vector2(px.x * 0.9, px.y * 0.14))
	body_label = _label(root, mono, int(px.y / 17.0), Vector2(px.x * 0.05, px.y * 0.24), Vector2(px.x * 0.9, px.y * 0.6))
	footer_label = _label(root, mono, int(px.y / 22.0), Vector2(px.x * 0.05, px.y * 0.86), Vector2(px.x * 0.9, px.y * 0.1))
	quad = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size_m
	quad.mesh = q
	_mat = StandardMaterial3D.new()
	# Emissive-only screen: near-black albedo; the viewport drives emission. Matte anti-glare finish (rough,
	# low specular) so nearby practical bulbs leave a soft sheen instead of blown highlights over the text.
	_mat.albedo_color = Color(0.01, 0.012, 0.014)
	_mat.metallic_specular = 0.25
	_mat.emission_enabled = true
	_mat.emission_texture = viewport.get_texture()
	_mat.emission = Color.BLACK  # ADD operator: emission colour is added to the texture, so keep it black
	_mat.emission_energy_multiplier = energy
	_mat.roughness = 0.5
	_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	quad.material_override = _mat
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(quad)


func _label(parent: Control, font: Font, size: int, pos: Vector2, sz: Vector2) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.position = pos
	l.size = sz
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.clip_text = true
	parent.add_child(l)
	return l


func set_content(title: String, lines: Array, footer: String, accent: Color) -> void:
	title_label.text = title
	body_label.text = "\n".join(lines)
	footer_label.text = footer
	title_label.add_theme_color_override("font_color", accent)
	body_label.add_theme_color_override("font_color", Color(0.82, 0.9, 0.9))
	footer_label.add_theme_color_override("font_color", accent.darkened(0.2))
	accent_bar.color = accent
