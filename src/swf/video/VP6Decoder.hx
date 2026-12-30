package swf.video;

import haxe.ds.Vector;
import haxe.io.Bytes;

/**
	On2 VP6, the video of FLV files from Flash 8 on. It decodes one frame at a time, without a container. FLV keeps the
	alpha channel of a video with transparency as a second VP6 stream, which takes a decoder of its own and has the
	alpha in its luma plane.
**/
#if !openfl_debug
@:fileXml('tags="haxe,release"')
@:noDebug
#end
class VP6Decoder
{
	// The modes of a macroblock, in the order of their probabilities
	private static inline var MODE_INTER:Int = 0;
	private static inline var MODE_INTRA:Int = 1;
	private static inline var MODE_INTER_NEW:Int = 2;
	private static inline var MODE_INTER_NEAREST:Int = 3;
	private static inline var MODE_INTER_NEAR:Int = 4;
	private static inline var MODE_GOLDEN:Int = 5;
	private static inline var MODE_GOLDEN_NEW:Int = 6;
	private static inline var MODE_INTER_FOUR:Int = 7;
	private static inline var MODE_GOLDEN_NEAREST:Int = 8;
	private static inline var MODE_GOLDEN_NEAR:Int = 9;
	// What a block builds on
	private static inline var REFERENCE_NONE:Int = -1;
	private static inline var REFERENCE_INTRA:Int = 0;
	private static inline var REFERENCE_PREVIOUS:Int = 1;
	private static inline var REFERENCE_GOLDEN:Int = 2;
	private static inline var TOKEN_ZERO:Int = 0;
	private static inline var TOKEN_CATEGORY_1:Int = 5;
	private static inline var TOKEN_END:Int = 11;
	private static inline var PROFILE_SIMPLE:Int = 0;
	private static inline var PROFILE_ADVANCED:Int = 3;
	// A frame that needs this many bytes more than it has is damaged
	private static inline var MAX_MISSING:Int = 64;

	private var pictures:Array<DecodedPicture>;
	private var current:Int;
	private var golden:Int;
	private var previous:Int;
	private var columns:Int;
	private var rows:Int;
	// From the key frame
	private var profile:Int;
	private var version:Int;
	// From each frame's header
	private var autoFilter:Bool;
	private var bicubic:Bool;
	private var filterAlpha:Int;
	private var filterVariance:Int;
	private var filterVector:Int;
	private var huffman:Bool;
	private var keyFrame:Bool;
	private var loopFilter:Bool;
	private var quantizer:Int;
	private var refreshGolden:Bool;
	// What lies above and to the left of the block being decoded: the DC value before it is scaled, the picture that
	// the block builds on, or REFERENCE_NONE outside the picture, and whether the DC value was sent. A row of luma is
	// followed by one of each chroma plane, and to the left there are two of luma and one of each chroma plane
	private var aboveCoded:Vector<Int>;
	private var aboveDC:Vector<Int>;
	private var aboveReference:Vector<Int>;
	private var leftCoded:Vector<Int>;
	private var leftDC:Vector<Int>;
	private var leftReference:Vector<Int>;
	private var lastDC:Vector<Int>;
	private var lastMode:Int;
	// For each macroblock
	private var modes:Vector<Int>;
	private var vectorsX:Vector<Int>;
	private var vectorsY:Vector<Int>;
	// For each block of a macroblock
	private var blockX:Vector<Int>;
	private var blockY:Vector<Int>;
	// What findVectors() found
	private var adjacent:Bool;
	private var found:Int;
	private var nearestX:Int;
	private var nearestY:Int;
	private var nearX:Int;
	private var nearY:Int;
	// What decodeVector() read
	private var vectorX:Int;
	private var vectorY:Int;
	private var modeProbabilities:Vector<Int>;
	private var modeSame:Vector<Int>;
	private var modeTree:Vector<Int>;
	private var modeCounts:Vector<Int>;
	private var vectorShort:Vector<Int>;
	private var vectorSign:Vector<Int>;
	private var vectorShortTree:Vector<Int>;
	private var vectorLong:Vector<Int>;
	// By plane, context and node
	private var dcProbabilities:Vector<Int>;
	private var dcContexts:Vector<Int>;
	// By plane, size of the coefficient before, band and node
	private var acProbabilities:Vector<Int>;
	private var zeroRuns:Vector<Int>;
	private var scanBands:Vector<Int>;
	private var scanOrder:Vector<Int>;
	private var scanReach:Vector<Int>;
	private var dcTrees:Array<VP6HuffmanTree>;
	private var acTrees:Array<VP6HuffmanTree>;
	private var zeroTrees:Array<VP6HuffmanTree>;
	private var weights:Vector<Int>;
	private var dcRun:Vector<Int>;
	private var acRun:Vector<Int>;
	// The coefficients of a block, in rows, ready to be transformed
	private var coefficients:Vector<Int>;
	private var coefficientCount:Int;
	private var middle:Vector<Int>;
	private var line:Vector<Int>;
	// A block and what the filters need around it
	private var area:Vector<Int>;
	private var lines:Vector<Int>;
	private var header:VP6BoolReader;
	private var secondPartition:VP6BoolReader;
	private var tokens:VP6BoolReader;
	private var bits:VP6BitReader;
	// Whether there is nothing to build on, as the last key frame was damaged or there was none
	private var waiting:Bool;

