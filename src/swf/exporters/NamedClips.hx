package swf.exporters;

import haxe.Template;
import hxp.Path;
import lime.tools.Asset;
import lime.tools.AssetType;
import openfl.display.MovieClip;

/**
	Types for the clips that have named children but no linkage, so that the compiler knows
	`door.myDoor.myArt`. Each symbol has one, named after the first place that names the clip.
**/
class NamedClips
{
	public static inline var MOVIE_CLIP = "openfl.display.MovieClip";

	private static inline var MAX_NAME_LENGTH = 64;
	private static var keywords = ("abstract break case cast catch class continue default do dynamic else enum extends extern false final for function if "
		+ "implements import in inline interface macro new null operator overload override package private public return static super switch this throw true "
		+ "try typedef untyped using var while").split(" ");
	// what the generated code itself refers to, and what every JavaScript object has
	private static var usedNames = ["Std", "swf", "constructor"];
	private static var movieClipFields = Type.getInstanceFields(MovieClip);

	private var clips:Array<NamedClip>;
	private var getChildren:Int->Array<NamedChild>;
	private var getType:Int->String;
	private var names:Map<String, Bool>;
	private var packageName:String;
	private var types:Map<Int, String>;

	/**
		`getChildren` returns the named children of a clip, and `getType` the type of a symbol:
		`MOVIE_CLIP` if it is a clip without a linkage, `null` if it has none.
	**/
	public function new(libraryName:String, getChildren:Int->Array<NamedChild>, getType:Int->String)
	{
		this.getChildren = getChildren;
		this.getType = getType;

		clips = [];
		names = new Map();
		types = new Map();

		// a package of this library, that no class of a project or of another SWF is in
		packageName = "swf.generated._" + ~/[^A-Za-z0-9_]/g.map(libraryName, function(e) return "_" + StringTools.hex(e.matched(0).charCodeAt(0)));
	}

	/**
		Whether a child of this name can be a field of a generated class
	**/
	public static function isValidName(name:String):Bool
	{
		return ~/^(?!__|get_|set_)[A-Za-z_][A-Za-z0-9_]*$/.match(name)
			&& keywords.indexOf(name) == -1
			&& usedNames.indexOf(name) == -1
			&& movieClipFields.indexOf(name) == -1
			&& movieClipFields.indexOf("get_" + name) == -1
			&& movieClipFields.indexOf("set_" + name) == -1;
	}

	/**
		The type of a clip without a linkage, which `parentName` has as `name`
	**/
	public function getClipType(symbolID:Int, parentName:String, name:String):String
	{
		if (!types.exists(symbolID))
		{
			types.set(symbolID, MOVIE_CLIP);

			for (child in getChildren(symbolID))
			{
				if (isValidName(child.name) && getType(child.symbolID) != null)
				{
					var clip = {symbolID: symbolID, name: createName(parentName + "_" + name)};
					clips.push(clip);
					types.set(symbolID, packageName + "." + clip.name);
					break;
				}
			}
		}

		return types.get(symbolID);
	}

	public function isClipType(type:String):Bool
	{
		return type == MOVIE_CLIP || StringTools.startsWith(type, packageName + ".");
	}

	/**
		Adds the types that `getClipType` has returned, and those of the clips in them
	**/
	public function generate(templateData:String, uuid:String, targetPath:String, output:Array<Asset>):Void
	{
		var directory = Path.combine(targetPath, packageName.split(".").join("/"));
		var template = new Template(templateData);

		// clips grows while the children are named
		var i = 0;
		while (i < clips.length)
		{
			var clip = clips[i++];

			var file = new Asset("", Path.combine(directory, clip.name + ".hx"), AssetType.TEMPLATE);
			file.embed = false;
			file.data = template.execute({
				UUID: uuid,
				PACKAGE_NAME: packageName,
				CLASS_NAME: clip.name,
				SYMBOL_ID: clip.symbolID,
				CLASS_PROPERTIES: getProperties(clip)
			});
			output.push(file);
		}
	}

	private function createName(name:String):String
	{
		name = ~/[^A-Za-z0-9_]/g.replace(name, "_").substr(0, MAX_NAME_LENGTH);
		if (!~/^_*[A-Z]/.match(name)) name = "Clip" + name;

		// some file systems ignore case
		var unique = name;
		var count = 1;
		while (names.exists(unique.toLowerCase()))
		{
			unique = name + "_" + (++count);
		}
		names.set(unique.toLowerCase(), true);
		return unique;
	}

	private function getProperties(clip:NamedClip):Array<{name:String, type:String}>
	{
		var properties = [];
		var propertiesByName = new Map<String, {name:String, type:String}>();

		for (child in getChildren(clip.symbolID))
		{
			var type = isValidName(child.name) ? getType(child.symbolID) : null;
			if (type == null) continue;
			if (type == MOVIE_CLIP) type = getClipType(child.symbolID, clip.name, child.name);

			var property = propertiesByName.get(child.name);
			if (property == null)
			{
				property = {name: child.name, type: type};
				propertiesByName.set(child.name, property);
				properties.push(property);
			}
			else if (property.type != type)
			{
				// another symbol has the same name on another frame
				property.type = isClipType(property.type) && isClipType(type) ? MOVIE_CLIP : "openfl.display.DisplayObject";
			}
		}

		return properties;
	}
}

typedef NamedChild =
{
	name:String,
	symbolID:Int
}

private typedef NamedClip =
{
	symbolID:Int,
	name:String
}
