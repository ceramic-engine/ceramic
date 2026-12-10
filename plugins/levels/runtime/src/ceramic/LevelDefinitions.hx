package ceramic;

import ceramic.Color;
import ceramic.Shortcuts.*;
import haxe.DynamicAccess;
using StringTools;

/**
 * A structure containing all the definitions of an LDtk project
 */
/**
 * Contains all the definitions used in an LDtk project.
 *
 * This includes:
 * - Entity definitions
 * - Layer definitions
 * - Tileset definitions
 * - Enum definitions
 *
 * These definitions describe the structure and rules that levels follow.
 */
class LevelDefinitions {

    /**
     * The `Levels` object these definitions belong to
     */
    public var levelsData:Levels;

    /**
     * All entities definitions, including their custom fields
     */
    public var entities:Array<LevelEntityDef>;

    /**
     * All internal enums
     */
    public var enums:Array<LevelEnumDef>;

    /**
     * Note: external enums are exactly the same as enums,
     * except they have a relPath to point to an external source file.
     */
    public var externalEnums:Array<LevelEnumDef>;

    /**
     * All layer definitions
     */
    public var layers:Array<LevelLayerDef>;

    /**
     * All custom fields available to all levels.
     */
    public var levelFields:Array<LevelFieldDef>;

    /**
     * All tilesets
     */
    public var tilesets:Array<LevelTileset>;

    public function new(?levelsData:Levels, ?json:DynamicAccess<Dynamic>) {

        if (levelsData != null) {
            this.levelsData = levelsData;
            levelsData.defs = this;
        }

        if (json != null) {
            var tilesetsJson:Array<Dynamic> = json.get('tilesets');
            tilesets = tilesetsJson != null ? [for (i in 0...tilesetsJson.length) {
                new LevelTileset(this, tilesetsJson[i]);
            }] : [];

            var entitiesJson:Array<Dynamic> = json.get('entities');
            entities = entitiesJson != null ? [for (i in 0...entitiesJson.length) {
                new LevelEntityDef(this, entitiesJson[i]);
            }] : [];

            var enumsJson:Array<Dynamic> = json.get('enums');
            enums = enumsJson != null ? [for (i in 0...enumsJson.length) {
                new LevelEnumDef(this, enumsJson[i]);
            }] : [];

            var externalEnumsJson:Array<Dynamic> = json.get('externalEnums');
            externalEnums = externalEnumsJson != null ? [for (i in 0...externalEnumsJson.length) {
                new LevelEnumDef(this, externalEnumsJson[i]);
            }] : [];

            var layersJson:Array<Dynamic> = json.get('layers');
            layers = layersJson != null ? [for (i in 0...layersJson.length) {
                new LevelLayerDef(this, layersJson[i]);
            }] : [];

            var levelFieldsJson:Array<Dynamic> = json.get('levelFields');
            levelFields = levelFieldsJson != null ? [for (i in 0...levelFieldsJson.length) {
                new LevelFieldDef(this, levelFieldsJson[i]);
            }] : [];
        }

    }

    public function entity(identifier:String):LevelEntityDef {

        if (this.entities != null) {
            for (i in 0...this.entities.length) {
                var entity = this.entities[i];
                if (entity.identifier == identifier) {
                    return entity;
                }
            }
        }

        return null;

    }

    public function layer(identifier:String):LevelLayerDef {

        if (this.layers != null) {
            for (i in 0...this.layers.length) {
                var layer = this.layers[i];
                if (layer.identifier == identifier) {
                    return layer;
                }
            }
        }

        return null;

    }

    public function tileset(identifier:String):LevelTileset {

        if (this.tilesets != null) {
            for (i in 0...this.tilesets.length) {
                var tileset = this.tilesets[i];
                if (tileset.identifier == identifier) {
                    return tileset;
                }
            }
        }

        return null;

    }

    public function levelField(identifier:String):LevelFieldDef {

        if (this.levelFields != null) {
            for (i in 0...this.levelFields.length) {
                var levelField = this.levelFields[i];
                if (levelField.identifier == identifier) {
                    return levelField;
                }
            }
        }

        return null;

    }

    public function enumDef(identifier:String):LevelEnumDef {

        if (this.enums != null) {
            for (i in 0...this.enums.length) {
                var enumDef = this.enums[i];
                if (enumDef.identifier == identifier) {
                    return enumDef;
                }
            }
        }

        return null;

    }

    public function externalEnumDef(identifier:String):LevelEnumDef {

        if (this.externalEnums != null) {
            for (i in 0...this.externalEnums.length) {
                var enumDef = this.externalEnums[i];
                if (enumDef.identifier == identifier) {
                    return enumDef;
                }
            }
        }

        return null;

    }

    public function toString() {

        if (LevelsHelpers.beginObjectToString(this)) {
            var res = 'LevelDefinitions' + LevelsHelpers.objectToString({
                entities: ''+entities,
                enums: ''+enums,
                externalEnums: ''+externalEnums,
                layers: ''+layers,
                levelFields: ''+levelFields,
                tilesets: ''+tilesets
            });
            LevelsHelpers.endObjectToString();
            return res;
        }
        return LevelsHelpers.HIDDEN_VALUE;

    }

}
