/* forest.odin -- A quiet forest at night, with fireflies.
 *
 * A scene to watch, which also shows how to draw many objects efficiently:
 *   - Instancing: thousands of trees in a few draw calls
 *   - Clusters: trees grouped by area, an area out of view (or out of a shadow map) is skipped at once
 *   - Many small lights: the fireflies light their surroundings
 */
package forest

import "core:math"
import rl "vendor:raylib"
import r3d "../r3d"
import "common"

TERRAIN_SIZE    :: 120.0
TERRAIN_HEIGHT  :: 6.0

CHUNKS          :: 8                        // Chunks per side
CHUNK_SIZE      :: TERRAIN_SIZE / CHUNKS
TREES_PER_CHUNK :: 50
TREE_COUNT      :: CHUNKS * CHUNKS * TREES_PER_CHUNK

FIREFLIES       :: 400
FIREFLY_LIGHTS  :: 64

// Height of the terrain at a world position, read from the same image as the terrain mesh
terrain_height :: proc(heightmap: rl.Image, x, z: f32) -> f32 {
    u := clamp((x / TERRAIN_SIZE + 0.5) * f32(heightmap.width - 1), 0, f32(heightmap.width) - 1.001)
    v := clamp((z / TERRAIN_SIZE + 0.5) * f32(heightmap.height - 1), 0, f32(heightmap.height) - 1.001)
    x0, z0 := i32(u), i32(v)
    fx, fz := u - f32(x0), v - f32(z0)

    h00 := f32(rl.GetImageColor(heightmap, x0, z0).r)
    h10 := f32(rl.GetImageColor(heightmap, x0 + 1, z0).r)
    h01 := f32(rl.GetImageColor(heightmap, x0, z0 + 1).r)
    h11 := f32(rl.GetImageColor(heightmap, x0 + 1, z0 + 1).r)
    h := math.lerp(math.lerp(h00, h10, fx), math.lerp(h01, h11, fx), fz)

    return h / 255 * TERRAIN_HEIGHT
}

random_float :: proc(min, max: f32) -> f32 {
    return min + (max - min) * f32(rl.GetRandomValue(0, 10000)) / 10000
}

