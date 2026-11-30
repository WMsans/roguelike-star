extends ChTest

# Task 12: the shop screen. The routing methods are the seam the card and bar signals call, so every
# test drives them rather than reaching into a private render step. A stage is forced by writing the
# phase's picked state and items, which keeps the test off the run's RNG.
# CONTRACT: every test_* ends with _complete() because the runner counts that as the completion marker.

func _screen(seed := 7) -> ChShopScreen:
	var catalog := ChCatalog.load_default()
	var run := ChRun.start(seed, catalog)
	var screen := ChShopScreen.new()
	# Added before setup: the screen and the bar anchor themselves to the viewport on _ready, so their
	# rects are final and the bar's slots are at their real screen points.
	_parent().add_child(screen)
	screen.setup(run, catalog)
	return screen


func _force_shop(screen: ChShopScreen, id := &"roller", price := 2) -> void:
	# A shop stage with one real card, so the price and rarity in the assertions are the phase's own.
	screen.phase.picked = {&"kind": &"shop", &"theme": &"weapon", &"resource": &""}
	screen.phase.items.clear()
	screen.phase.items.append({
		&"id": id,
		&"is_body": false,
		&"rarity": &"common",
		&"price": price,
		&"taken": false,
	})
	screen._render_stage()


func _shelf_part_cards(screen: ChShopScreen) -> Array[ChCard]:
	# The item cards on the shelf, in the order the row lays them out.
	var cards: Array[ChCard] = []
	for child in screen.stage_view.get_children():
		if child is ChPartCard:
			cards.append(child)
	return cards


func _shelf_part_ids(screen: ChShopScreen) -> Array[StringName]:
	var ids: Array[StringName] = []
	for card in _shelf_part_cards(screen):
		ids.append((card as ChPartCard).def.id)
	return ids

func _stage_item_cards(screen: ChShopScreen) -> Array[ChCard]:
	# Every item-card face on the stage, whatever card class it is drawn with.
	var cards: Array[ChCard] = []
	for child in screen.stage_view.get_children():
		if child is ChCard:
			cards.append(child)
	return cards

func _force_pack(screen: ChShopScreen) -> void:
	# A pack stage with three real parts, so the take rule is the phase's own.
	screen.phase.picked = {&"kind": &"pack", &"theme": &"weapon", &"resource": &""}
	screen.phase.items.clear()
	for id in [&"roller", &"strut", &"rocket_pod"]:
		screen.phase.items.append({
			&"id": id,
			&"is_body": false,
			&"rarity": &"common",
			&"price": 0,
			&"taken": false,
		})
	screen._render_stage()


func _bar_global(screen: ChShopScreen, rect: Rect2) -> Vector2:
	return screen.bar.get_global_transform_with_canvas() * rect.get_center()


func _free_path(screen: ChShopScreen) -> Array[int]:
	var body: ChBodyDef = screen.catalog.body(screen.run.layout.body_id)
	for index in body.slots.size():
		if not screen.run.layout.slots.has(index):
			var path: Array[int] = [index]
			return path
	return []


func _collect_labels(node: Node, into: Array[Label]) -> void:
	for child in node.get_children():
		if child is Label:
			into.append(child)
		_collect_labels(child, into)


func _under_card(label: Label) -> bool:
	var node := label.get_parent()
	while node != null:
		if node is ChCard:
			return true
		node = node.get_parent()
	return false


func _under_tooltip(label: Label) -> bool:
	var node := label.get_parent()
	while node != null:
		if node is ChPartTooltip:
			return true
		node = node.get_parent()
	return false


func test_drag_buy() -> void:
	var screen := _screen()
	_force_shop(screen)
	var gold_before := screen.run.gold
	var price: int = screen.phase.items[0][&"price"]
	screen._on_item_dropped(0, _bar_global(screen, screen.bar._slots[0]))
	assert_eq(screen.run.gold, gold_before - price, "the drop on a slot pays the price")
	assert_true(screen.run.inventory.part_ids.has(&"roller"), "and the part is carried")
	assert_true(screen.phase.items[0][&"taken"], "the item is taken")
	_complete()


