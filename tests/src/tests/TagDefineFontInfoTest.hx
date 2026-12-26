package tests;

import swf.SWFData;
import swf.tags.TagDefineFontInfo;
import swf.tags.TagDefineFontInfo2;
import utest.Assert;
import utest.Test;

class TagDefineFontInfoTest extends Test
{
	public function testCodes():Void
	{
		var parsed = new TagDefineFontInfo();
		check(FontBuilder.createFontInfo(1, "AB"), parsed);
		Assert.isFalse(parsed.wideCodes);
	}

	public function testWideCodes():Void
	{
		// each code is two bytes, it used to read as many codes as there are bytes
		var parsed = new TagDefineFontInfo();
		check(FontBuilder.createFontInfo(1, "AB", true), parsed);
		Assert.isTrue(parsed.wideCodes);
	}

	public function testFontInfo2():Void
	{
		check(FontBuilder.createFontInfo2(1, "AB"), new TagDefineFontInfo2());
	}

	public function testNameWithNull():Void
	{
		// the null that may end the name is not one of the codes
		var info = FontBuilder.createFontInfo(1, "AB");
		info.fontName = "Test" + String.fromCharCode(0);
		check(info, new TagDefineFontInfo());
	}

	public function testNameOfOldFiles():Void
	{
		// one letter, A, for a font with a name in the code page of an old computer, then without a name
		checkName("Caf\u00E9", [1, 0, 4, 0x43, 0x61, 0x66, 0xE9, 0, 65]);
		checkName("", [1, 0, 0, 0, 65]);
	}

	private static function checkName(expected:String, values:Array<Int>):Void
	{
		var data = new SWFData();
		data.writeBytes(RawTag.createBytes(values));
		data.writeUI16(0x4242);
		data.position = 0;
		var parsed = new TagDefineFontInfo();
		parsed.parse(data, values.length, 5);
		Assert.equals(expected, parsed.fontName);
		Assert.same([65], parsed.codeTable);
	}

	private static function check(info:TagDefineFontInfo, parsed:TagDefineFontInfo):Void
	{
		var data = new SWFData();
		info.publish(data, 10);
		// the tag after this one
		data.writeUI16(0x4242);
		data.writeUI16(0x4242);

		data.position = 0;
		var header = data.readTagHeader();
		var end:Int = data.position + header.contentLength;
		parsed.parse(data, header.contentLength, 10);
		var position:Int = data.position;
		Assert.equals(end, position);
		Assert.equals(1, parsed.fontId);
		Assert.equals("Test", parsed.fontName);
		Assert.same([65, 66], parsed.codeTable);
	}
}
