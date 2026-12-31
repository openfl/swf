package swf.video;

import haxe.io.Bytes;
import haxe.io.BytesBuffer;
import swf.video.FLVFile.FLVTag;

/**
	Takes the sound out of an FLV file, as a file that anything plays: MP3 stays as it is, and uncompressed sound becomes a
	WAV file. Its time is that of the video, so where the FLV file has no sound, it is silent.
**/
#if !openfl_debug
@:fileXml('tags="haxe,release"')
@:noDebug
#end
class FLVSound
{
	// Shorter gaps, in seconds, come from the times being whole milliseconds or from encoders that lost their count
	private static inline var MIN_GAP:Float = 0.1;
	// A damaged file can say it has any time without sound
	private static inline var MAX_SILENCE:Int = 1 << 26;

	private static var BITRATES:Array<Int> = [
		0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320,
		0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160
	];
	private static var RATES:Array<Int> = [44100, 48000, 32000];

	/** The file, or `null` when there is no sound in it **/
	public var bytes(default, null):Bytes;

	/** How long it plays, in seconds **/
	public var length(default, null):Float;

	public var mimeType(default, null):String;

	private var buffer:BytesBuffer;
	private var file:FLVFile;
	private var silence:Int;

	public function new(file:FLVFile)
	{
		this.file = file;
		length = 0;
		silence = 0;
		if (file.audioTags.length == 0) return;

		var flags = file.bytes.get(file.audioTags[0].position);
		buffer = new BytesBuffer();

		if (isMP3(flags))
		{
			addMP3();
			mimeType = "audio/mpeg";
			if (length > 0) bytes = buffer.getBytes();
		}
		else
		{
			var size = addPCM();
			mimeType = "audio/wav";
			length = Std.int(size / getSampleSize(flags)) / getRate(flags);
			if (size > 0) bytes = addWAVHeader(buffer.getBytes());
		}

		buffer = null;
	}

	/**
		How long the sound of a tag plays, in seconds
	**/
	public static function getLength(bytes:Bytes, tag:FLVTag):Float
	{
		var flags = bytes.get(tag.position);
		if (!isMP3(flags)) return Std.int((tag.size - 1) / getSampleSize(flags)) / getRate(flags);

		var length = 0.0;
		var position = tag.position + 1;
		var end = tag.position + tag.size;

		while (position + 4 <= end)
		{
			var size = getMP3Size(bytes, position);

			if (size > 0)
			{
				length += getMP3Length(bytes, position);
				position += size;
			}
			else
			{
				position++;
			}
		}

		return length;
	}

	private function addMP3():Void
	{
		var data = file.bytes;

		for (tag in file.audioTags)
		{
			if (!isMP3(data.get(tag.position))) continue;

			var position = tag.position + 1;
			var end = tag.position + tag.size;
			var first = true;

			while (position + 4 <= end)
			{
				var size = getMP3Size(data, position);

				if (size == 0)
				{
					position++;
					continue;
				}

				if (first && !addMP3Silence(position, tag.time / 1000)) return;
				first = false;

				if (position + size <= end) buffer.addBytes(data, position, size);
				else addSilentFrame(position, size);

				length += getMP3Length(data, position);
				position += size;
			}
		}
	}

	private function addMP3Silence(position:Int, time:Float):Bool
	{
		if (time - length < MIN_GAP) return true;

		var size = getMP3Size(file.bytes, position);
		var frame = getMP3Length(file.bytes, position);

		while (length + frame <= time)
		{
			silence += size;
			if (silence > MAX_SILENCE) return false;
			addSilentFrame(position, size);
			length += frame;
		}

		return true;
	}

