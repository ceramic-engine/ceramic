package ceramic;

import ceramic.Shortcuts.*;

using ceramic.Extensions;

/**
 * The mesh that draws a quad in its place (see `QuadAsMesh`).
 *
 * It is a child of the quad: position, scale, rotation, skew, visibility,
 * alpha, clip and place in the drawing order come from the quad by themselves.
 * What does not (size, frame, texture, color, blending, `roundTranslation`) is
 * copied from the quad once a frame, after everything has been updated.
 *
 * Don't change these on the mesh: change them on the quad.
 */
class QuadMesh extends Mesh {

    /**
     * Emitted when the mesh is about to copy what it draws from its quad: the
     * place to compute `floatAttributes` from the quad.
     * @param mesh This mesh
     */
    @event function beginSync(mesh:QuadMesh);

    /** The quad that is drawn by this mesh. */
    public var quad(default, null):Quad;

    /**
     * Values sent to the shader with each of the four corners: one for each
     * float of its custom attributes, in their order. Missing ones are zero.
     * The array can be changed in place.
     */
    public var floatAttributes:Array<Float> = null;

    /** What the quad had before, to give it back. */
    final wasTransparent:Bool;

    static final all:Array<QuadMesh> = [];

    static var listening:Bool = false;

    @:allow(ceramic.QuadAsMesh)
    function new(quad:Quad, ?shader:Shader) {

        super();
        this.quad = quad;

        wasTransparent = quad.transparent;
        quad.transparent = true;

        // The alpha of the quad, and of its parents if the quad takes theirs
        inheritAlpha = true;
        touchable = false;
        this.shader = shader != null ? shader : quad.shader;
        // A mesh has no color until it is given one
        color = quad.color;

        indices[5] = 3;
        indices[0] = 0;
        indices[1] = 1;
        indices[2] = 2;
        indices[3] = 0;
        indices[4] = 2;

        quad.add(this);

        all.push(this);
        if (!listening) {
            listening = true;
            app.onPostUpdate(null, _ -> app.onceImmediate(syncAll));
        }
        sync();

    }

    /** Once every listener of the end of the update has run, before the visuals are computed. */
    static function syncAll():Void {

        var i = all.length;
        while (i-- > 0) {
            final mesh = all.unsafeGet(i);
            if (!mesh.destroyed) mesh.sync();
        }

    }

    /**
     * Copies from the quad what a child does not get by itself. Done once a
     * frame: to call only if the quad changes after that and before it is drawn.
     */
    public function sync():Void {

        final quad = this.quad;
        if (quad == null || quad.destroyed) return;

        emitBeginSync(this);

        // The quad stays hidden as long as the mesh draws it
        if (!quad.transparent) quad.transparent = true;

        final quadTexture = quad.texture;
        if (texture != quadTexture) texture = quadTexture;
        if (color != quad.color) color = quad.color;
        if (blending != quad.blending) blending = quad.blending;
        if (roundTranslation != quad.roundTranslation) roundTranslation = quad.roundTranslation;

        // A quad is drawn before its children
        final siblings = quad.children;
        if (siblings != null && siblings.length > 1) {
            var lowest = 0.0;
            var any = false;
            for (i in 0...siblings.length) {
                final sibling = siblings.unsafeGet(i);
                if (sibling != this && (!any || sibling.depth < lowest)) {
                    lowest = sibling.depth;
                    any = true;
                }
            }
            if (any && depth >= lowest) depth = lowest - 1;
        }

        // The four corners (top left, top right, bottom right, bottom left), each
        // one followed by the float attributes
        final attributesSize = customFloatAttributesSize;
        final floatsPerVertex = 2 + attributesSize;
        final vertices = this.vertices;
        if (vertices.length != floatsPerVertex * 4) vertices.setArrayLength(floatsPerVertex * 4);
        final w = quad.width;
        final h = quad.height;
        final attributes = floatAttributes;
        final attributesLength = attributes != null ? attributes.length : 0;
        var n = 0;
        for (corner in 0...4) {
            vertices.unsafeSet(n++, corner == 1 || corner == 2 ? w : 0);
            vertices.unsafeSet(n++, corner >= 2 ? h : 0);
            for (a in 0...attributesSize) {
                vertices.unsafeSet(n++, a < attributesLength ? attributes.unsafeGet(a) : 0.0);
            }
        }

        // The frame of the quad in its texture
        final uvs = this.uvs;
        if (uvs.length != 8) uvs.setArrayLength(8);
        if (quadTexture != null) {
            final uvX = quad.frameX / quadTexture.width;
            final uvY = quad.frameY / quadTexture.height;
            if (quad.rotateFrame) {
                final uvW = quad.frameHeight / quadTexture.width;
                final uvH = quad.frameWidth / quadTexture.height;
                uvs.unsafeSet(0, uvX);
                uvs.unsafeSet(1, uvY + uvH);
                uvs.unsafeSet(2, uvX);
                uvs.unsafeSet(3, uvY);
                uvs.unsafeSet(4, uvX + uvW);
                uvs.unsafeSet(5, uvY);
                uvs.unsafeSet(6, uvX + uvW);
                uvs.unsafeSet(7, uvY + uvH);
            }
            else {
                final uvW = quad.frameWidth / quadTexture.width;
                final uvH = quad.frameHeight / quadTexture.height;
                uvs.unsafeSet(0, uvX);
                uvs.unsafeSet(1, uvY);
                uvs.unsafeSet(2, uvX + uvW);
                uvs.unsafeSet(3, uvY);
                uvs.unsafeSet(4, uvX + uvW);
                uvs.unsafeSet(5, uvY + uvH);
                uvs.unsafeSet(6, uvX);
                uvs.unsafeSet(7, uvY + uvH);
            }
        }
        else {
            for (i in 0...8) uvs.unsafeSet(i, 0);
        }

    }

    override function destroy():Void {

        all.remove(this);
        final quad = this.quad;
        if (quad != null && !quad.destroyed) quad.transparent = wasTransparent;

        super.destroy();

    }

}
