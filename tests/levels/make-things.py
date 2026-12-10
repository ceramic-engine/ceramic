#!/usr/bin/env python3
"""
Writes assets/things.levels from assets/caves.ldtk: the same project with a
second level and an entity layer, to check the objects created from entities.

Usage: python3 make-things.py
"""
import copy, json, os

here = os.path.dirname(os.path.abspath(__file__))
data = json.load(open(os.path.join(here, 'assets', 'caves.ldtk')))

LAYER_UID = 9001
FIELD_UID = [9200]

def field_def(identifier, kind, is_array=False):
    FIELD_UID[0] += 1
    return {'identifier': identifier, '__type': ('Array<%s>' % kind) if is_array else kind, 'uid': FIELD_UID[0], 'isArray': is_array, 'type': 'F_' + kind}

def entity_def(identifier, uid, fields, pivot=(0, 0)):
    return {'identifier': identifier, 'uid': uid, 'tags': [], 'width': 16, 'height': 16, 'color': '#FFCC00', 'renderMode': 'Rectangle',
            'tileRenderMode': 'FitInside', 'tilesetId': None, 'tileRect': None, 'nineSliceBorders': [], 'pivotX': pivot[0], 'pivotY': pivot[1],
            'fieldDefs': fields}

lamp = entity_def('Lamp', 9101, [field_def('power', 'Float'), field_def('range', 'Int'), field_def('tint', 'Color'), field_def('label', 'String'),
                                 field_def('neighbours', 'EntityRef', True), field_def('keeper', 'EntityRef'), field_def('unknownToTheClass', 'Int')])
keeper = entity_def('Keeper', 9102, [field_def('name', 'String'), field_def('age', 'Int')])
marker = entity_def('Marker', 9103, [field_def('speed', 'Float')], pivot=(0.5, 1))
# No class of the game is named after it: it stays data
ghost = entity_def('Ghost', 9104, [])
data['defs']['entities'] = [lamp, keeper, marker, ghost]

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
        fields.append({'__identifier': fdef['identifier'], '__type': fdef['__type'], '__value': values[fdef['identifier']], '__tile': None,
                       'defUid': fdef['uid'], 'realEditorValues': []})
    return {'__identifier': definition['identifier'], '__grid': [col, row], '__pivot': [definition['pivotX'], definition['pivotY']], '__tags': [],
            '__tile': None, '__smartColor': '#FFCC00', 'iid': iid, 'width': 16, 'height': 16, 'defUid': definition['uid'], 'px': [col * 8, row * 8],
            'fieldInstances': fields, '__worldX': level['worldX'] + col * 8, '__worldY': level['worldY'] + row * 8}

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
KEEPER, MARKER, GHOST = ['0b000000-0000-11ee-0000-00000000000%d' % n for n in (1, 2, 3)]

entity_layer(first, L1, [
    entity(lamp, LAMP_A, 4, 6, {'power': 3.5, 'range': 7, 'tint': '#FF8800', 'label': 'first', 'unknownToTheClass': 1,
                                'neighbours': [ref(LAMP_B, first, L1), ref(LAMP_C, second, L2)], 'keeper': ref(KEEPER, second, L2)}, first, L1),
    entity(lamp, LAMP_B, 10, 6, {'label': 'second', 'neighbours': [ref(LAMP_A, first, L1)]}, first, L1),
    entity(marker, MARKER, 12, 20, {'speed': 2.0}, first, L1),
    entity(ghost, GHOST, 1, 1, {}, first, L1),
])
entity_layer(second, L2, [
    entity(lamp, LAMP_C, 2, 2, {'label': 'third', 'power': 9.0}, second, L2),
    entity(keeper, KEEPER, 5, 5, {'name': 'Ada', 'age': 40}, second, L2),
])

# What makes the file a `.levels` file: the version of the format
data['levelsVersion'] = 1
json.dump(data, open(os.path.join(here, 'assets', 'things.levels'), 'w'), indent='\t')
print('assets/things.levels written')
