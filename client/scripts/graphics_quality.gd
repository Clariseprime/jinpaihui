extends RefCounted

static func apply(node: Node, options: Dictionary) -> void:
	var profile := {"detail": 20, "aa": int(options.get("msaa", 2)) > 0, "shadow_limit": 32}
	if node.has_method("set_render_options"):
		node.set_render_options(options)
	if node is Control:
		for state in ["panel", "normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
			if not node.has_theme_stylebox_override(state):
				continue
			var current: StyleBox = node.get_theme_stylebox(state)
			if not current is StyleBoxFlat:
				continue
			# Preserve the current skin, including changes made after the first pass.
			if current.corner_detail == profile.detail and current.anti_aliasing == profile.aa and current.shadow_size <= profile.shadow_limit:
				continue
			var style: StyleBoxFlat = current.duplicate()
			style.corner_detail = int(profile.detail)
			style.anti_aliasing = bool(profile.aa)
			style.shadow_size = mini(style.shadow_size, int(profile.shadow_limit))
			node.add_theme_stylebox_override(state, style)
	if node is Line2D:
		if not node.has_meta("quality_line_aa"):
			node.set_meta("quality_line_aa", node.antialiased)
		node.antialiased = bool(profile.aa) and bool(node.get_meta("quality_line_aa"))
	for child in node.get_children():
		apply(child, options)
