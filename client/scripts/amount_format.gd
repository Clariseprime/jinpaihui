extends RefCounted

static func number(value: int) -> String:
	var raw := str(absi(value))
	var result := ""
	for i in raw.length():
		if i > 0 and (raw.length() - i) % 3 == 0: result += ","
		result += raw[i]
	return ("-" if value < 0 else "") + result