	public function new()
	{
		pictures = [new DecodedPicture(), new DecodedPicture(), new DecodedPicture()];
		leftCoded = createVector(4);
		leftDC = createVector(4);
		leftReference = createVector(4);
		lastDC = createVector(9);
		blockX = createVector(6);
		blockY = createVector(6);
		modeProbabilities = createVector(3 * 20);
		modeSame = createVector(3 * 10);
		modeTree = createVector(3 * 10 * 9);
		modeCounts = createVector(10);
		vectorShort = createVector(2);
		vectorSign = createVector(2);
		vectorShortTree = createVector(2 * 7);
		vectorLong = createVector(2 * 8);
		dcProbabilities = createVector(2 * 11);
		dcContexts = createVector(2 * 3 * 11);
		acProbabilities = createVector(2 * 3 * 6 * 11);
		zeroRuns = createVector(2 * 14);
		scanBands = createVector(64);
		scanOrder = createVector(64);
		scanReach = createVector(64);
		dcTrees = [for (i in 0...2) new VP6HuffmanTree()];
		acTrees = [for (i in 0...2 * 3 * 4) new VP6HuffmanTree()];
		zeroTrees = [for (i in 0...2) new VP6HuffmanTree()];
		weights = createVector(12);
		dcRun = createVector(2);
		acRun = createVector(2);
		coefficients = createVector(64);
		middle = createVector(64);
		line = createVector(8);
		area = createVector(12 * 12);
		lines = createVector(11 * 8);
		header = new VP6BoolReader();
		secondPartition = new VP6BoolReader();
		bits = new VP6BitReader();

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
		if (!readHeader(data, start, length)) return false;

		if (keyFrame)
		{
			resetProbabilities();
		}
		else
		{
			readModeUpdates();
			readVectorUpdates();
		}

		buildModeTrees();
		readTokenUpdates();
		if (huffman) buildHuffmanTrees();

		for (i in 0...columns * 4)
		{
			aboveCoded[i] = 0;
			aboveDC[i] = 0;
			aboveReference[i] = REFERENCE_NONE;
		}

		clearVector(lastDC);
		lastDC[3 + REFERENCE_INTRA] = lastDC[6 + REFERENCE_INTRA] = 128;
		clearVector(dcRun);
		clearVector(acRun);
		lastMode = MODE_INTER;

		// Only now, and only this one, as the picture before has to stay until this frame is whole
		if (pictures[current].width != columns * 16 || pictures[current].height != rows * 16)
		{
			pictures[current].allocate(columns * 16, rows * 16);
		}

		for (row in 0...rows)
		{
			for (i in 0...4)
			{
				leftCoded[i] = 0;
				leftDC[i] = 0;
				leftReference[i] = REFERENCE_NONE;
			}

			for (column in 0...columns) decodeMacroblock(row, column);

			// The rest would be made of nothing
			if (header.missing > MAX_MISSING || secondPartition.missing > MAX_MISSING || bits.missing > MAX_MISSING * 8) return false;
		}

		if (refreshGolden) pictures[golden].copy(pictures[current]);

		var picture = current;
		current = previous;
		previous = picture;
		waiting = false;

		return true;
	}

	/**
		The size is a multiple of 16, as the container knows the size to show. The rows go from top to bottom.
	**/
	public function getPicture():DecodedPicture
	{
		return pictures[previous];
	}

	/**
		Whether a frame can be decoded with no other before it
	**/
	public static function isKeyFrame(data:Bytes, start:Int, length:Int):Bool
	{
		return length > 0 && (data.get(start) & 0x80) == 0;
	}

	/**
		Forgets all frames, so that decoding starts again at a key frame
	**/
	public function reset():Void
	{
		current = 0;
		previous = 1;
		golden = 2;

		for (picture in pictures) picture.clear();

		columns = 0;
		rows = 0;
		profile = PROFILE_SIMPLE;
		version = 0;
		autoFilter = false;
		bicubic = false;
		filterAlpha = 16;
		filterVariance = 0;
		filterVector = 0;
		huffman = false;
		keyFrame = false;
		loopFilter = false;
		quantizer = 0;
		refreshGolden = false;
		waiting = true;
		lastMode = MODE_INTER;
		coefficientCount = 0;
		tokens = header;
		header.open(null, 0, 0);
		secondPartition.open(null, 0, 0);
		bits.open(null, 0, 0);

		clearVector(lastDC);
		clearVector(dcRun);
		clearVector(acRun);
		clearVector(coefficients);
		resetProbabilities();
	}

	/**
		Refuses all frames until the next key frame, as after a damaged one, when only the caller knows that it was one.
		`getPicture` still gives the picture before.
	**/
	public function waitForKeyFrame():Void
	{
		waiting = true;
	}

	// Adds to what is predicted there already, or to grey
	private function addResidual(data:Bytes, target:Int, stride:Int, intra:Bool):Void
	{
		if (coefficientCount <= 1)
		{
			var value = (coefficients[0] + 15) >> 5;

			if (intra)
			{
				value = clampByte(128 + value);

				for (i in 0...8)
				{
					for (j in 0...8) data.set(target + j, value);
					target += stride;
				}
			}
			else if (value != 0)
			{
				for (i in 0...8)
				{
					for (j in 0...8) data.set(target + j, clampByte(data.get(target + j) + value));
					target += stride;
				}
			}

			return;
		}

		// Version 6 has shorter transforms for the first few coefficients, and with a scan order of the stream's own it
		// takes them one coefficient too early
		if (version < 7 && coefficientCount < 64)
		{
			if (scanReach[coefficientCount] == 3) coefficients[16] = 0;
			else if (scanReach[coefficientCount] == 10) coefficients[32] = 0;
		}

		for (i in 0...8)
		{
			transformLine(coefficients, i * 8, 1, 0);
			for (j in 0...8) middle[i * 8 + j] = toShort(line[j]);
		}

		for (j in 0...8)
		{
			transformLine(middle, j, 8, 8);
			var position = target + j;

			for (i in 0...8)
			{
				data.set(position, clampByte((intra ? 128 : data.get(position)) + (line[i] >> 4)));
				position += stride;
			}
		}
	}

	private function buildHuffmanTrees():Void
	{
		for (plane in 0...2)
		{
			getTokenWeights(dcProbabilities, plane * 11);
			dcTrees[plane].build(weights, 12);

			for (size in 0...3)
			{
				for (band in 0...4)
				{
					getTokenWeights(acProbabilities, ((plane * 3 + size) * 6 + band) * 11);
					acTrees[(plane * 3 + size) * 4 + band].build(weights, 12);
				}
			}

			getZeroRunWeights(zeroRuns, plane * 14);
			zeroTrees[plane].build(weights, 9);
		}
	}

