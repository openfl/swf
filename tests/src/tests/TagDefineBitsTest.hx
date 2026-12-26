package tests;

import openfl.display.BitmapData;
import openfl.utils.ByteArray;
import swf.SWFData;
import swf.tags.TagDefineBits;
import swf.tags.TagDefineBitsJPEG2;
import swf.tags.TagDefineBitsJPEG3;
import swf.tags.TagDefineBitsJPEG4;
import utest.Assert;
import utest.Test;

class TagDefineBitsTest extends Test
{
	/**
		Image decoders stop at the first end marker, so an image in several parts has to be
		joined, in files of every version. It used to be done before version 8 only.
	**/
	public function testPartsAreJoined():Void
	{
		var expected = JPEGBuilder.toHex(JPEGBuilder.createImage());
		for (version in [6, 7, 8, 10])
		{
			for (image in [
				JPEGBuilder.createImage(),
				JPEGBuilder.createTwoParts(),
				JPEGBuilder.createWithWrongHeader(),
				JPEGBuilder.createWithEmptyPart()
			])
			{
				var message = JPEGBuilder.toHex(image).substr(0, 12) + " in version " + version;

				var jpeg2 = new TagDefineBitsJPEG2();
				jpeg2.characterId = 1;
				jpeg2.bitmapData.writeBytes(image);
				Assert.equals(expected, JPEGBuilder.toHex(reparse(jpeg2, new TagDefineBitsJPEG2(), version).bitmapData), message);

				var jpeg3 = new TagDefineBitsJPEG3();
				jpeg3.characterId = 1;
				jpeg3.bitmapData.writeBytes(image);
				jpeg3.bitmapAlphaData.writeBytes(RawTag.createBytes([1, 2, 3]));
				var parsed = reparse(jpeg3, new TagDefineBitsJPEG3(), version);
				Assert.equals(expected, JPEGBuilder.toHex(parsed.bitmapData), message);
				Assert.equals("010203", JPEGBuilder.toHex(parsed.bitmapAlphaData), message);
			}
		}
	}

	public function testPartsAreJoinedInJPEG4():Void
	{
		var image = JPEGBuilder.createTwoParts();
		var data = new SWFData();
		data.writeUI16(1);
		data.writeUI32(image.length);
		data.writeFIXED8(0);
		data.writeBytes(image);
		var length = data.length;
		data.writeUI32(0);
		data.position = 0;

		var tag = new TagDefineBitsJPEG4();
		tag.parse(data, length, 10);
		Assert.equals(JPEGBuilder.toHex(JPEGBuilder.createImage()), JPEGBuilder.toHex(tag.bitmapData));
	}

	/** The markers of a preview are not the image's own, it used to lose four bytes at each of them **/
	public function testPreviewIsKept():Void
	{
		var expected = JPEGBuilder.toHex(JPEGBuilder.createWithPreview());
		for (version in [6, 10])
		{
			var tag = new TagDefineBitsJPEG2();
			tag.characterId = 1;
			tag.bitmapData.writeBytes(JPEGBuilder.createWithPreview());
			Assert.equals(expected, JPEGBuilder.toHex(reparse(tag, new TagDefineBitsJPEG2(), version).bitmapData));
		}
	}

