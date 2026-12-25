package ceramic;

import ceramic.LevelsJson.LevelsJsonObject;
import ceramic.Color;
import ceramic.Shortcuts.*;
import haxe.DynamicAccess;
using StringTools;

class LevelAutoLayerRuleGroup {

    public var active:Bool;

    public var isOptional:Bool;

    public var name:String;

    public var rules:Array<LevelAutoLayerRule>;

    /**
     * The tileset the rules of this group draw with. `null` (default): the tileset of the
     * layer. The layer still needs a tileset of its own for its rules to run.
     *
     * After changing it, call `invalidateRules()` on the `LevelRuleRunner` of each layer
     * that uses this group, then compute their tiles again.
     */
    public var tileset(default, set):LevelTileset = null;
    function set_tileset(tileset:LevelTileset):LevelTileset {
        this.tileset = tileset;
        if (rules != null) {
            final ruleTileset = tileset != null ? LevelRuleRunner.LevelRuleTileset.of(tileset) : null;
            for (i in 0...rules.length) {
                if (rules[i].rule != null) rules[i].rule.tileset = ruleTileset;
            }
        }
        return tileset;
    }

    /**
     * The identifier of the definition in its file (`"def-0001"`): what
     * the levels and the other definitions designate it by.
     */
    public var id:String = null;

    @:allow(ceramic)
    var uid:Int;

    public var usesWizard:Bool;

    /**
     * Enum value ids of the level biome field required for this group to apply (empty if none)
     */
    public var requiredBiomeValues:Array<String> = [];

    /**
     * How `requiredBiomeValues` are combined: 0 = any of them (OR), 1 = all of them (AND)
     */
    public var biomeRequirementMode:Int = 0;

    /**
     * This group as used by the LDtk rule engine (`ldtk.rules`)
     */
    public var ruleGroupDef:ldtk.rules.RuleGroupDef = null;

    public function new(?node:LevelsJsonObject, ?reading:LevelsReading) {

        if (node != null && reading != null) {
            active = reading.bool(node, 'active', true);
            isOptional = reading.bool(node, 'optional', false);
            name = node.get('name');
            rules = [for (rule in LevelsFormat.items(node.get('rules'))) new LevelAutoLayerRule(rule, reading)];
            id = node.get('id');
            uid = reading.groupUids.get(node.get('id'));
            usesWizard = false;
            requiredBiomeValues = [for (value in reading.list(node.get('requiredBiomeValues'))) Std.string(value)];
            biomeRequirementMode = reading.int(node, 'biomeRequirementMode', 0);

            ruleGroupDef = new ldtk.rules.RuleGroupDef(uid, name);
            ruleGroupDef.active = active;
            ruleGroupDef.isOptional = isOptional;
            ruleGroupDef.requiredBiomeValues = requiredBiomeValues;
            ruleGroupDef.biomeRequirementMode = biomeRequirementMode;
            ruleGroupDef.rules = [for (i in 0...rules.length) rules[i].rule];
            if (node.get('tileset') != null) tileset = reading.tilesetOf(node.get('tileset'));
        }

    }

    public function toString() {

        if (LevelsHelpers.beginObjectToString(this)) {
            var res = 'LevelAutoLayerRuleGroup' + LevelsHelpers.objectToString({
                active: ''+active,
                isOptional: ''+isOptional,
                name: ''+name,
                rules: ''+rules,
                tileset: tileset != null ? tileset.name : 'null',
                uid: ''+uid,
                usesWizard: ''+usesWizard,
                requiredBiomeValues: ''+requiredBiomeValues,
                biomeRequirementMode: ''+biomeRequirementMode
            });
            LevelsHelpers.endObjectToString();
            return res;
        }
        else {
            return LevelsHelpers.HIDDEN_VALUE;
        }

    }

}
