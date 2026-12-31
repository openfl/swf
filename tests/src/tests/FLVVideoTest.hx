package tests;

import haxe.crypto.Md5;
import haxe.io.Bytes;
import haxe.io.BytesBuffer;
import openfl.utils.Assets;
import swf.video.FLVDecoder;
import swf.video.FLVFile;
import swf.video.FLVSound;
import swf.video.SorensonDecoder;
import swf.video.VP6Decoder;
import swf.video.VideoDecoder;
import utest.Assert;
import utest.Test;

/**
	The clips are 30 pictures of 64x48 at 25 fps with a key frame at 0 and at 0.6 s. The luma of the first 16x16 block is 40
	more than five times the number of the picture, the block at its right is red and the one below it blue. video-h263.flv
	has sound of 5512 Hz whose samples count up from 0, video-vp6.flv has none, and video-vp6-alpha.flv an MP3 tone, four
	columns and two rows less to show, and pictures that are opaque in the left half, half transparent in the next quarter
	and transparent in the last one.
**/
class FLVVideoTest extends Test
{
	private static inline var ALPHA:String = "fixtures/video-vp6-alpha.flv";
	private static inline var H263:String = "fixtures/video-h263.flv";
	private static inline var VP6:String = "fixtures/video-vp6.flv";

	public function testColorsAreThoseOfAdobesPlayer():Void
	{
		// For each macroblock its blue and red difference, then the brightness of its four blocks. The colors were read from
		// a video of exactly this frame in AIR 32, and not calculated. White is 254 there.
		var blocks = [
			[128, 128, 16, 17, 235, 236],
			[128, 128, 60, 126, 200, 254],
			[90, 240, 81, 40, 120, 200],
			[54, 34, 145, 60, 100, 220],
			[240, 110, 41, 20, 90, 180],
			[16, 146, 210, 120, 50, 235],
			[166, 16, 170, 80, 110, 225],
			[202, 222, 106, 30, 70, 160]
		];
		var colors = [
			[0x000000, 0x010101, 0xFEFEFE, 0xFFFFFF],
			[0x333333, 0x808080, 0xD6D6D6, 0xFFFFFF],
			[0xFE0000, 0xCE0000, 0xFF2C2C, 0xFF8A89],
			[0x00FF01, 0x009C00, 0x00CB00, 0x57FF58],
			[0x0000FE, 0x0000E6, 0x3939FF, 0xA2A1FF],
			[0xFEFE00, 0x959600, 0x444400, 0xFFFF1D],
			[0x00FFFF, 0x009697, 0x00B9BA, 0x40FFFF],
			[0xFE00FD, 0xA600A5, 0xD400D4, 0xFF3EFF]
		];

		// 63 wide to have a last column whose neighbour is not shown
		for (width in [64, 63])
		{
			var file = new FLVFile(fileOf([createH263(width, 32, blocks)]));
			var decoder = new FLVDecoder(file);
			Assert.isTrue(decoder.decode(file.videoTags[0]));
			Assert.equals(width, decoder.width);
			var pixels = Bytes.alloc(width * 32 * 4);
			decoder.writeRGBA(pixels);
			var wrong:Array<String> = [];

			for (y in 0...32)
			{
				for (x in 0...width)
				{
					var place = (y * width + x) * 4;
					var color = (pixels.get(place) << 16) | (pixels.get(place + 1) << 8) | pixels.get(place + 2);
					var expected = colors[(y >> 4) * 4 + (x >> 4)][((y >> 3) & 1) * 2 + ((x >> 3) & 1)];
					if (color != expected) wrong.push(StringTools.hex(color, 6) + " in place of " + StringTools.hex(expected, 6) + " at " + x + ", " + y);
					if (pixels.get(place + 3) != 255) wrong.push("transparent at " + x + ", " + y);
				}
			}

			Assert.equals(0, wrong.length, wrong.length + " pixels, first " + wrong[0]);
		}
	}

	public function testPicturesAreThoseOfAdobesPlayer():Void
	{
		// These pictures were compared with those of AIR 32, and every target has to give the same
		Assert.equals("30 c7b592fb4e58c1e08ddf010a3c6ef48b", hashPictures(getBytes(H263)));
		Assert.equals("30 84ebd66292ec14fa69b6b62b1e0658f1", hashPictures(getBytes(VP6)));
		Assert.equals("30 644914010a5b18f51f56ac3618bb78e2", hashPictures(getBytes(ALPHA)));
	}

	public function testFramesWithoutAFile():Void
	{
		Assert.equals(30, checkFrames(getFrames(getBytes(H263)), 64, 48));
		Assert.equals(30, checkFrames(getFrames(getBytes(VP6)), 64, 48));
		Assert.equals(30, checkFrames(getFrames(getBytes(ALPHA)), 60, 46));
	}

