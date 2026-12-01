// New tests for the Haxe port of gpui-kit (no gpui-kit origin): the kit additions without upstream
// equivalent (KIT-nnn in docs/DEVIATIONS.md). See NOTICE.md.
package tests.kit;

import glaze.Bounds;
import glaze.MouseButton;
import glaze.Point;
import glaze.kit.audio.Knob;
import glaze.kit.audio.LevelMeter;
import glaze.kit.audio.TimeRuler;
import glaze.kit.audio.Waveform;
import glaze.kit.theme.Theme;
import testing.VisualTestContext;

import glaze.Prelude.*;

/**
 * The components for sound added to the kit without upstream equivalent:
 * the waveform (KIT-069), the time ruler (KIT-070), the level meter
 * (KIT-071) and the knob (KIT-072).
 */
class KitAudioAdditionsTest extends KitAdditionsTestCase {

/// Waveform

    function testAWaveformAsksForOneSliceForEachColumn() {
        final asked:Array<String> = [];
        final red = hsla(0., 1., 0.5, 1.);
        final cx = open((_, _) -> div().p(px(20.)).child(div().w(px(100.)).h(px(40.))
            .child(Waveform.component('wave').range(0.25, 0.75).color(red).peaks((columns, start, end) -> {
                asked.push('$columns $start $end');
                return [for (i in 0...columns * 2) i % 2 == 0 ? -0.5 : 0.5];
            }))));
        assertEquals('100 0.25 0.75', asked[asked.length - 1]);
        // Each column: one pixel wide, half the height, around the middle
        final columns = quadsFilled(cx, red);
        assertEquals(100, columns.length);
        assertTrue(near(columns[0].bounds, new Bounds(new Point(20., 30.), new glaze.Size(1., 20.))), '${columns[0].bounds}');
        assertTrue(near(columns[99].bounds, new Bounds(new Point(119., 30.), new glaze.Size(1., 20.))), '${columns[99].bounds}');
    }

    function testAWaveformOfBarsLeavesAGapAndTintsWhatWasPlayed() {
        final red = hsla(0., 1., 0.5, 1.);
        final blue = hsla(0.6, 1., 0.5, 1.);
        final cx = open((_, _) -> div().p(px(20.)).child(div().w(px(90.)).h(px(40.))
            .child(Waveform.component('wave').bar(2.).gap(1.).played(0.5).color(red).colorPlayed(blue)
                .peaks((columns, _, _) -> [for (i in 0...columns * 2) i % 2 == 0 ? -1. : 1.]))));
        // 90 pixels: 30 bars of 2 with a gap of 1
        assertEquals(30, Waveform.columnsIn(90., 2., 1.));
        assertEquals(15, quadsFilled(cx, blue).length);
        assertEquals(15, quadsFilled(cx, red).length);
        assertTrue(near(quadsFilled(cx, red)[0].bounds, new Bounds(new Point(20. + 15 * 3, 20.), new glaze.Size(2., 40.))), '${quadsFilled(cx, red)[0].bounds}');
    }

    function testASilentSliceOfAWaveformStillShowsALine() {
        final silent = Waveform.column(0., 0., 40., 1.);
        assertEquals(1., silent.height);
        assertEquals(19.5, silent.top);
        final loud = Waveform.column(-3., 3., 40., 1.);
        assertEquals(40., loud.height);
        assertEquals(0., loud.top);
        // Only what is above the middle
        final above = Waveform.column(0.5, 1., 40., 1.);
        assertEquals(0., above.top);
        assertEquals(10., above.height);
        assertEquals(0, Waveform.columnsIn(0., 1., 0.));
    }

/// Time ruler

    function testARulerOfSecondsNamesRoundTimes() {
        // 100 pixels a second, names at least 64 pixels apart: one each second, cut in five
        final ticks = TimeRuler.ticks(0., 300., 100., 0., 4, 64.);
        final named = [for (tick in ticks) if (tick.major) tick.label + '@' + tick.x];
        assertEquals('0@0,1@100,2@200,3@300', named.join(','));
        assertEquals(16, ticks.length);
        assertEquals(20., ticks[1].x);
        assertFalse(ticks[1].major);
        // Zoomed in: tenths
        assertEquals(0.1, TimeRuler.secondsStep(1000., 64.));
        assertEquals('1.2@0,1.3@100', [for (tick in TimeRuler.ticks(1.2, 150., 1000., 0., 4, 64.)) if (tick.major) tick.label + '@' + Math.round(tick.x)].join(','));
        // Zoomed out: minutes
        assertEquals(20., TimeRuler.secondsStep(4., 64.));
        assertEquals('0,20,40,1:00,1:20', [for (tick in TimeRuler.ticks(0., 330., 4., 0., 4, 64.)) if (tick.major) tick.label].join(','));
    }

