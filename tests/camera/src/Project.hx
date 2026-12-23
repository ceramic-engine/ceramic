package;

import ceramic.App;
import ceramic.Camera;
import ceramic.Entity;
import ceramic.InitSettings;

/**
 * Checks of `ceramic.Camera` (see `check.sh`): without `followTime` the camera moves
 * exactly as it did before the spring existed, with `followTime` it reaches its target
 * without overshooting, and `Camera.smoothDamp()` gives the values of the reference.
 */
class Project extends Entity {

    var checks = 0;

    var failures = 0;

    function new(settings:InitSettings) {

        super();

        settings.targetWidth = 320;
        settings.targetHeight = 180;

        App.app.onceReady(this, ready);

    }

    function ready() {

        for (fps in [60, 120]) {
            sameAsBefore(fps);
            spring(fps);
            sameAsReference(fps);
        }
        springStops();

        App.app.logger.info('camera: $checks checks, $failures failed');
        #if (headless && nodejs)
        js.Node.process.exit(failures == 0 ? 0 : 1);
        #end

    }

    function check(name:String, ok:Bool):Void {

        checks++;
        if (!ok) {
            failures++;
            App.app.logger.error('FAILED $name');
        }

    }

    function newCamera():Camera {

        final camera = new Camera();
        camera.viewportWidth = 320;
        camera.viewportHeight = 180;
        camera.contentWidth = 1000;
        camera.contentHeight = 600;
        camera.followTarget = true;
        camera.pos(300, 300);
        return camera;

    }

    /**
     * The walk of the target: right, then a diagonal, a stop, back to the left edge
     * of the content, and a last stop.
     */
    function targetAt(time:Float, x:Bool):Float {

        if (time < 2) return x ? 300 + 90 * time : 300;
        if (time < 3) return x ? 480 + 60 * (time - 2) : 300 + 60 * (time - 2);
        if (time < 4) return x ? 540 : 360;
        if (time < 8) return x ? Math.max(20, 540 - 150 * (time - 4)) : 360;
        return x ? 20 : 360;

    }

    /**
     * Without `followTime`: the same positions as the code from before the spring.
     */
    function sameAsBefore(fps:Int):Void {

        final camera = newCamera();
        final before = new CameraBefore();
        var different = 0;
        for (i in 0...fps * 10) {
            final time = i / fps;
            camera.target(targetAt(time, true), targetAt(time, false));
            before.targetX = camera.targetX;
            before.targetY = camera.targetY;
            camera.update(1 / fps);
            before.update(1 / fps);
            if (camera.x != before.x || camera.y != before.y) different++;
        }
        check('$fps fps, no spring: same positions as before ($different different)', different == 0);
        check('$fps fps, no spring: the camera moved', camera.x != 300);

    }

    /**
     * With `followTime`: never ahead of the dead zone, never back while the target
     * goes one way, and placed on the edge of the dead zone once the target has stopped.
     */
    function spring(fps:Int):Void {

        final camera = newCamera();
        camera.followTime = 0.14;
        final zoneX = camera.deadZoneX * 320;
        final zoneY = camera.deadZoneY * 180;
        var ahead = 0;
        var backwards = 0;
        var settledX = 0.0;
        for (i in 0...fps * 10) {
            final time = i / fps;
            camera.target(targetAt(time, true), targetAt(time, false));
            final previousX = camera.x;
            camera.update(1 / fps);
            // Going right, a camera that moves stays behind the left edge of the dead zone
            if (time < 4 && camera.x != previousX && camera.x > camera.targetX - zoneX + 0.000001) ahead++;
            if (time < 4 && camera.x < previousX) backwards++;
            if (time > 4 && camera.x > previousX) backwards++;
            if (i == fps * 4 - 1) settledX = camera.x;
        }
        check('$fps fps, spring: never ahead of the dead zone ($ahead)', ahead == 0);
        check('$fps fps, spring: never backwards ($backwards)', backwards == 0);
        check('$fps fps, spring: on the edge of the dead zone at the stop ($settledX)', settledX == 540 - zoneX);
        check('$fps fps, spring: on the edge of the dead zone on y (${camera.y})', camera.y == 360 - zoneY);
        check('$fps fps, spring: stopped by the content bounds (${camera.x})', camera.x == 160);

    }

