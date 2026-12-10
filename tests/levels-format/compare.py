#!/usr/bin/env python3
"""
Compares an LDtk project to the one that came back from a `.levels` file.

The numbers LDtk gives to definitions (uid) are not kept by a `.levels`
file, which gives new ones when it is exported: each number is replaced by
what it names before the two files are compared. What a `.levels` file
does not hold is left out: auto tiles (the rule engine computes them), the
pixel data of tilesets (computed from their image), and the settings of
the LDtk app it does not keep (see DROPPED).

Usage: compare.py <original.ldtk> <back.ldtk>
"""
import json, sys

UID_KEYS = {'uid', 'defUid', 'layerDefUid', 'tilesetDefUid', '__tilesetDefUid', 'tilesetUid', 'tilesetId',
            'autoSourceLayerDefUid', 'levelId', 'allowedRefsEntityUid', 'iconTilesetUid', 'tagsSourceEnumUid',
            'overrideTilesetUid', 'biomeFieldUid', 'intGridSourceLayerDefUid', 'autoTilesKilledByOtherLayerUid'}

def names(data):
    """What each number of the file names."""
    out = {}
    defs = data['defs']
    for t in defs['tilesets']: out[t['uid']] = 'tileset:' + t['identifier']
    for e in defs['enums'] + defs.get('externalEnums', []): out[e['uid']] = 'enum:' + e['identifier']
    for e in defs['entities']:
        out[e['uid']] = 'entity:' + e['identifier']
        for f in e['fieldDefs']: out[f['uid']] = 'field:' + e['identifier'] + '.' + f['identifier']
    for f in defs['levelFields']: out[f['uid']] = 'field:.' + f['identifier']
    for l in defs['layers']:
        out[l['uid']] = 'layer:' + l['identifier']
        for gi, g in enumerate(l['autoRuleGroups']):
            out[g['uid']] = 'group:%s#%d' % (l['identifier'], gi)
            for ri, r in enumerate(g['rules']): out[r['uid']] = 'rule:%s#%d#%d' % (l['identifier'], gi, ri)
    for level in all_levels(data): out[level['uid']] = 'level:' + level['iid']
    return out

def all_levels(data):
    worlds = data.get('worlds') or []
    return [l for w in worlds for l in w['levels']] if worlds else data['levels']

def normalize(value, table, key=None):
    if isinstance(value, dict):
        out = {}
        for k, v in value.items():
            if k in ('autoLayerTiles', 'cachedPixelData', 'nextUid', 'appBuildId', 'jsonVersion', '__header__'): continue
            # Needs the size of the image of the background: left to the app that draws it
            if k == '__bgPos': continue
            # Numbers of groups of values, inside a layer: not the ones of definitions
            if k == 'intGridValuesGroups':
                out[k] = v
                continue
            if k == 'realEditorValues' and v == [None]: v = []
            if k == 'gridTiles': v = sorted(v, key=lambda t: (t['px'][1], t['px'][0]))
            out[k] = normalize(v, table, k)
        return out
    if isinstance(value, list):
        if key == 'optionalRules': return sorted(table.get(v, v) for v in value)
        return [normalize(v, table, key) for v in value]
    if key in UID_KEYS and isinstance(value, int) and not isinstance(value, bool):
        return table.get(value, 'unknown:%d' % value)
    if key == 'type' and isinstance(value, str) and value.startswith('F_Enum('):
        return 'F_Enum(%s)' % table.get(int(value[7:-1]), value)
    return value

# What a `.levels` file does not keep of LDtk, by kind of object: an export gives it the default of LDtk
DROPPED = {
    'root': ['appBuildId', 'identifierStyle', 'defaultPivotX', 'defaultPivotY', 'defaultEntityWidth', 'defaultEntityHeight',
             'bgColor', 'minifyJson', 'jsonStyle', 'exportTiled', 'simplifiedExport', 'imageExportMode', 'exportLevelBg',
             'pngFilePattern', 'backupOnSave', 'backupLimit', 'backupRelPath', 'levelNamePattern', 'tutorialDesc',
             'customCommands', 'flags'],
    'tileset': ['embedAtlas', 'tags', 'savedSelections'],
    'layer': ['guideGridWid', 'guideGridHei', 'guideColor', 'guideOpacity', 'hideFieldsWhenInactive', 'canSelectWhenInactive',
              'uiFilterTags', 'useAsyncRender'],
    'group': ['usesWizard'],
    'rule': ['invalidated'],
    'level': ['useAutoIdentifier'],
}

