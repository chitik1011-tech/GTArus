package com.gtarus.street;

import com.badlogic.gdx.Gdx;
import com.badlogic.gdx.graphics.GL20;
import com.badlogic.gdx.graphics.Pixmap;
import com.badlogic.gdx.graphics.Texture;
import com.badlogic.gdx.graphics.g2d.SpriteBatch;
import com.badlogic.gdx.graphics.glutils.FrameBuffer;
import com.badlogic.gdx.graphics.glutils.ShaderProgram;
import com.badlogic.gdx.math.Matrix4;

/** Owns the variable-resolution scene and optional quarter-resolution bloom targets. */
final class StreetPost {
    private static final int MAX_SCENE_EDGE = 1920;
    private static final String VERTEX = """
        attribute vec4 a_position;
        attribute vec2 a_texCoord0;
        uniform mat4 u_projTrans;
        varying vec2 uv;
        void main() {
            uv = a_texCoord0;
            gl_Position = u_projTrans * a_position;
        }
        """;
    private static final String FRAGMENT = """
        #ifdef GL_ES
        precision mediump float;
        #endif
        varying vec2 uv;
        uniform sampler2D u_texture;
        """;
    private static final String EXTRACT = """
        void main() {
            vec3 c = texture2D(u_texture, uv).rgb;
            float luma = dot(c, vec3(0.2126, 0.7152, 0.0722));
            gl_FragColor = vec4(c * smoothstep(0.61, 0.98, luma), 1.0);
        }
        """;
    private static final String BLUR = """
        uniform vec2 u_dir;
        void main() {
            vec3 c = texture2D(u_texture, uv).rgb * 0.40;
            c += (texture2D(u_texture, uv + u_dir).rgb + texture2D(u_texture, uv - u_dir).rgb) * 0.30;
            gl_FragColor = vec4(c, 1.0);
        }
        """;
    private static final String COMBINE = """
        uniform sampler2D u_bloom;
        uniform vec2 u_pan;
        uniform float u_speed;
        uniform float u_glow;
        uniform float u_day;
        uniform float u_fx;
        uniform float u_smoke;
        uniform float u_time;
        void main() {
            vec2 offset = uv - 0.5;
            float radius = length(offset);
            vec2 p = uv;
            if (u_fx > 0.005) {
                p += offset * sin(radius * 14.0 - u_time * 1.6) * u_fx * 0.026;
            }
            vec3 c = texture2D(u_texture, clamp(p, 0.0, 1.0)).rgb;
            if (u_speed + abs(u_pan.x) + abs(u_pan.y) + u_fx + u_smoke > 0.002) {
                vec2 drag = offset * (u_speed + u_fx * 0.035 + u_smoke * 0.007) + u_pan;
                c = c * 0.5 + texture2D(u_texture, clamp(p - drag * 0.45, 0.0, 1.0)).rgb * 0.32;
                c += texture2D(u_texture, clamp(p - drag, 0.0, 1.0)).rgb * 0.18;
            }
            if (u_glow > 0.0) c += texture2D(u_bloom, uv).rgb * u_glow;
            float luma = dot(c, vec3(0.2126, 0.7152, 0.0722));
            c = mix(vec3(luma), c, max(0.42, 0.89 - u_smoke * 0.16 - u_fx * 0.10));
            c *= mix(vec3(0.91, 0.98, 1.055), vec3(1.035, 1.015, 0.985), u_day);
            // Gentle film curve with a rolled highlight shoulder. Keep daylight readable.
            c = max(c, 0.0);
            c = c * (1.22 + c * 0.17) / (1.0 + c * 0.35);
            c = mix(c, c * vec3(0.86, 0.92, 1.19), min(0.58, u_fx * 0.29));
            float vignette = 1.0 - (0.092 + u_fx * 0.18 + u_smoke * 0.10) * smoothstep(0.23, 0.73, radius);
            gl_FragColor = vec4(clamp(c * vignette, 0.0, 1.0), 1.0);
        }
        """;

    private final ShaderProgram combine = compile(COMBINE);
    private final ShaderProgram extract = compile(EXTRACT);
    private final ShaderProgram blur = compile(BLUR);
    private final SpriteBatch batch = combine == null ? null : new SpriteBatch(1, combine);
    private final Matrix4 projection = new Matrix4();
    private FrameBuffer scene, bright, temp;
    private boolean drawingScene;
    private float actualScale = 1f;
    private int failedWidth, failedHeight;
    private boolean bloomUnavailable;

    private static ShaderProgram compile(String source) {
        ShaderProgram program = new ShaderProgram(VERTEX, FRAGMENT + source);
        if (program.isCompiled()) return program;
        Gdx.app.error("GTArus", "Post-processing shader unavailable: " + program.getLog());
        program.dispose();
        return null;
    }

    void begin(float scale) {
        begin(scale, true);
    }

