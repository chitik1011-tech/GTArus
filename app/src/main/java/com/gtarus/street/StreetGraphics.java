package com.gtarus.street;

import com.badlogic.gdx.Gdx;
import com.badlogic.gdx.files.FileHandle;
import com.badlogic.gdx.graphics.Camera;
import com.badlogic.gdx.graphics.Color;
import com.badlogic.gdx.graphics.GL20;
import com.badlogic.gdx.graphics.Mesh;
import com.badlogic.gdx.graphics.Texture;
import com.badlogic.gdx.graphics.VertexAttribute;
import com.badlogic.gdx.graphics.VertexAttributes;
import com.badlogic.gdx.graphics.g3d.Environment;
import com.badlogic.gdx.graphics.g3d.Material;
import com.badlogic.gdx.graphics.g3d.Renderable;
import com.badlogic.gdx.graphics.g3d.Shader;
import com.badlogic.gdx.graphics.g3d.attributes.ColorAttribute;
import com.badlogic.gdx.graphics.g3d.attributes.TextureAttribute;
import com.badlogic.gdx.graphics.g3d.environment.DirectionalLight;
import com.badlogic.gdx.graphics.g3d.shaders.DefaultShader;
import com.badlogic.gdx.graphics.g3d.utils.DefaultShaderProvider;
import com.badlogic.gdx.graphics.g3d.utils.RenderContext;
import com.badlogic.gdx.graphics.glutils.KTXTextureData;
import com.badlogic.gdx.graphics.glutils.ShaderProgram;
import com.badlogic.gdx.math.Matrix4;
import com.badlogic.gdx.math.Vector3;