	/** Images that are cut short, or have a segment that is longer than the image **/
	public function testBrokenImages():Void
	{
		checkBroken("ffd8", [0xFF, 0xD8]);
		checkBroken("ffd8ff", [0xFF, 0xD8, 0xFF]);
		checkBroken("ffd8ffdbffff0102", [0xFF, 0xD8, 0xFF, 0xDB, 0xFF, 0xFF, 1, 2]);
		checkBroken("ffd8ffdb00000102", [0xFF, 0xD8, 0xFF, 0xDB, 0, 0, 1, 2]);
		// an end without a start behind it
		checkBroken("ffd8ffd900000000", [0xFF, 0xD8, 0xFF, 0xD9, 0, 0, 0, 0]);
		checkBroken("ffd8ffd9ff00ffc4", [0xFF, 0xD8, 0xFF, 0xD9, 0xFF, 0, 0xFF, 0xC4]);
		checkBroken("ffd8ffd900d8ffc4", [0xFF, 0xD8, 0xFF, 0xD9, 0, 0xD8, 0xFF, 0xC4]);
		// something that is no marker, and then the picture itself: neither is searched
		checkBroken("ffd800d9ffd8ffc4", [0xFF, 0xD8, 0, 0xD9, 0xFF, 0xD8, 0xFF, 0xC4]);
		checkBroken("ffd8ffda0002ffd9ffd8ffc4", [0xFF, 0xD8, 0xFF, 0xDA, 0, 2, 0xFF, 0xD9, 0xFF, 0xD8, 0xFF, 0xC4]);
		// only the end and the start that are left out
		checkBroken("", [0xFF, 0xD9, 0xFF, 0xD8]);
	}

	/** Any number of 0xFF bytes may be in front of a marker **/
	public function testFillBytes():Void
	{
		checkBroken("ffd8ffffdb0002ffffc4", [0xFF, 0xD8, 0xFF, 0xFF, 0xDB, 0, 2, 0xFF, 0xD9, 0xFF, 0xD8, 0xFF, 0xFF, 0xC4]);
	}

	private static function checkBroken(expected:String, values:Array<Int>):Void
	{
		var tag = new TagDefineBitsJPEG2();
		tag.characterId = 1;
		tag.bitmapData.writeBytes(RawTag.createBytes(values));
		Assert.equals(expected, JPEGBuilder.toHex(reparse(tag, new TagDefineBitsJPEG2(), 10).bitmapData));
	}

	// Loading an image takes time on HTML5, and Flash has no BitmapData.fromBytes()
	#if (!flash && !js)
	/** The tables of these images are in a tag of their own, without them no decoder can open one **/
	public function testRuntimeBitmapUsesTheTables():Void
	{
		checkBitmap(new SWFBuilder().add(createTables(JPEGBuilder.createTables())).add(createBits(1, JPEGBuilder.createPicture())));
	}

	/** An empty JPEGTables tag says that each image has its own tables **/
	public function testRuntimeBitmapWithoutTables():Void
	{
		checkBitmap(new SWFBuilder().add(createTables(new ByteArray())).add(createBits(1, JPEGBuilder.createImage())));
		checkBitmap(new SWFBuilder().add(createBits(1, JPEGBuilder.createImage())));
	}

	private static function checkBitmap(builder:SWFBuilder):Void
	{
		var bitmapData = new swf.runtime.Bitmap(builder.parse().getCharacter(1)).bitmapData;
		checkPixels(bitmapData);
	}
	#end

	public static function checkPixels(bitmapData:BitmapData):Void
	{
		Assert.notNull(bitmapData);
		if (bitmapData == null) return;
		Assert.equals(16, bitmapData.width);
		Assert.equals(8, bitmapData.height);
		Assert.equals(0x000000, bitmapData.getPixel(2, 4));
		Assert.equals(0xFFFFFF, bitmapData.getPixel(13, 4));
	}

	public static function createTables(tables:ByteArray):RawTag
	{
		return new RawTag(swf.tags.TagJPEGTables.TYPE, tables);
	}

	public static function createBits(characterId:Int, picture:ByteArray):TagDefineBits
	{
		var tag = new TagDefineBits();
		tag.characterId = characterId;
		tag.bitmapData.writeBytes(picture);
		return tag;
	}

	private static function reparse<T:TagDefineBits>(tag:T, parsed:T, version:Int):T
	{
		var data = new SWFData();
		tag.publish(data, version);
		data.position = 0;
		var header = data.readTagHeader();
		parsed.parse(data, header.contentLength, version);
		return parsed;
	}
}
