package tests;

import format.abc.Context;
import format.abc.Data;
import format.abc.Writer;
import haxe.io.Bytes;
import haxe.io.BytesOutput;
import openfl.utils.ByteArray;
import swf.SWFRoot;
import swf.exporters.FrameScriptParser;
import swf.tags.TagDoABC;
import swf.tags.TagDoABCDeprecated;
import utest.Assert;
import utest.Test;

class ByteCodeTest extends Test
{
	public function testClassesOfEachTag():Void
	{
		// a SWF file may have several DoABC tags, whose indexes are their own
		var swf = new SWFBuilder().add(createTag(["First" => "stop"], "pack.FirstBase"))
			.add(createTag(["Second" => "play", "Third" => "nextFrame"], "pack.SecondBase"))
			.parse();

		Assert.equals("this.stop()", frameScript(swf, "First"));
		Assert.equals("this.play()", frameScript(swf, "Second"));
		Assert.equals("this.nextFrame()", frameScript(swf, "Third"));
		Assert.equals("pack.FirstBase", FrameScriptParser.getBaseClassName(swf, "First"));
		Assert.equals("pack.SecondBase", FrameScriptParser.getBaseClassName(swf, "Second"));
		Assert.isNull(FrameScriptParser.convertToJS(swf, "Missing"));
		Assert.isNull(FrameScriptParser.getBaseClassName(swf, "Missing"));
	}

	public function testClassInTwoTags():Void
	{
		// Flash keeps the first definition of a class
		var swf = new SWFBuilder().add(createTag(["Twice" => "stop"], "pack.FirstBase")).add(createTag(["Twice" => "play"], "pack.SecondBase")).parse();
		Assert.equals("this.stop()", frameScript(swf, "Twice"));
		Assert.equals("pack.FirstBase", FrameScriptParser.getBaseClassName(swf, "Twice"));
	}

	public function testLastTagData():Void
	{
		var swf = new SWFBuilder().add(createTag(["First" => "stop"])).add(createTag(["Second" => "play", "Third" => "play"])).parse();
		Assert.equals(2, swf.byteCodes.length);
		Assert.equals(1, swf.byteCodes[0].data.classes.length);
		Assert.equals(2, swf.byteCodes[1].data.classes.length);
		Assert.equals(swf.byteCodes[1].data, swf.abcData);
		Assert.equals(swf.byteCodes[1].pcode, swf.pcode);
	}

	public function testDeprecatedTag():Void
	{
		var bytes = createByteCode(["Old" => "stop"], "pack.OldBase");
		var swf = new SWFBuilder().add(TagDoABCDeprecated.create(ByteArray.fromBytes(bytes))).parse();
		Assert.equals("this.stop()", frameScript(swf, "Old"));
		Assert.equals("pack.OldBase", FrameScriptParser.getBaseClassName(swf, "Old"));
	}

	public function testMethodWithoutBody():Void
	{
		// an interface's methods have no body, so the bodies after them are not at the index of their method
		var swf = new SWFBuilder().add(createTag(["Clip" => "stop"], null, 1)).parse();
		Assert.equals("this.stop()", frameScript(swf, "Clip"));
	}

	public function testNoByteCode():Void
	{
		var swf = new SWFBuilder().parse();
		Assert.equals(0, swf.byteCodes.length);
		Assert.isNull(swf.abcData);
		Assert.isNull(FrameScriptParser.convertToJS(swf, "Clip"));
		Assert.isNull(FrameScriptParser.getBaseClassName(swf, "Clip"));
	}

	private function frameScript(swf:SWFRoot, className:String):String
	{
		var scripts = FrameScriptParser.convertToJS(swf, className);
		if (scripts == null || scripts.length != 1 || scripts[0] == null) return null;
		return StringTools.trim(scripts[0]).split(";")[0];
	}

	private function createTag(classes:Map<String, String>, baseClass:String = null, methodsWithoutBody:Int = 0):TagDoABC
	{
		return TagDoABC.create(ByteArray.fromBytes(createByteCode(classes, baseClass, methodsWithoutBody)));
	}

	// Byte code of classes whose first frame's script calls a method of the clip
	private function createByteCode(classes:Map<String, String>, baseClass:String = null, methodsWithoutBody:Int = 0):Bytes
	{
		var context = new Context();
		for (i in 0...methodsWithoutBody)
		{
			context.methodType({args: [], ret: null, extra: null});
		}
		for (className in classes.keys())
		{
			var clip = context.beginClass(className);
			if (baseClass != null) clip.superclass = context.type(baseClass);
			var frame = context.beginMethod("frame1", [], null);
			frame.maxStack = 1;
			frame.maxScope = 1;
			context.op(OThis);
			context.op(OScope);
			context.op(OFindPropStrict(context.property(classes.get(className))));
			context.op(OCallPropVoid(context.property(classes.get(className)), 0));
			context.op(ORetVoid);
			context.endMethod();
			context.endClass();
		}
		context.finalize();

		var output = new BytesOutput();
		new Writer(output).write(context.getData());
		return output.getBytes();
	}
}
