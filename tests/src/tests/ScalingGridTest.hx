package tests;

import openfl.utils.ByteArray;
import swf.SWFData;
import swf.SWFRoot;
import swf.tags.TagDefineScalingGrid;
import utest.Assert;
import utest.Test;

class ScalingGridTest extends Test
{
	/**
		A SWF's scaling grid stays in that SWF: another SWF parsed after it has no grid for a
		character of the same id. When all SWFs shared one map, the second one answered with the
		first one's tag index, and so with a tag of its own that is no grid at all.
	**/
	public function testGridStaysInItsSWF():Void
	{
		var withGrid = new SWFRoot(makeSWF(true));
		Assert.isOfType(withGrid.getScalingGrid(1), TagDefineScalingGrid);

		var withoutGrid = new SWFRoot(makeSWF(false));
		Assert.isNull(withoutGrid.getScalingGrid(1));

		Assert.isOfType(withGrid.getScalingGrid(1), TagDefineScalingGrid);
	}

	/**
		A SWF of one frame, with a DefineScalingGrid for character 1 as its first tag if asked. Its
		rectangles are empty, a single zero byte each.
	**/
	private static function makeSWF(grid:Bool):ByteArray
	{
		var body = new SWFData();
		body.writeUI8(0); // frame size
		body.writeFIXED8(24); // frame rate
		body.writeUI16(1); // frame count

		if (grid)
		{
			body.writeTagHeader(TagDefineScalingGrid.TYPE, 3);
			body.writeUI16(1); // character id
			body.writeUI8(0); // splitter
		}

		body.writeTagHeader(1, 0); // ShowFrame
		body.writeTagHeader(0, 0); // End

		var data = new SWFData();
		data.writeUTFBytes("FWS");
		data.writeUI8(10);
		data.writeUI32(8 + body.length);
		data.writeBytes(body);
		data.position = 0;
		return data;
	}
}
