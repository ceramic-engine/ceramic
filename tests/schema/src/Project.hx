package;

import ceramic.App;
import ceramic.Color;
import ceramic.Entity;
import ceramic.FieldInfo;
import ceramic.Fragment;
import ceramic.FragmentData;
import ceramic.InitSettings;
import ceramic.Quad;
import ceramic.Schema;
import ceramic.SchemaData;
import ceramic.GenerateSchema;
import collections.Collections;
import game.model.DoorState;
import schema.Channel;
import schema.Door;
import schema.Generator;
import schema.Item;
import schema.Rarity;

/**
 * Checks of the shared schema (see `check.sh`): the classes generated from
 * `assets/game.schema` by the build, the registry filled at startup, a
 * collection read from `assets/items.collection`, and the errors reported
 * by the generator on invalid schemas.
 */
class Project extends Entity {

    var checks = 0;

    var failures = 0;

    function new(settings:InitSettings) {

        super();

        settings.targetWidth = 320;
        settings.targetHeight = 240;
        settings.collections = () -> new Collections();

        App.app.onceReady(this, ready);

    }

    function ready() {

        try {
            generatedDefaults();
            generatedFieldInfo();
            generatedModel();
            registry();
            collection();
            generatorOutput();
            generatorErrors();
        }
        catch (e:Dynamic) {
            fail('uncaught: $e');
        }

        // Last, because a fragment is ready later
        try {
            fragmentComponents(finish);
        }
        catch (e:Dynamic) {
            fail('uncaught: $e');
            finish();
        }

    }

/// Components in a fragment

    function fragmentComponents(done:()->Void):Void {

        // Classes created by name from fragment data
        final kept:Array<Dynamic> = [Quad, Hover];
        check('components: classes are available', kept.length == 2);

        final data:FragmentData = {
            id: 'components',
            data: {},
            width: 100,
            height: 100,
            components: {},
            items: [{
                id: 'QUAD',
                entity: 'ceramic.Quad',
                schema: { width: 'Float', height: 'Float' },
                props: { width: 10, height: 20 },
                components: {
                    hover: {
                        type: 'Hover',
                        schema: { scaleOver: 'Float', tint: 'ceramic.Color', channel: 'schema.Channel' },
                        props: { scaleOver: 1.25, tint: '#FF8800', channel: 'blue', label: 'plain' }
                    },
                    plain: 'Hover',
                    glow: { type: 'Glow', props: { strength: 2.5, tint: '#00FF00' } },
                    broken: { type: 'does.not.Exist' }
                }
            }]
        };

        final fragment = new Fragment();
        fragment.fragmentData = data;

        var timedOut = false;
        var finished = false;
        ceramic.Timer.delay(this, 5.0, () -> {
            if (finished) return;
            timedOut = true;
            fail('components: timed out');
            done();
        });

        final whenReady = () -> {
            if (timedOut) return;
            finished = true;
            try {
                final quad:Quad = cast fragment.get('QUAD');
                check('components: item', quad != null && quad.width == 10);
                final hover:Hover = quad != null ? cast quad.component('hover') : null;
                check('components: attached', hover != null);
                if (hover != null) {
                    check('components: bound to its entity', hover.bound && hover.visual == quad);
                    check('components: float prop', hover.scaleOver == 1.25);
                    check('components: prop through a converter', hover.tint == ceramic.Color.fromRGB(0xFF, 0x88, 0x00));
                    check('components: schema enum prop', hover.channel == Channel.Blue);
                    check('components: prop without a type', hover.label == 'plain');
                }
                // A component that is a type of the schema: named by its type, its fields typed by the registry
                final glow:game.Glow.GlowEffect = quad != null ? cast quad.component('glow') : null;
                check('components: a type of the schema written as a class', glow != null);
                if (glow != null) {
                    check('components: its float field', glow.strength == 2.5);
                    check('components: its color field, converted without a type in the file', glow.tint == ceramic.Color.fromRGB(0x00, 0xFF, 0x00));
                }
                final plain:Hover = quad != null ? cast quad.component('plain') : null;
                check('components: type given as a string', plain != null && plain.scaleOver == 1.0);
                check('components: unknown type is skipped', quad != null && quad.component('broken') == null);
            }
            catch (e:Dynamic) {
                fail('uncaught: $e');
            }
            fragment.destroy();
            done();
        };

        // A fragment without anything to load is ready at once
        if (fragment.ready) whenReady();
        else fragment.onceReady(this, whenReady);

    }

/// Generated classes

