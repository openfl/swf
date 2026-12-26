package tests;

import swf.SWFData;
import swf.data.SWFFillStyle;
import swf.data.SWFShapeRecordEnd;
import swf.data.SWFShapeRecordStyleChange;
import swf.data.SWFShapeWithStyle;
import utest.Assert;
import utest.Test;

class SWFShapeWithStyleTest extends Test
{
	/**
		255 or more styles have their number after a byte of 255. The specification says that
		the DefineShape tag cannot have so many, but Flash writes them, and Flash Player reads them.
	**/
	public function testLongStyleCounts():Void
	{
		for (level in 1...4)
		{
			var data = new SWFData();
			// two fill styles, solid red and blue, with alpha from DefineShape3 on
			for (value in [0xFF, 2, 0, 0, 0xFF, 0, 0].concat(level > 2 ? [0xFF] : []).concat([0, 0, 0, 0xFF]).concat(level > 2 ? [0xFF] : []))
			{
				data.writeUI8(value);
			}
			// one line style, 20 wide, green
			for (value in [0xFF, 1, 0, 20, 0, 0, 0xFF, 0].concat(level > 2 ? [0xFF] : []))
			{
				data.writeUI8(value);
			}
			// no style bits, and the end of the records
			data.writeUI16(0);
			data.position = 0;

			var shape = new SWFShapeWithStyle(data, level);
			var message = "DefineShape " + level;
			Assert.same([0xFF0000, 0x0000FF], [for (style in shape.initialFillStyles) style.rgb & 0xFFFFFF], message);
			Assert.equals(1, shape.initialLineStyles.length, message);
			Assert.equals(20, shape.initialLineStyles[0].width, message);
			Assert.equals(0x00FF00, shape.initialLineStyles[0].color & 0xFFFFFF, message);
			Assert.equals(1, shape.records.length, message);
		}
	}

	public function testManyStyles():Void
	{
		for (level in 1...4)
		{
			for (count in [0, 1, 254, 255, 256, 700])
			{
				var shape = new SWFShapeWithStyle(null, level);
				addFills(shape.initialFillStyles, count);

				// styles can also change in the middle of a shape
				var change = new SWFShapeRecordStyleChange();
				change.stateNewStyles = true;
				addFills(change.fillStyles, count);
				shape.records.push(change);
				shape.records.push(new SWFShapeRecordEnd());

				var data = new SWFData();
				shape.publish(data, level);
				var end = data.position;
				data.position = 0;

				// the count is one byte up to 254, each color four or five, and six bytes are neither
				var message = count + " styles in DefineShape " + level;
				var expectedLength:Int = 2 * ((count < 255 ? 1 : 3) + count * (level < 3 ? 4 : 5)) + 6;
				var length:Int = data.length;
				Assert.equals(expectedLength, length, message);

				var parsed = new SWFShapeWithStyle(data, level);
				Assert.equals(end, data.position, message);
				Assert.same(getFills(shape.initialFillStyles), getFills(parsed.initialFillStyles), message);
				Assert.equals(2, parsed.records.length, message);
				var parsedChange:SWFShapeRecordStyleChange = cast parsed.records[0];
				Assert.same(getFills(change.fillStyles), getFills(parsedChange.fillStyles), message);
			}
		}
	}

	private static function addFills(styles:Array<SWFFillStyle>, count:Int):Void
	{
		for (i in 0...count)
		{
			var style = new SWFFillStyle();
			style.type = 0x00;
			style.rgb = 0xFF000000 | i;
			styles.push(style);
		}
	}

	private static function getFills(styles:Array<SWFFillStyle>):Array<Int>
	{
		return [for (style in styles) style.rgb & 0xFFFFFF];
	}
}
