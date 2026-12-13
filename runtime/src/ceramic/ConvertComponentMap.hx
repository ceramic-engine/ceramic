package ceramic;

import ceramic.Shortcuts.*;

import haxe.DynamicAccess;

using ceramic.Extensions;

/**
 * Converter for component map fields in fragments.
 *
 * Each entry of the map describes one component to create and attach:
 *
 * ```json
 * "components": {
 *     "hover": {
 *         "type": "Hover",
 *         "props": { "scaleOver": 1.2, "tint": "#FF0000" }
 *     }
 * }
 * ```
 *
 * - `type` is the name of a type of the schema (see `Schema`) or a class path.
 *   The class must implement `Component` and have a constructor without argument.
 * - `props` are assigned to the component. Their types come from the optional
 *   `schema` of the entry (field name to type), or from the field info of the
 *   class when it has some. A value whose type has a converter (a color, a
 *   texture...) goes through it, like the properties of a fragment item.
 *
 * An entry can also be a plain string, which is read as a `type` without props.
 *
 * @see ConvertField
 * @see Component
 * @see Fragment
 */
class ConvertComponentMap implements ConvertField<DynamicAccess<Dynamic>,Map<String,Component>> {

    /**
     * Create a new component map converter instance.
     */
    public function new() {}

    /**
     * Create the components described by the given map.
     *
     * @param instance The entity the components are created for
     * @param field The field name being converted
     * @param assets Assets instance, given to the converters of the props
     * @param basic Map of component names to their description
     * @param done Callback with the map of created components
     */
    public function basicToField(instance:Entity, field:String, assets:Assets, basic:DynamicAccess<Dynamic>, done:Map<String,Component>->Void):Void {

        if (basic == null) {
            done(null);
            return;
        }

        var value = new Map<String,Component>();

        // One more than the pending conversions, so that `done` cannot be
        // called before every entry has been walked through
        var pending = 1;
        var finished = false;
        function release() {
            pending--;
            if (pending == 0 && !finished) {
                finished = true;
                done(value);
            }
        }

        for (name in basic.keys()) {
            var entry:Dynamic = basic.get(name);
            if (entry == null) continue;

            var type:String = null;
            var props:DynamicAccess<Dynamic> = null;
            var types:DynamicAccess<String> = null;
            if (Std.isOfType(entry, String)) {
                type = entry;
            }
            else {
                type = entry.type;
                props = entry.props;
                types = entry.schema;
            }

            if (type == null) {
                log.warning('Component $name has no type');
                continue;
            }

            var componentClass:Class<Dynamic> = null;
            #if plugin_schema
            componentClass = Schema.typeClass(type);
            #end
            if (componentClass == null) {
                componentClass = Type.resolveClass(type);
            }
            if (componentClass == null) {
                log.warning('Component $name: unknown type $type');
                continue;
            }

            var created:Dynamic = Type.createInstance(componentClass, []);
            if (!Std.isOfType(created, Component) || !Std.isOfType(created, Entity)) {
                log.warning('Component $name: type $type is not a component');
                continue;
            }

            var component:Component = created;
            var componentEntity:Entity = created;
            // (by name: the interface only lets the name be read, which a target that checks it refuses to go around)
            Reflect.setField(created, 'initializerName', type);
            value.set(name, component);

            if (props != null) {
                var classPath = Type.getClassName(componentClass);
                var hasFieldInfo = Reflect.field(componentClass, '_fieldInfo') != null;

                for (prop in props.keys()) {
                    var propValue:Dynamic = props.get(prop);

                    var propType:String = types != null ? types.get(prop) : null;
                    #if plugin_schema
                    // A type of the schema tells the type of its fields by itself
                    if (propType == null) {
                        var schemaName = Schema.typeClass(type) != null ? type : Schema.typeName(classPath);
                        if (schemaName != null) {
                            var schemaField = Schema.type(schemaName).field(prop);
                            if (schemaField != null) propType = schemaField.haxeType;
                        }
                    }
                    #end
                    if (propType == null && hasFieldInfo) {
                        propType = FieldInfo.typeOf(classPath, prop);
                    }

                    var converter = propType != null ? app.converters.get(propType) : null;
                    if (converter != null) {
                        pending++;
                        converter.basicToField(componentEntity, prop, assets, propValue, function(converted:Dynamic) {
                            if (!componentEntity.destroyed) {
                                componentEntity.setProperty(prop, converted);
                            }
                            release();
                        });
                    }
                    else {
                        if (propType != null && Std.isOfType(propValue, String)) {
                            var enumName:String = null;
                            #if plugin_schema
                            enumName = Schema.enumName(propType);
                            #end
                            if (enumName != null) {
                                #if plugin_schema
                                propValue = Schema.enumValue(enumName, propValue);
                                #end
                            }
                            else {
                                var resolvedEnum = Type.resolveEnum(propType);
                                if (resolvedEnum != null) {
                                    var valueStr:String = propValue;
                                    for (constructName in Type.getEnumConstructs(resolvedEnum)) {
                                        if (constructName.toLowerCase() == valueStr.toLowerCase()) {
                                            propValue = Type.createEnum(resolvedEnum, constructName);
                                            break;
                                        }
                                    }
                                }
                            }
                        }
                        componentEntity.setProperty(prop, propValue);
                    }
                }
            }
        }

        release();

    }

    /**
     * Convert a map of components back to its description. Only the type
     * of each component is known from the instance: the props stay in the
     * data the components were created from.
     *
     * @param instance The entity containing the components
     * @param field The field name being converted
     * @param value Map of component names to Component instances
     * @return Map of component names to `{ type }`
     */
    public function fieldToBasic(instance:Entity, field:String, value:Map<String,Component>):DynamicAccess<Dynamic> {

        if (value == null) return null;

        var basic:DynamicAccess<Dynamic> = {};

        for (name in value.keys()) {
            var component = value.get(name);
            if (component != null && component.initializerName != null) {
                basic.set(name, { type: component.initializerName });
            }
        }

        return basic;

    }

}