def forget(data, like):
    """Takes out of a project what a `.levels` file does not keep. `like` is the original: what it had decides some cases."""
    def drop(item, kind):
        for key in DROPPED[kind]: item.pop(key, None)
    drop(data, 'root')
    # The id of the world of a project that has several is not kept
    if like.get('worlds'): data.pop('dummyWorldIid', None)
    embedded = [bool(t.get('embedAtlas')) for t in like['defs']['tilesets']]
    for i, tileset in enumerate(data['defs']['tilesets']):
        # A tileset drawn from the icons of LDtk comes back without image, so without tiles
        if i < len(embedded) and embedded[i]:
            tileset.pop('__cWid', None)
            tileset.pop('__cHei', None)
        drop(tileset, 'tileset')
    made = set()
    for layer in data['defs']['layers']:
        drop(layer, 'layer')
        if layer.get('intGridSourceLayerDefUid') is not None: made.add(layer['uid'])
        for group in layer['autoRuleGroups']:
            drop(group, 'group')
            for rule in group['rules']: drop(rule, 'rule')
    multilines = 'UseMultilinesType' in (like.get('flags') or [])
    old_toc = 'ExportOldTableOfContentData' in (like.get('flags') or [])
    text_fields = set()
    for owner in data['defs']['entities'] + [{'fieldDefs': data['defs']['levelFields']}]:
        for field in owner['fieldDefs']:
            if field['type'] == 'F_Text':
                text_fields.add(field['uid'])
                # LDtk now says Multilines for a text of several lines: an older project said String
                if not multilines: field['__type'] = field['__type'].replace('String', 'Multilines')
    if not old_toc:
        pass
    else:
        for entry in data.get('toc') or []: entry.pop('instances', None)
    for level in all_levels(data):
        drop(level, 'level')
        for instance in level.get('fieldInstances') or []:
            if instance['defUid'] in text_fields and not multilines: instance['__type'] = instance['__type'].replace('String', 'Multilines')
        for layer in level.get('layerInstances') or []:
            for entity in layer.get('entityInstances') or []:
                for instance in entity.get('fieldInstances') or []:
                    if instance['defUid'] in text_fields and not multilines: instance['__type'] = instance['__type'].replace('String', 'Multilines')
    return data

def diff(a, b, path, out):
    if len(out) >= 40: return
    if isinstance(a, dict) and isinstance(b, dict):
        for k in a:
            if k not in b: out.append('%s.%s: missing in the file that came back' % (path, k))
            else: diff(a[k], b[k], path + '.' + k, out)
        for k in b:
            if k not in a: added.append('%s.%s' % (path, k))
    elif isinstance(a, list) and isinstance(b, list):
        if len(a) != len(b): out.append('%s: %d items, %d came back' % (path, len(a), len(b)))
        for i in range(min(len(a), len(b))): diff(a[i], b[i], '%s[%d]' % (path, i), out)
    elif a != b or type(a) is bool and type(b) is not bool:
        out.append('%s: %s, came back as %s' % (path, json.dumps(a)[:80], json.dumps(b)[:80]))

def key_order(a, b, path, out):
    """Keys come back in the order LDtk writes them."""
    if isinstance(a, dict) and isinstance(b, dict):
        ka = [k for k in a if k in b]
        kb = [k for k in b if k in a]
        if ka != kb and len(out) < 10: out.append('%s: keys in another order' % path)
        for k in ka: key_order(a[k], b[k], path + '.' + k, out)
    elif isinstance(a, list) and isinstance(b, list):
        for i in range(min(len(a), len(b), 3)): key_order(a[i], b[i], '%s[%d]' % (path, i), out)

# Keys an older version of LDtk did not write come back with their default: counted, not a difference
added = []

original = json.load(open(sys.argv[1]))
back = json.load(open(sys.argv[2]))
out = []
kept = json.loads(json.dumps(original))
diff(normalize(forget(kept, original), names(original)), normalize(forget(json.loads(json.dumps(back)), original), names(back)), 'root', out)

def rule_uids(data):
    return [r['uid'] for l in data['defs']['layers'] for g in l['autoRuleGroups'] for r in g['rules']]

# The random draws of a rule start from its uid: it is the one number that has to come back
if rule_uids(original) != rule_uids(back): out.append('root.defs.layers: the uids of the rules changed')
def everything(value):
    # The groups of values of a layer are numbered inside the layer
    if isinstance(value, dict): return [value] + [x for k, v in value.items() if k != 'intGridValuesGroups' for x in everything(v)]
    if isinstance(value, list): return [x for v in value for x in everything(v)]
    return []
taken = [v['uid'] for v in everything(back['defs']) if isinstance(v, dict) and isinstance(v.get('uid'), int)] + [l['uid'] for l in all_levels(back)]
if len(taken) != len(set(taken)): out.append('root: the same uid is given twice in the file that came back')

order = []
# Older versions of LDtk wrote their keys in another order
# A project with a file per level comes back in one file: its levels are compared elsewhere
current = original.get('jsonVersion', '').startswith('1.5') and not original.get('externalLevels')
if original.get('jsonVersion') == back.get('jsonVersion'): key_order(original, back, 'root', order)
for line in out + order: print('  ' + line)
print('levels-format: %s (LDtk %s), %d differences, %d orders of keys, %d keys added' % (sys.argv[1].split('/')[-1], original.get('jsonVersion'), len(out), len(order), len(added)))
# A file of an older LDtk comes back in the shape of the current one: told, not judged
sys.exit(1 if current and (out or order) else 0)
