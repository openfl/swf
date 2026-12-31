package tools;

import haxe.Json;
import haxe.io.Bytes;
import haxe.zip.Reader;
import hxp.Path;
import lime.graphics.Image;
import lime.tools.Asset;
import openfl.display.BitmapData;
import openfl.utils.ByteArray;
import swf.SWFRoot;
import swf.data.consts.SoundCompression;
import swf.data.consts.SoundRate;
import swf.data.consts.SoundSize;
import swf.data.consts.SoundType;
import swf.exporters.AnimateLibraryExporter;
import swf.tags.TagDefineBitsJPEG3;
import swf.tags.TagDefineShape;
import swf.tags.TagDefineSound;
import swf.tags.TagFrameLabel;
import sys.FileSystem;
import sys.io.File;
import tests.FontBuilder;
import tests.JPEGBuilder;
import tests.RawTag;
import tests.SWFBuilder;
import tests.ShapeBuilder;
import tests.TagDefineBitsTest;
import tests.TagDefineSpriteTest;
import utest.Assert;
import utest.Test;

@:access(swf.exporters.AnimateLibraryExporter)
class AnimateLibraryExporterTest extends Test
{
	public function testGeneratedClassesAreTemplates():Void
	{
		var exporter = export(new SWFBuilder().add(SWFBuilder.createSprite(1)).link(1, "Clip").parse());

		var output:Array<Asset> = [];
		Assert.same(["Clip"], exporter.generateClasses("generated", output));
		Assert.equals(1, output.length);
		Assert.isTrue(output[0].type == lime.tools.AssetType.TEMPLATE);
	}

	public function testIncludedClassesOnlyDependOnTheLibrary():Void
	{
		// Clip has a child field of type Child, so it depends on Child and on Child's base class
		Assert.same(["Child", "Clip"], getIncludedClasses(null));
		Assert.same([], getIncludedClasses("com.example.Missing"));
		Assert.same(["Child", "Clip"], getIncludedClasses("Clip"));
	}

	public function testPrefixedGeneratedClasses():Void
	{
		var exporter = createChildAndClip("Child");
		var output:Array<Asset> = [];
		var included = [];
		var generated = exporter.generateClasses("generated", output, "lib", included);
		generated.sort(Reflect.compare);
		included.sort(Reflect.compare);
		Assert.same(["LibChild", "LibClip"], generated);
		Assert.same(["LibChild", "LibClip"], included);

		var clip:String = null;
		for (asset in output)
		{
			if (Path.withoutDirectory(asset.targetPath) == "LibClip.hx") clip = asset.data;
		}
		// the base class from this library is generated with the same prefix
		Assert.isTrue(clip.indexOf("class LibClip extends LibChild") > -1);
		// generated classes register themselves, since their names do not match the linkage
		Assert.isTrue(clip.indexOf('__registerGeneratedClass("' + exporter.libraryData.uuid + '", 2, LibClip)') > -1);
	}

	public function testNamedChildrenOfClipsWithoutLinkage():Void
	{
		var classes = generateNamedClips();
		Assert.isTrue(classes.get("generated/Door.hx").indexOf("myDoor(default, null):swf.generated._library.Door_myDoor;") > -1);
		Assert.isTrue(classes.get("generated/Door.hx").indexOf("plain(default, null):openfl.display.MovieClip;") > -1);
		// the same symbol has one type, named after the first place
		Assert.isTrue(classes.get("generated/Door.hx").indexOf("otherDoor(default, null):swf.generated._library.Door_myDoor;") > -1);
		Assert.isFalse(classes.exists("generated/swf/generated/_library/Door_otherDoor.hx"));

		var door = classes.get("generated/swf/generated/_library/Door_myDoor.hx");
		Assert.same([
			"myArt:swf.generated._library.Door_myDoor_myArt",
			"label:openfl.text.TextField",
			"button:openfl.display.SimpleButton",
			"picture:openfl.display.Bitmap",
			"late:openfl.display.MovieClip",
			"child:Child",
			"missing:Dynamic",
			"invalid:Dynamic",
			"mixed:openfl.display.DisplayObject"
		], getNamedChildren(door));

		// clips that hold each other
		Assert.same(["back:swf.generated._library.Door_myDoor"], getNamedChildren(classes.get("generated/swf/generated/_library/Door_myDoor_myArt.hx")));

		// the same names again
		var again = generateNamedClips();
		Assert.same(getNamedChildren(door), getNamedChildren(again.get("generated/swf/generated/_library/Door_myDoor.hx")));
	}

