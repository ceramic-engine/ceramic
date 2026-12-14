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
            filling();
        namedConverter();
        enums();
        tables();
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
                type: 'ceramic.Quad',
                fields: { width: 10, height: 20 },
                components: {
                    hover: {
                        type: 'Hover',
                        fields: { scaleOver: 1.25, tint: '#FF8800', channel: 'blue', label: 'plain' }
                    },
                    plain: 'Hover',
                    glow: { type: 'game.GlowEffect', fields: { strength: 2.5, tint: '#00FF00' } },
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
                    check('components: color prop', hover.tint == ceramic.Color.fromRGB(0xFF, 0x88, 0x00));
                    check('components: schema enum prop', hover.channel == Channel.Blue);
                    check('components: text prop', hover.label == 'plain');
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
        // A table of a schema file: a Map in the class generated, filled like the one of a class written by hand
        check('table field starts empty', door.locks == null && door.notes == null);
        final doorType = Schema.type('schema.Door');
        check('table field of a generated class is a table', doorType.field('locks').kind == TABLE && doorType.field('locks').keyKind == INT && doorType.field('locks').valueKind == BOOL && doorType.field('notes').keyKind == STRING && doorType.field('notes').valueKind == STRING);
        final tabled:Door = Schema.create('schema.Door');
        Schema.fill(tabled, 'schema.Door', { locks: { '2': true, '5': false }, notes: { a: 'hello' } });
        Schema.fill(tabled, 'schema.Door', { channels: { left: 'Red', right: 'blue' } });
        check('table field of a generated class can hold values of an enum', doorType.field('channels').valueKind == ENUM && tabled.channels != null && tabled.channels.get('left') == schema.Channel.Red && tabled.channels.get('right') == schema.Channel.Blue);
        check('table field of a generated class is filled', tabled.locks != null && tabled.locks.get(2) == true && tabled.locks.get(5) == false && tabled.notes.get('a') == 'hello');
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

/// Objects filled from data

    function filling():Void {

        // An object of a type, from what a file writes for its fields
        final first:Generator = Schema.create('schema.Generator');
        final second:Generator = Schema.create('schema.Generator', { count: 9 });
        check('fill: created with the defaults of the class', first != null && first.count == 3 && second.count == 3);
        final objects:Map<String,Dynamic> = ['g1' => first, 'g2' => second];
        final context = new ceramic.SchemaContext();
        final asked:Array<String> = [];
        context.reference = (field, id) -> {
            asked.push(field.name + ':' + id);
            return objects.get(id);
        };
        final door:Door = Schema.create('schema.Door');
        var done = false;
        Schema.fill(door, 'schema.Door', {
            generators: ['g2', 'nope', 'g1'],
            screen: 'g1',
            key: 'COIN',
            spot: { x: 12, y: 34 },
            sign: { x: 16, y: 32, w: 8, h: 8 },
            anything: 'nope',
            unknown: 1
        }, context, null, () -> done = true);
        check('fill: done is called', done);
        check('fill: a reference is the object of its id', door.screen == first);
        check('fill: a list of references, in the order written, without the ids nothing has', door.generators.length == 2 && door.generators[0] == second && door.generators[1] == first);
        check('fill: an id nothing has gives nothing', door.anything == null && asked.indexOf('anything:nope') != -1);
        check('fill: a row of a collection is found by its id', door.key != null && door.key == Collections.collections.items.get('COIN'));
        check('fill: a point', door.spot != null && door.spot.x == 12 && door.spot.y == 34);
        check('fill: a tile, with the tileset of its field', door.sign != null && door.sign.tileset == 'Tiles' && door.sign.x == 16 && door.sign.width == 8);

        Schema.fill(first, 'schema.Generator', {
            channel: 'blue',
            delay: '1,5',
            count: '12',
            enabled: 'no',
            label: 42,
            tint: '#00FF80',
            steps: ([4, '5'] : Array<Dynamic>),
            limit: null
        });
        check('fill: an enum by its name, whatever the case', first.channel == Channel.Blue);
        check('fill: numbers and booleans written as texts', first.delay == 1.5 && first.count == 12 && first.enabled == false);
        check('fill: a text', first.label == '42');
        check('fill: a color', first.tint == Color.fromRGB(0x00, 0xFF, 0x80));
        check('fill: a list of numbers', first.steps.length == 2 && first.steps[1] == 5);
        check('fill: a field the data does not name keeps its value', first.note == null && second.count == 3);

        // Fields left as they are
        Schema.fill(second, 'schema.Generator', { count: 7, delay: 2 }, null, ['count']);
        check('fill: a field to skip', second.count == 3 && second.delay == 2);

        // What the data of an object points to
        final found:Array<String> = [];
        Schema.eachReference('schema.Door', { generators: ['a', 'b'], screen: 'c', key: 'KEY', anything: null }, (field, id) -> found.push(field.name + ':' + id));
        check('references: every id of the fields that point to objects', found.join(',') == 'generators:a,generators:b,screen:c');
        final ofComponents:Array<String> = [];
        Schema.eachComponentReference({ glow: 'game.GlowEffect', other: { type: 'Nope', fields: { x: 'y' } } }, (field, id) -> ofComponents.push(id));
        check('references: components that point to nothing', ofComponents.length == 0);

        check('fill: nothing to fill', { Schema.fill(null, 'schema.Door', {}); Schema.fill(door, 'Nope', {}); Schema.fill(door, 'schema.Door', null); true; });

    }

/// A converter named by a field

    function namedConverter():Void {

        ceramic.App.app.namedConverters.set('test-shout', new Shout());
        final lamp:game.Lamp.LampState = Schema.create('game.LampState');
        var done = false;
        Schema.fill(lamp, 'game.LampState', { motto: 'light', lost: 'given', power: 7 }, null, null, () -> done = true);
        check('convert: the field says the converter it wants', Schema.type('game.LampState').field('motto').convert == 'test-shout' && Schema.type('game.LampState').field('power').convert == null);
        check('convert: the converter named by the field makes its value', lamp.motto == 'LIGHT!' && done);
        check('convert: it is told the object and the field', Shout.lastField == 'motto' && Shout.lastInstance == lamp);
        check('convert: without the converter it names, the field is filled the way its type is', lamp.lost == 'given');
        check('convert: the other fields are filled as usual', lamp.power == 7);
        lamp.destroy();

    }

/// Enums

    function enums():Void {

        final type = Schema.type('game.Dial');
        check('enum: the three kinds are enums of the schema', type != null && type.field('mood').kind == ENUM && type.field('level').kind == ENUM && type.field('shape').kind == ENUM
            && type.field('level').target == 'game.Level' && type.field('shape').target == 'game.Shape');
        check('enum: an enum abstract over a number has its names', Schema.enumValues('game.Level') != null && Schema.enumValues('game.Level').join(',') == 'LOW,MEDIUM,HIGH');
        check('enum: an enum of Haxe has its values without argument', Schema.enumValues('game.Shape') != null && Schema.enumValues('game.Shape').join(',') == 'ROUND,SQUARE');
        check('enum: a name gives the number', Schema.enumActual('game.Level', 'HIGH') == 10 && Schema.enumActual('game.Level', 'medium') == 5 && Schema.enumActual('game.Level', 'nope') == null);
        check('enum: a name gives the value of the enum', Schema.enumActual('game.Shape', 'square') == game.Lamp.Shape.SQUARE);
        check('enum: an enum over a text is its name', Schema.enumActual('game.Mood', 'angry') == 'Angry');

        final dial:game.Lamp.Dial = Schema.create('game.Dial');
        Schema.fill(dial, 'game.Dial', { mood: 'Angry', level: 'high', shape: 'SQUARE', blending: 'add', align: 'center' });
        check('enum: a field is filled with the value its name stands for', dial.mood == game.Lamp.Mood.Angry && dial.level == game.Lamp.Level.HIGH && dial.shape == game.Lamp.Shape.SQUARE);
        // The enums of Ceramic are enums of the schema too
        check('enum: the blending of Ceramic, by name', Schema.enumValues('ceramic.Blending') != null && dial.blending == ceramic.Blending.ADD && type.field('blending').kind == ENUM);
        check('enum: the alignment of a text, by name', Schema.enumValues('ceramic.TextAlign') != null && dial.align == ceramic.TextAlign.CENTER && type.field('align').kind == ENUM);
        // A name the enum does not have leaves nothing
        final other:game.Lamp.Dial = Schema.create('game.Dial');
        Schema.fill(other, 'game.Dial', { level: 'medium' });
        check('enum: the other fields keep the value of the class', other.level == game.Lamp.Level.MEDIUM && other.shape == game.Lamp.Shape.ROUND && other.blending == ceramic.Blending.AUTO);

    }

/// Tables

    function tables():Void {

        final type = Schema.type('game.Chart');
        check('table: a Map of Haxe is a table, of the kinds of its keys and values', type != null && type.field('prices').kind == TABLE && type.field('prices').keyKind == STRING && type.field('prices').valueKind == INT && type.field('prices').tableType == null);
        check('table: a read only one and a StringMap too', type.field('labels').kind == TABLE && type.field('labels').valueKind == STRING && type.field('tints').kind == TABLE && type.field('tints').valueKind == COLOR);
        check('table: with keys that are numbers', type.field('ratios').kind == TABLE && type.field('ratios').keyKind == INT && type.field('ratios').valueKind == FLOAT);
        check('table: a type marked @table says what it is made of', type.field('flags').kind == TABLE && type.field('flags').keyKind == INT && type.field('flags').valueKind == BOOL && type.field('flags').tableType == 'ceramic.IntBoolMap');
        check('table: classes too, which are not references anymore', type.field('counts').kind == TABLE && type.field('counts').tableType == 'ceramic.IntIntMap' && type.field('weights').tableType == 'ceramic.IntFloatMap');
        check('table: a parameter of the type gives the kind of the values', type.field('names').kind == TABLE && type.field('names').valueKind == STRING && type.field('names').tableType == 'ceramic.IntMap<String>');
        check('table: values that are not plain are no table', type.field('lists').kind == OTHER);

        final chart:game.Lamp.Chart = Schema.create('game.Chart');
        var done = false;
        Schema.fill(chart, 'game.Chart', {
            prices: { sword: 12, shield: '40' },
            labels: { a: 'first', b: 'second' },
            ratios: { '3': 0.5, '7': 2 },
            tints: { warm: '#FF8800', cold: 255 },
            flags: { '3': true, '7': false },
            counts: { '1': 10, '2': 20 },
            weights: { '5': 1.5 },
            names: { '4': 'four' }
        }, null, null, () -> done = true);
        check('table: filled', done);
        check('table: a Map of texts to numbers, its values read as numbers', chart.prices != null && chart.prices.get('sword') == 12 && chart.prices.get('shield') == 40 && !chart.prices.exists('nope'));
        check('table: a Map of texts', chart.labels != null && chart.labels.get('a') == 'first' && chart.labels.get('b') == 'second');
        check('table: a Map with keys that are numbers', chart.ratios != null && chart.ratios.get(3) == 0.5 && chart.ratios.get(7) == 2.0);
        check('table: a color is read as one', chart.tints != null && chart.tints.get('warm') == 0xFF8800 && chart.tints.get('cold') == 255);
        check('table: an IntBoolMap, on an object that is no entity', chart.flags != null && chart.flags.get(3) && !chart.flags.get(7) && chart.flags.exists(7));
        check('table: an IntIntMap and an IntFloatMap', chart.counts != null && chart.counts.get(1) == 10 && chart.counts.get(2) == 20 && chart.weights != null && chart.weights.get(5) == 1.5);
        check('table: an IntMap of texts', chart.names != null && chart.names.get(4) == 'four');
        // And back to what a file writes
        final back:Dynamic = new ceramic.ConvertIntBoolMap().fieldToBasic(chart, 'flags', chart.flags);
        check('table: an IntBoolMap is written back', Reflect.field(back, '3') == true && Reflect.field(back, '7') == false);
        final counted:Dynamic = new ceramic.ConvertIntIntMap().fieldToBasic(chart, 'counts', chart.counts);
        check('table: an IntIntMap is written back', Reflect.field(counted, '1') == 10 && Reflect.field(counted, '2') == 20);
        // Values of an enum: written by name, held as what the enum is in the app
        check('table: values of an enum are a table', type.field('moods').kind == TABLE && type.field('moods').valueKind == ENUM && type.field('moods').valueField.target == 'game.Mood' && type.field('shapes').valueField.target == 'game.Shape');
        final byEnum:game.Lamp.Chart = Schema.create('game.Chart');
        Schema.fill(byEnum, 'game.Chart', {
            moods: { boss: 'Angry', guard: 'calm' },
            levels: { '1': 'HIGH', '2': 'low' },
            shapes: { a: 'SQUARE', b: 'round' },
            aligns: { title: 'center' }
        });
        check('table: values of an enum over a text', byEnum.moods != null && byEnum.moods.get('boss') == game.Lamp.Mood.Angry && byEnum.moods.get('guard') == game.Lamp.Mood.Calm);
        check('table: values of an enum over a number', byEnum.levels != null && byEnum.levels.get(1) == game.Lamp.Level.HIGH && byEnum.levels.get(2) == game.Lamp.Level.LOW);
        check('table: values of an enum of Haxe', byEnum.shapes != null && byEnum.shapes.get('a') == game.Lamp.Shape.SQUARE && byEnum.shapes.get('b') == game.Lamp.Shape.ROUND);
        check('table: values of an enum of Ceramic', byEnum.aligns != null && byEnum.aligns.get('title') == ceramic.TextAlign.CENTER);
        // Read by the code the way any map is
        var squares = 0;
        if (byEnum.shapes != null) for (key => shape in byEnum.shapes) if (shape == game.Lamp.Shape.SQUARE) squares++;
        check('table: a map of an enum of Haxe is walked like any other', squares == 1);
        // Nothing given: nothing set
        final empty:game.Lamp.Chart = Schema.create('game.Chart');
        Schema.fill(empty, 'game.Chart', { prices: null });
        check('table: no table, no map', empty.prices == null && empty.flags == null);

    }

/// Registry

    static function haxeTypeOf(type:String, field:String):String {

        final found = Schema.type(type) != null ? Schema.type(type).field(field) : null;
        return found != null ? found.haxeType : null;

    }

    function registry():Void {

        check('registry: type class', Schema.typeClass('schema.Generator') == Generator);
        check('registry: type with a custom class path', Schema.typeClass('game.model.DoorState') == DoorState);
        check('registry: unknown type', Schema.typeClass('Nope') == null);

        // Hand written classes marked `@schema`
        check('class: registered under the name of its @schema', Schema.typeClass('game.LampState') == game.Lamp.LampState);
        check('class: named by the path of its class', Schema.type('game.LampState') != null && Schema.type('game.LampState').name == 'game.LampState' && Schema.type('Lamp') == null);
        check('class: created by name', Std.isOfType(Schema.create('game.LampState'), game.Lamp.LampState));
        check('class: its @field fields in declaration order', [for (field in Schema.type('game.LampState').fields) field.name].join(',') == 'power,range,tint,mood,neighbours,source,channel,motto,lost');
        final lampSource = Schema.type('game.LampState').field('source');
        check('class: a field of a type of a schema file points to it by its name', lampSource != null && lampSource.kind == REF && lampSource.target == 'schema.Generator' && !lampSource.isArray);
        final lampChannel = Schema.type('game.LampState').field('channel');
        check('class: a field of an enum of a schema file names it', lampChannel != null && lampChannel.kind == ENUM && lampChannel.target == 'schema.Channel');
        final lampNeighbours = Schema.type('game.LampState').field('neighbours');
        check('class: a list of references is a list of the kind of its items', lampNeighbours != null && lampNeighbours.kind == REF && lampNeighbours.isArray && lampNeighbours.target == 'game.LampState');
        check('class: the kinds of plain fields', Schema.type('game.LampState').field('power').kind == FLOAT && Schema.type('game.LampState').field('range').kind == INT && Schema.type('game.LampState').field('tint').kind == COLOR);
        check('class: a field that is not marked is not one of the schema', haxeTypeOf('game.LampState', 'lit') == null);
        check('class: type of a Float field', haxeTypeOf('game.LampState', 'power') == 'Float');
        check('class: type of a Color field', haxeTypeOf('game.LampState', 'tint') == 'ceramic.Color');
        check('class: type of an array of references', haxeTypeOf('game.LampState', 'neighbours') == 'Array<game.LampState>');
        check('class: a class of the module that is not marked is not registered', Schema.type('game.LampHelper') == null);
        check('class: an enum abstract marked @schema', Schema.enumValues('game.Mood') != null && Schema.enumValues('game.Mood').join(',') == 'Calm,Angry');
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
        check('class in a schema file: type of a reference', haxeTypeOf('schema.Lantern', 'lamp') == 'game.LampState');
        check('class in a schema file: type of a list of references', haxeTypeOf('schema.Lantern', 'lamps') == 'Array<game.LampState>');
        check('class in a schema file: type of an enum', haxeTypeOf('schema.Lantern', 'mood') == 'game.Mood');

        // The types of a schema file tell their fields the same way
        check('registry: fields of a generated type', [for (field in Schema.type('schema.Door').fields) field.name].join(',') == 'generators,screen,key,spot,sign,locks,notes,channels,target,anything');
        check('registry: type of a point field', haxeTypeOf('schema.Door', 'spot') == 'ceramic.Point');
        check('registry: type of a tile field', haxeTypeOf('schema.Door', 'sign') == 'ceramic.SchemaTile');
        check('registry: type of a field of a generated type', haxeTypeOf('schema.Generator', 'delay') == 'Float');

        // What a schema file says of a type and of its fields is kept the same way
        final generator = Schema.type('schema.Generator');
        check('registry: what places a type of a schema file in a level', generator.editor != null && generator.editor.width == 16 && generator.editor.height == 16);
        check('registry: a type that says nothing of it has none', Schema.type('schema.Door').editor == null);
        final delay = generator.field('delay');
        check('registry: the default and the limits of a field', delay.kind == FLOAT && delay.hasDefault && delay.defaultValue == 0.4 && delay.min == 0 && delay.max == 5);
        check('registry: a field without default', !generator.field('note').hasDefault && generator.field('note').min == null);
        check('registry: the default of an enum, of a color and of a list', generator.field('channel').defaultValue == 'Red' && generator.field('tint').defaultValue == '#ff8800'
            && (generator.field('steps').defaultValue : Array<Dynamic>).length == 3 && generator.field('steps').isArray && generator.field('steps').kind == INT);
        check('registry: an optional field', generator.field('limit').optional && !generator.field('count').optional);
        final door = Schema.type('schema.Door');
        check('registry: a row of a collection', door.field('key').kind == ROW && door.field('key').target == 'items');
        check('registry: a reference to an object of any type', door.field('anything').kind == REF && door.field('anything').target == null && door.field('target').kind == REF);
        check('registry: a list of references of a generated type', door.field('generators').kind == REF && door.field('generators').isArray && door.field('generators').target == 'schema.Generator');
        check('registry: a point and a tile', door.field('spot').kind == POINT && door.field('sign').kind == TILE && door.field('sign').tileset == 'Tiles');
        check('registry: a type that is not a component', !door.isComponent);
        check('registry: no type of that name', Schema.type('Nope') == null && Schema.type(null) == null);

        final created:Dynamic = Schema.create('schema.Generator');
        check('registry: create', Std.isOfType(created, Generator) && (created : Generator).count == 3);
        check('registry: create unknown', Schema.create('Nope') == null);

        final values = Schema.enumValues('schema.Channel');
        check('registry: enum values', values != null && values.length == 3 && values[1] == 'Red');
        check('registry: enum value', Schema.enumValue('schema.Channel', 'Blue') == 'Blue');
        check('registry: enum value, other case', Schema.enumValue('schema.Channel', 'blue') == 'Blue');
        check('registry: enum value, unknown', Schema.enumValue('schema.Channel', 'Green') == null);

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

        // Its fields are filled by the schema, like the ones of any object created from a file
        check('collection: a color written as a text', key != null && key.tint == Color.fromRGB(0xFF, 0x88, 0x00));
        check('collection: a row points to a row, of a collection read with its own', key != null && key.upgrade != null && key.upgrade == items.get('COIN'));
        check('collection: a field that points to nothing', items.get('COIN') != null && items.get('COIN').upgrade == null && items.get('COIN').tint == null);
        // A row read from a CSV: every value is a text
        final fromCsv = new Item('CSV', 'From a CSV');
        fromCsv.setRawData({ price: '12', weight: '1,5', stackable: 'yes', rarity: 'RARE', tint: '', upgrade: 'KEY' });
        check('collection: texts read as numbers, booleans and enum values', fromCsv.price == 12 && fromCsv.weight == 1.5 && fromCsv.stackable == true && fromCsv.rarity == Rarity.rare);
        check('collection: an empty cell leaves the field as the class has it', fromCsv.tint == null && fromCsv.sizes != null && fromCsv.sizes.length == 0);
        check('collection: a row is found when asked for', fromCsv.upgrade == null && { fromCsv.resolveRows(); fromCsv.upgrade == key; });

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
                "enums": { "schema.Mode": { "values": ["Off", "On"] } },
                "types": {
                    "schema.Lamp": { "fields": {
                        "zeta": { "type": "Int" },
                        "alpha": { "type": "Enum", "enum": "schema.Mode" },
                        "mid": { "type": "String", "default": "a\\nb" }
                    } },
                    "demo.things.Shelf": { "fields": { "lamp": { "type": "Ref", "to": "schema.Lamp" } } }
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
        // The generated classes are marked like classes written by hand, and the compiler registers them from their real types
        check('generator: registry', types != null
            && types.indexOf('ceramic.macros.SchemaMacro.register(["schema.Mode", ') != -1
            && types.indexOf('"demo.things.Shelf"') != -1
            && types.indexOf('registerType(') == -1 && types.indexOf('registerEnum(') == -1);
        check('generator: a generated class is marked like a class written by hand', shelf != null && shelf.indexOf('@:keep\n@schema\nclass Shelf') != -1);
        check('generator: a generated enum is marked too', result.files.get('schema/Mode.hx') != null && result.files.get('schema/Mode.hx').indexOf('@schema\nenum abstract Mode') != -1);
        check('generator: a field is marked', shelf != null && shelf.indexOf('    @field\n    public var lamp:Null<schema.Lamp>;') != -1);
        final marked = GenerateSchema.generate([{ path: 'assets/demo.schema', content: '{ "types": { "schema.A": { "editor": { "width": 8, "height": 4 }, "fields": { "b": { "type": "Float", "default": 0.5, "min": 0, "max": 1 }, "r": { "type": "Ref" }, "k": { "type": "Row", "collection": "loot" } } }, "schema.Item": { "row": true } } }' }],
            [{ path: 'assets/loot.collection', content: '{ "type": "schema.Item", "rows": [] }' }]);
        final markedA = marked.files.get('schema/A.hx');
        check('generator: what places a type in a level is in its mark', markedA != null && markedA.indexOf('@schema({ editor: {"width":8,"height":4} })') != -1);
        check('generator: the default and the limits of a field are in its mark', markedA != null && markedA.indexOf('@field({"default": 0.5, "min": 0, "max": 1})') != -1);
        check('generator: a reference to an object of any type says it is one', markedA != null && markedA.indexOf('@field({"type": "Ref"})\n    public var r:Null<Any>;') != -1);
        check('generator: a row says its collection', markedA != null && markedA.indexOf('@field({"collection": "loot"})') != -1);

        // The modules that hold classes marked @schema are given to the macro after the generated ones
        final withClasses = GenerateSchema.generate([{ path: 'assets/demo.schema', content: '{ "types": { "schema.A": { "fields": { "b": { "type": "Int" } } } } }' }], null, ['game.Lamp']);
        final listed = withClasses.files.get('schema/SchemaTypes.hx');
        check('generator: modules of the classes', listed != null && listed.indexOf('ceramic.macros.SchemaMacro.register(["schema.A", "game.Lamp"]);') != -1
            && listed.indexOf('@:schemaModules("game.Lamp")') != -1);
        // A field that points to a name no schema file has: a class of the project, when it has some, found by the compiler
        final pointing = '{ "types": { "schema.A": { "fields": { "b": { "type": "Ref", "to": "game.LampState" }, "c": { "type": "Array", "of": { "type": "Ref", "to": "game.LampState" } }, "m": { "type": "Enum", "enum": "game.Mood", "default": "Angry" } } } } }';
        final toClasses = GenerateSchema.generate([{ path: 'assets/demo.schema', content: pointing }], null, ['game.Lamp']);
        final classA = toClasses.files.get('schema/A.hx');
        check('generator: a reference to a class is left to the compiler', toClasses.errors.length == 0 && classA != null
            && classA.indexOf('public var b:Null<ceramic.SchemaType<"game.LampState">>;') != -1
            && classA.indexOf('public var c:Array<ceramic.SchemaType<"game.LampState">> = [];') != -1
            && classA.indexOf('public var m:ceramic.SchemaType<"game.Mood"> = ceramic.macros.SchemaMacro.enumValue("game.Mood", "Angry");') != -1
            && classA.indexOf('c: { type: "Array<game.LampState>" }') != -1);
        final typesOfClasses = toClasses.files.get('schema/SchemaTypes.hx');
        check('generator: the modules are told to the compiler', typesOfClasses != null && typesOfClasses.indexOf('@:schemaModules("game.Lamp")\n@:keep\nclass SchemaTypes') != -1);
        // Without a class in the project, or when the names of the classes are known and it is not one, it is an error
        check('generator: a reference to nothing without classes', GenerateSchema.generate([{ path: 'assets/demo.schema', content: pointing }]).errors.length > 0);
        final known = GenerateSchema.generate([{ path: 'assets/demo.schema', content: pointing }], null, ['game.Lamp'], ['game.LampState']);
        check('generator: a reference to a name that is not a class', known.errors.length == 1 && known.errors[0].indexOf('unknown enum ("game.Mood")') != -1);
        // A project with classes and no schema file still gets its registry
        final onlyClasses = GenerateSchema.generate([], null, ['game.Lamp']);
        check('generator: classes without a schema file', onlyClasses.errors.length == 0 && onlyClasses.files.exists('schema/SchemaTypes.hx'));

        // Same input, same output
        final again = GenerateSchema.generate([{ path: 'assets/demo.schema', content: '{ "types": { "schema.A": { "fields": { "b": { "type": "Int" }, "a": { "type": "Int" } } } } }' }]);
        final again2 = GenerateSchema.generate([{ path: 'assets/demo.schema', content: '{ "types": { "schema.A": { "fields": { "b": { "type": "Int" }, "a": { "type": "Int" } } } } }' }]);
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
        expectError('errors: table without values', '{ "types": { "Door": { "fields": { "a": { "type": "Table" } } } } }', 'needs an "of"');
        expectError('errors: table of lists', '{ "types": { "Door": { "fields": { "a": { "type": "Table", "of": "Array" } } } } }', 'needs an "of"');
        expectError('errors: table with other keys', '{ "types": { "Door": { "fields": { "a": { "type": "Table", "key": "Float", "of": "Int" } } } } }', 'neither "String" nor "Int"');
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
        expectError('errors: class path', '{ "types": { "Game.door": {} } }', 'not a valid name');
        // A fragments file of a format of before is told apart, with why: the build stops on it
        check('fragments: the format of today', ceramic.FragmentsFormat.oldFormat('{ "menu": { "width": 1, "items": [{ "id": "a", "type": "ceramic.Quad", "fields": { "x": 1 } }], "tracks": [{ "entity": "a", "field": "x" }] } }') == null);
        check('fragments: entity and props', ceramic.FragmentsFormat.oldFormat('{ "menu": { "items": [{ "id": "a", "entity": "ceramic.Quad", "props": { "x": 1 } }] } }') != null
            && ceramic.FragmentsFormat.oldFormat('{ "menu": { "items": [{ "id": "a", "entity": "ceramic.Quad", "props": { "x": 1 } }] } }').indexOf('"entity"') != -1);
        check('fragments: props alone', ceramic.FragmentsFormat.oldFormat('{ "menu": { "items": [{ "id": "a", "type": "ceramic.Quad", "props": { "x": 1 } }] } }') != null);
        check('fragments: a schema block', ceramic.FragmentsFormat.oldFormat('{ "menu": { "schema": { "ceramic.Quad": { "x": "Float" } }, "items": [] } }') != null);
        check('fragments: the first format of the editor', ceramic.FragmentsFormat.oldFormat('{ "version": 1, "fragments": [] }') != null);
        check('fragments: not a fragments file', ceramic.FragmentsFormat.oldFormat('not json') == null && ceramic.FragmentsFormat.oldFormat('[1, 2]') == null);
        // A type without package is a class without package
        final rootType = GenerateSchema.generate([{ path: 'assets/a.schema', content: '{ "types": { "Door": { "fields": { "a": { "type": "Int" } } } } }' }]);
        check('generator: a class without package', rootType.errors.length == 0 && rootType.files.exists('Door.hx') && rootType.files.get('Door.hx').indexOf('package') == -1);

        // The same name in two files
        final result = GenerateSchema.generate([
            { path: 'assets/a.schema', content: '{ "types": { "Door": {} } }' },
            { path: 'assets/b.schema', content: '{ "enums": { "Door": ["A"] } }' }
        ]);
        check('errors: same name in two files', result.errors.length == 1 && result.errors[0].indexOf('already declared in assets/a.schema') != -1);

        // A row field resolved through a collection file
        final withRow = GenerateSchema.generate([{
            path: 'assets/a.schema',
            content: '{ "types": { "schema.Item": { "row": true }, "schema.Chest": { "fields": { "content": { "type": "Row", "collection": "loot" } } } } }'
        }], [{ path: 'assets/data/loot.collection', content: '{ "type": "schema.Item", "rows": [] }' }]);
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
        #if unity
        // (in Unity, the run of play mode ends when the app quits: see CeramicBatchMode)
        App.app.quit();
        #end

    }

}

/** A converter a field asks for by name: the text it is given, in capitals. */
class Shout implements ceramic.ConvertField<String,String> {

    public static var lastField:String = null;

    public static var lastInstance:Any = null;

    public function new() {}

    public function basicToField(instance:Any, field:String, assets:ceramic.Assets, basic:String, done:String->Void):Void {
        lastField = field;
        lastInstance = instance;
        done(basic != null ? basic.toUpperCase() + '!' : null);
    }

    public function fieldToBasic(instance:Any, field:String, value:String):String {
        return value;
    }

}
