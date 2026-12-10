#!/usr/bin/env python3
"""
Compares an LDtk project to the one that came back from a `.levels` file.

The numbers LDtk gives to definitions (uid) are not kept by a `.levels`
file, which gives new ones when it is exported: each number is replaced by
what it names before the two files are compared. What a `.levels` file
does not hold is left out: auto tiles (the rule engine computes them) and
the pixel data of tilesets (computed from their image).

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
diff(normalize(original, names(original)), normalize(back, names(back)), 'root', out)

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
