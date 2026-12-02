
const path = require('path');
const fs = require('fs');
const crypto = require('crypto');
const os = require('os');
const express = require('express')
const { detect } = require('detect-port')
const spawn = require('child_process').spawn;

const remoteMain = require('@electron/remote/main');
remoteMain.initialize();

function getInstanceLockFilePath(appFilesPath) {
    // Create a hash of the app files path to use in the lock file name
    const hash = crypto.createHash('md5').update(appFilesPath).digest('hex');
    const ceramicDir = path.join(os.homedir(), '.ceramic');

    // Ensure .ceramic directory exists
    if (!fs.existsSync(ceramicDir)) {
        fs.mkdirSync(ceramicDir, { recursive: true });
    }

    return path.join(ceramicDir, `electron-${hash}.lock`);
}

function processRunning(pid) {
    try {
        process.kill(pid, 0);
        return true;
    }
    catch (e) {
        // (a process of another user is there too)
        return e.code == 'EPERM';
    }
}

// The process id of the instance that runs these app files (see
// setupInstanceManager), 0 when there is none
function runningInstancePid(appFilesPath) {
    try {
        var pid = parseInt(fs.readFileSync(getInstanceLockFilePath(appFilesPath), 'utf8'), 10);
        if (pid > 0 && pid != process.pid && processRunning(pid)) return pid;
    }
    catch (e) {}
    return 0;
}

function setupInstanceManager(appFilesPath) {
    const lockFile = getInstanceLockFilePath(appFilesPath);

    // Touch the lock file to signal our presence
    fs.writeFileSync(lockFile, String(process.pid), 'utf8');

    // Watch for changes to the lock file
    fs.watchFile(lockFile, { interval: 1000 }, (curr, prev) => {
        if (curr.mtime > prev.mtime) {
            console.log('New instance detected, shutting down...');
            app.quit();
        }
    });

    // Clean up on exit
    app.on('will-quit', () => {
        fs.unwatchFile(lockFile);
        try {
            if (fs.readFileSync(lockFile, 'utf8') === String(process.pid)) {
                fs.unlinkSync(lockFile);
            }
        } catch (err) {
            console.error('Error cleaning up lock file:', err);
        }
    });
}

// Electron
const electron = require('electron');
// Module to control application life.
const app = electron.app;
// Module to create native browser window.
const BrowserWindow = electron.BrowserWindow;
// Menu
const Menu = electron.Menu;
const MenuItem = electron.MenuItem;

const appName = 'Ceramic Runner';

let appUrl = null;
let appFiles = null;
let watchFile = null;
let useNativeBridge = false;
let screenshotDelay = 0;
let screenshotPath = null;
let screenshotThenQuit = false;
let keepHidden = false;
let screenshotOnSignal = false;
let forcedDeviceScaleFactor = false;
let replaceInstance = false;

// Where the app was started from (the runner changes its working directory below)
const launchCwd = process.cwd();

var argv = process.argv.slice();
var i = 0;
while (i < argv.length) {
    var arg = argv[i];
    if (arg == '--replace-instance') {
        // Single instance mode (see setSingleInstance): this launch takes the
        // place of the running instance, which quits (see setupInstanceManager),
        // where it would otherwise hand its arguments over and quit itself
        replaceInstance = true;
    }
    if (arg == '--app-files') {
        i++;
        appFiles = argv[i];
    }
    if (arg == '--watch') {
        i++;
        watchFile = argv[i];
    }
    if (arg == '--native-bridge') {
        useNativeBridge = true;
    }
    if (arg == '--screenshot') {
        i++;
        screenshotPath = argv[i];
    }
    if (arg == '--screenshot-delay') {
        i++;
        screenshotDelay = parseFloat(argv[i]);
    }
    if (arg == '--screenshot-then-quit') {
        screenshotThenQuit = true;
    }
    if (arg == '--hidden') {
        // Keep the window hidden (offscreen): useful for automated screenshot
        // capture without a window popping up. Paired with --screenshot[-then-quit].
        keepHidden = true;
    }
    if (arg == '--screenshot-on-signal') {
        // Don't screenshot on a timer; wait for the app to call exports.takeScreenshot()
        // (deterministic: the app fires it once its scene is actually ready/rendered).
        screenshotOnSignal = true;
    }
    if (arg.startsWith('--force-device-scale-factor')) {
        // Chromium switch added by `ceramic web --device-scale-factor <factor>`
        forcedDeviceScaleFactor = true;
    }
    i++;
}

// The arguments of the app: those of the process that are not for the runner
// nor for Electron and Chromium. Everything after a lone `--` is for the app.
function appArguments(processArgv) {
    // The executable, then the folder of the runner when it is not packaged
    var args = processArgv.slice(process.defaultApp ? 2 : 1);
    var withValue = ['--app-files', '--watch', '--screenshot', '--screenshot-delay'];
    var alone = ['--native-bridge', '--screenshot-then-quit', '--hidden', '--screenshot-on-signal', '--replace-instance',
        '--scripts-prepend-node-path', '--mute-audio'];
    var prefixes = ['--force-device-scale-factor', '--force-color-profile', '--user-data-dir', '--remote-debugging-port',
        '--inspect', '--no-sandbox', '--enable-logging', '--disable-gpu', '--allow-file-access-from-files',
        '--original-process-start-time', '-psn_'];
    var result = [];
    for (var n = 0; n < args.length; n++) {
        var value = args[n];
        if (value == '--') {
            return result.concat(args.slice(n + 1));
        }
        if (withValue.indexOf(value) != -1) {
            n++;
            continue;
        }
        if (alone.indexOf(value) != -1) continue;
        var skipped = false;
        for (var k = 0; k < prefixes.length; k++) {
            if (value.startsWith(prefixes[k])) {
                skipped = true;
                break;
            }
        }
        if (!skipped) result.push(value);
    }
    return result;
}

// The arguments the first window of the app gets (see windowArguments)
const launchArgs = appArguments(process.argv);

// Automated run (hidden window, screenshot capture or fixed device scale factor):
// its result must not depend on what earlier runs left behind. Chromium stores the
// page zoom per host ("localhost", whatever the port) in the runner profile, and every app served
// by the runner shares it, so a zoom set by one run would change the device pixel
// ratio of the next ones. Such runs use an in-memory session (nothing they do is
// saved, nothing saved is read back) and start at zoom 1. Interactive runs keep
// the default persistent session, so a developer's own zoom stays as it is.
const automatedRun = keepHidden || screenshotPath != null || forcedDeviceScaleFactor;

// The window options kept between launches (title bar, frame) are not used by
// automated runs, unless CERAMIC_RUNNER_WINDOW_OPTIONS is set (to check them
// in a hidden run, with a home folder of its own)
const keepWindowOptions = !automatedRun || !!process.env.CERAMIC_RUNNER_WINDOW_OPTIONS;

if (appFiles == null) {
    console.error('Missing app files path (use --app-files /your/files/dir)');
    process.exit(0);
}
if (!fs.existsSync(appFiles)) {
    console.error('Invalid app files path: ' + appFiles);
    process.exit(1);
}

// The options of the window that only apply when it is created (the title bar
// and the frame): the app gives them with its settings once its page is loaded,
// so they are kept for the next launch, and a window created with other ones
// is created again before it is shown (see ceramicSettings)
const windowOptionsPath = function() {
    return path.join(app.getPath('userData'), 'ceramic-window.json');
};

function readWindowOptions() {
    try {
        return JSON.parse(fs.readFileSync(windowOptionsPath(), 'utf8'));
    }
    catch (e) {
        return {};
    }
}

function writeWindowOptions(options) {
    try {
        // A copy (the object given may be one of the page), with what the
        // file holds besides the options of the window
        var data = {};
        for (var key in options) {
            if (key != 'singleInstance') data[key] = options[key];
        }
        var apps = readWindowOptions().singleInstance;
        if (apps != null) data.singleInstance = apps;
        fs.writeFileSync(windowOptionsPath(), JSON.stringify(data), 'utf8');
    }
    catch (e) {
        console.error('Failed to save the window options: ' + e);
    }
}

function sameWindowOptions(a, b) {
    return !!a.overlay == !!b.overlay && !!a.borderless == !!b.borderless
        && (a.buttonsX|0) == (b.buttonsX|0) && (a.buttonsY|0) == (b.buttonsY|0);
}

// Single instance mode is kept in the same file, for each app (the runner
// keeps the data of every app it runs in the same folder): the next launch
// has to know before it creates a window
const singleInstanceKey = path.resolve(appFiles);

function singleInstanceWanted() {
    if (!keepWindowOptions) return false;
    var apps = readWindowOptions().singleInstance;
    return apps != null && apps[singleInstanceKey] === true;
}