    function testARulerWithATempoCountsBars() {
        // 120 beats per minute, 4 beats a bar: a bar is 2 seconds, 200 pixels
        final ticks = TimeRuler.ticks(0., 500., 100., 120., 4, 64.);
        assertEquals('1@0,2@200,3@400', [for (tick in ticks) if (tick.major) tick.label + '@' + tick.x].join(','));
        // The beats between the bars
        assertEquals('50,100,150,250,300,350,450,500', [for (tick in ticks) if (!tick.major) Std.string(tick.x)].join(','));
        // Zoomed out, a name every few bars and a small mark at each bar
        final far = TimeRuler.ticks(0., 400., 10., 120., 4, 64.);
        assertEquals('1,5,9,13,17,21', [for (tick in far) if (tick.major) tick.label].join(','));
        assertTrue([for (tick in far) if (!tick.major) tick].length > 10);
        // Three beats a bar
        assertEquals('1@0,2@150,3@300', [for (tick in TimeRuler.ticks(0., 300., 100., 120., 3, 64.)) if (tick.major) tick.label + '@' + tick.x].join(','));
    }

    function testAPressOnARulerTellsTheTimeUnderThePointer() {
        final sought:Array<Float> = [];
        final cx = open((_, _) -> div().p(px(20.)).child(div().w(px(300.))
            .child(probe('ruler', TimeRuler.component('ruler').start(2.).scale(100.).onSeek((seconds, _, _) -> sought.push(seconds))))));
        assertEquals(20., (boundsOf(cx, 'ruler').size.height : Float));
        cx.simulateMouseDown(new Point(70., 30.), MouseButton.Left);
        draw(cx);
        cx.simulateMouseMove(new Point(170., 30.), MouseButton.Left);
        draw(cx);
        cx.simulateMouseUp(new Point(170., 30.), MouseButton.Left);
        draw(cx);
        cx.simulateMouseMove(new Point(270., 30.));
        draw(cx);
        assertEquals('[2.5,3.5]', Std.string(sought));
    }

/// Level meter

    function testAMeterFillsByDecibels() {
        assertEquals(0., LevelMeter.share(0., -48., false));
        assertEquals(1., LevelMeter.share(1., -48., false));
        assertEquals(1., LevelMeter.share(2., -48., false));
        // 24 dB under full scale is the middle of a meter that starts at -48
        assertTrue(Math.abs(LevelMeter.share(Math.pow(10, -24 / 20), -48., false) - 0.5) < 1e-9);
        assertEquals(0., LevelMeter.share(0.001, -48., false));
        assertEquals(0.25, LevelMeter.share(0.25, -48., true));
        assertTrue(Math.abs(LevelMeter.hotShare(-48., false) - 0.8746) < 0.001);
    }

    function testAMeterShowsTheLevelThePeakAndTheClipLight() {
        var level = 0.;
        var peak = -1.;
        var clipped = false;
        var clicks = 0;
        final green = hsla(0.33, 1., 0.4, 1.);
        final amber = hsla(0.1, 1., 0.5, 1.);
        final red = hsla(0., 1., 0.5, 1.);
        final cx = open((_, _) -> div().p(px(20.)).child(div().h(px(104.)).flex()
            .child(probe('meter', LevelMeter.component('meter').level(level).peak(peak).clipped(clipped).linear(true)
                .color(green).colorHot(amber).colorClip(red).onClipClick((_, _) -> clicks++)))));
        // 6 pixels wide; the light (4) and a gap (2) above a bar of 98
        assertTrue(near(boundsOf(cx, 'meter'), new Bounds(new Point(20., 20.), new glaze.Size(6., 104.))), '${boundsOf(cx, 'meter')}');
        assertEquals(0, quadsFilled(cx, red).length);
        assertEquals(0, quadsFilled(cx, amber).length);

        level = 0.25;
        peak = 0.4;
        rerender(cx);
        // The level from the bottom, and the line of the peak
        assertEquals(1, quadsFilled(cx, green, new Bounds(new Point(20., 124. - 24.5), new glaze.Size(6., 24.5))).length);
        assertEquals(1, quadsFilled(cx, green, new Bounds(new Point(20., 124. - 39.2 - 1.), new glaze.Size(6., 1.))).length);

        level = 1.5;
        peak = 1.5;
        clipped = true;
        rerender(cx);
        // Over half of full scale the bar is hot, and the light is on
        assertEquals(1, quadsFilled(cx, amber, new Bounds(new Point(20., 26.), new glaze.Size(6., 49.))).length);
        assertEquals(1, quadsFilled(cx, red, new Bounds(new Point(20., 20.), new glaze.Size(6., 4.))).length);
        cx.simulateClick(new Point(23., 22.));
        draw(cx);
        assertEquals(1, clicks);
    }