	public function testDamagedKeyFramesWithoutAFile():Void
	{
		for (path in [VP6, H263, ALPHA])
		{
			var frames = getFrames(getBytes(path));
			var damaged = path == VP6 ? damageVP6(frames[0]) : (path == H263 ? damageH263(frames[0]) : damageAlpha(frames[0]));
			var width = path == ALPHA ? 60 : 64;
			var height = path == ALPHA ? 46 : 48;

			for (i in 0...damaged.length)
			{
				var order = [damaged[i], frames[1], frames[0], frames[1], damaged[i], frames[2], frames[3], frames[15], frames[16]];
				Assert.equals(4, checkFrames(order, width, height), path + ", damaged in way " + i);
			}
		}
	}

	public function testEmptyFrames():Void
	{
		for (path in [H263, VP6, ALPHA])
		{
			var frames = getFrames(getBytes(path));
			var codec = frames[0].get(0) & 15;
			var decoder = new VideoDecoder(codec, 64, 48);
			var expected = new VideoDecoder(codec, 64, 48);

			// Before the first picture there is nothing to write
			Assert.isFalse(decoder.decode(Bytes.alloc(0), 0, 0));
			Assert.isFalse(decoder.decode(null, 0, 0));
			Assert.equals(0, decoder.width);
			Assert.equals(0, decoder.height);
			decoder.writeRGBA(Bytes.alloc(0));

			for (i in 0...3)
			{
				var frame = takeOut(frames[i]);
				Assert.isTrue(decoder.decode(frame, 0, frame.length));
				Assert.isTrue(expected.decode(frame, 0, frame.length));

				// The picture stays, and the next frame builds on it
				Assert.isFalse(decoder.decode(Bytes.alloc(0), 0, 0));
				Assert.isFalse(decoder.decode(frame, frame.length, 0));
				Assert.equals(0, getVideoPixels(expected).compare(getVideoPixels(decoder)), path + ", picture " + i);
			}

			decoder.reset();
			var frame = takeOut(frames[1]);
			Assert.isFalse(decoder.decode(frame, 0, frame.length));
			frame = takeOut(frames[15]);
			Assert.isTrue(decoder.decode(frame, 0, frame.length));
		}
	}

	public function testTransparentFramesWithAWrongSize():Void
	{
		var frames = [for (frame in getFrames(getBytes(ALPHA))) takeOut(frame)];
		var decoder = new VideoDecoder(FLVFile.VIDEO_VP6_ALPHA, 60, 46);

		function decode(frame:Bytes):Bool
		{
			return decoder.decode(frame, 0, frame.length);
		}

		function enlarge(frame:Bytes):Bytes
		{
			// One byte more than there is behind the size
			var bytes = frame.sub(0, frame.length);
			var size = frame.length - 3 + 1;
			bytes.set(0, size >> 16);
			bytes.set(1, (size >> 8) & 0xFF);
			bytes.set(2, size & 0xFF);
			return bytes;
		}

		Assert.isTrue(decode(frames[0]));
		var pixels = getVideoPixels(decoder);

		// The next one builds on the picture before, but not when a key frame is lost
		Assert.isFalse(decode(enlarge(frames[1])));
		Assert.equals(0, pixels.compare(getVideoPixels(decoder)));
		Assert.isTrue(decode(frames[1]));
		pixels = getVideoPixels(decoder);
		Assert.isFalse(decode(enlarge(frames[15])));
		Assert.isFalse(decode(frames[16]));
		Assert.equals(0, pixels.compare(getVideoPixels(decoder)));
		Assert.isTrue(decode(frames[15]));

		// Not even the size, or nothing behind it
		pixels = getVideoPixels(decoder);
		for (length in 1...4) Assert.isFalse(decoder.decode(frames[15], 0, length), length + " bytes");
		Assert.equals(0, pixels.compare(getVideoPixels(decoder)));
		Assert.isTrue(decode(frames[16]));
	}

