package swf.video;

import haxe.io.Bytes;

/**
	Decodes single frames of Sorenson H.263 or VP6 video that are not in an FLV file, as those in the `VideoFrame` tags of a
	SWF. `FLVDecoder` is for the frames of an FLV file.
**/
#if !openfl_debug
@:fileXml('tags="haxe,release"')
@:noDebug
#end
class VideoDecoder
{
	// BT.601 in studio range, in 256ths, with the numbers of Adobe's player. They were measured against it, in AIR 32 and in
	// the stand-alone player 32, and are not those of the textbook: it always rounds down, and its white is 254. More exact
	// numbers would give other colors than Flash.
	private static inline var Y_FACTOR:Int = 298;
	private static inline var RED_V:Int = 408;
	private static inline var GREEN_U:Int = 100;
	private static inline var GREEN_V:Int = 208;
	private static inline var BLUE_U:Int = 516;
	// The size of the colors, in front of a frame with transparency
	private static inline var ALPHA_HEADER_SIZE:Int = 3;

	/** The height of the picture, or 0 before the first one **/
	public var height(default, null):Int;

	/** The width of the picture, or 0 before the first one **/
	public var width(default, null):Int;

	private var alpha:VP6Decoder;
	private var alphaShown:Bool;
	private var codec:Int;
	private var crop:Int;
	private var picture:DecodedPicture;
	private var sorenson:SorensonDecoder;
	private var vp6:VP6Decoder;

	/**
		The codec is `FLVFile.VIDEO_SORENSON`, `VIDEO_VP6` or `VIDEO_VP6_ALPHA`, and `DefineVideoStream` in a SWF has the same
		numbers. Frames of any other codec are refused. The size is the one to show, as VP6 only knows it rounded up to a
		multiple of 16. H.263 has it in its frames, and those count.
	**/
	public function new(codec:Int, width:Int, height:Int)
	{
		this.codec = codec;
		crop = ((-width & 15) << 4) | (-height & 15);
		this.width = 0;
		this.height = 0;
		alphaShown = false;
	}

	/**
		Decodes a frame, whose picture `writeBGRA` and `writeRGBA` give until the next call. The frames have to come in order
		from a key frame on. With transparency, a frame starts with the size of its colors in three bytes. Returns `false`
		when the frame is empty or damaged or has no picture to build on, and the picture before then stays.
	**/
	public function decode(bytes:Bytes, start:Int, length:Int):Bool
	{
		if (bytes == null || start < 0 || length <= 0 || length > bytes.length - start) return false;

		return decodeFrame(codec, crop, bytes, start, length, isKeyFrame(bytes, start, length));
	}

	/**
		Forgets all pictures, so that decoding starts again at a key frame
	**/
	public function reset():Void
	{
		if (alpha != null) alpha.reset();
		if (sorenson != null) sorenson.reset();
		if (vp6 != null) vp6.reset();
		alphaShown = false;
		picture = null;
	}

	/**
		Writes the picture as BGRA, in which the colors are multiplied by the alpha
	**/
	public function writeBGRA(out:Bytes):Void
	{
		write(out, 2, 0);
	}

	/**
		Writes the picture as RGBA, in which the colors are multiplied by the alpha
	**/
	public function writeRGBA(out:Bytes):Void
	{
		write(out, 0, 2);
	}

	private static inline function clampByte(value:Int):Int
	{
		return value < 0 ? 0 : (value > 255 ? 255 : value);
	}

	/**
		In an FLV file each tag says its codec, by how much the picture is smaller than its macroblocks, with 4 bits for each
		side, and whether it is a key frame, also when too little is left of it for a decoder to see that
	**/
	@:allow(swf.video.FLVDecoder)
	private function decodeFrame(codec:Int, crop:Int, bytes:Bytes, start:Int, length:Int, key:Bool):Bool
	{
		if (decodePicture(codec, crop, bytes, start, length, key)) return true;

		if (key)
		{
			// The frames after it build on it
			if (sorenson != null) sorenson.waitForKeyFrame();
			if (vp6 != null) vp6.waitForKeyFrame();
		}

		return false;
	}

