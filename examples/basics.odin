/* basics.odin -- The minimal r3d program: a model lit by its environment.
 *
 * Start here. A program loads its resources once, then draws them every frame
 * between r3d.Begin() and r3d.End(). Two resources are enough for a realistic image:
 *   - A model: its shape (meshes) and materials (textures telling how its surface reacts to light)
 *   - A panorama: a 360 degree photo of a real place, recording the light from every direction
 */
package basics

import rl "vendor:raylib"
import r3d "../r3d"
import "common"

main :: proc() {
    rl.InitWindow(1280, 720, "[r3d] - Basics")
    defer rl.CloseWindow()
    rl.SetTargetFPS(60)

    // r3d needs the OpenGL context created by raylib, so it is initialized after the window
    r3d.Init()
    defer r3d.Close()

    // The environment holds the background, the ambient light and the effects of a viewport,
    // nil being the default viewport
    env := r3d.GetEnvironment(nil)
    r3d.SetAntiAliasingMode(nil, .SMAA)
    r3d.SetTextureFilter(.ANISOTROPIC_8X)

    // The model comes with its meshes, materials and textures
    helmet := r3d.LoadModel("./resources/models/DamagedHelmet.glb")
    defer r3d.UnloadModel(helmet, true)

    // The panorama is drawn behind the model, and turned into the light reaching it from every
    // direction (the "ambient map"): its reflections and shading come from the place itself
    sky := r3d.LoadCubemap("./resources/panorama/outdoor.png", .AUTO_DETECT)
    defer r3d.UnloadCubemap(sky)
    ambient := r3d.GenAmbientMap(sky, {.ILLUMINATION, .REFLECTION})
    defer r3d.UnloadAmbientMap(ambient)
    env.background.sky = sky
    env.ambient._map = ambient

    // Light values are turned into screen colors like a camera would (tonemapping),
    // and the brightest parts glow a little (bloom)
    env.tonemap.mode = .AGX
    env.bloom.mode = .MIX
    env.bloom.intensity = 0.03

    orbit := common.Orbit_Camera{distance = 3.2, yaw = 30, pitch = 10, auto_speed = 8}

    for !rl.WindowShouldClose() {
        camera := common.orbit_camera_update(&orbit)

        rl.BeginDrawing()

            // Draws between r3d.Begin() and r3d.End() are recorded, r3d.End() renders them all at once
            r3d.Begin(camera)
                r3d.DrawModel(helmet, {0, 0, 0}, 1)
            r3d.End()

            common.ui_hint("Drag with the left mouse button to turn around, scroll to zoom")

        rl.EndDrawing()
    }
}
