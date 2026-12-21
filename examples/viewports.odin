/* viewports.odin -- Several views of one scene: split screen and a minimap rendered to a texture.
 *
 * A viewport holds what a view needs to render, like its intermediate images, the history
 * of its temporal effects... r3d.Begin() uses the default viewport and draws to the
 * screen, r3d.BeginPro() chooses the viewport, the target and the area to draw into.
 *
 * Each view is a full render, the scene is pushed again between each Begin/End,
 * with the environment (background, ambient light, effects) of its viewport.
 */
package viewports

import "core:math"
import rl "vendor:raylib"
import r3d "../r3d"
import "common"

BUILDINGS :: 144

Scene :: struct {
    cube:         r3d.Mesh,
    building_mat: r3d.Material,
    buildings:    r3d.InstanceBuffer,
    ground:       r3d.Mesh,
    ground_mat:   r3d.Material,
    drone:        r3d.Mesh,
    drone_mat:    r3d.Material,
    sun:          r3d.Light,
    sun_shadow:   r3d.ShadowMap,
    drone_light:  r3d.Light,
}

// Pushes the scene, called by every view
draw_scene :: proc(s: Scene) {
    r3d.PushLightEx(s.sun, s.sun_shadow, true)
    r3d.PushLight(s.drone_light)
    r3d.DrawMesh(s.ground, s.ground_mat, {0, 0, 0}, 1)
    r3d.DrawMeshInstanced(s.cube, s.building_mat, s.buildings, BUILDINGS)
    r3d.DrawMesh(s.drone, s.drone_mat, s.drone_light.position, 1)
}

