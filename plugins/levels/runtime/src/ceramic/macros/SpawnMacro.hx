package ceramic.macros;

import haxe.macro.Context;
import haxe.macro.Expr;

/**
 * Build macro of the classes that implement `ceramic.Spawn`.
 *
 * It adds `spawnEntity`, `spawnLevel` and `spawnRestored` to the class
 * (unless a field of the class is marked to stand for them), and writes
 * `_spawnContext()`, which gives every field marked `@spawnEntity`,
 * `@spawnLevel`, `@spawnRestored`, `@spawnX`,
 * `@spawnY`, `@spawnCol`, `@spawnRow`, `@spawnWidth` or `@spawnHeight` its
 * value.
 */
class SpawnMacro {

    static final ROLES:Array<String> = ['spawnEntity', 'spawnLevel', 'spawnRestored', 'spawnX', 'spawnY', 'spawnCol', 'spawnRow', 'spawnWidth', 'spawnHeight'];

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

        var assigns:Array<Expr> = [];
        var standsFor = new Map<String,Bool>();
        for (entry in marked) {
            var name = entry.field.name;
            standsFor.set(entry.role, true);
            assigns.push(switch entry.role {
                case 'spawnEntity': macro this.$name = entity;
                case 'spawnLevel': macro this.$name = cast level;
                case 'spawnRestored': macro this.$name = restored;
                case 'spawnX': macro this.$name = entity.pxX;
                case 'spawnY': macro this.$name = entity.pxY;
                case 'spawnCol': macro this.$name = entity.gridX;
                case 'spawnRow': macro this.$name = entity.gridY;
                case 'spawnWidth': macro this.$name = entity.width;
                default: macro this.$name = entity.height;
            });
        }

        if (direct) {
            // Added unless a field of the class stands for them
            if (!standsFor.exists('spawnEntity')) {
                fields.push({
                    name: 'spawnEntity',
                    doc: 'The entity of a level this object was created from.',
                    access: [APublic],
                    kind: FVar(macro :ceramic.LevelEntity, macro null),
                    meta: [{ name: ':keep', params: [], pos: pos }],
                    pos: pos
                });
                assigns.push(macro this.spawnEntity = entity);
            }
            if (!standsFor.exists('spawnLevel')) {
                fields.push({
                    name: 'spawnLevel',
                    doc: 'The level this object was created in.',
                    access: [APublic],
                    kind: FVar(macro :ceramic.Level, macro null),
                    meta: [{ name: ':keep', params: [], pos: pos }],
                    pos: pos
                });
                assigns.push(macro this.spawnLevel = level);
            }
            if (!standsFor.exists('spawnRestored')) {
                fields.push({
                    name: 'spawnRestored',
                    doc: 'Whether this object came back from a save (`Levels.spawnRestore`) instead of being created from its entity.',
                    access: [APublic],
                    kind: FVar(macro :Bool, macro false),
                    meta: [{ name: ':keep', params: [], pos: pos }],
                    pos: pos
                });
                assigns.push(macro this.spawnRestored = restored);
            }
        }
        else if (assigns.length == 0) {
            // A class that extends one that implements `Spawn` and marks nothing: nothing to add
            return fields;
        }

        var body:Expr = direct ? macro $b{assigns} : macro {
            super._spawnContext(entity, level, restored);
            $b{assigns};
        };
        fields.push({
            name: '_spawnContext',
            access: direct ? [APublic] : [APublic, AOverride],
            kind: FFun({
                args: [
                    { name: 'entity', type: macro :ceramic.LevelEntity },
                    { name: 'level', type: macro :ceramic.Level },
                    { name: 'restored', type: macro :Bool }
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