	public function testSizesThatAreNoMultipleOf16():Void
	{
		for (path in [VP6, ALPHA])
		{
			var frame = takeOut(getFrames(getBytes(path))[0]);
			var codec = path == VP6 ? FLVFile.VIDEO_VP6 : FLVFile.VIDEO_VP6_ALPHA;
			var whole = new VideoDecoder(codec, 64, 48);
			Assert.isTrue(whole.decode(frame, 0, frame.length));
			Assert.equals(64, whole.width);
			Assert.equals(48, whole.height);
			var expected = getVideoPixels(whole);

			for (size in [[63, 47], [50, 33], [49, 48], [64, 35]])
			{
				var decoder = new VideoDecoder(codec, size[0], size[1]);
				Assert.isTrue(decoder.decode(frame, 0, frame.length));
				Assert.equals(size[0], decoder.width);
				Assert.equals(size[1], decoder.height);

				// The left and upper part of it
				var pixels = getVideoPixels(decoder);
				var wrong = 0;

				for (row in 0...size[1])
				{
					var stride = size[0] * 4;
					if (pixels.sub(row * stride, stride).compare(expected.sub(row * 64 * 4, stride)) != 0) wrong++;
				}

				Assert.equals(0, wrong, path + ", wrong rows at " + size);
			}
		}

		// H.263 has its size in the frame
		var gray = [for (i in 0...8) [128, 128, 60, 60, 60, 60]];
		Assert.equals(1, checkFrames([createH263(63, 31, gray)], 63, 31));
	}

	public function testOtherCodecsAreRefused():Void
	{
		var frame = takeOut(getFrames(getBytes(VP6))[0]);
		for (codec in [0, 1, 3, 6, 7]) Assert.isFalse(new VideoDecoder(codec, 64, 48).decode(frame, 0, frame.length));
	}

	public function testBGRAHasTheSameColors():Void
	{
		for (path in [H263, VP6, ALPHA])
		{
			var file = new FLVFile(getBytes(path));
			var decoder = new FLVDecoder(file);
			Assert.isTrue(decoder.decodeFirst());
			var expected = getPixels(decoder);
			var pixels = Bytes.alloc(expected.length);
			decoder.writeBGRA(pixels);

			for (i in 0...expected.length >> 2)
			{
				var blue = expected.get(i * 4 + 2);
				expected.set(i * 4 + 2, expected.get(i * 4));
				expected.set(i * 4, blue);
			}

			Assert.equals(0, expected.compare(pixels), path);
		}
	}

	public function testDamagedFramesGiveTheSamePicturesOnEveryTarget():Void
	{
		var good = getBytes(VP6);
		var tags = new FLVFile(good).videoTags;
		var hashes = [
			"13 0bcb8aa2b7cb05871e6781305c0aa7f3",
			"26 99d5f7dd89099fd354fea09ab681c445",
			"25 122591b4eee8562eb39f4222b3260947",
			"28 33111d804c0ab7e2c2b53b909935bb5a"
		];

		// The first bytes of what is coded in a frame. No encoder starts it with 0xFF, which is more than the range that
		// the reader of its bits starts with
		for (place in 5...9)
		{
			var bytes = good.sub(0, good.length);
			for (i in 10...tags.length) bytes.set(tags[i].position + place, 0xFF);

			var hash = hashPictures(bytes);
			Assert.equals(hashes[place - 5], hash, "a wrong byte at " + place + " gives " + hash);
		}
	}

	public function testNothingIsBuiltOnADamagedKeyFrame():Void
	{
		var frames = getFrames(getBytes(VP6));
		var vp6 = new VP6Decoder();

		checkDamagedKeyFrames(frames, damageVP6(frames[0]), function(data)
		{
			return vp6.decode(data, 2, data.length - 2);
		}, function()
		{
			return vp6.getPicture().data;
		}, function() vp6 = new VP6Decoder());

		frames = getFrames(getBytes(H263));
		var sorenson = new SorensonDecoder();

		checkDamagedKeyFrames(frames, damageH263(frames[0]), function(data)
		{
			return sorenson.decode(data, 1, data.length - 1);
		}, function()
		{
			// The size belongs to the picture before, too
			var data = sorenson.getPicture().data;
			Assert.equals(data == null ? 0 : 64, sorenson.width);
			Assert.equals(data == null ? 0 : 48, sorenson.height);
			return data;
		}, function() sorenson = new SorensonDecoder());
	}

	public function testAFileWithDamagedKeyFrames():Void
	{
		for (path in [VP6, H263])
		{
			var frames = getFrames(getBytes(path));
			var damaged = path == VP6 ? damageVP6(frames[0]) : damageH263(frames[0]);

			if (path == H263)
			{
				// Nothing in it says that it was a key frame any more, but its tag still does
				var last = frames[0].sub(0, frames[0].length);
				last.set(1, 0xFF);
				damaged.push(last);
			}

			for (i in 0...damaged.length)
			{
				var file = new FLVFile(fileOf([
					damaged[i],
					frames[1],
					frames[0],
					frames[1],
					damaged[i],
					frames[2],
					frames[3],
					frames[15],
					frames[16]
				]));
				var decoder = new FLVDecoder(file);
				Assert.isTrue(decoder.decodeFirst());
				Assert.equals(64, decoder.width);
				Assert.equals(48, decoder.height);

				decoder.reset();
				var shown = [for (j in 0...file.videoTags.length) if (decoder.decode(file.videoTags[j])) j];
				Assert.same([2, 3, 7, 8], shown, path + ", damaged in way " + i + " has pictures " + shown);
			}
		}
	}

