/* lights.odin -- Hundreds of dynamic lights, shadows and volumetric fog.
 *
 * r3d supports three kinds of lights:
 *   - Directional: parallel rays coming from far away (sun, moon)
 *   - Spot: a cone from a point (flashlight, street lamp)
 *   - Omni: all directions from a point (bulb, fireball)
 *
 * Spot and omni lights have a range, the GPU only computes them where they reach,
 * which is why a scene can afford hundreds of them. Shadows are much more
 * expensive, so give shadow maps only to the lights that really need them.
 */
package lights

import "core:math"
import rl "vendor:raylib"
import r3d "../r3d"
import "common"

MAX_LIGHTS :: 1024
GRID       :: 10

main :: proc() {
    rl.InitWindow(1280, 720, "[r3d] - Lights")
    defer rl.CloseWindow()
    rl.SetTargetFPS(60)

    r3d.Init()
    defer r3d.Close()
    env := r3d.GetEnvironment(nil)
    r3d.SetAntiAliasingMode(nil, .FXAA)

    // --- Night environment ---

    env.background.color = {6, 8, 14, 255}
    env.ambient.color = {12, 14, 24, 255}
    env.tonemap.mode = .ACES

    // Bloom makes the brightest pixels bleed into their neighbors, like a camera lens does
    env.bloom.mode = .MIX
    env.bloom.intensity = 0.2

    // Volumetric fog: the light scattered by the air becomes visible, as halos and rays.
    // Each light sets its share with 'fogEnergy'
    env.volumetricFog.enabled = true
    env.volumetricFog.scatteringDensity = 0.02
    env.volumetricFog.absorptionDensity = 0.01

    // The fog is sampled every 'stepSize' units along each view ray, leaving a fine noise:
    // smaller steps make it fainter but cost more (the default, 1.0, shows in narrow cones)
    env.volumetricFog.stepSize = 0.3

    // --- Scene ---

    ground := r3d.GenMeshPlane(80, 80, 1, 1)
    defer r3d.UnloadMesh(ground)
    ground_mat := r3d.GetDefaultMaterial()
    ground_mat.albedo.color = {70, 70, 75, 255}
    ground_mat.orm.roughness = 0.5

    pillar := r3d.GenMeshCube(0.6, 4, 0.6)
    defer r3d.UnloadMesh(pillar)
    pillar_mat := r3d.GetDefaultMaterial()
    pillar_mat.albedo.color = {200, 195, 185, 255}
    pillar_mat.orm.roughness = 0.7

    // Instancing draws many copies of a mesh in one call, each with its own position.
    // The positions live in a GPU buffer, filled once since the pillars never move
    pillars := r3d.LoadInstanceBuffer(GRID * GRID, {.POSITION})
    defer r3d.UnloadInstanceBuffer(pillars)
    pillar_positions := cast([^]rl.Vector3)r3d.MapInstances(pillars, {.POSITION}, false)
    for i in 0 ..< GRID * GRID {
        pillar_positions[i] = {f32(i % GRID - GRID / 2) * 5 + 2.5, 1.5, f32(i / GRID - GRID / 2) * 5 + 2.5}
    }
    r3d.UnmapInstances(pillars, {.POSITION})

    // --- Omni lights, with a small glowing sphere to show where they are ---

    lights: [MAX_LIGHTS]r3d.Light
    light_seeds: [MAX_LIGHTS]rl.Vector3
    for i in 0 ..< MAX_LIGHTS {
        color := rl.ColorFromHSV(f32(rl.GetRandomValue(0, 360)), 0.6, 1)
        lights[i] = r3d.CreateOmniLight({0, 0, 0}, 5, color, 2)
        lights[i].fogEnergy = 0.5
        light_seeds[i] = {f32(rl.GetRandomValue(0, 1000)), f32(rl.GetRandomValue(0, 1000)), f32(rl.GetRandomValue(0, 1000))}
    }

    // An unlit material ignores lighting and shows its color as is,
    // each sphere takes the color of its light from its instance color
    bulb := r3d.GenMeshSphere(0.08, 8, 16)
    defer r3d.UnloadMesh(bulb)
    bulb_mat := r3d.GetDefaultMaterial()
    bulb_mat.unlit = true

    bulbs := r3d.LoadInstanceBuffer(MAX_LIGHTS, {.POSITION, .COLOR})
    defer r3d.UnloadInstanceBuffer(bulbs)

    // --- Lights with shadows ---

    moon := r3d.CreateDirLight({0.4, -1, 0.3}, {120, 140, 200, 255}, 0.3)
    moon_shadow := r3d.LoadShadowMap(.DIR, 4096)
    defer r3d.UnloadShadowMap(moon_shadow)

    spot := r3d.CreateSpotLight({0, 12, 0}, {0, -1, 0}, 40, {255, 230, 190, 255}, 6)
    spot.outerCutOff = 18 // Cone angle, in degrees
    spot.innerCutOff = 12 // Full intensity inside this angle, fading to the outer one
    spot.fogEnergy = 2
    spot_shadow := r3d.LoadShadowMap(.SPOT, 2048)
    defer r3d.UnloadShadowMap(spot_shadow)

    // --- Settings ---

    light_count: i32 = 128
    light_range: f32 = 5
    light_energy: f32 = 2
    animate := true
    moon_on := true
    spot_on := true
    softness: f32 = 0.05
    fog := true
    fog_density: f32 = 0.02
    time: f32 = 0

    orbit := common.Orbit_Camera{target = {0, 1, 0}, distance = 24, yaw = 35, pitch = 25, auto_speed = 4}

    for !rl.WindowShouldClose() {
        camera := common.orbit_camera_update(&orbit)
        if animate do time += rl.GetFrameTime()

        // Move the lights along smooth pseudo random paths
        bulb_positions := cast([^]rl.Vector3)r3d.MapInstances(bulbs, {.POSITION}, true)
        bulb_colors := cast([^]rl.Color)r3d.MapInstances(bulbs, {.COLOR}, true)
        for i in 0 ..< light_count {
            s := light_seeds[i]
            lights[i].position = {
                28 * math.sin(0.05 * time + s.x),
                0.6 + 1.5 * (0.5 + 0.5 * math.sin(0.7 * time + s.y)),
                28 * math.sin(0.04 * time + s.z),
            }
            lights[i].range = light_range
            lights[i].energy = light_energy
            bulb_positions[i] = lights[i].position
            bulb_colors[i] = lights[i].color
        }
        r3d.UnmapInstances(bulbs, {.POSITION, .COLOR})

        // The spot sweeps the scene like a searchlight
        spot.direction = rl.Vector3Normalize({8 * math.cos(0.3 * time), -12, 8 * math.sin(0.3 * time)})
        moon_shadow.softness = softness
        spot_shadow.softness = softness

        env.volumetricFog.enabled = fog
        env.volumetricFog.scatteringDensity = fog_density

        rl.BeginDrawing()

            r3d.Begin(camera)

                // Both shadows change every frame, the moon's follows the camera, the spot moves
                if moon_on do r3d.PushLightEx(moon, moon_shadow, true)
                if spot_on do r3d.PushLightEx(spot, spot_shadow, true)

                // Lights without shadow are pushed with r3d.PushLight()
                for light in lights[:light_count] {
                    r3d.PushLight(light)
                }

                r3d.DrawMesh(ground, ground_mat, {0, 0, 0}, 1)
                r3d.DrawMeshInstanced(pillar, pillar_mat, pillars, GRID * GRID)
                r3d.DrawMeshInstanced(bulb, bulb_mat, bulbs, light_count)

            r3d.End()

            common.ui_begin("LIGHTS")
                common.ui_section("Omni lights")
                common.ui_slider_int("Count", &light_count, 0, MAX_LIGHTS)
                common.ui_slider("Range", &light_range, 1, 15)
                common.ui_slider("Energy", &light_energy, 0, 10)
                common.ui_toggle("Animate", &animate)
                common.ui_section("Shadow casters")
                common.ui_toggle("Moon (directional)", &moon_on)
                common.ui_toggle("Searchlight (spot)", &spot_on)
                common.ui_slider("Shadow softness", &softness, 0, 0.3)
                common.ui_section("Volumetric fog")
                common.ui_toggle("Enabled", &fog)
                common.ui_slider("Density", &fog_density, 0, 0.1)
            common.ui_end()

        rl.EndDrawing()
    }
}