    /**
     * `Camera.smoothDamp()` gives exactly the values of the function it is copied from.
     */
    function sameAsReference(fps:Int):Void {

        var different = 0;
        for (smoothTime in [0.05, 0.14, 0.5]) {
            var value = 0.0;
            var velocity = 0.0;
            var expected = 0.0;
            var expectedVelocity = 0.0;
            for (i in 0...fps * 4) {
                final target = targetAt(i / fps + 1, true);
                value = Camera.smoothDamp(value, target, velocity, smoothTime, 1 / fps, 0.01);
                velocity = Camera.smoothDampVelocity;
                expected = referenceSmoothDamp(expected, target, expectedVelocity, smoothTime, 1 / fps, 0.01);
                expectedVelocity = referenceVelocity;
                if (value != expected || velocity != expectedVelocity) different++;
            }
        }
        check('$fps fps, smoothDamp: same values as the reference ($different different)', different == 0);

    }

    /**
     * A target that comes back inside the dead zone: the camera slows down and stops,
     * the same way to the left and to the right. `stabilize()` places it at once.
     */
    function springStops():Void {

        var moved = [0.0, 0.0];
        for (side in 0...2) {
            final direction = side == 0 ? 1 : -1;
            final camera = newCamera();
            camera.followTime = 0.14;
            camera.pos(500, 300);
            for (i in 0...60) {
                // Half a second ahead, then on the camera itself
                camera.target(i < 30 ? 500 + direction * (20 + i * 3) : camera.x, 300);
                final previous = camera.x;
                camera.update(1 / 60);
                if (i >= 30) moved[side] += camera.x - previous;
                if (i == 59) check('spring, side $direction: stopped inside the dead zone', camera.x == previous);
            }
            check('spring, side $direction: slows down inside the dead zone (${moved[side]})', moved[side] * direction > 0.5);
        }
        check('spring: the same stop on both sides', Math.abs(moved[0] + moved[1]) < 0.000001);

        final camera = newCamera();
        camera.followTime = 0.14;
        camera.target(700, 400);
        camera.stabilize();
        check('spring: stabilize reaches the dead zone (${camera.x}, ${camera.y})',
            Math.abs(camera.x - (700 - camera.deadZoneX * 320)) < 0.02 && Math.abs(camera.y - (400 - camera.deadZoneY * 180)) < 0.02);
        final x = camera.x;
        camera.update(1 / 60);
        check('spring: no motion left after stabilize', Math.abs(camera.x - x) < 0.02);

    }

    static var referenceVelocity:Float = 0;

    /**
     * The spring that `Camera.smoothDamp()` is copied from, kept here as it was.
     */
    static function referenceSmoothDamp(current:Float, target:Float, velocity:Float, smoothTime:Float, delta:Float, snap:Float):Float {

        final omega = 2 / smoothTime;
        final x = omega * delta;
        final decay = 1 / (1 + x + 0.48 * x * x + 0.235 * x * x * x);
        final change = current - target;
        final temp = (velocity + omega * change) * delta;
        var newVelocity = (velocity - omega * temp) * decay;
        var next = target + (change + temp) * decay;
        if ((target - current > 0) == (next > target)) {
            next = target;
            newVelocity = 0;
        }
        if (Math.abs(next - target) < snap && Math.abs(newVelocity) * delta < snap) {
            next = target;
            newVelocity = 0;
        }
        referenceVelocity = newVelocity;
        return next;

    }

}

/**
 * The follow of `ceramic.Camera` as it was before the spring, with the default settings
 * and the sizes used by `Project.newCamera()`.
 */
class CameraBefore {

    public var x:Float = 300;
    public var y:Float = 300;
    public var targetX:Float = 0;
    public var targetY:Float = 0;

    final followTarget = true;
    final clampToContentBounds = true;
    final brakeNearBoundsX = 0.02;
    final brakeNearBoundsY = 0.03;
    final trackSpeedX = 20.0;
    final trackSpeedY = 15.0;
    final trackCurve = 0.8;
    final zoom = 1.0;
    final deadZoneX = 0.04;
    final deadZoneY = 0.1;
    final frictionX = 1.0;
    final frictionY = 1.0;
    final contentWidth = 1000.0;
    final contentHeight = 600.0;
    final viewportWidth = 320.0;
    final viewportHeight = 180.0;
    final movementThreshold = 0.00001;