	public function testAKeyFrameWithoutItsTransparency():Void
	{
		// The other video, whose brightness changes with each frame, is the transparency
		var pictures = getFrames(getBytes(ALPHA));
		var alphaFrames = getFrames(getBytes(VP6));

		function join(index:Int, hasAlpha:Bool):Bytes
		{
			var picture = pictures[index];
			var length = 5 + ((picture.get(2) << 16) | (picture.get(3) << 8) | picture.get(4));
			var alpha = hasAlpha ? alphaFrames[index].sub(2, alphaFrames[index].length - 2) : Bytes.alloc(0);
			var bytes = Bytes.alloc(length + alpha.length);
			bytes.blit(0, picture, 0, length);
			bytes.blit(length, alpha, 0, alpha.length);
			return bytes;
		}

		// The transparency before stays until the next key frame
		var frames = [
			join(0, true),
			join(1, true),
			join(0, false),
			join(1, true),
			join(2, true),
			join(15, true),
			join(16, true)
		];
		Assert.equals(7, checkFrames(frames, 60, 46));

		var file = new FLVFile(fileOf(frames));
		var decoder = new FLVDecoder(file);
		var alphas:Array<String> = [];

		for (tag in file.videoTags)
		{
			Assert.isTrue(decoder.decode(tag));
			var pixels = getPixels(decoder);
			alphas.push([for (i in 0...decoder.width * decoder.height) pixels.get(i * 4 + 3)].join(","));
		}

		Assert.equals(7, alphas.length);
		Assert.isTrue(alphas[0] != alphas[1]);
		for (i in 2...5) Assert.isTrue(alphas[i] == alphas[1], "the transparency of picture " + i);
		Assert.isTrue(alphas[5] != alphas[1]);
		Assert.isTrue(alphas[6] != alphas[5]);
	}

	public function testCanDecodeTellsFilesByTheirCodecs():Void
	{
		// Sorenson H.263 and VP6, with and without transparency, and MP3 and plain sound without a picture
		for (codec in [2, 4, 5]) Assert.isTrue(FLVFile.canDecode(file([9, 0x10 | codec])), "video codec " + codec);
		for (codec in [0, 2, 3, 14]) Assert.isTrue(FLVFile.canDecode(file([8, codec << 4])), "audio codec " + codec);

		// Screen video and H.264, and ADPCM, Nellymoser and AAC
		for (codec in [1, 3, 6, 7]) Assert.isFalse(FLVFile.canDecode(file([9, 0x10 | codec])), "video codec " + codec);
		for (codec in [1, 4, 6, 10]) Assert.isFalse(FLVFile.canDecode(file([8, codec << 4])), "audio codec " + codec);

		// The first picture counts, after the metadata and whatever the header claims
		Assert.isTrue(FLVFile.canDecode(file([18, 2, 8, 0xA0, 9, 0x14, 9, 0x17])));
		Assert.isFalse(FLVFile.canDecode(file([18, 2, 8, 0xA0, 9, 0x17, 9, 0x14])));

		// A command to the player is no picture
		Assert.isFalse(FLVFile.canDecode(file([9, 0x52])));

		// Every length a file can be cut to
		var bytes = file([18, 2, 9, 0x14]);
		for (length in 0...bytes.length)
		{
			var can = FLVFile.canDecode(bytes.sub(0, length));
			if (length < 13 + 18 + 12) Assert.isFalse(can, "cut to " + length);
		}

		Assert.isTrue(FLVFile.canDecode(bytes));
		Assert.isFalse(FLVFile.canDecode(null));
		Assert.isFalse(FLVFile.canDecode(Bytes.ofString("something else")));
	}

	public function testReadSorensonH263():Void
	{
		var file = new FLVFile(getBytes(H263));
		Assert.isFalse(file.transparent);
		Assert.floatEquals(25, file.frameRate, 0.001);
		Assert.floatEquals(1.2, file.duration, 0.002);
		checkPictures(file, 0, 64, 48, 0);
	}

	public function testReadVP6():Void
	{
		var file = new FLVFile(getBytes(VP6));
		Assert.isFalse(file.transparent);
		Assert.floatEquals(25, file.frameRate, 0.001);
		Assert.floatEquals(1.2, file.duration, 0.002);
		Assert.equals(0, file.audioTags.length);
		// It loses a step of brightness here and there
		checkPictures(file, 0, 64, 48, 2);
	}

