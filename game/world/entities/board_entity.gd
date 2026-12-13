extends Node3D
## The Bluenight public board — a visible world response to the relay state.

var screen: ScreenDisplay


func setup(_d: Dictionary, k: KitBuilder) -> void:
	k.box(Vector3(0, 0, -0.03), Vector3(1.78, 1.04, 0.05), "metal_dark", false, self)
	screen = ScreenDisplay.new()
	add_child(screen)
	screen.setup(Vector2(1.66, 0.93), Vector2i(800, 450), 1.3)
	WorldState.state_changed.connect(_refresh)
	_refresh()


func _refresh() -> void:
	var s := WorldState.state
	if s.network.is_restored(GameState.RELAY_ID):
		screen.set_content("CIVIC EXCHANGE · PUBLIC BOARD", [
			"Clinic queue ........ 14 waiting · next: block 7",
			"Rain advisory ....... moderate acidity · cover skin",
			"Rent ledger ......... synced 2 min ago",
			"Water point ......... open until 23:00",
			"Notice: relay VELA-07 restored — thank you, Vela St"], "relay VELA-07 online", Color(0.42, 0.88, 0.82))
	else:
		screen.set_content("CIVIC EXCHANGE · PUBLIC BOARD", [
			"SERVICE INTERRUPTED",
			"Relay VELA-07 not carrying public traffic.",
			"Clinic queue: paper list at the counter.",
			"Ask Naledi for updates."], "last sync: 2 days ago", Color(0.95, 0.68, 0.22))