function writeSingleInstanceWanted(wanted) {
    try {
        var data = readWindowOptions();
        var apps = data.singleInstance != null ? data.singleInstance : {};
        if (wanted) apps[singleInstanceKey] = true;
        else delete apps[singleInstanceKey];
        data.singleInstance = apps;
        fs.writeFileSync(windowOptionsPath(), JSON.stringify(data), 'utf8');
    }
    catch (e) {
        console.error('Failed to save the single instance mode: ' + e);
    }
}

// What a launch hands over to the running instance (see 'second-instance')
function singleInstanceData() {
    return { appFiles: singleInstanceKey, args: launchArgs, cwd: launchCwd, replace: replaceInstance };
}

// App name (before anything asks for the folder of the app's data)
app.setName(appName);

// Single instance mode, when the app asked for it at an earlier launch (see
// setSingleInstance): a launch while the app runs hands its arguments to
// the running instance and quits at once, before the instance manager below
// is told about it (the running instance stays). The lock is only asked for
// when it should be free: a process that was refused it does not start
// (Electron does not make it ready).
let singleInstanceLocked = false;
let singleInstancePending = false;
if (singleInstanceWanted()) {
    // A launch that replaces the running instance waits for it to be gone
    // (it quits once the instance manager below is set up)
    var replacedPid = replaceInstance ? runningInstancePid(appFiles) : 0;
    if (replacedPid > 0) {
        singleInstancePending = true;
        var lockChecks = 0;
        var lockTimer = setInterval(function() {
            lockChecks++;
            if (processRunning(replacedPid) && lockChecks < 50) return;
            clearInterval(lockTimer);
            // (an instance that is still there gets the arguments after all)
            replaceInstance = false;
            singleInstanceLocked = app.requestSingleInstanceLock(singleInstanceData());
            if (!singleInstanceLocked) {
                process.exit(0);
            }
            singleInstancePending = false;
        }, 200);
    }
    else {
        singleInstanceLocked = app.requestSingleInstanceLock(singleInstanceData());
        if (!singleInstanceLocked) {
            process.exit(0);
        }
    }
}

// Set up instance management immediately after validating appFiles
setupInstanceManager(appFiles);

// Set cwd to appFiles
process.chdir(appFiles);

// App icon
if (process.platform == 'darwin') {
    app.dock.setIcon(path.join(__dirname, 'resources/AppIcon-mac.png'));
}

// App flags
app.commandLine.appendSwitch('force_high_performance_gpu');

// Muted mode: with the environment variable CERAMIC_RUNNER_MUTE_AUDIO set to
// anything but an empty string or 0, no sound comes out of the app (the
// same as the `--mute-audio` argument). The audio of the page keeps running,
// only its output is silenced. Meant for tests and for machines that must
// stay silent, like CLAY_AUDIO_MUTED for native apps.
if (process.env.CERAMIC_RUNNER_MUTE_AUDIO && process.env.CERAMIC_RUNNER_MUTE_AUDIO != '0') {
    app.commandLine.appendSwitch('mute-audio');
}
if (app.commandLine.hasSwitch('mute-audio')) {
    console.log('Audio / muted (mute-audio)');
}

exports.app = app;
exports.Menu = Menu;
exports.MenuItem = MenuItem;
exports.electronDev = process.env.ELECTRON_DEV;
exports.dirname = __dirname;
exports.isCeramicRunner = true;
exports.appFiles = appFiles;

// The windows of the app. Each one loads the app again, in a process of its
// own, and has the windows its page opens (see prepareChildWindow). The
// first one is the main window: an app that opens no other one has only it.
// Each is a context (see createContext), which keeps a reference of its
// window object: without one the window would be closed when the JavaScript
// object is garbage collected.
const contexts = [];
let nextContextId = 1;
let firstWindowCreated = false;
exports.mainWindow = null;

function mainContext() {
    return contexts.length > 0 ? contexts[0] : null;
}

function updateMainWindow() {
    var main = mainContext();
    exports.mainWindow = main != null ? main.window : null;
}

function contextWithId(id) {
    for (var i = 0; i < contexts.length; i++) {
        if (contexts[i].id === id) return contexts[i];
    }
    return null;
}

// The context a window of the system belongs to: its own window, or one its page opened
function contextOfWindow(browserWindow) {
    if (browserWindow == null) return null;
    for (var i = 0; i < contexts.length; i++) {
        var ctx = contexts[i];
        if (ctx.window === browserWindow) return ctx;
        for (var name in ctx.children) {
            if (ctx.children[name].window === browserWindow) return ctx;
        }
    }
    return null;
}

// The creation options (title bar, frame) the windows opened from now on get:
// those of the file, then the last ones an app gave with its settings
let latestCreationOptions = null;

// The options of `options` (see readWindowOptions) in the options of a new BrowserWindow
function applyCreationOptions(windowOptions, options) {
    if (options.overlay && process.platform == 'darwin') {
        // The content goes under the title bar, which has no title and keeps
        // the traffic lights (the overlay title bar of native builds)
        windowOptions.titleBarStyle = 'hidden';
        if (options.buttonsX >= 0 && options.buttonsY >= 0) {
            windowOptions.trafficLightPosition = { x: options.buttonsX, y: options.buttonsY };
        }
    }
    else if (options.borderless) {
        // No system frame (the app draws its own window buttons)
        windowOptions.frame = false;
    }
}

// `args`: the arguments of the window (see windowArguments). `bounds`: null, or
// where it opens (x, y, width, height, each one optional)
function createContext(args, bounds) {
    var ctx = {
        id: nextContextId++,
        window: null,
        args: args,
        bounds: bounds,
        // The options the window was created with
        createdOptions: null,
        // Whether the window was created again for its options (once)
        recreated: false,
        // Whether the window was shown (ceramicReady)
        shown: false,
        // Whether the window is resizable, from ceramic settings (the window
        // itself can't tell: it is reported as not resizable while fullscreen)
        resizable: true,
        pendingSize: null,
        // The options given by the page for the windows it is about to open, by name
        pendingChildren: {},
        // The windows opened by the page, by name: { window, options }
        children: {},
        // The names of the windows of the page, the one in front first.
        // Electron does not tell the order of the windows on the desktop:
        // this is the order in which they last got the focus (a window that
        // is shown comes first too)
        order: ['main'],
        // The menu bar the page gave (macOS)
        menu: null,
        menuItemsById: {},
        // What the page listens to (see onLaunchArguments, onBroadcast)
        launchListener: null,
        broadcastListeners: {},
        // What the page asked to be told instead of being closed (see onCloseRequest),
        // and whether the page said its window may close now
        closeListener: null,
        closeAllowed: false,
        api: null
    };
    ctx.api = buildApi(ctx);
    contexts.push(ctx);
    return ctx;
}

function removeContext(ctx) {
    var index = contexts.indexOf(ctx);
    if (index != -1) contexts.splice(index, 1);
    ctx.launchListener = null;
    ctx.broadcastListeners = {};
    for (var key in claims) {
        if (claims[key] === ctx.id) delete claims[key];
    }
    if (menuOwner === ctx) {
        // The menu bar of a page that is gone is replaced
        menuOwner = null;
        var next = contextOfWindow(BrowserWindow.getFocusedWindow());
        if (next == null || next.menu == null) {
            next = null;
            for (var i = 0; i < contexts.length; i++) {
                if (contexts[i].menu != null) {
                    next = contexts[i];
                    break;
                }
            }
        }
        if (next != null) {
            menuOwner = next;
            Menu.setApplicationMenu(next.menu);
        }
        else if (contexts.length == 0 && process.platform == 'darwin' && singleInstanceLocked && !quitOnLastWindowClosed) {
            // The app stays without a window
            Menu.setApplicationMenu(Menu.buildFromTemplate([{ role: 'appMenu' }, { role: 'windowMenu' }]));
        }
    }
    updateMainWindow();
}

// Opens a window of the app: another process that loads the app again
function openAppWindow(args, bounds) {
    var ctx = createContext(args, bounds);
    ctx.createWindow();
    return ctx.id;
}

// The first window
function createWindow() {

    if (appUrl == null || singleInstancePending) {
        setTimeout(createWindow, 100);
        return;
    }

    if (firstWindowCreated) return;
    firstWindowCreated = true;

    openAppWindow(launchArgs.slice(), null);
}

// This method will be called when Electron has finished
// initialization and is ready to create browser windows.
// Some APIs can only be used after this event occurs.
app.on('ready', createWindow);

// Whether the app quits once its last window is closed, on macOS too (see
// setQuitOnLastWindowClosed): by default an app in single instance mode
// stays there, as apps do
let quitOnLastWindowClosed = false;