	public function testClipsThatHoldEachOther():Void
	{
		// sprite 1 places sprite 2, which is defined after it and places sprite 1
		var builder = new SWFBuilder();
		for (id in 1...3)
		{
			var sprite = SWFBuilder.createSprite(id);
			sprite.tags.insert(0, TagDefineSpriteTest.createPlacement(3 - id));
			builder.add(sprite);
		}

		var exporter = export(builder.link(1, "Clip").parse());
		Assert.isTrue(exporter.libraryData.symbols.exists(1));
		Assert.isTrue(exporter.libraryData.symbols.exists(2));
	}

	public function testSymbolClassZeroIsRoot():Void
	{
		// the document class is linked to character 0, and is not always named *_fla.MainTimeline
		var exporter = export(new SWFBuilder().link(0, "MainDocument").parse());
		Assert.equals("MainDocument", exporter.libraryData.root.className);
	}

	/**
		A sprite without an End tag used to take the tags after it, with the one that places the
		sprite itself, and exporting it never ended.
	**/
	public function testSpriteWithoutEnd():Void
	{
		var sprite = TagDefineSpriteTest.createSprite([]);
		var exporter = export(new SWFBuilder().add(sprite).add(TagDefineSpriteTest.createPlacement(1)).parse());
		var frames:Array<Dynamic> = exporter.libraryData.root.frames;
		Assert.equals(1, frames.length);
		Assert.equals(1, frames[0].objects.length);
		Assert.equals(1, frames[0].objects[0].symbol);
	}

	public function testDefineFontOfStaticText():Void
	{
		var exporter = export(new SWFBuilder()
			.add(FontBuilder.createFont(1, "AB"))
			.add(FontBuilder.createFontInfo2(1, "AB"))
			.add(FontBuilder.createText(2, 1, [1, 0]))
			.link(2, "Static")
			.parse());
		Assert.same([1, 0], exporter.libraryData.symbols.get(2).records[0].glyphs);
		Assert.same([true, true], describeGlyphs(exporter, 1));

		var font = exporter.libraryData.symbols.get(1);
		Assert.equals("Test", font.name);
		Assert.same([65, 66], font.codes);
		Assert.isTrue(font.bold);
		Assert.isTrue(font.italic);
	}

	public function testFontsAreInTheSameUnits():Void
	{
		// DefineFont and DefineFont2 have 1024 units to the em, DefineFont3 has 20480
		var exporter = export(new SWFBuilder()
			.add(FontBuilder.createFont(1, "A"))
			.add(FontBuilder.createText(11, 1, [0]))
			.add(FontBuilder.createFont2(2, "A"))
			.add(FontBuilder.createText(12, 2, [0]))
			.add(FontBuilder.createFont3(3, "A"))
			.add(FontBuilder.createText(13, 3, [0]))
			.link(11, "Static")
			.link(12, "Static2")
			.link(13, "Static3")
			.parse());
		var font3 = exporter.libraryData.symbols.get(3);
		var glyph:Array<Dynamic> = font3.glyphs[0];
		Assert.isTrue(glyph.indexOf(-15360) > -1);
		Assert.same(font3.glyphs, exporter.libraryData.symbols.get(1).glyphs);

		var font2 = exporter.libraryData.symbols.get(2);
		Assert.same(font3.glyphs, font2.glyphs);
		Assert.same([10240], font2.advances);
		Assert.equals(15360, font2.ascent);
		Assert.equals(5120, font2.descent);
		Assert.equals(2560, font2.leading);
		Assert.same([10240], font3.advances);
		Assert.equals(15360, font3.ascent);
		Assert.equals(5120, font3.descent);
		Assert.equals(2560, font3.leading);
	}

