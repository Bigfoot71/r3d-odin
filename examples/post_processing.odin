/* post_processing.odin -- The camera side of rendering: bloom, depth of field, exposure, color.
 *
 * r3d renders in "HDR" so light values are not limited to 1.0, a neon tube can be a hundred
 * times brighter than a wall. Post-processing turns this physical image into the final
 * picture, the way a camera and its lens would:
 *   bloom -> depth of field -> exposure -> tonemapping -> color grading -> anti-aliasing
 */
package post_processing

import "core:math"
import rl "vendor:raylib"
import r3d "../r3d"
import "common"

NEON_COUNT :: 10

main :: proc() {
    rl.InitWindow(1280, 720, "[r3d] - Post-processing")
    defer rl.CloseWindow()
    rl.SetTargetFPS(60)

    r3d.Init()
    defer r3d.Close()
    env := r3d.GetEnvironment(nil)
    r3d.SetTextureFilter(.ANISOTROPIC_8X)

    env.background.color = {4, 4, 8, 255}
    env.ambient.color = {10, 10, 16, 255}

    // Screen space reflections, for the glossy floor
    env.ssr.enabled = true

    // --- Scene: a helmet surrounded by neon tubes, on a glossy floor ---

    helmet := r3d.LoadModel("./resources/models/DamagedHelmet.glb")
    defer r3d.UnloadModel(helmet, true)

    floor := r3d.GenMeshPlane(60, 60, 1, 1)
    defer r3d.UnloadMesh(floor)
    floor_mat := r3d.GetDefaultMaterial()
    floor_mat.albedo.color = {70, 70, 78, 255}
    floor_mat.orm.roughness = 0.2

    // Emission is light given off by the surface itself
    // Its energy can go well above 1.0, and bloom spreads this excess around
    tube := r3d.GenMeshCylinder(0.06, 3, 16)
    defer r3d.UnloadMesh(tube)
    neon_mats: [NEON_COUNT]r3d.Material
    neon_lights: [NEON_COUNT]r3d.Light
    neon_positions: [NEON_COUNT]rl.Vector3

    for i in 0 ..< NEON_COUNT {
        angle := 2 * math.PI * f32(i) / NEON_COUNT
        radius: f32 = i % 2 == 1 ? 4 : 7
        color := rl.ColorFromHSV(190 + 130 * f32(i % 3) / 2, 0.8, 1)

        neon_positions[i] = {radius * math.cos(angle), -1, radius * math.sin(angle)}

        neon_mats[i] = r3d.GetDefaultMaterial()
        neon_mats[i].albedo.color = rl.BLACK
        neon_mats[i].emission.color = color
        neon_mats[i].emission.energy = 8

        // Emission does not light other objects: each tube also holds a light
        neon_lights[i] = r3d.CreateOmniLight(neon_positions[i] + {0, 1.5, 0}, 8, color, 3)
    }

    // A spot light above the helmet, like in a showroom
    spot := r3d.CreateSpotLight({0, 6, 2}, {0, -6, -2}, 15, {255, 235, 210, 255}, 8)
    spot.outerCutOff = 25
    spot.innerCutOff = 15
    spot_shadow := r3d.LoadShadowMap(.SPOT, 2048)
    defer r3d.UnloadShadowMap(spot_shadow)
    spot_shadow.softness = 0.02

    // --- Settings ---

    bloom_mode := r3d.Bloom.MIX
    bloom_intensity, bloom_radius, bloom_scatter, bloom_threshold: f32 = 0.3, 0.3, 0.5, 0
    dof := true
    focus_distance, focus_scale, max_blur: f32 = 5, 1.5, 16
    auto_exposure := false
    exposure: f32 = 1
    tonemap := r3d.Tonemap.AGX
    brightness, contrast, saturation: f32 = 1, 1.05, 1.1
    aa_mode := r3d.AntiAliasingMode.SMAA
    render_scale: f32 = 1
    upscale := r3d.UpscaleMode.BICUBIC

    orbit := common.Orbit_Camera{target = {0, 0, 0}, distance = 5, yaw = 20, pitch = 8, auto_speed = 6}

    for !rl.WindowShouldClose() {
        camera := common.orbit_camera_update(&orbit)
        time := f32(rl.GetTime())

        // Bloom: pixels brighter than 'threshold' glow, up to 'radius' (a fraction of the image height)
        // 'scatter' gives more light to the wide glows or to the tight ones
        env.bloom.mode = bloom_mode
        env.bloom.intensity = bloom_intensity
        env.bloom.radius = bloom_radius
        env.bloom.scatter = bloom_scatter
        env.bloom.threshold = bloom_threshold

        // Depth of field: what is away from the focus distance gets blurred,
        // a smaller 'focusScale' narrows the sharp zone
        env.dof.mode = dof ? .ENABLED : .DISABLED
        env.dof.focusPoint = focus_distance
        env.dof.focusScale = focus_scale
        env.dof.maxBlurSize = max_blur

        // Exposure scales the brightness of the whole image
        // Auto exposure measures the image and adapts over time, like an eye
        env.autoExposure.enabled = auto_exposure
        env.tonemap.exposure = exposure
        env.tonemap.mode = tonemap

        // Color grading, on the final colors
        env.colorGrading.brightness = brightness
        env.colorGrading.contrast = contrast
        env.colorGrading.saturation = saturation

        // Viewport settings (nil is the default viewport)
        // Rendering fewer pixels than the window has, then upscaling them, is faster but a bit blurrier
        // TAA blends the frames over time, with 'Nearest' it also upscales them itself (temporal upscaling)
        r3d.SetAntiAliasingMode(nil, aa_mode)
        r3d.SetRenderSize(nil, i32(f32(rl.GetRenderWidth()) * render_scale), i32(f32(rl.GetRenderHeight()) * render_scale))
        r3d.SetUpscaleMode(nil, upscale)

        rl.BeginDrawing()

            r3d.Begin(camera)

                r3d.PushLightEx(spot, spot_shadow, true)

                for i in 0 ..< NEON_COUNT {
                    r3d.PushLight(neon_lights[i])
                    r3d.DrawMesh(tube, neon_mats[i], neon_positions[i], 1)
                }

                r3d.DrawMesh(floor, floor_mat, {0, -1, 0}, 1)
                // The helmet moves by itself: a motion key lets the TAA follow it instead of smearing it
                r3d.SetMotionKey(u64(uintptr(&helmet)))
                r3d.DrawModelEx(helmet, {0, 0.1 * math.sin(time), 0}, rl.QuaternionFromAxisAngle({0, 1, 0}, 0.3 * time), {1, 1, 1})

            r3d.End()

            common.ui_begin("POST-PROCESSING")
                common.ui_section("Bloom")
                common.ui_combo("Mode", &bloom_mode, "Disabled;Mix;Additive;Screen")
                common.ui_slider("Intensity", &bloom_intensity, 0, 1)
                common.ui_slider("Radius", &bloom_radius, 0, 1)
                common.ui_slider("Scatter", &bloom_scatter, 0, 1)
                common.ui_slider("Threshold", &bloom_threshold, 0, 4)
                common.ui_section("Depth of field")
                common.ui_toggle("Enabled", &dof)
                common.ui_slider("Focus distance", &focus_distance, 0.5, 15)
                common.ui_slider("Focus depth", &focus_scale, 0.1, 5)
                common.ui_slider("Max blur", &max_blur, 0, 30)
                common.ui_section("Exposure and color")
                common.ui_toggle("Auto exposure", &auto_exposure)
                common.ui_slider("Exposure", &exposure, 0.1, 4)
                common.ui_combo("Tonemap", &tonemap, "Linear;Reinhard;Filmic;ACES;AgX")
                common.ui_slider("Brightness", &brightness, 0.5, 1.5)
                common.ui_slider("Contrast", &contrast, 0.5, 1.5)
                common.ui_slider("Saturation", &saturation, 0, 2)
                common.ui_section("Output")
                common.ui_combo("Anti-aliasing", &aa_mode, "None;FXAA;SMAA;TAA")
                common.ui_slider("Render scale", &render_scale, 0.25, 1)
                common.ui_combo("Upscale", &upscale, "Nearest;Linear;Bicubic;FSR")
                common.ui_text("With TAA, Nearest is a temporal upscaling")
            common.ui_end()

        rl.EndDrawing()
    }
}