func test_drop_item_elsewhere_does_nothing() -> void:
	var screen := _screen()
	_force_shop(screen)
	var gold_before := screen.run.gold
	var carried_before := screen.run.inventory.part_ids.size()
	screen._on_item_dropped(0, Vector2(40, 40))
	assert_eq(screen.run.gold, gold_before, "a drop off the bar buys nothing")
	assert_eq(screen.run.inventory.part_ids.size(), carried_before, "and adds no part")
	assert_true(not screen.phase.items[0][&"taken"], "the item is still on the shelf")
	_complete()


func test_bought_card_leaves_the_shelf() -> void:
	var screen := _screen()
	# Two real cards, so the survivor's phase index is not its shelf position after the reflow.
	screen.phase.picked = {&"kind": &"shop", &"theme": &"weapon", &"resource": &""}
	screen.phase.items.clear()
	for id in [&"roller", &"strut"]:
		screen.phase.items.append({
			&"id": id,
			&"is_body": false,
			&"rarity": &"common",
			&"price": ChPrices.price(&"common"),
			&"taken": false,
		})
	screen._render_stage()
	var both: Array[StringName] = [&"roller", &"strut"]
	assert_eq(_shelf_part_ids(screen), both, "both cards start on the shelf")
	var price: int = screen.phase.items[0][&"price"]
	var gold_before := screen.run.gold
	var bought: ChCard = _shelf_part_cards(screen)[0]

	screen._on_item_clicked(0)
	assert_true(screen.phase.items[0][&"taken"], "the first card is bought")
	assert_eq(screen.run.gold, gold_before - price, "and its price is paid")
	var survivor: Array[StringName] = [&"strut"]
	assert_eq(_shelf_part_ids(screen), survivor, "the bought card leaves the shelf")
	assert_true(not bought.is_inside_tree(), "and its face is gone from the stage")

	# A second press where that card was is not a second buy.
	var gold_after := screen.run.gold
	screen._on_item_clicked(0)
	assert_eq(screen.run.gold, gold_after, "a second press on the taken card spends nothing")
	assert_eq(screen.run.inventory.part_ids.count(&"roller"), 1, "and adds no second wheel")

	# The surviving card is now first on the shelf but is still phase item 1, so it buys the strut.
	_shelf_part_cards(screen)[0].clicked.emit()
	assert_true(screen.phase.items[1][&"taken"], "the shifted card buys its own item")
	assert_true(screen.run.inventory.part_ids.has(&"strut"), "the strut is carried")
	assert_eq(screen.run.gold, gold_after - int(screen.phase.items[1][&"price"]),
		"and pays its own price")
	assert_true(_shelf_part_ids(screen).is_empty(), "the bought shelf is empty")
	_complete()


func test_pack_take_clears_the_shelf() -> void:
	var screen := _screen()
	_force_pack(screen)
	assert_eq(_stage_item_cards(screen).size(), 3, "the pack offers three cards")
	var carried_before := screen.run.inventory.part_ids.size()

	screen._on_item_clicked(0)
	assert_true(screen.phase.items[0][&"taken"], "the first card is taken")
	assert_eq(screen.run.inventory.part_ids.size(), carried_before + 1,
		"the pack grants one part")
	assert_true(_stage_item_cards(screen).is_empty(), "a spent pack leaves no card on the shelf")
	assert_eq(screen.stage_rect.size, Vector2.ZERO, "and no stage panel frames the empty row")

	# Nothing is left on the shelf to click, and a further take spends nothing and adds nothing.
	var gold_after := screen.run.gold
	var carried_after := screen.run.inventory.part_ids.size()
	screen._on_item_clicked(1)
	screen._on_item_clicked(2)
	assert_eq(screen.run.gold, gold_after, "a further take spends nothing")
	assert_eq(screen.run.inventory.part_ids.size(), carried_after, "and adds no part")
	_complete()


func test_bar_to_sell() -> void:
	var screen := _screen()
	assert_true(screen.run.inventory.add(&"roller"), "the wheel fits")
	screen.bar.refresh()
	var gold_before := screen.run.gold
	var carried_before := screen.run.inventory.part_ids.size()
	var value := ChPrices.sell_value(screen.catalog.part(&"roller").rarity)
	screen._on_bar_dropped(0, _bar_global(screen, screen.bar._sell))
	assert_eq(screen.run.gold, gold_before + value, "SELL pays the part's sell value")
	assert_eq(screen.run.inventory.part_ids.size(), carried_before - 1,
		"and the inventory shrinks")
	_complete()


