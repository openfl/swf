import openfl.display.Sprite;
import utest.Runner;
import utest.ui.Report;

class TestMain extends Sprite
{
	public function new()
	{
		super();

		var runner = new Runner();
		#if !flash
		runner.addCase(new tests.AnimateBitmapSymbolTest());
		#end
		runner.addCase(new tests.AnimateGeneratedClassTest());
		runner.addCase(new tests.AnimateLibraryLoadTest());
		runner.addCase(new tests.AnimateLibraryTest());
		runner.addCase(new tests.AnimateShapeSymbolTest());
		runner.addCase(new tests.AnimateTimelineTest());
		runner.addCase(new tests.ByteCodeTest());
		runner.addCase(new tests.Crc32Test());
		runner.addCase(new tests.FLVVideoTest());
		runner.addCase(new tests.MorphShapeTest());
		#if !flash
		runner.addCase(new tests.DynamicTextFontTest());
		#end
		runner.addCase(new tests.ScalingGridTest());
		runner.addCase(new tests.ShapeExportTest());
		runner.addCase(new tests.ShapesTest());
		runner.addCase(new tests.SWFDataTest());
		#if !flash
		runner.addCase(new tests.SWFLiteExporterTest());
		#end
		runner.addCase(new tests.SWFShapeWithStyleTest());
		runner.addCase(new tests.SWFTimelineContainerTest());
		runner.addCase(new tests.StaticTextTest());
		runner.addCase(new tests.TagDefineBitsTest());
		runner.addCase(new tests.TagDefineFont2Test());
		runner.addCase(new tests.TagDefineFontInfoTest());
		runner.addCase(new tests.TagDefineSpriteTest());
		runner.addCase(new tests.TagEnableTelemetryTest());
		runner.addCase(new tests.TimelineTest());

		Report.create(runner);

		runner.run();
	}
}
