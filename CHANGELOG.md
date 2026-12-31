3.6.0 (unreleased)
------------------

* Added the `swf.video` package, which decodes the Sorenson H.263 and VP6 video of old FLV files on every target, and reads their MP3 and uncompressed sound
* Added `swf.video.VideoDecoder`, which decodes single frames of these codecs without an FLV file, such as those of a SWF
* Added the types of named children to clips without a linkage, so `door.myDoor.myArt.amArena.gotoAndStop(3)` compiles in Haxe 4.3 with only `door` exported for ActionScript
* Fixed Animate exports of SWF files with clips that place each other, which failed with a stack overflow

3.5.0 (12/26/2026)
------------------

* Added `DisplayObject.metaData` support for Animate libraries
* Added `lineGradientStyle` support for SWF shapes in Animate, SWFLite and runtime shapes
* Added shape tween (`DefineMorphShape` and `DefineMorphShape2`) support for Animate libraries
* Added caching of generated classes for Flash and AIR SWF libraries
* Added export of linked MP3 and uncompressed sounds in Animate libraries (MP3 on native targets requires Lime 8.4 or newer)
* Added the `swf_compact_animate_timelines` define, to keep Animate timelines in compact buffers instead of one object per frame and event
* Added the `swf_hardware_bitmap_cache` define, to share Animate bitmaps and release their CPU images once uploaded
* Improved `generate="true"` on Animate libraries to compile the generated classes, so symbols are created as their linkage class
* Improved Animate shape memory usage by keeping commands compact until a shape is first drawn
* Improved SWF exporter performance for shapes with many drawing commands
* Improved timeline performance by caching instance field lists per class
* Improved dynamic text performance by caching the embedded font found for each symbol
* Improved Animate export speed on Neko by computing CRC32 values with zlib
* Improved Animate library memory usage by releasing the library's text once its symbols are parsed
* Changed `AnimateShapeSymbol.commands` to be `null` for shapes loaded from an Animate library
* Changed `ShapeCommand` and `AnimateShapeCommand` to include `LineGradientStyle`, so exhaustive `switch` statements over them need another case
* Changed haxelib.json to declare the `format` dependency
* Fixed Animate and SWFLite exports of SWF files without ABC or `SymbolClass` tags, such as AS2 SWF files using `ExportAssets`
* Fixed `SWFLibrary` failing to load non-embedded SWF files
* Fixed processing SWF files with linked Speex sounds
* Fixed generated Animate classes using another library's symbol when several libraries export the same class
* Fixed generated Animate classes not being used, or extending the wrong base class, when the library has a `prefix`
* Fixed the document class not being applied to the root timeline when it is not named `*_fla.MainTimeline`
* Fixed clipping characters being displayed when nothing is in their mask range
* Fixed reused timeline instances keeping an outdated `clipDepth`
* Fixed Animate `blendMode` being set to the string `"null"`
* Fixed `clippingLayer` being set on the Flash target
* Fixed SWFLite timelines failing to compile on the Flash target
* Fixed `DefineFont2` and `DefineFont3` parsing reading past the tag for fonts without layout
* Fixed frame scripts and base classes being lost in SWF files with several `DoABC` tags, by keeping the byte code of each tag in `byteCodes`
* Fixed the older `DoABC` tag (72) being ignored
* Fixed frame scripts taking the code of another method in SWF files where some methods have no body, such as the methods of an interface
* Fixed sprites without an `End` tag taking the tags after them, which could make the Animate exporter overflow the stack
* Fixed an exception when a sprite without frames is displayed
* Fixed `EnableTelemetry` tags without a password being reported as having excess bytes
* Fixed publishing SWF files on C++ targets, where writing a bit field read past the end of the data or overwrote the bytes after it
* Fixed `SWFRoot.publish()` sizing bit fields from the decimal digits of each value, which wrote broken matrices, rectangles, color transforms and shapes
* Fixed morph shapes moving to the origin at style changes, leaving paths open, and losing focal gradients, gradient modes and the width of filled lines
* Fixed generated Flash/AIR classes being written to the wrong package directory
* Fixed C++ compile error in `AnimateLibraryExporter` class generation
* Fixed Animate libraries created without a UUID being registered under a `null` key
* Fixed processed Animate ZIP files not being closed after writing
* Fixed the command-line tools showing the version of Lime instead of swf
* Fixed characters using the `scale9Grid` of a character with the same ID in another SWF file
* Fixed the command-line tools keeping every SWF file they process in memory
* Fixed `DefineFontInfo` tags with 16-bit character codes, or a null at the end of the font name, being read past their end
* Fixed static text missing its letters in exported SWF files when its font uses the older `DefineFont` tag
* Fixed static text with `DefineFont2` fonts being drawn 20 times too small, and the ascent and descent of these fonts being exported 20 times too small
* Fixed exported SWF files missing the glyphs of fonts that dynamic text uses, except those that static text uses too
* Fixed `DefineBitsJPEG2`, `DefineBitsJPEG3` and `DefineBitsJPEG4` images that are stored in two parts being cut off after the first one in SWF 8 and newer files, which could also make the exporters fail
* Fixed `DefineBits` images being exported without the tables of the `JPEGTables` tag, so that no decoder could open them
* Fixed the exporters failing with a "Class cast error" when dynamic text uses the older `DefineFont` tag, or a font that is not in the file
* Fixed `getCharacter()` returning the first tag of the file on C++ when there is no such character
* Fixed `DefineShape` shapes with 255 or more styles failing to parse
* Fixed the tags of files protected with SWF Encrypt ending at its signature, so that nothing was exported
* Fixed one tag that cannot be read stopping a SWF file from loading or being exported, it is now left out with a warning
* Fixed `SWFLiteExporter` failing on HashLink when a class is linked to anything but a sprite
* Fixed text and font names of SWF files for Flash Player 5 and older, which are not UTF-8, making the exporters fail or losing their accented letters and quotes