func test_bar_reorder() -> void:
	var screen := _screen()
	for id in [&"roller", &"strut", &"rocket_pod"]:
		assert_true(screen.run.inventory.add(id), "%s fits" % [id])
	screen.bar.refresh()
	screen._on_bar_dropped(0, _bar_global(screen, screen.bar._slots[2]))
	var expected: Array[StringName] = [&"strut", &"rocket_pod", &"roller"]
	assert_eq(screen.run.inventory.part_ids, expected,
		"dropping the first card on slot 2 moves it behind the other two")
	_complete()


func test_bar_to_pit_mounts() -> void:
	var screen := _screen()
	assert_true(screen.run.inventory.add(&"strut"), "the strut fits")
	screen.bar.refresh()
	screen._on_toggle()
	assert_true(screen.garage.visible, "the garage is shown")
	var path := _free_path(screen)
	assert_true(not path.is_empty(), "the starting build leaves a free slot")
	var at: Vector2 = screen.garage.get_global_transform_with_canvas() \
		* screen.garage.screen_of(path)
	screen._on_bar_dropped(0, at)
	assert_true(screen.run.layout.get_node(path) != null, "the part is mounted in the free slot")
	assert_eq(screen.run.inventory.part_ids.size(), 0, "and left the inventory")
	_complete()


func test_bar_click_holds_the_copy_it_names() -> void:
	# The bar clicks a card by index, so the hold it starts names that copy: with two carried copies of
	# one id, the pit gets the second one's state and the first copy stays carried, untouched.
	var screen := _screen()
	assert_true(screen.run.inventory.add(&"scrap_cannon", {&"damage_bonus": 10}), "the first copy")
	assert_true(screen.run.inventory.add(&"scrap_cannon", {&"damage_bonus": 20}), "the second copy")
	screen.bar.refresh()
	screen._on_toggle()
	var path := _free_path(screen)
	assert_true(not path.is_empty(), "the starting build leaves a free slot")
	screen._on_bar_clicked(1)
	screen.garage.click_pit(screen.garage.screen_of(path))
	assert_eq(int(screen.run.layout.get_node(path).state.get(&"damage_bonus", 0)), 20,
		"the second copy's state mounted")
	assert_eq(screen.run.inventory.part_ids.size(), 1, "one copy is still carried")
	assert_eq(int(screen.run.inventory.states[0].get(&"damage_bonus", 0)), 10,
		"and it is the first copy, untouched")
	_complete()


func test_toggle_keeps_stage() -> void:
	var screen := _screen()
	screen._on_option_clicked(0)
	assert_true(not screen.phase.picked.is_empty(), "the option committed the stage")
	var stage := screen.phase.stage
	var items: Array[Dictionary] = screen.phase.items.duplicate(true)
	screen._on_toggle()
	screen._on_toggle()
	assert_eq(screen.phase.stage, stage, "the toggle leaves the stage alone")
	assert_eq(screen.phase.items, items, "and the items exactly as they were")
	assert_true(screen.stage_view.visible, "the shop is showing again")
	assert_true(not screen.garage.visible, "and the garage hidden")
	_complete()


func test_toggle_is_above_the_garage() -> void:
	# The garage is a full-rect Control inside middle, and a Control eats the click of whatever is drawn
	# under it: a toggle added before middle is dead in the one view it exists to leave.
	var screen := _screen()
	assert_true(screen.toggle.get_index() > screen.middle.get_index(),
		"the toggle is the later sibling, so a click on it is the toggle's")
	_complete()


func test_next_to_fight() -> void:
	var screen := _screen()
	var fights: Array = []
	screen.fight_requested.connect(func() -> void: fights.append(true))
	screen._on_next()
	screen._on_next()
	screen._on_next()
	assert_eq(screen.next_button.text, "Fight", "after stage four the button reads Fight")
	assert_eq(fights.size(), 0, "and nothing has asked for a fight yet")
	screen._on_next()
	assert_eq(fights.size(), 1, "the fourth press asks for the fight")
	_complete()