    function generatedDefaults():Void {

        final generator = new Generator();

        check('defaults: data class', Std.isOfType(generator, SchemaData));
        check('defaults: enum default', generator.channel == Channel.Red);
        check('defaults: enum without default is its first value', generator.fallback == Channel.White);
        check('defaults: optional enum', generator.maybe == null);
        check('defaults: float', generator.delay == 0.4);
        check('defaults: int', generator.count == 3);
        check('defaults: bool', generator.enabled == true);
        check('defaults: string with quotes and dollar', generator.label == 'say "hi" for $' + '5');
        check('defaults: string without default', generator.note == null);
        check('defaults: color', generator.tint == Color.fromRGB(0xFF, 0x88, 0x00));
        check('defaults: array', generator.steps.length == 3 && generator.steps[2] == 3);
        check('defaults: empty array', generator.tags != null && generator.tags.length == 0);
        check('defaults: optional int', generator.limit == null);

        // Each instance has its own arrays
        final other = new Generator();
        other.steps.push(4);
        check('defaults: arrays are not shared', generator.steps.length == 3);

        final door = new Door();
        check('point field starts empty', door.spot == null);
        door.spot = new ceramic.Point(12, 34);
        check('point field holds a point', door.spot.x == 12 && door.spot.y == 34);
        check('tile field starts empty', door.sign == null);
        door.sign = new ceramic.SchemaTile('Tiles', 16, 32, 16, 16);
        check('tile field holds a tile', door.sign.tileset == 'Tiles' && door.sign.y == 32 && door.sign.width == 16);
        check('reference by tags starts empty', door.target == null);
        door.anything = door;
        check('open reference holds anything', door.anything == door);
        check('defaults: array of references', door.generators != null && door.generators.length == 0);
        check('defaults: reference', door.screen == null);
        check('defaults: row', door.key == null);

        door.generators.push(generator);
        door.screen = other;
        check('references: typed', door.generators[0].count == 3 && door.screen.steps.length == 4);

    }

    function generatedFieldInfo():Void {

        final types = FieldInfo.types('schema.Generator');
        check('field info: enum', types.get('channel') == 'schema.Channel');
        check('field info: float', types.get('delay') == 'Float');
        check('field info: color', types.get('tint') == 'ceramic.Color');
        check('field info: array', types.get('steps') == 'Array<Int>');
        check('field info: optional keeps its type', types.get('limit') == 'Int');

        final doorTypes = FieldInfo.types('schema.Door');
        check('field info: reference', doorTypes.get('screen') == 'schema.Generator');
        check('field info: array of references', doorTypes.get('generators') == 'Array<schema.Generator>');
        check('field info: row', doorTypes.get('key') == 'schema.Item');

        final itemTypes = FieldInfo.types('schema.Item');
        check('field info: row class', itemTypes.get('price') == 'Int' && itemTypes.get('rarity') == 'schema.Rarity');
        check('field info: row inherits id', itemTypes.get('id') == 'String');

    }

    function generatedModel():Void {

        final state = new DoorState();
        check('model: is a tracker model', Std.isOfType(state, tracker.Model));
        check('model: default', state.opened == false && state.progress == 0 && state.cache == 0);

        // An observed field invalidates an autorun, a plain field does not
        var runs = 0;
        final autorun = state.autorun(() -> {
            runs++;
            var progress = state.progress;
        });
        state.progress = 0.5;
        App.app.flushImmediate();
        check('model: observed field', runs == 2);
        state.cache = 12;
        App.app.flushImmediate();
        check('model: untracked field', runs == 2);
        autorun.destroy();

        final types = FieldInfo.types('game.model.DoorState');
        check('model: field info', types.get('opened') == 'Bool' && types.get('progress') == 'Float');

        state.destroy();

    }

/// Registry

