/* animation.odin -- Skeletal animation: a character driven by an animation tree, and a crowd.
 *
 * An animated model has a skeleton: bones moving its vertices. Animations are stored apart
 * (an "animation library") and played by an "animation player", which computes the pose
 * of the skeleton every frame.
 *
 * To mix animations, an "animation tree" combines nodes. Here, blend nodes mix the walk
 * directions by weight, so a diagonal mixes walking forward or backward with a side step:
 *
 *              root (idle <-> move)
 *             /    \
 *          idle     move (longitudinal <-> lateral)
 *                  /    \
 *     (forward <-> backward)  (left <-> right)
 */
package animation

import "core:fmt"
import "core:math"
import "core:math/linalg"
import rl "vendor:raylib"
import r3d "../r3d"
import "common"

CROWD :: 12

Anim :: enum { IDLE, FORWARD, BACKWARD, LEFT, RIGHT }

// The animations of YBot.glb
ANIMATIONS := [Anim]cstring{
    .IDLE     = "idle",
    .FORWARD  = "walk forward",
    .BACKWARD = "walk backward",
    .LEFT     = "walk left",
    .RIGHT    = "walk right",
}

// A node mixing two nodes, 'blend' goes from the first (0) to the second (1)
create_blend :: proc(tree: ^r3d.AnimationTree, a, b: ^r3d.AnimationTreeNode) -> ^r3d.AnimationTreeNode {
    node := r3d.CreateBlend2Node(tree, {blend = 0})
    r3d.AddAnimationNode(node, a, 0)
    r3d.AddAnimationNode(node, b, 1)
    return node
}

set_blend :: proc(node: ^r3d.AnimationTreeNode, blend: f32) {
    r3d.SetBlend2NodeParams(node, {blend = blend})
}