	private function buildModeTrees():Void
	{
		var c = modeCounts;

		for (i in 0...3)
		{
			var given = i * 20;

			for (mode in 0...10)
			{
				var same = modeProbabilities[given + mode * 2];
				var other = modeProbabilities[given + mode * 2 + 1];
				modeSame[i * 10 + mode] = 255 - divide(255 * same, 1 + other + same);

				var total = 0;

				for (j in 0...10)
				{
					c[j] = j == mode ? 0 : 100 * modeProbabilities[given + j * 2 + 1];
					total += c[j];
				}

				var plain = c[MODE_INTER] + c[MODE_INTER_NEW];
				var repeated = c[MODE_INTER_NEAREST] + c[MODE_INTER_NEAR];
				var special = c[MODE_INTRA] + c[MODE_INTER_FOUR];
				var golden = c[MODE_GOLDEN] + c[MODE_GOLDEN_NEW];
				var goldenRepeated = c[MODE_GOLDEN_NEAREST] + c[MODE_GOLDEN_NEAR];

				var tree = (i * 10 + mode) * 9;
				modeTree[tree] = 1 + divide(255 * (plain + repeated), 1 + total);
				modeTree[tree + 1] = 1 + divide(255 * plain, 1 + plain + repeated);
				modeTree[tree + 2] = 1 + divide(255 * special, 1 + special + golden + goldenRepeated);
				modeTree[tree + 3] = 1 + divide(255 * c[MODE_INTER], 1 + plain);
				modeTree[tree + 4] = 1 + divide(255 * c[MODE_INTER_NEAREST], 1 + repeated);
				modeTree[tree + 5] = 1 + divide(255 * c[MODE_INTRA], 1 + special);
				modeTree[tree + 6] = 1 + divide(255 * golden, 1 + golden + goldenRepeated);
				modeTree[tree + 7] = 1 + divide(255 * c[MODE_GOLDEN], 1 + golden);
				modeTree[tree + 8] = 1 + divide(255 * c[MODE_GOLDEN_NEAREST], 1 + goldenRepeated);
			}
		}
	}

	private function buildScanOrder():Void
	{
		var position = 1;
		scanOrder[0] = 0;
		scanReach[0] = 0;

		for (band in 0...16)
		{
			for (i in 1...64)
			{
				if (scanBands[i] != band) continue;

				scanOrder[position] = VP6Tables.ZIGZAG[i];
				scanReach[position] = i > scanReach[position - 1] ? i : scanReach[position - 1];
				position++;
			}
		}
	}

	private static inline function clampByte(value:Int):Int
	{
		return value < 0 ? 0 : (value > 255 ? 255 : value);
	}

	private static function clearVector(vector:Vector<Int>):Void
	{
		for (i in 0...vector.length) vector[i] = 0;
	}

	private static function createVector(length:Int):Vector<Int>
	{
		// On some targets a new one holds nulls
		var vector = new Vector<Int>(length);
		clearVector(vector);
		return vector;
	}

	private function decodeCoefficients(plane:Int, context:Int):Void
	{
		var tokens = this.tokens;
		clearVector(coefficients);
		coefficientCount = 1;

		var scale = VP6Tables.AC_QUANTIZERS[quantizer];
		var position = 0;
		var size = 0;
		var afterRun = false;

		while (position < 64)
		{
			var table = position == 0 ? dcContexts : acProbabilities;
			var nodes = position == 0 ? (plane * 3 + context) * 11 : ((plane * 3 + size) * 6 + getBand(position)) * 11;

			// Zeros in a row are sent at once, so what follows them is no zero
			if (!afterRun && tokens.read(table[nodes]) == 0)
			{
				if (position == 0)
				{
					position++;
					continue;
				}

				if (tokens.read(table[nodes + 1]) == 0) break;

				var run = position < 6 ? 0 : 14;
				var count;

				if (tokens.read(zeroRuns[run]) == 0)
				{
					if (tokens.read(zeroRuns[run + 1]) == 0) count = 1 + tokens.read(zeroRuns[run + 2]);
					else count = 3 + tokens.read(zeroRuns[run + 3]);
				}
				else if (tokens.read(zeroRuns[run + 4]) == 0)
				{
					if (tokens.read(zeroRuns[run + 5]) == 0) count = 5 + tokens.read(zeroRuns[run + 6]);
					else count = 7 + tokens.read(zeroRuns[run + 7]);
				}
				else
				{
					count = 9;
					for (i in 0...6) count += tokens.read(zeroRuns[run + 8 + i]) << i;
				}

				position += count;
				size = 0;
				afterRun = true;
				continue;
			}

			var value = 1;
			afterRun = false;
			size = 1;

			if (tokens.read(table[nodes + 2]) != 0)
			{
				size = 2;

				if (tokens.read(table[nodes + 3]) == 0)
				{
					value = 2;
					if (tokens.read(table[nodes + 4]) != 0) value = 3 + tokens.read(table[nodes + 5]);
				}
				else
				{
					var category;

					if (tokens.read(table[nodes + 6]) == 0) category = tokens.read(table[nodes + 7]);
					else if (tokens.read(table[nodes + 8]) == 0) category = 2 + tokens.read(table[nodes + 9]);
					else category = 4 + tokens.read(table[nodes + 10]);

					var extra = 0;
					for (i in 0...VP6Tables.TOKEN_BITS[category]) extra = (extra << 1) | tokens.read(VP6Tables.TOKEN_PROBABILITIES[category * 11 + i]);
					value = VP6Tables.TOKEN_BASES[category] + extra;
				}
			}

			if (tokens.read(128) != 0) value = -value;

			coefficients[scanOrder[position]] = position == 0 ? value : toShort(value * scale);
			position++;
			coefficientCount = position;
		}
	}

	private function decodeCoefficientsHuffman(plane:Int):Void
	{
		clearVector(coefficients);
		coefficientCount = 1;

		var scale = VP6Tables.AC_QUANTIZERS[quantizer];
		var position = 0;
		var size = 0;

		while (position < 64)
		{
			if (position == 0 && dcRun[plane] > 0)
			{
				dcRun[plane]--;
				position++;
				continue;
			}

			if (position == 1 && acRun[plane] > 0)
			{
				acRun[plane]--;
				break;
			}

			var band = getBand(position);
			var token = (position == 0 ? dcTrees[plane] : acTrees[(plane * 3 + size) * 4 + (band < 3 ? band : 3)]).read(bits);

			if (token == TOKEN_ZERO || token == TOKEN_END)
			{
				if (token == TOKEN_END && position != 1) break;

				if (position > 1 || (position == 1 && token == TOKEN_ZERO))
				{
					var run = zeroTrees[position < 6 ? 0 : 1].read(bits);
					position += run < 8 ? run + 1 : 9 + bits.read(6);
					size = 0;
					continue;
				}

				// How many blocks after this one have nothing here either
				var run = bits.read(2);
				if (run == 2) run += bits.read(2);
				else if (run == 3) run = bits.read(1) != 0 ? 10 + bits.read(6) : 6 + bits.read(2);

				if (position == 1)
				{
					acRun[plane] = run;
					break;
				}

				dcRun[plane] = run;
				position++;
				continue;
			}

			var value = token;

			if (token >= TOKEN_CATEGORY_1) value = VP6Tables.TOKEN_BASES[token - 5] + bits.read(VP6Tables.TOKEN_BITS[token - 5]);

			size = value > 1 ? 2 : 1;
			if (bits.read(1) != 0) value = -value;

			coefficients[scanOrder[position]] = position == 0 ? value : toShort(value * scale);
			position++;
			coefficientCount = position;
		}
	}