/** Mobile sky, fog, filtered sun shadows and weathered road shading. */
final class StreetGraphics {
    private static final String VARYING_PRECISION = """
        #if defined(GL_ES) && defined(GL_FRAGMENT_PRECISION_HIGH)
        #define STREET_PREC highp
        #elif defined(GL_ES)
        #define STREET_PREC mediump
        #else
        #define STREET_PREC
        #endif
        """;
    private static final String SKY_COLOR = """
        vec3 streetSky(vec3 ray, float daytime, vec3 horizon) {
            vec3 zenith = mix(vec3(0.030, 0.051, 0.100), vec3(0.299, 0.435, 0.608), daytime);
            return mix(horizon, zenith, smoothstep(0.0, 0.88, max(0.0, ray.y)));
        }
        """;
    private static final String SKY_VERTEX = """
        attribute vec2 a_position;
        varying vec2 v_screen;
        void main() {
            v_screen = a_position;
            gl_Position = vec4(a_position, 1.0, 1.0);
        }
        """;
    private static final String SKY_FRAGMENT = """
        #ifdef GL_ES
        precision mediump float;
        #endif
        varying vec2 v_screen;
        uniform vec3 u_forward, u_right, u_up, u_sun, u_horizon;
        uniform float u_day, u_time, u_clouds;
        """ + SKY_COLOR + """
        float cloudHash(vec2 p) {
            p = fract(p * vec2(0.1031, 0.11369));
            p += dot(p, p.yx + 19.19);
            return fract(p.x * p.y);
        }
        float cloudNoise(vec2 p) {
            vec2 i = floor(p);
            vec2 f = fract(p);
            f = f * f * (3.0 - 2.0 * f);
            return mix(mix(cloudHash(i), cloudHash(i + vec2(1.0, 0.0)), f.x),
                       mix(cloudHash(i + vec2(0.0, 1.0)), cloudHash(i + vec2(1.0)), f.x), f.y);
        }
        void main() {
            vec3 ray = normalize(u_forward + v_screen.x * u_right + v_screen.y * u_up);
            vec3 color = streetSky(ray, u_day, u_horizon);
            float face = max(0.0, dot(ray, u_sun));
            vec3 light = mix(vec3(0.52, 0.64, 0.83), vec3(1.0, 0.81, 0.58), u_day);
            color += light * pow(face, 16.0) * mix(0.11, 0.20, u_day);
            if (u_clouds > 0.5 && ray.y > 0.025) {
                vec2 flow = vec2(sin(u_time * 0.013), cos(u_time * 0.006)) * 0.6;
                vec2 p = ray.xz * vec2(3.0, 4.7) / (ray.y + 0.29) + flow;
                float density = cloudNoise(p) * 0.57 + cloudNoise(p * 2.01 + 1.9) * 0.29;
                density += cloudNoise(p * 4.13 - 3.2) * 0.14;
                float cover = smoothstep(0.41, 0.72, density) * smoothstep(0.035, 0.32, ray.y);
                vec3 base = mix(vec3(0.12, 0.15, 0.23), vec3(0.66, 0.68, 0.72), u_day);
                color = mix(color, base + light * face * 0.11, cover * 0.80);
            }
            float disc = smoothstep(0.9991, 0.99965, face) * smoothstep(0.0, 0.055, ray.y);
            gl_FragColor = vec4(color + light * disc * mix(0.28, 0.52, u_day), 1.0);
        }
        """;
    private static final String SCENE_VERTEX_DECLARATIONS = """
        uniform float u_streetFogDensity;
        #if defined(streetRoadFlag) || defined(streetReflectFlag)
        uniform vec3 u_streetCamera;
        varying STREET_PREC vec3 v_streetView;
        #endif
        #ifdef streetRoadFlag
        varying STREET_PREC vec2 v_roadPosition;
        #endif
        """;
    private static final String SCENE_VERTEX_OUTPUT = """
        gl_Position = u_projViewTrans * pos;
        #if defined(streetRoadFlag) || defined(streetReflectFlag)
            v_streetView = u_streetCamera - pos.xyz;
        #endif
        #ifdef streetRoadFlag
            v_roadPosition = pos.xz;
        #endif
        """;
    private static final String SOFT_SHADOW = """
        float getShadowness(vec2 offset) {
            const vec4 weights = vec4(1.0, 1.0 / 255.0, 1.0 / 65025.0, 1.0 / 16581375.0);
            float depth = dot(texture2D(u_shadowTexture, v_shadowMapUv.xy + offset), weights);
            return step(v_shadowMapUv.z - 0.0010, depth);
        }
        float getShadow() {
            vec3 p = v_shadowMapUv;
            float side = max(abs(p.x - 0.5), abs(p.y - 0.5));
            if (side > 0.485 || p.z <= 0.0 || p.z >= 1.0) return 1.0;
            float d = u_shadowPCFOffset * 2.25;
            float lit = getShadowness(vec2(d, d * 0.5)) + getShadowness(vec2(-d * 0.5, d));
            lit += getShadowness(vec2(-d, -d * 0.5)) + getShadowness(vec2(d * 0.5, -d));
            return mix(0.13 + lit * 0.2175, 1.0, smoothstep(0.435, 0.485, side));
        }
        """;
    private static final String SCENE_FRAGMENT_DECLARATIONS = """
        #ifdef GL_ES
        precision mediump float;
        #endif
        #if defined(streetRoadFlag) || defined(streetReflectFlag)
        varying STREET_PREC vec3 v_streetView;
        uniform vec3 u_streetHorizon;
        uniform float u_streetDay;
        """ + SKY_COLOR + """
        vec3 streetEnvironment(vec3 reflection, float roughness) {
            vec3 sky = streetSky(reflection, u_streetDay, u_streetHorizon);
            vec3 lower = mix(vec3(0.038, 0.043, 0.048), vec3(0.19, 0.18, 0.16), u_streetDay);
            float spread = 0.14 + roughness * 0.40;
            return mix(lower, sky, smoothstep(-0.15 - spread, 0.025 + spread, reflection.y));
        }
        #endif
        #ifdef streetRoadFlag
        varying STREET_PREC vec2 v_roadPosition;
        uniform vec3 u_streetSun, u_streetKey, u_streetAmbient;
        uniform float u_streetDetail;
        #endif
        #ifdef streetReflectFlag
        uniform vec4 u_reflectionColor;
        #endif
        """;
    private static final String SCENE_FRAGMENT_SURFACES = """
        #ifdef streetRoadFlag
        if (u_streetDetail > 0.5) {
            // XY is the packed tangent-space normal. The blue channel is roughness.
            vec3 detail = texture2D(u_normalTexture, v_diffuseUV).rgb;
            float basins = sin(v_roadPosition.x * 0.44 + sin(v_roadPosition.y * 0.19))
                         + cos(v_roadPosition.y * 0.67 + cos(v_roadPosition.x * 0.23));
            float wet = smoothstep(1.23, 1.80, basins + (0.65 - detail.b) * 0.14);
            vec2 normalXY = (detail.rg * 2.0 - 1.0) * mix(0.72, 0.055, wet);
            vec3 roadNormal = normalize(vec3(normalXY.x, 1.0, normalXY.y));
            vec3 view = normalize(v_streetView);
            float roughness = clamp(mix(detail.b, 0.12, wet), 0.08, 1.0);
            float lit = 1.0;
            #ifdef shadowMapFlag
                lit = getShadow();
            #endif
            float normalLight = max(0.0, dot(roadNormal, u_streetSun));
            float halfLight = max(0.0, dot(roadNormal, normalize(u_streetSun + view)));
            float highlight = pow(halfLight, mix(86.0, 8.0, roughness));
            float grazing = 1.0 - max(0.0, dot(roadNormal, view));
            float fresnel = 0.038 + 0.44 * pow(grazing, 4.0);
            // Asphalt and standing water are dielectrics. Direct and environment light remain separate.
            vec3 reflection = streetEnvironment(reflect(-view, roadNormal), roughness);
            vec3 albedo = diffuse.rgb * mix(1.0, 0.61, wet);
            gl_FragColor.rgb = albedo * (u_streetAmbient + u_streetKey * normalLight * lit)
                + mix(0.018, 0.27, wet) * highlight * u_streetKey * lit
                + reflection * fresnel * mix(0.055, 0.88, wet) + emissive.rgb;
        }
        #endif
        #ifdef streetReflectFlag
            vec3 surfaceNormal = normalize(v_normal);
            vec3 view = normalize(v_streetView);
            float grazing = 1.0 - max(0.0, dot(surfaceNormal, view));
            float fresnel = 0.24 * pow(grazing, 4.0);
            float roughness = u_reflectionColor.a;
            vec3 environment = streetEnvironment(reflect(-view, surfaceNormal), roughness);
            gl_FragColor.rgb += environment * (u_reflectionColor.rgb + fresnel) * mix(0.94, 0.30, roughness);
        #endif
        """;