func test_shelf_drag_highlights_the_bar_without_a_price() -> void:
	# Finding 2: a shelf card's drag was wired to nothing, so the accepting zones never rimmed. A shop
	# item is bought, never sold back, so SELL must stay unrimmed and its label unpriced.
	var screen := _screen()
	_force_shop(screen)
	var card: ChCard = _shelf_part_cards(screen)[0]
	var p := card.get_global_transform_with_canvas() * (card.size * 0.5)
	card.press(p)
	card.move(p + Vector2(0, 10))
	assert_true(card.dragging, "10 px past the grab is a drag")
	assert_true(screen.bar._highlighted, "the bar's accepting zones are rimmed")
	assert_eq(screen.bar.sell_label.text, "SELL", "and SELL offers no price for a shop item")
	card.release(p + Vector2(0, 10))
	assert_true(not screen.bar._highlighted, "the release clears the rims")
	_complete()


func test_shelf_hover_shows_the_part_tooltip() -> void:
	# Finding 3: a part on offer had no readable name, cost or bullets after the strip became the bar.
	var screen := _screen()
	_force_shop(screen)
	var card: ChCard = _shelf_part_cards(screen)[0]
	card.mouse_entered.emit()
	assert_true(screen.tooltip.visible, "hovering a shelf card shows its part")
	assert_eq(screen.tooltip.def.id, &"roller", "with the card's own part")
	card.mouse_exited.emit()
	assert_true(not screen.tooltip.visible, "and leaving it hides the tooltip")
	_complete()


func test_option_hover_explains_shop_and_pack() -> void:
	# Hovering a shop or pack option says how that stage works; a resource card needs no hint.
	var screen := _screen()
	screen.phase.options.clear()
	screen.phase.options.append({&"kind": &"shop", &"theme": &"weapon", &"resource": &""})
	screen.phase.options.append({&"kind": &"pack", &"theme": &"fire", &"resource": &""})
	screen.phase.options.append({&"kind": &"resource", &"theme": &"", &"resource": &"gold"})
	screen._render_stage()
	var cards := screen._option_cards
	cards[0].mouse_entered.emit()
	assert_true(screen.tooltip.visible, "hovering a shop option shows a hint")
	assert_eq(screen.tooltip.name_label().text, "Weapon shop", "titled with the option")
	assert_true(screen.tooltip.bullets_label().bbcode.contains("Buy as many"),
		"and says each card is bought at its price")
	cards[0].mouse_exited.emit()
	assert_true(not screen.tooltip.visible, "leaving it hides the hint")
	cards[1].mouse_entered.emit()
	assert_eq(screen.tooltip.name_label().text, "Fire pack", "a pack option is titled too")
	assert_true(screen.tooltip.bullets_label().bbcode.contains("take ONE"),
		"and says only one card is taken")
	cards[1].mouse_exited.emit()
	cards[2].mouse_entered.emit()
	assert_true(not screen.tooltip.visible, "a resource option shows no hint")
	_complete()


func test_shop_options_outnumber_packs() -> void:
	# Most theme cards are shops: packs are the rarer pick.
	var shops := 0
	var packs := 0
	for seed in 30:
		var catalog := ChCatalog.load_default()
		var phase := ChShopPhase.new(ChRun.start(seed, catalog), catalog)
		while not phase.done():
			for option in phase.options:
				if option[&"kind"] == &"shop":
					shops += 1
				elif option[&"kind"] == &"pack":
					packs += 1
			phase.next()
	assert_true(packs > 0, "packs still appear")
	assert_true(shops > packs * 2, "and shops appear far more often (%d shops, %d packs)" % [shops, packs])
	_complete()


func test_minimal_hud() -> void:
	var screen := _screen()
	var labels: Array[Label] = []
	_collect_labels(screen, labels)
	var kept: Array[Label] = []
	for label in labels:
		if _under_card(label) or _under_tooltip(label):
			continue
		kept.append(label)
	assert_eq(kept.size(), 2, "the chrome has exactly two labels")
	assert_true(kept.has(screen.gold_label), "the gold readout is one")
	assert_true(kept.has(screen.bar.sell_label), "and the bar's sell label the other")
	_complete()


func test_shop_chrome_lets_clicks_through() -> void:
	var screen := _screen()
	assert_eq(screen.stage_panel.mouse_filter, Control.MOUSE_FILTER_IGNORE, "clicks reach the shelf")
	assert_true(screen.stage_rect.size.x > 0.0, "the panel spans the stage row")
	assert_eq(screen.next_button.theme_type_variation, &"GoButton")
	screen._on_toggle()
	assert_true(not screen.stage_panel.is_visible_in_tree(), "the panel and plaque go with the shop view")
	_complete()


