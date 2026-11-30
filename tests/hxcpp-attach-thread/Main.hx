import cpp.vm.Gc;

/**
 * A native thread (not created by haxe) attaches itself to the garbage
 * collector for the time of a callback, with hx::SetTopOfStack(&local, true)
 * and hx::SetTopOfStack(0, true), the way an audio callback does. Inside the
 * callback it allocates small arrays and checks what it wrote in them.
 * Meanwhile the main thread allocates strings and keeps some of them alive.
 */
@:cppFileCode('
#include <pthread.h>
#include <unistd.h>
#include <atomic>

static std::atomic<int> gStop(0);

static void *nativeThread(void *) {
    while (!gStop.load()) {
        int top = 99;
        hx::SetTopOfStack(&top, true);
        ::Main_obj::callback();
        hx::SetTopOfStack((int *)0, true);
        usleep(200);
    }
    return 0;
}

static void startNativeThread() {
    pthread_t thread;
    pthread_create(&thread, 0, nativeThread, 0);
}
')
class Main {

    static var kept:Array<Array<Int>> = [];

    static var keptItems:Array<Dynamic> = [for (i in 0...256) null];

    static var calls:Int = 0;

    static var bad:Int = 0;

    @:keep public static function callback():Void {
        calls++;
        var made:Array<Array<Int>> = [];
        for (i in 0...8) {
            final a:Array<Int> = [calls, i, calls + i, 0x5a5a5a5a];
            made.push(a);
        }
        // Like a wait for a lock held by the main thread: a GC free zone
        // in the middle of the callback, during which a collection may run
        #if !no_freezone
        if (calls % 3 == 0) {
            Gc.enterGCFreeZone();
            var wait = 0;
            for (i in 0...20000) wait += i;
            Gc.exitGCFreeZone();
        }
        #end
        // Objects created through reflection, like a worklet
        final made2:Array<Dynamic> = [];
        for (i in 0...4) {
            #if no_reflect
            made2.push(new Item(calls, i));
            #else
            made2.push(Type.createInstance(Item, [calls, i]));
            #end
        }
        // Give the other thread time to allocate
        var spin = 0;
        for (i in 0...2000) spin += i;
        for (i in 0...4) {
            final item:Item = made2[i];
            if (item == null || item.a != calls || item.b != i || item.list.length != 3 || item.list[2] != calls + i) bad++;
        }
        keptItems[calls & 255] = made2[calls & 3];
        for (i in 0...8) {
            final a = made[i];
            if (a.length != 4 || a[0] != calls || a[1] != i || a[2] != calls + i || a[3] != 0x5a5a5a5a) {
                bad++;
            }
        }
        // Some of them stay alive, referenced from an old object
        kept[calls & 255] = made[calls & 7];
    }

    static function main() {
        for (i in 0...256) kept.push(null);
        final seconds = Sys.args().length > 0 ? Std.parseFloat(Sys.args()[0]) : 60.0;
        untyped __cpp__('startNativeThread()');
        final start = haxe.Timer.stamp();
        var live:Array<String> = [for (i in 0...4096) ''];
        var n = 0;
        var lastReport = start;
        while (haxe.Timer.stamp() - start < seconds) {
            for (i in 0...2000) {
                n++;
                final s = 'value=' + n + ' ' + (n * 7) + ' some text that makes the string longer ' + i;
                live[n & 4095] = s;
            }
            #if !no_forced
            if (n % 200000 == 0) Gc.run((n % 1000000) == 0);
            #end
            if (haxe.Timer.stamp() - lastReport > 5) {
                lastReport = haxe.Timer.stamp();
                Sys.println('calls=' + calls + ' bad=' + bad + ' strings=' + n);
                if (bad > 0) break;
            }
        }
        untyped __cpp__('gStop.store(1)');
        Sys.sleep(0.1);
        Sys.println('RESULT calls=' + calls + ' bad=' + bad + ' strings=' + n);
        Sys.exit(bad > 0 ? 1 : 0);
    }

}

@:keep class Item {
    public var a:Int;
    public var b:Int;
    public var list:Array<Int>;
    public function new(a:Int, b:Int) {
        this.a = a;
        this.b = b;
        this.list = [a, b, a + b];
    }
}
