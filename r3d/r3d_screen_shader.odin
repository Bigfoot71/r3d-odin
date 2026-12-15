/* r3d_screen_shader.odin -- R3D Screen Shader Module.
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

// ========================================
// OPAQUE TYPES
// ========================================
ScreenShader :: struct {}
ScreenBuffer :: struct {}

/**
 * @brief Screen shader execution stage.
 *
 * Screen shaders are custom fullscreen post-processing passes inserted at
 * specific points of the frame.
 *
 * The OPAQUE stage runs after the opaque surfaces and the background, before
 * fog and forward rendering (unlit opaque and blended surfaces). There the
 * image matches the geometry buffers.
 *
 * The SCENE stage runs before built-in post-processing and receives
 * scene-referred HDR linear color. It is an advanced stage: effects
 * may affect bloom, auto exposure, and all later passes.
 *
 * The POST stage runs after built-in HDR post-processing, but before output
 * conversion. It still receives scene-referred HDR linear color.
 *
 * The OUTPUT stage runs after tonemapping/output conversion, but before
 * anti-aliasing. It receives display-referred LDR color and is suitable for
 * most artistic image effects.
 *
 * The FINAL stage runs after anti-aliasing and the scaling to the output size,
 * at the output resolution. It receives the final display-referred image and
 * is suitable for overlays, grain, scanlines, sharpening, fades, and debug visualization.
 */
ScreenShaderStage :: enum u32 {
    OPAQUE = 0, ///< After opaque surfaces and background, before fog and forward rendering.
    SCENE  = 1, ///< Before built-in post-processing; advanced HDR scene stage.
    POST   = 2, ///< After built-in HDR post-processing, before output conversion.
    OUTPUT = 3, ///< After output conversion, before anti-aliasing.
    FINAL  = 4, ///< After anti-aliasing and scaling, at the output resolution.
    COUNT  = 5, ///< Number of screen shader stages.
}

/**
 * @brief Resolution of a screen buffer, relative to the render size of the viewport.
 */
ScreenBufferScale :: enum u32 {
    FULL    = 0, ///< Render resolution.
    HALF    = 1, ///< Half of the render resolution.
    QUARTER = 2, ///< Quarter of the render resolution.
    EIGHTH  = 3, ///< Eighth of the render resolution.
}

/**
 * @brief Pixel format of a screen buffer.
 */
ScreenBufferFormat :: enum u32 {
    RGBA16F    = 0, ///< HDR color with alpha.
    RGBA8      = 1, ///< LDR color with alpha.
    R11G11B10F = 2, ///< Compact HDR color, alpha reads as 1.
    R16F       = 3, ///< Single channel, e.g. a mask or a distance.
    RG16F      = 4, ///< Two channels, e.g. a vector.
    R8         = 5, ///< Single channel in [0, 1], low precision.
}

/**
 * @brief Options of a screen buffer.
 */
ScreenBufferFlag :: enum u32 {
    MIPMAPS = 0, ///< Mipmaps generated after each write, readable with SampleBufferLod().
    NEAREST = 1, ///< Nearest filtering instead of linear, the nearest level too with mipmaps.
}

ScreenBufferFlags :: bit_set[ScreenBufferFlag; u32]

