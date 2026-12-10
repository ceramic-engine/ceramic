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
    public function new(?levelsData:Levels, ?json:DynamicAccess<Dynamic>) {

        this.levelsData = levelsData;

        if (json != null) {
            this.identifier = json.get('identifier');

            var instancesDataJson:Array<Dynamic> = json.get('instancesData');
            instancesData = instancesDataJson != null ? [for (i in 0...instancesDataJson.length) {
                new LevelTocInstanceData(this, instancesDataJson[i]);
            }] : [];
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
