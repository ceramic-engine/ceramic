package tools;

import haxe.io.Path;
import sys.FileSystem;
import sys.io.File;

using StringTools;

/**
 * Builds the small haxe project that holds the audio filter worklets of an
 * app on their own, so that they can be compiled apart from it: to
 * javascript for a web audio worklet, to plain C++ for the standalone
 * library of native targets, to Burst C# for Unity.
 *
 * The worklet classes are listed by `ceramic.macros.AudioFiltersMacro`
 * (`audio-filters/info.json`) when the app is compiled.
 */
class AudioWorkletsExtract {

    /**
     * The runtime files (in the `ceramic` package) that the extracted worklets
     * are compiled with. See `runtimeFilePath()` to locate them.
     */
    public static final runtimeFiles:Array<String> = [
        'AudioFilterWorklet.hx',
        'AudioFilterBuffer.hx',
        'Float32Array.hx',
        'UInt8Array.hx',
        'macros/AudioFiltersMacro.hx'
    ];

    /**
     * The full path of one of the `runtimeFiles`: the audio ones are in the
     * runtime of the audio plugin, the others in the ceramic runtime.
     */
    public static function runtimeFilePath(runtimeFile:String, ceramicRuntimePath:String):String {

        final inPlugin = Path.join([
            Helpers.context.plugins.get('audio').path, 'runtime/src/ceramic', runtimeFile
        ]);
        if (FileSystem.exists(inPlugin)) {
            return inPlugin;
        }
        return Path.join([ceramicRuntimePath, 'src/ceramic', runtimeFile]);

    }

    /**
     * Writes each worklet class to a file of its own in `filtersHaxePath`,
     * which is emptied first.
     * @return The full name of each worklet class, in the order of the list
     */
    public static function writeWorklets(workletReferences:Array<{
        pack: Array<String>,
        name: String,
        filePath: String,
        hash: String,
        min: Int,
        max: Int
    }>, filtersHaxePath:String):Array<String> {

        final workletIncludes:Array<String> = [];

        if (FileSystem.exists(filtersHaxePath)) {
            Files.deleteRecursive(filtersHaxePath);
        }
        FileSystem.createDirectory(filtersHaxePath);

        for (ref in workletReferences) {
            var pack = [].concat(ref.pack ?? []);
            while (pack.length > 0 && pack[pack.length-1].charAt(0) != pack[pack.length-1].charAt(0).toLowerCase()) {
                pack.pop();
            }
            final destPath = Path.join([filtersHaxePath].concat(pack).concat([ref.name + '.hx']));

            var toInclude = ref.name;
            if (pack.length > 0) {
                toInclude = pack.join('.') + '.' + toInclude;
            }
            workletIncludes.push(toInclude);

            if (!FileSystem.exists(Path.directory(destPath))) {
                FileSystem.createDirectory(Path.directory(destPath));
            }

            var packDecl = '';
            if (pack.length > 0) {
                packDecl = 'package ' + pack.join('.') + ';' + #if windows '\r\n' #else '\n' #end;
            }

            File.saveContent(
                destPath,
                '$packDecl
import ceramic.AudioFilterWorklet;
import ceramic.AudioFilterBuffer;
import ceramic.Float32Array;
import ceramic.UInt8Array;
import haxe.ds.Vector;

${File.getContent(ref.filePath).substring(ref.min, ref.max)}
                                '
            );
        }

        return workletIncludes;

    }

    /**
     * Writes what the extracted worklets are compiled with: the files of
     * the ceramic runtime they depend on, and a `Main.hx` that creates a
     * worklet from the name of its class, or from its number where a name
     * cannot be used (the number of a class is its index in `workletIncludes`).
     */
    public static function writeRuntimeAndMain(workletIncludes:Array<String>, filtersHaxePath:String, ceramicRuntimePath:String):Void {

        if (!FileSystem.exists(Path.join([filtersHaxePath, 'ceramic']))) {
            FileSystem.createDirectory(Path.join([filtersHaxePath, 'ceramic']));
        }
        if (!FileSystem.exists(Path.join([filtersHaxePath, 'ceramic', 'macros']))) {
            FileSystem.createDirectory(Path.join([filtersHaxePath, 'ceramic', 'macros']));
        }
        // The runtime files the worklets depend on
        for (runtimeFile in runtimeFiles) {
            File.copy(
                runtimeFilePath(runtimeFile, ceramicRuntimePath),
                Path.join([filtersHaxePath, 'ceramic', runtimeFile])
            );
        }

        final nl = #if windows '\r\n' #else '\n' #end;
        var workletIncludesStr = '';
        var workletResolveClassCases = '';
        var workletFactoryCases = '';
        var workletIndexCases = '';
        var index = 0;
        for (toInclude in workletIncludes) {
            workletIncludesStr += 'import ' + toInclude + ';' + nl;
            workletResolveClassCases += '        case "' + toInclude + '": ' + toInclude + ';' + nl;
            workletFactoryCases += '        case "' + toInclude + '": new ' + toInclude + '(filterId, bus);' + nl;
            workletIndexCases += '            case ' + index + ': new ' + toInclude + '(filterId, bus);' + nl;
            index++;
        }

        File.saveContent(
            Path.join([filtersHaxePath, 'Main.hx']),
            '
$workletIncludesStr
#if burst

// Burst C# context: no string there, a worklet class is known by its
// number, which is its place in the list of the worklets of the app
@:keep
class AudioWorkletFactory {

    public static function create(typeId:Int, filterId:Int, bus:Int):Null<ceramic.AudioFilterWorklet> {
        return switch typeId {
$workletIndexCases
            case _: null;
        }
    }

}

#else

function main() {
    #if reflaxe
    backend.Audio.init(createWorkletInstance);
    #else
    backend.Audio.init(resolveWorkletClass);
    #end
}

#if reflaxe

// Standalone C++ context: worklet instances are created through this
// generated factory (plain constructor calls), as reflection is not
// available there
function createWorkletInstance(className:String, filterId:Int, bus:Int):Null<ceramic.AudioFilterWorklet> {
    return switch className {
$workletFactoryCases
        case _: null;
    }
}

#else

function resolveWorkletClass(className:String):Class<ceramic.AudioFilterWorklet> {
    return switch className {
$workletResolveClassCases
        case _: ceramic.AudioFilterWorklet;
    }
}

#end

#end
                                '
        );

    }

}
