package tests;

import openfl.utils.ByteArray;
import swf.SWFData;
import swf.tags.TagUnknown;

/** Writes a tag of any type with the given bytes, also one that no reader would accept **/
class RawTag extends TagUnknown
{
	private var body:ByteArray;

	public function new(type:Int, body:ByteArray)
	{
		super(type);
		this.body = body;
	}

	override public function publish(data:SWFData, version:Int):Void
	{
		data.writeTagHeader(type, body.length);
		if (body.length > 0) data.writeBytes(body);
	}

	public static function createBytes(values:Array<Int>):ByteArray
	{
		var bytes = new ByteArray();
		for (value in values)
		{
			bytes.writeByte(value);
		}
		return bytes;
	}
}
