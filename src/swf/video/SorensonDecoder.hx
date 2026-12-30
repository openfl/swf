package swf.video;

import haxe.ds.Vector;
import haxe.io.Bytes;

/**
	Sorenson H.263 (Sorenson Spark), the video of FLV files from Flash 6 on. It is ITU-T H.263 with a header of its own,
	without its groups of blocks, and with vectors that may leave the picture. It decodes one frame at a time, without a
	container.
**/
#if !openfl_debug
@:fileXml('tags="haxe,release"')
@:noDebug
#end
class SorensonDecoder
{
	private static inline var FRAME_UNKNOWN:Int = -1;
	private static inline var FRAME_KEY:Int = 0;
	// No other frame builds on it
	private static inline var FRAME_DISPOSABLE:Int = 2;
	private static inline var INTER_QUANTIZER:Int = 1;
	private static inline var INTER_FOUR:Int = 2;
	private static inline var INTRA:Int = 3;
	private static inline var INTRA_QUANTIZER:Int = 4;
	private static inline var STUFFING:Int = 5;
	// Beyond any part of a vector
	private static inline var NO_VECTOR:Int = 1 << 10;
	// More pixels than any such video has, and few enough to keep three pictures
	private static inline var MAX_PIXELS:Int = 1 << 24;
	private static var QUANTIZER_CHANGES:Array<Int> = [-1, -2, 1, 2];
	// A quarter of the sum of four vectors, in half pixels of the smaller planes. What lies in between goes to the half
	// pixel but where it is close to a whole one.
	private static var ROUNDED:Array<Int> = [0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 2, 2];

	// For every number of so many bits, the code that it begins with: what it stands for times 16, plus how long it is,
	// or 0 for no code
	private static var blockCodes:Vector<Int>;
	private static var coefficientCodes:Vector<Int>;
	private static var keyTypeCodes:Vector<Int>;
	private static var typeCodes:Vector<Int>;
	private static var vectorCodes:Vector<Int>;

	public var height(default, null):Int;
	public var width(default, null):Int;

	// The one to build on, the one shown, a third to decode into, and one that has its edges smoothed
	private var pictures:Array<DecodedPicture>;
	private var current:Int;
	private var reference:Int;
	private var shown:Int;
	private var columns:Int;
	private var rows:Int;
	private var bits:SorensonBitReader;
	private var header:SorensonHeader;
	private var quantizer:Int;
	// One for each block of the luma plane
	private var vectorsX:Vector<Int>;
	private var vectorsY:Vector<Int>;
	// What decodeVector() read
	private var vectorX:Int;
	private var vectorY:Int;
	// The last one of each macroblock
	private var quantizers:Vector<Int>;
	private var coefficients:Vector<Int>;
	private var middle:Vector<Int>;
	private var line:Vector<Int>;
	private var area:Bytes;
	// Whether there is nothing to build on, as the last key frame was damaged or there was none
	private var waiting:Bool;

	public function new()
	{
		buildTables();
		pictures = [for (i in 0...4) new DecodedPicture()];
		bits = new SorensonBitReader();
		header = new SorensonHeader();
		coefficients = createVector(64);
		middle = createVector(64);
		line = createVector(8);
		area = Bytes.alloc(17 * 17);
		reset();
	}

	/**
		Decodes a frame, which `getPicture` gives until the next call. Returns `false` for a frame that is damaged or that
		has no picture to build on, and `getPicture` then still gives the picture before, or none.

		After a key frame that is damaged, all frames are refused until one that isn't, as they build on it. After any other
		damaged frame the next ones are decoded onto the last picture there is, as Adobe's player does: many videos have only
		one key frame, and would stand still from there on.
	**/
	public function decode(data:Bytes, start:Int, length:Int):Bool
	{
		if (data == null) return false;
		bits.open(data, start, length);

		var whole = header.read(bits);
		var key = header.type == FRAME_KEY;

		// The frames after it build on it
		if (key) waiting = true;
		if (!whole) return false;

		if (key)
		{
			var newColumns = (header.width + 15) >> 4;
			var newRows = (header.height + 15) >> 4;

			// Not a frame of this size
			if (length < (newColumns * newRows) >> 3) return false;

			if (newColumns != columns || newRows != rows)
			{
				vectorsX = createVector(newColumns * newRows * 4);
				vectorsY = createVector(newColumns * newRows * 4);
				quantizers = createVector(newColumns * newRows);
				columns = newColumns;
				rows = newRows;
			}
		}
		else if (waiting || header.width != width || header.height != height)
		{
			// Nothing to build on
			return false;
		}

		quantizer = header.quantizer;
		current = 0;
		while (current == reference || current == shown) current++;

		// Only this one, as the picture before has to stay until this frame is whole
		if (pictures[current].width != columns * 16 || pictures[current].height != rows * 16)
		{
			pictures[current].allocate(columns * 16, rows * 16);
		}

		clearVector(vectorsX);
		clearVector(vectorsY);

		for (row in 0...rows)
		{
			for (column in 0...columns)
			{
				if (!decodeMacroblock(row, column) || bits.position > bits.length) return false;
			}
		}

		width = header.width;
		height = header.height;
		waiting = false;
		if (header.type != FRAME_DISPOSABLE) reference = current;
		shown = current;
		if (header.deblocking) smoothEdges();
		return true;
	}

