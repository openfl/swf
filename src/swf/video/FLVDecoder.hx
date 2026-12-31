package swf.video;

import haxe.io.Bytes;
import swf.video.FLVFile.FLVTag;

/**
	Decodes the pictures of an FLV file with Sorenson H.263 or VP6 video. `VideoDecoder` is for frames without a file.
**/
#if !openfl_debug
@:fileXml('tags="haxe,release"')
@:noDebug
#end
class FLVDecoder
{
	// How many frames are tried for a first picture
	private static inline var MAX_FIRST_FRAMES:Int = 16;

	public var height(get, never):Int;
	public var width(get, never):Int;

	private var file:FLVFile;
	private var video:VideoDecoder;

	public function new(file:FLVFile)
	{
		this.file = file;
		// Each tag says its codec and size anew
		video = new VideoDecoder(FLVFile.VIDEO_VP6, 0, 0);
	}

	/**
		Decodes the picture of a tag, which `writeBGRA` and `writeRGBA` give until the next call. The tags have to come in
		order from a key frame on. Returns `false` when the tag is damaged or has no picture to build on, and the picture
		before then stays.
	**/
	public function decode(tag:FLVTag):Bool
	{
		var bytes = file.bytes;
		var codec = FLVFile.getVideoCodec(bytes.get(tag.position));

		// The second byte says by how much the picture is smaller than its macroblocks. H.263 doesn't have it.
		var header = codec == FLVFile.VIDEO_SORENSON ? 1 : 2;
		var crop = codec == FLVFile.VIDEO_SORENSON ? 0 : bytes.get(tag.position + 1);

		return video.decodeFrame(codec, crop, bytes, tag.position + header, tag.size - header, tag.key);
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
		video.reset();
	}

	/**
		Writes the picture as BGRA, in which the colors are multiplied by the alpha
	**/
	public function writeBGRA(out:Bytes):Void
	{
		video.writeBGRA(out);
	}

	/**
		Writes the picture as RGBA, in which the colors are multiplied by the alpha
	**/
	public function writeRGBA(out:Bytes):Void
	{
		video.writeRGBA(out);
	}

	private function get_height():Int
	{
		return video.height;
	}

	private function get_width():Int
	{
		return video.width;
	}
}