    private final Vector3 right = new Vector3();
    private final Vector3 up = new Vector3();
    private final Vector3 towardSun = new Vector3();
    private final Color horizon = new Color();
    private final Color ambient = new Color();
    private final Color key = new Color();
    private final ShaderProgram skyProgram;
    private final Mesh skyMesh;
    private Texture asphalt, packedRoad;
    private boolean checkedRoad, daytime, detail;

    StreetGraphics() {
        ShaderProgram program = new ShaderProgram(SKY_VERTEX, SKY_FRAGMENT);
        if (program.isCompiled()) {
            skyProgram = program;
            skyMesh = new Mesh(true, 3, 0, new VertexAttribute(VertexAttributes.Usage.Position, 2, "a_position"));
            skyMesh.setVertices(new float[]{-1f, -1f, 3f, -1f, -1f, 3f});
        } else {
            Gdx.app.error("GTArus", "Sky shader unavailable: " + program.getLog());
            program.dispose();
            skyProgram = null;
            skyMesh = null;
        }
    }

    DefaultShaderProvider shaderProvider(int bones) {
        String vertex = VARYING_PRECISION + SCENE_VERTEX_DECLARATIONS + DefaultShader.getDefaultVertexShader()
            .replace("gl_Position = u_projViewTrans * pos;", SCENE_VERTEX_OUTPUT)
            .replace("v_shadowMapUv.z = min(v_shadowMapUv.z, 0.998);", "")
            .replace("v_fog = min(fog, 1.0);",
                "v_fog = 1.0 - exp(-max(0.0, length(flen) - 18.0) * u_streetFogDensity);");
        String fragment = DefaultShader.getDefaultFragmentShader();
        int shadowStart = fragment.indexOf("float getShadowness");
        int shadowEnd = fragment.indexOf("#endif //shadowMapFlag", shadowStart);
        if (shadowStart >= 0 && shadowEnd > shadowStart) {
            fragment = fragment.substring(0, shadowStart) + SOFT_SHADOW + fragment.substring(shadowEnd);
        }
        fragment = VARYING_PRECISION + SCENE_FRAGMENT_DECLARATIONS + fragment
            .replace("(getShadow() * v_lightDiffuse + v_ambientLight)) + specular",
                "(getShadow() * v_lightDiffuse + v_ambientLight)) + getShadow() * specular")
            .replace("\t#ifdef fogFlag\n\t\tgl_FragColor.rgb", SCENE_FRAGMENT_SURFACES + "\n\t#ifdef fogFlag\n\t\tgl_FragColor.rgb");
        DefaultShader.Config config = new DefaultShader.Config(vertex, fragment);
        config.numBones = bones;
        config.numDirectionalLights = 1;
        config.numPointLights = 0;
        config.numSpotLights = 0;
        return new DefaultShaderProvider(config) {
            @Override
            protected Shader createShader(Renderable renderable) {
                return new SceneShader(renderable, config);
            }
        };
    }

