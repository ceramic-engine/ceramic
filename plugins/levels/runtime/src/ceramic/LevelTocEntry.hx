package ceramic;

import ceramic.Color;
import ceramic.Shortcuts.*;
import haxe.DynamicAccess;
using StringTools;

/**
 * Represents a Table of Contents entry for entities marked with exportToToc.
 * Provides quick access to all instances of a specific entity type across the project.
 */
class LevelTocEntry {

    /**
     * The `Levels` object this toc entry belongs to
     */
    public var levelsData:Levels;

    /**
     * Entity definition identifier
     */
    public var identifier:String;

    /**
     * All instances of entities that have their `exportToToc` flag enabled
     * are listed in this array.
     */
    public var instancesData:Array<LevelTocInstanceData>;

    /**
     * Creates a new table of contents entry.
     * @param levelsData The parent Levels object
     * @param json The JSON data for this entry
     */
    public function new(?levelsData:Levels, ?typeName:String, ?reading:LevelsReading) {

        this.levelsData = levelsData;

        if (typeName != null && reading != null) {
            this.identifier = typeName;
            instancesData = [];
            final editor = reading.object(reading.typeNodes.get(typeName).get('editor'));
            final fields = reading.fieldInfos.get(typeName);
            for (world in LevelsFormat.items(reading.doc.get('worlds'))) {
                final layout = reading.text(world, 'layout', 'Free');
                final free = layout == 'Free' || layout == 'GridVania';
                // The levels of a world in a row or in a column are lined up 48 pixels apart
                var along = 0;
                for (level in LevelsFormat.items(world.get('levels'))) {
                    var levelX:Int = reading.int(level, 'x', 0);
                    var levelY:Int = reading.int(level, 'y', 0);
                    if (!free) {
                        levelX = layout == 'LinearHorizontal' ? along : 0;
                        levelY = layout == 'LinearVertical' ? along : 0;
                        along += (layout == 'LinearHorizontal' ? reading.int(level, 'width', 0) : reading.int(level, 'height', 0)) + 48;
                    }
                    for (layer in LevelsFormat.items(level.get('layers'))) {
                        final layerDef = reading.layerNodes.get(layer.get('layer'));
                        final grid = layerDef != null ? reading.int(layerDef, 'gridSize', 16) : 16;
                        for (entity in LevelsFormat.items(layer.get('entities'))) {
                            if (entity.get('type') != typeName) continue;
                            final entered = reading.object(entity.get('fields'));
                            final values:DynamicAccess<Dynamic> = {};
                            for (info in fields) {
                                if (!info.toc) continue;
                                final read = reading.plainValues(info, entered, grid);
                                values.set(info.name, info.isArray ? read.values : read.values[0]);
                            }
                            final data = new LevelTocInstanceData(this);
                            data.fields = values;
                            data.widPx = Std.int(entity.exists('width') ? entity.get('width') : editor.get('width'));
                            data.heiPx = Std.int(entity.exists('height') ? entity.get('height') : editor.get('height'));
                            data.worldX = reading.int(entity, 'x', 0) + levelX;
                            data.worldY = reading.int(entity, 'y', 0) + levelY;
                            data.worldIid = world.get('id');
                            data.levelIid = level.get('id');
                            data.layerIid = layer.get('id');
                            data.entityIid = entity.get('id');
                            instancesData.push(data);
                        }
                    }
                }
            }
        }

    }

    public function toString() {

        if (LevelsHelpers.beginObjectToString(this)) {
            var res = 'LevelTocEntry' + LevelsHelpers.objectToString({
                identifier: ''+identifier,
                instancesData: ''+instancesData
            });
            LevelsHelpers.endObjectToString();
            return res;
        }
        return LevelsHelpers.HIDDEN_VALUE;

    }

}
