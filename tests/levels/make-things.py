#!/usr/bin/env python3
"""
Writes the .levels files of the test from assets/caves.ldtk:

- assets/caves.levels, the same project;
- assets/things.levels, the same project with a second level and an entity
  layer, to check the objects created from entities. The second level is in
  a file of its own, assets/things/Second.level.

Usage: python3 make-things.py
"""
import copy, json, os, subprocess

here = os.path.dirname(os.path.abspath(__file__))
data = json.load(open(os.path.join(here, 'assets', 'caves.ldtk')))

LAYER_UID = 9001
# The tileset of the project: a field of a lamp names a tile of it
TILESET_UID = data['defs']['tilesets'][0]['uid']
FIELD_UID = [9200]

def field_def(identifier, kind, is_array=False, tileset=None):
    FIELD_UID[0] += 1
    made = {'identifier': identifier, '__type': ('Array<%s>' % kind) if is_array else kind, 'uid': FIELD_UID[0], 'isArray': is_array, 'type': 'F_' + kind}
    if tileset is not None:
        made['tilesetUid'] = tileset
    return made

def entity_def(identifier, uid, fields, pivot=(0, 0)):
    return {'identifier': identifier, 'uid': uid, 'tags': [], 'width': 16, 'height': 16, 'color': '#FFCC00', 'renderMode': 'Rectangle',
            'tileRenderMode': 'FitInside', 'tilesetId': None, 'tileRect': None, 'nineSliceBorders': [], 'pivotX': pivot[0], 'pivotY': pivot[1],
            'fieldDefs': fields}

lamp = entity_def('Lamp', 9101, [field_def('power', 'Float'), field_def('range', 'Int'), field_def('tint', 'Color'), field_def('label', 'String'),
                                 field_def('neighbours', 'EntityRef', True), field_def('keeper', 'EntityRef'), field_def('unknownToTheClass', 'Int'),
                                 field_def('spot', 'Point'), field_def('sign', 'Tile', tileset=TILESET_UID)])
keeper = entity_def('Keeper', 9102, [field_def('name', 'String'), field_def('age', 'Int')])
marker = entity_def('Marker', 9103, [field_def('speed', 'Float')], pivot=(0.5, 1))
# No class of the game is named after it: it stays data
ghost = entity_def('Ghost', 9104, [])
# A model of the game that is saved: what comes back from a save is given back to its entity
chest = entity_def('Chest', 9105, [field_def('gold', 'Int'), field_def('label', 'String'), field_def('price', 'Int'), field_def('note', 'String')])
data['defs']['entities'] = [lamp, keeper, marker, ghost, chest]

layer_def = copy.deepcopy(data['defs']['layers'][0])
layer_def.update({'__type': 'Entities', 'type': 'Entities', 'identifier': 'Things', 'uid': LAYER_UID, 'tilesetDefUid': None, 'autoRuleGroups': [],
                  'intGridValues': [], 'intGridValuesGroups': [], 'autoSourceLayerDefUid': None})
data['defs']['layers'].insert(0, layer_def)

first = data['levels'][0]
second = copy.deepcopy(first)
second.update({'identifier': 'Second', 'iid': '5ec0d000-0000-11ee-0000-000000000002', 'uid': first['uid'] + 1000, 'worldX': first['worldX'] + first['pxWid']})
for index, instance in enumerate(second['layerInstances']):
    instance['iid'] = '5ec0d000-0000-11ee-0000-0000000001%02d' % index
    instance['levelId'] = second['uid']
data['levels'].append(second)

def entity(definition, iid, col, row, values, level, layer_iid):
    fields = []
    for fdef in definition['fieldDefs']:
        if fdef['identifier'] not in values:
            continue
        value = values[fdef['identifier']]
        fields.append({'__identifier': fdef['identifier'], '__type': fdef['__type'], '__value': value, '__tile': None,
                       'defUid': fdef['uid'], 'realEditorValues': [entered(fdef, item) for item in (value if fdef['isArray'] else [value])]})
    # As LDtk places it: the pivot of the entity inside its cell
    px = col * 8 + round(definition['pivotX'] * 8)
    py = row * 8 + round(definition['pivotY'] * 8)
    return {'__identifier': definition['identifier'], '__grid': [col, row], '__pivot': [definition['pivotX'], definition['pivotY']], '__tags': [],
            '__tile': None, '__smartColor': '#FFCC00', 'iid': iid, 'width': 16, 'height': 16, 'defUid': definition['uid'], 'px': [px, py],
            'fieldInstances': fields, '__worldX': level['worldX'] + px, '__worldY': level['worldY'] + py}

def entered(fdef, value):
    # What LDtk keeps of a value someone typed
    kind = fdef['type']
    if kind == 'F_Int':
        return {'id': 'V_Int', 'params': [value]}
    if kind == 'F_Float':
        return {'id': 'V_Float', 'params': [value]}
    if kind == 'F_Color':
        return {'id': 'V_Int', 'params': [int(value[1:], 16)]}
    if kind == 'F_EntityRef':
        return {'id': 'V_String', 'params': [value['entityIid']]}
    if kind == 'F_Point':
        return {'id': 'V_String', 'params': ['%d,%d' % (value['cx'], value['cy'])]}
    if kind == 'F_Tile':
        return {'id': 'V_String', 'params': ['%d,%d,%d,%d' % (value['x'], value['y'], value['w'], value['h'])]}
    return {'id': 'V_String', 'params': [value]}

