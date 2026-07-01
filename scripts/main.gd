extends Node2D

@onready var city: Node = get_node_or_null("City")
@onready var info_label: Label = get_node_or_null("UI/Panel/Margin/VBox/InfoLabel")
@onready var stats_label: Label = get_node_or_null("UI/Panel/Margin/VBox/StatsLabel")

func _ready() -> void:
	if info_label:
		info_label.text = "UI ready. Checking city runtime..."
	if stats_label:
		stats_label.text = "Bootstrapping..."
	_update_ui_from_city()

func _process(_delta: float) -> void:
	_update_ui_from_city()

func _on_city_state_changed(ui_state: Dictionary) -> void:
	if info_label:
		info_label.text = ui_state.get("help", "")
	if stats_label:
		stats_label.text = ui_state.get("stats", "")

func _update_ui_from_city() -> void:
	if city == null:
		if info_label:
			info_label.text = "City node not found."
		if stats_label:
			stats_label.text = "Check scenes/Main.tscn child node name: City"
		return
	if city.has_method("get_ui_state"):
		_on_city_state_changed(city.call("get_ui_state"))
	else:
		if info_label:
			info_label.text = "City script not loaded."
		if stats_label:
			stats_label.text = "Check res://scripts/city.gd for parse/runtime errors"