    function registry():Void {

        check('registry: type class', Schema.typeClass('Generator') == Generator);
        check('registry: type with a custom class path', Schema.typeClass('DoorState') == DoorState);
        check('registry: unknown type', Schema.typeClass('Nope') == null);

        // Hand written classes marked `@schema`
        check('class: registered under the name of its @schema', Schema.typeClass('Lamp') == game.Lamp.LampState);
        check('class: its name is found from its class', Schema.typeName('game.LampState') == 'Lamp');
        check('class: created by name', Std.isOfType(Schema.create('Lamp'), game.Lamp.LampState));
        check('class: its @field fields in declaration order', Schema.fieldNames('Lamp').join(',') == 'power,range,tint,mood,neighbours,source,channel');
        final lamp = Schema.typeDescription('Lamp');
        check('class: a field of a type of a schema file points to it by its name', lamp != null && lamp.indexOf('"source":{"type":"Ref","to":"Generator"') != -1);
        check('class: a field of an enum of a schema file names it', lamp != null && lamp.indexOf('"channel":{"type":"Enum","enum":"Channel"}') != -1);
        check('class: a field that is not marked is not one of the schema', Schema.fieldType('Lamp', 'lit') == null);
        check('class: type of a Float field', Schema.fieldType('Lamp', 'power') == 'Float');
        check('class: type of a Color field', Schema.fieldType('Lamp', 'tint') == 'ceramic.Color');
        check('class: type of an array of references', Schema.fieldType('Lamp', 'neighbours') == 'Array<game.LampState>');
        check('class: a class of the module that is not marked is not registered', Schema.typeName('game.LampHelper') == null);
        check('class: an enum abstract marked @schema', Schema.enumValues('Mood') != null && Schema.enumValues('Mood').join(',') == 'Calm,Angry');
        check('class: its name is found from its type', Schema.enumName('game.Mood') == 'Mood');
        // A type of a schema file whose fields point to classes written by hand: the compiler finds them by the name of their type
        final lantern = new schema.Lantern();
        final lit:game.Lamp.LampState = new game.Lamp.LampState();
        lantern.lamp = lit;
        lantern.lamps.push(lit);
        check('class in a schema file: a reference is typed by the class', lantern.lamp == lit && lantern.lamps.length == 1);
        check('class in a schema file: the default of an enum of a class', lantern.mood == game.Lamp.Mood.Angry);
        check('class in a schema file: an enum without default starts on its first value', lantern.first == game.Lamp.Mood.Calm);
        check('class in a schema file: an optional enum starts empty', lantern.maybe == null);
        check('class in a schema file: a list of values of an enum of a class', lantern.moods.length == 2 && lantern.moods[1] == game.Lamp.Mood.Angry);
        check('class in a schema file: type of a reference', Schema.fieldType('Lantern', 'lamp') == 'game.LampState');
        check('class in a schema file: type of a list of references', Schema.fieldType('Lantern', 'lamps') == 'Array<game.LampState>');
        check('class in a schema file: type of an enum', Schema.fieldType('Lantern', 'mood') == 'game.Mood');

        // The types of a schema file tell their fields the same way
        check('registry: fields of a generated type', Schema.fieldNames('Door').join(',') == 'generators,screen,key,spot,sign,target,anything');
        check('registry: type of a point field', Schema.fieldType('Door', 'spot') == 'ceramic.Point');
        check('registry: type of a tile field', Schema.fieldType('Door', 'sign') == 'ceramic.SchemaTile');
        check('registry: type of a field of a generated type', Schema.fieldType('Generator', 'delay') == 'Float');
        check('registry: type name', Schema.typeName('schema.Door') == 'Door');
        check('registry: type name of a custom class path', Schema.typeName('game.model.DoorState') == 'DoorState');

        final created:Dynamic = Schema.create('Generator');
        check('registry: create', Std.isOfType(created, Generator) && (created : Generator).count == 3);
        check('registry: create unknown', Schema.create('Nope') == null);

        final values = Schema.enumValues('Channel');
        check('registry: enum values', values != null && values.length == 3 && values[1] == 'Red');
        check('registry: enum name', Schema.enumName('schema.Channel') == 'Channel');
        check('registry: enum value', Schema.enumValue('Channel', 'Blue') == 'Blue');
        check('registry: enum value, other case', Schema.enumValue('Channel', 'blue') == 'Blue');
        check('registry: enum value, unknown', Schema.enumValue('Channel', 'Green') == null);

    }

/// Collection

