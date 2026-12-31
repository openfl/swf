package swf.video;

/**
	The codes of ITU-T H.263, each as its bits and how many there are, one after the other. The place in a table is what the code stands for.
**/
#if !openfl_debug
@:fileXml('tags="haxe,release"')
@:noDebug
#end
class SorensonTables
{
	// The type of a macroblock and which of its chroma blocks have coefficients, in a key frame: type 3 or 4 (with
	// another quantizer), times 4, plus the blocks. The last one is only there to fill space (table 7).
	public static var KEY_TYPES:Array<Int> = [
		1, 1, 1, 3, 2, 3, 3, 3,
		1, 4, 1, 6, 2, 6, 3, 6,
		1, 9
	];

	// The same in other frames, for the types 0 to 4 (table 8)
	public static var TYPES:Array<Int> = [
		1, 1, 3, 4, 2, 4, 5, 6,
		3, 3, 7, 7, 6, 7, 5, 9,
		2, 3, 5, 7, 4, 7, 5, 8,
		3, 5, 4, 8, 3, 8, 3, 7,
		4, 6, 4, 9, 3, 9, 2, 9,
		1, 9
	];

	// Which luma blocks have coefficients. Outside of key macroblocks it is the opposite (table 13).
	public static var BLOCKS:Array<Int> = [
		3, 4, 5, 5, 4, 5, 9, 4,
		3, 5, 7, 4, 2, 6, 11, 4,
		2, 5, 3, 6, 5, 4, 10, 4,
		4, 4, 8, 4, 6, 4, 3, 2
	];

	// How far a vector is from the one foreseen, in half pixels. A sign follows all but the first (table 14).
	public static var VECTORS:Array<Int> = [
		1, 1, 1, 2, 1, 3, 1, 4,
		3, 6, 5, 7, 4, 7, 3, 7,
		11, 9, 10, 9, 9, 9, 17, 10,
		16, 10, 15, 10, 14, 10, 13, 10,
		12, 10, 11, 10, 10, 10, 9, 10,
		8, 10, 7, 10, 6, 10, 5, 10,
		4, 10, 7, 11, 6, 11, 5, 11,
		4, 11, 3, 11, 2, 11, 3, 12,
		2, 12
	];

	// Coefficients: a code, its length without the sign that follows, whether it is the last of its block, the zeros
	// before it, and its size (table 16)
	public static var COEFFICIENTS:Array<Int> = [
		2, 2, 0, 0, 1, 15, 4, 0, 0, 2,
		21, 6, 0, 0, 3, 23, 7, 0, 0, 4,
		31, 8, 0, 0, 5, 37, 9, 0, 0, 6,
		36, 9, 0, 0, 7, 33, 10, 0, 0, 8,
		32, 10, 0, 0, 9, 7, 11, 0, 0, 10,
		6, 11, 0, 0, 11, 32, 11, 0, 0, 12,
		6, 3, 0, 1, 1, 20, 6, 0, 1, 2,
		30, 8, 0, 1, 3, 15, 10, 0, 1, 4,
		33, 11, 0, 1, 5, 80, 12, 0, 1, 6,
		14, 4, 0, 2, 1, 29, 8, 0, 2, 2,
		14, 10, 0, 2, 3, 81, 12, 0, 2, 4,
		13, 5, 0, 3, 1, 35, 9, 0, 3, 2,
		13, 10, 0, 3, 3, 12, 5, 0, 4, 1,
		34, 9, 0, 4, 2, 82, 12, 0, 4, 3,
		11, 5, 0, 5, 1, 12, 10, 0, 5, 2,
		83, 12, 0, 5, 3, 19, 6, 0, 6, 1,
		11, 10, 0, 6, 2, 84, 12, 0, 6, 3,
		18, 6, 0, 7, 1, 10, 10, 0, 7, 2,
		17, 6, 0, 8, 1, 9, 10, 0, 8, 2,
		16, 6, 0, 9, 1, 8, 10, 0, 9, 2,
		22, 7, 0, 10, 1, 85, 12, 0, 10, 2,
		21, 7, 0, 11, 1, 20, 7, 0, 12, 1,
		28, 8, 0, 13, 1, 27, 8, 0, 14, 1,
		33, 9, 0, 15, 1, 32, 9, 0, 16, 1,
		31, 9, 0, 17, 1, 30, 9, 0, 18, 1,
		29, 9, 0, 19, 1, 28, 9, 0, 20, 1,
		27, 9, 0, 21, 1, 26, 9, 0, 22, 1,
		34, 11, 0, 23, 1, 35, 11, 0, 24, 1,
		86, 12, 0, 25, 1, 87, 12, 0, 26, 1,
		7, 4, 1, 0, 1, 25, 9, 1, 0, 2,
		5, 11, 1, 0, 3, 15, 6, 1, 1, 1,
		4, 11, 1, 1, 2, 14, 6, 1, 2, 1,
		13, 6, 1, 3, 1, 12, 6, 1, 4, 1,
		19, 7, 1, 5, 1, 18, 7, 1, 6, 1,
		17, 7, 1, 7, 1, 16, 7, 1, 8, 1,
		26, 8, 1, 9, 1, 25, 8, 1, 10, 1,
		24, 8, 1, 11, 1, 23, 8, 1, 12, 1,
		22, 8, 1, 13, 1, 21, 8, 1, 14, 1,
		20, 8, 1, 15, 1, 19, 8, 1, 16, 1,
		24, 9, 1, 17, 1, 23, 9, 1, 18, 1,
		22, 9, 1, 19, 1, 21, 9, 1, 20, 1,
		20, 9, 1, 21, 1, 19, 9, 1, 22, 1,
		18, 9, 1, 23, 1, 17, 9, 1, 24, 1,
		7, 10, 1, 25, 1, 6, 10, 1, 26, 1,
		5, 10, 1, 27, 1, 4, 10, 1, 28, 1,
		36, 11, 1, 29, 1, 37, 11, 1, 30, 1,
		38, 11, 1, 31, 1, 39, 11, 1, 32, 1,
		88, 12, 1, 33, 1, 89, 12, 1, 34, 1,
		90, 12, 1, 35, 1, 91, 12, 1, 36, 1,
		92, 12, 1, 37, 1, 93, 12, 1, 38, 1,
		94, 12, 1, 39, 1, 95, 12, 1, 40, 1
	];

	// What any other coefficient begins with
	public static inline var ESCAPE_CODE:Int = 3;

	public static inline var ESCAPE_LENGTH:Int = 7;

	// How far the deblocking filter may move a pixel, by the quantizer (annex J)
	public static var STRENGTHS:Array<Int> = [
		0, 1, 1, 2, 2, 3, 3, 4, 4, 4, 5, 5, 6, 6, 7, 7,
		7, 8, 8, 8, 9, 9, 9, 10, 10, 10, 11, 11, 11, 12, 12, 12
	];

	// Where the coefficients of a block go, in the order they are sent (figure 14)
	public static var ZIGZAG:Array<Int> = [
		0, 1, 8, 16, 9, 2, 3, 10, 17, 24, 32, 25, 18, 11, 4, 5,
		12, 19, 26, 33, 40, 48, 41, 34, 27, 20, 13, 6, 7, 14, 21, 28,
		35, 42, 49, 56, 57, 50, 43, 36, 29, 22, 15, 23, 30, 37, 44, 51,
		58, 59, 52, 45, 38, 31, 39, 46, 53, 60, 61, 54, 47, 55, 62, 63
	];
}
