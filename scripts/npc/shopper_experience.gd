class_name ShopperExperience
extends RefCounted


signal reaction_requested(reaction: Reaction)

# Matches the sprite sheet in reading order.
enum Reaction { NONE = -1, HAPPY, DISAPPOINTED, ANNOYED, IMPATIENT }


const MIN_RATING: float = 0.0
const MAX_RATING: float = 5.0
const DEFAULT_RATING: float = 2.5

# Experience adjustments
const OUT_OF_STOCK_PENALTY: float = 0.3
const ALL_ITEMS_FOUND_BONUS: float = 0.3
const CHECKOUT_BELL_PENALTY: float = 0.1
const SPILL_PENALTY: float = 0.2


var _initial_rating: float
var rating: float = DEFAULT_RATING
var events: Array[String] = []
var submitted: bool = false


func _init(starting_rating: float = DEFAULT_RATING) -> void:
	rating = _normalize_rating(starting_rating)
	_initial_rating = rating


func react_at_checkout() -> void:
	if not submitted and rating > _initial_rating:
		reaction_requested.emit(Reaction.HAPPY)


func change_rating(
	amount: float,
	reason: String,
	reaction: Reaction = Reaction.NONE
) -> void:
	if submitted:
		return

	var previous_rating: float = rating
	rating = _normalize_rating(rating + amount)

	# Shoppers can still react at the rating limits.
	if reaction != Reaction.NONE:
		reaction_requested.emit(reaction)

	if is_equal_approx(previous_rating, rating):
		return

	events.append("%s: %+.1f" % [reason, rating - previous_rating])


func increase(
	amount: float,
	reason: String,
	reaction: Reaction = Reaction.NONE
) -> void:
	change_rating(absf(amount), reason, reaction)


func decrease(
	amount: float,
	reason: String,
	reaction: Reaction = Reaction.NONE
) -> void:
	change_rating(-absf(amount), reason, reaction)


func _normalize_rating(value: float) -> float:
	return roundf(clampf(value, MIN_RATING, MAX_RATING) * 10.0) / 10.0