	public function testReadTransparentVP6():Void
	{
		var file = new FLVFile(getBytes(ALPHA));
		Assert.isTrue(file.transparent);
		// Cut by the four columns and two rows that the file says are not to be shown
		checkPictures(file, 0, 60, 46, 2);

		var decoder = new FLVDecoder(file);
		Assert.isTrue(decoder.decodeFirst());
		var pixels = getPixels(decoder);

		// The colors are multiplied by the alpha already, so none is above it, as this gray of 130 would be
		Assert.same([128, 128, 128, 128], getPixel(pixels, 60, 40, 8));
		Assert.same([0, 0, 0, 0], getPixel(pixels, 60, 59, 8));
	}

	public function testReadUncompressedSound():Void
	{
		var sound = new FLVSound(new FLVFile(getBytes(H263)));
		var count = Std.int(1.2 * 5512);

		Assert.equals("audio/wav", sound.mimeType);
		Assert.floatEquals(1.2, sound.length, 0.001);
		checkWAV(sound.bytes, 1, 5512, 16, count * 2);

		var wrong = 0;
		for (i in 0...count) if (sound.bytes.getUInt16(44 + i * 2) != i) wrong++;
		Assert.equals(0, wrong, "samples that are not what the file has");
	}

	public function testReadMP3():Void
	{
		var file = new FLVFile(getBytes(ALPHA));
		var sound = new FLVSound(file);
		var data = new BytesBuffer();
		for (tag in file.audioTags) data.addBytes(file.bytes, tag.position + 1, tag.size - 1);

		Assert.equals("audio/mpeg", sound.mimeType);
		Assert.floatEquals(1.2, sound.length, 0.03);
		Assert.equals(0, sound.bytes.compare(data.getBytes()));
	}

	public function testSoundStaysInTime():Void
	{
		// Four samples of 8 bits at 5512 Hz each, and nothing for a second between them
		var first = bytesOf([0x00, 1, 2, 3, 4]);
		var second = bytesOf([0x00, 5, 6, 7, 8]);
		var sound = new FLVSound(new FLVFile(join([
			{type: 8, time: 0, data: first},
			{type: 8, time: 1000, data: second}
		])));

		checkWAV(sound.bytes, 1, 5512, 8, 5512 + 4);
		Assert.equals("01020304", sound.bytes.sub(44, 4).toHex());
		Assert.equals("05060708", sound.bytes.sub(44 + 5512, 4).toHex());

		// Which is 128 in eight bits
		var wrong = 0;
		for (i in 4...5512) if (sound.bytes.get(44 + i) != 128) wrong++;
		Assert.equals(0, wrong, "samples that are not silent");
	}

	public function testNoSound():Void
	{
		var sound = new FLVSound(new FLVFile(getBytes(VP6)));
		Assert.isNull(sound.bytes);
		Assert.equals(0.0, sound.length);
	}

	public function testTimesThatStartAgain():Void
	{
		// As in files that were joined. A file that was cut out of another begins at its own time.
		var frames = getFrames(getBytes(VP6));
		var file = new FLVFile(join([
			{type: 9, time: 5000, data: frames[0]},
			{type: 9, time: 7000, data: frames[1]},
			{type: 9, time: 0, data: frames[15]},
			{type: 9, time: 40, data: frames[16]}
		]));

		Assert.same([0.0, 2000.0, 2000.0, 2040.0], [for (tag in file.videoTags) tag.time]);
	}

	public function testSeek():Void
	{
		for (path in [H263, ALPHA])
		{
			var file = new FLVFile(getBytes(path));
			var tags = file.videoTags;
			var decoder = new FLVDecoder(file);

			for (picture in [20, 3, 29, 15, 14, 0])
			{
				var index = FLVFile.getTagAt(tags, picture * 0.04 + 0.01);
				Assert.equals(picture, index);

				var key = index;
				while (!tags[key].key) key--;
				Assert.equals(picture < 15 ? 0 : 15, key);

				decoder.reset();
				for (i in key...index + 1) Assert.isTrue(decoder.decode(tags[i]));
				Assert.floatEquals(getGray(picture), getPixels(decoder).get(0), path == H263 ? 0 : 2);
			}

			// Nothing to build on
			decoder.reset();
			Assert.isFalse(decoder.decode(tags[1]));
			checkPictures(file, 15, decoder.width, decoder.height, path == H263 ? 0 : 2);
		}
	}

