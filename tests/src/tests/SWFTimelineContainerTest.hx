package tests;

import swf.SWFTimelineContainer;
import swf.tags.TagDefineSprite;
import swf.tags.TagEnd;
import swf.tags.TagShowFrame;
import utest.Assert;
import utest.Test;

class SWFTimelineContainerTest extends Test
{
	/**
		SWF Encrypt leaves two tags of its own. The tags of a file used to stop at the
		second one, since it was taken for an End tag.
	**/
	public function testSWFEncryptTags():Void
	{
		var swf = new SWFBuilder()
			.add(new RawTag(253, RawTag.createBytes([1, 2, 3])))
			.add(new RawTag(255, RawTag.createBytes([1, 2, 3])))
			.add(SWFBuilder.createSprite(1))
			.parse();
		Assert.same([253, 255, TagDefineSprite.TYPE, TagShowFrame.TYPE, TagEnd.TYPE], tagTypes(swf));
		Assert.same(["SWFEncryptActions", "SWFEncryptSignature"], [swf.tags[0].name, swf.tags[1].name]);
		Assert.notNull(swf.getCharacter(1));
		Assert.equals(1, swf.frames.length);
	}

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

	private static function tagTypes(container:SWFTimelineContainer):Array<Int>
	{
		return [for (tag in container.tags) tag.type];
	}
}