	private function decodePicture(codec:Int, crop:Int, bytes:Bytes, start:Int, length:Int, key:Bool):Bool
	{
		if (codec == FLVFile.VIDEO_SORENSON)
		{
			if (sorenson == null) sorenson = new SorensonDecoder();
			if (!sorenson.decode(bytes, start, length)) return false;

			picture = sorenson.getPicture();
			width = sorenson.width;
			height = sorenson.height;
			return true;
		}

		if (codec == FLVFile.VIDEO_VP6_ALPHA)
		{
			if (length < ALPHA_HEADER_SIZE) return false;

			// The alpha is a video of its own behind the first one
			var size = FLVFile.readUInt24(bytes, start);
			start += ALPHA_HEADER_SIZE;
			length -= ALPHA_HEADER_SIZE;

			if (size > length)
			{
				if (key && alpha != null) alpha.waitForKeyFrame();
				return false;
			}

			if (alpha == null) alpha = new VP6Decoder();
			if (alpha.decode(bytes, start + size, length - size)) alphaShown = true;
			else if (key) alpha.waitForKeyFrame();
			length = size;
		}
		else if (codec == FLVFile.VIDEO_VP6)
		{
			alphaShown = false;
		}
		else
		{
			return false;
		}

		if (vp6 == null) vp6 = new VP6Decoder();
		if (!vp6.decode(bytes, start, length)) return false;

		picture = vp6.getPicture();
		width = picture.width - (crop >> 4);
		height = picture.height - (crop & 15);
		return true;
	}

	private function isKeyFrame(bytes:Bytes, start:Int, length:Int):Bool
	{
		if (codec == FLVFile.VIDEO_SORENSON) return SorensonDecoder.isKeyFrame(bytes, start, length);

		if (codec == FLVFile.VIDEO_VP6_ALPHA)
		{
			// Without colors, what follows the size is the alpha
			if (length <= ALPHA_HEADER_SIZE || FLVFile.readUInt24(bytes, start) == 0) return false;
			start += ALPHA_HEADER_SIZE;
			length -= ALPHA_HEADER_SIZE;
		}

		return VP6Decoder.isKeyFrame(bytes, start, length);
	}

	private function write(out:Bytes, redOffset:Int, blueOffset:Int):Void
	{
		if (picture == null) return;

		var data = picture.data;
		var stride = picture.getStride(0);
		var chromaStride = picture.getStride(1);
		var to = 0;

		// Two pixels in a row, and in two rows, share their blue and red difference
		var red = 0;
		var green = 0;
		var blue = 0;

		for (row in 0...height)
		{
			var y = row * stride;
			var u = picture.getOffset(1) + (row >> 1) * chromaStride;
			var v = picture.getOffset(2) + (row >> 1) * chromaStride;

			for (x in 0...width)
			{
				if ((x & 1) == 0)
				{
					var cu = data.get(u++) - 128;
					var cv = data.get(v++) - 128;
					red = RED_V * cv;
					green = GREEN_U * cu + GREEN_V * cv;
					blue = BLUE_U * cu;
				}

				var luma = (data.get(y + x) - 16) * Y_FACTOR;
				out.set(to + redOffset, clampByte((luma + red) >> 8));
				out.set(to + 1, clampByte((luma - green) >> 8));
				out.set(to + blueOffset, clampByte((luma + blue) >> 8));
				out.set(to + 3, 255);
				to += 4;
			}
		}

		if (alphaShown) writeAlpha(out);
	}

	// Colors that a lossy codec left brighter than the alpha allows are lowered to it
	private function writeAlpha(out:Bytes):Void
	{
		var plane = alpha.getPicture();
		if (plane.width < width || plane.height < height) return;

		var data = plane.data;
		var to = 0;

		for (row in 0...height)
		{
			var from = row * plane.width;

			for (x in 0...width)
			{
				var value = data.get(from + x);
				if (out.get(to) > value) out.set(to, value);
				if (out.get(to + 1) > value) out.set(to + 1, value);
				if (out.get(to + 2) > value) out.set(to + 2, value);
				out.set(to + 3, value);
				to += 4;
			}
		}
	}
}
