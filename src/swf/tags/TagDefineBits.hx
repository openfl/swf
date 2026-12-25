package swf.tags;

import swf.SWFData;
import swf.data.consts.BitmapType;
import openfl.display.BitmapData;
import openfl.display.Loader;
import openfl.events.Event;
import openfl.utils.ByteArray;

class TagDefineBits implements IDefinitionTag
{
	public static inline var TYPE:Int = 6;

	public var type(default, null):Int;
	public var name(default, null):String;
	public var version(default, null):Int;
	public var level(default, null):Int;
	public var bitmapType:Int = BitmapType.JPEG;
	public var characterId:Int;
	public var bitmapData(default, null):ByteArray;
	public var instance:BitmapData;

	public function new()
	{
		type = TYPE;
		name = "DefineBits";
		version = 1;
		level = 1;
		bitmapData = new ByteArray();
		bitmapData.endian = BIG_ENDIAN;
	}

	public function parse(data:SWFData, length:Int, version:Int, async:Bool = false):Void
	{
		characterId = data.readUI16();
		if (length > 2)
		{
			data.readBytes(bitmapData, 0, length - 2);
		}
	}

	public function publish(data:SWFData, version:Int):Void
	{
		data.writeTagHeader(type, bitmapData.length + 2, true);
		data.writeUI16(characterId);
		if (bitmapData.length > 0)
		{
			data.writeBytes(bitmapData);
		}
	}

	public function clone():IDefinitionTag
	{
		var tag:TagDefineBits = new TagDefineBits();
		tag.characterId = characterId;
		tag.bitmapType = bitmapType;
		if (bitmapData.length > 0)
		{
			tag.bitmapData.writeBytes(bitmapData);
		}
		return tag;
	}

	private var loader:Loader;
	private var onCompleteCallback:Dynamic;

	public function exportBitmapData(onComplete:Dynamic):Void
	{
		onCompleteCallback = onComplete;
		loader = new Loader();
		loader.contentLoaderInfo.addEventListener(Event.COMPLETE, exportCompleteHandler);
		loader.loadBytes(bitmapData);
	}

	private function exportCompleteHandler(event:Event):Void
	{
		var loader:Loader = (cast event.target).loader;
		var bitmapData:BitmapData = new BitmapData(Math.ceil(loader.content.width), Math.ceil(loader.content.height));
		bitmapData.draw(loader);
		instance = bitmapData;
		onCompleteCallback(bitmapData);
	}

	/**
		A JPEG image in a SWF file may be in parts, each with a start and an end marker: one with
		the tables and one with the picture, or an empty one in front. Decoders stop at the first
		end marker, so an end with a start behind it is left out here.
	**/
	public static function joinParts(data:ByteArray):ByteArray
	{
		var length:Int = data.length;
		var joined = new ByteArray();
		var partStart:Int = 0;
		var i:Int = 0;
		while (i + 3 < length && data[i] == 0xFF)
		{
			var marker:Int = data[i + 1];
			if (marker == 0xD9)
			{
				if (data[i + 2] != 0xFF || data[i + 3] != 0xD8) break;
				if (i > partStart) joined.writeBytes(data, partStart, i - partStart);
				i += 4;
				partStart = i;
			}
			else if (marker == 0xD8)
			{
				i += 2;
			}
			else if (marker == 0xFF)
			{
				// any number of these may be in front of a marker
				i++;
			}
			else if (marker == 0xDA)
			{
				// the picture itself, which only ends with the file
				break;
			}
			else
			{
				i += 2 + (data[i + 2] << 8 | data[i + 3]);
			}
		}

		if (partStart == 0) return data;
		joined.writeBytes(data, partStart, length - partStart);
		joined.position = 0;
		return joined;
	}

	public function toString(indent:Int = 0):String
	{
		return Tag.toStringCommon(type, name, indent) + "ID: " + characterId + ", " + "BitmapLength: " + bitmapData.length;
	}
}