    function collection():Void {

        final items = Collections.collections.items;
        check('collection: rows', items.length == 2);

        final key:Item = items.get('KEY');
        check('collection: by id', key != null && key.name == 'Key');
        check('collection: id constant', Collections.ITEMS.KEY == 'KEY' && Collections.ITEMS.COIN == 'COIN');
        if (key != null) {
            check('collection: int', key.price == 0);
            check('collection: default kept when absent', key.weight == 1.5);
            check('collection: enum', key.rarity == Rarity.rare);
            check('collection: bool', key.stackable == false);
            check('collection: array', key.sizes != null && key.sizes.length == 2 && key.sizes[1] == 2);
        }

        final coin:Item = items.get('COIN');
        check('collection: second row', coin != null && coin.price == 5 && coin.weight == 0.1);
        if (coin != null) {
            check('collection: enum, other case', coin.rarity == Rarity.common);
            check('collection: bool true', coin.stackable == true);
            check('collection: empty array', coin.sizes != null && coin.sizes.length == 0);
        }

    }

/// Generator

    function generatorOutput():Void {

        final result = GenerateSchema.generate([{
            path: 'assets/demo.schema',
            content: '{
                "enums": { "Mode": { "values": ["Off", "On"] } },
                "types": {
                    "Lamp": { "fields": {
                        "zeta": { "type": "Int" },
                        "alpha": { "type": "Enum", "enum": "Mode" },
                        "mid": { "type": "String", "default": "a\\nb" }
                    } },
                    "Shelf": { "as": "demo.things.Shelf", "fields": { "lamp": { "type": "Ref", "to": "Lamp" } } }
                }
            }'
        }]);

        check('generator: no error', result.errors.length == 0);
        check('generator: files', result.paths.join(',') == 'schema/Mode.hx,schema/Lamp.hx,demo/things/Shelf.hx,schema/SchemaTypes.hx');

        final lamp = result.files.get('schema/Lamp.hx');
        check('generator: package', lamp != null && lamp.indexOf('package schema;') == 0);
        check('generator: source named', lamp != null && lamp.indexOf('Generated from demo.schema') != -1);
        if (lamp != null) {
            final zeta = lamp.indexOf('var zeta');
            final alpha = lamp.indexOf('var alpha');
            final mid = lamp.indexOf('var mid');
            check('generator: fields keep the order of the schema', zeta != -1 && zeta < alpha && alpha < mid);
            check('generator: escaped string', lamp.indexOf('= "a\\nb";') != -1);
            check('generator: enum default', lamp.indexOf('alpha:schema.Mode = schema.Mode.Off;') != -1);
        }

        final shelf = result.files.get('demo/things/Shelf.hx');
        check('generator: custom package', shelf != null && shelf.indexOf('package demo.things;') == 0);
        check('generator: reference is nullable', shelf != null && shelf.indexOf('var lamp:Null<schema.Lamp>;') != -1);

