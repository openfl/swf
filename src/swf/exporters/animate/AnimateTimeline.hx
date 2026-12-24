package swf.exporters.animate;

import lime.utils.Log;
import swf.exporters.core.FilterType;
import openfl.display.DisplayObject;
import openfl.display.FrameLabel;
import openfl.display.FrameScript;
import openfl.display.MovieClip;
import openfl.display.Scene;
import openfl.display.Shape;
import openfl.display.Sprite;
import openfl.display.Timeline;
// import openfl.events.Event;
import openfl.filters.BitmapFilter;
import openfl.filters.BlurFilter;
import openfl.filters.ColorMatrixFilter;
import openfl.filters.ConvolutionFilter;
import openfl.filters.DisplacementMapFilter;
import openfl.filters.DropShadowFilter;
import openfl.filters.GlowFilter;
import openfl.geom.ColorTransform;
import openfl.geom.Matrix;
#if hscript
import hscript.Interp;
import hscript.Parser;
#end

#if !openfl_debug
@:fileXml('tags="haxe,release"')
@:noDebug
#end
@:access(swf.exporters.animate.AnimateLibrary)
@:access(swf.exporters.animate.AnimateMorphShapeSymbol)
@:access(swf.exporters.animate.AnimateSpriteSymbol)
@:access(swf.exporters.animate.AnimateSymbol)
@:access(swf.exporters.animate.AnimateTimelineData)
@:access(openfl.display.DisplayObject)
@:access(openfl.display.MovieClip)
@:access(openfl.geom.ColorTransform)
@:access(openfl.geom.Transform)
class AnimateTimeline extends Timeline
{
	@:noCompletion private static var __instanceFieldsCacheByClassName:Map<String, Array<String>> = new Map();

	#if 0
	// Suppress checkstyle warning
	private static var __unusedImport:Array<Class<Dynamic>> = [
		AnimateBitmapSymbol,
		AnimateButtonSymbol,
		AnimateDynamicTextSymbol,
		AnimateFontSymbol,
		AnimateShapeSymbol,
		AnimateSpriteSymbol,
		AnimateStaticTextSymbol,
		AnimateSymbol,
		BlurFilter,
		ColorMatrixFilter,
		ConvolutionFilter,
		DisplacementMapFilter,
		DropShadowFilter,
		GlowFilter
	];
	#end

	@:noCompletion private var __activeInstances:Array<FrameSymbolInstance>;
	@:noCompletion private var __activeInstancesByFrameObjectID:Map<Int, FrameSymbolInstance>;
	@:noCompletion private var __currentInstancesByFrameObjectID:Map<Int, FrameSymbolInstance>;
	@:noCompletion private var __instanceFields:Array<String>;
	@:noCompletion private var __lastUpdated:Map<DisplayObject, AnimateFrameObject>;
	@:noCompletion private var __lastUpdatedCompact:Map<DisplayObject, Int>;
	@:noCompletion private var __library:AnimateLibrary;
	@:noCompletion private var __previousFrame:Int;
	@:noCompletion private var __sprite:Sprite;
	@:noCompletion private var __symbol:AnimateSpriteSymbol;

