package tests;

import openfl.utils.ByteArray;
import swf.data.consts.SoundCompression;
import swf.data.consts.SoundRate;
import swf.data.consts.SoundSize;
import swf.exporters.SWFLiteExporter;
import swf.exporters.swflite.DynamicTextSymbol;
import swf.exporters.swflite.FontSymbol;
import swf.exporters.swflite.StaticTextSymbol;
import swf.tags.ITag;
import swf.tags.TagDefineFont;
import swf.tags.TagDefineSound;
import utest.Assert;
import utest.Test;

@:access(swf.exporters.swflite.DynamicTextSymbol)
@:access(swf.exporters.swflite.StaticTextSymbol)
class SWFLiteExporterTest extends Test
{
	#if !flash
	public function testSymbolClassZeroIsRoot():Void
	{
		// the document class is linked to character 0, and is not always named *_fla.MainTimeline
		var exporter = new SWFLiteExporter(new SWFBuilder().link(0, "MainDocument").parse());
		Assert.equals("MainDocument", exporter.swfLite.root.className);
	}

	public function testLinkedSoundClassNames():Void
	{
		var data = new ByteArray();
		for (i in 0...16)
		{
			data.writeByte(i);
		}

		var swf = new SWFBuilder()
			.add(TagDefineSound.create(1, SoundCompression.UNCOMPRESSED_LITTLE_ENDIAN, SoundRate.KHZ_11, SoundSize.BIT_16, swf.data.consts.SoundType.MONO, 8, data))
			.add(TagDefineSound.create(2, SoundCompression.SPEEX, SoundRate.KHZ_5, SoundSize.BIT_16, swf.data.consts.SoundType.MONO, 8, data))
			.link(1, "TestSound")
			.link(2, "TestSpeex")
			.parse();

		var exporter = new SWFLiteExporter(swf);
		Assert.equals("TestSound", exporter.soundSymbolClassNames.get(1));
		Assert.equals("TestSpeex", exporter.soundSymbolClassNames.get(2));
		Assert.equals("UNCOMPRESSED_LITTLE_ENDIAN", Std.string(exporter.soundTypes.get(1)));
		Assert.equals("SPEEX", Std.string(exporter.soundTypes.get(2)));
	}

	public function testStaticTextOfDefineFont():Void
	{
		var font = checkStaticText(FontBuilder.createFont(1, "AB"), FontBuilder.createFontInfo2(1, "AB"), "BA");
		Assert.equals("Test", font.name);
		Assert.same([65, 66], font.codes);
		Assert.isTrue(font.bold);
		Assert.isTrue(font.italic);
	}

	public function testStaticTextOfDefineFontWithoutInfo():Void
	{
		// nothing says which characters the letters are, they are drawn all the same
		var font = checkStaticText(FontBuilder.createFont(1, "AB"), null, "");
		Assert.same([], font.codes);
	}

	public function testStaticTextOfDefineFont2():Void
	{
		checkMetrics(checkStaticText(FontBuilder.createFont2(1, "AB"), null, "BA"));
	}

	public function testStaticTextOfDefineFont3():Void
	{
		checkMetrics(checkStaticText(FontBuilder.createFont3(1, "AB"), null, "BA"));
	}

	public function testStaticTextKeepsTheGlyphsItUses():Void
	{
		var exporter = new SWFLiteExporter(new SWFBuilder()
			.add(FontBuilder.createFont2(1, "ABC"))
			.add(FontBuilder.createText(2, 1, [1]))
			.link(2, "Static")
			.parse());
		Assert.same([false, true], describeGlyphs(exporter, 1));
	}

	public function testEditTextKeepsEveryGlyph():Void
	{
		// what dynamic text shows can change at any time, here static text uses one letter of the first font
		var exporter = new SWFLiteExporter(new SWFBuilder()
			.add(FontBuilder.createFont2(1, "A01"))
			.add(FontBuilder.createText(2, 1, [0]))
			.add(FontBuilder.createEditText(3, 1))
			.add(FontBuilder.createFont2(4, "01"))
			.add(FontBuilder.createEditText(5, 4))
			.link(2, "Static")
			.link(3, "Shared")
			.link(5, "Alone")
			.parse());
		Assert.same([true, true, true], describeGlyphs(exporter, 1));
		Assert.same([true, true], describeGlyphs(exporter, 4));
	}