    public function new() {}

    public function update(delta:Float):Void {

        if (contentWidth <= 0 || contentHeight <= 0) {
            return;
        }

        var invertedZoom = 1.0 / zoom;

        var speedX = delta * trackSpeedX * zoom;
        var speedY = delta * trackSpeedY * zoom;

        var dx:Float = 0;
        var dy:Float = 0;

        // Follow target (if any)
        if (followTarget) {
            var angle = Math.atan2(targetY - y, targetX - x);
            var distanceX = Math.abs(targetX - x);
            if (distanceX >= deadZoneX * viewportWidth * invertedZoom) {
                dx += Math.cos(angle) * (trackCurve * (distanceX - deadZoneX * viewportWidth * invertedZoom)) * speedX;
                if (dx > distanceX)
                    dx = distanceX;
            }
            var distanceY = Math.abs(targetY - y);
            if (distanceY >= deadZoneY * viewportHeight * invertedZoom) {
                dy += Math.sin(angle) * (trackCurve * (distanceY - deadZoneY * viewportHeight * invertedZoom)) * speedY;
                if (dy > distanceY)
                    dy = distanceY;
            }
        }

        var frictionX:Float = this.frictionX;
        var frictionY:Float = this.frictionY;
        if (clampToContentBounds) {

            // "brake" when approaching bounds

            var brakeDistanceX = brakeNearBoundsX * viewportWidth * invertedZoom;
            if (dx < 0) {
                var brakeRatio = (x - viewportWidth * invertedZoom * 0.5) / brakeDistanceX;
                if (brakeRatio < 0)
                    brakeRatio = 0;
                if (brakeRatio > 1)
                    brakeRatio = 1;
                frictionX *= brakeRatio;
            }
            else if (dx > 0) {
                var brakeRatio = ((contentWidth - viewportWidth * invertedZoom * 0.5) - x) / brakeDistanceX;
                if (brakeRatio < 0)
                    brakeRatio = 0;
                if (brakeRatio > 1)
                    brakeRatio = 1;
                frictionX *= brakeRatio;
            }
            var brakeDistanceY = brakeNearBoundsY * viewportHeight * invertedZoom;
            if (dy < 0) {
                var brakeRatio = (y - viewportHeight * invertedZoom * 0.5) / brakeDistanceY;
                if (brakeRatio < 0)
                    brakeRatio = 0;
                if (brakeRatio > 1)
                    brakeRatio = 1;
                frictionY *= brakeRatio;
            }
            else if (dy > 0) {
                var brakeRatio = ((contentHeight - viewportHeight * invertedZoom * 0.5) - y) / brakeDistanceY;
                if (brakeRatio < 0)
                    brakeRatio = 0;
                if (brakeRatio > 1)
                    brakeRatio = 1;
                frictionY *= brakeRatio;
            }
        }

        dx *= frictionX;
        dy *= frictionY;

        if (dx > movementThreshold || dx < -movementThreshold)
            x += dx;
        if (dy > movementThreshold || dy < -movementThreshold)
            y += dy;

        dx = 0;
        dy = 0;

        if (clampToContentBounds) {

            if (contentWidth < viewportWidth * invertedZoom) {
                x = contentWidth * 0.5;
            }
            else if (x < viewportWidth * invertedZoom * 0.5) {
                x = viewportWidth * invertedZoom * 0.5;
            }
            else if (x > contentWidth - viewportWidth * invertedZoom * 0.5) {
                x = contentWidth - viewportWidth * invertedZoom * 0.5;
            }

            if (contentHeight < viewportHeight * invertedZoom) {
                y = contentHeight * 0.5;
            }
            else if (y < viewportHeight * invertedZoom * 0.5) {
                y = viewportHeight * invertedZoom * 0.5;
            }
            else if (y > contentHeight - viewportHeight * invertedZoom * 0.5) {
                y = contentHeight - viewportHeight * invertedZoom * 0.5;
            }
        }

    }

}
