package tests;

import haxe.io.Bytes;
import swf.utils.Crc32;
import utest.Assert;
import utest.Test;

class Crc32Test extends Test
{
	public function testValues():Void
	{
		// the check value of CRC-32, which does not fit 31 bits
		Assert.equals(0xCBF43926, Crc32.make(Bytes.ofString("123456789")));
		Assert.equals(0, Crc32.make(Bytes.alloc(0)));

		for (length in [1, 2, 255, 5000])
		{
			var bytes = Bytes.alloc(length);
			for (i in 0...length)
			{
				bytes.set(i, (i * 31 + length) & 0xFF);
			}
			Assert.equals(haxe.crypto.Crc32.make(bytes), Crc32.make(bytes));
		}
	}
}