    void begin(float scale, boolean bloom) {
        actualScale = 1f;
        if (batch == null) return;
        int screenWidth = Gdx.graphics.getBackBufferWidth();
        int screenHeight = Gdx.graphics.getBackBufferHeight();
        float boundedScale = Math.min(scale, MAX_SCENE_EDGE / (float) Math.max(1, Math.max(screenWidth, screenHeight)));
        int width = Math.max(2, Math.round(screenWidth * boundedScale));
        int height = Math.max(2, Math.round(screenHeight * boundedScale));
        if (scene == null || scene.getWidth() != width || scene.getHeight() != height) {
            releaseBlur();
            if (scene != null) scene.dispose();
            scene = null;
            if (failedWidth == width && failedHeight == height) return;
            try {
                scene = buffer(width, height, true);
            } catch (RuntimeException error) {
                failedWidth = width;
                failedHeight = height;
                Gdx.app.error("GTArus", "Scene framebuffer unavailable. Rendering directly to the screen.", error);
                FrameBuffer.unbind();
                Gdx.gl.glViewport(0, 0, screenWidth, screenHeight);
                return;
            }
        }
        if (!bloom) releaseBlur();
        if (bloom && !bloomUnavailable && extract != null && blur != null && bright == null) {
            try {
                bright = buffer(Math.max(2, width / 4), Math.max(2, height / 4), false);
                temp = buffer(bright.getWidth(), bright.getHeight(), false);
            } catch (RuntimeException error) {
                releaseBlur();
                bloomUnavailable = true;
                Gdx.app.error("GTArus", "Bloom framebuffer unavailable.", error);
            }
        }
        drawingScene = true;
        actualScale = Math.min(width / (float) Math.max(1, screenWidth), height / (float) Math.max(1, screenHeight));
        scene.begin();
    }

    float actualRenderScale() {
        return actualScale;
    }

    private static FrameBuffer buffer(int width, int height, boolean depth) {
        FrameBuffer target = new FrameBuffer(Pixmap.Format.RGBA8888, width, height, depth);
        target.getColorBufferTexture().setFilter(Texture.TextureFilter.Linear, Texture.TextureFilter.Linear);
        return target;
    }

    private void pass(FrameBuffer target, Texture source, ShaderProgram program, float dx, float dy) {
        target.begin();
        int width = target.getWidth();
        int height = target.getHeight();
        batch.setProjectionMatrix(projection.setToOrtho2D(0, 0, width, height));
        batch.setShader(program);
        batch.begin();
        if (program == blur) program.setUniformf("u_dir", dx, dy);
        batch.draw(source, 0, 0, width, height, 0, 0, 1, 1);
        batch.end();
        target.end();
    }

    void end(float speed, float panX, float panY, boolean bloom, boolean daytime, float effect, float smoke, float time) {
        if (!drawingScene) return;
        drawingScene = false;
        scene.end();
        Gdx.gl.glDisable(GL20.GL_DEPTH_TEST);
        batch.disableBlending();
        boolean useBloom = bloom && bright != null;
        Texture color = scene.getColorBufferTexture();
        if (useBloom) {
            pass(bright, color, extract, 0, 0);
            pass(temp, bright.getColorBufferTexture(), blur, 1.45f / bright.getWidth(), 0);
            pass(bright, temp.getColorBufferTexture(), blur, 0, 1.45f / bright.getHeight());
        }
        int width = Gdx.graphics.getBackBufferWidth();
        int height = Gdx.graphics.getBackBufferHeight();
        batch.setProjectionMatrix(projection.setToOrtho2D(0, 0, width, height));
        batch.setShader(combine);
        batch.begin();
        if (useBloom) {
            bright.getColorBufferTexture().bind(1);
            Gdx.gl.glActiveTexture(GL20.GL_TEXTURE0);
        }
        combine.setUniformi("u_bloom", useBloom ? 1 : 0);
        combine.setUniformf("u_glow", useBloom ? 0.105f : 0);
        combine.setUniformf("u_day", daytime ? 1f : 0f);
        combine.setUniformf("u_fx", effect);
        combine.setUniformf("u_smoke", smoke);
        combine.setUniformf("u_time", time % 240f);
        combine.setUniformf("u_speed", speed);
        combine.setUniformf("u_pan", panX, panY);
        batch.draw(color, 0, 0, width, height, 0, 0, 1, 1);
        batch.end();
        batch.enableBlending();
    }

    private void releaseBlur() {
        if (bright != null) bright.dispose();
        if (temp != null) temp.dispose();
        bright = temp = null;
    }

    void dispose() {
        if (scene != null) scene.dispose();
        releaseBlur();
        if (batch != null) batch.dispose();
        if (combine != null) combine.dispose();
        if (extract != null) extract.dispose();
        if (blur != null) blur.dispose();
    }
}