def ref(iid, level, layer_iid):
    return {'entityIid': iid, 'layerIid': layer_iid, 'levelIid': level['iid'], 'worldIid': data['iid']}

def entity_layer(level, iid, entities):
    instance = copy.deepcopy(level['layerInstances'][0])
    instance.update({'__identifier': 'Things', '__type': 'Entities', '__tilesetDefUid': None, '__tilesetRelPath': None, 'iid': iid,
                     'layerDefUid': LAYER_UID, 'intGridCsv': [], 'autoLayerTiles': [], 'gridTiles': [], 'optionalRules': [], 'entityInstances': entities})
    level['layerInstances'].insert(0, instance)

L1 = 'ee000000-0000-11ee-0000-0000000000a1'
L2 = 'ee000000-0000-11ee-0000-0000000000a2'
LAMP_A, LAMP_B, LAMP_C = ['1a000000-0000-11ee-0000-00000000000%d' % n for n in (1, 2, 3)]
KEEPER, MARKER, GHOST, CHEST = ['0b000000-0000-11ee-0000-00000000000%d' % n for n in (1, 2, 3, 4)]

entity_layer(first, L1, [
    entity(lamp, LAMP_A, 4, 6, {'power': 3.5, 'range': 7, 'tint': '#FF8800', 'label': 'first', 'unknownToTheClass': 1,
                                'neighbours': [ref(LAMP_B, first, L1), ref(LAMP_C, second, L2)], 'keeper': ref(KEEPER, second, L2),
                                'spot': {'cx': 4, 'cy': 6}, 'sign': {'tilesetUid': TILESET_UID, 'x': 16, 'y': 24, 'w': 8, 'h': 8}}, first, L1),
    entity(lamp, LAMP_B, 10, 6, {'label': 'second', 'neighbours': [ref(LAMP_A, first, L1)]}, first, L1),
    entity(marker, MARKER, 12, 20, {'speed': 2.0}, first, L1),
    entity(ghost, GHOST, 1, 1, {}, first, L1),
    entity(chest, CHEST, 20, 12, {'gold': 30, 'label': 'treasure', 'price': 5, 'note': 'from the level'}, first, L1),
])
entity_layer(second, L2, [
    entity(lamp, LAMP_C, 2, 2, {'label': 'third', 'power': 9.0}, second, L2),
    entity(keeper, KEEPER, 5, 5, {'name': 'Ada', 'age': 40}, second, L2),
])

# The LDtk project is written apart, then converted
tools = os.path.join(here, '..', 'levels-format')
assets = os.path.join(here, 'assets')

def convert(source, name, *external):
    subprocess.run(['haxe', 'build.hxml', '--run', 'ToLevels', source, os.path.join(assets, name)] + list(external), cwd=tools, check=True, timeout=120)

out = os.path.join(here, 'out')
os.makedirs(out, exist_ok=True)
things = os.path.join(out, 'things.ldtk')
json.dump(data, open(things, 'w'), indent='\t')
convert(os.path.join(assets, 'caves.ldtk'), 'caves.levels')
convert(things, 'things.levels', 'Second')

# caves.levels keeps the keys files had before the anchors were named so (pivotX, pivotY): such a file must still be read the same
caves = os.path.join(assets, 'caves.levels')
old = open(caves).read().replace('"anchorX"', '"pivotX"').replace('"anchorY"', '"pivotY"')
open(caves, 'w').write(old)

# A point of a levels file is in pixels: LDtk only knows cells, so the one of the first lamp is moved off the grid by hand
path = os.path.join(assets, 'things.levels')
text = open(path).read()
on_grid = '"spot": { "x": 32, "y": 48 }'
assert text.count(on_grid) == 1, 'the point of the first lamp was not found as LDtk gives it'
text = text.replace(on_grid, '"spot": { "x": 37, "y": 53 }')
# An entity can attach components to its object, the way an item of a fragment does: LDtk has no such thing
plain = '"type": "Marker", "x": 100, "y": 168, "fields": { "speed": 2 } }'
assert text.count(plain) == 1, 'the marker was not found as the conversion writes it'
text = text.replace(plain, '"type": "Marker", "x": 100, "y": 168, "fields": { "speed": 2 }, "components": { "bob": { "type": "Bob", "props": { "height": 4 } } } }')
# An entity of a type the file does not describe: a class of the game, which says by itself how it is placed
BEACON = '0b000000-0000-11ee-0000-000000000005'
chest_line = [line for line in text.split('\n') if CHEST in line and '"type": "Chest"' in line]
assert len(chest_line) == 1, 'the chest was not found as the conversion writes it'
indent = chest_line[0][:len(chest_line[0]) - len(chest_line[0].lstrip())]
ended = chest_line[0].rstrip().endswith(',')
beacon = indent + '{ "id": "%s", "type": "Beacon", "x": 36, "y": 60, "fields": { "power": 99, "blink": "Fast" } }' % BEACON
# And one of a type of a schema file of the project (assets/game.schema), which the build makes a class of
CRATE = '0b000000-0000-11ee-0000-000000000006'
crate = indent + '{ "id": "%s", "type": "Crate", "x": 60, "y": 60, "fields": { "weight": 50 } }' % CRATE
text = text.replace(chest_line[0], (chest_line[0] if ended else chest_line[0] + ',') + '\n' + beacon + ',\n' + crate + (',' if ended else ''))
open(path, 'w').write(text)
