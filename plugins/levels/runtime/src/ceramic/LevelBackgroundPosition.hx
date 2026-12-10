package ceramic;

import ceramic.Color;
import ceramic.Shortcuts.*;
import haxe.DynamicAccess;
using StringTools;

class LevelBackgroundPosition {

    /**
     * One of 4 float values describing the cropped sub-rectangle of the displayed background image.
     * This cropping happens when original is larger than the level bounds.
     */
    public var cropX:Float;

    /**
     * One of 4 float values describing the cropped sub-rectangle of the displayed background image.
     * This cropping happens when original is larger than the level bounds.
     */
    public var cropY:Float;

    /**
     * One of 4 float values describing the cropped sub-rectangle of the displayed background image.
     * This cropping happens when original is larger than the level bounds.
     */
    public var cropWidth:Float;

    /**
     * One of 4 float values describing the cropped sub-rectangle of the displayed background image.
     * This cropping happens when original is larger than the level bounds.
     */
    public var cropHeight:Float;

    /**
     * Scale X value of the cropped background image, depending on `bgPos` option.
     */
    public var scaleX:Float;

    /**
     * Scale Y value of the cropped background image, depending on `bgPos` option.
     */
    public var scaleY:Float;

    /**
     * X pixel coordinate of the top-left corner of the cropped background image, depending on `bgPos` option.
     */
    public var pxLeft:Int;

    /**
     * Y pixel coordinate of the top-left corner of the cropped background image, depending on `bgPos` option.
     */
    public var pxTop:Int;

    public function new(?json:DynamicAccess<Dynamic>) {

        if (json != null) {
            var cropRect:Array<Float> = json.get('cropRect');
            cropX = cropRect[0];
            cropY = cropRect[1];
            cropWidth = cropRect[2];
            cropHeight = cropRect[3];
            var scale:Array<Float> = json.get('scale');
            scaleX = scale[0];
            scaleY = scale[1];
            var topLeftPx:Array<Int> = LevelsHelpers.toIntArray(json.get('topLeftPx'));
            pxLeft = topLeftPx[0];
            pxTop = topLeftPx[1];
        }

    }

    public function toString() {

        if (LevelsHelpers.beginObjectToString(this)) {
            var res = 'LevelBackgroundPosition' + LevelsHelpers.objectToString({
                cropX: ''+cropX,
                cropY: ''+cropY,
                cropWidth: ''+cropWidth,
                cropHeight: ''+cropHeight,
                scaleX: ''+scaleX,
                scaleY: ''+scaleY,
                pxLeft: ''+pxLeft,
                pxTop: ''+pxTop
            });
            LevelsHelpers.endObjectToString();
            return res;
        }
        else {
            return LevelsHelpers.HIDDEN_VALUE;
        }

    }

}