	public function testDamagedFiles():Void
	{
		// Nothing to compare: a file with wrong bytes has to end, with fewer pictures or other ones
		var seed = 1;

		for (path in [H263, ALPHA])
		{
			var good = getBytes(path);

			for (i in 0...12)
			{
				var bytes = good.sub(0, i % 3 == 0 ? good.length * (i + 1) >> 4 : good.length);

				for (j in 0...i)
				{
					seed = (seed * 1103 + 12345) & 0xFFFFF;
					bytes.set(13 + seed % (bytes.length - 13), seed >> 8);
				}

				var file = new FLVFile(bytes);
				var decoder = new FLVDecoder(file);
				var count = 0;

				for (tag in file.videoTags)
				{
					if (!decoder.decode(tag)) continue;
					getPixels(decoder);
					count++;
				}

				new FLVSound(file);
				Assert.isTrue(count <= 40, count + " pictures from a damaged file");
			}
		}

		var cut = new FLVFile(getBytes(H263).sub(0, 20));
		Assert.equals(0, cut.videoTags.length + cut.audioTags.length);
		Assert.isFalse(new FLVDecoder(cut).decodeFirst());
	}

	private static function checkDamagedKeyFrames(frames:Array<Bytes>, damaged:Array<Bytes>, decode:Bytes->Bool, getPicture:Void->Bytes,
			start:Void->Void):Void
	{
		var good:Array<Bytes> = [];

		for (i in [0, 1, 15, 16])
		{
			Assert.isTrue(decode(frames[i]));
			good.push(getPicture().sub(0, getPicture().length));
		}

		for (i in 0...damaged.length)
		{
			var name = ", damaged in way " + i;
			start();

			// The first one of a video, and a good frame that builds on it
			Assert.isFalse(decode(damaged[i]), "the first key frame" + name);
			Assert.isNull(getPicture(), "a picture of the first key frame" + name);
			Assert.isFalse(decode(frames[1]), "a frame after the first key frame" + name);
			Assert.isNull(getPicture(), "a picture after the first key frame" + name);

			Assert.isTrue(decode(frames[0]));
			Assert.equals(0, getPicture().compare(good[0]));
			Assert.isTrue(decode(frames[1]));
			Assert.equals(0, getPicture().compare(good[1]));

			// A later one, with the same size or another one, leaves the picture before it
			Assert.isFalse(decode(damaged[i]), "a later key frame" + name);
			Assert.equals(0, getPicture().compare(good[1]), "the picture before a later key frame" + name);
			Assert.isFalse(decode(frames[2]), "a frame after a later key frame" + name);
			Assert.equals(0, getPicture().compare(good[1]), "the picture two before a later key frame" + name);

			Assert.isTrue(decode(frames[15]));
			Assert.equals(0, getPicture().compare(good[2]));
			Assert.isTrue(decode(frames[16]));
			Assert.equals(0, getPicture().compare(good[3]));
		}
	}

	/**
		Compares what `VideoDecoder` makes of the frames alone with what `FLVDecoder` makes of a file with them, and returns
		how many have a picture
	**/
	private static function checkFrames(frames:Array<Bytes>, width:Int, height:Int):Int
	{
		var file = new FLVFile(fileOf(frames));
		var expected = new FLVDecoder(file);
		var decoder = new VideoDecoder(frames[0].get(0) & 15, width, height);
		var decoded = 0;
		var wrong:Array<String> = [];
		Assert.equals(frames.length, file.videoTags.length);

		for (i in 0...file.videoTags.length)
		{
			var tag = file.videoTags[i];
			var frame = takeOut(file.bytes.sub(tag.position, tag.size));

			// Somewhere in other bytes, as in a SWF
			var bytes = Bytes.alloc(frame.length + 12);
			bytes.fill(0, bytes.length, 0xA5);
			bytes.blit(7, frame, 0, frame.length);

			var has = expected.decode(tag);
			if (decoder.decode(bytes, 7, frame.length) != has) wrong.push("frame " + i + " was " + (has ? "refused" : "taken"));
			if (has) decoded++;

			if (decoder.width != expected.width || decoder.height != expected.height)
			{
				wrong.push("picture " + i + " is " + decoder.width + " by " + decoder.height);
				continue;
			}

			if (decoded == 0) continue;
			if (decoder.width != width || decoder.height != height) wrong.push("picture " + i + " has another size");

			var pixels = Bytes.alloc(width * height * 4);
			var expectedPixels = Bytes.alloc(width * height * 4);
			decoder.writeRGBA(pixels);
			expected.writeRGBA(expectedPixels);
			if (pixels.compare(expectedPixels) != 0) wrong.push("picture " + i + " is another one as RGBA");
			decoder.writeBGRA(pixels);
			expected.writeBGRA(expectedPixels);
			if (pixels.compare(expectedPixels) != 0) wrong.push("picture " + i + " is another one as BGRA");
		}

		Assert.equals(0, wrong.length, wrong.join("; "));
		return decoded;
	}

