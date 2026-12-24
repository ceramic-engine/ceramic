package game;

/**
 * Nothing here is part of the schema: every `@schema` of this file is in a
 * comment, a string or a regular expression. The build must not list this
 * module with the ones that hold a class marked @schema (see `check.sh`).
 */
class NotMarked {

    // @schema in a line comment
    public static final DOUBLE:String = "
@schema in a string of several lines";

    public static final SINGLE:String = '@schema in a single quoted string';

    public static final ESCAPED:String = "a quote \" then @schema";

    /* @schema in a block comment */
    public static final PATTERN:EReg = ~/"\/ @schema '/;

    public static function interpolated(name:String):String {

        return 'a brace } then ${name + "} ' @schema" + '${name} \' @schema'} and @schema again';

    }

}
