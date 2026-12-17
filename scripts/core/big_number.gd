class_name BigNumber
extends RefCounted

## Arbitrary-scale incremental idle economy number representation.
## Stores normalized base-10 scientific notation: value = mantissa * 10^exponent
## where either (mantissa == 0.0 and exponent == 0) or (1.0 <= abs(mantissa) < 10.0).
##
## Numerical precision notes:
## - Mantissa uses IEEE-754 double precision (~15-17 significant base-10 digits).
## - Exponent uses 64-bit signed integer (clamped to [-1_000_000_000, +1_000_000_000]),
##   supporting values vastly beyond int64 (~9.2e18) and float64 (~1.8e308).
## - When adding/subtracting two values whose exponents differ by > 16, the smaller
##   term falls below double mantissa precision and is absorbed cleanly without NaN/Inf.

const MAX_EXPONENT: int = 1000000000
const MIN_EXPONENT: int = -1000000000
const SIGNIFICANT_EXP_DIFF: int = 17
const LN10: float = 2.302585092994046

var mantissa: float = 0.0
var exponent: int = 0


func _init(p_mantissa: float = 0.0, p_exponent: int = 0) -> void:
	mantissa = p_mantissa
	exponent = p_exponent
	_normalize()


static func zero() -> BigNumber:
	return BigNumber.new(0.0, 0)


static func one() -> BigNumber:
	return BigNumber.new(1.0, 0)


static func from_int(v: int) -> BigNumber:
	if v == 0:
		return zero()
	return BigNumber.new(float(v), 0)


static func from_float(v: float) -> BigNumber:
	if is_nan(v) or is_inf(v) or v == 0.0:
		return zero()
	return BigNumber.new(v, 0)


static func from_sci(m: float, e: int) -> BigNumber:
	return BigNumber.new(m, e)


static func from_log10(log10_val: float) -> BigNumber:
	if is_nan(log10_val) or is_inf(log10_val):
		return zero()
	var exp_part: int = clampi(int(floor(log10_val)), MIN_EXPONENT, MAX_EXPONENT)
	var frac: float = log10_val - float(exp_part)
	var mant: float = pow(10.0, frac)
	return BigNumber.new(mant, exp_part)


static func from_dict(d: Dictionary) -> BigNumber:
	if d.is_empty():
		return zero()
	var m: float = float(d.get("m", d.get("mantissa", 0.0)))
	var e: int = int(d.get("e", d.get("exponent", 0)))
	return BigNumber.new(m, e)


static func from_variant(v: Variant) -> BigNumber:
	if v is BigNumber:
		return (v as BigNumber).clone()
	if v is Dictionary:
		return from_dict(v as Dictionary)
	if v is int:
		return from_int(int(v))
	if v is float:
		return from_float(float(v))
	if v is String:
		return parse_string(str(v))
	return zero()


static func parse_string(s: String) -> BigNumber:
	var trimmed: String = s.strip_edges()
	if trimmed.is_empty():
		return zero()
	var lower: String = trimmed.to_lower()
	if lower.contains("e"):
		var parts: PackedStringArray = lower.split("e", false, 1)
		if parts.size() == 2 and parts[0].is_valid_float() and parts[1].is_valid_int():
			return BigNumber.new(float(parts[0]), int(parts[1]))
	if trimmed.is_valid_float():
		return from_float(float(trimmed))
	return zero()


func clone() -> BigNumber:
	var c := BigNumber.new()
	c.mantissa = mantissa
	c.exponent = exponent
	return c


func to_dict() -> Dictionary:
	return {"m": mantissa, "e": exponent}


func is_zero() -> bool:
	return mantissa == 0.0


func is_negative() -> bool:
	return mantissa < 0.0


func is_positive() -> bool:
	return mantissa > 0.0


func abs_val() -> BigNumber:
	return BigNumber.new(absf(mantissa), exponent)


func negated() -> BigNumber:
	if is_zero():
		return zero()
	return BigNumber.new(-mantissa, exponent)


func _normalize() -> void:
	if is_nan(mantissa) or is_inf(mantissa) or absf(mantissa) < 1e-300:
		mantissa = 0.0
		exponent = 0
		return
	var sign_f: float = -1.0 if mantissa < 0.0 else 1.0
	var am: float = absf(mantissa)
	var shift: int = int(floor(log(am) / LN10))
	if shift != 0:
		am /= pow(10.0, float(shift))
		exponent = clampi(exponent + shift, MIN_EXPONENT, MAX_EXPONENT)
	# Correct any floating-point edge at 10.0 or < 1.0
	while am >= 10.0:
		am *= 0.1
		exponent = clampi(exponent + 1, MIN_EXPONENT, MAX_EXPONENT)
	while am < 1.0 and am > 0.0:
		am *= 10.0
		exponent = clampi(exponent - 1, MIN_EXPONENT, MAX_EXPONENT)
	if is_nan(am) or is_inf(am):
		mantissa = 0.0
		exponent = 0
		return
	mantissa = sign_f * am


