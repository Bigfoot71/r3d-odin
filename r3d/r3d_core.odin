/* r3d_core.odin -- R3D Core Module.
 *
 * Copyright (c) 2025-2026 Le Juez Victor
 *
 * This software is provided 'as-is', without any express or implied warranty.
 * For conditions of distribution and use, see accompanying LICENSE file.
 */
package r3d

import rl "vendor:raylib"

/**
 * @brief Configuration hints used to customize R3D before initialization.
 *
 * Hints must be set via @ref R3D_SetHint() before calling @ref R3D_Init().
 * Any hint not explicitly set falls back to its default value.
 *
 * @note Some hints may be clamped internally, accordingly to hardware limits.
 */
Hint :: enum u32 {
    MESH_VERTEX_BUFFER_CAPACITY   = 0,  ///< Initial vertex capacity of the global VBO. Default: 65'536
    MESH_INDEX_BUFFER_CAPACITY    = 1,  ///< Initial index capacity of the global EBO. Default: 131'072
    MESH_STREAMING_CAPACITY       = 2,  ///< Initial capacity for tracking freed mesh slots, relevant only for meshes loaded/unloaded at runtime. Default: 128
    DRAW_CALL_CAPACITY            = 3,  ///< Initial capacity of the CPU-side draw call list. Default: 1024
    PROBE_ILLUMINATION_MAX_ACTIVE = 4,  ///< Max illumination probes rendered simultaneously. Default: 32
    PROBE_REFLECTION_MAX_ACTIVE   = 5,  ///< Max reflection probes rendered simultaneously. Default: 8
    SHADOW_DIR_SIZE               = 6,  ///< Directional light shadow map size (px). Default: 4096
    SHADOW_SPOT_SIZE              = 7,  ///< Spot light shadow map size (px). Default: 2048
    SHADOW_OMNI_SIZE              = 8,  ///< Omni light shadow map size (px). Default: 2048
    IBL_IRRADIANCE_SIZE           = 9,  ///< Irradiance cubemap face size, shared by ambient IBL and probes (px). Default: 32
    IBL_PREFILTER_SIZE            = 10, ///< Prefiltered cubemap face size, shared by ambient IBL and probes (px). Default: 128
    IBL_IRRADIANCE_QUALITY        = 11, ///< Face size of the source level integrated into irradiance maps, ambient IBL and probes (px). Cost grows with its square. Default: 16
    IBL_PREFILTER_SAMPLES         = 12, ///< Samples per texel when generating prefiltered maps, ambient IBL and probes. Default: 64
    DEFAULT_VIEWPORT_WIDTH        = 13, ///< Capacity width of the default viewport (px), 0 = largest monitor. Default: 0
    DEFAULT_VIEWPORT_HEIGHT       = 14, ///< Capacity height of the default viewport (px), 0 = largest monitor. Default: 0
    COUNT                         = 15, ///< Sentinel, not a valid hint
}

@(default_calling_convention="c", link_prefix="R3D_")
foreign lib {
    /**
     * @brief Sets a configuration hint.
     *
     * Must be called before @ref R3D_Init(), the window does not need to exist yet.
     * Texture sizes are limited to the GPU maximum during @ref R3D_Init().
     */
    SetHint :: proc(hint: Hint, value: i32) ---

    /**
     * @brief Returns the effective value of a hint.
     */
    GetHint :: proc(hint: Hint) -> i32 ---

    /**
     * @brief Initializes the rendering engine.
     *
     * Creates the default viewport, whose capacity is the size of the largest
     * monitor unless overridden with the R3D_HINT_DEFAULT_VIEWPORT_* hints.
     *
     * @return True if the initialization is successful.
     */
    Init :: proc() -> bool ---

    /**
     * @brief Closes the rendering engine and deallocates all resources.
     *
     * This function shuts down the rendering system and frees all allocated memory,
     * including the resources associated with the created lights.
     */
    Close :: proc() ---

    /**
     * @brief Sets the default texture filtering mode.
     *
     * This function defines the default texture filter that will be applied to all subsequently
     * loaded textures, including those used in materials, sprites, and other resources.
     *
     * If a trilinear or anisotropic filter is selected, mipmaps will be automatically generated
     * for the textures, but they will not be generated when using nearest or bilinear filtering.
     *
     * The default texture filter mode is `TEXTURE_FILTER_TRILINEAR`.
     *
     * @param filter The texture filtering mode to be applied by default.
     */
    SetTextureFilter :: proc(filter: rl.TextureFilter) ---

    /**
     * @brief Sets the default texture wrap mode.
     *
     * This function only affects textures that are loaded manually for material maps.
     * Textures loaded automatically during model import will use the wrap mode
     * defined in the model file itself.
     *
     * The default texture wrap mode is `TEXTURE_WRAP_CLAMP`.
     *
     * @param wrap The texture wrap mode to apply by default.
     */
    SetTextureWrap :: proc(wrap: rl.TextureWrap) ---
}

/*
 * NOTE: Full dependency libraries are declared here rather than in all files (import.odin).
 * The exact cause is unclear, possibly an Odin linker integration issue, but having
 * all transitive deps (raylib, assimp, system libs) declared in a file that is guaranteed
 * to have referenced symbols avoids a cascade of undefined references at link time.
 * To be revisited if a minimal reproducer can be found and reported to Odin.
 */
when ODIN_OS == .Windows {
    foreign import lib {
        "windows/r3d.lib",
        "vendor:raylib/windows/raylib.lib",
        "windows/assimp-vc143-mt.lib",
        "windows/zlibstatic.lib",
    }
} else when ODIN_OS == .Linux {
    foreign import lib {
        "linux/libr3d.a",
        "vendor:raylib/linux/libraylib.a",
        "linux/libassimp.a",
        "system:z",
        "system:stdc++",
        "system:dl",
        "system:pthread",
        "system:m",
    }
} else when ODIN_OS == .Darwin {
    foreign import lib {
        "macos/libr3d.a",
        "vendor:raylib/macos/libraylib.a",
        "macos/libassimp.a",
        "system:z",
        "system:c++",
    }
}
