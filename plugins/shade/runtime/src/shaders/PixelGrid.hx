package shaders;

/**
 * Keeps big pixels in an image that is resized, skewed or rotated, when it is
 * drawn in a texture finer than the grid of the game.
 *
 * Each point reads the image at the middle of the big pixel it belongs to: the
 * result is the one of a texture that has one pixel for each cell of the grid.
 * One unit of the coordinates of the visuals is a big pixel.
 *
 * It has no parameter of its own: what differs from an image to another comes
 * with the vertices (5 floats, see `vertexFrame` and `vertexWorldGrid`), so the
 * same shader draws all of them in one batch. A quad gets these through a mesh
 * (see `ceramic.QuadAsMesh`, and `ceramic.PixelViewport.snapToPixelGrid()`
 * which does it all).
 */
class PixelGrid extends Shader<PixelGrid_Vert, PixelGrid_Frag> {}

class PixelGrid_Vert extends Vert {

    @param var projectionMatrix:Mat4;
    @param var modelViewMatrix:Mat4;

    @in var vertexPosition:Vec3;
    @in var vertexTCoord:Vec2;
    @in var vertexColor:Vec4;
    @in @multi var vertexTextureId:Float;

    /** Left, top, right and bottom of the image in its texture. All zero: the whole texture. */
    @in var vertexFrame:Vec4;

    /** 0: the grid starts from the corner of the image, and moves with it. 1: the grid of the world. */
    @in var vertexWorldGrid:Float;

    @out var tcoord:Vec2;
    @out var color:Vec4;
    @out @multi var textureId:Float;
    // Position in the texture that is drawn, in big pixels
    @out var place:Vec2;
    @out var frame:Vec4;
    @out var worldGrid:Float;

    function main():Vec4 {

        tcoord = vertexTCoord;
        color = vertexColor;
        @multi textureId = vertexTextureId;
        place = vertexPosition.xy;
        frame = vertexFrame;
        worldGrid = vertexWorldGrid;
        return projectionMatrix * modelViewMatrix * vec4(vertexPosition, 1.0);

    }

}

class PixelGrid_Frag extends Frag {

    @param @multi var mainTex:Sampler2D;

    @in var tcoord:Vec2;
    @in var color:Vec4;
    @in @multi var textureId:Float;
    @in var place:Vec2;
    @in var frame:Vec4;
    @in var worldGrid:Float;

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

        var texColor:Vec4 = vec4(0.0);
        @multi {
            texColor = texture(mainTex, middle);
        }
        return color * texColor * inside;

    }

}
