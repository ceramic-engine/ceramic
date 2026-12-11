#!/usr/bin/env node
//
// Updates the Lucide icons of this plugin from the sources of Lucide.
//
// It downloads the archive of a version of Lucide (the current one when no
// version is given), reads the SVG file and the description of every icon,
// and writes again:
//
//   resources/pack/lucide.txt              every icon in one text file
//   runtime/src/ceramic/LucideIcon.hx      a name for each icon, to use in code
//   runtime/src/ceramic/LucideEmbedded.hx  the same content as the pack, in the code (define lucide_embedded)
//   LICENSE-LUCIDE.txt                     the license of Lucide
//
// Nothing of Lucide is run: its files are read as data.
//
// Usage: node plugins/lucide/tools/update.js [version] [--work <dir>]
//   version       a version of Lucide (1.89.0). Default: the last one published on npm.
//   --work <dir>  where the archive is downloaded and unpacked. Default: a new
//                 folder of the temporary files of the system. It is left
//                 in place: delete it yourself when you are done.
//
// It needs `tar` and a network access to registry.npmjs.org and github.com.
//
const fs = require('fs');
const os = require('os');
const path = require('path');
const https = require('https');
const { execFileSync } = require('child_process');

const pluginDir = path.resolve(__dirname, '..');

function get(url, redirects = 5) {
    return new Promise((resolve, reject) => {
        https.get(url, { headers: { 'User-Agent': 'lucide-update-script' } }, response => {
            if (response.statusCode >= 300 && response.statusCode < 400 && response.headers.location && redirects > 0) {
                response.resume();
                resolve(get(new URL(response.headers.location, url).toString(), redirects - 1));
                return;
            }
            if (response.statusCode !== 200) {
                response.resume();
                reject(new Error(url + ' answered ' + response.statusCode));
                return;
            }
            const chunks = [];
            response.on('data', chunk => chunks.push(chunk));
            response.on('end', () => resolve(Buffer.concat(chunks)));
            response.on('error', reject);
        }).on('error', reject);
    });
}

/** `alarm-clock` is `AlarmClock`: the name of an icon in the code. */
function variant(name) {
    const text = name.split(/[-_.]/).filter(part => part.length > 0).map(part => part.charAt(0).toUpperCase() + part.slice(1)).join('');
    return /^[A-Za-z]/.test(text) ? text : '_' + text;
}

/** What is inside the `<svg>` of a file of Lucide, on one line. */
function body(svg, file) {
    const open = svg.indexOf('<svg');
    const start = svg.indexOf('>', open);
    const end = svg.lastIndexOf('</svg>');
    if (open === -1 || start === -1 || end === -1) throw new Error('not an SVG file: ' + file);
    const head = svg.substring(open, start + 1).replace(/\s+/g, ' ');
    // The pack writes one head for every icon: an icon with another one would not draw the same
    for (const wanted of ['viewBox="0 0 24 24"', 'fill="none"', 'stroke="currentColor"', 'stroke-width="2"', 'stroke-linecap="round"', 'stroke-linejoin="round"']) {
        if (head.indexOf(wanted) === -1) throw new Error(file + ' does not have ' + wanted + ' in its head');
    }
    const inside = svg.substring(start + 1, end).replace(/\s*\n\s*/g, ' ').replace(/>\s+</g, '><').replace(/\s+\/>/g, '/>').trim();
    if (inside.indexOf('\t') !== -1) throw new Error(file + ' has a tab');
    return inside;
}

