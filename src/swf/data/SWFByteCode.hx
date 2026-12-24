package swf.data;

import format.abc.Data;
import format.abc.OpReader;
import format.abc.Reader;
import haxe.io.Bytes;
import haxe.io.BytesInput;

using swf.exporters.FrameScriptParser.AVM2;

/**
	The ActionScript 3 byte code of one DoABC tag. A SWF file may have several
	of these tags, and the indexes in one mean nothing in another.
**/
class SWFByteCode
{
	public var data(default, null):ABCData;

	/** The instructions of each of `data.functions`, in the same order **/
	public var pcode(default, null):Array<Array<{pos:Int, opr:OpCode}>>;

	public function new(bytes:Bytes)
	{
		data = new Reader(new BytesInput(bytes)).read();

		pcode = new Array();
		for (fn in data.functions)
		{
			var i = new BytesInput(fn.code);
			var opr = new OpReader(i);
			var ops = new Array();
			while (true)
			{
				var op:Int;
				try
					op = i.readByte()
				catch (e:haxe.io.Eof)
					break;
				ops.push({opr: opr.readOp(op), pos: i.position});
			}
			pcode.push(ops);
		}
	}

	/** The instructions of a method, or null if it has no body, like the methods of an interface **/
	public function getMethodCode(method:Index<MethodType>):Array<{pos:Int, opr:OpCode}>
	{
		for (i in 0...data.functions.length)
		{
			if (data.functions[i].type.getIndex() == method.getIndex()) return pcode[i];
		}
		return null;
	}
}