func log10_val() -> float:
	if mantissa <= 0.0:
		return -1e30
	return float(exponent) + (log(mantissa) / LN10)


func cmp(other: BigNumber) -> int:
	if other == null:
		return 1 if is_positive() else (-1 if is_negative() else 0)
	if is_zero() and other.is_zero():
		return 0
	if mantissa > 0.0 and other.mantissa <= 0.0:
		return 1
	if mantissa < 0.0 and other.mantissa >= 0.0:
		return -1
	if mantissa == 0.0:
		return -1 if other.mantissa > 0.0 else 1

	var sign_dir: int = 1 if mantissa > 0.0 else -1
	if exponent != other.exponent:
		return sign_dir if exponent > other.exponent else -sign_dir
	var diff: float = absf(mantissa) - absf(other.mantissa)
	if absf(diff) <= 1e-12:
		return 0
	return sign_dir if diff > 0.0 else -sign_dir


func eq(other: BigNumber) -> bool:
	return cmp(other) == 0


func lt(other: BigNumber) -> bool:
	return cmp(other) < 0


func lte(other: BigNumber) -> bool:
	return cmp(other) <= 0


func gt(other: BigNumber) -> bool:
	return cmp(other) > 0


func gte(other: BigNumber) -> bool:
	return cmp(other) >= 0


func add(other: BigNumber) -> BigNumber:
	if other == null or other.is_zero():
		return clone()
	if is_zero():
		return other.clone()
	var diff: int = exponent - other.exponent
	if diff > SIGNIFICANT_EXP_DIFF:
		return clone()
	if diff < -SIGNIFICANT_EXP_DIFF:
		return other.clone()
	if diff >= 0:
		var scaled: float = other.mantissa * pow(10.0, float(-diff))
		var m_sum: float = mantissa + scaled
		if absf(m_sum) < 1e-13 * absf(mantissa):
			return zero()
		return BigNumber.new(m_sum, exponent)
	else:
		var scaled2: float = mantissa * pow(10.0, float(diff))
		var m_sum2: float = other.mantissa + scaled2
		if absf(m_sum2) < 1e-13 * absf(other.mantissa):
			return zero()
		return BigNumber.new(m_sum2, other.exponent)


func sub(other: BigNumber) -> BigNumber:
	if other == null or other.is_zero():
		return clone()
	return add(other.negated())


func sub_clamped_zero(other: BigNumber) -> BigNumber:
	var res: BigNumber = sub(other)
	return zero() if res.is_negative() else res


func mul(other: BigNumber) -> BigNumber:
	if other == null or is_zero() or other.is_zero():
		return zero()
	return BigNumber.new(mantissa * other.mantissa, clampi(exponent + other.exponent, MIN_EXPONENT, MAX_EXPONENT))


func mul_float(f: float) -> BigNumber:
	if is_zero() or is_nan(f) or is_inf(f) or f == 0.0:
		return zero()
	return mul(from_float(f))


func div(other: BigNumber) -> BigNumber:
	if other == null or other.is_zero() or is_zero():
		return zero()
	return BigNumber.new(mantissa / other.mantissa, clampi(exponent - other.exponent, MIN_EXPONENT, MAX_EXPONENT))


func div_float(f: float) -> BigNumber:
	if is_zero() or is_nan(f) or is_inf(f) or absf(f) < 1e-300:
		return zero()
	return div(from_float(f))


func pow_float(p: float) -> BigNumber:
	if is_nan(p) or is_inf(p):
		return zero()
	if p == 0.0:
		return one()
	if is_zero():
		return zero()
	if mantissa < 0.0:
		return zero()
	return from_log10(log10_val() * p)


static func pow10_mul(base_val: float, growth: float, power_steps: int) -> BigNumber:
	## Computes base_val * (growth ^ power_steps) accurately at arbitrarily huge power_steps (e.g. level 100,000!).
	if base_val <= 0.0 or growth <= 0.0 or is_nan(base_val) or is_nan(growth):
		return zero()
	if power_steps <= 0:
		return from_float(base_val)
	var lg: float = (log(base_val) + float(power_steps) * log(growth)) / LN10
	return from_log10(lg)


static func geometric_series_cost(first_cost: BigNumber, growth: float, count: int) -> BigNumber:
	## Exact O(1) cost of buying `count` consecutive upgrades with geometric growth `r`:
	##   total = first_cost * (r^count - 1) / (r - 1)
	if first_cost == null or first_cost.is_zero() or count <= 0:
		return zero()
	if count == 1 or absf(growth - 1.0) < 1e-9:
		return first_cost.mul_float(float(count))
	var r_pow_n: BigNumber = pow10_mul(1.0, growth, count)
	var num: BigNumber = r_pow_n.sub(one())
	return first_cost.mul(num).div_float(growth - 1.0)