// True from the moment the app is asked to quit (its Quit command, the
// Dock, the system that shuts down): see appQuitting
let quitRequested = false;

app.on('before-quit', function() {
    quitRequested = true;
    // The windows a page opened are drawn by that page: they never hold the
    // app back, and go before their page is asked to end
    contexts.slice().forEach(function(ctx) {
        if (ctx.destroyChildWindows != null) ctx.destroyChildWindows();
    });
});

// Quit when all windows are closed.
app.on('window-all-closed', function() {
    // In single instance mode on macOS the app stays, as apps do there,
    // unless it asked to quit with its last window
    if (singleInstanceLocked && process.platform == 'darwin' && !quitOnLastWindowClosed) return;
    app.quit();
});

app.on('activate', function() {
    // On OS X it's common to re-create a window in the app when the
    // dock icon is clicked and there are no other windows open.
    if (firstWindowCreated && contexts.length == 0) {
        openAppWindow([], null);
    }
});

app.on('browser-window-focus', function(event, focusedWindow) {
    var ctx = contextOfWindow(focusedWindow);
    if (ctx == null) return;
    ctx.windowFocused(focusedWindow);
    // The menu bar is the one of the app window in front
    if (ctx.menu != null && menuOwner !== ctx) {
        menuOwner = ctx;
        Menu.setApplicationMenu(ctx.menu);
    }
});

// The context whose menu bar is the one of the application (macOS)
let menuOwner = null;

// Launches while the app runs
//
// In single instance mode a launch while the app runs quits at once, and the
// running instance gets its arguments here. Files the system asks the app to
// open (macOS) come the same way. A page that wants them registers a listener
// (onLaunchArguments): the focused window of the app gets them, else the
// first one that listens.

// What came before any page was ready to listen: { args, cwd }
let pendingLaunches = [];

// Whether a page finished starting (ceramicReady)
let anyPageReady = false;

function focusApp() {
    var main = mainContext();
    if (main == null || main.window == null || keepHidden) return;
    if (main.window.isMinimized()) main.window.restore();
    main.window.show();
    main.window.focus();
    if (process.platform == 'darwin') app.focus({ steal: true });
}

function callLaunchListener(ctx, args, cwd) {
    try {
        ctx.launchListener(args, cwd);
    }
    catch (e) {
        console.error('Launch arguments listener failed: ' + e);
    }
}

function deliverLaunch(args, cwd) {
    if (!firstWindowCreated) {
        // Before the first window: its arguments
        for (var i = 0; i < args.length; i++) launchArgs.push(args[i]);
        return;
    }
    if (contexts.length == 0) {
        // The app stayed without a window (macOS)
        if (app.isReady()) openAppWindow(args.slice(), null);
        return;
    }
    var target = contextOfWindow(BrowserWindow.getFocusedWindow());
    if (target == null || target.launchListener == null) {
        target = null;
        for (var n = 0; n < contexts.length; n++) {
            if (contexts[n].launchListener != null) {
                target = contexts[n];
                break;
            }
        }
    }
    if (target != null) {
        callLaunchListener(target, args, cwd);
    }
    else if (!anyPageReady) {
        // The app is still starting: for the first page that listens
        pendingLaunches.push({ args: args, cwd: cwd });
    }
    else {
        focusApp();
    }
}

app.on('second-instance', function(event, commandLine, workingDirectory, additionalData) {
    var data = additionalData != null ? additionalData : {};
    // A launch that replaces this instance: nothing to open (see --replace-instance)
    if (data.replace) return;
    if (data.appFiles != null && data.appFiles !== singleInstanceKey) {
        // Another app run by a runner that shares the data folder of this one
        console.log('Launch of another app ignored: ' + data.appFiles);
        return;
    }
    var args = Array.isArray(data.args) ? data.args.map(String) : appArguments(commandLine);
    deliverLaunch(args, data.cwd != null ? String(data.cwd) : String(workingDirectory));
});

// A file the system asks the app to open (macOS: Finder, the Dock)
app.on('open-file', function(event, filePath) {
    event.preventDefault();
    deliverLaunch([String(filePath)], '');
});

// What the pages of the app tell each other
//

// The id of the window that owns each key (see claim)
let claims = {};

