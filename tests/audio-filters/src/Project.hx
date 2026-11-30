package;

import ceramic.Color;
import ceramic.Entity;
import ceramic.InitSettings;

/**
 * Stress test of the audio filters (see `check.sh`). Nothing is shown on
 * screen and nothing is played: the app refuses to start a sound unless
 * the audio engine runs on its null device.
 */
class Project extends Entity {

    function new(settings:InitSettings) {

        super();

        settings.antialiasing = 0;
        settings.background = Color.BLACK;
        settings.targetWidth = 320;
        settings.targetHeight = 240;
        settings.scaling = FIT;

        app.onceReady(this, ready);

    }

    function ready() {

        new AudioFiltersTest();

    }

}
