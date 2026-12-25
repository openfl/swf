package tests;

import swf.data.SWFGlyphEntry;
import swf.data.SWFMatrix;
import swf.data.SWFRectangle;
import swf.data.SWFShape;
import swf.data.SWFTextRecord;
import swf.tags.TagDefineEditText;
import swf.tags.TagDefineFont;
import swf.tags.TagDefineFont2;
import swf.tags.TagDefineFont3;
import swf.tags.TagDefineFontInfo;
import swf.tags.TagDefineFontInfo2;
import swf.tags.TagDefineText;

/**
	Creates fonts and the texts that use them. Each letter is a box, half an em wide and
	three quarters of an em high, so text of `TEXT_HEIGHT` has letters of 50x75 pixels.
**/
class FontBuilder
{
	public static inline var TEXT_HEIGHT:Int = 2000;

	/** The oldest kind of font has outlines only, its characters are in a DefineFontInfo tag **/
	public static function createFont(characterId:Int, letters:String):TagDefineFont
	{
		var font = new TagDefineFont();
		font.characterId = characterId;
		addGlyphs(font, letters, 1024);
		return font;
	}

	public static function createFont2(characterId:Int, letters:String):TagDefineFont2
	{
		return fillFont(new TagDefineFont2(), characterId, letters, 1024);
	}

	public static function createFont3(characterId:Int, letters:String):TagDefineFont3
	{
		return fillFont(new TagDefineFont3(), characterId, letters, 20480);
	}

	public static function createFontInfo(fontId:Int, letters:String, wideCodes:Bool = false):TagDefineFontInfo
	{
		return fillFontInfo(new TagDefineFontInfo(), fontId, letters, wideCodes);
	}

	public static function createFontInfo2(fontId:Int, letters:String):TagDefineFontInfo2
	{
		return fillFontInfo(new TagDefineFontInfo2(), fontId, letters, true);
	}

	public static function createText(characterId:Int, fontId:Int, glyphs:Array<Int>):TagDefineText
	{
		var record = new SWFTextRecord();
		record.type = 1;
		record.fontId = fontId;
		record.textColor = 0xFF0000;
		record.textHeight = TEXT_HEIGHT;
		record.xOffset = 0;
		record.yOffset = 0;
		for (index in glyphs)
		{
			var entry = new SWFGlyphEntry();
			entry.index = index;
			entry.advance = Std.int(TEXT_HEIGHT / 2);
			record.glyphEntries.push(entry);
		}

		var text = new TagDefineText();
		text.characterId = characterId;
		text.textBounds = createRectangle();
		text.textMatrix = new SWFMatrix();
		text.records.push(record);
		return text;
	}

	public static function createEditText(characterId:Int, fontId:Int, useOutlines:Bool = true):TagDefineEditText
	{
		var text = new TagDefineEditText();
		text.characterId = characterId;
		text.bounds = createRectangle();
		text.variableName = "";
		text.hasFont = true;
		text.fontId = fontId;
		text.fontHeight = TEXT_HEIGHT;
		text.useOutlines = useOutlines;
		return text;
	}

	private static function fillFont<T:TagDefineFont2>(font:T, characterId:Int, letters:String, em:Int):T
	{
		font.characterId = characterId;
		font.fontName = "Test";
		font.languageCode = 0;
		font.hasLayout = true;
		font.shiftJIS = font.smallText = font.ansi = font.wideOffsets = font.italic = font.bold = false;
		font.wideCodes = true;
		font.ascent = Std.int(em * 3 / 4);
		font.descent = Std.int(em / 4);
		font.leading = Std.int(em / 8);
		addGlyphs(font, letters, em);
		for (i in 0...letters.length)
		{
			font.codeTable.push(letters.charCodeAt(i));
			font.fontAdvanceTable.push(Std.int(em / 2));
			font.fontBoundsTable.push(createRectangle());
		}
		return font;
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

	private static function addGlyphs(font:TagDefineFont, letters:String, em:Int):Void
	{
		for (i in 0...letters.length)
		{
			font.glyphShapeTable.push(createGlyph(Std.int(em / 2), Std.int(em * 3 / 4)));
		}
	}

	private static function createRectangle():SWFRectangle
	{
		var rectangle = new SWFRectangle();
		rectangle.xmin = rectangle.xmax = rectangle.ymin = rectangle.ymax = 0;
		return rectangle;
	}

	private static function createGlyph(width:Int, height:Int):SWFShape
	{
		// glyphs have no styles of their own, fill 1 is the color of the text
		return new ShapeBuilder()
			.move(0, 0, -1, 1)
			.lineTo(0, -height)
			.lineTo(width, 0)
			.lineTo(0, height)
			.lineTo(-width, 0)
			.edges();
	}
}
