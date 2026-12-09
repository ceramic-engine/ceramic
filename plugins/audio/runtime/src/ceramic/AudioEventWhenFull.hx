package ceramic;

/**
 * What an audio event does when it is played while `maxInstances` of it are
 * already playing.
 */
enum abstract AudioEventWhenFull(String) from String to String {

    /**
     * The instance that started first is stopped, the new one plays.
     */
    var OLDEST = 'oldest';

    /**
     * The instance with the lowest volume is stopped, the new one plays.
     */
    var QUIETEST = 'quietest';

    /**
     * Nothing is stopped and the new one does not play.
     */
    var REFUSE = 'refuse';

}
