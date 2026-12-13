package ceramic.macros;

import haxe.macro.Context;
import haxe.macro.Expr;

/**
 * Build macro of the classes that implement `ceramic.Spawn`.
 *
 * It adds `spawnRestored` to the class, and with the `levels` plugin
 * `spawnEntity` and `spawnLevel` (unless a field of the class is marked
 * to stand for them), and writes `_spawnContext()`, which gives every
 * field marked `@spawnId`, `@spawnName`, `@spawnX`, `@spawnY`, `@spawnWidth`,
 * `@spawnHeight`, `@spawnRestored`, `@spawnEntity`, `@spawnLevel`,
 * `@spawnCol`, `@spawnRow` or `@spawnFragment` its value.
 */
class SpawnMacro {

    static final ROLES:Array<String> = ['spawnId', 'spawnName', 'spawnEntity', 'spawnLevel', 'spawnFragment', 'spawnRestored', 'spawnX', 'spawnY', 'spawnCol', 'spawnRow', 'spawnWidth', 'spawnHeight'];

    macro static public function build():Array<Field> {

        var fields = Context.getBuildFields();
        var localClass = Context.getLocalClass().get();
        var pos = Context.currentPos();

        if (localClass.isInterface) return fields;

        var direct = false;
        for (anInterface in localClass.interfaces) {
            if (anInterface.t.toString() == 'ceramic.Spawn') {
                direct = true;
                break;
            }
        }

        // The fields of this class that are marked, by what they stand for
        var marked:Array<{field:Field, role:String}> = [];
        var hasContext = false;
        for (field in fields) {
            if (field.name == '_spawnContext') hasContext = true;
            if (field.meta == null) continue;
            for (meta in field.meta) {
                if (ROLES.indexOf(meta.name) == -1) continue;
                switch field.kind {
                    case FVar(_, _) | FProp(_, _, _, _):
                    default:
                        Context.error('@${meta.name} is for a variable', field.pos);
                }
                if (field.access != null && field.access.indexOf(AStatic) != -1) {
                    Context.error('@${meta.name} cannot be on a static variable', field.pos);
                }
                marked.push({ field: field, role: meta.name });
                // Assigned by name from the generated method: never removed as unused
                field.meta.push({ name: ':keep', params: [], pos: field.pos });
                break;
            }
        }
        if (hasContext) return fields;

        var inLevels = Context.defined('plugin_levels');
        var assigns:Array<Expr> = [];
        var standsFor = new Map<String,Bool>();
        for (entry in marked) {
            var name = entry.field.name;
            standsFor.set(entry.role, true);
            if (!inLevels && (entry.role == 'spawnEntity' || entry.role == 'spawnLevel')) {
                Context.error('@${entry.role} needs the levels plugin', entry.field.pos);
            }
            // (a place is a number of pixels: a field that counts them as an Int gets one)
            var isInt = switch entry.field.kind {
                case FVar(TPath({ name: 'Int', pack: [] }), _) | FProp(_, _, TPath({ name: 'Int', pack: [] }), _): true;
                default: false;
            };
            inline function number(value:Expr):Expr return isInt ? macro Std.int($value) : value;
            assigns.push(switch entry.role {
                case 'spawnId': macro this.$name = context.id;
                case 'spawnName': macro this.$name = context.name;
                case 'spawnEntity': macro this.$name = (Std.isOfType(context.source, ceramic.LevelEntity) ? cast context.source : null);
                case 'spawnLevel': macro this.$name = (Std.isOfType(context.container, ceramic.Level) ? cast context.container : null);
                case 'spawnFragment': macro this.$name = (Std.isOfType(context.container, ceramic.Fragment) ? cast context.container : null);
                case 'spawnRestored': macro this.$name = context.restored;
                case 'spawnX': macro this.$name = ${number(macro context.x)};
                case 'spawnY': macro this.$name = ${number(macro context.y)};
                case 'spawnCol': macro this.$name = context.col;
                case 'spawnRow': macro this.$name = context.row;
                case 'spawnWidth': macro this.$name = ${number(macro context.width)};
                default: macro this.$name = ${number(macro context.height)};
            });
        }

        if (direct) {
            // Added unless a field of the class stands for them
            if (inLevels && !standsFor.exists('spawnEntity')) {
                fields.push({
                    name: 'spawnEntity',
                    doc: 'The entity of a level this object was created from.',
                    access: [APublic],
                    kind: FVar(macro :ceramic.LevelEntity, macro null),
                    meta: [{ name: ':keep', params: [], pos: pos }],
                    pos: pos
                });
                assigns.push(macro this.spawnEntity = (Std.isOfType(context.source, ceramic.LevelEntity) ? cast context.source : null));
            }
            if (inLevels && !standsFor.exists('spawnLevel')) {
                fields.push({
                    name: 'spawnLevel',
                    doc: 'The level this object was created in.',
                    access: [APublic],
                    kind: FVar(macro :ceramic.Level, macro null),
                    meta: [{ name: ':keep', params: [], pos: pos }],
                    pos: pos
                });
                assigns.push(macro this.spawnLevel = (Std.isOfType(context.container, ceramic.Level) ? cast context.container : null));
            }
            if (!standsFor.exists('spawnRestored')) {
                fields.push({
                    name: 'spawnRestored',
                    doc: 'Whether this object came back from a save (`Levels.spawnRestore`) instead of being created.',
                    access: [APublic],
                    kind: FVar(macro :Bool, macro false),
                    meta: [{ name: ':keep', params: [], pos: pos }],
                    pos: pos
                });
                assigns.push(macro this.spawnRestored = context.restored);
            }
        }
        else if (assigns.length == 0) {
            // A class that extends one that implements `Spawn` and marks nothing: nothing to add
            return fields;
        }

        var body:Expr = direct ? macro $b{assigns} : macro {
            super._spawnContext(context);
            $b{assigns};
        };
        fields.push({
            name: '_spawnContext',
            access: direct ? [APublic] : [APublic, AOverride],
            kind: FFun({
                args: [
                    { name: 'context', type: macro :ceramic.SpawnContext }
                ],
                ret: macro :Void,
                expr: body
            }),
            meta: [{ name: ':keep', params: [], pos: pos }, { name: ':noCompletion', params: [], pos: pos }],
            pos: pos
        });

        return fields;

    }

}