	public function new(library:AnimateLibrary, symbol:AnimateSpriteSymbol)
	{
		super();

		__library = library;
		__symbol = symbol;

		frameRate = library.frameRate;
		var labels = [];
		scripts = [];

		var frame:Int;
		var frameData:AnimateFrame;
		var frameCount = __symbol.compactTimeline != null ? __symbol.compactTimeline.frameCount : __symbol.frames.length;
		var frameLabels:Array<String>;
		var scriptSource:String;

		#if hscript
		var parser:Parser = null;
		#end

		for (i in 0...frameCount)
		{
			frame = i + 1;
			frameData = __symbol.compactTimeline == null ? __symbol.frames[i] : null;
			frameLabels = frameData != null ? frameData.labels : __symbol.compactTimeline.getLabels(i);
			scriptSource = frameData != null ? frameData.scriptSource : __symbol.compactTimeline.getScriptSource(i);

			if (frameLabels != null)
			{
				for (label in frameLabels)
				{
					labels.push(new FrameLabel(label, frame));
				}
			}

			if (frameData != null && frameData.script != null)
			{
				scripts.push(new FrameScript(frameData.script, frame));
			}
			else if (scriptSource != null)
			{
				try
				{
					#if hscript
					if (parser == null)
					{
						parser = new Parser();
						parser.allowTypes = true;
					}

					var script = __createScriptCallback(parser, scriptSource);
					scripts.push(new FrameScript(script, frame));
					#elseif js
					var script = __createScriptCallback(scriptSource);
					scripts.push(new FrameScript(script, frame));
					#end
				}
				catch (e:Dynamic)
				{
					if (__symbol.className != null)
					{
						Log.warn("Unable to evaluate frame script source for symbol \"" + __symbol.className + "\" frame " + frame + "\n"
							+ scriptSource);
					}
					else
					{
						Log.warn("Unable to evaluate frame script source:\n" + scriptSource);
					}
				}
			}
		}

		scenes = [new Scene("", labels, frameCount)];
	}

	public override function attachMovieClip(movieClip:MovieClip):Void
	{
		init(movieClip);
	}

	public override function enterFrame(currentFrame:Int):Void
	{
		// OpenFL enters the first frame of a clip even when it has none
		if (scenes[0].numFrames == 0) return;

		if (__symbol != null && __symbol.compactTimeline != null)
		{
			__enterCompactFrame(currentFrame);
			return;
		}

		if (__symbol != null && currentFrame != __previousFrame)
		{
			var frame:Int;
			var frameData:AnimateFrame;
			var instance:FrameSymbolInstance;

			var updateFrameStart = __previousFrame < currentFrame ? (__previousFrame == -1 ? 0 : __previousFrame) : 0;
			var skipFrame = false;

			// TODO: A lot more optimizing!
			if (currentFrame == 1 && __previousFrame > currentFrame && __symbol.frames[0].objects != null)
			{
				// Do nothing (on looping) if this clip has only one frame
				skipFrame = true;
				for (i in 1...__symbol.frames.length)
				{
					if (__symbol.frames[i].objects != null)
					{
						skipFrame = false;
						break;
					}
				}
			}

			if (!skipFrame)
			{
				// Reset frame objects if starting over.
				if (updateFrameStart <= 0)
				{
					__currentInstancesByFrameObjectID = new Map();
				}

				for (i in updateFrameStart...currentFrame)
				{
					frame = i + 1;
					frameData = __symbol.frames[i];

					if (frameData.objects == null) continue;

					for (frameObject in frameData.objects)
					{
						instance = __activeInstancesByFrameObjectID.get(frameObject.id);

						if (instance != null)
						{
							switch (frameObject.type)
							{
								case CREATE:
									__currentInstancesByFrameObjectID.set(frameObject.id, instance);
									__updateDisplayObject(instance.displayObject, frameObject, true);

								case UPDATE:
									__updateDisplayObject(instance.displayObject, frameObject);

								case DESTROY:
									__currentInstancesByFrameObjectID.remove(frameObject.id);
							}
						}
					}
				}

				// TODO: Less garbage?

				var currentInstances = new Array<FrameSymbolInstance>();
				var currentMasks = new Array<FrameSymbolInstance>();

				for (instance in __currentInstancesByFrameObjectID)
				{
					if (currentInstances.indexOf(instance) == -1)
					{
						currentInstances.push(instance);

						if (instance.clipDepth > 0)
						{
							currentMasks.push(instance);
						}
					}
				}

				currentInstances.sort(__sortDepths);
				__applyCurrentInstances(currentInstances, currentMasks);
			}

			__previousFrame = currentFrame;
		}
	}