	/**
		The size is rounded up to a multiple of 16, `width` and `height` are the size to show. The rows go from top to
		bottom.
	**/
	public function getPicture():DecodedPicture
	{
		return pictures[shown];
	}

	/**
		Whether a frame can be decoded with no other before it
	**/
	public static function isKeyFrame(data:Bytes, start:Int, length:Int):Bool
	{
		var header = readHeader(data, start, length);
		return header != null && header.type == FRAME_KEY;
	}

	/**
		What a frame says of itself, such as its size, without decoding it, or `null` if it is damaged
	**/
	public static function readHeader(data:Bytes, start:Int, length:Int):SorensonHeader
	{
		if (data == null) return null;

		var bits = new SorensonBitReader();
		var header = new SorensonHeader();
		bits.open(data, start, length);
		return header.read(bits) ? header : null;
	}

	/**
		Forgets all frames, so that decoding starts again at a key frame
	**/
	public function reset():Void
	{
		for (picture in pictures) picture.clear();

		current = 0;
		reference = 0;
		shown = 0;
		columns = 0;
		height = 0;
		rows = 0;
		width = 0;
		waiting = true;
		quantizer = 1;
		bits.open(null, 0, 0);
		vectorsX = null;
		vectorsY = null;
		quantizers = null;
		clearVector(coefficients);
	}

	/**
		Refuses all frames until the next key frame, as after a damaged one, when only the caller knows that it was one.
		`getPicture` still gives the picture before.
	**/
	public function waitForKeyFrame():Void
	{
		waiting = true;
	}

	private function addResidual(plane:Int, x:Int, y:Int, intra:Bool):Void
	{
		var picture = pictures[current];
		var data = picture.data;
		var stride = picture.getStride(plane);
		var target = picture.getOffset(plane) + y * stride + x;

		// The columns first, turned on their side
		for (i in 0...8)
		{
			transformLine(coefficients, i, 11);
			for (j in 0...8) middle[i * 8 + j] = line[j];
		}

		for (i in 0...8)
		{
			transformLine(middle, i, 18);

			for (j in 0...8)
			{
				var value = intra ? line[j] : data.get(target + j) + line[j];
				data.set(target + j, clampByte(value));
			}

			target += stride;
		}
	}

	private static function buildTables():Void
	{
		if (blockCodes != null) return;

		keyTypeCodes = createCodes(9, SorensonTables.KEY_TYPES, 2);
		typeCodes = createCodes(9, SorensonTables.TYPES, 2);
		blockCodes = createCodes(6, SorensonTables.BLOCKS, 2);
		vectorCodes = createCodes(12, SorensonTables.VECTORS, 2);
		coefficientCodes = createCodes(12, SorensonTables.COEFFICIENTS, 5);
	}

	private static inline function clampByte(value:Int):Int
	{
		return value < 0 ? 0 : (value > 255 ? 255 : value);
	}

	private static function clearVector(vector:Vector<Int>):Void
	{
		for (i in 0...vector.length) vector[i] = 0;
	}

	private static function createCodes(bits:Int, codes:Array<Int>, size:Int):Vector<Int>
	{
		var table = createVector(1 << bits);

		for (i in 0...Std.int(codes.length / size))
		{
			var length = codes[i * size + 1];
			var free = bits - length;
			for (j in 0...1 << free) table[(codes[i * size] << free) + j] = (i << 4) | length;
		}

		return table;
	}