func _force_body_shop(screen: ChShopScreen, id := &"dozer", rarity := &"uncommon") -> void:
	# A body stage with one real card: the price and rarity are the phase's own rule, not a literal.
	screen.phase.picked = {&"kind": &"shop", &"theme": &"body", &"resource": &""}
	screen.phase.items.clear()
	screen.phase.items.append({
		&"id": id,
		&"is_body": true,
		&"rarity": rarity,
		&"price": ChPrices.price(rarity),
		&"taken": false,
	})
	screen._render_stage()


func test_buying_a_body_carries_it() -> void:
	# A body is bought into the inventory like a part: the chariot keeps the body it has until the
	# player swaps the new one in from the bar.
	var screen := _screen()
	_force_body_shop(screen)
	var gold_before := screen.run.gold
	var price: int = screen.phase.items[0][&"price"]
	screen._on_item_clicked(0)
	assert_eq(screen.run.gold, gold_before - price, "the body's price is paid")
	assert_true(screen.run.inventory.has(&"dozer"), "and the body is carried")
	assert_eq(screen.run.layout.body_id, &"cutter", "the chariot keeps its body")
	assert_eq(screen.bar._cards.size(), 1, "the bought body has a card in the bar")
	assert_true(ChInventoryBar.id_of(screen.bar._cards[0]) == &"dozer", "which is the body itself")
	_complete()


func test_body_dropped_on_the_hull_swaps_and_the_old_body_comes_home() -> void:
	# The one body drop zone is the hull, and the swap is the phase's rule: the old body is not sold,
	# it goes into the slot the new body left.
	var screen := _screen()
	_force_body_shop(screen)
	screen._on_item_clicked(0)
	screen._on_toggle()  # the garage is the view the build is edited in
	assert_true(screen.garage.visible, "the garage is showing")
	var at := screen.garage.get_global_transform_with_canvas() * ChGarage.CHARIOT_AT
	screen._on_bar_dropped(0, at)
	assert_eq(screen.run.layout.body_id, &"dozer", "the dropped body goes on the hull")
	assert_true(screen.run.inventory.has(&"cutter"), "the Cutter it replaced is carried")
	assert_eq(screen.bar._cards.size(), 1, "the bar shows the body that came home")
	assert_true(ChInventoryBar.id_of(screen.bar._cards[0]) == &"cutter", "which is the Cutter")
	assert_eq(screen.garage.hull_piece().body_def.id, &"dozer", "and the pit draws the new hull")
	_complete()


func test_body_dropped_off_the_hull_stays_carried() -> void:
	var screen := _screen()
	_force_body_shop(screen)
	screen._on_item_clicked(0)
	screen._on_toggle()
	screen._on_bar_dropped(0, Vector2(40, 40))
	assert_eq(screen.run.layout.body_id, &"cutter", "a drop on sand swaps nothing")
	assert_true(screen.run.inventory.has(&"dozer"), "and the body is still carried")
	_complete()


func test_held_body_click_on_the_hull_swaps_it() -> void:
	# The bar's click puts the body in hand, and the pit hands the hull click to the screen: the same
	# swap as the drag, through the click path.
	var screen := _screen()
	_force_body_shop(screen)
	screen._on_item_clicked(0)
	screen._on_toggle()
	screen._on_bar_clicked(0)
	assert_eq(screen.garage.held_id, &"dozer", "the click puts the carried body in hand")
	screen.garage.click_pit(ChGarage.CHARIOT_AT)
	assert_eq(screen.run.layout.body_id, &"dozer", "a click on the hull swaps it in")
	assert_true(screen.run.inventory.has(&"cutter"), "and the Cutter comes home")
	assert_eq(screen.garage.held_id, &"", "the hold is cleared")
	_complete()