// What the page of a window of the app gets from the runner: the functions
// below act on the window of that page (see forWindow)
function buildApi(ctx) {

    const api = {};

    // Creates the window of the context (again when it was made with other
    // creation options than the ones its app wants: see ceramicSettings)
    ctx.createWindow = function() {

        // Create the browser window.
        var windowOptions = {
            width: 1024,
            height: 768,
            show: false,
            minWidth: 64,
            minHeight: 64,
            resizable: true,
            fullscreenable: true,
            movable: true,
            title: appName,
            backgroundColor: '#000000',
            icon: path.join(__dirname, 'resources/AppIcon.png'),
            webPreferences: {
                webSecurity: false,
                nodeIntegration: true,
                contextIsolation: false
            }
        };

        if (ctx.bounds != null) {
            if (ctx.bounds.width > 0) windowOptions.width = ctx.bounds.width|0;
            if (ctx.bounds.height > 0) windowOptions.height = ctx.bounds.height|0;
            if (ctx.bounds.x != null && ctx.bounds.y != null) {
                windowOptions.x = ctx.bounds.x|0;
                windowOptions.y = ctx.bounds.y|0;
            }
        }

        if (automatedRun) {
            // No `persist:` prefix: an in-memory session, dropped when the runner quits
            windowOptions.webPreferences.partition = 'ceramic-automated-run';
            windowOptions.webPreferences.zoomFactor = 1.0;
        }

        // Title bar and frame (kept from the app's last settings)
        if (!keepWindowOptions) {
            // An automated run does not depend on what earlier runs left behind
            ctx.createdOptions = {};
        }
        else if (ctx.createdOptions == null) {
            if (latestCreationOptions == null) latestCreationOptions = readWindowOptions();
            ctx.createdOptions = latestCreationOptions;
        }
        applyCreationOptions(windowOptions, ctx.createdOptions);

        if (keepHidden) {
            // Window stays offscreen (`--hidden`): keep painting so capturePage()
            // still produces a valid frame, and don't throttle rendering when hidden.
            windowOptions.paintWhenInitiallyHidden = true;
            windowOptions.webPreferences.backgroundThrottling = false;
        }

        const createdWindow = new BrowserWindow(windowOptions);
        ctx.window = createdWindow;
        remoteMain.enable(createdWindow.webContents);
        updateMainWindow();

        if (automatedRun) {
            // Start every page load at zoom 1, whatever the session holds for this host
            // (a zoom the app sets itself after loading still applies)
            createdWindow.webContents.on('did-finish-load', function() {
                if (!createdWindow.isDestroyed() && createdWindow.webContents.getZoomFactor() != 1) {
                    createdWindow.webContents.setZoomFactor(1);
                }
            });
        }

        // and load the index.html of the app.
        createdWindow.loadURL(appUrl);

        // Open links in the OS default browser, unless the page opens a window
        // of its own (see prepareChildWindow)
        createdWindow.webContents.setWindowOpenHandler(( { url, frameName }) => {
            var childOptions = pendingChildWindow(url, frameName);
            if (childOptions != null) {
                return { action: 'allow', overrideBrowserWindowOptions: childBrowserWindowOptions(childOptions) };
            }
            electron.shell.openExternal(url);
            return { action : 'deny' };
        });
        createdWindow.webContents.on('did-create-window', function(childWindow, details) {
            registerChildWindow(details.frameName, childWindow);
        });

        // A page that loads again registers what it listens to again
        createdWindow.webContents.on('did-navigate', function() {
            if (ctx.window !== createdWindow) return;
            ctx.launchListener = null;
            ctx.broadcastListeners = {};
            ctx.closeListener = null;
            ctx.closeAllowed = false;
        });

        // The user asks to close the window: a page that asked for it (see
        // onCloseRequest) is told and decides, the window stays until then.
        // Never while the app quits, nor for a page that cannot answer
        createdWindow.on('close', function(event) {
            if (ctx.window !== createdWindow) return;
            if (ctx.closeListener == null || ctx.closeAllowed || quitRequested) return;
            if (createdWindow.webContents.isCrashed()) return;
            event.preventDefault();
            try {
                ctx.closeListener();
            }
            catch (error) {
                // The page is gone: nothing holds its window
                ctx.closeListener = null;
                if (!createdWindow.isDestroyed()) createdWindow.close();
            }
        });
        createdWindow.on('unresponsive', function() {
            // A page that hangs is not asked: its window closes when asked to
            if (ctx.window === createdWindow) ctx.closeListener = null;
        });
        createdWindow.webContents.on('render-process-gone', function() {
            if (ctx.window === createdWindow) ctx.closeListener = null;
        });

        // Emitted when the window is closed.
        createdWindow.on('closed', function() {
            // Forget the context (unless another window replaced this one:
            // see ceramicSettings)
            if (ctx.window === createdWindow) {
                ctx.window = null;
                removeContext(ctx);
            }
            // The windows its page opened are drawn by that page: they go with it
            destroyChildWindows();
        });
    };

    // Handle ceramic app settings and events
    //

    api.ceramicSettings = function(settings) {

        settings.trace('settings.targetWidth=' + settings.targetWidth);
        settings.trace('settings.targetHeight=' + settings.targetHeight);
        settings.trace('settings.title=' + settings.title);
        settings.trace('settings.resizable=' + settings.resizable);
        settings.trace('settings.fullscreen=' + settings.fullscreen);

        ctx.resizable = !!settings.resizable;

        // The title bar and the frame are options of the window's creation: the
        // window is created again (still hidden) when it was made with other ones,
        // and they are kept for the next launch
        var wanted = {
            overlay: settings.titleBarStyle == 1,
            buttonsX: settings.trafficLightX,
            buttonsY: settings.trafficLightY,
            borderless: !!settings.borderless
        };
        if (keepWindowOptions) {
            writeWindowOptions(wanted);
            latestCreationOptions = wanted;
        }
        if (keepWindowOptions && !ctx.shown && !ctx.recreated && !sameWindowOptions(wanted, ctx.createdOptions)) {
            ctx.recreated = true;
            if (process.env.CERAMIC_RUNNER_DEBUG) {
                console.log('runner window created again: ' + JSON.stringify(ctx.createdOptions) + ' -> ' + JSON.stringify(wanted));
            }
            ctx.createdOptions = wanted;
            var previous = ctx.window;
            ctx.window = null;
            // The page of the new window gives its settings again. The former
            // window goes once this call (made by its page) has returned
            ctx.createWindow();
            setTimeout(function() {
                if (!previous.isDestroyed()) previous.destroy();
            }, 0);
            return;
        }

        ctx.window.setTitle(settings.title);
        ctx.window.setResizable(ctx.resizable);
        ctx.window.setFullScreenable(ctx.resizable);

        if (settings.fullscreen) {
            // We delay this call so that before setting window fullscreen,
            // Windowed version is set to target width & height
            setTimeout(function() {
                ctx.window.setFullScreen(true);
            }, 100);
        }

        if (process.platform == 'win32' || process.platform == 'linux') {
            ctx.window.removeMenu();
        }

        var targetWidth = settings.targetWidth;
        var targetHeight = settings.targetHeight;
        // if (process.platform == 'win32') {
        //     // Somehow, setContentSize() is not working as expected on windows,
        //     // so we are doing some hacky hardcoded magic instead :(
        //     targetWidth += 8;
        //     targetHeight += 93;
        //     ctx.window.setSize(targetWidth, targetHeight, false);
        // }
        // else {
            ctx.window.setContentSize(targetWidth, targetHeight, false);
        // }

        if (settings.minWidth > 0 || settings.minHeight > 0) {
            ctx.window.setMinimumSize(Math.max(64, settings.minWidth|0), Math.max(64, settings.minHeight|0));
        }

        if (settings.windowX != null && settings.windowY != null && settings.windowX >= 0 && settings.windowY >= 0) {
            // The position the app restores (kept inside the work area of its display)
            var area = electron.screen.getDisplayMatching({ x: settings.windowX, y: settings.windowY, width: targetWidth, height: targetHeight }).workArea;
            var x = Math.min(Math.max(settings.windowX, area.x), Math.max(area.x, area.x + area.width - targetWidth));
            var y = Math.min(Math.max(settings.windowY, area.y), Math.max(area.y, area.y + area.height - targetHeight));
            ctx.window.setPosition(Math.round(x), Math.round(y), false);
        }
        else if (ctx.bounds == null || ctx.bounds.x == null || ctx.bounds.y == null) {
            ctx.window.center();
        }
    };

    // Capture the window (webContents.capturePage) to the configured screenshot path,
    // then quit if requested. Exported so the ceramic app can trigger it on demand
    // (deterministic timing), via the @electron/remote bridge: electronRunner.takeScreenshot().
    // CERAMIC_RUNNER_DEBUG set: prints what the app gave the window (its menu bar,
    // its drag regions) when the screenshot is taken, for automated checks
    function printWindowDebug(done) {
        if (!process.env.CERAMIC_RUNNER_DEBUG || ctx.window == null) {
            done();
            return;
        }
        function describe(menu, depth) {
            var lines = [];
            for (var i = 0; i < menu.items.length; i++) {
                var item = menu.items[i];
                var text = new Array(depth + 1).join('  ') + (item.type == 'separator' ? '-' : item.label);
                if (item.accelerator) text += ' [' + item.accelerator + ']';
                if (item.role) text += ' role=' + item.role;
                if (item.enabled === false) text += ' disabled';
                lines.push(text);
                if (item.submenu != null) lines = lines.concat(describe(item.submenu, depth + 1));
            }
            return lines;
        }
        var menu = Menu.getApplicationMenu();
        console.log('runner menu:\n' + (menu != null ? describe(menu, 1).join('\n') : '  (none)'));
        console.log('runner window: ' + JSON.stringify(ctx.createdOptions) + ' minimum=' + JSON.stringify(ctx.window.getMinimumSize()));
        ctx.window.webContents.executeJavaScript(
            "(function() { var el = document.getElementById('ceramic-drag-regions'); if (el == null) return '(none)';" +
            " var out = []; for (var i = 0; i < el.children.length; i++) { var c = el.children[i];" +
            " out.push(c.style.getPropertyValue('-webkit-app-region') + ' ' + c.style.left + ',' + c.style.top + ' ' + c.style.width + 'x' + c.style.height); }" +
            " var canvas = document.getElementById('app'); for (var j = 0; j < el.children.length; j++) { var h = el.children[j];" +
            " if (h.style.getPropertyValue('-webkit-app-region') != 'no-drag') continue;" +
            " var x = parseFloat(h.style.left) + parseFloat(h.style.width) / 2, y = parseFloat(h.style.top) + parseFloat(h.style.height) / 2;" +
            " out.push('click at ' + x + ',' + y + ' reaches ' + (document.elementFromPoint(x, y) == canvas ? 'the canvas' : 'another element')); }" +
            " return out.join('\\n'); })()"
        ).then(function(regions) {
            console.log('runner drag regions:\n' + regions);
            done();
        }).catch(function(e) {
            console.log('runner drag regions: ' + e);
            done();
        });
    }

    function takeScreenshot() {
        if (screenshotPath == null || ctx.window == null) return;
        printWindowDebug(captureWindow);
    }

    function captureWindow() {
        if (screenshotPath == null || ctx.window == null) return;
        console.log("Take screenshot at path: " + screenshotPath);
        ctx.window.webContents.capturePage().then(function(image) {
            fs.writeFile(screenshotPath, image.toPNG(), function(err) {
                if (err)
                    console.error(err);
                if (screenshotThenQuit) {
                    app.quit();
                }
            });
        });
    }
    api.takeScreenshot = takeScreenshot;

    api.ceramicReady = function() {
        ctx.shown = true;
        anyPageReady = true;
        if (!keepHidden) {
            ctx.window.show();
        }

        // Screenshot on a fixed timer, UNLESS --screenshot-on-signal: then the app
        // calls exports.takeScreenshot() itself once its scene is ready.
        // (the main window only: the other ones are captured when they ask)
        if (screenshotPath != null && !screenshotOnSignal && ctx === mainContext()) {
            setTimeout(takeScreenshot, 100 + screenshotDelay * 1000);
        }
    };

    api.consoleLog = function(str) {
        console.log(str);
    };

    api.setFullscreen = function(fullscreen) {
        if (fullscreen) {
            ctx.window.setFullScreenable(true);
            ctx.window.setFullScreen(true);
        }
        else {
            if (ctx.window.isFullScreen()) {
                // Restore the fullscreenable state once the window has left fullscreen:
                // changing it before would prevent the window from leaving fullscreen
                ctx.window.once('leave-full-screen', function() {
                    ctx.window.setFullScreenable(ctx.resizable);
                });
                ctx.window.setFullScreen(false);
            }
            else {
                ctx.window.setFullScreenable(ctx.resizable);
            }
        }
    };

    // Resize the window so that its content gets the given size.
    // Returns true if the window is changing size (or will when leaving fullscreen).
    api.setWindowSize = function(width, height) {
        if (ctx.window == null || !(width > 0) || !(height > 0)) return false;

        if (ctx.window.isFullScreen()) {
            // Can't resize when fullscreen: apply the size when leaving it
            if (ctx.pendingSize == null) {
                ctx.window.once('leave-full-screen', function() {
                    var size = ctx.pendingSize;
                    ctx.pendingSize = null;
                    if (size != null) {
                        api.setWindowSize(size[0], size[1]);
                    }
                });
            }
            ctx.pendingSize = [width, height];
            return true;
        }

        if (ctx.window.isMaximized()) {
            ctx.window.unmaximize();
        }

        var size = ctx.window.getContentSize();
        if (size[0] == width && size[1] == height) return false;

        ctx.window.setContentSize(width, height, false);
        return true;
    };

    api.listenFullscreen = function(enterFullscreen, leaveFullscreen) {
        ctx.window.on('enter-full-screen', enterFullscreen);
        ctx.window.on('leave-full-screen', leaveFullscreen);
    };

    // Window buttons drawn by the app (borderless windows)
    //

    api.minimizeWindow = function() {
        if (ctx.window != null) ctx.window.minimize();
    };

    api.maximizeWindow = function() {
        if (ctx.window != null) ctx.window.maximize();
    };

    api.restoreWindow = function() {
        if (ctx.window != null) {
            if (ctx.window.isMaximized()) ctx.window.unmaximize();
            else if (ctx.window.isMinimized()) ctx.window.restore();
        }
    };

    api.isWindowMaximized = function() {
        return ctx.window != null && ctx.window.isMaximized();
    };

    api.getWindowPosition = function() {
        return ctx.window != null ? ctx.window.getPosition() : [0, 0];
    };

    // Moves the window (desktop coordinates), kept inside the work area of its
    // display. Returns true when the window moved.
    api.setWindowPosition = function(x, y) {
        if (ctx.window == null) return false;
        var size = ctx.window.getSize();
        var area = electron.screen.getDisplayMatching({ x: x, y: y, width: size[0], height: size[1] }).workArea;
        x = Math.round(Math.min(Math.max(x, area.x), Math.max(area.x, area.x + area.width - size[0])));
        y = Math.round(Math.min(Math.max(y, area.y), Math.max(area.y, area.y + area.height - size[1])));
        var current = ctx.window.getPosition();
        if (current[0] == x && current[1] == y) return false;
        ctx.window.setPosition(x, y, false);
        return true;
    };

    // Called with the position of the window when it moves
    api.listenMove = function(callback) {
        if (ctx.window == null) return;
        ctx.window.on('move', function() {
            var position = ctx.window.getPosition();
            callback(position[0], position[1]);
        });
    };

    api.setMinimumSize = function(width, height) {
        if (ctx.window != null && (width > 0 || height > 0)) {
            ctx.window.setMinimumSize(Math.max(64, width|0), Math.max(64, height|0));
        }
    };

    // Closes the window now: what the page calls once it decided (the
    // request to close it is not told again, see onCloseRequest)
    api.closeWindow = function() {
        ctx.closeAllowed = true;
        if (ctx.window != null) ctx.window.close();
    };

    // `listener()` is called when the user asks to close the window (its
    // close button, the shortcut of the system), and the window stays: the
    // page decides, and calls closeWindow() to close it. Without a listener
    // (the default) the window closes at once. Never called while the app
    // quits: the page then ends as before (see appQuitting)
    api.onCloseRequest = function(listener) {
        ctx.closeListener = listener;
        ctx.closeAllowed = false;
    };

    // Whether the app was asked to quit: what a page reads when it ends, to
    // tell a window the user closed from the end of the app
    api.appQuitting = function() {
        return quitRequested;
    };

    // Quits the app: every window of it, the ones of the other pages too
    api.quitApp = function() {
        quitRequested = true;
        app.quit();
    };

    // Whether the app quits once its last window is closed, on macOS too.
    // The default (false) leaves an app in single instance mode running
    // there without a window, as apps do on macOS. Not kept: asked by the
    // app each time it starts
    api.setQuitOnLastWindowClosed = function(enabled) {
        quitOnLastWindowClosed = !!enabled;
    };

    // Called with true or false when the window is maximized or restored
    api.listenMaximize = function(callback) {
        if (ctx.window == null) return;
        ctx.window.on('maximize', function() { callback(true); });
        ctx.window.on('unmaximize', function() { callback(false); });
    };

    // Moves the traffic lights of an overlay title bar (macOS): left of the close
    // button and top of the buttons, from the top left corner of the window
    api.setTrafficLightPosition = function(x, y) {
        if (ctx.window != null && process.platform == 'darwin' && ctx.window.setWindowButtonPosition != null && x >= 0 && y >= 0) {
            ctx.window.setWindowButtonPosition({ x: x, y: y });
        }
    };

    // Keeps the title bar and frame options for the next launch (they only apply
    // when the window is created)
    api.setCreationOptions = function(options) {
        if (keepWindowOptions) writeWindowOptions(options);
    };

    // More windows than the main one
    //
    // The page opens a window of its own with window.open('about:blank', name):
    // the window is in the same process as the page, which draws in it. The
    // features of window.open cannot say everything a window needs (frame, title
    // bar, parent...), so the page gives the options of the window it is about
    // to open first (prepareChildWindow), under the name it opens it with. Only
    // a name that was given that way is allowed to open a window: anything else
    // is a link, opened in the browser of the system as before.
    //
    // The functions below take the name of a window: the one given to
    // prepareChildWindow, or 'main' for the main window.

    // Each window of the app has its own names (see createContext): the
    // functions act on the windows of the page that calls them.

    function pendingChildWindow(url, frameName) {
        if (url != 'about:blank' || frameName == null || frameName === '') return null;
        var options = ctx.pendingChildren[frameName];
        if (options == null) return null;
        return options;
    }

    function raiseInWindowOrder(name) {
        var index = ctx.order.indexOf(name);
        if (index != -1) ctx.order.splice(index, 1);
        ctx.order.unshift(name);
    }

    // A window of this context got the focus (see 'browser-window-focus')
    ctx.windowFocused = function(focusedWindow) {
        if (focusedWindow === ctx.window) {
            raiseInWindowOrder('main');
            return;
        }
        for (var name in ctx.children) {
            if (ctx.children[name].window === focusedWindow) {
                raiseInWindowOrder(name);
                return;
            }
        }
    };

    // The options of a new BrowserWindow from the options given by the page
    function childBrowserWindowOptions(options) {
        var resizable = options.resizable !== false;
        var windowOptions = {
            width: Math.max(1, options.width|0),
            height: Math.max(1, options.height|0),
            useContentSize: true,
            show: !options.hidden && !keepHidden,
            resizable: resizable,
            fullscreenable: resizable,
            movable: true,
            title: options.title != null ? String(options.title) : appName,
            backgroundColor: options.transparent ? '#00000000' : '#000000',
            icon: path.join(__dirname, 'resources/AppIcon.png')
        };
        if (options.hasPosition) {
            windowOptions.x = options.x|0;
            windowOptions.y = options.y|0;
        }
        if (options.minWidth > 0 || options.minHeight > 0) {
            windowOptions.minWidth = Math.max(1, options.minWidth|0);
            windowOptions.minHeight = Math.max(1, options.minHeight|0);
        }
        // Title bar and frame, as for the main window
        applyCreationOptions(windowOptions, options);
        if (options.borderless && process.platform == 'win32') {
            // The shadow of the system (and the rounded corners of Windows 11)
            // only when asked: Windows only, as on native builds
            windowOptions.hasShadow = !!options.shadow;
            windowOptions.roundedCorners = !!options.shadow;
        }
        if (options.alwaysOnTop) windowOptions.alwaysOnTop = true;
        if (options.focusable === false) windowOptions.focusable = false;
        if (options.transparent) windowOptions.transparent = true;
        if (options.utility) windowOptions.skipTaskbar = true;
        if (options.parent != null) {
            var parent = windowNamed(options.parent);
            if (parent != null) windowOptions.parent = parent;
        }
        if (keepHidden) {
            // As the main window of a hidden run: never shown, still painted
            windowOptions.paintWhenInitiallyHidden = true;
        }
        return windowOptions;
    }

    function registerChildWindow(name, childWindow) {
        var options = ctx.pendingChildren[name];
        if (options == null) return;
        delete ctx.pendingChildren[name];
        ctx.children[name] = { window: childWindow, options: options };
        if (!options.hidden) raiseInWindowOrder(name);
        else ctx.order.push(name);

        if (process.platform == 'win32' || process.platform == 'linux') {
            childWindow.removeMenu();
        }

        if (options.hasPosition) {
            // The position asked is the one of the content, as everywhere else:
            // a window with a frame was placed by its frame
            var content = childWindow.getContentBounds();
            if (content.x != (options.x|0) || content.y != (options.y|0)) {
                api.setChildWindowPosition(name, options.x|0, options.y|0);
            }
        }

        // A window of the app opens no window itself: links go to the browser
        childWindow.webContents.setWindowOpenHandler(function(details) {
            electron.shell.openExternal(details.url);
            return { action: 'deny' };
        });

        childWindow.on('show', function() { raiseInWindowOrder(name); });
        childWindow.on('closed', function() {
            if (ctx.children[name] != null && ctx.children[name].window === childWindow) {
                delete ctx.children[name];
                var index = ctx.order.indexOf(name);
                if (index != -1) ctx.order.splice(index, 1);
            }
        });
    }

    function destroyChildWindows() {
        for (var name in ctx.children) {
            var childWindow = ctx.children[name].window;
            if (!childWindow.isDestroyed()) childWindow.destroy();
        }
    }
    ctx.destroyChildWindows = destroyChildWindows;

    function windowNamed(name) {
        if (name == 'main') return ctx.window;
        var entry = ctx.children[name];
        if (entry == null || entry.window.isDestroyed()) return null;
        return entry.window;
    }

    // Whether the windows this app opens are never shown (`--hidden`)
    api.childWindowsKeptHidden = keepHidden;

    // Gives the options of the window the page opens next under `name` with
    // window.open('about:blank', name): width, height, hasPosition, x, y, title,
    // resizable, minWidth, minHeight, hidden, borderless, shadow, overlay,
    // buttonsX, buttonsY, alwaysOnTop, focusable, transparent, utility, parent
    // (the name of another window). Sizes are those of the content.
    api.prepareChildWindow = function(name, options) {
        // A copy: the object given is a proxy of an object of the page
        var copy = {};
        var keys = ['width', 'height', 'hasPosition', 'x', 'y', 'title', 'resizable', 'minWidth', 'minHeight', 'hidden',
            'borderless', 'shadow', 'overlay', 'buttonsX', 'buttonsY', 'alwaysOnTop', 'focusable', 'transparent', 'utility', 'parent'];
        for (var i = 0; i < keys.length; i++) {
            var value = options[keys[i]];
            if (value !== undefined) copy[keys[i]] = value;
        }
        ctx.pendingChildren[String(name)] = copy;
    };

    // Forgets options given for a window that could not be opened
    api.cancelChildWindow = function(name) {
        delete ctx.pendingChildren[name];
    };

    api.childWindowExists = function(name) {
        return windowNamed(name) != null;
    };

    // Called with the name of what happened to a window opened by the page, of
    // what its page cannot see by itself: 'move' (with the position of its
    // content), 'minimize', 'restore', 'maximize', 'unmaximize',
    // 'enter-full-screen', 'leave-full-screen'
    api.listenChildWindow = function(name, callback) {
        var target = name != 'main' ? windowNamed(name) : null;
        if (target == null) return;
        var names = ['minimize', 'restore', 'maximize', 'unmaximize', 'enter-full-screen', 'leave-full-screen'];
        names.forEach(function(eventName) {
            target.on(eventName, function() { callback(eventName, 0, 0); });
        });
        target.on('move', function() {
            if (target.isDestroyed()) return;
            var bounds = target.getContentBounds();
            callback('move', bounds.x, bounds.y);
        });
    };

    // x, y, width and height of the content of a window on the desktop, then 1
    // or 0 for: visible, minimized, maximized, focused, fullscreen
    api.getChildWindowState = function(name) {
        var target = windowNamed(name);
        if (target == null) return null;
        var bounds = target.getContentBounds();
        return [
            bounds.x, bounds.y, bounds.width, bounds.height,
            target.isVisible() ? 1 : 0, target.isMinimized() ? 1 : 0, target.isMaximized() ? 1 : 0,
            target.isFocused() ? 1 : 0, target.isFullScreen() ? 1 : 0
        ];
    };

    // Moves a window so that its content is at x, y on the desktop. Not kept
    // inside the work area: a window that follows the pointer goes anywhere
    api.setChildWindowPosition = function(name, x, y) {
        var target = windowNamed(name);
        if (target == null) return false;
        var bounds = target.getBounds();
        var content = target.getContentBounds();
        target.setPosition(Math.round(x - (content.x - bounds.x)), Math.round(y - (content.y - bounds.y)), false);
        return true;
    };

    // Whether the mouse goes through a window to what is under it (the window
    // that shows a drag under the pointer): it then gets no mouse event
    api.setChildWindowIgnoresMouse = function(name, ignores) {
        var target = name != 'main' ? windowNamed(name) : null;
        if (target == null) return false;
        target.setIgnoreMouseEvents(!!ignores);
        return true;
    };

    api.setChildWindowSize = function(name, width, height) {
        var target = windowNamed(name);
        if (target == null || !(width > 0) || !(height > 0)) return false;
        if (target.isFullScreen()) return false;
        if (target.isMaximized()) target.unmaximize();
        target.setContentSize(Math.round(width), Math.round(height), false);
        return true;
    };

    api.setChildWindowMinimumSize = function(name, width, height) {
        var target = windowNamed(name);
        if (target != null) target.setMinimumSize(Math.max(1, width|0), Math.max(1, height|0));
    };

    api.setChildWindowTitle = function(name, title) {
        var target = windowNamed(name);
        if (target != null) target.setTitle(String(title));
    };

    api.showChildWindow = function(name) {
        var target = windowNamed(name);
        if (target == null || keepHidden) return;
        if (target.isMinimized()) target.restore();
        var entry = ctx.children[name];
        // A window that never takes the keyboard is shown without taking it
        if (entry != null && entry.options.focusable === false) target.showInactive();
        else target.show();
    };

    api.hideChildWindow = function(name) {
        var target = windowNamed(name);
        if (target != null) target.hide();
    };

    api.minimizeChildWindow = function(name) {
        var target = windowNamed(name);
        if (target != null) target.minimize();
    };

    api.maximizeChildWindow = function(name) {
        var target = windowNamed(name);
        if (target != null) target.maximize();
    };

    api.restoreChildWindow = function(name) {
        var target = windowNamed(name);
        if (target == null) return;
        if (target.isMinimized()) target.restore();
        else if (target.isMaximized()) target.unmaximize();
    };

    api.focusChildWindow = function(name) {
        var target = windowNamed(name);
        if (target == null || keepHidden) return;
        var entry = ctx.children[name];
        if (entry != null && entry.options.focusable === false) return;
        if (target.isMinimized()) target.restore();
        target.show();
        target.focus();
    };

    api.setChildWindowFullscreen = function(name, fullscreen) {
        var target = windowNamed(name);
        if (target == null) return false;
        if (name == 'main') {
            api.setFullscreen(fullscreen);
            return true;
        }
        if (fullscreen) target.setFullScreenable(true);
        target.setFullScreen(!!fullscreen);
        return true;
    };

    // Moves the traffic lights of an overlay title bar (macOS)
    api.setChildWindowButtonPosition = function(name, x, y) {
        var target = windowNamed(name);
        if (target != null && process.platform == 'darwin' && target.setWindowButtonPosition != null && x >= 0 && y >= 0) {
            target.setWindowButtonPosition({ x: Math.round(x), y: Math.round(y) });
        }
    };

    // Closes a window opened by the page, without asking its page (the page
    // asked for it). The main window is not closed this way
    api.closeChildWindow = function(name) {
        if (name == 'main') return;
        var target = windowNamed(name);
        if (target != null) target.destroy();
    };

    // The work area of the display a window is on: x, y, width, height
    api.getChildWindowWorkArea = function(name) {
        var target = windowNamed(name);
        if (target == null) return null;
        var area = electron.screen.getDisplayMatching(target.getBounds()).workArea;
        return [area.x, area.y, area.width, area.height];
    };

    // Where the pointer is on the desktop
    api.getCursorScreenPoint = function() {
        var point = electron.screen.getCursorScreenPoint();
        return [point.x, point.y];
    };

    // For each display: x, y, width, height of its work area, then its scale
    api.getDisplays = function() {
        var result = [];
        var displays = electron.screen.getAllDisplays();
        for (var i = 0; i < displays.length; i++) {
            var area = displays[i].workArea;
            result.push(area.x, area.y, area.width, area.height, displays[i].scaleFactor);
        }
        return result;
    };

    // The name of the window of the app under a point of the desktop, the one in
    // front when several are (see ctx.order; a window that stays above the
    // others is in front of those that do not), or null. A tool window that
    // never takes the keyboard is never answered (as on native builds): it is
    // what follows the pointer, and the question is what is under it.
    api.childWindowAtPoint = function(x, y) {
        for (var pass = 0; pass < 2; pass++) {
            for (var i = 0; i < ctx.order.length; i++) {
                var name = ctx.order[i];
                var target = windowNamed(name);
                if (target == null || !target.isVisible() || target.isMinimized()) continue;
                var entry = ctx.children[name];
                if (entry != null && entry.options.focusable === false && entry.options.utility) continue;
                if (target.isAlwaysOnTop() != (pass == 0)) continue;
                var bounds = target.getBounds();
                if (x >= bounds.x && y >= bounds.y && x < bounds.x + bounds.width && y < bounds.y + bounds.height) return name;
            }
        }
        return null;
    };

    // Native menu bar (macOS)
    //

    // Builds the application menu from `menus` (Ceramic menu items as plain
    // objects: id, kind, title, key, modifiers, role, enabled, checked, items).
    // `onAction(id)` runs an item chosen with the mouse. An item chosen with its
    // shortcut is not run here: the page got the key first and the app decides
    // whether the item runs (as on native builds, where the keystroke is delivered
    // to the app before the menu). Items with a role of the system (hide, minimize,
    // zoom, full screen...) are done by the system.
    api.setMenuBar = function(menus, onAction, onWillOpen) {
        if (process.platform != 'darwin') return;
        ctx.menuItemsById = {};
        var template = [];
        // The first menu is the application menu
        for (var i = 0; i < menus.length; i++) {
            template.push(menuTemplate(menus[i], onAction, onWillOpen, true));
        }
        var menu = Menu.buildFromTemplate(template);
        ctx.menu = menu;
        // The application has one menu bar: the one of its window in front
        // (see 'browser-window-focus')
        if (menuOwner == null || menuOwner === ctx || contextOfWindow(BrowserWindow.getFocusedWindow()) === ctx) {
            menuOwner = ctx;
            Menu.setApplicationMenu(menu);
        }
        collectMenuItems(menu);
        // Opening a menu: the app tells which items are enabled now
        for (var m = 0; m < menu.items.length; m++) {
            var submenu = menu.items[m].submenu;
            if (submenu != null && onWillOpen != null) {
                submenu.on('menu-will-show', function() { onWillOpen(); });
            }
        }
    };

    // Enables or disables items: `states` maps item ids to booleans
    api.setMenuItemsEnabled = function(states) {
        for (var id in states) {
            var item = ctx.menuItemsById[id];
            if (item != null) item.enabled = !!states[id];
        }
    };

    function collectMenuItems(menu) {
        for (var i = 0; i < menu.items.length; i++) {
            var item = menu.items[i];
            if (item.id != null && item.id !== '') ctx.menuItemsById[item.id] = item;
            if (item.submenu != null) collectMenuItems(item.submenu);
        }
    }

    function menuAccelerator(key, modifiers) {
        if (key == null || key === '') return undefined;
        var names = {
            space: 'Space', backspace: 'Backspace', escape: 'Escape', tab: 'Tab', enter: 'Return',
            up: 'Up', down: 'Down', left: 'Left', right: 'Right', pageup: 'PageUp', pagedown: 'PageDown',
            home: 'Home', end: 'End', 'delete': 'Delete', insert: 'Insert', '+': 'Plus'
        };
        var name = names[key];
        if (name == null) name = /^f[0-9]+$/.test(key) ? key.toUpperCase() : key.toUpperCase();
        var parts = [];
        // Ceramic's KeyModifiers: 1 shift, 2 control, 4 alt, 8 meta
        if (modifiers & 8) parts.push('Command');
        if (modifiers & 2) parts.push('Control');
        if (modifiers & 4) parts.push('Alt');
        if (modifiers & 1) parts.push('Shift');
        parts.push(name);
        return parts.join('+');
    }

    // Ceramic's MenuItemRole values done by the system, as Electron roles
    var systemRoles = { 8: 'hide', 9: 'hideOthers', 10: 'unhide', 11: 'minimize', 12: 'zoom', 13: 'togglefullscreen' };

    function menuTemplate(item, onAction, onWillOpen, topLevel) {
        // kind: 0 action, 1 separator, 2 submenu, 3 services
        if (item.kind == 1) return { type: 'separator' };
        if (item.kind == 3) return { label: item.title, role: 'services' };
        if (item.kind == 2) {
            var entry = { id: String(item.id), label: item.title, submenu: [] };
            if (item.role == 7 && topLevel) entry.role = 'windowMenu';
            var children = item.items != null ? item.items : [];
            for (var i = 0; i < children.length; i++) {
                entry.submenu.push(menuTemplate(children[i], onAction, onWillOpen, false));
            }
            if (entry.role == 'windowMenu') {
                // Electron's window menu fills its own items: keep the app's
                delete entry.role;
            }
            return entry;
        }
        var result = {
            id: String(item.id),
            label: item.title,
            enabled: item.enabled !== false,
            accelerator: menuAccelerator(item.key, item.modifiers)
        };
        if (item.checked) {
            result.type = 'checkbox';
            result.checked = true;
        }
        var role = systemRoles[item.role];
        if (role != null) {
            result.role = role;
            return result;
        }
        result.click = function(menuItem, browserWindow, event) {
            // A shortcut reached the page first, which decides (see setMenuBar)
            if (event != null && event.triggeredByAccelerator) return;
            if (onAction != null) onAction(item.id);
        };
        return result;
    }
    // More windows of the app
    //
    // Another window of the app loads the app again, in a process of its own,
    // with arguments of its own: what a second launch of the app would be,
    // inside the same application. Each one has an id (a number).

    // Opens a window of the app that gets `args` (an array of strings) as its
    // arguments. `options`: where it opens (x, y, width, height, each one
    // optional), before its app gives its settings. Returns its id.
    api.openAppWindow = function(args, options) {
        var copy = [];
        if (args != null) {
            for (var i = 0; i < args.length; i++) copy.push(String(args[i]));
        }
        var bounds = null;
        if (options != null) {
            bounds = {};
            var keys = ['x', 'y', 'width', 'height'];
            for (var k = 0; k < keys.length; k++) {
                var value = options[keys[k]];
                if (value != null) bounds[keys[k]] = value;
            }
        }
        return openAppWindow(copy, bounds);
    };

    // The arguments of this window: those of the process for the first window
    // (without the ones of the runner), those given to openAppWindow for another
    api.windowArguments = function() {
        return ctx.args.slice();
    };

    // The id of this window
    api.appWindowId = function() {
        return ctx.id;
    };

    // The ids of the windows of the app, in the order they were opened
    api.appWindows = function() {
        return contexts.map(function(other) { return other.id; });
    };

    // A window of the app, as JSON: id, title, args, focused, visible,
    // minimized (null when there is no such window)
    api.appWindowInfo = function(id) {
        var other = contextWithId(id);
        if (other == null || other.window == null) return null;
        return JSON.stringify({
            id: other.id,
            title: other.window.getTitle(),
            args: other.args,
            focused: contextOfWindow(BrowserWindow.getFocusedWindow()) === other,
            visible: other.window.isVisible(),
            minimized: other.window.isMinimized()
        });
    };

    // Brings a window of the app to the front. Returns false when there is no such window
    api.focusAppWindow = function(id) {
        var other = contextWithId(id);
        if (other == null || other.window == null) return false;
        if (keepHidden) return true;
        if (other.window.isMinimized()) other.window.restore();
        other.window.show();
        other.window.focus();
        return true;
    };

    // Single instance mode: a launch of the app while it runs hands its
    // arguments to the running instance (see onLaunchArguments) and quits at
    // once. Kept for the next launches, which have to know before they open
    // a window. Returns false when another instance holds the mode already:
    // it got the arguments of this one, which should quit. An automated run
    // (hidden, screenshot) is never the single instance of anything.
    api.setSingleInstance = function(enabled) {
        if (!keepWindowOptions) return true;
        writeSingleInstanceWanted(!!enabled);
        if (enabled) {
            if (!singleInstanceLocked) {
                singleInstanceLocked = app.requestSingleInstanceLock(singleInstanceData());
            }
            return singleInstanceLocked;
        }
        if (singleInstanceLocked) {
            app.releaseSingleInstanceLock();
            singleInstanceLocked = false;
        }
        return true;
    };

    api.isSingleInstance = function() {
        return singleInstanceLocked;
    };

    // `listener(args, cwd)` gets the arguments and the working directory of a
    // launch of the app while it runs (single instance mode), and the files
    // the system asks the app to open (macOS, with an empty cwd). The focused
    // window of the app gets them, else the first one that listens. With no
    // listener at all, the app is brought to the front.
    api.onLaunchArguments = function(listener) {
        ctx.launchListener = listener;
        if (listener != null && pendingLaunches.length > 0) {
            var pending = pendingLaunches;
            pendingLaunches = [];
            for (var i = 0; i < pending.length; i++) {
                callLaunchListener(ctx, pending[i].args, pending[i].cwd);
            }
        }
    };

    // Tells the other windows of the app: their listeners of `channel` get
    // `message` (a string, JSON for anything else) and the id of this window.
    // Returns the number of windows that listen.
    api.broadcast = function(channel, message) {
        channel = String(channel);
        message = message != null ? String(message) : null;
        var count = 0;
        for (var i = 0; i < contexts.length; i++) {
            var other = contexts[i];
            if (other === ctx) continue;
            var listeners = other.broadcastListeners[channel];
            if (listeners == null || listeners.length == 0) continue;
            count++;
            for (var n = 0; n < listeners.length; n++) {
                try {
                    listeners[n](message, ctx.id);
                }
                catch (e) {
                    console.error('Broadcast listener failed: ' + e);
                }
            }
        }
        return count;
    };

    // `listener(message, fromId)` gets what the other windows broadcast on `channel`
    api.onBroadcast = function(channel, listener) {
        channel = String(channel);
        if (ctx.broadcastListeners[channel] == null) ctx.broadcastListeners[channel] = [];
        ctx.broadcastListeners[channel].push(listener);
    };

    // Records that this window owns `key` (the path of what it shows, for
    // instance), until it closes or releases it. When another window owns it
    // already, nothing is recorded and the id of that window is returned (see
    // focusAppWindow), else null.
    api.claim = function(key) {
        key = String(key);
        var owner = claims[key];
        if (owner != null && owner !== ctx.id && contextWithId(owner) != null) return owner;
        claims[key] = ctx.id;
        return null;
    };

    api.release = function(key) {
        key = String(key);
        if (claims[key] === ctx.id) delete claims[key];
    };

    // What the page puts in the names of the windows it opens, after which
    // it is free to name them: Electron knows a window opened by a page by
    // its name whatever page opened it (opening one under a name another
    // page of the app uses would give that other window instead of a new
    // one). Empty for the first window of the app.
    api.childWindowPrefix = ctx.id == 1 || ctx.id == null ? '' : 'w' + ctx.id + '-';

    // What does not depend on the window
    api.app = app;
    api.Menu = Menu;
    api.MenuItem = MenuItem;
    api.electronDev = process.env.ELECTRON_DEV;
    api.dirname = __dirname;
    api.isCeramicRunner = true;
    api.appFiles = appFiles;
    Object.defineProperty(api, 'mainWindow', { enumerable: true, get: function() { return ctx.window; } });
    Object.defineProperty(api, 'serverPort', { enumerable: true, get: function() { return exports.serverPort; } });
    Object.defineProperty(api, 'appUrl', { enumerable: true, get: function() { return exports.appUrl; } });
    api.ceramicNativeBridgeSend = function(message) {
        if (nativeBridgeSend != null) nativeBridgeSend(message);
    };

    return api;
}