main :: proc() {
    rl.InitWindow(1280, 720, "[r3d] - Viewports")
    defer rl.CloseWindow()
    rl.SetTargetFPS(60)

    r3d.Init()
    defer r3d.Close()
    env := r3d.GetEnvironment(nil)
    r3d.SetAntiAliasingMode(nil, .FXAA)

    // --- Extra viewports ---
    // Their capacity is the largest size they can render (the default viewport covers the whole monitor)
    // Settings like anti-aliasing are per viewport

    monitor := rl.GetCurrentMonitor()
    right_view := r3d.LoadViewport(rl.GetMonitorWidth(monitor), rl.GetMonitorHeight(monitor))
    defer r3d.UnloadViewport(right_view)
    r3d.SetAntiAliasingMode(right_view, .FXAA)

    minimap_view := r3d.LoadViewport(256, 256)
    defer r3d.UnloadViewport(minimap_view)
    minimap := rl.LoadRenderTexture(256, 256)
    defer rl.UnloadRenderTexture(minimap)

    // --- Scene: a small city and a drone carrying a light ---

    sky_params := r3d.PROCEDURAL_SKY_BASE
    sky_params.skyTopColor = {50, 100, 185, 255}
    sky_params.skyHorizonColor = {185, 205, 225, 255}
    sky_params.groundHorizonColor = sky_params.skyHorizonColor
    sky_params.groundBottomColor = {90, 95, 100, 255}

    sky := r3d.GenProceduralSky(512, sky_params)
    defer r3d.UnloadCubemap(sky)
    ambient := r3d.GenAmbientMap(sky, {.ILLUMINATION, .REFLECTION})
    defer r3d.UnloadAmbientMap(ambient)
    env.background.sky = sky
    env.ambient._map = ambient
    env.tonemap.mode = .AGX
    env.bloom.mode = .MIX

    // Each viewport has its own environment
    // The right view copies the main one, the minimap gets a plain background and no bloom
    r3d.SetEnvironment(right_view, env)
    r3d.SetEnvironment(minimap_view, env)

    map_background := r3d.ENV_BACKGROUND_BASE
    map_background.color = {40, 45, 50, 255}
    r3d.SetBackground(minimap_view, map_background)
    r3d.SetBloom(minimap_view, r3d.ENV_BLOOM_BASE)

    scene: Scene

    scene.sun = r3d.CreateDirLight({-1, -2, -0.5}, rl.WHITE, 2.5)
    scene.sun_shadow = r3d.LoadShadowMap(.DIR, 4096)
    defer r3d.UnloadShadowMap(scene.sun_shadow)

    scene.ground = r3d.GenMeshPlane(1000, 1000, 1, 1)
    defer r3d.UnloadMesh(scene.ground)
    scene.ground_mat = r3d.GetDefaultMaterial()
    scene.ground_mat.albedo.color = {90, 95, 100, 255}

    scene.cube = r3d.GenMeshCube(1, 1, 1)
    defer r3d.UnloadMesh(scene.cube)
    scene.building_mat = r3d.GetDefaultMaterial()
    scene.building_mat.orm.roughness = 0.6

    scene.buildings = r3d.LoadInstanceBuffer(BUILDINGS, {.POSITION, .SCALE, .COLOR})
    defer r3d.UnloadInstanceBuffer(scene.buildings)
    positions := cast([^]rl.Vector3)r3d.MapInstances(scene.buildings, {.POSITION}, false)
    scales := cast([^]rl.Vector3)r3d.MapInstances(scene.buildings, {.SCALE}, false)
    colors := cast([^]rl.Color)r3d.MapInstances(scene.buildings, {.COLOR}, false)
    for i in 0 ..< BUILDINGS {
        height := f32(rl.GetRandomValue(2, 12))
        positions[i] = {(f32(i % 12) - 5.5) * 6, height / 2, (f32(i / 12) - 5.5) * 6}
        scales[i] = {4, height, 4}
        colors[i] = rl.ColorFromHSV(f32(rl.GetRandomValue(180, 240)), 0.15, f32(rl.GetRandomValue(55, 90)) / 100)
    }
    r3d.UnmapInstances(scene.buildings, {.POSITION, .SCALE, .COLOR})

    scene.drone = r3d.GenMeshSphere(0.4, 16, 32)
    defer r3d.UnloadMesh(scene.drone)
    scene.drone_mat = r3d.GetDefaultMaterial()
    scene.drone_mat.emission.color = rl.ORANGE
    scene.drone_mat.emission.energy = 3
    scene.drone_light = r3d.CreateOmniLight({0, 0, 0}, 20, rl.ORANGE, 6)

    // --- Cameras ---

    chase_cam := r3d.CAMERA_BASE
    orbit := common.Orbit_Camera{distance = 55, yaw = 30, pitch = 35, auto_speed = 5}

    // Orthographic: no perspective, 'fovy' is the height of the view in world units
    map_cam := r3d.CAMERA_BASE
    map_cam.projection = .ORTHOGRAPHIC
    map_cam.fovy = 80
    map_cam.position = {0, 60, 0}
    r3d.CameraLookAt(&map_cam, {0, 0, 0}, {0, 0, -1})

    split := true
    show_map := true

    for !rl.WindowShouldClose() {
        time := f32(rl.GetTime())

        // The drone flies above the roofs
        drone := &scene.drone_light
        drone.position = {30 * math.sin(0.21 * time), 14 + math.sin(time), 24 * math.sin(0.34 * time)}

        // Chase camera: behind and above the drone, looking at it
        ahead := rl.Vector3{30 * math.sin(0.21 * (time + 1)), 14, 24 * math.sin(0.34 * (time + 1))}
        back := rl.Vector3Normalize(drone.position - ahead)
        chase_cam.position = drone.position + back * 8 + {0, 4, 0}
        r3d.CameraLookAt(&chase_cam, drone.position, {0, 1, 0})

        orbit_cam := common.orbit_camera_update(&orbit)

        w, h := f32(rl.GetScreenWidth()), f32(rl.GetScreenHeight())

        // The minimap is rendered first, into its texture
        if show_map {
            r3d.BeginPro(minimap_view, map_cam, minimap, {})
                draw_scene(scene)
            r3d.End()
        }

        rl.BeginDrawing()
            rl.ClearBackground(rl.BLACK)

            // Left (or full screen): the chase camera, in the default viewport
            r3d.BeginPro(nil, chase_cam, {}, {0, 0, split ? w / 2 : w, h})
                draw_scene(scene)
            r3d.End()

            // Right: the orbit camera, in its own viewport
            if split {
                r3d.BeginPro(right_view, r3d.CameraFromRL(orbit_cam), {}, {w / 2, 0, w / 2, h})
                    draw_scene(scene)
                r3d.End()
                rl.DrawLine(i32(w / 2), 0, i32(w / 2), i32(h), rl.BLACK)
            }

            // Render textures are stored upside down in OpenGL, hence the negative height
            if show_map {
                source := rl.Rectangle{0, 0, f32(minimap.texture.width), -f32(minimap.texture.height)}
                dest := rl.Rectangle{w - 266, h - 266, 256, 256}
                rl.DrawTexturePro(minimap.texture, source, dest, {0, 0}, 0, rl.WHITE)
                rl.DrawRectangleLinesEx(dest, 2, rl.RAYWHITE)
            }

            common.ui_begin("VIEWPORTS")
                common.ui_toggle("Split screen", &split)
                common.ui_toggle("Minimap", &show_map)
            common.ui_end()

        rl.EndDrawing()
    }
}