	private static function createVector(length:Int):Vector<Int>
	{
		// On some targets a new one holds nulls
		var vector = new Vector<Int>(length);
		clearVector(vector);
		return vector;
	}

	private function decodeCoefficients(intra:Bool, coded:Bool):Bool
	{
		var position = 0;
		clearVector(coefficients);

		if (intra)
		{
			var value = bits.read(8);
			coefficients[0] = value == 255 ? 1024 : value * 8;
			position = 1;
		}

		while (coded)
		{
			var run, value, last;
			var code = readCode(coefficientCodes, 12);

			if (code >= 0)
			{
				last = SorensonTables.COEFFICIENTS[code * 5 + 2] != 0;
				run = SorensonTables.COEFFICIENTS[code * 5 + 3];
				value = SorensonTables.COEFFICIENTS[code * 5 + 4];
				if (bits.read(1) != 0) value = -value;
			}
			else
			{
				if (bits.read(SorensonTables.ESCAPE_LENGTH) != SorensonTables.ESCAPE_CODE) return false;

				// Version 1 has long and short values, version 0 one length between them
				var length = header.version == 0 ? 8 : (bits.read(1) != 0 ? 11 : 7);
				last = bits.read(1) != 0;
				run = bits.read(6);
				value = bits.read(length);
				if ((value >> (length - 1)) != 0) value -= 1 << length;
			}

			position += run;
			if (position > 63 || bits.position > bits.length) return false;

			var size = quantizer * (2 * (value < 0 ? -value : value) + 1);
			if ((quantizer & 1) == 0) size--;
			if (value == 0) size = 0;

			coefficients[SorensonTables.ZIGZAG[position]] = value < 0 ? (size > 2048 ? -2048 : -size) : (size > 2047 ? 2047 : size);
			position++;

			if (last) break;
		}

		return true;
	}

	private function decodeMacroblock(row:Int, column:Int):Bool
	{
		var key = header.type == FRAME_KEY;
		var x = column * 16;
		var y = row * 16;
		var stride = columns * 2;
		var own = row * 2 * stride + column * 2;
		var type = STUFFING;
		var coded = 0;

		while (type == STUFFING)
		{
			if (!key && bits.read(1) != 0)
			{
				predictBlock(0, x, y, 16, 0, 0);
				predictBlock(1, x >> 1, y >> 1, 8, 0, 0);
				predictBlock(2, x >> 1, y >> 1, 8, 0, 0);
				return true;
			}

			var code = readCode(key ? keyTypeCodes : typeCodes, 9);
			if (code < 0 || bits.position > bits.length) return false;

			if (key) code = code < 8 ? code + INTRA * 4 : STUFFING * 4;

			type = code >> 2;
			coded = code & 3;
		}

		var intra = type == INTRA || type == INTRA_QUANTIZER;
		var blocks = readCode(blockCodes, 6);
		if (blocks < 0) return false;

		coded |= (intra ? blocks : 15 - blocks) << 2;

		if (type == INTER_QUANTIZER || type == INTRA_QUANTIZER)
		{
			quantizer += QUANTIZER_CHANGES[bits.read(2)];
			quantizer = quantizer < 1 ? 1 : (quantizer > 31 ? 31 : quantizer);
		}

		quantizers[row * columns + column] = quantizer;

		if (type == INTER_FOUR)
		{
			var sumX = 0;
			var sumY = 0;

			for (i in 0...4)
			{
				if (!decodeVector(column * 2 + (i & 1), row * 2 + (i >> 1))) return false;

				vectorsX[own + (i >> 1) * stride + (i & 1)] = vectorX;
				vectorsY[own + (i >> 1) * stride + (i & 1)] = vectorY;
				sumX += vectorX;
				sumY += vectorY;
				predictBlock(0, x + (i & 1) * 8, y + (i >> 1) * 8, 8, vectorX, vectorY);
			}

			sumX = (sumX >> 4) * 2 + ROUNDED[sumX & 15];
			sumY = (sumY >> 4) * 2 + ROUNDED[sumY & 15];
			predictBlock(1, x >> 1, y >> 1, 8, sumX, sumY);
			predictBlock(2, x >> 1, y >> 1, 8, sumX, sumY);
		}
		else if (!intra)
		{
			if (!decodeVector(column * 2, row * 2)) return false;

			vectorsX[own] = vectorsX[own + 1] = vectorsX[own + stride] = vectorsX[own + stride + 1] = vectorX;
			vectorsY[own] = vectorsY[own + 1] = vectorsY[own + stride] = vectorsY[own + stride + 1] = vectorY;
			predictBlock(0, x, y, 16, vectorX, vectorY);

			var halfX = (vectorX >> 2) * 2 + ((vectorX & 3) != 0 ? 1 : 0);
			var halfY = (vectorY >> 2) * 2 + ((vectorY & 3) != 0 ? 1 : 0);
			predictBlock(1, x >> 1, y >> 1, 8, halfX, halfY);
			predictBlock(2, x >> 1, y >> 1, 8, halfX, halfY);
		}

		for (i in 0...6)
		{
			var some = ((coded >> (5 - i)) & 1) != 0;
			if (!intra && !some) continue;
			if (!decodeCoefficients(intra, some)) return false;

			if (i < 4) addResidual(0, x + (i & 1) * 8, y + (i >> 1) * 8, intra);
			else addResidual(i - 3, x >> 1, y >> 1, intra);
		}

		return true;
	}