    function testAMeterCanLieDown() {
        final green = hsla(0.33, 1., 0.4, 1.);
        final cx = open((_, _) -> div().p(px(20.)).child(div().w(px(106.)).flex().flexCol()
            .child(probe('meter', LevelMeter.component('meter').horizontal(true).level(0.5).linear(true).color(green)))));
        assertTrue(near(boundsOf(cx, 'meter'), new Bounds(new Point(20., 20.), new glaze.Size(106., 6.))), '${boundsOf(cx, 'meter')}');
        assertEquals(1, quadsFilled(cx, green, new Bounds(new Point(20., 20.), new glaze.Size(50., 6.))).length);
    }

/// Knob

    function knobWindow(value:Float, changes:Array<Float>, releases:Array<Float>, ?configure:Knob->Knob):VisualTestContext {
        return open((_, _) -> {
            var knob = Knob.component('knob').range(0., 100.).value(value)
                .onChange((next, _, _) -> changes.push(next))
                .onRelease((next, _, _) -> releases.push(next));
            if (configure != null) knob = configure(knob);
            return div().p(px(20.)).child(probe('knob', knob));
        });
    }

    function testAKnobHasTheSizeOfItsSize() {
        final cx = knobWindow(0., [], []);
        assertTrue(near(boundsOf(cx, 'knob'), new Bounds(new Point(20., 20.), new glaze.Size(32., 32.))), '${boundsOf(cx, 'knob')}');
        assertEquals(135., Knob.angleOf(0.));
        assertEquals(270., Knob.angleOf(0.5));
        assertEquals(405., Knob.angleOf(1.));
        assertEquals(0.25, Knob.shareOf(25., 0., 100.));
        assertEquals(0., Knob.shareOf(5., 3., 3.));
    }

    function testAKnobIsTurnedByDraggingUpAndDown() {
        final changes:Array<Float> = [];
        final releases:Array<Float> = [];
        final cx = knobWindow(50., changes, releases, knob -> knob.step(1.));
        cx.simulateMouseDown(new Point(36., 36.), MouseButton.Left);
        draw(cx);
        // A press alone changes nothing
        assertEquals('[]', Std.string(changes));
        // 150 pixels are the whole range: 15 up is 10 more (the first move only starts the drag)
        cx.simulateMouseMove(new Point(36., 33.), MouseButton.Left);
        draw(cx);
        cx.simulateMouseMove(new Point(36., 21.), MouseButton.Left);
        draw(cx);
        assertEquals(60., changes[changes.length - 1]);
        cx.simulateMouseMove(new Point(36., 66.), MouseButton.Left);
        draw(cx);
        assertEquals(30., changes[changes.length - 1]);
        // It stops at the ends of its range
        cx.simulateMouseMove(new Point(36., 400.), MouseButton.Left);
        draw(cx);
        assertEquals(0., changes[changes.length - 1]);
        cx.simulateMouseUp(new Point(36., 400.), MouseButton.Left);
        draw(cx);
        assertEquals('[0]', Std.string(releases));
    }

    function testAKnobSettlesOnItsStepAndInItsRange() {
        assertEquals(0.3, Knob.settled(0.31, 0., 1., 0.1));
        assertEquals(1., Knob.settled(4., 0., 1., 0.1));
        assertEquals(-1., Knob.settled(-4., -1., 1., 0.));
        assertEquals(0.123, Knob.settled(0.123, 0., 1., 0.));
        assertEquals(25., Knob.settled(24., 5., 100., 10.));
    }

    function testADisabledKnobDoesNotTurn() {
        final changes:Array<Float> = [];
        final cx = knobWindow(50., changes, [], knob -> knob.disabled(true));
        cx.simulateMouseDown(new Point(36., 36.), MouseButton.Left);
        draw(cx);
        cx.simulateMouseMove(new Point(36., 10.), MouseButton.Left);
        draw(cx);
        cx.simulateMouseUp(new Point(36., 10.), MouseButton.Left);
        draw(cx);
        assertEquals('[]', Std.string(changes));
    }

}
