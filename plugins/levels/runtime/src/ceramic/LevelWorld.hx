package ceramic;

import ceramic.LevelsJson.LevelsJsonObject;
import ceramic.Color;
import ceramic.Shortcuts.*;
import haxe.DynamicAccess;
using StringTools;

/**
 * Represents a world in an LDtk project.
 *
 * A world contains multiple levels arranged according to a specific layout
 * (Free, GridVania, LinearHorizontal, or LinearVertical).
 *
 * In multi-world projects, each world acts as a separate game area or chapter.
 * Single-world projects will have one default world containing all levels.
 */
class LevelWorld {

    /**
     * The `Levels` object this world belongs to
     */
    public var levelsData:Levels;

    /**
     * The name given to the world
     */
    public var name:String;

    /**
     * The name of the world, unique in the whole project
     */
    public var id:String;

    /**
     * All levels from this world. The order of this array is only relevant in `LinearHorizontal` and `LinearVertical` world layouts (see `worldLayout` value).
     * Otherwise, you should refer to the `worldX`,`worldY` coordinates of each Level.
     */
    public var levels:Array<Level>;

    /**
     * Width of the world grid in pixels.
     */
    public var worldGridWidth:Int;

    /**
     * Height of the world grid in pixels.
     */
    public var worldGridHeight:Int;

    /**
     * An enum that describes how levels are organized in this project (ie. linearly or in a 2D space).
     */
    public var worldLayout:LevelWorldLayout;

    /**
     * Whether a rule of an auto layer reads the level that is next to its own when its pattern
     * goes out of the level, so that the tiles match from a level to the next one. Without it,
     * a rule only gets its `outOfBoundsValue` there, as in LDtk.
     *
     * `true` by default in a `.levels` file, `false` in a file that comes from LDtk, which keeps
     * the tiles LDtk shows. Only for levels that are placed freely or on a grid, and for two
     * levels whose layers are on the same grid (see `LevelRuleRunner`).
     */
    public var rulesReadNeighbours:Bool = true;

    public function new(?levelsData:Levels, ?node:LevelsJsonObject, ?reading:LevelsReading) {

        this.levelsData = levelsData;

        if (node != null && reading != null) {
            name = node.get('name');
            id = node.get('id');
            worldGridWidth = reading.int(node, 'gridWidth', 256);
            worldGridHeight = reading.int(node, 'gridHeight', 256);
            worldLayout = LevelWorldLayout.fromString(reading.text(node, 'layout', 'Free'));
            rulesReadNeighbours = reading.bool(node, 'rulesReadNeighbours', true);
            final siblings = LevelsFormat.items(node.get('levels'));
            levels = [for (level in siblings) new Level(levelsData, this, level, siblings, reading)];
        }

    }

    /**
     * The level of the given name, or null.
     */
    public function level(name:String):Level {

        if (this.levels != null) {
            for (i in 0...this.levels.length) {
                var level = this.levels[i];
                if (level.name == name) {
                    return level;
                }
            }
        }

        return null;

    }

    public function levelById(id:String):Level {

        if (this.levels != null) {
            for (i in 0...this.levels.length) {
                var level = this.levels[i];
                if (level.id == id) {
                    return level;
                }
            }
        }

        return null;

    }

/// Objects created from the entities

    /**
     * The entities of the levels of this world, in the order of their layers.
     */
    public function entities():Array<LevelEntity> {

        var result:Array<LevelEntity> = [];
        if (levels != null) {
            for (level in levels) {
                for (entity in level.entities()) result.push(entity);
            }
        }
        return result;

    }

    /**
     * Creates the objects of the entities of the levels of this world: one for each entity
     * whose definition is named after a type of the schema. An entity that
     * has an object already keeps it. The objects of the entities they refer
     * to are created with them, wherever those are.
     *
     * ```haxe
     * level.spawnEntities(tilemap);
     * level.spawnEntities(entity -> entity.def.name != 'Door');
     * ```
     *
     * @param filter Tells, entity by entity, whether it is part of the batch
     * @param parent Where the visuals go: the layers of a tilemap, or any other visual.
     *               Without it they are left without a parent.
     * @return The objects of the entities of the batch
     */
    public extern inline overload function spawnEntities(?filter:(entity:LevelEntity)->Bool, ?parent:Visual):Array<Dynamic> {
        return _spawnEntities(filter, parent);
    }

    public extern inline overload function spawnEntities(parent:Visual):Array<Dynamic> {
        return _spawnEntities(null, parent);
    }

    function _spawnEntities(filter:(entity:LevelEntity)->Bool, parent:Visual):Array<Dynamic> {

        var batch:Array<LevelEntity> = [];
        for (entity in entities()) {
            if (!LevelsSpawner.canSpawn(entity)) continue;
            if (filter == null || filter(entity)) batch.push(entity);
        }
        return LevelsSpawner.spawn(levelsData, batch, parent);

    }

    /**
     * Creates the objects of the entities that are not visuals: the models
     * of a game, most often.
     */
    public function spawnEntitiesExceptVisuals():Array<Dynamic> {

        #if plugin_schema
        return _spawnEntities(entity -> !LevelsSpawner.isVisualType(entity), null);
        #else
        return [];
        #end

    }

    /**
     * Creates the objects of the entities that are visuals.
     * @param parent Where they go: the layers of a tilemap, or any other visual
     */
    public function spawnVisuals(?parent:Visual):Array<Dynamic> {

        #if plugin_schema
        return _spawnEntities(entity -> LevelsSpawner.isVisualType(entity), parent);
        #else
        return [];
        #end

    }

    /**
     * Destroys the objects created from the entities of the levels of this world.
     */
    public function destroySpawned():Void {

        LevelsSpawner.destroySpawned(levelsData, entities());

    }

    public function toString() {

        if (LevelsHelpers.beginObjectToString(this)) {
            var res = 'LevelWorld' + LevelsHelpers.objectToString({
                name: ''+name,
                id: ''+id,
                levels: ''+levels,
                worldGridWidth: ''+worldGridWidth,
                worldGridHeight: ''+worldGridHeight,
                worldLayout: ''+worldLayout
            });
            LevelsHelpers.endObjectToString();
            return res;
        }
        return LevelsHelpers.HIDDEN_VALUE;

    }

}