	private function decodeVector(x:Int, y:Int):Bool
	{
		// The vector foreseen is the middle one of those to the left, above, and above to the right. Above the picture the
		// one to the left counts for all, and beside it there are none.
		var stride = columns * 2;
		var place = y * stride + x;
		var leftX = x > 0 ? vectorsX[place - 1] : 0;
		var leftY = x > 0 ? vectorsY[place - 1] : 0;
		var aboveX = leftX;
		var aboveY = leftY;
		var cornerX = leftX;
		var cornerY = leftY;

		if (y > 0)
		{
			// The block to the right of the last one comes later, so its neighbour on the other side takes its place
			var beside = (y & 1) != 0 ? ((x & 1) != 0 ? x - 1 : x + 1) : (x & ~1) + 2;
			aboveX = vectorsX[place - stride];
			aboveY = vectorsY[place - stride];
			cornerX = beside < stride ? vectorsX[place - stride - x + beside] : 0;
			cornerY = beside < stride ? vectorsY[place - stride - x + beside] : 0;
		}

		var size = readVectorPart();
		if (size == NO_VECTOR) return false;
		// From -16 to 15.5 pixels, going round at the ends
		vectorX = ((getMedian(leftX, aboveX, cornerX) + size + 32) & 63) - 32;

		size = readVectorPart();
		if (size == NO_VECTOR) return false;
		vectorY = ((getMedian(leftY, aboveY, cornerY) + size + 32) & 63) - 32;

		return true;
	}

	// Toward zero
	private static inline function divide(value:Int, by:Int):Int
	{
		return Std.int(value / by);
	}

	private static function getMedian(a:Int, b:Int, c:Int):Int
	{
		var low = a < b ? a : b;
		var high = a < b ? b : a;
		return c < low ? low : (c > high ? high : c);
	}

	private function predictBlock(plane:Int, x:Int, y:Int, size:Int, moveX:Int, moveY:Int):Void
	{
		var source = pictures[reference];
		var picture = pictures[current];
		var data = picture.data;
		var stride = source.getStride(plane);
		var height = plane == 0 ? source.height : source.height >> 1;
		var fromData = source.data;
		var from = source.getOffset(plane);
		var to = picture.getOffset(plane) + y * stride + x;

		var left = x + (moveX >> 1);
		var top = y + (moveY >> 1);
		var halfX = moveX & 1;
		var halfY = moveY & 1;
		var fromStride = stride;

		if (left >= 0 && top >= 0 && left + size + halfX <= stride && top + size + halfY <= height)
		{
			from += top * stride + left;
		}
		else
		{
			// Past the edges of the picture its last pixels go on for ever
			for (i in 0...size + 1)
			{
				var row = top + i;
				var line = from + (row < 0 ? 0 : (row >= height ? height - 1 : row)) * stride;

				for (j in 0...size + 1)
				{
					var column = left + j;
					area.set(i * 17 + j, fromData.get(line + (column < 0 ? 0 : (column >= stride ? stride - 1 : column))));
				}
			}

			fromData = area;
			from = 0;
			fromStride = 17;
		}

		for (i in 0...size)
		{
			if (halfX == 0 && halfY == 0)
			{
				for (j in 0...size) data.set(to + j, fromData.get(from + j));
			}
			else if (halfY == 0)
			{
				for (j in 0...size) data.set(to + j, (fromData.get(from + j) + fromData.get(from + j + 1) + 1) >> 1);
			}
			else if (halfX == 0)
			{
				for (j in 0...size) data.set(to + j, (fromData.get(from + j) + fromData.get(from + j + fromStride) + 1) >> 1);
			}
			else
			{
				for (j in 0...size)
				{
					var below = from + j + fromStride;
					data.set(to + j, (fromData.get(from + j) + fromData.get(from + j + 1) + fromData.get(below) + fromData.get(below + 1) + 2) >> 2);
				}
			}

			from += fromStride;
			to += stride;
		}
	}