	private function decodeMacroblock(row:Int, column:Int):Void
	{
		var place = row * columns + column;
		var mode = MODE_INTRA;
		var x = 0;
		var y = 0;

		modes[place] = MODE_INTRA;
		vectorsX[place] = 0;
		vectorsY[place] = 0;

		if (!keyFrame)
		{
			findVectors(row, column, REFERENCE_PREVIOUS);

			// The sets of probabilities are for two vectors to repeat, none and one
			mode = decodeMode(found == 2 ? 0 : (found == 0 ? 1 : 2));
			lastMode = mode;
			modes[place] = mode;

			if (mode == MODE_INTER_FOUR)
			{
				var choices = header.readBits(8);

				for (i in 0...4)
				{
					vectorX = 0;
					vectorY = 0;

					switch ((choices >> (6 - i * 2)) & 3)
					{
						case 1:
							decodeVector();

						case 2:
							vectorX = nearestX;
							vectorY = nearestY;

						case 3:
							vectorX = nearX;
							vectorY = nearY;

						default:
					}

					blockX[i] = vectorX;
					blockY[i] = vectorY;
					x += vectorX;
					y += vectorY;
				}

				vectorsX[place] = vectorX;
				vectorsY[place] = vectorY;

				blockX[4] = blockX[5] = toShort(divide(x + (x > 0 ? 2 : -2), 4));
				blockY[4] = blockY[5] = toShort(divide(y + (y > 0 ? 2 : -2), 4));
			}
			else
			{
				if (getReference(mode) == REFERENCE_GOLDEN && mode != MODE_GOLDEN) findVectors(row, column, REFERENCE_GOLDEN);

				switch (mode)
				{
					case MODE_INTER_NEW, MODE_GOLDEN_NEW:
						decodeVector();
						x = vectorX;
						y = vectorY;

					case MODE_INTER_NEAREST, MODE_GOLDEN_NEAREST:
						x = nearestX;
						y = nearestY;

					case MODE_INTER_NEAR, MODE_GOLDEN_NEAR:
						x = nearX;
						y = nearY;

					default:
				}

				vectorsX[place] = x;
				vectorsY[place] = y;

				for (i in 0...6)
				{
					blockX[i] = x;
					blockY[i] = y;
				}
			}
		}

		var reference = getReference(mode);
		var dcScale = VP6Tables.DC_QUANTIZERS[quantizer];
		var picture = pictures[current];

		for (i in 0...6)
		{
			var plane = i < 4 ? 0 : i - 3;
			var bx = plane == 0 ? column * 2 + (i & 1) : column;
			var by = plane == 0 ? row * 2 + (i >> 1) : row;
			var up = plane == 0 ? bx : columns * (plane + 1) + bx;
			var before = plane == 0 ? i >> 1 : plane + 1;

			if (huffman) decodeCoefficientsHuffman(plane > 0 ? 1 : 0);
			else decodeCoefficients(plane > 0 ? 1 : 0, leftCoded[before] + aboveCoded[up]);

			var dc = coefficients[0];
			var coded = dc != 0 ? 1 : 0;
			var useLeft = leftReference[before] == reference;
			var useUp = aboveReference[up] == reference;

			if (useLeft && useUp) dc += divide(leftDC[before] + aboveDC[up], 2);
			else if (useLeft) dc += leftDC[before];
			else if (useUp) dc += aboveDC[up];
			else dc += lastDC[plane * 3 + reference];

			dc = toShort(dc);
			lastDC[plane * 3 + reference] = dc;
			leftCoded[before] = aboveCoded[up] = coded;
			leftDC[before] = aboveDC[up] = dc;
			leftReference[before] = aboveReference[up] = reference;

			coefficients[0] = toShort(dc * dcScale);

			var stride = picture.getStride(plane);
			var target = picture.getOffset(plane) + by * 8 * stride + bx * 8;

			if (reference != REFERENCE_INTRA)
			{
				predictBlock(pictures[reference == REFERENCE_GOLDEN ? golden : previous], plane, bx * 8, by * 8, blockX[i], blockY[i], picture.data, target,
					stride);
			}

			addResidual(picture.data, target, stride, reference == REFERENCE_INTRA);
		}
	}

	private function decodeMode(availability:Int):Int
	{
		var header = this.header;
		var place = availability * 10 + lastMode;
		if (header.read(modeSame[place]) != 0) return lastMode;

		var tree = place * 9;

		if (header.read(modeTree[tree]) != 0)
		{
			if (header.read(modeTree[tree + 2]) != 0)
			{
				if (header.read(modeTree[tree + 6]) != 0) return header.read(modeTree[tree + 8]) != 0 ? MODE_GOLDEN_NEAR : MODE_GOLDEN_NEAREST;
				return header.read(modeTree[tree + 7]) != 0 ? MODE_GOLDEN_NEW : MODE_GOLDEN;
			}

			return header.read(modeTree[tree + 5]) != 0 ? MODE_INTER_FOUR : MODE_INTRA;
		}

		if (header.read(modeTree[tree + 1]) != 0) return header.read(modeTree[tree + 4]) != 0 ? MODE_INTER_NEAR : MODE_INTER_NEAREST;
		return header.read(modeTree[tree + 3]) != 0 ? MODE_INTER_NEW : MODE_INTER;
	}

	// A vector sent builds on the nearest one, but only when that is right beside this macroblock
	private function decodeVector():Void
	{
		vectorX = toShort((adjacent ? nearestX : 0) + decodeVectorPart(0));
		vectorY = toShort((adjacent ? nearestY : 0) + decodeVectorPart(1));
	}