static func max_affordable_count(first_cost: BigNumber, growth: float, budget: BigNumber, max_cap: int = 1000000) -> int:
	## Exact O(1) calculation of maximum affordable consecutive upgrades for `budget`:
	##   n = floor(log_r(1 + budget * (r - 1) / first_cost))
	if first_cost == null or first_cost.is_zero() or budget == null or budget.is_zero():
		return 0
	if budget.lt(first_cost):
		return 0
	if absf(growth - 1.0) < 1e-9:
		var ratio_f: float = budget.div(first_cost).to_float_clamped()
		return clampi(int(floor(ratio_f)), 0, max_cap)

	var term: BigNumber = budget.mul_float(growth - 1.0).div(first_cost).add(one())
	if term.lte(one()):
		return 1
	var log_term: float = term.log10_val()
	var log_r: float = log(growth) / LN10
	if log_r <= 0.0:
		return 1
	var n: int = clampi(int(floor(log_term / log_r)), 1, max_cap)
	# Verify exact boundary (+/- 1) against double precision rounding
	while n < max_cap and geometric_series_cost(first_cost, growth, n + 1).lte(budget):
		n += 1
	while n > 0 and geometric_series_cost(first_cost, growth, n).gt(budget):
		n -= 1
	return n


func to_float_clamped() -> float:
	if is_zero():
		return 0.0
	if exponent > 305:
		return 1e305 if mantissa > 0.0 else -1e305
	if exponent < -305:
		return 0.0
	return mantissa * pow(10.0, float(exponent))


func to_int_clamped() -> int:
	if is_zero():
		return 0
	if exponent >= 18:
		return 9000000000000000000 if mantissa > 0.0 else -9000000000000000000
	if exponent < -6:
		return 0
	return int(round(to_float_clamped()))


static func index_to_suffix(tier_index: int) -> String:
	## Pure bijective base-26 alphabetical suffix generator (zero fixed cap!):
	##  1 -> "a", 2 -> "b", ..., 26 -> "z",
	##  27 -> "aa", 28 -> "ab", ..., 52 -> "az", 53 -> "ba", ..., 702 -> "zz",
	##  703 -> "aaa", 704 -> "aab", ...
	if tier_index <= 0:
		return ""
	var n: int = tier_index
	var chars: PackedStringArray = []
	while n > 0:
		n -= 1
		var rem: int = n % 26
		chars.append(String.chr(97 + rem))
		n = int(n / 26)
	chars.reverse()
	return "".join(chars)


func format(decimals: int = 2) -> String:
	## Consistent alphabetical suffix formatter:
	##  < 1,000 -> plain integer (e.g. "0", "500", "999")
	##  1,000 -> "1a", 1,500 -> "1.5a", 1,000,000 -> "1b", 10^78 -> "1z", 10^81 -> "1aa"
	##  Handles rounding rollover cleanly (e.g. 999.999z -> "1aa").
	if is_zero():
		return "0"
	var neg: String = "-" if is_negative() else ""
	var a: BigNumber = abs_val()
	if a.exponent < 0:
		if a.exponent == -1 and a.mantissa >= 5.0:
			return neg + "1"
		return "0"
	if a.exponent < 3:
		var rounded_int: int = int(round(a.to_float_clamped()))
		if rounded_int >= 1000:
			return neg + "1a"
		return "%s%d" % [neg, rounded_int]

	var tier: int = int(floor(float(a.exponent) / 3.0))
	var rem_exp: int = a.exponent - tier * 3
	var scaled: float = a.mantissa * pow(10.0, float(rem_exp))

	var dec: int = clampi(decimals, 0, 3)
	if scaled >= 100.0:
		dec = mini(dec, 1)
	elif scaled >= 10.0:
		dec = mini(dec, 2)

	var factor: float = pow(10.0, float(dec))
	var rounded: float = round(scaled * factor) / factor
	if rounded >= 1000.0:
		rounded /= 1000.0
		tier += 1

	var num_str: String = _trim_trailing_zeros(rounded, dec)
	return "%s%s%s" % [neg, num_str, index_to_suffix(tier)]


func format_rate(decimals: int = 1) -> String:
	## Formats income-per-second values cleanly (supports fractional <1000 rates like "4.5/s" and big rates like "1.25a/s").
	if is_zero():
		return "0/s"
	var neg: String = "-" if is_negative() else ""
	var a: BigNumber = abs_val()
	if a.exponent < 3:
		var v: float = a.to_float_clamped()
		if v >= 999.95:
			return neg + "1a/s"
		var dec_r: int = 1 if v < 100.0 else 0
		return "%s%s/s" % [neg, _trim_trailing_zeros(v, dec_r)]
	return format(maxi(decimals, 2)) + "/s"


static func format_value(v: Variant, decimals: int = 2) -> String:
	return from_variant(v).format(decimals)


static func _trim_trailing_zeros(val: float, max_dec: int) -> String:
	if max_dec <= 0:
		return "%d" % int(round(val))
	var fmt: String = "%." + str(max_dec) + "f"
	var s: String = fmt % val
	if s.contains("."):
		while s.ends_with("0"):
			s = s.left(s.length() - 1)
		if s.ends_with("."):
			s = s.left(s.length() - 1)
	return s
