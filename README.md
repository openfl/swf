[![MIT License](https://img.shields.io/badge/license-MIT-blue.svg?style=flat)](LICENSE.md) [![Haxelib Version](https://img.shields.io/github/tag/openfl/swf.svg?style=flat&label=haxelib)](https://lib.haxe.org/p/swf)

SWF
===

Provides runtime or compile-time parsing and processing of SWF/SWC assets for use with OpenFL. SWF content can then be used for design or (beta) animation in projects deployed to desktop, web, mobile and console targets in both web and native technologies.

Use of this library for static design content has a track record in production. Use of this library for animation should be considered beta and may not be optimized for performance. Contributions to improve performance are welcome!

There are three primary code paths within the library:

 1. SWF

 Type "swf" provides full parsing of the SWF/SWC format (based upon the original as3swf library by Claus Wahlers). This code is optimized primarily for completeness and accuracy rather than performance. Once a SWF has been fully parsed, it can be exported into a new runtime-optimized format (SWFLite, Animate) or there is a rudimentary implemention available for using the parsed SWF content directly at runtime. Those interested in improving this code path may be interested in looking at https://github.com/openfl/openfl-player as a start to testing and improving runtime SWF loading and playback.

 2. SWFLite

 Type "swflite" is an older exporter format, previously integrated within OpenFL. The code exists in this library primarily for historical reasons. After parsing the SWF content using the "swf" code path, a new format was generated with the help of the Haxe serializer. Despite runtime file-size and performance improvements based on the format, the reliance on Haxe serialization had downsides to backward compatibility.

 3. Animate

 Type "animate" is the latest exporter format, and the default for all targets. It combines the benefits of the "swflite" format while writing to JSON and compressing all assets into a single ZIP file. It can be iteratively improved while maintaining backward compatibility. The Macromedia SWF format also has these benefits, however it is optimized for a runtime different from modern web browsers. For example, images in a Macromedia SWF file may have premultiplied alpha applied to bitmaps already. There is no quick way to render this properly using HTML5 canvas. The Animate library format offers an opportunity for to pre-process SWF content into a flexible format optimized for modern production-use.

This library can be called automatically by the OpenFL/Lime command-line tools to process `<library />` tags, or it can be used on the command-line to process SWF files into Animate ZIP files.

Compact Animate timelines
=========================

Projects with large Animate libraries may define
`swf_compact_animate_timelines` to keep serialized timeline events in compact
numeric buffers. The default parser creates one `AnimateFrame` and
`AnimateFrameObject` graph for every frame and event, including separate
matrix, color-transform and filter objects. The compact mode decodes these
values directly during playback, reducing retained managed memory and the
amount of graph traversal performed by full garbage collections. Filters are
rare, so they are still kept parsed.

Hardware-only Animate bitmap cache
==================================

Native hardware-rendered projects may define `swf_hardware_bitmap_cache` to
share each Animate bitmap asset between bitmap instances. After its texture is
uploaded, the decoded CPU image is released. OpenFL draws shape paths in
software, which reads the pixels of bitmap fills, so bitmaps used by shapes
keep one shared readable `BitmapData` instead.

This mode is opt-in because cached bitmap assets used by direct `Bitmap`
instances become non-readable. Pixel read/write APIs and software-renderer
fallback are not supported for those bitmaps, and their textures cannot be
restored after a graphics context is lost.

The exported Animate asset format does not change, and standard timeline
playback remains compatible. This mode is opt-in because code that accesses
`AnimateSpriteSymbol.frames` directly will not receive the eagerly expanded
legacy metadata.

Video of old FLV files
======================

The `swf.video` package decodes the video that only Flash has: Sorenson H.263
and VP6, with or without transparency. It is written in Haxe alone, works on
every target, and gives the pictures of Adobe's player. It needs nothing else of
this library or of OpenFL, and is left out of projects that do not use it.

```haxe
import haxe.io.Bytes;
import swf.video.*;

var file = new FLVFile(bytes);
var decoder = new FLVDecoder(file);
var pixels = null;

for (tag in file.videoTags)
{
    // A damaged frame is refused, and the picture before it stays
    if (!decoder.decode(tag)) continue;

    if (pixels == null) pixels = Bytes.alloc(decoder.width * decoder.height * 4);
    decoder.writeRGBA(pixels);
}

// The sound as an MP3 or a WAV file, or null
var sound = new FLVSound(file).bytes;
```

`writeRGBA()` has the order of a canvas in a browser, and `writeBGRA()` that of
the pictures of Lime and OpenFL on native targets.

Sound is taken from files that have it as MP3 or uncompressed. FLV files with
H.264 video or AAC sound are not read.

`FLVDecoder` is for the tags of an FLV file. Use `VideoDecoder` for frames that
come without one, such as those of a SWF, which has one `VideoFrame` tag for
each picture. The codec and the size are those of its `DefineVideoStream` tag:

```haxe
var decoder = new VideoDecoder(FLVFile.VIDEO_VP6, width, height);

// Where the data of a frame starts in the bytes, and how long it is
if (decoder.decode(bytes, start, length)) decoder.writeRGBA(pixels);
```

An empty or damaged frame is refused, and the picture before it stays.


Usage
=====

First, make sure that `<haxelib name="swf" />` has been added to your project.

Then, you can add `<library path="to/your.swf" preload="true" />` to include a SWF library. This will be available at runtime using the file name of the SWF (minus the ".swf") or you can add `id="my-unique-id"` to specify a custom name.

There is a (beta) option for `generate="true"` to generate Haxe classes for each "Export for ActionScript" type in the SWF file. The `preload` is also optional, but is recommended to simplify use.

You can create an "Export for ActionScript" clip from a SWF like this:

```haxe
var clip = Assets.getMovieClip("my-swf:MyMovieClipName");
```

If you would prefer to create the whole timeline, use an empty clip name:

```haxe
var timeline = Assets.getMovieClip("my-swf:");
```

If you use the 'generate' option, you would instead create a new instance like this:

```haxe
var clip = new MyMovieClipName();
```

You can also process files from the command-line, and load them later:

```bash
haxelib run swf process
haxelib run swf process path/to/swfs
haxelib run swf process test.swf
haxelib run swf process test.swf path/to/test.zip
haxelib run swf process test.swf output/path
```

For example:

```bash
haxelib run swf process test.swf
```

This will generate a "test.zip" file which can be loaded at runtime later:

```haxe
import swf.exporters.animate.AnimateLibrary;
import openfl.utils.Assets;

...

AnimateLibrary.loadFromFile("path/to/test.zip").onComplete(function(library)
{
    var clip = library.getMovieClip("MyMovieClipName");
    // or
    Assets.registerLibrary("my-swf", library);
    var clip = Assets.getMovieClip("my-swf:MyMovieClipName");
});
```


Installation
============

You can easily install SWF using haxelib:

    haxelib install swf

To add it to a Lime or OpenFL project, add this to your project file:

    <haxelib name="swf" />


Development Builds
==================

Clone the SWF repository:

    git clone https://github.com/openfl/swf

Tell haxelib where your development copy of SWF is installed:

    haxelib dev swf swf

Rebuild the SWF library tools:

    ```bash
    openfl rebuild tools
    # or
    cd swf
    haxe rebuild.hxml
    ```

To return to release builds:

    haxelib dev swf
