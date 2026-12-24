package game;

/**
 * A class really marked, after everything that could hide the mark: a quote
 * in a regular expression, a string that looks like the start of a comment,
 * code inside a string. The build must list this module (see `check.sh`).
 */
class TrickyBefore {

    public static final QUOTE:EReg = ~/['"]/;

    public static final NOT_A_COMMENT:String = "/* not a comment";

    public static final ALSO_NOT:String = '// ${"*/" + '/*'} still a string';

    public static final HALF:Float = 1 / 2; // a division, then a comment with a quote: don't

}

@schema
class Tricky {

    @field public var size:Int = 0;

    public function new() {}

}
