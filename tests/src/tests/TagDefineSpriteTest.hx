package tests;

import swf.SWFRoot;
import swf.SWFTimelineContainer;
import swf.data.SWFMatrix;
import swf.tags.ITag;
import swf.tags.TagDefineSprite;
import swf.tags.TagEnd;
import swf.tags.TagPlaceObject;
import swf.tags.TagShowFrame;
import utest.Assert;
import utest.Test;

class TagDefineSpriteTest extends Test
{
	public function testWithEnd():Void
	{
		var swf = new SWFBuilder().add(createSprite([new TagShowFrame(), new TagEnd()])).add(SWFBuilder.createSprite(2)).parse();
		Assert.same([TagShowFrame.TYPE, TagEnd.TYPE], tagTypes(getSprite(swf, 1)));
		Assert.same([TagDefineSprite.TYPE, TagDefineSprite.TYPE, TagShowFrame.TYPE, TagEnd.TYPE], tagTypes(swf));
	}

	/**
		The tags of a sprite stop where its own tag does. A sprite without an End tag used to take
		the tags after it, those of the file, as its own.
	**/
	public function testWithoutEnd():Void
	{
		var swf = new SWFBuilder().add(createSprite([new TagShowFrame()])).add(SWFBuilder.createSprite(2)).parse();
		var sprite = getSprite(swf, 1);
		Assert.same([TagShowFrame.TYPE], tagTypes(sprite));
		Assert.equals(1, sprite.frames.length);
		Assert.isOfType(swf.getCharacter(2), TagDefineSprite);
		Assert.same([TagDefineSprite.TYPE, TagDefineSprite.TYPE, TagShowFrame.TYPE, TagEnd.TYPE], tagTypes(swf));
	}

	public function testWithoutTags():Void
	{
		var swf = new SWFBuilder().add(createSprite([])).add(createPlacement(1)).parse();
		var sprite = getSprite(swf, 1);
		Assert.equals(0, sprite.tags.length);
		Assert.equals(0, sprite.frames.length);
		Assert.equals(1, swf.frames.length);
		Assert.equals(1, swf.frames[0].objects.get(1).characterId);
	}

	public static function createSprite(tags:Array<ITag>):TagDefineSprite
	{
		var sprite = SWFBuilder.createSprite(1);
		sprite.tags.splice(0, sprite.tags.length);
		for (tag in tags)
		{
			sprite.tags.push(tag);
		}
		return sprite;
	}

	public static function createPlacement(characterId:Int):TagPlaceObject
	{
		var tag = new TagPlaceObject();
		tag.characterId = characterId;
		tag.hasCharacter = true;
		tag.hasMatrix = true;
		tag.depth = 1;
		tag.matrix = new SWFMatrix();
		return tag;
	}

	private function getSprite(swf:SWFRoot, characterId:Int):TagDefineSprite
	{
		return cast swf.getCharacter(characterId);
	}

	private function tagTypes(container:SWFTimelineContainer):Array<Int>
	{
		return [for (tag in container.tags) tag.type];
	}
}