	public function testEditTextKeepsEveryGlyph():Void
	{
		// what dynamic text shows can change at any time, here static text uses one letter of the first font
		var exporter = export(new SWFBuilder()
			.add(FontBuilder.createFont2(1, "A01"))
			.add(FontBuilder.createText(2, 1, [0]))
			.add(FontBuilder.createEditText(3, 1))
			.add(FontBuilder.createFont2(4, "01"))
			.add(FontBuilder.createEditText(5, 4))
			.add(FontBuilder.createFont2(6, "ABC"))
			.add(FontBuilder.createText(7, 6, [1]))
			.link(2, "Static")
			.link(3, "Shared")
			.link(5, "Alone")
			.link(7, "StaticOnly")
			.parse());
		Assert.same([true, true, true], describeGlyphs(exporter, 1));
		Assert.same([true, true], describeGlyphs(exporter, 4));
		// static text never changes, so its fonts keep the glyphs it uses
		Assert.same([false, true], describeGlyphs(exporter, 6));
	}

	public function testDeviceTextKeepsNoFont():Void
	{
		// dynamic text takes its line height from an exported font, and a font without glyphs has none to give
		var exporter = export(new SWFBuilder()
			.add(FontBuilder.createFont3(1, "01"))
			.add(FontBuilder.createEditText(2, 1, false))
			.add(FontBuilder.createFont3(3, ""))
			.add(FontBuilder.createEditText(4, 3))
			.link(2, "Device")
			.link(4, "Empty")
			.parse());
		Assert.isTrue(exporter.libraryData.symbols.exists(2));
		Assert.isTrue(exporter.libraryData.symbols.exists(4));
		Assert.isFalse(exporter.libraryData.symbols.exists(1));
		Assert.isFalse(exporter.libraryData.symbols.exists(3));
	}

	public function testEditTextOfDefineFont():Void
	{
		// dynamic text with the oldest kind of font, with and without the tag that names it, and without a font
		var exporter = export(new SWFBuilder()
			.add(FontBuilder.createFont(1, "AB"))
			.add(FontBuilder.createFontInfo2(1, "AB"))
			.add(FontBuilder.createEditText(2, 1, false))
			.add(FontBuilder.createFont(3, "AB"))
			.add(FontBuilder.createEditText(4, 3))
			.add(FontBuilder.createEditText(5, 99))
			.link(2, "Named")
			.link(4, "Unnamed")
			.link(5, "Missing")
			.parse());
		Assert.equals("Test", exporter.libraryData.symbols.get(2).fontName);
		Assert.isNull(exporter.libraryData.symbols.get(4).fontName);
		Assert.isNull(exporter.libraryData.symbols.get(5).fontName);
	}

	/** Every DefineBits image needs the tables that they share, an exported file has to have them inside **/
	public function testDefineBitsHaveTheirTables():Void
	{
		var path = tempPath("bits.zip");
		export(new SWFBuilder()
			.add(TagDefineBitsTest.createTables(JPEGBuilder.createTables()))
			.add(TagDefineBitsTest.createBits(1, JPEGBuilder.createPicture()))
			.add(TagDefineBitsTest.createBits(2, JPEGBuilder.createPicture()))
			.link(1, "Picture")
			.link(2, "Picture2")
			.parse(), path);
		var entries = readZip(path);
		for (id in 1...3)
		{
			TagDefineBitsTest.checkPixels(BitmapData.fromImage(Image.fromBytes(entries.get("symbols/" + id + ".jpg"))));
		}
	}