	private function readCode(table:Vector<Int>, count:Int):Int
	{
		var code = table[bits.peek(count)];
		if (code == 0) return -1;

		bits.skip(code & 15);
		return code >> 4;
	}

	private function readVectorPart():Int
	{
		var size = readCode(vectorCodes, 12);
		if (size < 0) return NO_VECTOR;
		return size > 0 && bits.read(1) != 0 ? -size : size;
	}

	// Smooths the edge between the pixels B and C of a line A, B, C, D
	private static function smoothEdge(data:Bytes, place:Int, step:Int, strength:Int):Void
	{
		var a = data.get(place - 2 * step);
		var b = data.get(place - step);
		var c = data.get(place);
		var d = data.get(place + step);
		var height = divide(a - 4 * b + 4 * c - d, 8);
		var size = height < 0 ? -height : height;

		// A step too high for the quantizer to have made it is one of the picture's own, and stays
		if (size > strength) size -= 2 * (size - strength);
		if (size < 0) size = 0;

		var inner = height < 0 ? -size : size;
		var most = size >> 1;
		var outer = divide(a - d, 4);
		outer = outer > most ? most : (outer < -most ? -most : outer);

		data.set(place - 2 * step, a - outer);
		data.set(place - step, clampByte(b + inner));
		data.set(place, clampByte(c - inner));
		data.set(place + step, d + outer);
	}

	// The deblocking filter of H.263 (annex J), but on what is shown only: the next frame builds on the picture as it was.
	// How strong it is depends on the macroblock below or to the right of the edge, and for one that the frame leaves as it
	// was, on the quantizer it had last.
	private function smoothEdges():Void
	{
		var picture = pictures[3];
		picture.copy(pictures[shown]);
		shown = 3;

		var data = picture.data;

		for (plane in 0...3)
		{
			var stride = picture.getStride(plane);
			var height = plane == 0 ? rows * 16 : rows * 8;
			var shift = plane == 0 ? 4 : 3;
			var pixels = picture.getOffset(plane);

			for (i in 1...height >> 3)
			{
				// In the middle of the last row of macroblocks Adobe's player stays with the first one, and smooths its edge
				// again for each of the others
				var y = i * 8;
				var stays = plane == 0 && y == height - 8;
				var line = (y >> shift) * columns;

				for (j in 0...stride >> 3)
				{
					var x = j * 8;
					var strength = SorensonTables.STRENGTHS[quantizers[line + (x >> shift)]];
					var edge = pixels + y * stride + (stays ? x & 8 : x);
					for (k in 0...8) smoothEdge(data, edge + k, stride, strength);
				}
			}

			for (i in 0...height >> 3)
			{
				var y = i * 8;
				var line = (y >> shift) * columns;

				for (j in 1...stride >> 3)
				{
					var x = j * 8;
					var strength = SorensonTables.STRENGTHS[quantizers[line + (x >> shift)]];
					for (k in 0...8) smoothEdge(data, pixels + (y + k) * stride + x, 1, strength);
				}
			}
		}
	}

