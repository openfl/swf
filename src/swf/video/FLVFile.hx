package swf.video;

import haxe.io.Bytes;

/**
	Finds the pictures and the sound in an FLV file of old, with Sorenson H.263 or VP6 video, or with MP3 or uncompressed
	sound. `FLVDecoder` decodes the pictures, and `FLVSound` takes out the sound.
**/
#if !openfl_debug
@:fileXml('tags="haxe,release"')
@:noDebug
#end
class FLVFile
{
	public static inline var AUDIO_MP3:Int = 2;
	public static inline var AUDIO_MP3_8000:Int = 14;
	public static inline var AUDIO_PCM:Int = 0;
	public static inline var AUDIO_PCM_LITTLE_ENDIAN:Int = 3;
	public static inline var VIDEO_SORENSON:Int = 2;
	public static inline var VIDEO_VP6:Int = 4;
	public static inline var VIDEO_VP6_ALPHA:Int = 5;

	private static inline var NONE:Int = -1;
	private static inline var HEADER_SIZE:Int = 9;
	// More than sixteen hours of pictures and sound
	private static inline var MAX_TAGS:Int = 1 << 22;
	private static inline var TAG_HEADER_SIZE:Int = 11;
	private static inline var TAG_AUDIO:Int = 8;
	private static inline var TAG_VIDEO:Int = 9;
	private static inline var TAG_SCRIPT:Int = 18;

	public var audioTags(default, null):Array<FLVTag>;
	public var bytes(default, null):Bytes;

	/** Where the sound or the picture ends, whichever is later, in seconds **/
	public var duration(default, null):Float;

	public var frameRate(default, null):Float;
	public var transparent(default, null):Bool;
	public var videoTags(default, null):Array<FLVTag>;

	/**
		Reads where the pictures and the sound are. There are none in a file with other codecs.
	**/
	public function new(bytes:Bytes)
	{
		this.bytes = bytes;
		audioTags = [];
		videoTags = [];
		duration = 0;
		frameRate = 0;
		transparent = false;

		if (!isFLV(bytes)) return;

		readTags();
		setTimes();
	}

	/**
		Whether the picture or the sound of the FLV file that starts with these bytes can be read here, by the codecs of the
		first of each. FLV files with H.264 cannot.
	**/
	public static function canDecode(bytes:Bytes):Bool
	{
		if (!isFLV(bytes)) return false;

		// The header says which streams there are, but in many files it is wrong
		var position = getFirstTag(bytes);
		var audio = NONE;
		var video = NONE;

		while (position >= 0 && position < bytes.length - TAG_HEADER_SIZE && (audio == NONE || video == NONE))
		{
			var type = bytes.get(position);
			var size = readUInt24(bytes, position + 1);
			var flags = bytes.get(position + TAG_HEADER_SIZE);

			if (type == TAG_AUDIO)
			{
				if (audio == NONE && size > 1) audio = flags >> 4;
			}
			else if (type == TAG_VIDEO)
			{
				if (video == NONE && size > 1) video = getVideoCodec(flags);
			}
			else if (type != TAG_SCRIPT)
			{
				break;
			}

			position += TAG_HEADER_SIZE + size + 4;
		}

		return canDecodeAudio(audio) || canDecodeVideo(video);
	}

	public static function isFLV(bytes:Bytes):Bool
	{
		return bytes != null && bytes.length >= HEADER_SIZE && bytes.get(0) == 0x46 && bytes.get(1) == 0x4C && bytes.get(2) == 0x56 && bytes.get(3) == 1;
	}

	/**
		The video codec that the first byte of a tag says, or -1 for a command to the player, which holds no picture
	**/
	public static inline function getVideoCodec(flags:Int):Int
	{
		return (flags >> 4) == 5 ? NONE : flags & 15;
	}

	/**
		Where a frame starts behind the tag's own bytes
	**/
	public static inline function getVideoHeaderSize(codec:Int):Int
	{
		return codec == VIDEO_SORENSON ? 1 : (codec == VIDEO_VP6_ALPHA ? 5 : 2);
	}

	/**
		The last tag that starts by a time in seconds, or the first one
	**/
	public static function getTagAt(tags:Array<FLVTag>, time:Float):Int
	{
		// The times are whole milliseconds, which seconds can't hold exactly
		time = time * 1000 + 0.5;
		var low = 0;
		var high = tags.length;

		while (high - low > 1)
		{
			var middle = (low + high) >> 1;
			if (tags[middle].time <= time) low = middle;
			else high = middle;
		}

		return low;
	}

	public static inline function readUInt24(bytes:Bytes, position:Int):Int
	{
		return (bytes.get(position) << 16) | (bytes.get(position + 1) << 8) | bytes.get(position + 2);
	}

