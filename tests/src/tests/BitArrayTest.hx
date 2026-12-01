package tests;

import swf.SWFData;
import swf.data.SWFMatrix;
import swf.data.SWFRectangle;
import utest.Assert;
import utest.Test;

class BitArrayTest extends Test
{
	public function testCalculateMaxBits():Void
	{
		var data = new SWFData();

		Assert.equals(0, data.calculateMaxBits(false, [0]));
		Assert.equals(3, data.calculateMaxBits(false, [5]));
		Assert.equals(14, data.calculateMaxBits(false, [11000, 8000]));

		Assert.equals(0, data.calculateMaxBits(true, [0, 0]));
		Assert.equals(15, data.calculateMaxBits(true, [0, 11000, 0, 8000]));
		Assert.equals(1, data.calculateMaxBits(true, [-1]));
		Assert.equals(2, data.calculateMaxBits(true, [-2, 1]));
		Assert.equals(3, data.calculateMaxBits(true, [-3, 1]));
		Assert.equals(14, data.calculateMaxBits(true, [-8192, 8191]));
	}

	/** A rectangle written is read back as it was, in as many bytes as its bits need. */
	public function testRectangleRoundTrip():Void
	{
		var rect = new SWFRectangle();
		rect.xmin = -20;
		rect.xmax = 11000;
		rect.ymin = 0;
		rect.ymax = 8000;

		var data = new SWFData();
		data.writeRECT(rect);
		// 5 bits for the size, then 4 values of 15 bits: 65 bits
		Assert.equals(9, data.length);

		data.position = 0;
		var read = data.readRECT();
		Assert.equals(-20, read.xmin);
		Assert.equals(11000, read.xmax);
		Assert.equals(0, read.ymin);
		Assert.equals(8000, read.ymax);
	}

	public function testMatrixRoundTrip():Void
	{
		var matrix = new SWFMatrix();
		matrix.scaleX = 1.5;
		matrix.scaleY = -0.5;
		matrix.rotateSkew0 = 0.25;
		matrix.rotateSkew1 = -0.25;
		matrix.translateX = -300;
		matrix.translateY = 4000;

		var data = new SWFData();
		data.writeMATRIX(matrix);
		data.position = 0;
		var read = data.readMATRIX();

		Assert.equals(1.5, read.scaleX);
		Assert.equals(-0.5, read.scaleY);
		Assert.equals(0.25, read.rotateSkew0);
		Assert.equals(-0.25, read.rotateSkew1);
		Assert.equals(-300, read.translateX);
		Assert.equals(4000, read.translateY);
	}
}
