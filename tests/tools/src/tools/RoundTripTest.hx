package tools;

import openfl.display.DisplayObject;
import openfl.display.MovieClip;
import openfl.text.StaticText;
import swf.data.SWFMatrix;
import swf.data.SWFRectangle;
import swf.exporters.AnimateLibraryExporter;
import swf.exporters.animate.AnimateLibrary;
import swf.tags.TagDefineShape;
import swf.tags.TagDefineSprite;
import swf.tags.TagEnd;
import swf.tags.TagPlaceObject2;
import swf.tags.TagRemoveObject2;
import swf.tags.TagShowFrame;
import sys.io.File;
import tests.FontBuilder;
import tests.MorphShapeTest;
import tests.RawTag;
import tests.SWFBuilder;
import tests.ShapeBuilder;
import utest.Assert;
import utest.Async;
import utest.Test;

// Exports a SWF with the Animate exporter, loads the result with AnimateLibrary, and plays it,
// so the runtime is tested with the data the exporter really writes
@:access(openfl.display.DisplayObject)
@:access(swf.exporters.AnimateLibraryExporter)
class RoundTripTest extends Test
{
	public function testTimelineRoundTrip(async:Async):Void
	{
		var sprite = new TagDefineSprite();
		sprite.characterId = 10;
		sprite.frameCount = 4;
		var frames:Array<Array<swf.tags.ITag>> = [
			// a named child
			[place(1, 1, "first")],
			// the same child, moved
			[move(1, 2000)],
			// another character at the same depth
			[remove(1), place(1, 2)],
			// a clipping character above it, with a masked child
			[clip(2, 1, 3), place(3, 2)]
		];
		for (frame in frames)
		{
			for (tag in frame)
			{
				sprite.tags.push(tag);
			}
			sprite.tags.push(new TagShowFrame());
		}
		sprite.tags.push(new TagEnd());

		var swf = new SWFBuilder().add(square(1, 400, 0xFF0000)).add(square(2, 800, 0x0000FF)).add(sprite).link(10, "RoundTripClip").parse();
		var path = AnimateLibraryExporterTest.tempPath("round-trip.zip");
		new AnimateLibraryExporter(swf, path);

		AnimateLibrary.loadFromBytes(File.getBytes(path)).onComplete(function(library)
		{
			var clip = library.getMovieClip("RoundTripClip");
			Assert.notNull(clip);
			Assert.equals(4, clip.totalFrames);

			var expected = [
				"first 20x20 at 0",
				"first 20x20 at 100",
				"40x40 at 0",
				"40x40 at 0 | 20x20 at 0 mask | 40x40 at 0 masked"
			];
			for (frame in 1...5)
			{
				clip.gotoAndStop(frame);
				Assert.equals(expected[frame - 1], describe(clip), "frame " + frame);
			}

			// rewinding rebuilds the earlier frames
			for (frame in [2, 1])
			{
				clip.gotoAndStop(frame);
				Assert.equals(expected[frame - 1], describe(clip), "frame " + frame + " after rewinding");
			}

			library.unload();
			async.done();
		}).onError(function(error)
		{
			Assert.fail("Could not load the exported library: " + error);
			async.done();
		});
	}

	public function testMorphShapeRoundTrip(async:Async):Void
	{
		// a morph shape whose start and end edges do not match is skipped
		var broken = MorphShapeTest.createMorphShape(2, 400, 800);
		broken.endEdges = new ShapeBuilder().move(0, 0).lineTo(800, 0).lineTo(-800, 0).edges();

		var sprite = new TagDefineSprite();
		sprite.characterId = 10;
		sprite.frameCount = 4;
		var frames:Array<Array<swf.tags.ITag>> = [[place(1, 1)], [morph(1, 32768)], [morph(1, 65535)], [place(2, 2)]];
		for (frame in frames)
		{
			for (tag in frame)
			{
				sprite.tags.push(tag);
			}
			sprite.tags.push(new TagShowFrame());
		}
		sprite.tags.push(new TagEnd());

		var swf = new SWFBuilder().add(MorphShapeTest.createMorphShape(1, 400, 800)).add(broken).add(sprite).link(10, "MorphClip").parse();
		var path = AnimateLibraryExporterTest.tempPath("morph-round-trip.zip");
		var exporter = new AnimateLibraryExporter(swf, path);

		// each ratio is drawn once, and placements without a ratio start at 0
		var morphShape:Dynamic = exporter.libraryData.symbols.get(1);
		Assert.equals(8, morphShape.type);
		Assert.same([0, 32768, 65535], morphShape.ratios);
		Assert.equals(3, morphShape.shapes.length);
		Assert.isFalse(exporter.libraryData.symbols.exists(2));
		var ratios = [];
		for (frame in (exporter.libraryData.symbols.get(10).frames : Array<Dynamic>))
		{
			for (object in (frame.objects : Array<Dynamic>))
			{
				if (object.symbol == 1) ratios.push(object.ratio);
			}
		}
		Assert.same([0, 32768, 65535], ratios);

		AnimateLibrary.loadFromBytes(File.getBytes(path)).onComplete(function(library)
		{
			var clip = library.getMovieClip("MorphClip");
			var states = [];
			for (frame in [1, 2, 3, 4, 2, 1])
			{
				clip.gotoAndStop(frame);
				states.push(describe(clip));
			}
			Assert.equals("20x20 at 0, 30x30 at 0, 40x40 at 0, 40x40 at 0, 30x30 at 0, 20x20 at 0", states.join(", "));

			library.unload();
			async.done();
		}).onError(function(error)
		{
			Assert.fail("Could not load the exported library: " + error);
			async.done();
		});
	}