	private function addPCM():Int
	{
		var data = file.bytes;
		var flags = data.get(file.audioTags[0].position);
		var sampleSize = getSampleSize(flags);
		var rate = getRate(flags);
		var size = 0;

		for (tag in file.audioTags)
		{
			// The codec says no more than who encoded it, as all machines were little-endian
			var other = data.get(tag.position);
			if (isMP3(other) || (other & 15) != (flags & 15)) continue;

			var gap = Std.int(Math.min(tag.time / 1000 * rate - size / sampleSize, MAX_SILENCE)) * sampleSize;

			if (gap > MIN_GAP * rate * sampleSize)
			{
				silence += gap;
				if (silence > MAX_SILENCE) break;

				var quiet = Bytes.alloc(gap);
				quiet.fill(0, gap, (flags & 2) != 0 ? 0 : 128);
				buffer.addBytes(quiet, 0, gap);
				size += gap;
			}

			var count = Std.int((tag.size - 1) / sampleSize) * sampleSize;
			buffer.addBytes(data, tag.position + 1, count);
			size += count;
		}

		return size;
	}

	// A frame that sends nothing. The first bits of its third part would say what it takes from the frames before.
	private function addSilentFrame(position:Int, size:Int):Void
	{
		var frame = Bytes.alloc(size);
		frame.fill(0, size, 0);
		frame.blit(0, file.bytes, position, 4);
		// Without a checksum, which would be wrong
		frame.set(1, frame.get(1) | 1);
		buffer.addBytes(frame, 0, size);
	}

	private function addWAVHeader(samples:Bytes):Bytes
	{
		var flags = file.bytes.get(file.audioTags[0].position);
		var channels = (flags & 1) != 0 ? 2 : 1;
		var rate = getRate(flags);
		var sampleSize = getSampleSize(flags);

		var wav = Bytes.alloc(44 + samples.length);
		wav.blit(0, Bytes.ofString("RIFF    WAVEfmt "), 0, 16);
		wav.setInt32(4, 36 + samples.length);
		wav.setInt32(16, 16);
		wav.setUInt16(20, 1);
		wav.setUInt16(22, channels);
		wav.setInt32(24, rate);
		wav.setInt32(28, rate * sampleSize);
		wav.setUInt16(32, sampleSize);
		wav.setUInt16(34, (flags & 2) != 0 ? 16 : 8);
		wav.blit(36, Bytes.ofString("data"), 0, 4);
		wav.setInt32(40, samples.length);
		wav.blit(44, samples, 0, samples.length);
		return wav;
	}

	private static function getMP3Length(bytes:Bytes, position:Int):Float
	{
		return (isMPEG1(bytes, position) ? 1152 : 576) / getMP3Rate(bytes, position);
	}

	private static function getMP3Rate(bytes:Bytes, position:Int):Int
	{
		// MPEG 1, 2 and 2.5
		var version = (bytes.get(position + 1) >> 3) & 3;
		return RATES[(bytes.get(position + 2) >> 2) & 3] >> (version == 3 ? 0 : (version == 2 ? 1 : 2));
	}

	/** Returns 0 for four bytes that begin no frame of layer 3 **/
	private static function getMP3Size(bytes:Bytes, position:Int):Int
	{
		var second = bytes.get(position + 1);
		var third = bytes.get(position + 2);
		var bitrate = third >> 4;

		if (bytes.get(position) != 0xFF || (second & 0xE6) != 0xE2 || ((second >> 3) & 3) == 1) return 0;
		if (bitrate == 0 || bitrate == 15 || ((third >> 2) & 3) == 3) return 0;

		var first = isMPEG1(bytes, position);
		return Std.int((first ? 144 : 72) * BITRATES[(first ? 0 : 15) + bitrate] * 1000 / getMP3Rate(bytes, position)) + ((third >> 1) & 1);
	}

	private static inline function getRate(flags:Int):Int
	{
		return 44100 >> (3 - ((flags >> 2) & 3));
	}

	private static inline function getSampleSize(flags:Int):Int
	{
		return ((flags & 2) != 0 ? 2 : 1) * ((flags & 1) != 0 ? 2 : 1);
	}

	private static inline function isMP3(flags:Int):Bool
	{
		return (flags >> 4) == FLVFile.AUDIO_MP3 || (flags >> 4) == FLVFile.AUDIO_MP3_8000;
	}

	private static inline function isMPEG1(bytes:Bytes, position:Int):Bool
	{
		return ((bytes.get(position + 1) >> 3) & 3) == 3;
	}
}