	private static inline function canDecodeAudio(codec:Int):Bool
	{
		return codec == AUDIO_MP3 || codec == AUDIO_MP3_8000 || codec == AUDIO_PCM || codec == AUDIO_PCM_LITTLE_ENDIAN;
	}

	private static inline function canDecodeVideo(codec:Int):Bool
	{
		return codec == VIDEO_SORENSON || codec == VIDEO_VP6 || codec == VIDEO_VP6_ALPHA;
	}

	private static function getFirstTag(bytes:Bytes):Int
	{
		// The size of the header, and after it the size of the tag before, of which there is none
		var size = (bytes.get(5) << 24) | readUInt24(bytes, 6);
		if (size < 0 || size > bytes.length) return bytes.length;
		return (size < HEADER_SIZE ? HEADER_SIZE : size) + 4;
	}

	private function readTags():Void
	{
		var position = getFirstTag(bytes);
		var videoCodec = NONE;
		var audioClock = new FLVClock();
		var videoClock = new FLVClock();

		while (position < bytes.length - TAG_HEADER_SIZE && audioTags.length + videoTags.length < MAX_TAGS)
		{
			// Anything else, or the bit for encrypted tags, and the file is damaged
			var type = bytes.get(position);
			if (type != TAG_AUDIO && type != TAG_VIDEO && type != TAG_SCRIPT) break;

			var size = readUInt24(bytes, position + 1);
			// The highest byte comes last. Some files start a little below 0.
			var time = (bytes.get(position + 7) << 24) | readUInt24(bytes, position + 4);
			var start = position + TAG_HEADER_SIZE;
			var flags = bytes.get(start);
			position = start + size + 4;

			if (type == TAG_AUDIO)
			{
				if (size > 1 && canDecodeAudio(flags >> 4)) audioTags.push(new FLVTag(start, size, audioClock.get(time), false));
			}
			else if (type == TAG_VIDEO)
			{
				var codec = getVideoCodec(flags);

				// Frames without a byte leave the picture as it is
				if (!canDecodeVideo(codec) || size <= getVideoHeaderSize(codec)) continue;
				if (videoCodec != NONE && (codec == VIDEO_SORENSON) != (videoCodec == VIDEO_SORENSON)) continue;

				videoCodec = codec;
				videoTags.push(new FLVTag(start, size, videoClock.get(time), (flags >> 4) == 1));
				if (codec == VIDEO_VP6_ALPHA) transparent = true;
			}
		}

		// The last one may be cut off
		if (audioTags.length > 0 && !isWhole(audioTags[audioTags.length - 1])) audioTags.pop();
		if (videoTags.length > 0 && !isWhole(videoTags[videoTags.length - 1])) videoTags.pop();
	}

	private function isWhole(tag:FLVTag):Bool
	{
		return tag.position + tag.size <= bytes.length;
	}

	private function setTimes():Void
	{
		// Both streams start from the same time, which needn't be 0 in a file that was cut out of another
		var start = Math.POSITIVE_INFINITY;
		if (audioTags.length > 0) start = audioTags[0].time;
		if (videoTags.length > 0 && videoTags[0].time < start) start = videoTags[0].time;

		for (tag in audioTags) tag.time -= start;
		for (tag in videoTags) tag.time -= start;

		if (audioTags.length > 0)
		{
			var tag = audioTags[audioTags.length - 1];
			duration = tag.time / 1000 + FLVSound.getLength(bytes, tag);
		}

		if (videoTags.length > 0)
		{
			var end = videoTags[videoTags.length - 1].time / 1000;
			var length = end - videoTags[0].time / 1000;

			if (length > 0) frameRate = Math.min((videoTags.length - 1) / length, 1000);

			// A last frame, and an only one the more, stays until the sound ends
			duration = Math.max(duration, end + (frameRate > 0 ? 1 / frameRate : Math.max(duration - end, 0.1)));
		}
	}
}

/**
	The place of a picture or a piece of sound, behind the header of its tag, and its time in milliseconds
**/
class FLVTag
{
	public var key(default, null):Bool;
	public var position(default, null):Int;
	public var size(default, null):Int;
	public var time:Float;

	public function new(position:Int, size:Int, time:Float, key:Bool)
	{
		this.position = position;
		this.size = size;
		this.time = time;
		this.key = key;
	}
}

/**
	A stream's place on the timeline while the tags are read
**/
private class FLVClock
{
	// A stream that goes back by more than this, in milliseconds, starts again, as in files that were joined
	private static inline var RESTART:Int = 1000;

	private var last:Float;
	private var offset:Float;
	private var started:Bool;

	public function new()
	{
		last = 0;
		offset = 0;
		started = false;
	}

	public function get(time:Float):Float
	{
		if (!started) started = true;
		else if (time + offset < last - RESTART) offset = last - time;

		last = Math.max(last, time + offset);
		return last;
	}
}
