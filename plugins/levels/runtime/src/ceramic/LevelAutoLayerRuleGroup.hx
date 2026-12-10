package ceramic;

import ceramic.Color;
import ceramic.Shortcuts.*;
import haxe.DynamicAccess;
using StringTools;

class LevelAutoLayerRuleGroup {

    public var active:Bool;

    public var isOptional:Bool;

    public var name:String;

    public var rules:Array<LevelAutoLayerRule>;

    public var uid:Int;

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

    public function new(?json:DynamicAccess<Dynamic>) {

        if (json != null) {
            active = json.get('active') == true;
            isOptional = json.get('isOptional') == true;
            name = json.get('name');

            var rulesJson:Array<Dynamic> = json.get('rules');
            rules = rulesJson != null ? [for (i in 0...rulesJson.length) {
                new LevelAutoLayerRule(rulesJson[i]);
            }] : [];

            uid = Std.int(json.get('uid'));
            usesWizard = json.get('usesWizard') == true;

            var biomeJson:Array<Dynamic> = json.get('requiredBiomeValues');
            requiredBiomeValues = biomeJson != null ? [for (i in 0...biomeJson.length) Std.string(biomeJson[i])] : [];
            biomeRequirementMode = json.get('biomeRequirementMode') != null ? Std.int(json.get('biomeRequirementMode')) : 0;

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
