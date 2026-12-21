/* r3d_draw.odin -- R3D Draw Module.
 *
 * Copyright (c) 2025-2026 Le Juez Victor
 *
 * This software is provided 'as-is', without any express or implied warranty.
 * For conditions of distribution and use, see accompanying LICENSE file.
 */
package r3d

import rl "vendor:raylib"

when ODIN_OS == .Windows {
    foreign import lib {
        "windows/r3d.lib",
    }
} else when ODIN_OS == .Linux {
    foreign import lib {
        "linux/libr3d.a",
    }
} else when ODIN_OS == .Darwin {
    foreign import lib {
        "macos/libr3d.a",
    }
}

@(default_calling_convention="c", link_prefix="R3D_")
foreign lib {
    /**
     * @brief Begins a rendering session using the given raylib camera.
     *
     * Rendering output is directed to the default framebuffer.
     *
     * The given rl.Camera3D is converted internally to an R3D_Camera. Since raylib
     * cameras do not store near/far clipping planes, the converted camera uses the
     * current rlgl culling distances for those values.
     *
     * @param camera Camera used to render the scene.
     */
    Begin :: proc(camera: rl.Camera3D) ---

    /**
     * @brief Begins a rendering session using an R3D camera.
     *
     * Rendering output is directed to the default framebuffer.
     *
     * This entry point provides access to R3D-specific camera features such as
     * layer masks, custom near/far clipping planes and quaternion-based orientation.
     *
     * @param camera Camera used to render the scene.
     */
    BeginEx :: proc(camera: Camera) ---

    /**
     * @brief Begins a rendering session with full control over the output.
     *
     * The camera is used as-is, including its near/far clipping planes and layer mask.
     *
     * The scene is rendered into the given viewport, at a render size derived from
     * the output rectangle and the viewport settings, then presented into
     * `outputRect` of `target` during R3D_End().
     *
     * @param viewport Viewport to render with, nil for the default one.
     * @param camera Camera used to render the scene.
     * @param target Render target, zero-initialized for the default framebuffer.
     * @param outputRect Area of the target to present into (top-left origin),
     *                   zero width or height for the whole target.
     */
    BeginPro :: proc(viewport: ^Viewport, camera: Camera, target: rl.RenderTexture, outputRect: rl.Rectangle) ---

    /**
     * @brief Ends the current rendering session.
     *
     * This function is the one that actually performs the full
     * rendering of the described scene. It carries out culling,
     * sorting, shadow rendering, scene rendering, and screen /
     * post-processing effects.
     */
    End :: proc() ---

    /**
     * @brief Begins the capture of probes outside of a frame, to bake static ones in advance.
     *
     * Submit the lights and draw calls to capture between R3D_BeginProbes() and R3D_EndProbes(),
     * then push the probes with ProbeUpdate.NONE to use them in a frame.
     *
     * @note Directional shadows are rendered around each probe, within the range of the light.
     *
     * @param env Environment to capture (background, ambient and fog), nil for the default viewport's one.
     * @param probes Probes to capture, they also light each other.
     * @param count Number of probes.
     */
    BeginProbes :: proc(env: ^Environment, probes: [^]Probe, count: i32) ---

    /**
     * @brief Captures the probes given to R3D_BeginProbes().
     */
    EndProbes :: proc() ---

    /**
     * @brief Begins a cluster of draw calls.
     *
     * All draw calls submitted until the matching R3D_EndCluster() are first
     * tested against the cluster AABB. If the cluster fails the scene/shadow
     * frustum test, none of the contained objects are tested or drawn.
     *
     * Clusters can be nested: a cluster is only tested when its parent is
     * visible, so a hierarchy culls large parts of a scene in a few tests.
     * Instanced draws have no bounds of their own, a cluster is the way to cull them.
     *
     * @param aabb World space bounds of the cluster, a zero AABB is never culled.
     */
    BeginCluster :: proc(aabb: rl.BoundingBox) ---

    /**
     * @brief Ends the current cluster.
     *
     * The following draw calls belong to the parent cluster, if any.
     */
    EndCluster :: proc() ---

    /**
     * @brief Queues a light to be rendered for the current frame, without shadows.
     *
     * The light is submitted for rendering during R3D_End(), and must be pushed
     * again on every frame between R3D_Begin() and R3D_End() to remain visible.
     *
     * @param light The light data to submit (see R3D_Light).
     */
    PushLight :: proc(light: Light) ---

    /**
     * @brief Queues a light to be rendered for the current frame, with an associated shadow map.
     *
     * The light is submitted for rendering during R3D_End(), and must be pushed
     * again on every frame between R3D_Begin() and R3D_End() to remain visible.
     *
     * The shadow map is rendered again when updateShadow is true, and the first time it is pushed,
     * so static lights can always pass false. If the light is out of view, the update waits
     * until it is visible again (except for directional lights), so there is no need to check it.
     *
     * @param light The light data to submit (see R3D_Light).
     * @param map The shadow map to associate with this light for this frame.
     * @param updateShadow Whether the shadow map should be re-rendered this frame.
     *                     If false, the previously rendered content is reused instead.
     */
    PushLightEx :: proc(light: Light, _map: ShadowMap, updateShadow: bool) ---

    /**
     * @brief Queues a probe to light the current frame.
     *
     * Must be pushed again on every frame between R3D_Begin() and R3D_End() to remain active.
     *
     * The requested update is done even if the probe is off-screen. The other probes pushed in
     * the frame light the capture, as long as they have already been captured themselves.
     *
     * Static probes can also be captured in advance, see R3D_BeginProbes().
     *
     * @param probe The probe data to submit (see R3D_Probe).
     * @param update How its capture is updated. With ProbeUpdate.NONE a static probe is
     *               captured once, when it is pushed for the first time.
     */
    PushProbe :: proc(probe: Probe, update: ProbeUpdate) ---

    /**
     * @brief Identifies the object of the next draw command, for its motion.
     *
     * When the velocity is rendered (TAA or SetVelocityEnabled()), the motion of an object is found by comparing its transform
     * with the one drawn with the same key on the previous frame. Without a key, the transform is
     * assumed unchanged, which suits static objects. Skinning and instance buffers move by themselves.
     *
     * The key applies to the next Draw* call only, 0 means no key.
     * A key must be unique among the draws of a frame, the address of the object is a natural choice.
     * Ignored when the velocity is not rendered.
     *
     * @param key Identifier of the object, stable from frame to frame.
     */
    SetMotionKey :: proc(key: u64) ---

    /**
     * @brief Queues a mesh draw command with position and uniform scale.
     *
     * The command is executed during R3D_End().
     */
    DrawMesh :: proc(mesh: Mesh, material: Material, position: rl.Vector3, scale: f32) ---

    /**
     * @brief Queues a mesh draw command with position, rotation and non-uniform scale.
     *
     * The command is executed during R3D_End().
     */
    DrawMeshEx :: proc(mesh: Mesh, material: Material, position: rl.Vector3, rotation: rl.Quaternion, scale: rl.Vector3) ---

    /**
     * @brief Queues a mesh draw command using a full transform matrix.
     *
     * The command is executed during R3D_End().
     */
    DrawMeshPro :: proc(mesh: Mesh, material: Material, transform: rl.Matrix) ---

    /**
     * @brief Queues an instanced mesh draw command.
     *
     * Draws multiple instances using the provided instance buffer.
     * Does nothing if the number of instances is <= 0.
     *
     * The command is executed during R3D_End().
     */
    DrawMeshInstanced :: proc(mesh: Mesh, material: Material, instances: InstanceBuffer, count: i32) ---

    /**
     * @brief Queues an instanced mesh draw command with an instance range.
     *
     * Draws 'count' instances starting at 'offset' in the instance buffer.
     * Both 'offset' and 'count' are clamped to stay within [0, instances.capacity]:
     *   - offset is clamped to [0, capacity]
     *   - count is clamped to [0, capacity - offset]
     * Does nothing if the resulting count is <= 0.
     *
     * The command is executed during R3D_End().
     */
    DrawMeshInstancedEx :: proc(mesh: Mesh, material: Material, instances: InstanceBuffer, offset: i32, count: i32) ---

    /**
     * @brief Queues an instanced mesh draw command with an instance range and an additional transform.
     *
     * Draws 'count' instances starting at 'offset' in the instance buffer.
     * Both 'offset' and 'count' are clamped to stay within [0, instances.capacity]:
     *   - offset is clamped to [0, capacity]
     *   - count is clamped to [0, capacity - offset]
     * Does nothing if the resulting count is <= 0.
     * The transform is applied to all instances.
     *
     * The command is executed during R3D_End().
     */
    DrawMeshInstancedPro :: proc(mesh: Mesh, material: Material, instances: InstanceBuffer, offset: i32, count: i32, transform: rl.Matrix) ---

    /**
     * @brief Queues a model draw command with position and uniform scale.
     *
     * The command is executed during R3D_End().
     */
    DrawModel :: proc(model: Model, position: rl.Vector3, scale: f32) ---

    /**
     * @brief Queues a model draw command with position, rotation and non-uniform scale.
     *
     * The command is executed during R3D_End().
     */
    DrawModelEx :: proc(model: Model, position: rl.Vector3, rotation: rl.Quaternion, scale: rl.Vector3) ---

    /**
     * @brief Queues a model draw command using a full transform matrix.
     *
     * The command is executed during R3D_End().
     */
    DrawModelPro :: proc(model: Model, transform: rl.Matrix) ---

    /**
     * @brief Queues an instanced model draw command.
     *
     * Draws multiple instances using the provided instance buffer.
     * Does nothing if the number of instances is <= 0.
     *
     * The command is executed during R3D_End().
     */
    DrawModelInstanced :: proc(model: Model, instances: InstanceBuffer, count: i32) ---

    /**
     * @brief Queues an instanced model draw command with an instance range.
     *
     * Draws 'count' instances starting at 'offset' in the instance buffer.
     * Both 'offset' and 'count' are clamped to stay within [0, instances.capacity]:
     *   - offset is clamped to [0, capacity]
     *   - count is clamped to [0, capacity - offset]
     * Does nothing if the resulting count is <= 0.
     *
     * The command is executed during R3D_End().
     */
    DrawModelInstancedEx :: proc(model: Model, instances: InstanceBuffer, offset: i32, count: i32) ---

    /**
     * @brief Queues an instanced model draw command with an instance range and an additional transform.
     *
     * Draws 'count' instances starting at 'offset' in the instance buffer.
     * Both 'offset' and 'count' are clamped to stay within [0, instances.capacity]:
     *   - offset is clamped to [0, capacity]
     *   - count is clamped to [0, capacity - offset]
     * Does nothing if the resulting count is <= 0.
     * The transform is applied to all instances.
     *
     * The command is executed during R3D_End().
     */
    DrawModelInstancedPro :: proc(model: Model, instances: InstanceBuffer, offset: i32, count: i32, transform: rl.Matrix) ---

    /**
     * @brief Queues an animated model draw command.
     *
     * Uses the provided animation player to compute the pose.
     *
     * The command is executed during R3D_End().
     */
    DrawAnimatedModel :: proc(model: Model, player: AnimationPlayer, position: rl.Vector3, scale: f32) ---

    /**
     * @brief Queues an animated model draw command with position, rotation and non-uniform scale.
     *
     * Uses the provided animation player to compute the pose.
     *
     * The command is executed during R3D_End().
     */
    DrawAnimatedModelEx :: proc(model: Model, player: AnimationPlayer, position: rl.Vector3, rotation: rl.Quaternion, scale: rl.Vector3) ---

    /**
     * @brief Queues an animated model draw command using a full transform matrix.
     *
     * The command is executed during R3D_End().
     */
    DrawAnimatedModelPro :: proc(model: Model, player: AnimationPlayer, transform: rl.Matrix) ---

    /**
     * @brief Queues an instanced animated model draw command.
     *
     * Draws multiple animated instances using the provided instance buffer.
     * Does nothing if the number of instances is <= 0.
     *
     * The command is executed during R3D_End().
     */
    DrawAnimatedModelInstanced :: proc(model: Model, player: AnimationPlayer, instances: InstanceBuffer, count: i32) ---

    /**
     * @brief Queues an instanced animated model draw command with an instance range.
     *
     * Draws 'count' animated instances starting at 'offset' in the instance buffer.
     * Both 'offset' and 'count' are clamped to stay within [0, instances.capacity]:
     *   - offset is clamped to [0, capacity]
     *   - count is clamped to [0, capacity - offset]
     * Does nothing if the resulting count is <= 0.
     *
     * The command is executed during R3D_End().
     */
    DrawAnimatedModelInstancedEx :: proc(model: Model, player: AnimationPlayer, instances: InstanceBuffer, offset: i32, count: i32) ---

    /**
     * @brief Queues an instanced animated model draw command with an instance range and an additional transform.
     *
     * Draws 'count' animated instances starting at 'offset' in the instance buffer.
     * Both 'offset' and 'count' are clamped to stay within [0, instances.capacity]:
     *   - offset is clamped to [0, capacity]
     *   - count is clamped to [0, capacity - offset]
     * Does nothing if the resulting count is <= 0.
     * The transform is applied to all instances.
     *
     * The command is executed during R3D_End().
     */
    DrawAnimatedModelInstancedPro :: proc(model: Model, player: AnimationPlayer, instances: InstanceBuffer, offset: i32, count: i32, transform: rl.Matrix) ---

    /**
     * @brief Queues a decal draw command with position and uniform scale.
     *
     * The command is executed during R3D_End().
     */
    DrawDecal :: proc(decal: Decal, position: rl.Vector3, scale: f32) ---

    /**
     * @brief Queues a decal draw command with position, rotation and non-uniform scale.
     *
     * The command is executed during R3D_End().
     */
    DrawDecalEx :: proc(decal: Decal, position: rl.Vector3, rotation: rl.Quaternion, scale: rl.Vector3) ---

    /**
     * @brief Queues a decal draw command using a full transform matrix.
     *
     * The command is executed during R3D_End().
     */
    DrawDecalPro :: proc(decal: Decal, transform: rl.Matrix) ---

    /**
     * @brief Queues an instanced decal draw command.
     *
     * Draws multiple instances using the provided instance buffer.
     * Does nothing if the number of instances is <= 0.
     *
     * The command is executed during R3D_End().
     */
    DrawDecalInstanced :: proc(decal: Decal, instances: InstanceBuffer, count: i32) ---

    /**
     * @brief Queues an instanced decal draw command with an instance range.
     *
     * Draws 'count' instances starting at 'offset' in the instance buffer.
     * Both 'offset' and 'count' are clamped to stay within [0, instances.capacity]:
     *   - offset is clamped to [0, capacity]
     *   - count is clamped to [0, capacity - offset]
     * Does nothing if the resulting count is <= 0.
     *
     * The command is executed during R3D_End().
     */
    DrawDecalInstancedEx :: proc(decal: Decal, instances: InstanceBuffer, offset: i32, count: i32) ---

    /**
     * @brief Queues an instanced decal draw command with an instance range and an additional transform.
     *
     * Draws 'count' instances starting at 'offset' in the instance buffer.
     * Both 'offset' and 'count' are clamped to stay within [0, instances.capacity]:
     *   - offset is clamped to [0, capacity]
     *   - count is clamped to [0, capacity - offset]
     * Does nothing if the resulting count is <= 0.
     * The transform is applied to all instances.
     *
     * The command is executed during R3D_End().
     */
    DrawDecalInstancedPro :: proc(decal: Decal, instances: InstanceBuffer, offset: i32, count: i32, transform: rl.Matrix) ---
}

