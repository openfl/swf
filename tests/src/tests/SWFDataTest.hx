package tests;

import swf.SWFData;
import swf.data.SWFColorTransformWithAlpha;
import swf.data.SWFMatrix;
import swf.data.SWFRectangle;
import utest.Assert;
import utest.Test;

class SWFDataTest extends Test
{
	public function testCalculateMaxBits():Void
	{
		var data = new SWFData();
		Assert.equals(0, data.calculateMaxBits(false, [0]));
		Assert.equals(1, data.calculateMaxBits(false, [1]));
		Assert.equals(8, data.calculateMaxBits(false, [255]));
		Assert.equals(10, data.calculateMaxBits(false, [1000]));
		Assert.equals(0, data.calculateMaxBits(true, [0, 0]));
		Assert.equals(2, data.calculateMaxBits(true, [1]));
		Assert.equals(1, data.calculateMaxBits(true, [-1, 0]));
		Assert.equals(2, data.calculateMaxBits(true, [-2]));
		Assert.equals(12, data.calculateMaxBits(true, [2047, -2048]));
		Assert.equals(13, data.calculateMaxBits(true, [2048, 0]));
		Assert.equals(13, data.calculateMaxBits(true, [0, -2049]));
	}

	public function testReadSTRING():Void
	{
		checkText("", []);
		checkText("abc", [0x61, 0x62, 0x63]);
		// UTF-8, of two, three and four bytes
		checkText("caf\u00E9 \u201Ca\u201D", [0x63, 0x61, 0x66, 0xC3, 0xA9, 0x20, 0xE2, 0x80, 0x9C, 0x61, 0xE2, 0x80, 0x9D]);
		checkText("😀", [0xF0, 0x9F, 0x98, 0x80]);
	}

	/**
		Files for Flash Player 5 and older have their text in the code page of the computer
		that wrote them, and such text is no UTF-8. Reading it used to fail, or gave text that
		could not be written again.
	**/
	public function testReadSTRINGOfOldFiles():Void
	{
		checkText("caf\u00E9", [0x63, 0x61, 0x66, 0xE9]);
		checkText("\u00E9t\u00E9!", [0xE9, 0x74, 0xE9, 0x21]);
		checkText("\u201Ca\u201D \u20AC5\u2026", [0x93, 0x61, 0x94, 0x20, 0x80, 0x35, 0x85]);
		checkText("\u00A0\u00BF\u00C0\u00FF", [0xA0, 0xBF, 0xC0, 0xFF]);
	}

	/** Text that is UTF-8 is written again with the same bytes **/
	public function testWhatIsUTF8():Void
	{
		// the first and the last character of each length, and the two around those of UTF-16 pairs
		for (values in [
			[0x7F], [0xC2, 0x80], [0xDF, 0xBF], [0xE0, 0xA0, 0x80], [0xE1, 0x80, 0x80], [0xED, 0x9F, 0xBF], [0xEE, 0x80, 0x80], [0xF0, 0x90, 0x80, 0x80],
			[0xF1, 0x80, 0x80, 0x80], [0xF4, 0x8F, 0xBF, 0xBF]
		])
		{
			Assert.isTrue(isUTF8(values), "" + values);
		}
		// a byte that cannot start a character, one that ends too early, and codes that UTF-8 does not have
		for (values in [
			[0x80], [0xBF], [0xC1, 0xBF], [0xC2], [0xC2, 0x7F], [0xC2, 0xC0], [0xE0, 0x9F, 0xBF], [0xE1, 0x80], [0xE1, 0x80, 0x41], [0xE1, 0x80, 0xC0],
			[0xED, 0xA0, 0x80], [0xF0, 0x8F, 0xBF, 0xBF], [0xF1, 0x80, 0x80], [0xF4, 0x90, 0x80, 0x80], [0xF5, 0x80, 0x80, 0x80], [0xFF]
		])
		{
			Assert.isFalse(isUTF8(values), "" + values);
		}
	}

	private static function isUTF8(values:Array<Int>):Bool
	{
		var data = new SWFData();
		data.writeBytes(RawTag.createBytes(values.concat([0])));
		data.position = 0;
		var written = new SWFData();
		written.writeSTRING(data.readSTRING());
		return JPEGBuilder.toHex(data) == JPEGBuilder.toHex(written);
	}

	private static function checkText(expected:String, values:Array<Int>):Void
	{
		var data = new SWFData();
		for (value in values)
		{
			data.writeUI8(value);
		}
		data.writeUI8(0);
		data.writeUI8(42);
		data.position = 0;
		Assert.equals(expected, data.readSTRING());
		// what comes after the text is read from the right place
		Assert.equals(42, data.readUI8());
	}

	public function testMatrixRoundTrip():Void
	{
		var matrix = new SWFMatrix();
		matrix.scaleX = 1.5;
		matrix.scaleY = 0.5;
		matrix.rotateSkew0 = 0.25;
		matrix.rotateSkew1 = -0.25;
		matrix.translateX = 2000;
		matrix.translateY = -3000;

		var data = new SWFData();
		data.writeMATRIX(matrix);
		data.position = 0;
		Assert.equals(matrix.toString(), data.readMATRIX().toString());

		var translation = new SWFMatrix();
		translation.translateX = -1;
		data = new SWFData();
		data.writeMATRIX(translation);
		data.position = 0;
		Assert.equals(translation.toString(), data.readMATRIX().toString());
	}

	public function testRectangleRoundTrip():Void
	{
		var rect = new SWFRectangle();
		rect.xmin = -20;
		rect.xmax = 11000;
		rect.ymin = 0;
		rect.ymax = 8000;

		var data = new SWFData();
		data.writeRECT(rect);
		data.position = 0;
		var result = data.readRECT();
		Assert.equals(-20, result.xmin);
		Assert.equals(11000, result.xmax);
		Assert.equals(0, result.ymin);
		Assert.equals(8000, result.ymax);
	}

	public function testColorTransformRoundTrip():Void
	{
		var colorTransform = new SWFColorTransformWithAlpha();
		colorTransform.hasMultTerms = true;
		colorTransform.hasAddTerms = true;
		colorTransform.rMult = 256;
		colorTransform.gMult = 128;
		colorTransform.bMult = 0;
		colorTransform.aMult = 256;
		colorTransform.rAdd = -255;
		colorTransform.gAdd = 255;
		colorTransform.bAdd = 0;
		colorTransform.aAdd = 0;

		var data = new SWFData();
		data.writeCXFORMWITHALPHA(colorTransform);
		data.position = 0;
		var result = data.readCXFORMWITHALPHA();
		Assert.equals(256, result.rMult);
		Assert.equals(128, result.gMult);
		Assert.equals(0, result.bMult);
		Assert.equals(256, result.aMult);
		Assert.equals(-255, result.rAdd);
		Assert.equals(255, result.gAdd);
		Assert.equals(0, result.bAdd);
		Assert.equals(0, result.aAdd);
	}
}