        final types = result.files.get('schema/SchemaTypes.hx');
        check('generator: registry', types != null
            && types.indexOf('registerEnum("Mode", "schema.Mode", ["Off", "On"])') != -1
            && types.indexOf('registerType("Shelf", demo.things.Shelf, [') != -1
            // Without a class marked @schema, the macro that reads them is not called
            && types.indexOf('SchemaMacro') == -1);

        // The modules that hold classes marked @schema are given to the macro, with the names that are taken and their classes
        final withClasses = GenerateSchema.generate([{ path: 'assets/demo.schema', content: '{ "types": { "A": { "fields": { "b": { "type": "Int" } } } } }' }], null, ['game.Lamp']);
        final listed = withClasses.files.get('schema/SchemaTypes.hx');
        check('generator: modules of the classes', listed != null && listed.indexOf('ceramic.macros.SchemaMacro.register(["game.Lamp"], ["A"], ["schema.A"]);') != -1);
        // A field that points to a name no schema file has: a class of the project, when it has some, found by the compiler
        final pointing = '{ "types": { "A": { "fields": { "b": { "type": "Ref", "to": "Lamp" }, "c": { "type": "Array", "of": { "type": "Ref", "to": "Lamp" } }, "m": { "type": "Enum", "enum": "Mood", "default": "Angry" } } } } }';
        final toClasses = GenerateSchema.generate([{ path: 'assets/demo.schema', content: pointing }], null, ['game.Lamp']);
        final classA = toClasses.files.get('schema/A.hx');
        check('generator: a reference to a class is left to the compiler', toClasses.errors.length == 0 && classA != null
            && classA.indexOf('public var b:Null<ceramic.SchemaType<"Lamp">>;') != -1
            && classA.indexOf('public var c:Array<ceramic.SchemaType<"Lamp">> = [];') != -1
            && classA.indexOf('public var m:ceramic.SchemaType<"Mood"> = ceramic.macros.SchemaMacro.enumValue("Mood", "Angry");') != -1
            && classA.indexOf('c: { type: ceramic.macros.SchemaMacro.typeString("Array<%>", "Lamp") }') != -1);
        final typesOfClasses = toClasses.files.get('schema/SchemaTypes.hx');
        check('generator: the modules are told to the compiler', typesOfClasses != null && typesOfClasses.indexOf('@:schemaModules("game.Lamp")\n@:keep\nclass SchemaTypes') != -1);
        // Without a class in the project, or when the names of the classes are known and it is not one, it is an error
        check('generator: a reference to nothing without classes', GenerateSchema.generate([{ path: 'assets/demo.schema', content: pointing }]).errors.length > 0);
        final known = GenerateSchema.generate([{ path: 'assets/demo.schema', content: pointing }], null, ['game.Lamp'], ['Lamp']);
        check('generator: a reference to a name that is not a class', known.errors.length == 1 && known.errors[0].indexOf('unknown enum ("Mood")') != -1);
        // A project with classes and no schema file still gets its registry
        final onlyClasses = GenerateSchema.generate([], null, ['game.Lamp']);
        check('generator: classes without a schema file', onlyClasses.errors.length == 0 && onlyClasses.files.exists('schema/SchemaTypes.hx'));

        // Same input, same output
        final again = GenerateSchema.generate([{ path: 'assets/demo.schema', content: '{ "types": { "A": { "fields": { "b": { "type": "Int" }, "a": { "type": "Int" } } } } }' }]);
        final again2 = GenerateSchema.generate([{ path: 'assets/demo.schema', content: '{ "types": { "A": { "fields": { "b": { "type": "Int" }, "a": { "type": "Int" } } } } }' }]);
        check('generator: stable output', again.files.get('schema/A.hx') == again2.files.get('schema/A.hx'));

