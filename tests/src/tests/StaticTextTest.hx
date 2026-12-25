package tests;

import swf.runtime.StaticText;
import swf.tags.TagDefineFont;
import swf.tags.TagDefineText;
import utest.Assert;
import utest.Test;

class StaticTextTest extends Test
{
	public function testDefineFont():Void
	{
		checkSize(FontBuilder.createFont(1, "AB"));
	}

	public function testDefineFont2():Void
	{
		checkSize(FontBuilder.createFont2(1, "AB"));
	}

	public function testDefineFont3():Void
	{
		checkSize(FontBuilder.createFont3(1, "AB"));
	}

	private static function checkSize(font:TagDefineFont):Void
	{
		var swf = new SWFBuilder().add(font).add(FontBuilder.createText(2, 1, [0, 1])).parse();
		var tag:TagDefineText = cast swf.getCharacter(2);
		var text = new StaticText(swf, tag);
		// two letters of half an em, whatever units the font has
		Assert.equals(100, Math.round(text.width));
		Assert.equals(75, Math.round(text.height));
	}
}
