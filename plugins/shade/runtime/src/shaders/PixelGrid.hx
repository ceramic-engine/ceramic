package shaders;

/**
 * Keeps big pixels in an image that is resized, skewed or rotated, when it is
 * drawn in a texture finer than the grid of the game.
 *
 * Each point reads the image at the middle of the big pixel it belongs to: the
 * result is the one of a texture that has one pixel for each cell of the grid.
 * One unit of the coordinates of the visuals is a big pixel.
 */
class PixelGrid extends Shader<PixelGrid_Vert, PixelGrid_Frag> {}

class PixelGrid_Vert extends Vert {

    @param var projectionMatrix:Mat4;
    @param var modelViewMatrix:Mat4;

    @in var vertexPosition:Vec3;
    @in var vertexTCoord:Vec2;
    @in var vertexColor:Vec4;

    @out var tcoord:Vec2;
    @out var color:Vec4;
    // Position in the texture that is drawn, in big pixels
    @out var place:Vec2;

    function main():Vec4 {

        tcoord = vertexTCoord;
        color = vertexColor;
        place = vertexPosition.xy;
        return projectionMatrix * modelViewMatrix * vec4(vertexPosition, 1.0);

    }

}

class PixelGrid_Frag extends Frag {

    @param var mainTex:Sampler2D;

    /** Left, top, right and bottom of the image in its texture. All zero: the whole texture. */
    @param var frame:Vec4;

    /** 0: the grid starts from the corner of the image, and moves with it. 1: the grid of the world. */
    @param var worldGrid:Float;

    @in var tcoord:Vec2;
    @in var color:Vec4;
    @in var place:Vec2;

    function main():Vec4 {

        // How the coordinates in the image change along each axis of the grid
        var alongX:Vec2 = dFdx(tcoord) / dFdx(place.x);
        var alongY:Vec2 = dFdy(tcoord) / dFdy(place.y);

        var area:Vec4 = frame.z > 0.0 ? frame : vec4(0.0, 0.0, 1.0, 1.0);

        // Where the grid starts: the corner of the image, or a whole pixel
        var toCorner:Vec2 = area.xy - tcoord;
        var det:Float = alongX.x * alongY.y - alongX.y * alongY.x;
        var corner:Vec2 = place + vec2(
            (toCorner.x * alongY.y - toCorner.y * alongY.x) / det,
            (toCorner.y * alongX.x - toCorner.x * alongX.y) / det
        );
        var origin:Vec2 = mix(corner, vec2(0.0, 0.0), worldGrid);

        // From this point to the middle of its big pixel. Not exactly the middle: in an
        // image that is resized, it could be the limit between two of its pixels
        var move:Vec2 = floor(place - origin) + vec2(0.49, 0.49) + origin - place;
        var middle:Vec2 = tcoord + alongX * move.x + alongY * move.y;

        // Nothing out of the image: its neighbour in the texture must not show
        var inside:Float = step(area.x, middle.x) * step(middle.x, area.z) * step(area.y, middle.y) * step(middle.y, area.w);
        return color * texture(mainTex, middle) * inside;

    }

}