	private function __enterCompactFrame(currentFrame:Int):Void
	{
		if (currentFrame == __previousFrame) return;

		var timeline = __symbol.compactTimeline;
		var data = timeline.objects;
		var updateFrameStart = __previousFrame < currentFrame ? (__previousFrame == -1 ? 0 : __previousFrame) : 0;
		var skipFrame = false;

		if (currentFrame == 1 && __previousFrame > currentFrame && timeline.getFrameStart(0) != timeline.getFrameEnd(0))
		{
			skipFrame = true;
			for (i in 1...timeline.frameCount)
			{
				if (timeline.getFrameStart(i) != timeline.getFrameEnd(i))
				{
					skipFrame = false;
					break;
				}
			}
		}

		if (!skipFrame)
		{
			if (updateFrameStart <= 0)
			{
				__currentInstancesByFrameObjectID = new Map();
			}

			for (i in updateFrameStart...currentFrame)
			{
				var position = timeline.getFrameStart(i);
				var end = timeline.getFrameEnd(i);

				while (position < end)
				{
					var objectPosition = position;
					var type:AnimateFrameObjectType = cast Std.int(data[position]);
					var id = Std.int(data[position + 1]);
					var instance = __activeInstancesByFrameObjectID.get(id);
					position = timeline.getNextObjectPosition(position);

					if (instance != null)
					{
						switch (type)
						{
							case CREATE:
								__currentInstancesByFrameObjectID.set(id, instance);
								__updateDisplayObjectCompact(instance.displayObject, objectPosition, true);

							case UPDATE:
								__updateDisplayObjectCompact(instance.displayObject, objectPosition);

							case DESTROY:
								__currentInstancesByFrameObjectID.remove(id);
						}
					}
				}
			}

			var currentInstances = new Array<FrameSymbolInstance>();
			var currentMasks = new Array<FrameSymbolInstance>();

			for (instance in __currentInstancesByFrameObjectID)
			{
				if (currentInstances.indexOf(instance) == -1)
				{
					currentInstances.push(instance);
					if (instance.clipDepth > 0)
					{
						currentMasks.push(instance);
					}
				}
			}

			currentInstances.sort(__sortDepths);
			__applyCurrentInstances(currentInstances, currentMasks);
		}

		__previousFrame = currentFrame;
	}

