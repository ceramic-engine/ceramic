package ceramic;

/**
 * The state of a `SoundPlayer`.
 */
enum abstract SoundPlayerState(Int) {

    /**
     * The sound is playing.
     */
    var PLAYING = 0;

    /**
     * The sound is paused, by itself or because its bus is paused.
     */
    var PAUSED = 1;

    /**
     * The sound reached its end or was stopped: the player is destroyed.
     */
    var STOPPED = 2;

    inline function toString() {
        return switch abstract {
            case PLAYING: 'PLAYING';
            case PAUSED: 'PAUSED';
            case STOPPED: 'STOPPED';
        }
    }

}
