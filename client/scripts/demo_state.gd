extends RefCounted

# One explicit demonstration frame; this resource defines no blackjack rules.
static func action_frame() -> Dictionary:
	return {
		"dealer": [{"rank": "6", "suit": "♠"}, {"face_down": true}],
		"left": [{"rank": "A", "suit": "♠"}, {"rank": "8", "suit": "♥"}],
		"right": [{"rank": "10", "suit": "♣"}, {"rank": "7", "suit": "♦"}],
		"player": [{"rank": "5", "suit": "♠"}, {"rank": "5", "suit": "♥"}],
		"points": "10点", "turn": "你的回合"
	}