main :: proc() {
    rl.InitWindow(1280, 720, "[r3d] - Animation")
    defer rl.CloseWindow()
    rl.SetTargetFPS(60)

    r3d.Init()
    defer r3d.Close()
    env := r3d.GetEnvironment(nil)
    r3d.SetAntiAliasingMode(nil, .SMAA)

    // --- Environment ---

    sky := r3d.LoadCubemap("./resources/panorama/sky.png", .AUTO_DETECT)
    defer r3d.UnloadCubemap(sky)
    ambient := r3d.GenAmbientMap(sky, {.ILLUMINATION, .REFLECTION})
    defer r3d.UnloadAmbientMap(ambient)
    env.background.sky = sky
    env.background.energy = 0.6
    env.ambient._map = ambient
    env.ambient.energy = 0.5
    env.tonemap.mode = .AGX
    env.ssao.enabled = true

    light := r3d.CreateDirLight({-1, -2, -1}, rl.WHITE, 2.5)
    shadow := r3d.LoadShadowMap(.DIR, 4096)
    defer r3d.UnloadShadowMap(shadow)
    shadow.softness = 0.05

    floor := r3d.GenMeshPlane(100, 100, 1, 1)
    defer r3d.UnloadMesh(floor)
    floor_mat := r3d.GetDefaultMaterial()
    floor_mat.albedo.color = {150, 150, 155, 255}
    floor_mat.orm.roughness = 0.6

    // --- Player character: model, animations, player and tree ---

    ybot := r3d.LoadModel("./resources/models/YBot.glb")
    defer r3d.UnloadModel(ybot, true)
    ybot_anims := r3d.LoadAnimationLib("./resources/models/YBot.glb")
    defer r3d.UnloadAnimationLib(ybot_anims)
    ybot_player := r3d.LoadAnimationPlayer(ybot.skeleton, ybot_anims)
    defer r3d.UnloadAnimationPlayer(ybot_player)

    // Root bone 0: the hips motion is removed from the animations, so the character
    // walks in place and the program moves it
    tree := r3d.LoadAnimationTreeEx(ybot_player, 12, 0)
    defer r3d.UnloadAnimationTree(tree)

    // Mixed walk cycles must last the same time, or one would lift a foot while the other
    // puts it down. Each walk is sped up or slowed down to match the forward one
    cycle := r3d.GetAnimation(ybot_anims, ANIMATIONS[.FORWARD]).duration

    anims: [Anim]^r3d.AnimationTreeNode
    for name, anim in ANIMATIONS {
        duration := r3d.GetAnimation(ybot_anims, name).duration
        params := r3d.AnimationNodeParams{
            state = {speed = anim == .IDLE ? 1 : duration / cycle, play = true, loop = true},
        }
        copy(params.name[:], transmute([]i8)string(name))
        anims[anim] = r3d.CreateAnimationNode(&tree, params)
    }

    longitudinal := create_blend(&tree, anims[.FORWARD], anims[.BACKWARD])
    lateral := create_blend(&tree, anims[.LEFT], anims[.RIGHT])
    move := create_blend(&tree, longitudinal, lateral)
    root := create_blend(&tree, anims[.IDLE], move)
    r3d.AddRootAnimationNode(&tree, root)

    // --- Crowd: one model and one player shared by all the instances ---
    // All instances share the same pose, enough for a background crowd

    cesium := r3d.LoadModel("./resources/models/CesiumMan.glb")
    defer r3d.UnloadModel(cesium, true)
    cesium_anims := r3d.LoadAnimationLib("./resources/models/CesiumMan.glb")
    defer r3d.UnloadAnimationLib(cesium_anims)
    cesium_player := r3d.LoadAnimationPlayer(cesium.skeleton, cesium_anims)
    defer r3d.UnloadAnimationPlayer(cesium_player)
    r3d.SetAnimationLoop(&cesium_player, 0, true)
    r3d.PlayAnimation(&cesium_player, 0)

    crowd := r3d.LoadInstanceBuffer(CROWD, {.POSITION, .ROTATION})
    defer r3d.UnloadInstanceBuffer(crowd)

    // --- Settings ---

    speed: f32 = 1
    response: f32 = 6
    position: rl.Vector3
    motion: rl.Vector2 // Smoothed input: x = left, y = forward

    orbit := common.Orbit_Camera{distance = 4.5, yaw = 200, pitch = 15}

    for !rl.WindowShouldClose() {
        dt := rl.GetFrameTime()
        time := f32(rl.GetTime())

        // --- Player: WASD gives a direction, smoothed so the mix changes progressively ---

        input := rl.Vector2{
            f32(int(rl.IsKeyDown(.A))) - f32(int(rl.IsKeyDown(.D))),
            f32(int(rl.IsKeyDown(.W))) - f32(int(rl.IsKeyDown(.S))),
        }
        input = rl.Vector2Normalize(input)
        motion = linalg.lerp(motion, input, clamp(response * dt, 0, 1))

        position.x += motion.x * 1.2 * speed * dt
        position.z += motion.y * 1.2 * speed * dt
        orbit.target = position + {0, 1, 0}

        // Weights of the tree, from the direction:
        // - root: how much the character moves at all
        // - move: share of the side step, 0.5 for a diagonal
        // - longitudinal / lateral: which way on each axis
        side_x, side_z := abs(motion.x), abs(motion.y)
        set_blend(root, clamp(rl.Vector2Length(motion), 0, 1))
        set_blend(move, side_x + side_z > 1e-4 ? side_x / (side_x + side_z) : 0)
        set_blend(longitudinal, motion.y < 0 ? 1 : 0)
        set_blend(lateral, motion.x < 0 ? 1 : 0)

        // Updating the tree advances the animations, mixes them and sends the pose to the GPU
        r3d.UpdateAnimationTree(&tree, speed * dt)

        // --- Crowd: walking along a circle around the scene ---

        r3d.UpdateAnimationPlayer(&cesium_player, dt)

        crowd_positions := cast([^]rl.Vector3)r3d.MapInstances(crowd, {.POSITION}, true)
        crowd_rotations := cast([^]rl.Quaternion)r3d.MapInstances(crowd, {.ROTATION}, true)
        for i in 0 ..< CROWD {
            angle := 2 * math.PI * f32(i) / CROWD + 0.12 * time
            crowd_positions[i] = {6 * math.cos(angle), 0, 6 * math.sin(angle)}
            crowd_rotations[i] = rl.QuaternionFromAxisAngle({0, 1, 0}, -angle) // Facing the direction of the circle
        }
        r3d.UnmapInstances(crowd, {.POSITION, .ROTATION})

        camera := common.orbit_camera_update(&orbit)

        rl.BeginDrawing()

            r3d.Begin(camera)
                r3d.PushLightEx(light, shadow, true)
                r3d.DrawMesh(floor, floor_mat, {0, 0, 0}, 1)
                r3d.DrawAnimatedModel(ybot, tree.player, position, 1)
                r3d.DrawAnimatedModelInstanced(cesium, cesium_player, crowd, CROWD)
            r3d.End()

            common.ui_begin("ANIMATION")
                common.ui_text(fmt.ctprintf("Direction: %.2f left, %.2f forward", motion.x, motion.y))
                common.ui_slider("Speed", &speed, 0, 2)
                common.ui_slider("Response", &response, 1, 20)
            common.ui_end()

            common.ui_hint("WASD to walk, drag with the left mouse button to turn around")

        rl.EndDrawing()
    }
}
