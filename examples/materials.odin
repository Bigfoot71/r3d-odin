/* materials.odin -- Physically based materials lit by their environment.
 *
 * How roughness, metalness and transparency change the look of a surface, with a scene
 * lit only by its surroundings, without any light source (image based lighting, IBL).
 */
package materials

import rl "vendor:raylib"
import r3d "../r3d"
import "common"

COLUMNS :: 5

// Panoramas loaded from files, the last environment is generated instead
PANORAMAS := [?]cstring{
    "./resources/panorama/indoor.png",
    "./resources/panorama/outdoor.png",
    "./resources/panorama/sky.png",
}

ENV_COUNT :: len(PANORAMAS) + 1

main :: proc() {
    rl.InitWindow(1280, 720, "[r3d] - Materials")
    defer rl.CloseWindow()
    rl.SetTargetFPS(60)

    r3d.Init()
    defer r3d.Close()
    env := r3d.GetEnvironment(nil)
    r3d.SetAntiAliasingMode(nil, .SMAA)

    // Textures loaded from now on are sharper when seen at grazing angles
    r3d.SetTextureFilter(.ANISOTROPIC_8X)

    // --- Environments ---
    // A panorama is a 360 degree photo, loaded as a cubemap (six images forming a box)
    // to be the background. The ambient map built from it lights the scene: soft light
    // ("illumination") and reflections ("reflection")

    skies: [ENV_COUNT]r3d.Cubemap
    ambients: [ENV_COUNT]r3d.AmbientMap

    for i in 0 ..< ENV_COUNT {
        if i < len(PANORAMAS) {
            skies[i] = r3d.LoadCubemap(PANORAMAS[i], .AUTO_DETECT)
        } else {
            procedural := r3d.PROCEDURAL_SKY_BASE
            procedural.groundEnergy = 1.5
            procedural.skyEnergy = 3
            procedural.sunEnergy = 6
            skies[i] = r3d.GenProceduralSky(1024, procedural)
        }
        ambients[i] = r3d.GenAmbientMap(skies[i], {.ILLUMINATION, .REFLECTION})
    }
    defer for i in 0 ..< ENV_COUNT {
        r3d.UnloadAmbientMap(ambients[i])
        r3d.UnloadCubemap(skies[i])
    }

    // --- Models ---
    // A model file brings its own materials, made of textures: albedo (color), normal map
    // (fine relief), ORM (occlusion, roughness and metalness in one image), emission (glow)

    helmet := r3d.LoadModel("./resources/models/DamagedHelmet.glb")
    defer r3d.UnloadModel(helmet, true) // 'true' also unloads the materials loaded with the model
    sphere := r3d.GenMeshSphere(0.45, 64, 64)
    defer r3d.UnloadMesh(sphere)

    // --- Settings, changed by the panel ---

    sky_index: i32 = 0
    sky_blur: f32 = 0
    ambient_energy: f32 = 1
    exposure: f32 = 1
    tonemap := r3d.Tonemap.AGX
    hue: f32 = 10
    specular: f32 = 0.5
    glass_opacity: f32 = 0.25
    rotate := true
    rotation: f32 = 0

    orbit := common.Orbit_Camera{target = {-0.5, 0, 0}, distance = 7.5, yaw = 0, pitch = 10}

    for !rl.WindowShouldClose() {
        camera := common.orbit_camera_update(&orbit)
        if rotate do rotation += 20 * rl.GetFrameTime()

        // Changes to the environment apply to the next r3d.End()
        env.background.sky = skies[sky_index]
        env.background.skyBlur = sky_blur
        env.ambient._map = ambients[sky_index]
        env.ambient.energy = ambient_energy
        env.tonemap.mode = tonemap
        env.tonemap.exposure = exposure

        rl.BeginDrawing()

            r3d.Begin(camera)

                r3d.DrawModelEx(helmet, {-2.6, 0, 0}, rl.QuaternionFromAxisAngle({0, 1, 0}, rotation * rl.DEG2RAD), {1.2, 1.2, 1.2})

                // Three rows of spheres, roughness grows from left (0, mirror-like) to right (1, matte)
                for x in 0 ..< COLUMNS {
                    roughness := f32(x) / (COLUMNS - 1)
                    position := rl.Vector3{f32(x) * 1.1, 0, 0}

                    // Metals have no diffuse color, their color tints their reflections
                    metal := r3d.GetDefaultMaterial()
                    metal.albedo.color = rl.ColorFromHSV(hue + 30, 0.45, 1)
                    metal.orm.metalness = 1
                    metal.orm.roughness = roughness
                    position.y = 1.1
                    r3d.DrawMesh(sphere, metal, position, 1)

                    // Non-metals (plastic, paint, wood...): colored diffuse light, plus white
                    // reflections whose strength is 'specular'
                    plastic := r3d.GetDefaultMaterial()
                    plastic.albedo.color = rl.ColorFromHSV(hue, 0.8, 0.9)
                    plastic.orm.roughness = roughness
                    plastic.orm.specular = specular
                    position.y = 0
                    r3d.DrawMesh(sphere, plastic, position, 1)

                    // Glass is blended with what is behind it, the albedo alpha being its opacity.
                    // Blended objects are drawn after the opaque ones, from far to near
                    glass := r3d.GetDefaultMaterial()
                    glass.transparencyMode = .BLEND
                    glass.albedo.color = {230, 240, 255, u8(255 * glass_opacity)}
                    glass.orm.roughness = roughness
                    position.y = -1.1
                    r3d.DrawMesh(sphere, glass, position, 1)
                }

            r3d.End()

            common.ui_begin("MATERIALS")
                common.ui_section("Environment")
                common.ui_combo("Sky", &sky_index, "Indoor;Outdoor;Sky;Procedural")
                common.ui_slider("Sky blur", &sky_blur, 0, 1)
                common.ui_slider("Ambient energy", &ambient_energy, 0, 2)
                common.ui_section("Camera")
                common.ui_combo("Tonemap", &tonemap, "Linear;Reinhard;Filmic;ACES;AgX")
                common.ui_slider("Exposure", &exposure, 0.1, 3)
                common.ui_section("Spheres")
                common.ui_slider("Hue", &hue, 0, 360)
                common.ui_slider("Specular", &specular, 0, 1)
                common.ui_slider("Glass opacity", &glass_opacity, 0, 1)
                common.ui_toggle("Rotate helmet", &rotate)
                common.ui_text("Rows: metal, dielectric, glass")
                common.ui_text("Roughness grows from left to right")
            common.ui_end()

        rl.EndDrawing()
    }
}
