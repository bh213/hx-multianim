/** A category of a 3D check: its cases drawn exactly, and the share of its pixels drawn right. **/
typedef CheckResult = {
	grid:String,
	category:String,
	exact:Int,
	cases:Int,
	/** Per cent of pixels the same, rounded down to two decimals. **/
	pct:Float,
	?error:String,
}