	private function __applyCurrentInstances(currentInstances:Array<FrameSymbolInstance>, currentMasks:Array<FrameSymbolInstance>):Void
	{
		var instance:FrameSymbolInstance;

		var existingChild:DisplayObject;
		var targetDepth:Int;
		var targetChild:DisplayObject;
		var child:DisplayObject;
		var maskApplied:Bool;

		for (i in 0...currentInstances.length)
		{
			existingChild = (i < __sprite.numChildren) ? __sprite.getChildAt(i) : null;
			instance = currentInstances[i];

			targetDepth = instance.depth;
			targetChild = instance.displayObject;

			if (existingChild != targetChild)
			{
				__sprite.addChildAt(targetChild, i);
			}

			child = targetChild;
			maskApplied = false;

			for (mask in currentMasks)
			{
				if (targetDepth > mask.depth && targetDepth <= mask.clipDepth)
				{
					#if (openfl >= "9.5.0")
					#if flash
					child.mask = mask.displayObject;
					#else
					child.clippingLayer = mask.displayObject;
					#end
					#else
					child.mask = mask.displayObject;
					#end
					maskApplied = true;
					break;
				}
			}

			if (currentMasks.length > 0 && !maskApplied && child.mask != null)
			{
				child.mask = null;
			}
		}

		#if !flash
		for (mask in currentMasks)
		{
			__markTimelineMask(mask.displayObject);
		}
		#end

		// TODO: How to tell if shapes are for a scale9Grid clip?
		if (__sprite.scale9Grid != null)
		{
			__sprite.graphics.clear();
			if (currentInstances.length > 0)
			{
				var displayObject = currentInstances[0].displayObject;
				if (#if (haxe_ver >= 4.2) Std.isOfType #else Std.is #end (displayObject, Shape))
				{
					var shape:Shape = cast displayObject;
					// for scale9Grid to work with the shape's graphics,
					// we need to move them to the __sprite instead
					// because scale9Grid does not apply to children
					__sprite.graphics.copyFrom(shape.graphics);
					__sprite.removeChild(displayObject);
				}
			}
		}
		else
		{
			var child:DisplayObject;
			var i = currentInstances.length;
			var length = __sprite.numChildren;

			while (i < length)
			{
				child = __sprite.getChildAt(i);

				// TODO: Faster method of determining if this was automatically added?

				for (instance in __activeInstances)
				{
					if (instance.displayObject == child)
					{
						// set MovieClips back to initial state (autoplay)
						if (#if (haxe_ver >= 4.2) Std.isOfType #else Std.is #end (child, MovieClip))
						{
							var movie:MovieClip = cast child;
							movie.gotoAndPlay(1);
						}

						__sprite.removeChild(child);
						i--;
						length--;
					}
				}

				i++;
			}
		}

		#if !openfljs
		__updateInstanceFields();
		#end
	}

	private function init(sprite:Sprite):Void
	{
		if (__activeInstances != null) return;

		__sprite = sprite;
		__instanceFields = [];
		__previousFrame = -1;
		__activeInstances = [];
		__activeInstancesByFrameObjectID = new Map();
		__currentInstancesByFrameObjectID = new Map();

		if (__symbol.compactTimeline != null)
		{
			__lastUpdatedCompact = new Map();
			__initCompactInstances();
		}
		else
		{
			__lastUpdated = new Map();

			var frame:Int;
			var frameData:AnimateFrame;
			var instance:FrameSymbolInstance;
			var duplicate:Bool;
			var symbol:AnimateSymbol;
			var displayObject:DisplayObject;

			// TODO: Create later?
			for (i in 0...scenes[0].numFrames)
			{
				frame = i + 1;
				frameData = __symbol.frames[i];

				if (frameData.objects == null) continue;

				for (frameObject in frameData.objects)
				{
					if (frameObject.type == AnimateFrameObjectType.CREATE)
					{
						if (__activeInstancesByFrameObjectID.exists(frameObject.id))
						{
							continue;
						}
						else
						{
							instance = null;
							duplicate = false;

							for (activeInstance in __activeInstances)
							{
								if (activeInstance.displayObject != null
									&& activeInstance.characterID == frameObject.symbol
									&& activeInstance.depth == frameObject.depth
									&& activeInstance.clipDepth == frameObject.clipDepth)
								{
									// TODO: Fix duplicates in exporter
									instance = activeInstance;
									duplicate = true;
									break;
								}
							}
						}

						if (instance == null)
						{
							symbol = __library.symbols.get(frameObject.symbol);

							if (symbol != null)
							{
								displayObject = symbol.__createObject(__library);

								if (displayObject != null)
								{
									#if !flash
									// displayObject.parent = __sprite;
									// displayObject.stage = __sprite.stage;

									// if (__sprite.stage != null) displayObject.dispatchEvent(new Event(Event.ADDED_TO_STAGE, false, false));
									#end

									instance = new FrameSymbolInstance(frame, frameObject.id, frameObject.symbol, frameObject.depth, displayObject,
										frameObject.clipDepth);
								}
							}
						}

						if (instance != null)
						{
							__activeInstancesByFrameObjectID.set(frameObject.id, instance);

							if (!duplicate)
							{
								__activeInstances.push(instance);
								__updateDisplayObject(instance.displayObject, frameObject);
							}
						}
					}
				}
			}
		}

		#if !openfljs
		__instanceFields = __getCachedInstanceFields(__sprite);
		#end

		enterFrame(1);
	}

	private function __initCompactInstances():Void
	{
		var timeline = __symbol.compactTimeline;
		var data = timeline.objects;

		for (i in 0...timeline.frameCount)
		{
			var frame = i + 1;
			var position = timeline.getFrameStart(i);
			var end = timeline.getFrameEnd(i);

			while (position < end)
			{
				var objectPosition = position;
				var type:AnimateFrameObjectType = cast Std.int(data[position]);
				var id = Std.int(data[position + 1]);
				var symbolID = Std.int(data[position + 2]);
				var depth = Std.int(data[position + 3]);
				var clipDepth = Std.int(data[position + 4]);
				position = timeline.getNextObjectPosition(position);

				if (type != AnimateFrameObjectType.CREATE || __activeInstancesByFrameObjectID.exists(id))
				{
					continue;
				}

				var instance:FrameSymbolInstance = null;
				var duplicate = false;

				for (activeInstance in __activeInstances)
				{
					if (activeInstance.displayObject != null
						&& activeInstance.characterID == symbolID
						&& activeInstance.depth == depth
						&& activeInstance.clipDepth == clipDepth)
					{
						// TODO: Fix duplicates in exporter
						instance = activeInstance;
						duplicate = true;
						break;
					}
				}

				if (instance == null)
				{
					var symbol = __library.symbols.get(symbolID);
					if (symbol != null)
					{
						var displayObject = symbol.__createObject(__library);
						if (displayObject != null)
						{
							instance = new FrameSymbolInstance(frame, id, symbolID, depth, displayObject, clipDepth);
						}
					}
				}

				if (instance != null)
				{
					__activeInstancesByFrameObjectID.set(id, instance);

					if (!duplicate)
					{
						__activeInstances.push(instance);
						__updateDisplayObjectCompact(instance.displayObject, objectPosition);
					}
				}
			}
		}
	}

	public override function initializeSprite(sprite:Sprite):Void
	{
		if (__activeInstances != null) return;

		init(sprite);

		__activeInstances = null;
		__activeInstancesByFrameObjectID = null;
		__currentInstancesByFrameObjectID = null;
		__instanceFields = null;
		__lastUpdated = null;
		__lastUpdatedCompact = null;
		__sprite = null;
		__previousFrame = -1;
	}

	@:noCompletion private function __sortDepths(a:FrameSymbolInstance, b:FrameSymbolInstance):Int
	{
		return a.depth - b.depth;
	}

	#if !flash
	@:noCompletion private inline function __markTimelineMask(displayObject:DisplayObject):Void
	{
		// SWF clipDepth>0 placements are masks even before a child exists in their depth range.
		if (!displayObject.__isMask)
		{
			displayObject.__isMask = true;
			displayObject.__setRenderDirty();
		}
	}
	#end

	@:noCompletion private function __updateDisplayObject(displayObject:DisplayObject, frameObject:AnimateFrameObject, reset:Bool = false):Void
	{
		if (displayObject == null) return;
		if (__lastUpdated.get(displayObject) == frameObject) return;

		if (frameObject.name != null)
		{
			displayObject.name = frameObject.name;
		}

		if (frameObject.matrix != null)
		{
			displayObject.transform.matrix = frameObject.matrix;
		}

		if (frameObject.colorTransform != null)
		{
			displayObject.transform.colorTransform = frameObject.colorTransform;
		}
		else if (reset #if !flash && !displayObject.transform.colorTransform.__isDefault(false) #end)
		{
			displayObject.transform.colorTransform = new ColorTransform();
		}

		displayObject.transform = displayObject.transform;

		if (frameObject.filters != null)
		{
			displayObject.filters = __createFilters(frameObject.filters);
		}
		else
		{
			displayObject.filters = null;
		}

		if (frameObject.visible != null)
		{
			displayObject.visible = frameObject.visible;
		}

		if (frameObject.blendMode != null)
		{
			displayObject.blendMode = frameObject.blendMode;
		}

		if (frameObject.cacheAsBitmap != null)
		{
			displayObject.cacheAsBitmap = frameObject.cacheAsBitmap;
		}

		if (frameObject.ratio != null)
		{
			__setRatio(displayObject, frameObject.symbol, frameObject.ratio);
		}

		#if (openfl >= "9.5.0")
		if (frameObject.metaData != null)
		{
			displayObject.metaData = frameObject.metaData;
		}
		#end

		#if openfljs
		Reflect.setField(__sprite, displayObject.name, displayObject);
		#end

		__lastUpdated.set(displayObject, frameObject);
	}

	@:noCompletion private function __updateDisplayObjectCompact(displayObject:DisplayObject, objectPosition:Int, reset:Bool = false):Void
	{
		if (displayObject == null) return;
		if (__lastUpdatedCompact.get(displayObject) == objectPosition) return;

		var timeline = __symbol.compactTimeline;
		var data = timeline.objects;
		var references = timeline.references;
		var flags = Std.int(data[objectPosition + 5]);
		var position = objectPosition + 6;

		if ((flags & AnimateTimelineData.HAS_MATRIX) != 0)
		{
			#if flash
			displayObject.transform.matrix = new Matrix(data[position], data[position + 1], data[position + 2], data[position + 3], data[position + 4] / 20,
				data[position + 5] / 20);
			#else
			displayObject.transform.__setTransform(data[position], data[position + 1], data[position + 2], data[position + 3], data[position + 4] / 20,
				data[position + 5] / 20);
			#end
			position += 6;
		}

		if ((flags & AnimateTimelineData.HAS_COLOR_TRANSFORM) != 0)
		{
			#if flash
			displayObject.transform.colorTransform = new ColorTransform(data[position] / 20, data[position + 1] / 20, data[position + 2] / 20,
				data[position + 3] / 20, data[position + 4] / 20, data[position + 5] / 20, data[position + 6] / 20, data[position + 7] / 20);
			#else
			var colorTransform = ColorTransform.__pool.get();
			colorTransform.redMultiplier = data[position] / 20;
			colorTransform.greenMultiplier = data[position + 1] / 20;
			colorTransform.blueMultiplier = data[position + 2] / 20;
			colorTransform.alphaMultiplier = data[position + 3] / 20;
			colorTransform.redOffset = data[position + 4] / 20;
			colorTransform.greenOffset = data[position + 5] / 20;
			colorTransform.blueOffset = data[position + 6] / 20;
			colorTransform.alphaOffset = data[position + 7] / 20;
			displayObject.transform.colorTransform = colorTransform;
			ColorTransform.__pool.release(colorTransform);
			#end
			position += 8;
		}
		else if (reset #if !flash && !displayObject.transform.colorTransform.__isDefault(false) #end)
		{
			#if flash
			displayObject.transform.colorTransform = new ColorTransform();
			#else
			var colorTransform = ColorTransform.__pool.get();
			displayObject.transform.colorTransform = colorTransform;
			ColorTransform.__pool.release(colorTransform);
			#end
		}

		#if flash
		displayObject.transform = displayObject.transform;
		#end

		if ((flags & AnimateTimelineData.HAS_FILTERS) != 0)
		{
			displayObject.filters = __createFilters(cast references[Std.int(data[position++])]);
		}
		else
		{
			displayObject.filters = null;
		}

		if ((flags & AnimateTimelineData.HAS_NAME) != 0)
		{
			displayObject.name = cast references[Std.int(data[position++])];
		}

		if ((flags & AnimateTimelineData.HAS_BLEND_MODE) != 0)
		{
			displayObject.blendMode = cast references[Std.int(data[position++])];
		}

		if ((flags & AnimateTimelineData.HAS_RATIO) != 0)
		{
			__setRatio(displayObject, Std.int(data[objectPosition + 2]), Std.int(data[position++]));
		}

		if ((flags & AnimateTimelineData.HAS_CACHE_AS_BITMAP) != 0)
		{
			displayObject.cacheAsBitmap = (flags & AnimateTimelineData.CACHE_AS_BITMAP) != 0;
		}

		if ((flags & AnimateTimelineData.HAS_VISIBLE) != 0)
		{
			displayObject.visible = (flags & AnimateTimelineData.VISIBLE) != 0;
		}

		#if (openfl >= "9.5.0")
		if ((flags & AnimateTimelineData.HAS_META_DATA) != 0)
		{
			displayObject.metaData = references[Std.int(data[position++])];
		}
		#end

		#if openfljs
		Reflect.setField(__sprite, displayObject.name, displayObject);
		#end

		__lastUpdatedCompact.set(displayObject, objectPosition);
	}

	@:noCompletion private function __setRatio(displayObject:DisplayObject, symbolID:Int, ratio:Int):Void
	{
		var symbol = __library.symbols.get(symbolID);

		if (#if (haxe_ver >= 4.2) Std.isOfType #else Std.is #end (symbol, AnimateMorphShapeSymbol)
			&& #if (haxe_ver >= 4.2) Std.isOfType #else Std.is #end (displayObject, Shape))
		{
			cast(symbol, AnimateMorphShapeSymbol).__setRatio(cast displayObject, ratio, __library);
		}
	}

	@:noCompletion private function __updateInstanceFields():Void
	{
		for (field in __instanceFields)
		{
			var length = __sprite.numChildren;
			for (i in 0...length)
			{
				var child = __sprite.getChildAt(i);
				if (child.name == field)
				{
					Reflect.setField(__sprite, field, child);
					break;
				}
			}
		}
	}

	@:noCompletion private static function __getCachedInstanceFields(displayObject:DisplayObject):Array<String>
	{
		var clazz = Type.getClass(displayObject);
		if (clazz == null)
		{
			return [];
		}

		var className = Type.getClassName(clazz);
		if (className == null)
		{
			return Type.getInstanceFields(clazz);
		}

		var cached = __instanceFieldsCacheByClassName.get(className);
		if (cached == null)
		{
			cached = Type.getInstanceFields(clazz);
			__instanceFieldsCacheByClassName.set(className, cached);
		}

		return cached;
	}

	@:noCompletion private static function __createFilters(filters:Array<FilterType>):Array<BitmapFilter>
	{
		var result:Array<BitmapFilter> = [];

		for (filter in filters)
		{
			switch (filter)
			{
				case BlurFilter(blurX, blurY, quality):
					result.push(new BlurFilter(blurX, blurY, quality));

				case ColorMatrixFilter(matrix):
					result.push(new ColorMatrixFilter(matrix));

				case DropShadowFilter(distance, angle, color, alpha, blurX, blurY, strength, quality, inner, knockout, hideObject):
					result.push(new DropShadowFilter(distance, angle, color, alpha, blurX, blurY, strength, quality, inner, knockout, hideObject));

				case GlowFilter(color, alpha, blurX, blurY, strength, quality, inner, knockout):
					result.push(new GlowFilter(color, alpha, blurX, blurY, strength, quality, inner, knockout));
			}
		}

		return result;
	}

	#if hscript
	@:noCompletion private function __createScriptCallback(parser:Parser, scriptSource:String):MovieClip->Void
	{
		var program = parser.parseString(scriptSource);
		var interp = new Interp();

		return function(scope:MovieClip):Void
		{
			interp.variables.set("this", scope);
			interp.execute(program);
		};
	}
	#end

	#if js
	@:noCompletion private function __createScriptCallback(scriptSource:String):MovieClip->Void
	{
		var script = untyped untyped #if haxe4 js.Syntax.code #else __js__ #end ("eval({0})", "(function(){" + scriptSource + "})");
		return function(scope:MovieClip):Void
		{
			try
			{
				script.call(scope);
			}
			catch (e:Dynamic)
			{
				Log.info("Error evaluating frame script\n "
					+ e
					+ "\n"
					+ haxe.CallStack.exceptionStack().map(function(a)
					{
						return untyped a[2];
					}).join("\n")
					+ "\n"
					+ e.stack
					+ "\n"
					+ untyped script.toString());
			}
		};
	}
	#end
}

#if !openfl_debug
@:fileXml('tags="haxe,release"')
@:noDebug
#end
private class FrameSymbolInstance
{
	public var characterID:Int;
	public var clipDepth:Int;
	public var depth:Int;
	public var displayObject:DisplayObject;
	public var initFrame:Int;
	public var initFrameObjectID:Int; // TODO: Multiple frame object IDs may refer to the same instance

	public function new(initFrame:Int, initFrameObjectID:Int, characterID:Int, depth:Int, displayObject:DisplayObject, clipDepth:Int)
	{
		this.initFrame = initFrame;
		this.initFrameObjectID = initFrameObjectID;
		this.characterID = characterID;
		this.depth = depth;
		this.displayObject = displayObject;
		this.clipDepth = clipDepth;
	}
}
