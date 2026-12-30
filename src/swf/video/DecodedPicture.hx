package swf.video;

import haxe.io.Bytes;

/**
	A decoded picture in I420. Its sides are multiples of 16, and the chroma planes are half as wide and as high.
**/
#if !openfl_debug
@:fileXml('tags="haxe,release"')
@:noDebug
#end
class DecodedPicture
{
	/** The Y, U and V planes one after the other, without gaps **/
	public var data(default, null):Bytes;

	public var height(default, null):Int;
	public var width(default, null):Int;

	public function new()
	{
		clear();
	}

	public function allocate(width:Int, height:Int):Void
	{
		var length = (width * height * 3) >> 1;
		data = Bytes.alloc(length);
		data.fill(0, length, 0);
		this.width = width;
		this.height = height;
	}

	public function clear():Void
	{
		data = null;
		height = 0;
		width = 0;
	}

	public function copy(other:DecodedPicture):Void
	{
		if (data == null || data.length != other.data.length) data = Bytes.alloc(other.data.length);
		data.blit(0, other.data, 0, other.data.length);
		width = other.width;
		height = other.height;
	}

	/** Where plane 0, 1 or 2, which are Y, U and V, starts **/
	public inline function getOffset(plane:Int):Int
	{
		return plane == 0 ? 0 : (plane == 1 ? width * height : (width * height * 5) >> 2);
	}

	public inline function getStride(plane:Int):Int
	{
		return plane == 0 ? width : width >> 1;
	}
}
