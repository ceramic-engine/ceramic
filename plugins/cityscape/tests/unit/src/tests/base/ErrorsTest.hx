package tests.base;

import cityscape.base.common.Errors;
import cityscape.base.common.Promise.CancellationError;
import testing.TestCase;

/**
 * `Errors`' default handler (Cityscape tests, not ported): it reports the
 * error with `haxe.Log.trace(message, null)`. Ceramic's Unity trace read
 * the file name of the missing position and threw, so an unexpected error
 * caught by the editor (a cursor state computer) escaped as a
 * NullReferenceException instead of being reported.
 */
class ErrorsTest extends TestCase {

    function testDefaultHandlerReportsWithoutThrowing() {
        final previous = Errors.unexpectedErrorHandler;
        // The default handler, whatever a previous test left
        Errors.unexpectedErrorHandler = @:privateAccess Errors.defaultHandler;
        var threw = false;
        try {
            Errors.onUnexpectedError('ErrorsTest: an expected report, not a failure');
            haxe.Log.trace('ErrorsTest: a trace without position', null);
        }
        catch (e:Dynamic) {
            threw = true;
        }
        Errors.unexpectedErrorHandler = previous;
        assertFalse(threw);
    }

    /**
     * Like Monaco's `onUnexpectedError`, a cancelled operation is not
     * reported: closing the editor cancels its pending requests, which
     * printed "Unexpected error: Canceled".
     */
    function testCancellationIsNotReported() {
        final previous = Errors.unexpectedErrorHandler;
        final reported:Array<Dynamic> = [];
        Errors.unexpectedErrorHandler = e -> reported.push(e);
        Errors.onUnexpectedError(new CancellationError());
        Errors.onUnexpectedExternalError(new CancellationError());
        Errors.onUnexpectedError('ErrorsTest: reported');
        Errors.unexpectedErrorHandler = previous;
        assertEquals(1, reported.length);
        assertEquals('ErrorsTest: reported', reported[0]);
    }

}
