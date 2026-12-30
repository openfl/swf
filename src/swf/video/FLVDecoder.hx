package swf.video;

import haxe.io.Bytes;
import swf.video.FLVFile.FLVTag;

/**
	Decodes the pictures of an FLV file with Sorenson H.263 or VP6 video
**/
#if !openfl_debug
@:fileXml('tags="haxe,release"')
@:noDebug
#end
class FLVDecoder
{
	// How many frames are tried for a first picture
	private static inline var MAX_FIRST_FRAMES:Int = 16;

	// BT.601 in studio range, in 256ths, with the numbers of Adobe's player. They were measured against it, in AIR 32 and in
	// the stand-alone player 32, and are not those of the textbook: it always rounds down, and its white is 254. More exact
	// numbers would give other colors than Flash.
	private static inline var Y_FACTOR:Int = 298;
	private static inline var RED_V:Int = 408;
	private static inline var GREEN_U:Int = 100;
	private static inline var GREEN_V:Int = 208;
	private static inline var BLUE_U:Int = 516;

	public var height(default, null):Int;
	public var width(default, null):Int;

	private var alpha:VP6Decoder;
	private var alphaShown:Bool;
	private var file:FLVFile;
	private var picture:DecodedPicture;
	private var sorenson:SorensonDecoder;
	private var vp6:VP6Decoder;

	public function new(file:FLVFile)
	{
		this.file = file;
		width = 0;
		height = 0;
		alphaShown = false;
	}

	/**
		Decodes the picture of a tag, which `writeBGRA` and `writeRGBA` give until the next call. The tags have to come in
		order from a key frame on. Returns `false` when the tag is damaged or has no picture to build on, and the picture
		before then stays.
	**/
	public function decode(tag:FLVTag):Bool
	{
		if (decodeTag(tag)) return true;

		if (tag.key)
		{
			// The frames after it build on it, also when too little is left of it for a decoder to see that
			if (sorenson != null) sorenson.waitForKeyFrame();
			if (vp6 != null) vp6.waitForKeyFrame();
		}

		return false;
	}

	/**
		Decodes the first picture, which tells the size. Returns `false` when there is none.
	**/
	public function decodeFirst():Bool
	{
		for (i in 0...file.videoTags.length)
		{
			if (i == MAX_FIRST_FRAMES) break;
			if (decode(file.videoTags[i])) return true;
		}

		return false;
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

	private function decodeTag(tag:FLVTag):Bool
	{
		var bytes = file.bytes;
		var codec = FLVFile.getVideoCodec(bytes.get(tag.position));
		var header = FLVFile.getVideoHeaderSize(codec);
		var start = tag.position + header;
		var length = tag.size - header;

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
			// The alpha is a video of its own behind the first one
			var size = FLVFile.readUInt24(bytes, tag.position + 2);

			if (size > length)
			{
				if (tag.key && alpha != null) alpha.waitForKeyFrame();
				return false;
			}

			if (alpha == null) alpha = new VP6Decoder();
			if (alpha.decode(bytes, start + size, length - size)) alphaShown = true;
			else if (tag.key) alpha.waitForKeyFrame();
			length = size;
		}
		else
		{
			alphaShown = false;
		}

		if (vp6 == null) vp6 = new VP6Decoder();
		if (!vp6.decode(bytes, start, length)) return false;

		// The second byte says by how much the picture is smaller than its macroblocks
		var crop = bytes.get(tag.position + 1);
		picture = vp6.getPicture();
		width = picture.width - (crop >> 4);
		height = picture.height - (crop & 15);
		return true;
	}

	private function write(out:Bytes, redOffset:Int, blueOffset:Int):Void
	{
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