        // Nothing declared, nothing generated
        final empty = GenerateSchema.generate([{ path: 'assets/empty.schema', content: '{ "version": 1 }' }]);
        check('generator: empty schema', empty.errors.length == 0 && empty.paths.length == 0);

    }

    function generatorErrors():Void {

        expectError('errors: invalid JSON', '{ "types": { ', 'invalid JSON');
        expectError('errors: not an object', '[1, 2]', 'must be a JSON object');
        expectError('errors: type name', '{ "types": { "door": {} } }', 'not a valid name');
        expectError('errors: field name', '{ "types": { "Door": { "fields": { "class": { "type": "Int" } } } } }', 'not a valid identifier');
        expectError('errors: missing type', '{ "types": { "Door": { "fields": { "a": {} } } } }', 'needs a "type"');
        expectError('errors: unknown type', '{ "types": { "Door": { "fields": { "a": { "type": "Vector" } } } } }', 'unknown type');
        expectError('errors: unknown enum', '{ "types": { "Door": { "fields": { "a": { "type": "Enum", "enum": "Nope" } } } } }', 'unknown enum');
        expectError('errors: unknown reference', '{ "types": { "Door": { "fields": { "a": { "type": "Ref", "to": "Nope" } } } } }', 'unknown type');
        expectError('errors: unknown collection', '{ "types": { "Door": { "fields": { "a": { "type": "Row", "collection": "nope" } } } } }', 'unknown collection');
        expectError('errors: default of the wrong kind', '{ "types": { "Door": { "fields": { "a": { "type": "Int", "default": "x" } } } } }', 'default value');
        expectError('errors: float default on an int', '{ "types": { "Door": { "fields": { "a": { "type": "Int", "default": 1.5 } } } } }', 'default value');
        expectError('errors: enum default not in its values', '{ "enums": { "M": ["A"] }, "types": { "Door": { "fields": { "a": { "type": "Enum", "enum": "M", "default": "B" } } } } }', 'default value');
        expectError('errors: enum value', '{ "enums": { "M": ["not valid"] } }', 'not a valid identifier');
        expectError('errors: same enum value twice', '{ "enums": { "M": ["A", "A"] } }', 'twice');
        expectError('errors: array without items', '{ "types": { "Door": { "fields": { "a": { "type": "Array" } } } } }', 'needs an "of"');
        expectError('errors: model and row', '{ "types": { "Door": { "model": true, "row": true } } }', 'both');
        expectError('errors: class path', '{ "types": { "Door": { "as": "Game.door" } } }', 'not a valid class path');

        // The same name in two files
        final result = GenerateSchema.generate([
            { path: 'assets/a.schema', content: '{ "types": { "Door": {} } }' },
            { path: 'assets/b.schema', content: '{ "enums": { "Door": ["A"] } }' }
        ]);
        check('errors: same name in two files', result.errors.length == 1 && result.errors[0].indexOf('already declared in assets/a.schema') != -1);

        // A row field resolved through a collection file
        final withRow = GenerateSchema.generate([{
            path: 'assets/a.schema',
            content: '{ "types": { "Item": { "row": true }, "Chest": { "fields": { "content": { "type": "Row", "collection": "loot" } } } } }'
        }], [{ path: 'assets/data/loot.collection', content: '{ "type": "Item", "rows": [] }' }]);
        check('generator: row through its collection', withRow.errors.length == 0
            && withRow.files.get('schema/Chest.hx').indexOf('var content:Null<schema.Item>;') != -1);

    }

    function expectError(name:String, content:String, expected:String):Void {

        final result = GenerateSchema.generate([{ path: 'assets/bad.schema', content: content }]);
        var found = false;
        for (message in result.errors) {
            if (message.indexOf(expected) != -1) found = true;
        }
        check(name, found);
        if (!found) {
            App.app.logger.error('  errors were: ' + result.errors.join(' | '));
        }

    }

/// Helpers

    function check(name:String, ok:Bool):Void {

        checks++;
        if (!ok) fail(name);

    }

    function fail(name:String):Void {

        failures++;
        App.app.logger.error('FAILED $name');

    }

    function finish():Void {

        App.app.logger.info('schema: $checks checks, $failures failed');
        #if (headless && nodejs)
        js.Node.process.exit(failures == 0 ? 0 : 1);
        #end

    }

}
