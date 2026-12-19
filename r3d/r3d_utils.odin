/* r3d_utils.odin -- R3D Utility Module.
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
     * @brief Retrieves a default white texture.
     *
     * This texture is fully white (1,1,1,1), useful for default material properties.
     *
     * @return A white texture.
     */
    GetTextureWhite :: proc() -> rl.Texture2D ---

    /**
     * @brief Retrieves a default black texture.
     *
     * This texture is fully black (0,0,0,1), useful for masking or default values.
     *
     * @return A black texture.
     */
    GetTextureBlack :: proc() -> rl.Texture2D ---

    /**
     * @brief Retrieves a default normal map texture.
     *
     * This texture represents a neutral normal map (0.5, 0.5, 1.0), which applies no normal variation.
     *
     * @return A neutral normal texture.
     */
    GetTextureNormal :: proc() -> rl.Texture2D ---

    /**
     * @brief Retrieves the buffer containing the scene's albedo.
     *
     * This texture is an RGB10_A2 texture containing the linear albedo
     * of the opaque surfaces, the alpha channel is unused.
     *
     * @note Only opaque surfaces and decals write it, it is zero on the background.
     * @note The texture has the size of the viewport capacity, only the part
     *       matching the last render size is valid.
     * @note The format field is set to R8G8B8A8, raylib has no RGB10_A2 format.
     *
     * @param viewport Viewport to get the buffer from, nil for the default one.
     * @return The albedo buffer texture.
     */
    GetBufferAlbedo :: proc(viewport: ^Viewport) -> rl.Texture2D ---

    /**
     * @brief Retrieves the buffer containing the scene's normal data.
     *
     * This texture stores octahedral-compressed world space normals
     * using two 16-bit per-channel RG components.
     *
     * @note You can find the decoding functions in 'shaders/include/lib/math.glsl'.
     * @note Only opaque surfaces and decals write it, it is zero on the background.
     * @note The texture has the size of the viewport capacity, only the part
     *       matching the last render size is valid.
     *
     * @param viewport Viewport to get the buffer from, nil for the default one.
     * @return The normal buffer texture.
     */
    GetBufferNormal :: proc(viewport: ^Viewport) -> rl.Texture2D ---

    /**
     * @brief Retrieves the buffer containing the scene's material properties.
     *
     * This texture is an RGBA8 texture containing the occlusion (R),
     * the roughness (G), the metalness (B) and the specular (A)
     * of the opaque surfaces.
     *
     * @note Only opaque surfaces and decals write it, it is zero on the background.
     * @note The texture has the size of the viewport capacity, only the part
     *       matching the last render size is valid.
     *
     * @param viewport Viewport to get the buffer from, nil for the default one.
     * @return The ORM buffer texture.
     */
    GetBufferORM :: proc(viewport: ^Viewport) -> rl.Texture2D ---

    /**
     * @brief Retrieves the final depth buffer.
     *
     * This texture is an R16F texture containing the linear depth,
     * the distance from the camera along the view axis, between
     * the near and far clipping planes.
     *
     * The texture is intended for post-processing effects outside of R3D
     * that require access to linear depth information.
     *
     * @note The texture has the size of the viewport capacity, only the part
     *       matching the last render size is valid.
     *
     * @param viewport Viewport to get the buffer from, nil for the default one.
     * @return The final depth buffer texture (R16F, linear depth).
     */
    GetBufferDepth :: proc(viewport: ^Viewport) -> rl.Texture2D ---

    /**
     * @brief Retrieves the buffer containing the motion of each pixel since the previous frame.
     *
     * This texture is an RG16F texture containing the motion in screen UV,
     * the position of a pixel on the previous frame is its UV minus its velocity.
     * It is rendered with TAA, or when enabled with SetVelocityEnabled().
     *
     * @note Only opaque surfaces write it, the other pixels hold 65504 and only move
     *       with the camera, their motion can be found from their depth and the camera matrices.
     * @note The texture has the size of the viewport capacity, only the part
     *       matching the last render size is valid.
     * @note The format field is set to R32, raylib has no RG16F format.
     *
     * @param viewport Viewport to get the buffer from, nil for the default one.
     * @return The velocity buffer texture, with an id of 0 if the last render did not produce it.
     */
    GetBufferVelocity :: proc(viewport: ^Viewport) -> rl.Texture2D ---

    /**
     * @brief Retrieves the view matrix.
     *
     * This matrix represents the camera's transformation from world space to view space.
     * It is updated at the last call to 'R3D_Begin'.
     *
     * @return The current view matrix.
     */
    GetMatrixView :: proc() -> rl.Matrix ---

    /**
     * @brief Retrieves the inverse view matrix.
     *
     * This matrix transforms coordinates from view space back to world space.
     * It is updated at the last call to 'R3D_Begin'.
     *
     * @return The current inverse view matrix.
     */
    GetMatrixInvView :: proc() -> rl.Matrix ---

    /**
     * @brief Retrieves the projection matrix.
     *
     * This matrix defines the transformation from view space to clip space.
     * It is updated at the last call to 'R3D_Begin'.
     *
     * @return The current projection matrix.
     */
    GetMatrixProjection :: proc() -> rl.Matrix ---

    /**
     * @brief Retrieves the inverse projection matrix.
     *
     * This matrix transforms coordinates from clip space back to view space.
     * It is updated at the last call to 'R3D_Begin'.
     *
     * @return The current inverse projection matrix.
     */
    GetMatrixInvProjection :: proc() -> rl.Matrix ---

    /**
     * @brief Retrieves the view-projection matrix.
     *
     * This matrix represents the transformation from world space to clip space.
     * It is updated at the last call to 'R3D_Begin'.
     *
     * @return The current view-projection matrix.
     */
    GetMatrixViewProjection :: proc() -> rl.Matrix ---
}

