/**
 * Numbers that are not whole are written the same on every target, with
 * the fewest digits that read back as the same number: what JavaScript
 * prints. Writes one number per line in the file given, for `check.sh` to
 * compare what two targets wrote.
 */
class Floats {
    static function main() {
        final values:Array<Float> = [0.35000000000000003, 0.7000000000000001, 0.1, 0.5, 0.33, 0.08, 1.5, -2.25, 123456.789, 1e-7, 1.5e-9, 1e21 + 0.5e21, 3.141592653589793, 0.1 + 0.2, 9.995, 99.99999999999999, 1 / 3, 2 / 3, 5e-324, 1.7976931348623157e308, 0.000001234, 4.35, 0.3 - 0.1, 1e15 + 0.5, 123456789012345.6, 0.999999999999999, 100.5, 1e-5, 0.00009999999];
        var seed = 12345.0;
        for (i in 0...3000) {
            seed = (seed * 16807) % 2147483647;
            final h = Std.int(seed);
            seed = (seed * 16807) % 2147483647;
            // Any bits: every size of number, the same ones on every target
            final any = haxe.io.FPHelper.i64ToDouble(Std.int(seed), (h & 0x800FFFFF) | ((0x3E0 + (i % 80)) << 20));
            values.push(any);
            values.push(any + 1);
            values.push(Math.round(seed / 2147483647 * 1000) / 1000);
        }
        var bad = 0;
        final out = new StringBuf();
        for (value in values) {
            final text = ceramic.LevelsJson.floatText(value);
            if (Std.parseFloat(text) != value) { bad++; Sys.println('BAD ' + text); }
            out.add(text); out.add('\n');
        }
        #if js
        // Here the language gives the answer
        for (value in values) {
            if (ceramic.LevelsJson.floatText(value) != Std.string(value)) { bad++; Sys.println('BAD ' + ceramic.LevelsJson.floatText(value) + ' is not ' + Std.string(value)); }
        }
        #end
        Sys.println('levels-format: floats: ' + values.length + ' values, ' + bad + ' wrong');
        if (bad > 0) Sys.exit(1);
        sys.io.File.saveContent(Sys.args()[0], out.toString());
    }
}
