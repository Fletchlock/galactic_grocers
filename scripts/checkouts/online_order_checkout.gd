extends CheckoutBase
class_name OnlineOrderCheckout


func _get_checkout_grid() -> CartGrid:
	return $OrderGrid as CartGrid