	/**
		Checks each picture from a key frame on, whose gray is allowed to be off by `most`
	**/
	private static function checkPictures(file:FLVFile, first:Int, width:Int, height:Int, most:Int):Void
	{
		var decoder = new FLVDecoder(file);
		var wrong:Array<String> = [];
		Assert.equals(30, file.videoTags.length);

		for (i in first...file.videoTags.length)
		{
			var tag = file.videoTags[i];
			if (tag.time != i * 40) wrong.push("picture " + i + " is at " + tag.time);
			if (tag.key != (i % 15 == 0)) wrong.push("picture " + i + " is a key frame: " + tag.key);

			if (!decoder.decode(tag))
			{
				wrong.push("picture " + i + " was refused");
				continue;
			}

			if (decoder.width != width || decoder.height != height) wrong.push("picture " + i + " is " + decoder.width + " by " + decoder.height);

			var pixels = getPixels(decoder);
			var gray = pixels.get(0);
			var red = getPixel(pixels, width, 24, 8);
			var blue = getPixel(pixels, width, 8, 24);
			if (Math.abs(gray - getGray(i)) > most) wrong.push("picture " + i + " is " + gray);
			if (red[0] < 250 || red[1] > 5 || red[2] > 5 || red[3] != 255) wrong.push("red is " + red);
			if (blue[0] > 5 || blue[1] > 5 || blue[2] < 250 || blue[3] != 255) wrong.push("blue is " + blue);
		}

		Assert.equals(0, wrong.length, wrong.join("; "));
	}

	private static function checkWAV(bytes:Bytes, channels:Int, rate:Int, bits:Int, size:Int):Void
	{
		Assert.equals(44 + size, bytes.length);
		Assert.equals("RIFF", bytes.getString(0, 4));
		Assert.equals(36 + size, bytes.getInt32(4));
		Assert.equals("WAVEfmt ", bytes.getString(8, 8));
		Assert.equals(16, bytes.getInt32(16));
		Assert.equals(1, bytes.getUInt16(20));
		Assert.equals(channels, bytes.getUInt16(22));
		Assert.equals(rate, bytes.getInt32(24));
		Assert.equals(rate * channels * bits >> 3, bytes.getInt32(28));
		Assert.equals(channels * bits >> 3, bytes.getUInt16(32));
		Assert.equals(bits, bytes.getUInt16(34));
		Assert.equals("data", bytes.getString(36, 4));
		Assert.equals(size, bytes.getInt32(40));
	}

	private static function getBytes(path:String):Bytes
	{
		var bytes:Bytes = Assets.getBytes(path);
		return bytes;
	}

	// The gray of a picture of the files, whose brightness is 40 and goes up by 5
	private static function getGray(picture:Int):Int
	{
		return ((24 + 5 * picture) * 298) >> 8;
	}

	private static function getPixel(pixels:Bytes, width:Int, x:Int, y:Int):Array<Int>
	{
		return [for (i in 0...4) pixels.get((y * width + x) * 4 + i)];
	}

	private static function getPixels(decoder:FLVDecoder):Bytes
	{
		var pixels = Bytes.alloc(decoder.width * decoder.height * 4);
		decoder.writeRGBA(pixels);
		return pixels;
	}

	private static function getVideoPixels(decoder:VideoDecoder):Bytes
	{
		var pixels = Bytes.alloc(decoder.width * decoder.height * 4);
		decoder.writeRGBA(pixels);
		return pixels;
	}

	/**
		A frame as a SWF has it, without the bytes that only an FLV tag has before it
	**/
	private static function takeOut(frame:Bytes):Bytes
	{
		var start = (frame.get(0) & 15) == FLVFile.VIDEO_SORENSON ? 1 : 2;
		return frame.sub(start, frame.length - start);
	}

	/**
		How many pictures come out of a file, and the MD5 of all their pixels
	**/
	private static function hashPictures(bytes:Bytes):String
	{
		var file = new FLVFile(bytes);
		var decoder = new FLVDecoder(file);
		var all = new BytesBuffer();
		var decoded = 0;

		for (tag in file.videoTags)
		{
			if (!decoder.decode(tag)) continue;
			var pixels = getPixels(decoder);
			all.addBytes(pixels, 0, pixels.length);
			decoded++;
		}

		return decoded + " " + Md5.make(all.getBytes()).toHex();
	}

	/**
		What is in the video tags of a file, with the byte for the codec
	**/
	private static function getFrames(bytes:Bytes):Array<Bytes>
	{
		var file = new FLVFile(bytes);
		return [for (tag in file.videoTags) file.bytes.sub(tag.position, tag.size)];
	}

