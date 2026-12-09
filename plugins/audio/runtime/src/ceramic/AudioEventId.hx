package ceramic;

/**
 * The id of an audio event: the name of its bank and its own name.
 *
 * The constants generated from the `.audio` files of a project are of this
 * type (`Banks.PLAYER.FOOTSTEP`), so `audio.play()` knows which bank to look
 * into. An id can also be made from names known at run time only:
 *
 * ```haxe
 * audio.play(new AudioEventId('player', 'footstep'));
 * ```
 *
 * @see AudioEvent
 * @see AudioBank
 */
abstract AudioEventId(String) to String {

    /**
     * @param bank The name of the bank, which is the name of its asset
     * @param name The name of the event in that bank
     */
    inline public function new(bank:String, name:String) {
        this = bank + '#' + name;
    }

    /**
     * The name of the bank the event belongs to.
     */
    public var bank(get, never):String;
    function get_bank():String {
        final index = this.lastIndexOf('#');
        return index == -1 ? '' : this.substring(0, index);
    }

    /**
     * The name of the event in its bank.
     */
    public var name(get, never):String;
    function get_name():String {
        final index = this.lastIndexOf('#');
        return index == -1 ? this : this.substring(index + 1);
    }

}