	/** An image with alpha that is in two parts used to end the export, since its first part has no picture **/
	public function testJPEG3InTwoParts():Void
	{
		var tag = new TagDefineBitsJPEG3();
		tag.characterId = 1;
		tag.bitmapData.writeBytes(JPEGBuilder.createTwoParts());
		var alpha = new ByteArray();
		for (i in 0...16 * 8)
		{
			alpha.writeByte(i);
		}
		alpha.compress();
		tag.bitmapAlphaData.writeBytes(alpha);

		var path = tempPath("two-parts.zip");
		export(new SWFBuilder().add(tag).link(1, "Picture").parse(), path);
		var entries = readZip(path);
		TagDefineBitsTest.checkPixels(BitmapData.fromImage(Image.fromBytes(entries.get("symbols/1.jpg"))));
		var mask = Image.fromBytes(entries.get("symbols/1a.png"));
		Assert.equals(16, mask.width);
		Assert.equals(8, mask.height);
	}

	/** Text in the code page of an old computer cannot be written as JSON, which used to end the export **/
	public function testTextOfOldFiles():Void
	{
		var path = tempPath("old-text.zip");
		export(new SWFBuilder().add(new RawTag(TagFrameLabel.TYPE, RawTag.createBytes([0x63, 0x61, 0x66, 0xE9, 0]))).parse(), path);
		var symbols:Array<Dynamic> = Json.parse(readZip(path).get("data.json").toString()).symbols;
		Assert.equals("caf\u00E9", symbols[0].frames[0].labels[0]);
	}

	public function testLineGradientStyleIsSerialized():Void
	{
		var tag = new TagDefineShape();
		tag.characterId = 1;
		tag.shapes = new ShapeBuilder()
			.addGradientLine(20, [0xFFFF0000, 0xFF0000FF], [0, 255])
			.move(0, 0, -1, -1, 1)
			.lineTo(1000, 0)
			.end();

		var exporter = export(new SWFBuilder().parse());
		var symbol = exporter.addShape(tag);
		var commands:Array<Dynamic> = symbol.commands;

		// LINE_GRADIENT_STYLE, type, colors, alphas, ratios, matrix, spread, interpolation, focal point
		var index = -1;
		for (i in 0...commands.length - 8)
		{
			if (commands[i] == 9 && Std.isOfType(commands[i + 2], Array))
			{
				index = i;
				break;
			}
		}
		Assert.isTrue(index > -1);
		Assert.same([0xFF0000, 0x0000FF], commands[index + 2]);
		Assert.same([0, 255], commands[index + 4]);
	}