	/**
	/**
		Copies of a key frame that no decoder takes, but that say it is one, and a size
	**/
	private static function damageVP6(frame:Bytes):Array<Bytes>
	{
		// Its second part, of which it had none, starts behind its end
		var place = Bytes.alloc(frame.length + 2);
		place.blit(0, frame, 0, 4);
		place.set(2, frame.get(2) | 1);
		place.set(4, 0xFF);
		place.set(5, 0xFF);
		place.blit(6, frame, 4, frame.length - 4);

		var placeAndSize = place.sub(0, place.length);
		placeAndSize.set(6, 2);
		placeAndSize.set(7, 6);

		// Far too little for so many macroblocks
		var size = frame.sub(0, frame.length);
		size.set(4, 40);
		size.set(5, 40);

		return [place, placeAndSize, size, frame.sub(0, 3)];
	}

	private static function damageAlpha(frame:Bytes):Array<Bytes>
	{
		// A size larger than the frame, and a frame that ends within its colors
		var size = frame.sub(0, frame.length);
		size.set(2, 0xFF);

		// Only the first bytes of its colors
		var short = frame.sub(0, 5 + 3);
		short.set(2, 0);
		short.set(3, 0);
		short.set(4, 3);

		return [size, frame.sub(0, 40), short];
	}

	private static function damageH263(frame:Bytes):Array<Bytes>
	{
		var short = frame.sub(0, 24);

		// 80 in place of 64 wide
		var shortAndSize = short.sub(0, short.length);
		shortAndSize.set(6, 80 >> 1);
		var size = frame.sub(0, frame.length);
		size.set(6, 80 >> 1);

		return [short, shortAndSize, size];
	}

	/**
		A Sorenson H.263 key frame of flat blocks, 8 pixels wide and high. Each macroblock has its blue and red difference and
		the brightness of its four blocks, from 1 to 254, which the format keeps as they are.
	**/
	private static function createH263(width:Int, height:Int, macroblocks:Array<Array<Int>>):Bytes
	{
		var bits = new StringBuf();

		function write(value:Int, count:Int):Void
		{
			for (i in 0...count) bits.add((value >> (count - 1 - i)) & 1);
		}

		// The start code, the version, the time, a size of 8 bits each, a key frame without deblocking, and its quantizer
		write(1, 17);
		write(0, 5 + 8 + 3);
		write(width, 8);
		write(height, 8);
		write(0, 2 + 1);
		write(4, 5);
		write(0, 1);

		for (block in macroblocks)
		{
			// All blocks have only their mean value
			write(1, 1);
			write(3, 4);

			for (i in [2, 3, 4, 5, 0, 1])
			{
				write(block[i] == 128 ? 255 : block[i], 8);
			}
		}

		while (bits.length % 8 != 0) write(0, 1);

		var text = bits.toString();
		var bytes = Bytes.alloc(1 + (text.length >> 3));
		// A key frame, and the number of the codec
		bytes.set(0, 0x12);

		for (i in 0...text.length >> 3)
		{
			var value = 0;
			for (j in 0...8) value = (value << 1) | (text.charAt(i * 8 + j) == "1" ? 1 : 0);
			bytes.set(i + 1, value);
		}

		return bytes;
	}

	private static function bytesOf(values:Array<Int>):Bytes
	{
		var bytes = Bytes.alloc(values.length);
		for (i in 0...values.length) bytes.set(i, values[i]);
		return bytes;
	}

	/**
		An FLV file with one picture each 40 milliseconds
	**/
	private static function fileOf(frames:Array<Bytes>):Bytes
	{
		return join([for (i in 0...frames.length) {type: 9, time: i * 40, data: frames[i]}]);
	}

	/**
		An FLV file of tags with only their first byte and a few zeros, from pairs of a tag's type and that byte
	**/
	private static function file(tags:Array<Int>):Bytes
	{
		return join([for (i in 0...tags.length >> 1) {type: tags[i * 2], time: 0, data: bytesOf([tags[i * 2 + 1], 0, 0])}]);
	}

	private static function join(tags:Array<{type:Int, time:Int, data:Bytes}>):Bytes
	{
		var buffer = new BytesBuffer();
		for (value in [0x46, 0x4C, 0x56, 1, 5, 0, 0, 0, 9, 0, 0, 0, 0]) buffer.addByte(value);

		for (tag in tags)
		{
			var size = tag.data.length;
			buffer.addByte(tag.type);
			buffer.addByte(size >> 16);
			buffer.addByte((size >> 8) & 0xFF);
			buffer.addByte(size & 0xFF);
			buffer.addByte((tag.time >> 16) & 0xFF);
			buffer.addByte((tag.time >> 8) & 0xFF);
			buffer.addByte(tag.time & 0xFF);
			for (i in 0...4) buffer.addByte(0);
			buffer.addBytes(tag.data, 0, size);
			buffer.addByte(0);
			buffer.addByte(((size + 11) >> 16) & 0xFF);
			buffer.addByte(((size + 11) >> 8) & 0xFF);
			buffer.addByte((size + 11) & 0xFF);
		}

		return buffer.getBytes();
	}
}