	private function decodeVectorPart(part:Int):Int
	{
		var header = this.header;
		var value = 0;

		if (header.read(vectorShort[part]) == 0)
		{
			var tree = part * 7;

			if (header.read(vectorShortTree[tree]) != 0)
			{
				value = 4;
				if (header.read(vectorShortTree[tree + 4]) != 0) value += 2 + header.read(vectorShortTree[tree + 6]);
				else value += header.read(vectorShortTree[tree + 5]);
			}
			else if (header.read(vectorShortTree[tree + 1]) != 0)
			{
				value = 2 + header.read(vectorShortTree[tree + 3]);
			}
			else
			{
				value = header.read(vectorShortTree[tree + 2]);
			}
		}
		else
		{
			var probabilities = part * 8;

			for (i in 0...7)
			{
				var bit = VP6Tables.VECTOR_LONG_ORDER[i];
				value |= header.read(vectorLong[probabilities + bit]) << bit;
			}

			// A long vector is 8 at least, so the bit goes without saying when no higher one is set
			if ((value & 0xF0) == 0 || header.read(vectorLong[probabilities + 3]) != 0) value |= 8;
		}

		return value != 0 && header.read(vectorSign[part]) != 0 ? -value : value;
	}

	// Toward zero
	private static inline function divide(value:Int, by:Int):Int
	{
		return Std.int(value / by);
	}

	private function findVectors(row:Int, column:Int, reference:Int):Void
	{
		nearestX = nearestY = nearX = nearY = 0;
		found = 0;
		adjacent = false;

		for (i in 0...12)
		{
			var y = row + VP6Tables.NEAR_MACROBLOCKS[i * 2];
			var x = column + VP6Tables.NEAR_MACROBLOCKS[i * 2 + 1];

			if (y < 0 || x < 0 || x >= columns) continue;

			var other = y * columns + x;
			var otherX = vectorsX[other];
			var otherY = vectorsY[other];

			if ((otherX == 0 && otherY == 0) || getReference(modes[other]) != reference) continue;

			if (found == 0)
			{
				nearestX = otherX;
				nearestY = otherY;
				found = 1;
				adjacent = i < 2;
			}
			else if (otherX != nearestX || otherY != nearestY)
			{
				nearX = otherX;
				nearY = otherY;
				found = 2;
				break;
			}
		}
	}

	private static inline function getBand(position:Int):Int
	{
		return position < 2 ? 0 : (position < 5 ? 1 : (position < 11 ? 2 : (position < 22 ? 3 : (position < 37 ? 4 : 5))));
	}

	private static function getReference(mode:Int):Int
	{
		return switch (mode)
		{
			case MODE_INTRA: REFERENCE_INTRA;
			case MODE_GOLDEN, MODE_GOLDEN_NEW, MODE_GOLDEN_NEAREST, MODE_GOLDEN_NEAR: REFERENCE_GOLDEN;
			default: REFERENCE_PREVIOUS;
		}
	}

	private function getTokenWeights(table:Vector<Int>, nodes:Int):Void
	{
		weights[TOKEN_END] = (table[nodes] * table[nodes + 1]) >> 8;
		weights[TOKEN_ZERO] = (table[nodes] * (255 - table[nodes + 1])) >> 8;

		var rest = 255 - table[nodes];
		weights[1] = (rest * table[nodes + 2]) >> 8;
		rest = (rest * (255 - table[nodes + 2])) >> 8;

		var part = (rest * table[nodes + 3]) >> 8;
		weights[2] = (part * table[nodes + 4]) >> 8;
		part = (part * (255 - table[nodes + 4])) >> 8;
		weights[3] = (part * table[nodes + 5]) >> 8;
		weights[4] = (part * (255 - table[nodes + 5])) >> 8;

		rest = (rest * (255 - table[nodes + 3])) >> 8;
		part = (rest * table[nodes + 6]) >> 8;
		weights[5] = (part * table[nodes + 7]) >> 8;
		weights[6] = (part * (255 - table[nodes + 7])) >> 8;

		rest = (rest * (255 - table[nodes + 6])) >> 8;
		part = (rest * table[nodes + 8]) >> 8;
		weights[7] = (part * table[nodes + 9]) >> 8;
		weights[8] = (part * (255 - table[nodes + 9])) >> 8;

		rest = (rest * (255 - table[nodes + 8])) >> 8;
		weights[9] = (rest * table[nodes + 10]) >> 8;
		weights[10] = (rest * (255 - table[nodes + 10])) >> 8;
	}

	// How much the pixels of a block differ, by every second one in both directions
	private function getVariance(place:Int):Int
	{
		var sum = 0;
		var squares = 0;

		for (i in 0...4)
		{
			for (j in 0...4)
			{
				var value = area[place + i * 24 + j * 2];
				sum += value;
				squares += value * value;
			}
		}

		return (squares * 16 - sum * sum) >> 8;
	}

	private function getZeroRunWeights(table:Vector<Int>, nodes:Int):Void
	{
		var part = (table[nodes] * table[nodes + 1]) >> 8;
		weights[0] = (part * table[nodes + 2]) >> 8;
		weights[1] = (part * (255 - table[nodes + 2])) >> 8;

		part = (table[nodes] * (255 - table[nodes + 1])) >> 8;
		weights[2] = (part * table[nodes + 3]) >> 8;
		weights[3] = (part * (255 - table[nodes + 3])) >> 8;

		var rest = ((255 - table[nodes]) * table[nodes + 4]) >> 8;
		part = (rest * table[nodes + 5]) >> 8;
		weights[4] = (part * table[nodes + 6]) >> 8;
		weights[5] = (part * (255 - table[nodes + 6])) >> 8;

		part = (rest * (255 - table[nodes + 5])) >> 8;
		weights[6] = (part * table[nodes + 7]) >> 8;
		weights[7] = (part * (255 - table[nodes + 7])) >> 8;

		weights[8] = ((255 - table[nodes]) * (255 - table[nodes + 4])) >> 8;
	}