// What the page of a window of the app uses: the functions of the runner
// bound to its window. `webContentsId`: the id of the web contents of the page
// (require('@electron/remote').getCurrentWebContents().id). null when no
// window of the app has such web contents.
exports.forWindow = function(webContentsId) {
    for (var i = 0; i < contexts.length; i++) {
        var ctx = contexts[i];
        if (ctx.window != null && !ctx.window.isDestroyed() && ctx.window.webContents.id === webContentsId) {
            return ctx.api;
        }
    }
    return null;
};

// The same functions, on the main window (the first window of the app): what
// the runner exported when the app had one window
(function() {
    var template = buildApi({});
    Object.keys(template).forEach(function(name) {
        var descriptor = Object.getOwnPropertyDescriptor(template, name);
        if (typeof descriptor.value != 'function' || exports.hasOwnProperty(name)) return;
        exports[name] = function() {
            var main = mainContext();
            if (main == null) return undefined;
            return main.api[name].apply(null, arguments);
        };
    });
})();

// Whether the windows this app opens are never shown (`--hidden`)
exports.childWindowsKeptHidden = keepHidden;
exports.childWindowPrefix = '';

// The function that sends to the native bridge, once it is connected
let nativeBridgeSend = null;

// Create http server
//
let port = 49103;
const server = express();