	public function testDeviceTextKeepsNoFont():Void
	{
		// dynamic text takes its line height from an exported font, and a font without glyphs has none to give
		var exporter = new SWFLiteExporter(new SWFBuilder()
			.add(FontBuilder.createFont3(1, "01"))
			.add(FontBuilder.createEditText(2, 1, false))
			.add(FontBuilder.createFont3(3, ""))
			.add(FontBuilder.createEditText(4, 3))
			.link(2, "Device")
			.link(4, "Empty")
			.parse());
		Assert.isTrue(exporter.swfLite.symbols.exists(2));
		Assert.isTrue(exporter.swfLite.symbols.exists(4));
		Assert.isFalse(exporter.swfLite.symbols.exists(1));
		Assert.isFalse(exporter.swfLite.symbols.exists(3));
	}

	public function testEditTextOfDefineFont():Void
	{
		// dynamic text with the oldest kind of font, with and without the tag that names it, and without a font
		var exporter = new SWFLiteExporter(new SWFBuilder()
			.add(FontBuilder.createFont(1, "AB"))
			.add(FontBuilder.createFontInfo2(1, "AB"))
			.add(FontBuilder.createEditText(2, 1, false))
			.add(FontBuilder.createFont(3, "AB"))
			.add(FontBuilder.createEditText(4, 3))
			.add(FontBuilder.createEditText(5, 99))
			.link(2, "Named")
			.link(4, "Unnamed")
			.link(5, "Missing")
			.parse());
		var names = [];
		for (id in [2, 4, 5])
		{
			var symbol:DynamicTextSymbol = cast exporter.swfLite.symbols.get(id);
			names.push(symbol.fontName);
			Assert.notNull(symbol.__createObject(exporter.swfLite));
		}
		Assert.same(["Test", null, null], names);
	}

	public function testDefineBitsHaveTheirTables():Void
	{
		// the tables are in a tag that every DefineBits image shares
		var exporter = new SWFLiteExporter(new SWFBuilder()
			.add(TagDefineBitsTest.createTables(JPEGBuilder.createTables()))
			.add(TagDefineBitsTest.createBits(1, JPEGBuilder.createPicture()))
			.link(1, "Picture")
			.parse());
		Assert.equals(JPEGBuilder.toHex(JPEGBuilder.createImage()), JPEGBuilder.toHex(exporter.bitmaps.get(1)));
	}

	private static function checkMetrics(font:FontSymbol):Void
	{
		// in the units of DefineFont3, 20480 to the em, whatever kind the font is
		Assert.equals(15360, font.ascent);
		Assert.equals(5120, font.descent);
		Assert.equals(2560, font.leading);
		Assert.same([10240, 10240], font.advances);
	}

	private static function checkStaticText(font:TagDefineFont, info:ITag, expectedText:String):FontSymbol
	{
		var builder = new SWFBuilder().add(font);
		if (info != null) builder.add(info);
		var exporter = new SWFLiteExporter(builder.add(FontBuilder.createText(2, 1, [1, 0])).link(2, "Static").parse());

		var symbol:StaticTextSymbol = cast exporter.swfLite.symbols.get(2);
		var text = symbol.__createObject(exporter.swfLite);
		Assert.equals(expectedText, text.text);
		Assert.equals(100, Math.round(text.width));
		Assert.equals(75, Math.round(text.height));
		return cast exporter.swfLite.symbols.get(1);
	}

	private static function describeGlyphs(exporter:SWFLiteExporter, fontID:Int):Array<Bool>
	{
		var font:FontSymbol = cast exporter.swfLite.symbols.get(fontID);
		return font == null ? null : [for (glyph in font.glyphs) glyph != null && glyph.length > 0];
	}
	#end
}
