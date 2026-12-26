package tests;

import openfl.utils.ByteArray;

/**
	A JPEG image of 16x8 pixels, black on the left and white on the right, whole or in the two
	parts that SWF files may split an image into. Each part has its own start and end markers.
**/
class JPEGBuilder
{
	private static inline var START:String = "ffd8";
	private static inline var END:String = "ffd9";
	private static inline var TABLES:String = "ffdb0043000302020302020303030304030304050805050404050a070706080c0a0c0c0b0a0b0b0d0e12100d0e110e0b0b10"
		+ "16101113141515150c0f171816141812141514ffc400150001010000000000000000000000000000090affc40014100100000000000000000000000000000000";
	private static inline var PICTURE:String = "ffc0000b080008001001011100ffda0008010100003f002a9550";

	public static function createImage():ByteArray
	{
		return createBytes(START + TABLES + PICTURE + END);
	}

	/** The part that a JPEGTables tag has for every DefineBits image **/
	public static function createTables():ByteArray
	{
		return createBytes(START + TABLES + END);
	}

	/** The part that a DefineBits tag has **/
	public static function createPicture():ByteArray
	{
		return createBytes(START + PICTURE + END);
	}

	public static function createTwoParts():ByteArray
	{
		return createBytes(START + TABLES + END + START + PICTURE + END);
	}

	/** An end and a start in front, which files before version 8 can have **/
	public static function createWithWrongHeader():ByteArray
	{
		return createBytes(END + START + START + TABLES + PICTURE + END);
	}

	/** The same after the start of the image **/
	public static function createWithEmptyPart():ByteArray
	{
		return createBytes(START + END + START + TABLES + PICTURE + END);
	}

	/** An image that has another image in one of its segments, as a camera's preview is stored **/
	public static function createWithPreview():ByteArray
	{
		return createBytes(START + "ffe1000a" + START + END + START + END + TABLES + PICTURE + END);
	}

	public static function toHex(bytes:ByteArray):String
	{
		if (bytes == null) return null;
		var hex = new StringBuf();
		for (i in 0...bytes.length)
		{
			hex.add(StringTools.hex(bytes[i], 2).toLowerCase());
		}
		return hex.toString();
	}

	private static function createBytes(hex:String):ByteArray
	{
		var bytes = new ByteArray();
		for (i in 0...Std.int(hex.length / 2))
		{
			bytes.writeByte(Std.parseInt("0x" + hex.substr(i * 2, 2)));
		}
		return bytes;
	}
}