	public function testStaticTextRoundTrip(async:Async):Void
	{
		// the oldest kind of font with the tag that names its characters and without, then the newer ones
		var sprite = new TagDefineSprite();
		sprite.characterId = 10;
		sprite.frameCount = 1;
		var builder = new SWFBuilder()
			.add(FontBuilder.createFont(1, "AB"))
			.add(FontBuilder.createFontInfo2(1, "AB"))
			.add(FontBuilder.createFont(2, "AB"))
			.add(FontBuilder.createFont2(3, "AB"))
			.add(FontBuilder.createFont3(4, "AB"));
		for (font in 1...5)
		{
			builder.add(FontBuilder.createText(20 + font, font, [1, 0]));
			sprite.tags.push(place(font, 20 + font));
		}
		sprite.tags.push(new TagShowFrame());
		sprite.tags.push(new TagEnd());

		var path = AnimateLibraryExporterTest.tempPath("static-text-round-trip.zip");
		new AnimateLibraryExporter(builder.add(sprite).link(10, "TextClip").parse(), path);

		AnimateLibrary.loadFromBytes(File.getBytes(path)).onComplete(function(library)
		{
			var clip = library.getMovieClip("TextClip");
			Assert.equals("100x75 at 0 | 100x75 at 0 | 100x75 at 0 | 100x75 at 0", describe(clip));
			var texts = [for (i in 0...clip.numChildren) cast(clip.getChildAt(i), StaticText).text];
			Assert.same(["BA", "", "BA", "BA"], texts);

			library.unload();
			async.done();
		}).onError(function(error)
		{
			Assert.fail("Could not load the exported library: " + error);
			async.done();
		});
	}

	/** A shape that cannot be read, here for its unknown kind of fill, is not there. Everything else is. **/
	public function testUnreadableShape(async:Async):Void
	{
		var sprite = new TagDefineSprite();
		sprite.characterId = 10;
		sprite.frameCount = 1;
		for (tag in [place(1, 1), place(2, 2), new TagShowFrame(), new TagEnd()])
		{
			sprite.tags.push(tag);
		}

		var path = AnimateLibraryExporterTest.tempPath("unreadable-shape.zip");
		new AnimateLibraryExporter(new SWFBuilder()
			.add(new RawTag(TagDefineShape.TYPE, RawTag.createBytes([1, 0, 0, 1, 99, 0, 0, 0, 0, 0, 0])))
			.add(square(2, 400, 0xFF0000))
			.add(sprite)
			.link(10, "BrokenClip")
			.parse(), path);

		AnimateLibrary.loadFromBytes(File.getBytes(path)).onComplete(function(library)
		{
			Assert.equals("20x20 at 0", describe(library.getMovieClip("BrokenClip")));

			library.unload();
			async.done();
		}).onError(function(error)
		{
			Assert.fail("Could not load the exported library: " + error);
			async.done();
		});
	}

	private static function describe(clip:MovieClip):String
	{
		var children = [];
		for (i in 0...clip.numChildren)
		{
			var child = clip.getChildAt(i);
			var name = StringTools.startsWith(child.name, "instance") ? "" : child.name + " ";
			var flags = (child.__isMask == true ? " mask" : "") + (isMasked(child) ? " masked" : "");
			children.push(name + Math.round(child.width) + "x" + Math.round(child.height) + " at " + Math.round(child.x) + flags);
		}
		return children.join(" | ");
	}

	private static function isMasked(child:DisplayObject):Bool
	{
		#if (openfl >= "9.5.0")
		return child.mask != null || child.clippingLayer != null;
		#else
		return child.mask != null;
		#end
	}

	private static function square(id:Int, size:Int, rgb:Int):TagDefineShape
	{
		var tag = new TagDefineShape();
		tag.characterId = id;
		tag.shapeBounds = new SWFRectangle();
		tag.shapeBounds.xmin = 0;
		tag.shapeBounds.ymin = 0;
		tag.shapeBounds.xmax = size;
		tag.shapeBounds.ymax = size;
		tag.shapes = new ShapeBuilder()
			.addSolidFill(0xFF000000 | rgb)
			.move(0, 0, 0, 1, 0)
			.lineTo(size, 0)
			.lineTo(0, size)
			.lineTo(-size, 0)
			.lineTo(0, -size)
			.end();
		return tag;
	}

	private static function place(depth:Int, characterId:Int, name:String = null):TagPlaceObject2
	{
		var tag = new TagPlaceObject2();
		tag.depth = depth;
		tag.hasCharacter = true;
		tag.characterId = characterId;
		tag.hasMatrix = true;
		tag.matrix = new SWFMatrix();
		if (name != null)
		{
			tag.hasName = true;
			tag.instanceName = name;
		}
		return tag;
	}

	private static function move(depth:Int, x:Int):TagPlaceObject2
	{
		var tag = new TagPlaceObject2();
		tag.depth = depth;
		tag.hasMove = true;
		tag.hasMatrix = true;
		tag.matrix = new SWFMatrix();
		tag.matrix.translateX = x;
		return tag;
	}

	private static function morph(depth:Int, ratio:Int):TagPlaceObject2
	{
		var tag = new TagPlaceObject2();
		tag.depth = depth;
		tag.hasMove = true;
		tag.hasRatio = true;
		tag.ratio = ratio;
		return tag;
	}

	private static function clip(depth:Int, characterId:Int, clipDepth:Int):TagPlaceObject2
	{
		var tag = place(depth, characterId);
		tag.hasClipDepth = true;
		tag.clipDepth = clipDepth;
		return tag;
	}

	private static function remove(depth:Int):TagRemoveObject2
	{
		var tag = new TagRemoveObject2();
		tag.depth = depth;
		return tag;
	}
}