    private final class SceneShader extends DefaultShader {
        private final boolean wetRoad;
        private final int haze = register(new Uniform("u_streetFogDensity"));
        private final int eye = register(new Uniform("u_streetCamera"));
        private final int horizonColor = register(new Uniform("u_streetHorizon"));
        private final int day = register(new Uniform("u_streetDay"));
        private final int sun = register(new Uniform("u_streetSun"));
        private final int sunColor = register(new Uniform("u_streetKey"));
        private final int ambientColor = register(new Uniform("u_streetAmbient"));
        private final int detailEnabled = register(new Uniform("u_streetDetail"));

        SceneShader(Renderable renderable, Config config) {
            super(renderable, config, compileScene(renderable, config));
            wetRoad = isWetRoad(renderable);
        }

        @Override
        public boolean canRender(Renderable renderable) {
            // DefaultShader keys on attributes and vertex layout. ShadowMap is a separate Environment field.
            return shadowMap == (renderable.environment != null && renderable.environment.shadowMap != null)
                && wetRoad == isWetRoad(renderable)
                && super.canRender(renderable);
        }

        @Override
        public void begin(Camera camera, RenderContext context) {
            super.begin(camera, context);
            set(haze, 1.68f / Math.max(70f, camera.far - 18f));
            set(eye, camera.position);
            set(horizonColor, horizon.r, horizon.g, horizon.b);
            set(day, daytime ? 1f : 0f);
            set(sun, towardSun);
            set(sunColor, key.r, key.g, key.b);
            set(ambientColor, ambient.r, ambient.g, ambient.b);
            set(detailEnabled, detail ? 1f : 0f);
        }
    }

    private static ShaderProgram compileScene(Renderable renderable, DefaultShader.Config config) {
        String prefix = DefaultShader.createPrefix(renderable, config);
        String streetFlags = "";
        if (renderable.environment != null && renderable.material != null) {
            boolean hasNormal = (renderable.meshPart.mesh.getVertexAttributes().getMask() & VertexAttributes.Usage.Normal) != 0;
            if (hasNormal && isWetRoad(renderable)) streetFlags += "#define streetRoadFlag\n";
            if (hasNormal && renderable.material.has(ColorAttribute.Reflection)) streetFlags += "#define streetReflectFlag\n";
        }
        ShaderProgram shader = new ShaderProgram(prefix + streetFlags + config.vertexShader,
            prefix + streetFlags + config.fragmentShader);
        if (shader.isCompiled()) return shader;
        Gdx.app.error("GTArus", "Scene shader variant unavailable: " + shader.getLog());
        shader.dispose();
        return new ShaderProgram(prefix + DefaultShader.getDefaultVertexShader(), prefix + DefaultShader.getDefaultFragmentShader());
    }

    private static boolean isWetRoad(Renderable renderable) {
        return renderable.material != null && "wet_asphalt".equals(renderable.material.id)
            && renderable.material.has(TextureAttribute.Normal);
    }