@(default_calling_convention="c", link_prefix="R3D_")
foreign lib {
    /**
     * @brief Loads a screen shader from a file.
     *
     * The shader must define a single entry point:
     * `void fragment()`. Any other entry point, such as `vertex()`,
     * or any varyings will be ignored.
     *
     * @param filePath Path to the shader source file.
     * @return Pointer to the loaded screen shader, or NULL on failure.
     */
    LoadScreenShader :: proc(filePath: cstring) -> ^ScreenShader ---

    /**
     * @brief Loads a screen shader from a source code string in memory.
     *
     * The shader must define a single entry point:
     * `void fragment()`. Any other entry point, such as `vertex()`,
     * or any varyings will be ignored.
     *
     * @param code Null-terminated shader source code.
     * @return Pointer to the loaded screen shader, or NULL on failure.
     */
    LoadScreenShaderFromMemory :: proc(code: cstring) -> ^ScreenShader ---

    /**
     * @brief Creates an alias of an existing screen shader.
     *
     * The alias shares the same compiled program as the original but holds its own
     * independent uniform and sampler state. Typical use cases include pre-configuring
     * aliases for distinct effects (e.g. different convolution kernels), or running
     * the same shader multiple times in a post-process chain with different parameters
     * at each pass.
     *
     * Uniform and sampler state is copied from the original at the moment this
     * function is called, not from the shader source defaults. Any values set
     * on the original after compilation but before this call will be reflected
     * in the alias; values set afterward will not.
     *
     * @note The alias does not own the program. Always unload all aliases before
     *       unloading the original, or the alias program references become dangling.
     *
     * @param shader The original screen shader to alias.
     * @return Pointer to the alias, or NULL on failure.
     */
    LoadScreenShaderAlias :: proc(shader: ^ScreenShader) -> ^ScreenShader ---

    /**
     * @brief Unloads and destroys a screen shader.
     *
     * The shader is removed from the chains of all viewports.
     *
     * If the shader owns its program shaders (i.e. it was created with @ref R3D_LoadScreenShader
     * or @ref R3D_LoadScreenShaderFromMemory), they are deleted. Aliases created from this
     * shader via @ref R3D_LoadScreenShaderAlias must be unloaded beforehand, as they
     * share the same programs and will be left with dangling references.
     *
     * @param shader Screen shader to unload, ignored if nil.
     */
    UnloadScreenShader :: proc(shader: ^ScreenShader) ---

    /**
     * @brief Sets a uniform value for the current frame.
     *
     * Once a uniform is set, it remains valid for the all frames.
     * If an uniform is set multiple times during the same frame,
     * the last value defined before R3D_End() is used.
     *
     * Supported types:
     * bool, int, float,
     * ivec2, ivec3, ivec4,
     * vec2, vec3, vec4,
     * mat2, mat3, mat4
     *
     * Arrays of these types are supported, 'name' sets
     * every element from a tightly packed array,
     * 'name[i]' sets the element i.
     *
     * Matrices are read column by column without
     * padding, float[9] for a mat3, float[4] for a mat2.
     *
     * @warning Boolean values are read as 4 bytes.
     *
     * @param shader Target screen shader.
     *               May be NULL. In that case, the call is ignored
     *               and a warning is logged.
     * @param name   Name of the uniform. Must not be NULL.
     * @param value  Pointer to the uniform value. Must not be NULL.
     */
    SetScreenShaderUniform :: proc(shader: ^ScreenShader, name: cstring, value: rawptr) ---

    /**
     * @brief Sets a texture sampler for the current frame.
     *
     * Once a sampler is set, it remains valid for all frames.
     * If a sampler is set multiple times during the same frame,
     * the last value defined before R3D_End() is used.
     *
     * Supported samplers:
     * sampler1D, sampler2D, sampler3D, samplerCube
     *
     * @param shader  Target screen shader.
     *                May be NULL. In that case, the call is ignored
     *                and a warning is logged.
     * @param name    Name of the sampler uniform. Must not be NULL.
     * @param texture rl.Texture to bind to the sampler.
     */
    SetScreenShaderSampler :: proc(shader: ^ScreenShader, name: cstring, texture: rl.Texture) ---

    /**
     * @brief Sets the screen shader chain of a viewport for a given stage.
     *
     * Screen shaders are executed in the order provided, there is no limit
     * on their number. Each viewport has its own chains.
     *
     * Shader pointers are copied internally, so the original array may be modified
     * or freed after the call. nil entries are allowed and skipped.
     *
     * Calling this function replaces the previous chain for the selected stage.
     * To clear a stage, pass `shaders = nil` or `count = 0`.
     *
     * @param viewport Viewport to configure, nil for the default one.
     * @param stage Screen shader stage to configure.
     * @param shaders Array of pointers to ScreenShader objects.
     * @param count Number of shaders in the array.
     */
    SetScreenShaderChain :: proc(viewport: ^Viewport, stage: ScreenShaderStage, shaders: [^]^ScreenShader, count: i32) ---

    /**
     * @brief Sets where a screen shader writes.
     *
     * By default (nil), a screen shader writes into the scene. With a buffer,
     * it writes into this buffer at the buffer resolution, and leaves the scene
     * untouched. The written buffer can then be read by the next shaders with
     * @ref SetScreenShaderBuffer.
     *
     * The output belongs to the shader instance, an alias can write elsewhere.
     *
     * @param shader Target screen shader, ignored if nil.
     * @param buffer Buffer to write into, nil for the scene.
     */
    SetScreenShaderOutput :: proc(shader: ^ScreenShader, buffer: ^ScreenBuffer) ---

    /**
     * @brief Binds a screen buffer to a sampler2D of a screen shader.
     *
     * Works like @ref SetScreenShaderSampler, the sampler reads the buffer
     * of the viewport being rendered. Use the SampleBuffer() and FetchBuffer()
     * helpers to read it.
     *
     * Reading the buffer the shader writes gives its content before the pass,
     * e.g. the previous frame, or the previous pass of an iterative blur.
     *
     * @param shader Target screen shader, ignored if nil.
     * @param name   Name of a sampler2D uniform. Must not be nil.
     * @param buffer Buffer to bind, nil to unbind.
     */
    SetScreenShaderBuffer :: proc(shader: ^ScreenShader, name: cstring, buffer: ^ScreenBuffer) ---

    /**
     * @brief Creates a screen buffer, a render target for screen shaders.
     *
     * A buffer is only a description, each viewport allocates its own texture,
     * at its capacity, the first time a pass uses the buffer in this viewport.
     *
     * The content is kept until it is written again: reading a buffer before
     * writing it in a frame gives the previous frame. It starts at zero, and
     * is reset to zero when the render size of the viewport changes.
     *
     * @param scale  Resolution relative to the render size.
     * @param format Pixel format.
     * @param flags  Options of the buffer, {} for none.
     * @return Pointer to the new buffer, or nil on failure.
     */
    LoadScreenBuffer :: proc(scale: ScreenBufferScale, format: ScreenBufferFormat, flags: ScreenBufferFlags) -> ^ScreenBuffer ---

    /**
     * @brief Unloads a screen buffer.
     *
     * Its textures are released in all viewports, and it is unbound
     * from all the screen shaders using it as output or input.
     *
     * @param buffer Buffer to unload, ignored if nil.
     */
    UnloadScreenBuffer :: proc(buffer: ^ScreenBuffer) ---
}