	private function predictBlock(reference:DecodedPicture, plane:Int, x:Int, y:Int, moveX:Int, moveY:Int, data:Bytes, target:Int, stride:Int):Void
	{
		var source = reference.data;
		var start = reference.getOffset(plane);

		if (moveX == 0 && moveY == 0)
		{
			start += y * stride + x;

			for (i in 0...8)
			{
				for (j in 0...8) data.set(target + j, source.get(start + j));
				start += stride;
				target += stride;
			}

			return;
		}

		var width = stride;
		var height = plane == 0 ? reference.height : reference.height >> 1;
		var area = this.area;

		var shift = plane == 0 ? 2 : 3;
		var left = x + (moveX >> shift);
		var top = y + (moveY >> shift);
		var fractionX = plane == 0 ? (moveX & 3) * 2 : moveX & 7;
		var fractionY = plane == 0 ? (moveY & 3) * 2 : moveY & 7;

		// The block and what the filters need around it, two pixels before and after. Past the edges of the picture its
		// last pixels go on for ever.
		var inside = left >= 2 && left + 10 <= width;

		for (i in 0...12)
		{
			var row = top - 2 + i;
			var from = start + (row < 0 ? 0 : (row >= height ? height - 1 : row)) * stride;
			var to = i * 12;

			if (inside)
			{
				from += left - 2;
				for (j in 0...12) area[to + j] = source.get(from + j);
			}
			else
			{
				for (j in 0...12)
				{
					var column = left - 2 + j;
					area[to + j] = source.get(from + (column < 0 ? 0 : (column >= width ? width - 1 : column)));
				}
			}
		}

		var pixels = 2 * 12 + 2;

		// Vectors are cut toward zero here, but down for the pixels above, so that the two can lie one pixel apart
		var wholeX = moveX > 0 ? moveX >> shift : -((-moveX) >> shift);
		var wholeY = moveY > 0 ? moveY >> shift : -((-moveY) >> shift);
		var apartX = wholeX - (moveX >> shift);
		var apartY = wholeY - (moveY >> shift);

		if (loopFilter)
		{
			// Smooths the edges of the blocks that the reference was made of, where they cross this one
			var limit = VP6Tables.LOOP_FILTER_LIMITS[quantizer];

			var distance = (8 - (wholeX & 7)) & 7;
			if (distance != 0) smoothEdge(pixels + distance + apartX - 24, 1, 12, limit);

			distance = (8 - (wholeY & 7)) & 7;
			if (distance != 0) smoothEdge(pixels + (distance + apartY) * 12 - 2, 12, 1, limit);
		}

		if (fractionX == 0 && fractionY == 0)
		{
			for (i in 0...8)
			{
				for (j in 0...8) data.set(target + j, area[pixels + j]);
				pixels += 12;
				target += stride;
			}

			return;
		}

		var cubic = false;

		if (profile == PROFILE_ADVANCED && plane == 0)
		{
			cubic = bicubic;

			if (autoFilter)
			{
				// Sharp only where there is something to keep sharp, and slow enough to be seen
				var longest = filterVector > 0 ? 1 << (filterVector + 1) : 256;
				cubic = moveX <= longest && moveX >= -longest && moveY <= longest && moveY >= -longest;

				if (cubic && filterVariance > 0)
				{
					cubic = getVariance(pixels + apartY * 12 + apartX) >= (version < 8 ? filterVariance << 5 : filterVariance);
				}
			}
		}

		var lines = this.lines;

		if (cubic)
		{
			// Across, then down
			var filters = VP6Tables.BICUBIC_FILTERS;
			var filter = (filterAlpha * 8 + fractionX) * 4;
			var a = filters[filter];
			var b = filters[filter + 1];
			var c = filters[filter + 2];
			var d = filters[filter + 3];

			for (i in 0...11)
			{
				var from = pixels + (i - 1) * 12;
				var to = i * 8;

				if (fractionX == 0)
				{
					for (j in 0...8) lines[to + j] = area[from + j];
				}
				else
				{
					for (j in 0...8)
					{
						lines[to + j] = clampByte((area[from + j - 1] * a + area[from + j] * b + area[from + j + 1] * c + area[from + j + 2] * d + 64) >> 7);
					}
				}
			}

			filter = (filterAlpha * 8 + fractionY) * 4;
			a = filters[filter];
			b = filters[filter + 1];
			c = filters[filter + 2];
			d = filters[filter + 3];

			for (i in 0...8)
			{
				var from = (i + 1) * 8;

				if (fractionY == 0)
				{
					for (j in 0...8) data.set(target + j, lines[from + j]);
				}
				else
				{
					for (j in 0...8)
					{
						data.set(target + j,
							clampByte((lines[from + j - 8] * a + lines[from + j] * b + lines[from + j + 8] * c + lines[from + j + 16] * d + 64) >> 7));
					}
				}

				target += stride;
			}
		}
		else
		{
			for (i in 0...9)
			{
				var from = pixels + i * 12;
				var to = i * 8;
				for (j in 0...8) lines[to + j] = (area[from + j] * (8 - fractionX) + area[from + j + 1] * fractionX + 4) >> 3;
			}

			for (i in 0...8)
			{
				var from = i * 8;
				for (j in 0...8) data.set(target + j, (lines[from + j] * (8 - fractionY) + lines[from + j + 8] * fractionY + 4) >> 3);
				target += stride;
			}
		}
	}

	private function readFilter():Void
	{
		autoFilter = header.readBits(1) != 0;

		if (autoFilter)
		{
			filterVariance = header.readBits(5);
			filterVector = header.readBits(3);
		}
		else
		{
			bicubic = header.readBits(1) != 0;
		}

		filterAlpha = version == 8 ? header.readBits(4) : 16;
	}

	private function readHeader(data:Bytes, start:Int, length:Int):Bool
	{
		if (data == null || length < 1) return false;

		var end = start + length;
		var position = start;
		var first = data.get(position++);
		var secondStream = (first & 1) != 0;

		keyFrame = (first & 0x80) == 0;

		// Nothing to build on
		if (!keyFrame && waiting) return false;

		// Nor will there be, until this one is whole
		if (keyFrame) waiting = true;
		if (length < 4) return false;

		quantizer = (first >> 1) & 63;

		if (keyFrame)
		{
			var second = data.get(position++);
			version = second >> 3;
			profile = (second >> 1) & 3;
			if (version > 8 || (profile != PROFILE_SIMPLE && profile != PROFILE_ADVANCED)) return false;
		}

		secondStream = secondStream || profile == PROFILE_SIMPLE;
		var offset = 0;

		if (secondStream)
		{
			if (end - position < 2) return false;
			offset = (data.get(position) << 8) | data.get(position + 1);
			position += 2;
		}

		if (keyFrame)
		{
			if (end - position < 4) return false;

			var newRows = data.get(position);
			var newColumns = data.get(position + 1);
			position += 4;

			if (newRows == 0 || newColumns == 0) return false;

			if (newRows != rows || newColumns != columns)
			{
				aboveCoded = createVector(newColumns * 4);
				aboveDC = createVector(newColumns * 4);
				aboveReference = createVector(newColumns * 4);
				modes = createVector(newColumns * newRows);
				vectorsX = createVector(newColumns * newRows);
				vectorsY = createVector(newColumns * newRows);
				rows = newRows;
				columns = newColumns;
			}

			for (i in 0...columns * rows)
			{
				modes[i] = MODE_INTRA;
				vectorsX[i] = 0;
				vectorsY[i] = 0;
			}
		}

		header.open(data, position, end);

		if (keyFrame)
		{
			header.readBits(2);
			loopFilter = false;
			refreshGolden = true;
			if (profile == PROFILE_ADVANCED) readFilter();
		}
		else
		{
			refreshGolden = header.readBits(1) != 0;
			loopFilter = false;

			if (profile == PROFILE_ADVANCED)
			{
				loopFilter = header.readBits(1) != 0;
				if (loopFilter) header.readBits(1);
				if (version == 8 && header.readBits(1) != 0) readFilter();
			}
		}

		huffman = header.readBits(1) != 0;
		tokens = header;
		secondPartition.open(null, 0, 0);
		bits.open(null, 0, 0);

		if (secondStream)
		{
			if (offset > length) return false;

			if (huffman)
			{
				bits.open(data, start + offset, end);
			}
			else
			{
				secondPartition.open(data, start + offset, end);
				tokens = secondPartition;
			}
		}
		else
		{
			huffman = false;
		}

		return true;
	}