function haxeString(text) {
    return "'" + text.replace(/\\/g, '\\\\').replace(/'/g, "\\'").replace(/\$/g, '$$$$') + "'";
}

/** An array of strings as functions of at most 128 strings each: a C++ compiler does not like one function with thousands. */
function chunks(name, values) {
    const out = [];
    const count = Math.ceil(values.length / 128);
    for (let i = 0; i < count; i++) {
        out.push('    static function ' + name + i + '():Array<String> {\n        return [\n' +
            values.slice(i * 128, (i + 1) * 128).map(value => '            ' + haxeString(value)).join(',\n') + '\n        ];\n    }\n');
    }
    out.push('    public static function ' + name + '():Array<String> {\n        var all:Array<String> = [];\n' +
        Array.from({ length: count }, (_, i) => '        all = all.concat(' + name + i + '());\n').join('') + '        return all;\n    }\n');
    return out.join('\n');
}

async function main() {
    const args = process.argv.slice(2);
    let version = null;
    let work = null;
    for (let i = 0; i < args.length; i++) {
        if (args[i] === '--work') work = path.resolve(args[++i]);
        else version = args[i];
    }
    if (version == null) {
        version = JSON.parse((await get('https://registry.npmjs.org/lucide/latest')).toString('utf8')).version;
    }
    if (!/^[0-9]+\.[0-9]+\.[0-9]+$/.test(version)) throw new Error('not a version: ' + version);
    if (work == null) work = fs.mkdtempSync(path.join(os.tmpdir(), 'lucide-update-'));
    fs.mkdirSync(work, { recursive: true });
    console.log('Lucide ' + version + ', in ' + work);

    const archive = path.join(work, 'lucide-' + version + '.tar.gz');
    if (!fs.existsSync(archive)) {
        fs.writeFileSync(archive, await get('https://codeload.github.com/lucide-icons/lucide/tar.gz/refs/tags/' + version));
    }
    const root = 'lucide-' + version;
    execFileSync('tar', ['-xzf', archive, '-C', work, root + '/icons', root + '/LICENSE']);
    const iconsDir = path.join(work, root, 'icons');

    const names = fs.readdirSync(iconsDir).filter(file => file.endsWith('.svg')).map(file => file.slice(0, -4)).sort();
    if (names.length < 1000) throw new Error('only ' + names.length + ' icons found in ' + iconsDir);
    const icons = [];
    const aliases = [];
    const seenVariants = new Map();
    for (const name of names) {
        if (!/^[a-z0-9]+(-[a-z0-9]+)*$/.test(name)) throw new Error('unexpected name of icon: ' + name);
        const svg = fs.readFileSync(path.join(iconsDir, name + '.svg'), 'utf8');
        const infoFile = path.join(iconsDir, name + '.json');
        const info = fs.existsSync(infoFile) ? JSON.parse(fs.readFileSync(infoFile, 'utf8')) : {};
        const tags = (Array.isArray(info.tags) ? info.tags : []).map(tag => String(tag).trim().toLowerCase())
            .filter(tag => tag.length > 0 && !/[,\t\n]/.test(tag));
        icons.push({ name: name, tags: tags, body: body(svg, name + '.svg') });
        const named = variant(name);
        if (seenVariants.has(named)) throw new Error(name + ' and ' + seenVariants.get(named) + ' have the same name in code: ' + named);
        seenVariants.set(named, name);
        for (const alias of Array.isArray(info.aliases) ? info.aliases : []) {
            const old = typeof alias === 'string' ? alias : alias.name;
            if (typeof old === 'string' && /^[a-z0-9]+(-[a-z0-9]+)*$/.test(old)) aliases.push([old, name]);
        }
    }
    // A name of before that is the name of an icon of now is not a name of before
    const current = new Set(names);
    const kept = aliases.filter(pair => !current.has(pair[0])).sort((a, b) => a[0] < b[0] ? -1 : (a[0] > b[0] ? 1 : 0));

    // The pack: a first line, then one line per icon and one per name of before
    const lines = ['lucide\t' + version];
    for (const icon of icons) lines.push(icon.name + '\t' + icon.tags.join(',') + '\t' + icon.body);
    for (const pair of kept) lines.push('@' + pair[0] + '\t' + pair[1]);
    fs.mkdirSync(path.join(pluginDir, 'resources/pack'), { recursive: true });
    fs.writeFileSync(path.join(pluginDir, 'resources/pack/lucide.txt'), lines.join('\n') + '\n');

    const generated = '// Written by plugins/lucide/tools/update.js from Lucide ' + version + ': do not change it by hand.\n';
    const sourceDir = path.join(pluginDir, 'runtime/src/ceramic');
    fs.mkdirSync(sourceDir, { recursive: true });

    fs.writeFileSync(path.join(sourceDir, 'LucideEmbedded.hx'), generated + 'package ceramic;\n\n' +
        '#if lucide_embedded\n\n' +
        '/**\n * The icons of Lucide in the code, with the define `lucide_embedded`:\n * `Lucide` then has them at once, with nothing to load.\n */\n' +
        '@:noCompletion\nclass LucideEmbedded {\n\n' +
        '    public static inline final VERSION:String = ' + haxeString(version) + ';\n\n' +
        chunks('names', icons.map(icon => icon.name)) + '\n' +
        chunks('tags', icons.map(icon => icon.tags.join(','))) + '\n' +
        chunks('bodies', icons.map(icon => icon.body)) + '\n' +
        '    /** The names of before, each followed by the name of now. */\n' +
        chunks('aliases', [].concat(...kept)) + '\n}\n\n#end\n');

    fs.writeFileSync(path.join(sourceDir, 'LucideIcon.hx'), generated + 'package ceramic;\n\n' +
        '/**\n * The icons of Lucide ' + version + ' by name, to use in code: `LucideIcon.AlarmClock`\n' +
        ' * is the icon `alarm-clock`. The value is the name Lucide gives the icon.\n *\n' +
        ' * With the `glaze` plugin, an icon goes wherever the kit takes one\n' +
        ' * (`Button.component(\'bell\').icon(LucideIcon.Bell)`), once the icons\n' +
        ' * are loaded and `Lucide.install(cx)` was called.\n' +
        ' *\n * It is not an `enum abstract`: importing one makes each of its values a\n' +
        ' * name of the module, and Lucide has icons named `Type`, `Map`, `List`,\n * `Timer` or `File`.\n */\n' +
        'abstract LucideIcon(String) to String {\n\n' +
        icons.map(icon => '    public static inline final ' + variant(icon.name) + ':LucideIcon = cast ' + haxeString(icon.name) + ';\n').join('') + '\n' +
        '    /** The name Lucide gives the icon. */\n' +
        '    public var name(get, never):String;\n    inline function get_name():String return this;\n\n' +
        '    /** The icon of a name of Lucide (a name of before is understood), or null when Lucide has none of that name. */\n' +
        '    public static function named(name:String):Null<LucideIcon> {\n        final found = Lucide.nameOf(name);\n        return found != null ? cast found : null;\n    }\n\n' +
        '    /** The SVG text of the icon. */\n' +
        '    public inline function svg():String {\n        return Lucide.svg(this);\n    }\n\n' +
        '    #if plugin_glaze\n\n' +
        '    /** The path of the icon in the asset source of a glaze app (see `Lucide.install`). */\n' +
        '    public inline function path():String {\n        return Lucide.pathOf(this);\n    }\n\n' +
        '    @:to public inline function toIcon():glaze.kit.Icon {\n        return glaze.kit.Icon.component().path(path());\n    }\n\n' +
        '    @:to public inline function toIntoIcon():glaze.kit.Icon.IntoIcon {\n        return glaze.kit.Icon.component().path(path());\n    }\n\n' +
        '    @:to public inline function toButtonIcon():glaze.kit.button.ButtonIcon.IntoButtonIcon {\n        return glaze.kit.Icon.component().path(path());\n    }\n\n' +
        '    @:to public inline function toIntoElement():glaze.IntoElement {\n        return (glaze.kit.Icon.component().path(path()) : glaze.RenderOnce);\n    }\n\n' +
        '    #end\n\n}\n');

    fs.copyFileSync(path.join(work, root, 'LICENSE'), path.join(pluginDir, 'LICENSE-LUCIDE.txt'));
    console.log(icons.length + ' icons, ' + kept.length + ' names of before, pack of ' +
        fs.statSync(path.join(pluginDir, 'resources/pack/lucide.txt')).size + ' bytes');
}

main().catch(error => {
    console.error(error.message);
    process.exit(1);
});