	// Eight numbers of the inverse DCT, the way of Loeffler, Ligtenberg and Moschytz with constants of 13 bits. It is the
	// transform of Adobe's player, and each picture builds on the one before, so that another would drift from it. Those
	// of a damaged frame may overflow, which the shifts cut to 32 bits in JavaScript too.
	private function transformLine(from:Vector<Int>, start:Int, shift:Int):Void
	{
		var in0 = from[start];
		var in1 = from[start + 8];
		var in2 = from[start + 16];
		var in3 = from[start + 24];
		var in4 = from[start + 32];
		var in5 = from[start + 40];
		var in6 = from[start + 48];
		var in7 = from[start + 56];

		var half = 1 << (shift - 1);
		var turn = (in2 + in6) * 4433;
		var low = turn - in6 * 15137;
		var high = turn + in2 * 6270;
		var sum = ((in0 + in4) << 13) + half;
		var difference = ((in0 - in4) << 13) + half;

		var even0 = sum + high;
		var even1 = difference + low;
		var even2 = difference - low;
		var even3 = sum - high;

		var across = (in7 + in3 + in5 + in1) * 9633;
		var a = (in7 + in1) * 7373;
		var b = (in5 + in3) * 20995;
		var c = across - (in7 + in3) * 16069;
		var d = across - (in5 + in1) * 3196;

		var odd3 = in7 * 2446 - a + c;
		var odd2 = in5 * 16819 - b + d;
		var odd1 = in3 * 25172 - b + c;
		var odd0 = in1 * 12299 - a + d;

		line[0] = (even0 + odd0) >> shift;
		line[1] = (even1 + odd1) >> shift;
		line[2] = (even2 + odd2) >> shift;
		line[3] = (even3 + odd3) >> shift;
		line[4] = (even3 - odd3) >> shift;
		line[5] = (even2 - odd2) >> shift;
		line[6] = (even1 - odd1) >> shift;
		line[7] = (even0 - odd0) >> shift;
	}
}

/**
	Reads zeros past its end, and counts them
**/
#if !openfl_debug
@:noDebug
#end
class SorensonBitReader
{
	/** In bits, as is `position` **/
	public var length(default, null):Int;

	public var position(default, null):Int;

	private var data:Bytes;
	private var start:Int;

	public function new() {}

	public function open(data:Bytes, start:Int, length:Int):Void
	{
		this.data = data;
		this.start = start;
		this.length = length * 8;
		position = 0;
	}

	public function peek(count:Int):Int
	{
		// 17 bits at most, which lie in three bytes
		var place = position >> 3;
		var bytes = length >> 3;
		var value = 0;

		for (i in 0...3)
		{
			value <<= 8;
			if (place + i < bytes) value |= data.get(start + place + i);
		}

		return (value >> (24 - (position & 7) - count)) & ((1 << count) - 1);
	}

	public function read(count:Int):Int
	{
		var value = peek(count);
		position += count;
		return value;
	}

	public function skip(count:Int):Void
	{
		position += count;
	}
}

#if !openfl_debug
@:noDebug
#end
class SorensonHeader
{
	private static var SIZES:Array<Int> = [352, 288, 176, 144, 128, 96, 320, 240, 160, 120];

	public var deblocking(default, null):Bool;
	public var height(default, null):Int;
	public var quantizer(default, null):Int;
	public var type(default, null):Int;
	public var version(default, null):Int;
	public var width(default, null):Int;

	public function new() {}

	@:access(swf.video.SorensonDecoder)
	public function read(bits:SorensonBitReader):Bool
	{
		type = SorensonDecoder.FRAME_UNKNOWN;
		if (bits.read(17) != 1) return false;

		version = bits.read(5);
		if (version > 1) return false;

		// The time, which the container knows better
		bits.skip(8);

		var size = bits.read(3);

		if (size < 2)
		{
			width = bits.read(size == 0 ? 8 : 16);
			height = bits.read(size == 0 ? 8 : 16);
		}
		else if (size < 7)
		{
			width = SIZES[(size - 2) * 2];
			height = SIZES[(size - 2) * 2 + 1];
		}
		else
		{
			return false;
		}

		// The zeros behind the end of a short frame would say it is a key frame
		if (bits.position + 2 > bits.length) return false;

		type = bits.read(2);
		deblocking = bits.read(1) != 0;
		quantizer = bits.read(5);

		// Bytes of extra information, each after a bit that announces it
		while (bits.read(1) != 0)
		{
			bits.skip(8);
			if (bits.position > bits.length) return false;
		}

		if (type > SorensonDecoder.FRAME_DISPOSABLE || quantizer == 0 || bits.position > bits.length) return false;
		return width > 0 && height > 0 && width <= Std.int(SorensonDecoder.MAX_PIXELS / height);
	}
}