	public function testLinkedSoundExport():Void
	{
		var pcm16 = createPCM(441, 2);
		var pcm8 = createPCM(1001, 1);
		var frames = createMP3Frames();
		var mp3 = new ByteArray();
		// an empty ID3v2 tag, which DefineSound does not keep
		for (value in [0x49, 0x44, 0x33, 3, 0, 0, 0, 0, 0, 0])
		{
			mp3.writeByte(value);
		}
		mp3.writeBytes(frames);

		var path = tempPath("sounds.zip");
		new AnimateLibraryExporter(new SWFBuilder()
			.add(TagDefineSound.create(1, SoundCompression.UNCOMPRESSED_LITTLE_ENDIAN, SoundRate.KHZ_11, SoundSize.BIT_16, SoundType.MONO, 441, pcm16))
			.add(TagDefineSound.create(2, SoundCompression.UNCOMPRESSED_NATIVE_ENDIAN, SoundRate.KHZ_22, SoundSize.BIT_8, SoundType.STEREO, 500, pcm8))
			.add(TagDefineSound.createWithMP3(3, mp3))
			.add(TagDefineSound.create(4, SoundCompression.ADPCM, SoundRate.KHZ_22, SoundSize.BIT_16, SoundType.MONO, 4, createPCM(4, 1)))
			.add(TagDefineSound.create(5, SoundCompression.SPEEX, SoundRate.KHZ_5, SoundSize.BIT_16, SoundType.MONO, 4, createPCM(4, 1)))
			.link(1, "TestSound")
			.link(2, "TestSound8")
			.link(3, "TestMp3")
			.link(4, "TestAdpcm")
			.link(5, "TestSpeex")
			.parse(), path);

		var entries = readZip(path);
		checkWAV(entries.get("sounds/1.wav"), 1, 11025, 16, pcm16.length);
		checkWAV(entries.get("sounds/2.wav"), 2, 22050, 8, pcm8.length);
		var expectedMP3 = Bytes.alloc(frames.length);
		for (i in 0...frames.length)
		{
			expectedMP3.set(i, frames[i]);
		}
		Assert.equals(0, entries.get("sounds/3.mp3").compare(expectedMP3));
		Assert.isFalse(entries.exists("sounds/4.wav"));

		var symbols = new Map<Int, Dynamic>();
		for (symbol in (Json.parse(entries.get("data.json").toString()).symbols : Array<Dynamic>))
		{
			if (symbol != null) symbols.set(symbol.id, symbol);
		}
		Assert.equals("TestSound", symbols.get(1).className);
		Assert.equals("sounds/1.wav", symbols.get(1).path);
		Assert.equals(7, symbols.get(1).type);
		Assert.equals("TestMp3", symbols.get(3).className);
		Assert.isFalse(symbols.exists(4));
		Assert.isFalse(symbols.exists(5));

		var soundAssets = [];
		for (asset in (Json.parse(entries.get("library.json").toString()).assets : Array<Dynamic>))
		{
			if (asset.type == "SOUND") soundAssets.push(asset.path);
		}
		soundAssets.sort(Reflect.compare);
		Assert.same(["sounds/1.wav", "sounds/2.wav", "sounds/3.mp3"], soundAssets);
	}

	private static function getIncludedClasses(childBaseClassName:String):Array<String>
	{
		var exporter = createChildAndClip(null);
		exporter.libraryData.symbols.get(1).baseClassName = childBaseClassName;

		var included = [];
		exporter.generateClasses("generated", [], "", included);
		included.sort(Reflect.compare);
		return included;
	}

	// Clip has a child field of type Child
	private static function generateNamedClips():Map<String, String>
	{
		var exporter = export(new SWFBuilder().parse());
		var symbols:Map<Int, Dynamic> = new Map();
		symbols.set(1, {type: 5, id: 1, className: "Child", frames: []});
		symbols.set(2, {type: 5, id: 2, className: "Missing", baseClassName: "com.example.Missing", frames: []});
		// compiled for the first time by a named clip, it would fail
		symbols.set(3, {type: 5, id: 3, className: "Invalid", frames: [{objects: [{name: "mask", symbol: 4}]}]});
		symbols.set(4, {type: 5, id: 4, frames: []});
		symbols.set(5, {type: 5, id: 5, frames: [{objects: [{name: "back", symbol: 6}]}]});
		symbols.set(6, {
			type: 5,
			id: 6,
			frames: ([
				{
					objects: [
						{name: "myArt", symbol: 5},
						{name: "label", symbol: 8},
						{name: "button", symbol: 9},
						{name: "picture", symbol: 10},
						{name: "switch", symbol: 4},
						{name: "not a name", symbol: 4},
						{name: "mask", symbol: 4},
						{symbol: 4}
					]
				},
				{},
				{
					objects: [
						{name: "late", symbol: 4},
						{name: "child", symbol: 1},
						{name: "missing", symbol: 2},
						{name: "invalid", symbol: 3},
						{name: "mixed", symbol: 4}
					]
				},
				{objects: [{name: "mixed", symbol: 8}]}
			] : Array<Dynamic>)
		});
		symbols.set(7, {
			type: 5,
			id: 7,
			className: "Door",
			frames: [
				{objects: [{name: "myDoor", symbol: 6}, {name: "otherDoor", symbol: 6}, {name: "plain", symbol: 4}]}
			]
		});
		symbols.set(8, {type: 2, id: 8});
		symbols.set(9, {type: 1, id: 9});
		symbols.set(10, {type: 0, id: 10, className: "Picture"});
		exporter.libraryData.symbols = cast symbols;

		var output = [];
		exporter.generateClasses("generated", output);
		return [for (asset in output) StringTools.replace(asset.targetPath, "\\", "/") => (asset.data : String)];
	}

