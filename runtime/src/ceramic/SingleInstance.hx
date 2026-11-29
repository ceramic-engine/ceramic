package ceramic;

#if (cpp && (mac || windows || linux) && !(ios || tvos || android))

import ceramic.Shortcuts.*;
import haxe.Json;
import haxe.io.Path;
import sys.FileSystem;
import sys.io.File;
import sys.net.Host;
import sys.net.Socket;

/**
 * What `App.singleInstance()` does on native desktop builds: one instance of
 * the app at a time for a storage directory, and a launch while it runs
 * hands its arguments and its working directory to the running instance.
 *
 * The running instance listens on a TCP port of the loopback interface
 * (`127.0.0.1`). Binding that port is the lock: the system lets one process
 * have it, whatever the order in which several launches come, and gives it
 * back when the process ends, however it ends (nothing is left to clean up
 * after a crash). The port is looked for from one that depends on the
 * storage directory, so that launches that come together try the same one.
 * The port taken and a random token are written in a file of the storage
 * directory (`single-instance.lock`): a launch reads it, connects, sends the
 * token with its arguments and waits for the answer. Anything else than the
 * expected answer (nobody listens: the file is the one of an instance that
 * is gone, or another program has the port) and the launch takes over.
 */
@:allow(ceramic.App)
class SingleInstance {

    static inline final LOCK_FILE:String = 'single-instance.lock';

    static inline final HELLO:String = 'ceramic-single-instance';

    static inline final ACCEPTED:String = 'ceramic-single-instance-ok';

    /** Dynamic ports (49152 to 65535): where the port of an app is looked for. */
    static inline final FIRST_PORT:Int = 49152;

    static inline final PORT_RANGE:Int = 16000;

    /** How many ports are tried from the one of the app when another program has it. */
    static inline final PORT_ATTEMPTS:Int = 16;

    /** Seconds given to an instance that just took a port to write its lock file. */
    static inline final SETTLE_TIME:Float = 0.4;

    /** Seconds given to an instance to answer. */
    static inline final ANSWER_TIMEOUT:Float = 2.0;

    static var server:Socket = null;

    static var token:String = null;

    static var listener:(args:Array<String>, cwd:String)->Void = null;

    /** Whether this process is the single instance. */
    static var acquired(get, never):Bool;
    static function get_acquired():Bool {
        return server != null;
    }

    /**
     * Makes this process the single instance of `directory`, or hands `args`
     * and `cwd` to the one that is.
     *
     * @param directory An existing directory that identifies the app (its storage directory)
     * @param onLaunch Called from a background thread with what a later launch handed over
     * @return `false` when another instance runs (it got `args` and `cwd`)
     */
    static function acquire(directory:String, args:Array<String>, cwd:String, onLaunch:(args:Array<String>, cwd:String)->Void):Bool {

        listener = onLaunch;
        if (server != null) return true;

        final lockPath = Path.join([directory, LOCK_FILE]);
        final message = Json.stringify({ args: args, cwd: cwd });

        // The instance the lock file tells about, if it is still there
        if (handOver(lockPath, message)) return false;

        final firstPort = FIRST_PORT + (hash(Path.normalize(directory)) % PORT_RANGE);
        for (attempt in 0...PORT_ATTEMPTS) {
            final port = FIRST_PORT + ((firstPort - FIRST_PORT + attempt) % PORT_RANGE);
            final socket = listen(port);
            if (socket != null) {
                token = randomToken();
                if (!writeLock(lockPath, port, token)) {
                    // Launches could not find this instance: no single instance then
                    try socket.close() catch (e:Dynamic) {}
                    log.warning('Single instance: failed to write $lockPath');
                    return true;
                }
                server = socket;
                sys.thread.Thread.create(serve);
                return true;
            }
            // Somebody has the port. A launch that came together with this one:
            // its lock file is there in a moment. Another program: next port
            final until = Sys.time() + SETTLE_TIME;
            while (Sys.time() < until) {
                Sys.sleep(0.02);
                if (handOver(lockPath, message)) return false;
            }
        }

        log.warning('Single instance: no port available, the app runs without it');
        return true;

    }

