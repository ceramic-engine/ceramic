// Ported from gpui-pre 0.3.10: src/scene.rs
// Original code Copyright 2022-2025 Zed Industries, Inc., licensed under Apache-2.0.
// Modified: translated from Rust/WGSL to Haxe for Ceramic. See NOTICE.md.
package glaze.scene;

/**
 * An RGBA image or emoji from an atlas, with rounded corners, opacity and
 * an optional grayscale filter.
 */
class PolychromeSprite extends SpritePrimitive {

    public var grayscale:Bool = false;

    public var opacity:Float = 1;

    /**
     * How sharp the edge between two pixels of the image is on each axis,
     * or 0 on both for an image that is drawn smooth (bilinear). The
     * exponent of the sharp bilinear of `shaders.PixelArt`. Specific to the
     * Haxe port.
     */
    public var pixelSharpnessX:Float = 0;
    public var pixelSharpnessY:Float = 0;

    public var cornerRadiusTopLeft:Float = 0;
    public var cornerRadiusTopRight:Float = 0;
    public var cornerRadiusBottomRight:Float = 0;
    public var cornerRadiusBottomLeft:Float = 0;

    override function kind():PrimitiveKind {
        return PolychromeSprite;
    }

    override function reset():Void {

        super.reset();
        setTile(0, 0, 0, 0, 0);
        grayscale = false;
        opacity = 1;
        pixelSharpnessX = 0;
        pixelSharpnessY = 0;
        setCornerRadii(0, 0, 0, 0);

    }

    public inline function setCornerRadii(topLeft:Float, topRight:Float, bottomRight:Float, bottomLeft:Float):Void {
        cornerRadiusTopLeft = topLeft;
        cornerRadiusTopRight = topRight;
        cornerRadiusBottomRight = bottomRight;
        cornerRadiusBottomLeft = bottomLeft;
    }

    public inline function setPixelSharpness(x:Float, y:Float):Void {
        pixelSharpnessX = x;
        pixelSharpnessY = y;
    }

    /**
     * The sharpness that keeps the pixels of an image drawn `scale` times
     * larger (in device pixels for one pixel of the image), with an edge
     * about one device pixel wide blended between two of them. The sharp
     * bilinear moves each point towards the middle of its pixel by
     * `norm * pow(norm * norm, sharpness)`, `norm` going from -1 to 1 across
     * the pixel: with `scale - 1`, the blended part takes as much room as a
     * straight ramp of one device pixel would, and a scale of 1 gives 0,
     * which is plain bilinear.
     */
    public static inline function pixelSharpnessOf(scale:Float):Float {
        return scale > 1 ? scale - 1 : 0;
    }

    /**
     * Copies every field of `other` (used to replay paint operations).
     */
    public function copyFrom(other:PolychromeSprite):Void {
        copySpriteFrom(other);
        grayscale = other.grayscale;
        opacity = other.opacity;
        pixelSharpnessX = other.pixelSharpnessX;
        pixelSharpnessY = other.pixelSharpnessY;
        cornerRadiusTopLeft = other.cornerRadiusTopLeft;
        cornerRadiusTopRight = other.cornerRadiusTopRight;
        cornerRadiusBottomRight = other.cornerRadiusBottomRight;
        cornerRadiusBottomLeft = other.cornerRadiusBottomLeft;
    }

    override function sameDrawing(other:Primitive):Bool {
        if (!super.sameDrawing(other)) return false;
        final o:PolychromeSprite = cast other;
        return grayscale == o.grayscale
            && opacity == o.opacity
            && pixelSharpnessX == o.pixelSharpnessX
            && pixelSharpnessY == o.pixelSharpnessY
            && cornerRadiusTopLeft == o.cornerRadiusTopLeft
            && cornerRadiusTopRight == o.cornerRadiusTopRight
            && cornerRadiusBottomRight == o.cornerRadiusBottomRight
            && cornerRadiusBottomLeft == o.cornerRadiusBottomLeft;
    }

}
