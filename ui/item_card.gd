class_name ItemCard
extends PanelContainer
## One card of the inventory (I): a panel that can be double-clicked, dragged,
## dropped on, and that shows its own tooltip instead of plain text. What each
## of those does is the InventoryPanel's business (the Callables); an unset one
## does nothing. Client only.

signal double_clicked

## () -> Variant: what a drag of this card carries (null = can't be dragged).
var drag_data: Callable
## () -> Control: what follows the mouse while it's dragged.
var drag_preview: Callable
## (data: Variant) -> bool, and (data: Variant) -> void.
var can_drop: Callable
var drop: Callable
## () -> Control: the tooltip's content (tooltip_text must not be empty).
var tooltip: Callable


func _gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click and click.button_index == MOUSE_BUTTON_LEFT and click.double_click and click.pressed:
		accept_event()
		double_clicked.emit()


func _get_drag_data(_at: Vector2) -> Variant:
	var data: Variant = drag_data.call() if drag_data.is_valid() else null
	if data != null and drag_preview.is_valid():
		set_drag_preview(drag_preview.call())
	return data


func _can_drop_data(_at: Vector2, data: Variant) -> bool:
	return can_drop.is_valid() and can_drop.call(data)


func _drop_data(_at: Vector2, data: Variant) -> void:
	if drop.is_valid():
		drop.call(data)


func _make_custom_tooltip(_text: String) -> Object:
	return tooltip.call() if tooltip.is_valid() else null