    static function hash(text:String):Int {

        // (kept small: no overflow, the same result on every target)
        var result = 7;
        for (i in 0...text.length) {
            result = (result * 31 + StringTools.fastCodeAt(text, i)) % 1000003;
        }
        return result;

    }

    static function randomToken():String {

        final buffer = new StringBuf();
        for (i in 0...4) {
            buffer.add(StringTools.hex(Std.random(0x10000), 4));
        }
        buffer.add(StringTools.hex(Std.int(Sys.time() * 1000) & 0xFFFFFF, 6));
        return buffer.toString();

    }

    static function listen(port:Int):Socket {

        var socket:Socket = null;
        try {
            socket = new Socket();
            socket.bind(new Host('127.0.0.1'), port);
            socket.listen(8);
            return socket;
        }
        catch (e:Dynamic) {
            if (socket != null) {
                try socket.close() catch (e2:Dynamic) {}
            }
            return null;
        }

    }

    static function writeLock(lockPath:String, port:Int, token:String):Bool {

        try {
            // Written aside then renamed: a launch never reads half of it
            final tmpPath = lockPath + '.' + token;
            File.saveContent(tmpPath, port + '\n' + token + '\n');
            #if windows
            if (FileSystem.exists(lockPath)) FileSystem.deleteFile(lockPath);
            #end
            FileSystem.rename(tmpPath, lockPath);
            return true;
        }
        catch (e:Dynamic) {
            return false;
        }

    }

    /**
     * Gives `message` to the instance the lock file tells about.
     * @return `true` if an instance answered that it took it
     */
    static function handOver(lockPath:String, message:String):Bool {

        var port = 0;
        var token:String = null;
        try {
            if (!FileSystem.exists(lockPath)) return false;
            final lines = File.getContent(lockPath).split('\n');
            if (lines.length < 2) return false;
            final parsed = Std.parseInt(StringTools.trim(lines[0]));
            port = parsed != null ? parsed : 0;
            token = StringTools.trim(lines[1]);
        }
        catch (e:Dynamic) {
            return false;
        }
        if (port <= 0 || token == null || token == '') return false;

        var socket:Socket = null;
        var accepted = false;
        try {
            socket = new Socket();
            socket.setTimeout(ANSWER_TIMEOUT);
            socket.connect(new Host('127.0.0.1'), port);
            socket.output.writeString(HELLO + '\n' + token + '\n' + message + '\n');
            socket.output.flush();
            accepted = (StringTools.trim(socket.input.readLine()) == ACCEPTED);
        }
        catch (e:Dynamic) {
            accepted = false;
        }
        if (socket != null) {
            try socket.close() catch (e:Dynamic) {}
        }
        return accepted;

    }

    /** The thread of the running instance: one launch at a time. */
    static function serve():Void {

        while (true) {
            var client:Socket = null;
            try {
                client = server.accept();
            }
            catch (e:Dynamic) {
                // (a timeout or an interrupted call: keep listening)
                Sys.sleep(0.05);
                continue;
            }
            try {
                client.setTimeout(ANSWER_TIMEOUT);
                final hello = StringTools.trim(client.input.readLine());
                final givenToken = StringTools.trim(client.input.readLine());
                if (hello == HELLO && givenToken == token) {
                    final data:Dynamic = Json.parse(client.input.readLine());
                    final args:Array<String> = [];
                    final givenArgs:Array<Dynamic> = data.args;
                    if (givenArgs != null) {
                        for (arg in givenArgs) args.push(Std.string(arg));
                    }
                    final cwd:String = data.cwd != null ? Std.string(data.cwd) : '';
                    client.output.writeString(ACCEPTED + '\n');
                    client.output.flush();
                    final onLaunch = listener;
                    if (onLaunch != null) onLaunch(args, cwd);
                }
            }
            catch (e:Dynamic) {}
            try client.close() catch (e:Dynamic) {}
        }

    }

}

#end