func test_body_shelf_card_buys_once() -> void:
	# The shelf card's own click is wired once: ChBodyCard connects the handler in its constructor, so
	# a second connect at the screen would buy the body and then shake it as already taken.
	var screen := _screen()
	_force_body_shop(screen)
	var cards := _stage_item_cards(screen)
	assert_eq(cards.size(), 1, "the body is the stage's one card")
	var gold_before := screen.run.gold
	cards[0].clicked.emit()
	assert_eq(screen.run.gold, gold_before - ChPrices.price(&"uncommon"), "one click pays one price")
	assert_eq(screen.run.inventory.part_ids.count(&"dozer"), 1, "and buys one body")
	assert_true(screen.phase.items[0][&"taken"], "so the card is spent")
	_complete()


func test_garage_bar_drag_morphs_to_part_in_pit_and_back_in_bar() -> void:
	var screen := _screen()
	screen.run.inventory.add(&"roller")
	screen.bar.refresh()
	screen._on_toggle()
	var card := screen.bar.card_at(0)
	var start := screen.bar.slot_global_center(0)
	var in_bar := screen.bar.slot_global_center(1)
	var in_pit := Vector2(640.0, 250.0)
	card.press(start)
	card.move(in_bar)
	assert_true(not card.hide_face, "dragging inside the bar keeps the card face")
	assert_eq(screen.garage.drag_preview_id, &"", "no pit preview while over the bar")
	card.move(in_pit)
	assert_true(card.hide_face, "dragging out of the bar hides the card face")
	assert_eq(screen.garage.drag_preview_id, &"roller", "garage previews the part itself")
	card.move(in_bar)
	assert_true(not card.hide_face, "pulling back over the bar restores the card face")
	assert_eq(screen.garage.drag_preview_id, &"", "and clears the pit preview")
	card.release(in_bar)
	_complete()


func test_garage_bar_drag_miss_restores_card_and_clears_preview() -> void:
	var screen := _screen()
	screen.run.inventory.add(&"roller")
	screen.bar.refresh()
	screen._on_toggle()
	var card := screen.bar.card_at(0)
	var start := screen.bar.slot_global_center(0)
	var sand := Vector2(40.0, 40.0)
	card.press(start)
	card.move(sand)
	assert_true(card.hide_face)
	assert_eq(screen.garage.drag_preview_id, &"roller")
	card.release(sand)
	assert_true(not card.hide_face, "missed drop restores the card face so it glides home visibly")
	assert_eq(screen.garage.drag_preview_id, &"", "missed drop clears the pit preview")
	assert_true(screen.run.inventory.has(&"roller"), "part stays in inventory")
	_complete()


func test_garage_bar_drag_stays_card_in_shop_view() -> void:
	var screen := _screen()
	screen.run.inventory.add(&"roller")
	screen.bar.refresh()
	var card := screen.bar.card_at(0)
	var start := screen.bar.slot_global_center(0)
	var above_bar := Vector2(640.0, 250.0)
	card.press(start)
	card.move(above_bar)
	assert_true(not card.hide_face, "dragging above the bar in shop view keeps the card face")
	assert_eq(screen.garage.drag_preview_id, &"", "garage preview stays off while garage is hidden")
	card.release(above_bar)
	_complete()


func test_lift_launches_flying_piece_and_reveals_card_on_landing() -> void:
	var screen := _screen()
	screen.run.layout.slots.clear()
	screen.run.inventory.part_ids.clear()
	screen.run.inventory.states.clear()
	screen.run.inventory.add(&"strut")
	screen.run.inventory.add(&"roller")
	screen.bar.refresh()
	screen.garage.refresh()
	screen._on_toggle()
	assert_true(screen.garage.drop_part(&"strut", [1]))
	assert_true(screen.garage.drop_part(&"roller", [1, 0]))
	assert_true(screen.garage.lift([1]))
	assert_eq(screen._flight_layer.get_child_count(), 2, "both lifted branch pieces fly to the bar")
	assert_true(screen.bar.card_at(0).hide_face, "first card waits hidden until its flying piece lands")
	assert_true(screen.bar.card_at(1).hide_face, "second card waits hidden until its flying piece lands")
	await Engine.get_main_loop().create_timer(
		ChShopScreen.FLIGHT_DURATION + ChShopScreen.FLIGHT_STAGGER + 0.12).timeout
	assert_eq(screen._flight_layer.get_child_count(), 0, "flying pieces free on landing")
	assert_true(not screen.bar.card_at(0).hide_face, "first card revealed on landing")
	assert_true(not screen.bar.card_at(1).hide_face, "second card revealed on landing")
	_complete()