	private static function getNamedChildren(source:String):Array<String>
	{
		var children = [];
		for (line in source.split("\n"))
		{
			var child = ~/^\s*public var (\w+)\(get, never\):(.+);/;
			if (child.match(line)) children.push(child.matched(1) + ":" + child.matched(2));
		}
		return children;
	}

	private static function createChildAndClip(clipBaseClassName:String):AnimateLibraryExporter
	{
		var exporter = export(new SWFBuilder().parse());
		exporter.libraryData.symbols = new Map();
		exporter.libraryData.symbols.set(1, {type: 5, id: 1, className: "Child", baseClassName: null, frames: []});
		exporter.libraryData.symbols.set(2, {
			type: 5,
			id: 2,
			className: "Clip",
			baseClassName: clipBaseClassName,
			frames: [{objects: [{name: "child", symbol: 1}]}]
		});
		return exporter;
	}

	private static function describeGlyphs(exporter:AnimateLibraryExporter, fontID:Int):Array<Bool>
	{
		var font = exporter.libraryData.symbols.get(fontID);
		return font == null ? null : [for (glyph in (font.glyphs : Array<Array<Dynamic>>)) glyph != null && glyph.length > 0];
	}

	private static function export(swf:SWFRoot, path:String = null):AnimateLibraryExporter
	{
		return new AnimateLibraryExporter(swf, path != null ? path : tempPath("library.zip"));
	}

	private static function checkWAV(wav:Bytes, channels:Int, sampleRate:Int, bitsPerSample:Int, dataLength:Int):Void
	{
		Assert.equals("RIFF", wav.getString(0, 4));
		// RIFF chunks are padded to an even length
		Assert.equals(44 + dataLength + dataLength % 2, wav.length);
		Assert.equals(wav.length - 8, wav.getInt32(4));
		Assert.equals("WAVE", wav.getString(8, 4));
		Assert.equals(1, wav.getUInt16(20));
		Assert.equals(channels, wav.getUInt16(22));
		Assert.equals(sampleRate, wav.getInt32(24));
		Assert.equals(sampleRate * channels * Std.int(bitsPerSample / 8), wav.getInt32(28));
		Assert.equals(bitsPerSample, wav.getUInt16(34));
		Assert.equals("data", wav.getString(36, 4));
		Assert.equals(dataLength, wav.getInt32(40));
	}

	private static function createMP3Frames():ByteArray
	{
		// two silent MPEG-1 Layer III frames at 128 kbit/s and 44.1 kHz, 417 bytes each
		var frames = new ByteArray();
		for (frame in 0...2)
		{
			for (value in [0xFF, 0xFB, 0x90, 0x00])
			{
				frames.writeByte(value);
			}
			for (i in 0...413)
			{
				frames.writeByte(0);
			}
		}
		return frames;
	}

	private static function createPCM(length:Int, seed:Int):ByteArray
	{
		var data = new ByteArray();
		for (i in 0...length)
		{
			data.writeByte((i * seed) & 0xFF);
		}
		return data;
	}

	private static function readZip(path:String):Map<String, Bytes>
	{
		var entries = new Map<String, Bytes>();
		var input = File.read(path, true);
		for (entry in Reader.readZip(input))
		{
			entries.set(entry.fileName, entry.compressed ? Reader.unzip(entry) : entry.data);
		}
		input.close();
		return entries;
	}

	public static function tempPath(name:String):String
	{
		var directory = Path.combine(Path.directory(Sys.programPath()), "tmp");
		if (!FileSystem.exists(directory)) FileSystem.createDirectory(directory);
		return Path.combine(directory, name);
	}
}