3.4.0 (11/11/2025)
------------------

* Added `BevelFilter` and `ConvolutionFilter` support
* Fixed duplicate `scale9Grid` graphics
* Fixed clipping layers in OpenFL 9.5 and newer, since masks cannot be shared
* Fixed some filter imports on Flash target
* Fixed wrong minimum and maximum integer values used for certain comparisons
* Fixed string formatting conversion from ActionScript to Haxe
* Fixed `swf.runtime.MovieClip` exception when setting field that does not exist on some targets

3.3.1 (10/22/2024)
------------------

* Fixed run script


3.3.0 (10/22/2024)
------------------

* Added `SymbolUtils` utility class to reduce duplicate code
* Added Implementation for `IDisplayObjectLoader`
* Improved garbage collection performance
* Fixed `haxelib run swf process` with a single argument
* Fixed memory leak
* Fixed crash when `Sprite` is cast as a `Shape`
* Fixed ndll loader path for arm64 Mac


3.2.0 (10/27/2022)
------------------

* Added `AnimateLibrary.loadFromFile` for processed ZIP files
* Added `AnimateLibrary.loadFromBytes` and `AnimateLibrary.loadFromBundle`
* Added `haxelib run swf generate` to generate SWF classes
* Improved `haxelib run swf process` to support directories and files
* Improved `haxelib run swf` as a standalone tool for SWF pre-processing
* Improved log output for better feedback
* Fixed blend mode support in Animate libraries
* Fixed support for `Assets.list` and `AssetType.MOVIE_CLIP`


3.1.1 (09/12/2022)
------------------

* Fixed "Invalid field access : length" error


3.1.0 (08/31/2022)
------------------

* Added support for OpenFL 9.2 `@:bind` to extend SWF symbol classes
* Added support to extend `Sprite` classes (in addition to `MovieClip`)
* Added initial support for SWC files
* Added support for multiple labels per frame in Animate libraries
* Improved `MovieClip` animation performance in Animate libraries
* Improved class generation to allow `generate="false"` to disable
* Fixed initialization order to allow extending generating classes
* Fixed support for `Assets.exists` without specifying asset type
* Fixed `Std.is` deprecation warnings


3.0.2 (09/16/2020)
------------------

* Remove `implements Dynamic` on MovieClip template for Haxe 4 support


3.0.1 (09/14/2020)
------------------

* Fixed support for scale9Grid in the Animate timeline
* Fixed warnings while compiling using Animate timeline and the HTML5 target
* Fixed a compilation issue when generating classes and targeting Flash


3.0.0 (08/14/2020)
------------------

* Initial release using Timeline API (OpenFL >= 9)
