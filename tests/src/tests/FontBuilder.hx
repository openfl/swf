package tests;

import swf.tags.TagDefineFontInfo;
import swf.tags.TagDefineFontInfo2;

// Creates the tags of fonts
class FontBuilder
{
	public static function createFontInfo(fontId:Int, letters:String, wideCodes:Bool = false):TagDefineFontInfo
	{
		return fillFontInfo(new TagDefineFontInfo(), fontId, letters, wideCodes);
	}

	public static function createFontInfo2(fontId:Int, letters:String):TagDefineFontInfo2
	{
		return fillFontInfo(new TagDefineFontInfo2(), fontId, letters, true);
	}

	private static function fillFontInfo<T:TagDefineFontInfo>(info:T, fontId:Int, letters:String, wideCodes:Bool):T
	{
		info.fontId = fontId;
		info.fontName = "Test";
		info.smallText = info.shiftJIS = info.ansi = false;
		info.italic = info.bold = true;
		info.wideCodes = wideCodes;
		for (i in 0...letters.length)
		{
			info.codeTable.push(letters.charCodeAt(i));
		}
		return info;
	}
}
