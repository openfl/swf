package tests;

import utest.Assert;
import utest.Test;

class SWFTimelineContainerTest extends Test
{
	/** A character that is not in the file is not its first tag either, as it was on C++ **/
	public function testMissingCharacter():Void
	{
		var swf = new SWFBuilder().add(FontBuilder.createFont2(1, "A")).parse();
		Assert.notNull(swf.getCharacter(1));
		Assert.isNull(swf.getCharacter(99));
		Assert.isNull(swf.getFontName(99));
	}

	public function testFontNames():Void
	{
		var swf = new SWFBuilder()
			.add(FontBuilder.createFont(1, "A"))
			.add(FontBuilder.createFontInfo(1, "A"))
			.add(FontBuilder.createFont(2, "A"))
			.add(FontBuilder.createFont2(3, "A"))
			.parse();
		Assert.same(["Test", null, "Test", null], [for (id in 1...5) swf.getFontName(id)]);
	}
}
