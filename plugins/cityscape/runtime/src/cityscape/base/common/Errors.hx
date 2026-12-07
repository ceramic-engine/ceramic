// Ported from vscode src/vs/base/common/errors.ts
// Original code Copyright (c) Microsoft Corporation, licensed under MIT.
// Modified: translated from TypeScript to Haxe for Ceramic. See NOTICE.md.
package cityscape.base.common;

import cityscape.base.common.Promise.CancellationError;

/**
 * Module functions of errors.ts. Only what the ported code needs so far.
 *
 * Monaco's `errorHandler` is a global with a settable handler; here the
 * handler is a static function that can be replaced (an application wide
 * setting, not editor state).
 */
class Errors {

    /**
     * Called with the errors that are caught and reported instead of being
     * thrown (errors in event listeners, in cursor state computers...).
     * The default prints the error with its stack.
     */
    public static var unexpectedErrorHandler:(e:Dynamic) -> Void = defaultHandler;

    static function defaultHandler(e:Dynamic):Void {
        // The stack of the error itself. `CallStack.exceptionStack()` would
        // give the stack of the last exception caught anywhere, which is
        // often another one (tokentree walks with exceptions).
        final stack = Std.isOfType(e, haxe.Exception) ? haxe.CallStack.toString((e:haxe.Exception).stack) : '';
        haxe.Log.trace('Unexpected error: ' + Std.string(e) + stack, null);
    }

    /**
     * Reports an error. Like Monaco, the error of a cancelled operation is
     * ignored: cancelling is expected (a request dropped when the editor
     * closes, a newer request replacing an older one).
     */
    public static function onUnexpectedError(e:Dynamic):Void {
        if (CancellationError.isCancellationError(e)) return;
        unexpectedErrorHandler(e);
    }

    /**
     * An error of code outside the editor (a language feature provider).
     * Monaco's handler treats it like `onUnexpectedError`.
     */
    public static function onUnexpectedExternalError(e:Dynamic):Void {
        if (CancellationError.isCancellationError(e)) return;
        unexpectedErrorHandler(e);
    }

}

/**
 * Monaco's `BugIndicatingError`: thrown when an internal invariant does not
 * hold (for example reading a disposed model).
 */
class BugIndicatingError extends haxe.Exception {

    public function new(?message:String) {
        super(message != null ? message : 'An unexpected bug occurred.');
    }

}
