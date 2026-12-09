package ceramic;

/**
 * A curve that maps a value to another, made of points joined by straight
 * lines. Used by the audio mixer and by audio events to turn a parameter
 * into a volume, a pitch, a pan or a filter setting.
 *
 * Before its first point and after its last one, the curve keeps the value
 * of that point.
 */
class AudioCurve {

    /**
     * The points, as `x0, y0, x1, y1...`, sorted by `x`.
     */
    public var points(default, null):Array<Float> = [];

    public function new(?points:Array<Float>) {

        if (points != null) setPoints(points);

    }

    /**
     * Sets the points of the curve, as `x0, y0, x1, y1...`. They are
     * sorted by `x`.
     */
    public function setPoints(points:Array<Float>):Void {

        final count = points.length >> 1;
        final order:Array<Int> = [];
        for (i in 0...count) order.push(i);
        // Insertion sort: a curve has a handful of points, and their order must stay stable
        for (i in 1...count) {
            final item = order[i];
            var j = i - 1;
            while (j >= 0 && points[order[j] * 2] > points[item * 2]) {
                order[j + 1] = order[j];
                j--;
            }
            order[j + 1] = item;
        }

        final sorted:Array<Float> = [];
        for (i in 0...count) {
            sorted.push(points[order[i] * 2]);
            sorted.push(points[order[i] * 2 + 1]);
        }
        this.points = sorted;

    }

    /**
     * The value of the curve at `x`.
     */
    public function evaluate(x:Float):Float {

        final count = points.length >> 1;
        if (count == 0) return 0;
        if (x <= points[0]) return points[1];
        if (x >= points[(count - 1) * 2]) return points[(count - 1) * 2 + 1];

        for (i in 1...count) {
            final x1 = points[i * 2];
            if (x <= x1) {
                final x0 = points[(i - 1) * 2];
                final y0 = points[(i - 1) * 2 + 1];
                final y1 = points[i * 2 + 1];
                if (x1 == x0) return y1;
                return y0 + (y1 - y0) * (x - x0) / (x1 - x0);
            }
        }

        return points[(count - 1) * 2 + 1];

    }

    /**
     * Reads a curve from the data of a file: a list of `[x, y]` points.
     * @return The curve, or `null` if the data holds no point
     */
    public static function fromData(data:Dynamic):Null<AudioCurve> {

        if (data == null || !Std.isOfType(data, Array)) return null;
        final list:Array<Dynamic> = data;
        final points:Array<Float> = [];
        for (i in 0...list.length) {
            final item:Dynamic = list[i];
            if (item == null || !Std.isOfType(item, Array)) continue;
            final pair:Array<Dynamic> = item;
            if (pair.length < 2) continue;
            final x:Dynamic = pair[0];
            final y:Dynamic = pair[1];
            if (!(Std.isOfType(x, Float) || Std.isOfType(x, Int))) continue;
            if (!(Std.isOfType(y, Float) || Std.isOfType(y, Int))) continue;
            points.push(x);
            points.push(y);
        }
        if (points.length == 0) return null;
        return new AudioCurve(points);

    }

}
