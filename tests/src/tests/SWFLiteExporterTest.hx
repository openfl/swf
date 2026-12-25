package tests;

import openfl.utils.ByteArray;
import swf.data.consts.SoundCompression;
import swf.data.consts.SoundRate;
import swf.data.consts.SoundSize;
import swf.exporters.SWFLiteExporter;
import swf.exporters.swflite.FontSymbol;
import swf.exporters.swflite.StaticTextSymbol;
import swf.tags.ITag;
import swf.tags.TagDefineFont;
import swf.tags.TagDefineSound;
import utest.Assert;
import utest.Test;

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
	#end
}
