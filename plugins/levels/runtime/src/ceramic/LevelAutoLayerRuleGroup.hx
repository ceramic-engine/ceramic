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
        }

    }

    public function toString() {

        if (LevelsHelpers.beginObjectToString(this)) {
            var res = 'LevelAutoLayerRuleGroup' + LevelsHelpers.objectToString({
                active: ''+active,
                isOptional: ''+isOptional,
                name: ''+name,
                rules: ''+rules,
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