// Enable CORS
server.use(function(req, res, next) {
  res.header("Access-Control-Allow-Origin", "*");
  res.header("Access-Control-Allow-Headers", "Origin, X-Requested-With, Content-Type, Accept");
  next();
});

// Serve static files through express
// TODO make path dynamic
server.use(express.static(appFiles));

// Listen to a free port
detect(port, (err, _port) => {

    if (err) {
        console.error(err);
    }

    if (port != _port) {
        // Other port suggested
        port = _port;
    }

    console.log('Create http server: http://127.0.0.1:' + port + '');

    // Dispatch info
    var expressServer = server.listen(port);
    appUrl = 'http://localhost:' + port;

    exports.serverPort = port;
    exports.appUrl = appUrl;

    if (useNativeBridge) {

        // Websocket server to plug ceramic native bridge
        //

        const WebSocket = require('ws');

        // Listen to another free port
        var wsport = 49113;
        detect(wsport, (err, _wsport) => {

            if (err) {
                console.error(err);
            }

            if (wsport != _wsport) {
                // Other port suggested
                wsport = _wsport;
            }

            let _ws = null;
            const WebSocket = require('ws');

            console.log('Create websocket server to connect native bridge (port: ' + wsport + ')');

            const wss = new WebSocket.Server({
                port: wsport,
                perMessageDeflate: false
            });

            wss.on('connection', function(ws) {

                console.log('Received websocket connection');
                _ws = ws;

                ws.on('message', function(raw) {
                    var main = mainContext();
                    if (main != null && main.window != null)
                        main.window.webContents.send('ceramic-native-bridge', ''+raw);
                });

                ws.on('error', function(err) {
                    _ws = null;
                    console.error('Websocket error: ' + err);
                });

                ws.on('close', function() {
                    _ws = null;
                    console.log('Websocket connection closed');
                });

            });

            wss.on('error', function(err) {
                console.error('Error when creating websocket server: ' + err);
            });

            nativeBridgeSend = function(message) {
                if (_ws != null) {
                    _ws.send(''+message);
                }
            };

        });

        // Start native bridge
        //
        var bridgePath = null;
        var platform = null;
        if (process.platform == 'darwin') {
            // The bundle is named after the display name of the bridge project. One built before it was is still found
            bridgePath = path.normalize(path.join(__dirname, '../bridge/project/mac/Ceramic Native Bridge.app/Contents/MacOS/ceramic-native-bridge'));
            if (!fs.existsSync(bridgePath)) {
                bridgePath = path.normalize(path.join(__dirname, '../bridge/project/mac/ceramic-native-bridge.app/Contents/MacOS/ceramic-native-bridge'));
            }
            platform = 'mac';
        }
        else if (process.platform == 'win32') {
            bridgePath = path.normalize(path.join(__dirname, '../bridge/project/windows/ceramic-native-bridge.exe'));
            platform = 'windows';
        }
        else {
            bridgePath = path.normalize(path.join(__dirname, '../bridge/project/linux/ceramic-native-bridge'));
            platform = 'linux';
        }

        if (bridgePath != null) {

            console.log('bridge path ' + bridgePath);

            function runBridge() {

                var proc = spawn(bridgePath, ['' + wsport], {
                    stdio: 'inherit'
                });

                app.on('window-all-closed', function() {
                    // Kill bridge when all windows are closed
                    proc.kill();
                });
            }

            if (fs.existsSync(bridgePath)) {
                runBridge();
            }
            else {
                // Need to build native bridge first?
                console.log('Native bridge not built yet. Building...');
                var nodeCmd = path.normalize(path.join(__dirname, '../tools/node'));
                if (process.platform == 'win32') {
                    nodeCmd += '.cmd';
                }
                var ceramicPath = path.normalize(path.join(__dirname, '../tools/ceramic'));
                var bridgeProjectPath = path.normalize(path.join(__dirname, '../bridge'));
                var buildProc = spawn(nodeCmd, [ceramicPath, 'clay', 'build', platform, '--setup', '--assets'], {
                    stdio: 'inherit',
                    cwd: bridgeProjectPath
                });

                buildProc.on('close', function(code) {
                    if (code == 0) {
                        if (fs.existsSync(bridgePath)) {
                            console.log('Finished building bridge, run it...')
                            runBridge();
                        }
                    }
                });
            }
        }

    }

});

// Check for file changes
if (watchFile != null) {
    fs.watchFile(path.join(appFiles, watchFile), function(curr, prev) {
        for (var i = 0; i < contexts.length; i++) {
            if (contexts[i].window != null) contexts[i].window.reload();
        }
    });
}

process.on('SIGINT', () => {
    app.quit();
});

process.on('SIGTERM', () => {
    app.quit();
});