	private function readModeUpdates():Void
	{
		for (i in 0...3)
		{
			if (header.read(174) != 0)
			{
				var set = (i * 16 + header.readBits(4)) * 20;
				for (j in 0...20) modeProbabilities[i * 20 + j] = VP6Tables.MODE_SETS[set + j];
			}

			if (header.read(254) != 0)
			{
				for (j in 0...20)
				{
					if (header.read(205) == 0) continue;

					var negative = header.read(128) != 0;
					var difference;

					if (header.read(171) == 0)
					{
						difference = header.read(83) != 0 ? 4 : 8;
					}
					else if (header.read(199) == 0)
					{
						if (header.read(140) != 0) difference = 12;
						else if (header.read(125) != 0) difference = 16;
						else difference = header.read(104) != 0 ? 20 : 24;
					}
					else
					{
						difference = header.readBits(7) * 4;
					}

					modeProbabilities[i * 20 + j] = clampByte(modeProbabilities[i * 20 + j] + (negative ? -difference : difference));
				}
			}
		}
	}

	private function readTokenUpdates():Void
	{
		// What a key frame leaves out takes the value sent last for the same node
		var last = [for (i in 0...11) 128];

		for (i in 0...22)
		{
			if (header.read(VP6Tables.DC_UPDATES[i]) != 0) last[i % 11] = dcProbabilities[i] = header.readProbability();
			else if (keyFrame) dcProbabilities[i] = last[i % 11];
		}

		if (header.readBits(1) != 0)
		{
			for (i in 1...64)
			{
				if (header.read(VP6Tables.SCAN_BAND_UPDATES[i]) != 0) scanBands[i] = header.readBits(4);
			}

			buildScanOrder();
		}

		readUpdates(zeroRuns, VP6Tables.ZERO_RUN_UPDATES);

		var update = 0;

		for (size in 0...3)
		{
			for (plane in 0...2)
			{
				var place = (plane * 3 + size) * 66;

				for (i in 0...66)
				{
					if (header.read(VP6Tables.AC_UPDATES[update++]) != 0) last[i % 11] = acProbabilities[place + i] = header.readProbability();
					else if (keyFrame) acProbabilities[place + i] = last[i % 11];
				}
			}
		}

		for (plane in 0...2)
		{
			for (context in 0...3)
			{
				for (node in 0...11)
				{
					var value = dcProbabilities[plane * 11 + node];

					if (node < 5)
					{
						var line = (node * 3 + context) * 2;
						value = ((value * VP6Tables.DC_CONTEXTS[line] + 128) >> 8) + VP6Tables.DC_CONTEXTS[line + 1];
						value = value > 255 ? 255 : (value < 1 ? 1 : value);
					}

					dcContexts[(plane * 3 + context) * 11 + node] = value;
				}
			}
		}
	}

	private function readUpdates(probabilities:Vector<Int>, updates:Array<Int>):Void
	{
		for (i in 0...updates.length)
		{
			if (header.read(updates[i]) != 0) probabilities[i] = header.readProbability();
		}
	}

	private function readVectorUpdates():Void
	{
		for (i in 0...2)
		{
			if (header.read(VP6Tables.VECTOR_SHORT_UPDATES[i]) != 0) vectorShort[i] = header.readProbability();
			if (header.read(VP6Tables.VECTOR_SIGN_UPDATES[i]) != 0) vectorSign[i] = header.readProbability();
		}

		readUpdates(vectorShortTree, VP6Tables.VECTOR_SHORT_TREE_UPDATES);
		readUpdates(vectorLong, VP6Tables.VECTOR_LONG_UPDATES);
	}

	private function resetProbabilities():Void
	{
		for (i in 0...60) modeProbabilities[i] = VP6Tables.MODE_DEFAULTS[i ^ 1];

		setVector(vectorShort, VP6Tables.VECTOR_SHORT_DEFAULTS);
		setVector(vectorSign, VP6Tables.VECTOR_SIGN_DEFAULTS);
		setVector(vectorShortTree, VP6Tables.VECTOR_SHORT_TREE_DEFAULTS);
		setVector(vectorLong, VP6Tables.VECTOR_LONG_DEFAULTS);
		setVector(zeroRuns, VP6Tables.ZERO_RUN_DEFAULTS);
		setVector(scanBands, VP6Tables.SCAN_BANDS);
		for (i in 0...dcProbabilities.length) dcProbabilities[i] = 128;
		for (i in 0...acProbabilities.length) acProbabilities[i] = 128;
		buildScanOrder();
		clearVector(scanReach);
	}

	private static function setVector(vector:Vector<Int>, values:Array<Int>):Void
	{
		for (i in 0...vector.length) vector[i] = values[i];
	}

	private function smoothEdge(edge:Int, step:Int, next:Int, limit:Int):Void
	{
		for (i in 0...12)
		{
			var before = area[edge - step];
			var after = area[edge];
			var change = (area[edge - 2 * step] - before * 3 + after * 3 - area[edge + step] + 4) >> 3;
			var size = change < 0 ? -change : change;

			if (size < 2 * limit)
			{
				// A step too high for the quantizer to have made it is one of the picture's own, and stays
				size = limit - (size > limit ? size - limit : limit - size);
				change = change < 0 ? -size : size;
				area[edge - step] = clampByte(before + change);
				area[edge] = clampByte(after - change);
			}

			edge += next;
		}
	}

