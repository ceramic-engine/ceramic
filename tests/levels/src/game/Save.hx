package game;

import tracker.Model;

/** What the game saves: the chests of the levels it went through, and the one last opened. */
class Save extends Model {

    @serialize public var chests:Array<Chest> = [];

    @serialize public var byName:Map<String, Chest> = new Map();

    @serialize public var last:Chest = null;

}
