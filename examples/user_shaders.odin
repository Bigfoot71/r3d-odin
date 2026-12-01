/* user_shaders.odin -- The four kinds of user shaders, on a small island.
 *
 * r3d shaders are written in GLSL, but you only write the interesting part:
 * r3d inserts it into its own render passes. There are four kinds:
 *   - Surface shaders: replace parts of a material (water.glsl, dissolve.glsl)
 *   - Surface shaders for decals: same, projected onto the scene (caustics.glsl)
 *   - Sky shaders: generate a sky cubemap (sky.glsl)
 *   - Screen shaders: process the final image (outline.glsl, film.glsl)
 *
 * The shaders are in examples/resources/shaders, read them along with this file.
 */
package user_shaders

import "core:math"
import rl "vendor:raylib"
import r3d "../r3d"
import "common"

main :: proc() {
    rl.InitWindow(1280, 720, "[r3d] - User shaders")
    defer rl.CloseWindow()
    rl.SetTargetFPS(60)

    r3d.Init()
    defer r3d.Close()
    env := r3d.GetEnvironment(nil)
    r3d.SetAntiAliasingMode(nil, .FXAA)
    env.tonemap.mode = .ACES
    env.bloom.mode = .MIX
    env.bloom.intensity = 0.03

    // --- Sky shader ---
    // The sky shader fills a cubemap, then used like any other sky.
    // It only runs again when the sky is updated, here when the hour changes

    sky_shader := r3d.LoadSkyShader("./resources/shaders/sky.glsl")
    defer r3d.UnloadSkyShader(sky_shader)
    sky := r3d.GenCustomSky(256, sky_shader)
    defer r3d.UnloadCubemap(sky)
    ambient := r3d.GenAmbientMap(sky, {.ILLUMINATION, .REFLECTION})
    defer r3d.UnloadAmbientMap(ambient)
    env.background.sky = sky
    env.ambient._map = ambient

    sun := r3d.CreateDirLight({0, -1, 0}, rl.WHITE, 3)
    sun_shadow := r3d.LoadShadowMap(.DIR)
    defer r3d.UnloadShadowMap(sun_shadow)

    // --- Island ---

    sea_floor := r3d.GenMeshPlane(160, 160, 1, 1)
    defer r3d.UnloadMesh(sea_floor)
    island := r3d.GenMeshCylinderEx(4, 2.6, 2.3, 48, 1, false, true)
    defer r3d.UnloadMesh(island)
    sand_mat := r3d.GetDefaultMaterial()
    sand_mat.albedo.color = {215, 190, 140, 255}
    sea_floor_mat := sand_mat
    sea_floor_mat.albedo.color = {120, 115, 95, 255}

    // --- Surface shader: water ---
    // Assigned to a material like a texture
    // The plane is finely subdivided, the vertex stage needs vertices to shape the waves

    water := r3d.GenMeshPlane(160, 160, 320, 320)
    defer r3d.UnloadMesh(water)
    water_mat := r3d.GetDefaultMaterial()
    water_mat.transparencyMode = .BLEND
    water_mat.shader = r3d.LoadSurfaceShader("./resources/shaders/water.glsl")
    defer r3d.UnloadSurfaceShader(water_mat.shader)

    // --- Surface shader: dissolve, applied to the materials of a model ---

    dissolve := r3d.LoadSurfaceShader("./resources/shaders/dissolve.glsl")
    defer r3d.UnloadSurfaceShader(dissolve)
    helmet := r3d.LoadModel("./resources/models/DamagedHelmet.glb")
    defer r3d.UnloadModel(helmet, true)
    for &material in helmet.materials[:helmet.materialCount] {
        material.shader = dissolve
    }

    // --- Decal shader: caustics projected on the sea floor ---
    // 'applyColor' disabled, the floor keeps its color, the decal only adds light

    caustics := r3d.DECAL_BASE
    caustics.applyColor = false
    caustics.uvScale = {100, 100}
    caustics.shader = r3d.LoadSurfaceShader("./resources/shaders/caustics.glsl")
    defer r3d.UnloadSurfaceShader(caustics.shader)

    // --- Screen shaders ---
    // Each one runs at a chosen stage of the post-processing, see r3d.ScreenShaderStage

    outline := r3d.LoadScreenShader("./resources/shaders/outline.glsl")
    defer r3d.UnloadScreenShader(outline)
    film := r3d.LoadScreenShader("./resources/shaders/film.glsl")
    defer r3d.UnloadScreenShader(film)

    // Remove the screen shaders from the chains before unloading them (defers run in reverse)
    defer {
        r3d.SetScreenShaderChain(.OUTPUT, nil, 0)
        r3d.SetScreenShaderChain(.FINAL, nil, 0)
    }

    // --- Settings ---

    hour: f32 = 9
    sky_dirty := true
    wave_height: f32 = 0.15
    dissolve_amount: f32 = 0
    auto_dissolve := true
    caustics_on := true
    outline_on := false
    film_on := true

    orbit := common.Orbit_Camera{target = {0, 0.8, 0}, distance = 8, yaw = 20, pitch = 12, auto_speed = 5, max_distance = 30}

    for !rl.WindowShouldClose() {
        camera := common.orbit_camera_update(&orbit)
        time := f32(rl.GetTime())

        // The sun turns around the island from 6h (east) to 18h (west)
        angle := (hour - 6) / 12 * math.PI
        to_sun := rl.Vector3Normalize({math.cos(angle), math.sin(angle), 0.35})

        if sky_dirty {
            // Uniforms are set by name and address, their type is the one declared in GLSL
            r3d.SetSkyShaderUniform(sky_shader, "u_sun_dir", &to_sun)
            r3d.UpdateCustomSky(&sky, sky_shader)
            r3d.UpdateAmbientMap(ambient, sky)
            sky_dirty = false
        }

        sun.direction = -to_sun

        // A directional shadow covers the view up to 'range', the further, the blurrier.
        // It is fitted here to the island seen from the camera
        sun.range = orbit.distance + 8
        sun.energy = 3 * clamp(to_sun.y * 4, 0, 1)
        sun.color = rl.ColorLerp({255, 150, 80, 255}, {255, 245, 230, 255}, clamp(to_sun.y * 2, 0, 1))

        if auto_dissolve do dissolve_amount = 0.5 - 0.5 * math.cos(time * 0.6)

        r3d.SetSurfaceShaderUniform(water_mat.shader, "u_wave_height", &wave_height)
        r3d.SetSurfaceShaderUniform(dissolve, "u_amount", &dissolve_amount)

        // A chain is an array of shaders run in order
        r3d.SetScreenShaderChain(.OUTPUT, &outline, outline_on ? 1 : 0)
        r3d.SetScreenShaderChain(.FINAL, &film, film_on ? 1 : 0)

        rl.BeginDrawing()

            r3d.Begin(camera)

                if sun.energy > 0 do r3d.PushLightEx(sun, sun_shadow, true)

                r3d.DrawMesh(sea_floor, sea_floor_mat, {0, -2, 0}, 1)
                r3d.DrawMesh(island, sand_mat, {0, -0.9, 0}, 1) // Generated cylinders are centered
                r3d.DrawModelEx(helmet, {0, 1.1, 0}, rl.QuaternionFromAxisAngle({0, 1, 0}, 0.25 * time), {0.9, 0.9, 0.9})

                // The decal box covers the sea floor, 2 units high around it
                if caustics_on do r3d.DrawDecalEx(caustics, {0, -2, 0}, 1, {160, 2, 160})

                r3d.DrawMesh(water, water_mat, {0, -0.3, 0}, 1)

            r3d.End()

            common.ui_begin("USER SHADERS")
                common.ui_section("Sky shader")
                sky_dirty |= common.ui_slider("Hour", &hour, 4.5, 19.5)
                common.ui_section("Surface shaders")
                common.ui_slider("Wave height", &wave_height, 0, 0.5)
                common.ui_toggle("Auto dissolve", &auto_dissolve)
                if common.ui_slider("Dissolve", &dissolve_amount, 0, 1) do auto_dissolve = false
                common.ui_toggle("Caustics decal", &caustics_on)
                common.ui_section("Screen shaders")
                common.ui_toggle("Outline (output stage)", &outline_on)
                common.ui_toggle("Film (final stage)", &film_on)
            common.ui_end()

        rl.EndDrawing()
    }
}