    void lighting(Environment environment, DirectionalLight sunlight, Color clear, boolean night, boolean indoors) {
        daytime = !night;
        if (indoors) {
            horizon.set(0.112f, 0.107f, 0.100f, 1f);
            ambient.set(0.76f, 0.71f, 0.64f, 1f);
            key.set(0.36f, 0.32f, 0.27f, 1f);
        } else if (night) {
            horizon.set(0.106f, 0.147f, 0.219f, 1f);
            ambient.set(0.21f, 0.24f, 0.33f, 1f);
            key.set(0.15f, 0.23f, 0.38f, 1f);
        } else {
            horizon.set(0.637f, 0.674f, 0.711f, 1f);
            ambient.set(0.52f, 0.55f, 0.60f, 1f);
            key.set(1.0f, 0.88f, 0.75f, 1f);
        }
        // sunShadow uses the same directional-light properties as the main scene.
        sunlight.set(key, -0.63f, -0.49f, -0.59f);
        towardSun.set(sunlight.direction).scl(-1f);
        clear.set(horizon);
        ((ColorAttribute) environment.get(ColorAttribute.AmbientLight)).color.set(ambient);
        ((ColorAttribute) environment.get(ColorAttribute.Fog)).color.set(horizon);
    }

    void drawSky(Camera camera, DirectionalLight sunlight, boolean night, float time, boolean clouds) {
        detail = clouds;
        if (skyProgram == null) return;
        Gdx.gl.glDisable(GL20.GL_DEPTH_TEST);
        Gdx.gl.glDisable(GL20.GL_BLEND);
        Gdx.gl.glDisable(GL20.GL_CULL_FACE);
        Gdx.gl.glDepthMask(false);
        right.set(camera.direction).crs(camera.up).nor().scl(1f / camera.projection.val[Matrix4.M00]);
        up.set(camera.up).scl(1f / camera.projection.val[Matrix4.M11]);
        skyProgram.bind();
        skyProgram.setUniformf("u_forward", camera.direction);
        skyProgram.setUniformf("u_right", right);
        skyProgram.setUniformf("u_up", up);
        skyProgram.setUniformf("u_sun", towardSun.set(sunlight.direction).scl(-1f));
        skyProgram.setUniformf("u_horizon", horizon.r, horizon.g, horizon.b);
        skyProgram.setUniformf("u_day", night ? 0f : 1f);
        skyProgram.setUniformf("u_time", time);
        skyProgram.setUniformf("u_clouds", clouds ? 1f : 0f);
        skyMesh.render(skyProgram, GL20.GL_TRIANGLES);
        Gdx.gl.glDepthMask(true);
    }

    Material surfaceMaterial(String color, Texture fallback) {
        if ("373d43".equals(color)) {
            if (!checkedRoad) {
                checkedRoad = true;
                asphalt = loadRoadTexture("road_albedo.ktx");
                packedRoad = loadRoadTexture("road_normal_roughness.ktx");
            }
            if (asphalt != null && packedRoad != null) {
                return new Material("wet_asphalt", ColorAttribute.createDiffuse(Color.WHITE),
                    TextureAttribute.createDiffuse(asphalt), TextureAttribute.createNormal(packedRoad));
            }
        }
        Color tint = "476d82".equals(color) ? Color.valueOf("7c92a0") : Color.WHITE;
        return new Material(ColorAttribute.createDiffuse(tint), TextureAttribute.createDiffuse(fallback));
    }

    private static Texture loadRoadTexture(String name) {
        FileHandle file = Gdx.files.internal("street/" + name);
        if (!file.exists()) return null;
        try {
            Texture texture = new Texture(new KTXTextureData(file, false));
            texture.setWrap(Texture.TextureWrap.Repeat, Texture.TextureWrap.Repeat);
            texture.setFilter(Texture.TextureFilter.MipMapLinearLinear, Texture.TextureFilter.Linear);
            return texture;
        } catch (RuntimeException error) {
            Gdx.app.error("GTArus", "Road texture unavailable: " + name, error);
            return null;
        }
    }

    void dispose() {
        if (skyMesh != null) skyMesh.dispose();
        if (skyProgram != null) skyProgram.dispose();
        if (asphalt != null) asphalt.dispose();
        if (packedRoad != null) packedRoad.dispose();
    }
}
