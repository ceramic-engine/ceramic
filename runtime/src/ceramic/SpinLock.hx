package ceramic;

#if sys

#if !(cpp && !reflaxe)
import haxe.atomic.AtomicBool;
#end

/**
 * Lightweight spin lock implementation for low-contention thread synchronization.
 * 
 * SpinLock provides a busy-wait synchronization primitive that's more efficient
 * than traditional mutexes in scenarios with very low lock contention and short
 * critical sections. Unlike a mutex which puts threads to sleep, a spin lock
 * keeps the thread active while waiting, continuously checking if the lock
 * becomes available.
 * 
 * Key characteristics:
 * - Zero allocation cost (implemented as an abstract over AtomicBool)
 * - Same API as sys.thread.Mutex for easy drop-in replacement
 * - Best for protecting very short critical sections
 * - More CPU-intensive than Mutex when waiting
 * - No fair scheduling - threads may starve under high contention
 * 
 * When to use SpinLock:
 * - Lock is held for very short durations (< 1000 CPU cycles)
 * - Lock contention is expected to be low
 * - Critical section doesn't perform blocking operations
 * - You need minimal overhead for lock/unlock operations
 * 
 * When NOT to use SpinLock:
 * - High lock contention is expected
 * - Critical sections are long or perform I/O
 * - Fair thread scheduling is required
 * - Power consumption is a concern (spinning wastes CPU)
 * 
 * Example usage:
 * ```haxe
 * class Counter {
 *     var lock = new SpinLock();
 *     var value = 0;
 *     
 *     public function increment():Int {
 *         lock.acquire();
 *         var result = ++value;
 *         lock.release();
 *         return result;
 *     }
 *     
 *     public function tryIncrement():Bool {
 *         if (lock.tryAcquire()) {
 *             value++;
 *             lock.release();
 *             return true;
 *         }
 *         return false;
 *     }
 * }
 * ```
 * 
 * Available only on sys targets with threading support.
 *
 * On hxcpp, a thread that has to wait spins inside a GC free zone, and the
 * state of the lock lives in an array the garbage collector knows about
 * (see the comments of that implementation).
 * 
 * @see sys.thread.Mutex For traditional mutex with thread sleeping
 */
#if (cpp && !reflaxe)

#if (HXCPP_GC_MOVING || HXCPP_GC_DEBUG_ALWAYS_MOVE)
#error "ceramic.SpinLock keeps the address of the data of an array between two operations: it cannot be used with a moving garbage collector (HXCPP_GC_MOVING)"
#end

/*
 * hxcpp implementation.
 *
 * Storage: an `Array<Int>` of one element, referenced by the lock itself.
 * `haxe.atomic.AtomicInt` cannot be used on hxcpp: it only keeps a raw
 * pointer to the data of an array nothing references, so the first
 * collection frees that data and the atomic then reads and writes memory
 * that belongs to other objects (a lock that spins forever, or a `release`
 * that writes 0 into a live object). Here the array is reachable for as
 * long as the lock is, and hxcpp never moves the data of an array unless
 * it is built with `HXCPP_GC_MOVING`, which Ceramic does not use: building
 * with it is refused above, so that this cannot break without a word.
 *
 * Waiting: the thread that holds the lock may allocate, and an allocation
 * may start a collection, which waits for every other haxe thread to stop
 * at an allocation or inside a GC free zone. A thread spinning on the lock
 * does neither, so the collection would wait for it forever while it waits
 * for the lock. A contended `acquire` therefore spins inside a GC free
 * zone: it touches nothing but the integer of the lock while it spins, and
 * leaving the zone waits for the end of a collection in progress.
 */
#if cppia
extern
#end
abstract SpinLock(Array<Int>) {

    #if cppia

    public function new():Void;

    public function acquire():Void;

    public function tryAcquire():Bool;

    public function release():Void;

    #else

    /**
     * Creates a new spin lock in the unlocked state.
     */
    public #if !scriptable inline #end function new() {
        this = [0];
    }

    /**
     * Acquires the lock, blocking until it becomes available.
     *
     * Compatible with Mutex.acquire() API.
     */
    public #if !scriptable inline #end function acquire():Void {
        // The exchange returns the PREVIOUS value: 0 on the attempt that
        // acquired the lock
        var previous:Int = untyped __cpp__("_hx_atomic_compare_exchange({0}, 0, 1)", cpp.Pointer.arrayElem(this, 0));
        if (previous != 0) {
            cpp.vm.Gc.enterGCFreeZone();
            do {
                previous = untyped __cpp__("_hx_atomic_compare_exchange({0}, 0, 1)", cpp.Pointer.arrayElem(this, 0));
            }
            while (previous != 0);
            cpp.vm.Gc.exitGCFreeZone();
        }
    }

    /**
     * Attempts to acquire the lock without blocking.
     *
     * Compatible with Mutex.tryAcquire() API.
     *
     * @return true if the lock was successfully acquired, false if already locked
     */
    public #if !scriptable inline #end function tryAcquire():Bool {
        var previous:Int = untyped __cpp__("_hx_atomic_compare_exchange({0}, 0, 1)", cpp.Pointer.arrayElem(this, 0));
        return previous == 0;
    }

    /**
     * Releases the lock, allowing other threads to acquire it.
     *
     * Compatible with Mutex.release() API.
     */
    public #if !scriptable inline #end function release():Void {
        untyped __cpp__("_hx_atomic_store({0}, 0)", cpp.Pointer.arrayElem(this, 0));
    }

    #end

}

#else

abstract SpinLock(AtomicBool) {

    /**
     * Creates a new spin lock in the unlocked state.
     */
    public inline function new() {
        this = new AtomicBool(false);
    }

    /**
     * Acquires the lock, blocking until it becomes available.
     * 
     * This method will continuously attempt to acquire the lock in a tight loop
     * (busy-wait) until successful. This is efficient for short wait times but
     * can waste CPU cycles if the lock is held for extended periods.
     * 
     * Warning: There is no timeout mechanism. If the lock is never released,
     * this method will spin forever.
     * 
     * Compatible with Mutex.acquire() API.
     */
    public inline function acquire():Void {
        // `compareExchange` returns the PREVIOUS value: it is `true` for as
        // long as the lock is held by someone else, and `false` on the
        // attempt that actually acquired it
        while (this.compareExchange(false, true)) {
            // Spin until we can acquire the lock
        }
    }

    /**
     * Attempts to acquire the lock without blocking.
     * 
     * This method makes a single attempt to acquire the lock. If the lock
     * is already held by another thread, it returns immediately rather
     * than waiting.
     * 
     * Use this when you want to:
     * - Avoid blocking if the resource is busy
     * - Implement timeout mechanisms
     * - Try alternative code paths when locked
     * 
     * Compatible with Mutex.tryAcquire() API.
     * 
     * @return true if the lock was successfully acquired, false if already locked
     */
    public inline function tryAcquire():Bool {
        // `compareExchange` returns the PREVIOUS value: the lock was
        // successfully acquired when it was not already held
        return !this.compareExchange(false, true);
    }

    /**
     * Releases the lock, allowing other threads to acquire it.
     * 
     * This method should only be called by the thread that currently
     * holds the lock. Calling release() on an unlocked SpinLock or
     * from a different thread results in undefined behavior.
     * 
     * The release operation is atomic and will immediately make the
     * lock available to other spinning threads.
     * 
     * Compatible with Mutex.release() API.
     */
    public inline function release():Void {
        this.store(false);
    }
}

#end

#end
