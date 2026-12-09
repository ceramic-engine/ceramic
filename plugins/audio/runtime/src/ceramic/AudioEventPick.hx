package ceramic;

/**
 * How an audio event chooses, each time it is played, which one of its
 * sounds is heard.
 */
enum abstract AudioEventPick(String) from String to String {

    /**
     * Any sound, by weight. The same one can come twice in a row.
     */
    var RANDOM = 'random';

    /**
     * Any sound by weight, except the ones that were just played
     * (see `AudioEvent.avoidLast`).
     */
    var RANDOM_NO_REPEAT = 'randomNoRepeat';

    /**
     * Every sound once, in a random order, before any of them comes again.
     */
    var SHUFFLE = 'shuffle';

    /**
     * The sounds in the order they are listed, then from the first again.
     */
    var SEQUENCE = 'sequence';

}
