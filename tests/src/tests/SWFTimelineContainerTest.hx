package tests;

import swf.SWFData;
import swf.SWFRoot;
import swf.SWFTimelineContainer;
import swf.tags.ITag;
import swf.tags.TagDefineSprite;
import swf.tags.TagEnd;
import swf.tags.TagFrameLabel;
import swf.tags.TagPlaceObject3;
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

	/** A tag that cannot be read is left out, it used to end the whole file **/
	public function testUnreadableTag():Void
	{
		var swf = createWithUnreadableTags().parse();
		Assert.same([TagPlaceObject3.TYPE, TagDefineSprite.TYPE, TagDefineSprite.TYPE, TagShowFrame.TYPE, TagEnd.TYPE], tagTypes(swf));
		Assert.equals(1, swf.frames.length);
		Assert.isFalse(swf.frames[0].objects.exists(1));

		var sprite:TagDefineSprite = cast swf.getCharacter(1);
		Assert.same([TagPlaceObject3.TYPE, TagFrameLabel.TYPE, TagShowFrame.TYPE, TagEnd.TYPE], tagTypes(sprite));
		Assert.equals("after", cast(sprite.tags[1], TagFrameLabel).frameName);
		Assert.equals(1, sprite.frames.length);
		Assert.isOfType(swf.getCharacter(2), TagDefineSprite);
	}

	/** Such a tag is written as it was **/
	public function testUnreadableTagIsPublished():Void
	{
		var original = createWithUnreadableTags().build();
		var published = new SWFData();
		new SWFRoot(createWithUnreadableTags().build()).publish(published);
		Assert.equals(JPEGBuilder.toHex(original), JPEGBuilder.toHex(published));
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

	private static function createWithUnreadableTags():SWFBuilder
	{
		var sprite = SWFBuilder.createSprite(1);
		sprite.tags.insert(0, createUnreadableTag());
		var label = new TagFrameLabel();
		label.frameName = "after";
		sprite.tags.insert(1, label);
		return new SWFBuilder().add(createUnreadableTag()).add(sprite).add(SWFBuilder.createSprite(2));
	}

	private static function createUnreadableTag():ITag
	{
		// places character 1 at depth 1 with one filter, of a kind that does not exist
		return new RawTag(TagPlaceObject3.TYPE, RawTag.createBytes([0x02, 0x01, 1, 0, 1, 0, 1, 99, 0, 0]));
	}

	private static function tagTypes(container:SWFTimelineContainer):Array<Int>
	{
		return [for (tag in container.tags) tag.type];
	}
}
