/* character.odin -- A small playground: character controller, paint decals and x-ray silhouette.
 *
 * - Kinematics: collision queries to move a capsule through a level, sliding along walls
 *   and climbing slopes. No physics engine: the program decides how things move.
 * - Decals: textures projected onto the level where you click.
 * - Stencil: the character stays visible as a silhouette behind walls.
 */
package character

import "core:math"
import rl "vendor:raylib"
import r3d "../r3d"
import "common"

MAX_SPLATS :: 64

GRAVITY    :: -20.0
MOVE_SPEED :: 5.0
JUMP_SPEED :: 8.0

Box :: struct {
    bounds: rl.BoundingBox,
    color:  rl.Color,
}

main :: proc() {
    rl.InitWindow(1280, 720, "[r3d] - Character")
    defer rl.CloseWindow()
    rl.SetTargetFPS(60)

    r3d.Init()
    defer r3d.Close()
    env := r3d.GetEnvironment(nil)
    r3d.SetAntiAliasingMode(nil, .SMAA)
    r3d.SetTextureFilter(.ANISOTROPIC_8X)
    r3d.SetTextureWrap(.REPEAT)

    sky := r3d.GenProceduralSky(512, r3d.PROCEDURAL_SKY_BASE)
    defer r3d.UnloadCubemap(sky)
    ambient := r3d.GenAmbientMap(sky, {.ILLUMINATION, .REFLECTION})
    defer r3d.UnloadAmbientMap(ambient)
    env.background.sky = sky
    env.ambient._map = ambient
    env.tonemap.mode = .ACES
    env.ssao.enabled = true

    sun := r3d.CreateDirLight({-1, -1.5, -0.7}, rl.WHITE, 2.5)
    sun_shadow := r3d.LoadShadowMap(.DIR, 4096)
    defer r3d.UnloadShadowMap(sun_shadow)

    // --- Level: a ground, some boxes and a slope ---
    // Each element exists twice, a mesh to draw, and a shape to collide with
    // (a box, or the mesh data kept in CPU memory)

    grid := r3d.LoadAlbedoMap("./resources/images/placeholder.png", rl.WHITE)
    defer r3d.UnloadAlbedoMap(grid)

    ground := r3d.GenMeshPlane(100, 100, 1, 1)
    defer r3d.UnloadMesh(ground)
    ground_mat := r3d.GetDefaultMaterial()
    ground_mat.albedo = grid
    ground_mat.uvScale = {50, 50}
    ground_box := rl.BoundingBox{{-50, -1, -50}, {50, 0, 50}}

    boxes := [?]Box{
        {{{-6.0, 0.0, -7.0}, {6.0, 3.0, -6.4}}, {230, 120, 90, 255}},   // Back wall
        {{{ 4.0, 0.0,  0.0}, {7.0, 1.0,  3.0}}, {110, 170, 230, 255}},  // Low platform
        {{{ 7.0, 0.0,  3.5}, {9.0, 2.0,  5.5}}, {110, 170, 230, 255}},  // High platform
        {{{-4.5, 0.0, -0.5}, {-3.5, 4.0, 0.5}}, {240, 200, 90, 255}},   // Pillar
        {{{-7.0, 0.0,  2.0}, {-6.4, 1.6, 8.0}}, {230, 120, 90, 255}},   // Side wall
        {{{-1.0, 0.0, -4.0}, {1.0, 2.5, -3.4}}, {150, 210, 120, 255}},  // Wall to hide behind
    }

    // A generated cube of size 1, scaled to each box when drawn
    cube := r3d.GenMeshCube(1, 1, 1)
    defer r3d.UnloadMesh(cube)
    box_mat := r3d.GetDefaultMaterial()

    slope_data := r3d.GenMeshDataSlope(3, 2, 4, {0, 1, 1})
    defer r3d.UnloadMeshData(slope_data)
    slope := r3d.LoadMesh(.TRIANGLES, slope_data, nil)
    defer r3d.UnloadMesh(slope)
    slope_transform := rl.MatrixTranslate(5.5, 1.0, 7.0)

    // --- Character: a capsule, the shape used by most character controllers ---
    // 'start' and 'end' are the centers of its two half spheres

    capsule := r3d.Capsule{start = {0, 0.4, 3}, end = {0, 1.4, 3}, radius = 0.4}
    capsule_mesh := r3d.GenMeshCapsule(0.4, 1.0, 32, 32)
    defer r3d.UnloadMesh(capsule_mesh)
    velocity: rl.Vector3

    // Stencil: the solid pass marks the visible pixels of the character, the ghost pass is
    // drawn through walls (depth test always passes) but only where the mark is missing
    solid_mat := r3d.GetDefaultMaterial()
    solid_mat.albedo.color = {70, 140, 255, 255}
    solid_mat.orm.roughness = 0.3
    solid_mat.stencil.mode = .ALWAYS
    solid_mat.stencil.ref = 1
    solid_mat.stencil.opPass = .REPLACE

    ghost_mat := r3d.GetDefaultMaterial()
    ghost_mat.albedo.color = {120, 190, 255, 90}
    ghost_mat.unlit = true
    ghost_mat.transparencyMode = .BLEND
    ghost_mat.depth.mode = .ALWAYS
    ghost_mat.stencil.mode = .NOTEQUAL
    ghost_mat.stencil.ref = 1

    // --- Paint splats ---

    splat := r3d.DECAL_BASE
    splat.albedo = r3d.LoadAlbedoMap("./resources/images/decal.png", rl.WHITE)
    splat.normal = r3d.LoadNormalMap("./resources/images/decal_normal.png", 1.0)
    defer r3d.UnloadDecalMaps(splat)
    splat.normalThreshold = 60 // Not drawn on surfaces too tilted from the projection
    splat.fadeWidth = 15

    splat_transforms: [MAX_SPLATS]rl.Matrix
    splat_count := 0

    orbit := common.Orbit_Camera{distance = 8, yaw = 0, pitch = 25}

    for !rl.WindowShouldClose() {
        dt := rl.GetFrameTime()

        // --- Movement input, relative to the camera ---

        yaw := orbit.yaw * rl.DEG2RAD
        forward := rl.Vector3{-math.sin(yaw), 0, -math.cos(yaw)}
        right := rl.Vector3{math.cos(yaw), 0, -math.sin(yaw)}

        input := forward * (f32(int(rl.IsKeyDown(.W))) - f32(int(rl.IsKeyDown(.S)))) +
                 right * (f32(int(rl.IsKeyDown(.D))) - f32(int(rl.IsKeyDown(.A))))
        input = rl.Vector3Normalize(input)

        // --- Grounded: is there something right below the capsule? ---

        down := rl.Vector3{0, -1, 0}
        grounded := r3d.CheckCapsuleSupportBoundingBox(capsule, down, 0.05, ground_box, nil) ||
                    r3d.CheckCapsuleSupportMesh(capsule, down, 0.2, slope_data, slope_transform, nil)
        for box in boxes {
            grounded ||= r3d.CheckCapsuleSupportBoundingBox(capsule, down, 0.05, box.bounds, nil)
        }

        if grounded && velocity.y <= 0 do velocity.y = rl.IsKeyPressed(.SPACE) ? JUMP_SPEED : 0
        else do velocity.y += GRAVITY * dt

        // --- Move: the motion is cut where it would hit something, sliding along obstacles ---

        motion := input * (MOVE_SPEED * dt)
        motion.y = velocity.y * dt

        motion = r3d.SlideCapsuleBoundingBox(capsule, motion, ground_box, nil)
        motion = r3d.SlideCapsuleMesh(capsule, motion, slope_data, slope_transform, nil)
        for box in boxes {
            motion = r3d.SlideCapsuleBoundingBox(capsule, motion, box.bounds, nil)
        }

        capsule.start += motion
        capsule.end += motion

        center := (capsule.start + capsule.end) * 0.5
        orbit.target = center + {0, 0.8, 0}
        camera := common.orbit_camera_update(&orbit)

        // --- Paint: a ray cast from the mouse, the nearest hit receives a splat ---

        if rl.IsMouseButtonPressed(.RIGHT) {
            ray := rl.GetScreenToWorldRay(rl.GetMousePosition(), camera)

            hit := r3d.RaycastBoundingBox(ray, ground_box)
            other := r3d.RaycastMesh(ray, slope_data, slope_transform)
            if other.hit && (!hit.hit || other.distance < hit.distance) do hit = other
            for box in boxes {
                other = r3d.RaycastBoundingBox(ray, box.bounds)
                if other.hit && (!hit.hit || other.distance < hit.distance) do hit = other
            }

            if hit.hit {
                // A decal projects along its Y axis, it is turned to face the surface
                spin := rl.QuaternionFromAxisAngle({0, 1, 0}, f32(rl.GetRandomValue(0, 360)) * rl.DEG2RAD)
                align := rl.QuaternionFromVector3ToVector3({0, 1, 0}, hit.normal)
                rotation := rl.QuaternionToMatrix(align * spin)

                // Odin matrices apply right to left: scale, then rotate, then move
                splat_transforms[splat_count % MAX_SPLATS] =
                    rl.MatrixTranslate(hit.point.x, hit.point.y, hit.point.z) * rotation * rl.MatrixScale(1.2, 0.5, 1.2)
                splat_count += 1
            }
        }

        rl.BeginDrawing()

            r3d.Begin(camera)

                r3d.PushLightEx(sun, sun_shadow, true)

                r3d.DrawMesh(ground, ground_mat, {0, 0, 0}, 1)
                box_mat.albedo.color = {190, 190, 200, 255}
                r3d.DrawMeshPro(slope, box_mat, slope_transform)

                for box in boxes {
                    box_mat.albedo.color = box.color
                    size := box.bounds.max - box.bounds.min
                    middle := (box.bounds.min + box.bounds.max) * 0.5
                    r3d.DrawMeshEx(cube, box_mat, middle, 1, size)
                }

                for transform in splat_transforms[:min(splat_count, MAX_SPLATS)] {
                    r3d.DrawDecalPro(splat, transform)
                }

                r3d.DrawMesh(capsule_mesh, solid_mat, center, 1)
                r3d.DrawMesh(capsule_mesh, ghost_mat, center, 1)

            r3d.End()

            common.ui_hint("WASD to move, space to jump, right click to paint, drag to turn the camera")

        rl.EndDrawing()
    }
}