	private static inline function toShort(value:Int):Int
	{
		return (value << 16) >> 16;
	}

	// Eight numbers of the inverse DCT, in the fixed point arithmetic that all decoders have to share, as each picture
	// builds on the one before
	private function transformLine(from:Vector<Int>, start:Int, step:Int, rounding:Int):Void
	{
		var in0 = from[start];
		var in1 = from[start + step];
		var in2 = from[start + step * 2];
		var in3 = from[start + step * 3];
		var in4 = from[start + step * 4];
		var in5 = from[start + step * 5];
		var in6 = from[start + step * 6];
		var in7 = from[start + step * 7];

		var a = ((64277 * in1) >> 16) + ((12785 * in7) >> 16);
		var b = ((12785 * in1) >> 16) - ((64277 * in7) >> 16);
		var c = ((54491 * in3) >> 16) + ((36410 * in5) >> 16);
		var d = ((54491 * in5) >> 16) - ((36410 * in3) >> 16);

		var ad = (46341 * toShort(a - c)) >> 16;
		var bd = (46341 * toShort(b - d)) >> 16;
		var cd = a + c;
		var dd = b + d;

		var e = ((46341 * toShort(in0 + in4)) >> 16) + rounding;
		var f = ((46341 * toShort(in0 - in4)) >> 16) + rounding;
		var g = ((60547 * in2) >> 16) + ((25080 * in6) >> 16);
		var h = ((25080 * in2) >> 16) - ((60547 * in6) >> 16);

		var ed = e - g;
		var gd = e + g;
		var add = f + ad;
		var bdd = bd - h;
		var fd = f - ad;
		var hd = bd + h;

		line[0] = gd + cd;
		line[7] = gd - cd;
		line[1] = add + hd;
		line[2] = add - hd;
		line[3] = ed + dd;
		line[4] = ed - dd;
		line[5] = fd + bdd;
		line[6] = fd - bdd;
	}
}

/**
	Plain bits, which Huffman codes are read from
**/
#if !openfl_debug
@:noDebug
#end
private class VP6BitReader
{
	public var missing(default, null):Int;

	private var data:Bytes;
	private var end:Int;
	private var left:Int;
	private var position:Int;

	public function new() {}

	public function open(data:Bytes, start:Int, end:Int):Void
	{
		this.data = data;
		this.end = end;
		position = start;
		left = 8;
		missing = 0;
	}

	public function read(count:Int):Int
	{
		var value = 0;

		for (i in 0...count)
		{
			var bit = 0;

			if (position < end)
			{
				bit = (data.get(position) >> --left) & 1;

				if (left == 0)
				{
					position++;
					left = 8;
				}
			}
			else if (missing < 1 << 20)
			{
				missing++;
			}

			value = (value << 1) | bit;
		}

		return value;
	}
}

/**
	The arithmetic coder that all of a frame but its first bytes goes through. It reads zeros past its end, and counts
	them.
**/
#if !openfl_debug
@:noDebug
#end
private class VP6BoolReader
{
	// The count of missing bytes starts this much before the end, as two bytes are in hand by then
	private static inline var AHEAD:Int = 2;

	public var missing(default, null):Int;

	private var count:Int;
	private var data:Bytes;
	private var end:Int;
	private var position:Int;
	private var range:Int;
	private var value:Int;

	public function new() {}

	public function open(data:Bytes, start:Int, end:Int):Void
	{
		this.data = data;
		this.end = end;
		position = start + 2;
		count = 8;
		missing = 0;
		range = 255;
		value = ((start < end ? data.get(start) : 0) << 8) | (start + 1 < end ? data.get(start + 1) : 0);
	}

	public function read(probability:Int):Int
	{
		var split = 1 + (((range - 1) * probability) >> 8);
		var bit = 0;

		if (value >= split << 8)
		{
			range -= split;
			value -= split << 8;
			bit = 1;
		}
		else
		{
			range = split;
		}

		while (range < 128)
		{
			range <<= 1;

			// What a damaged start puts above the range is lost
			value = (value << 1) & 0xFFFF;

			if (--count == 0)
			{
				count = 8;
				if (position < end) value |= data.get(position);
				if (position + AHEAD >= end && missing < 1 << 20) missing++;
				position++;
			}
		}

		return bit;
	}

	public function readBits(count:Int):Int
	{
		var value = 0;
		for (i in 0...count) value = (value << 1) | read(128);
		return value;
	}

	public function readProbability():Int
	{
		var value = readBits(7) << 1;
		return value == 0 ? 1 : value;
	}
}

#if !openfl_debug
@:noDebug
#end
private class VP6HuffmanTree
{
	private var left:Vector<Int>;
	private var list:Vector<Int>;
	private var right:Vector<Int>;
	private var root:Int;
	private var symbols:Int;
	private var weights:Vector<Int>;

	public function new()
	{
		left = new Vector<Int>(24);
		list = new Vector<Int>(24);
		right = new Vector<Int>(24);
		weights = new Vector<Int>(24);
		root = 0;
		symbols = 1;
	}

	public function build(probabilities:Vector<Int>, count:Int):Void
	{
		// The nodes still without a parent, the least likely first
		var length = 0;
		symbols = count;

		for (i in 0...count)
		{
			weights[i] = probabilities[i] > 1 ? probabilities[i] : 1;
			insert(i, length++);
		}

		var next = count;

		while (length > 1)
		{
			left[next] = list[0];
			right[next] = list[1];
			weights[next] = weights[list[0]] + weights[list[1]];

			length -= 2;
			for (i in 0...length) list[i] = list[i + 2];

			insert(next++, length++);
		}

		root = list[0];
	}

	public function read(bits:VP6BitReader):Int
	{
		// The first nodes are the symbols
		var node = root;
		while (node >= symbols) node = bits.read(1) != 0 ? right[node] : left[node];
		return node;
	}

	// Before those that are as likely
	private function insert(node:Int, place:Int):Void
	{
		while (place > 0 && weights[list[place - 1]] >= weights[node])
		{
			list[place] = list[place - 1];
			place--;
		}

		list[place] = node;
	}
}
