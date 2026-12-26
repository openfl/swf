package swf.utils;

import haxe.io.Bytes;

/**
	The CRC32 of some bytes, as `haxe.crypto.Crc32.make` gives it.

	On Neko, which the command-line tool runs on, it is zlib's, through the
	`update_crc32` primitive of Neko's zlib library. `haxe.crypto.Crc32` works
	a bit at a time, which Neko runs slowly: it took a quarter of the time of
	exporting a library with many bitmaps, and zlib's takes a few milliseconds
	for tens of megabytes.
**/
class Crc32
{
	#if neko
	private static var int32New:Dynamic;
	private static var updateCRC32:Dynamic;
	#end

	public static function make(data:Bytes):Int
	{
		#if neko
		if (updateCRC32 == null)
		{
			int32New = neko.Lib.load("std", "int32_new", 1);
			updateCRC32 = neko.Lib.load("zlib", "update_crc32", 4);
		}

		// The primitive takes the CRC so far as a boxed int32, 0 to start
		return updateCRC32(int32New(0), data.getData(), 0, data.length);
		#else
		return haxe.crypto.Crc32.make(data);
		#end
	}
}
