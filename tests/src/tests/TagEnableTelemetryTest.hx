package tests;

import swf.SWFData;
import swf.tags.TagEnableTelemetry;
import swf.tags.TagShowFrame;
import utest.Assert;
import utest.Test;

class TagEnableTelemetryTest extends Test
{
	public function testPassword():Void
	{
		for (password in ["", "secret"])
		{
			var written = new TagEnableTelemetry();
			written.password.writeUTFBytes(password);
			var data = new SWFData();
			written.publish(data, 19);
			var end = data.position;
			new TagShowFrame().publish(data, 19);
			data.position = 0;
			var header = data.readTagHeader();
			Assert.equals(TagEnableTelemetry.TYPE, header.type);
			Assert.equals(2 + password.length, header.contentLength);

			var tag = new TagEnableTelemetry();
			tag.parse(data, header.contentLength, 19);
			Assert.equals(end, data.position);
			Assert.equals(password.length, tag.password.length);
			tag.password.position = 0;
			Assert.equals(password, tag.password.readUTFBytes(tag.password.length));
		}
	}
}