main :: proc() {
    rl.InitWindow(1280, 720, "[r3d] - Forest")
    defer rl.CloseWindow()
    rl.SetTargetFPS(60)

    r3d.Init()
    defer r3d.Close()
    env := r3d.GetEnvironment(nil)
    r3d.SetAntiAliasingMode(nil, .SMAA)

    // --- Night atmosphere ---

    sky_params := r3d.PROCEDURAL_SKY_BASE
    sky_params.skyTopColor = {4, 8, 22, 255}
    sky_params.skyHorizonColor = {22, 34, 60, 255}
    sky_params.groundHorizonColor = sky_params.skyHorizonColor
    sky_params.groundBottomColor = {5, 6, 10, 255}
    sky_params.sunDirection = {-0.3, -0.45, -0.5}
    sky_params.sunColor = {200, 215, 255, 255}
    sky_params.sunSize = 1 * rl.DEG2RAD
    sky_params.sunEnergy = 4

    sky := r3d.GenProceduralSky(512, sky_params)
    defer r3d.UnloadCubemap(sky)
    ambient := r3d.GenAmbientMap(sky, {.ILLUMINATION, .REFLECTION})
    defer r3d.UnloadAmbientMap(ambient)
    env.background.sky = sky
    env.ambient._map = ambient
    env.ambient.energy = 0.25

    env.tonemap.mode = .ACES
    env.bloom.mode = .MIX
    env.bloom.intensity = 0.2
    env.ssao.enabled = true

    env.volumetricFog.enabled = true
    env.volumetricFog.scatteringDensity = 0.006
    env.volumetricFog.absorptionDensity = 0.0015
    env.volumetricFog.scatteringColor = {150, 170, 220, 255}
    env.volumetricFog.stepSize = 0.35 // Finer than the default, the firefly halos are small

    // The moon, the only light with shadows
    // A strong light over a dark ambient gives the contrast of a moonlit night
    moon := r3d.CreateDirLight(sky_params.sunDirection, {170, 190, 255, 255}, 2.5)
    moon.fogEnergy = 3
    moon_shadow := r3d.LoadShadowMap(.DIR, 4096)
    defer r3d.UnloadShadowMap(moon_shadow)
    moon_shadow.softness = 0.015

    // --- Terrain built from a noise image used as a height map ---

    heightmap := rl.GenImagePerlinNoise(128, 128, 0, 0, 3)
    defer rl.UnloadImage(heightmap)
    terrain := r3d.GenMeshHeightmap(heightmap, {TERRAIN_SIZE, TERRAIN_HEIGHT, TERRAIN_SIZE})
    defer r3d.UnloadMesh(terrain)
    terrain_mat := r3d.GetDefaultMaterial()
    terrain_mat.albedo.color = {55, 70, 40, 255}
    terrain_mat.orm.roughness = 0.85

    // --- Trees: a trunk and a low-poly cone, drawn with instancing ---
    // Generated meshes are centered, the cones get their own instance positions, above the trunks

    trunk := r3d.GenMeshCylinder(0.15, 2, 6)
    defer r3d.UnloadMesh(trunk)
    leaves := r3d.GenMeshCylinderEx(1.3, 0, 4, 7, 1, true, false)
    defer r3d.UnloadMesh(leaves)

    trunk_mat := r3d.GetDefaultMaterial()
    trunk_mat.albedo.color = {70, 50, 35, 255}

    leaves_mat := r3d.GetDefaultMaterial()
    leaves_mat.orm.roughness = 0.9

    tree_flags := r3d.InstanceFlags{.POSITION, .ROTATION, .SCALE, .COLOR}
    trunks := r3d.LoadInstanceBuffer(TREE_COUNT, tree_flags)
    defer r3d.UnloadInstanceBuffer(trunks)
    leafs := r3d.LoadInstanceBuffer(TREE_COUNT, tree_flags)
    defer r3d.UnloadInstanceBuffer(leafs)

    trunk_pos := cast([^]rl.Vector3)r3d.MapInstances(trunks, {.POSITION}, false)
    trunk_rot := cast([^]rl.Quaternion)r3d.MapInstances(trunks, {.ROTATION}, false)
    trunk_scale := cast([^]rl.Vector3)r3d.MapInstances(trunks, {.SCALE}, false)
    trunk_color := cast([^]rl.Color)r3d.MapInstances(trunks, {.COLOR}, false)
    leaf_pos := cast([^]rl.Vector3)r3d.MapInstances(leafs, {.POSITION}, false)
    leaf_rot := cast([^]rl.Quaternion)r3d.MapInstances(leafs, {.ROTATION}, false)
    leaf_scale := cast([^]rl.Vector3)r3d.MapInstances(leafs, {.SCALE}, false)
    leaf_color := cast([^]rl.Color)r3d.MapInstances(leafs, {.COLOR}, false)

    // Trees are stored chunk by chunk, each chunk is a contiguous range of the buffers
    for c in 0 ..< CHUNKS * CHUNKS {
        x0 := -TERRAIN_SIZE / 2 + f32(c % CHUNKS) * CHUNK_SIZE
        z0 := -TERRAIN_SIZE / 2 + f32(c / CHUNKS) * CHUNK_SIZE

        for t in 0 ..< TREES_PER_CHUNK {
            i := c * TREES_PER_CHUNK + t
            x := x0 + random_float(0, CHUNK_SIZE)
            z := z0 + random_float(0, CHUNK_SIZE)
            y := terrain_height(heightmap, x, z)
            s := random_float(0.7, 1.4)

            // Keep a clearing in the middle
            if x * x + z * z < 144 do s = 0

            trunk_pos[i] = {x, y + 1 * s, z}
            leaf_pos[i] = {x, y + 3.5 * s, z}
            trunk_rot[i] = rl.QuaternionFromAxisAngle({0, 1, 0}, random_float(0, 2 * math.PI))
            leaf_rot[i] = trunk_rot[i]
            trunk_scale[i] = {s, s, s}
            leaf_scale[i] = trunk_scale[i]
            trunk_color[i] = rl.WHITE
            leaf_color[i] = rl.ColorFromHSV(random_float(95, 140), random_float(0.4, 0.7), random_float(0.25, 0.45))
        }
    }

    r3d.UnmapInstances(trunks, tree_flags)
    r3d.UnmapInstances(leafs, tree_flags)

    // --- Fireflies: glowing billboards, some of them carrying a real light ---
    // Billboards always face the camera. Additive blending adds their color to
    // what is behind them, good for glowing things

    glow := rl.GenImageGradientRadial(32, 32, 0, rl.WHITE, rl.BLANK)
    glow_texture := rl.LoadTextureFromImage(glow)
    defer rl.UnloadTexture(glow_texture)
    rl.UnloadImage(glow)

    firefly_quad := r3d.GenMeshQuad(0.06, 0.06, 1, 1, {0, 0, 1})
    defer r3d.UnloadMesh(firefly_quad)
    firefly_mat := r3d.GetDefaultMaterial()
    firefly_mat.unlit = true
    firefly_mat.billboardMode = .FRONT
    firefly_mat.transparencyMode = .BLEND
    firefly_mat.blendMode = .ADDITIVE
    firefly_mat.albedo.texture = glow_texture
    firefly_mat.albedo.color = {220, 255, 120, 255}

    fireflies := r3d.LoadInstanceBuffer(FIREFLIES, {.POSITION})
    defer r3d.UnloadInstanceBuffer(fireflies)
    firefly_home: [FIREFLIES]rl.Vector3
    for &home in firefly_home {
        angle, radius := random_float(0, 2 * math.PI), random_float(1, 22)
        x, z := radius * math.cos(angle), radius * math.sin(angle)
        home = {x, terrain_height(heightmap, x, z) + random_float(0.4, 2.5), z}
    }

    firefly_lights: [FIREFLY_LIGHTS]r3d.Light
    for &light in firefly_lights {
        light = r3d.CreateOmniLight({0, 0, 0}, 4, {200, 255, 110, 255}, 0.7)
    }

    ground_height := terrain_height(heightmap, 0, 0)
    orbit := common.Orbit_Camera{target = {0, ground_height + 2, 0}, distance = 9, yaw = 30, pitch = 6, auto_speed = 2}

    for !rl.WindowShouldClose() {
        camera := common.orbit_camera_update(&orbit)
        time := f32(rl.GetTime())

        // Fireflies wander around their home
        positions := cast([^]rl.Vector3)r3d.MapInstances(fireflies, {.POSITION}, true)
        for i in 0 ..< FIREFLIES {
            t := time * 0.4 + f32(i) * 1.7
            positions[i] = firefly_home[i] + {math.sin(t * 1.1) * 1.5, math.sin(t * 1.7) * 0.4, math.cos(t * 0.9) * 1.5}
            if i < FIREFLY_LIGHTS do firefly_lights[i].position = positions[i]
        }
        r3d.UnmapInstances(fireflies, {.POSITION})

        rl.BeginDrawing()

            r3d.Begin(camera)

                r3d.PushLightEx(moon, moon_shadow, true)
                for light in firefly_lights do r3d.PushLight(light)

                r3d.DrawMesh(terrain, terrain_mat, {0, 0, 0}, 1)

                // Clusters can be nested, so 2x2 chunks form a group, a group out of view
                // skips its four chunks with a single test
                for gz := 0; gz < CHUNKS; gz += 2 {
                    for gx := 0; gx < CHUNKS; gx += 2 {
                        group_min := rl.Vector3{-TERRAIN_SIZE / 2 + f32(gx) * CHUNK_SIZE, 0, -TERRAIN_SIZE / 2 + f32(gz) * CHUNK_SIZE}
                        r3d.BeginCluster({group_min, group_min + {2 * CHUNK_SIZE, TERRAIN_HEIGHT + 8, 2 * CHUNK_SIZE}})

                        for c in 0 ..< 4 {
                            cx, cz := gx + c % 2, gz + c / 2
                            chunk_min := rl.Vector3{-TERRAIN_SIZE / 2 + f32(cx) * CHUNK_SIZE, 0, -TERRAIN_SIZE / 2 + f32(cz) * CHUNK_SIZE}
                            r3d.BeginCluster({chunk_min, chunk_min + {CHUNK_SIZE, TERRAIN_HEIGHT + 8, CHUNK_SIZE}})

                                first := i32((cz * CHUNKS + cx) * TREES_PER_CHUNK)
                                r3d.DrawMeshInstancedEx(trunk, trunk_mat, trunks, first, TREES_PER_CHUNK)
                                r3d.DrawMeshInstancedEx(leaves, leaves_mat, leafs, first, TREES_PER_CHUNK)

                            r3d.EndCluster()
                        }

                        r3d.EndCluster()
                    }
                }

                r3d.DrawMeshInstanced(firefly_quad, firefly_mat, fireflies, FIREFLIES)

            r3d.End()

            common.ui_hint("Drag with the left mouse button to look around, scroll to zoom")

        rl.EndDrawing()
    }
}
