package ceramic.macros;

import haxe.Json;
import haxe.io.Path;
import haxe.macro.Context;
import haxe.macro.Expr;
import sys.FileSystem;
import sys.io.File;

using StringTools;

/**
 * Generates the constants of the banks of audio events of a project.
 *
 * Each `.audio` file of the assets gives a static field named after it,
 * like any other asset. Its value is an object that holds one field per
 * event of the bank, so the bank and its events read as one path:
 *
 * ```haxe
 * assets.add(Banks.PLAYER);
 * audio.play(Banks.PLAYER.FOOTSTEP);
 * ```
 *
 * The object also carries the asset id of the bank (`_id`), which is what
 * `assets.add()` reads.
 */
class AudioBanksMacro {

    macro static public function buildNames():Array<Field> {

        var fields = Context.getBuildFields();
        var pos = Context.currentPos();

        var assetsPath = DefinesMacro.jsonDefinedValue('assets_path');
        var ceramicPluginsAssetsPathsRaw = Context.definedValue('ceramic_extra_assets_paths');
        var ceramicPluginsAssetsPaths:Array<String> = [];
        if (ceramicPluginsAssetsPathsRaw != null) {
            ceramicPluginsAssetsPaths = Json.parse(Json.parse(ceramicPluginsAssetsPathsRaw));
        }
        var ceramicAssetsPath = DefinesMacro.jsonDefinedValue('ceramic_assets_path');

        AssetsMacro.initData(assetsPath, ceramicPluginsAssetsPathsRaw, ceramicAssetsPath);
        var nameFields = AssetsMacro.computeNames(fields, pos, 'bank');

        var roots:Array<String> = [];
        if (assetsPath != null) roots.push(assetsPath);
        for (pluginAssetsPath in ceramicPluginsAssetsPaths) roots.push(pluginAssetsPath);
        if (ceramicAssetsPath != null) roots.push(ceramicAssetsPath);

        for (field in nameFields) {

            // The asset id the assets macro computed: "bank:name"
            var assetId:String = null;
            switch field.kind {
                case FProp(_, _, _, expr):
                    assetId = stringOf(expr);
                default:
            }
            if (assetId == null) continue;
            var bankName = assetId.substring(assetId.indexOf(':') + 1);

            // The file of the bank, to read the names of its events
            var file = field.doc != null ? field.doc.split(', ')[0] : null;
            var filePath:String = null;
            if (file != null) {
                for (root in roots) {
                    var candidate = Path.join([root, file]);
                    if (FileSystem.exists(candidate)) {
                        filePath = candidate;
                        break;
                    }
                }
            }

            var entries:Array<ObjectField> = [{
                field: '_id',
                expr: { expr: EConst(CString(assetId)), pos: pos }
            }];

            if (filePath != null) {
                Context.registerModuleDependency(Context.getLocalModule(), filePath);
                var used = new Map<String, Bool>();
                try {
                    var data:Dynamic = Json.parse(File.getContent(filePath));
                    var events:Array<Dynamic> = data != null && Std.isOfType(data.events, Array) ? data.events : [];
                    for (event in events) {
                        if (event == null || !Std.isOfType(event.name, String)) continue;
                        var eventName:String = event.name;
                        var constName = AssetsMacro.toAssetConstName(eventName);
                        if (constName == null || constName.length == 0 || used.exists(constName)) continue;
                        used.set(constName, true);
                        var value = { expr: EConst(CString(bankName + '#' + eventName)), pos: pos };
                        entries.push({
                            field: constName,
                            expr: macro (cast $value : ceramic.AudioEventId)
                        });
                    }
                }
                catch (e:Dynamic) {
                    Context.warning('Failed to read the events of audio bank ' + file + ': ' + e, pos);
                }
            }

            field.kind = FProp('default', 'null', null, { expr: EObjectDecl(entries), pos: pos });
            fields.push(field);

        }

        return fields;

    }

    static function stringOf(expr:Expr):String {

        return switch expr.expr {
            case EConst(CString(value)): value;
            case ECast(inner, _): stringOf(inner);
            case EParenthesis(inner): stringOf(inner);
            case ECheckType(inner, _): stringOf(inner);
            default: null;
        }

    }

}
