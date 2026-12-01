/* r3d_viewport.odin -- R3D Viewport Module.
 *
 * Copyright (c) 2026 Le Juez Victor
 *
 * This software is provided 'as-is', without any express or implied warranty.
 * For conditions of distribution and use, see accompanying LICENSE file.
 */
package r3d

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

/**
 * @brief Anti-aliasing modes used during rendering.
 *
 * Anti-aliasing reduces visible jagged edges (aliasing artifacts)
 * in the final rendered image.
 */
AntiAliasingMode :: enum u32 {
    NONE = 0, ///< No anti-aliasing. Best performance, visible jagged edges.
    FXAA = 1, ///< Fast Approximate AA. Smooths edges efficiently but may appear blurry.
    SMAA = 2, ///< Subpixel Morphological AA. Sharper than FXAA, moderate performance cost.
}

/**
 * @brief Quality presets for anti-aliasing.
 *
 * Presets adjust internal algorithm parameters (e.g. edge detection,
 * search steps, thresholds). Higher presets increase quality and GPU cost.
 */
AntiAliasingPreset :: enum u32 {
    LOW    = 0, ///< Performance-oriented preset with reduced quality.
    MEDIUM = 1, ///< Balanced quality/performance preset.
    HIGH   = 2, ///< High quality preset with increased GPU cost.
    ULTRA  = 3, ///< Maximum quality preset, highest performance cost.
    COUNT  = 4, ///< Number of presets (not a valid preset value).
}

/**
 * @brief Aspect ratio handling modes for rendering.
 */
AspectMode :: enum u32 {
    EXPAND = 0, ///< Stretches the fixed render size to fill the output rectangle.
    KEEP   = 1, ///< Preserves the fixed render size aspect ratio, adding empty gaps if necessary.
}

/**
 * @brief Upscaling/filtering methods for rendering output.
 *
 * Applied when the output rectangle is larger than the render size.
 */
UpscaleMode :: enum u32 {
    NEAREST = 0, ///< Nearest-neighbor upscaling: very fast, but produces blocky pixels.
    LINEAR  = 1, ///< Bilinear upscaling: very fast, smoother than nearest, but can appear blurry.
    BICUBIC = 2, ///< Bicubic upscaling: slower, smoother, and less blurry than linear.
    LANCZOS = 3, ///< Lanczos-2 upscaling: preserves more fine details, but is the most expensive.
}

/**
 * @brief Downscaling/filtering methods for rendering output.
 *
 * Applied when the output rectangle is smaller than the render size.
 */
DownscaleMode :: enum u32 {
    NEAREST = 0, ///< Nearest-neighbor downscaling: very fast, but produces aliasing.
    LINEAR  = 1, ///< Bilinear filtering. Fast, may show moire on high-frequency content.
    RGSS    = 2, ///< 4-sample supersampling. Reduces aliasing and moire, low cost. Recommended default.
    PDSS    = 3, ///< 16-sample supersampling. Better color accuracy than RGSS, higher cost.
}

/**
 * @brief Defines the buffer presented by R3D_End().
 * @note Nothing will be output if the requested target has not been created / used.
 */
OutputMode :: enum u32 {
    SCENE    = 0,
    ALBEDO   = 1,
    NORMAL   = 2,
    ORM      = 3,
    RADIANCE = 4,
    SPECULAR = 5,
    SSAO     = 6,
    SSIL     = 7,
    SSGI     = 8,
    SSR      = 9,
    BLOOM    = 10,
    DOF      = 11,
}

/**
 * @brief Opaque viewport handle.
 *
 * A viewport owns everything specific to a rendering like its render targets,
 * its history, its presentation settings and its environment.
 *
 * Its targets are allocated once at a fixed capacity. Each frame only renders
 * into the part of them matching the render size, which is derived from the
 * output rectangle given to @ref R3D_BeginPro().
 *
 * A default viewport is created by @ref R3D_Init(). Every function taking a
 * viewport accepts nil to refer to it. Create additional viewports when
 * rendering several independent views in the same frame (split-screen, etc).
 */
Viewport :: struct {}

/**
 * @brief Presentation settings of a viewport.
 *
 * The render size is either relative to the output rectangle (renderScale),
 * or fixed when renderWidth and renderHeight are both greater than zero.
 * It is always limited to the viewport capacity.
 */
ViewportSettings :: struct {
    renderScale:        f32,                ///< Render size relative to the output rectangle (default: 1.0f)
    renderWidth:        i32,                ///< Fixed render width, 0 to use renderScale (default: 0)
    renderHeight:       i32,                ///< Fixed render height, 0 to use renderScale (default: 0)
    aspectMode:         AspectMode,         ///< Aspect handling, only used with a fixed render size (default: EXPAND)
    upscaleMode:        UpscaleMode,        ///< Filter used when the render size is smaller than the output (default: NEAREST)
    downscaleMode:      DownscaleMode,      ///< Filter used when the render size is larger than the output (default: NEAREST)
    antiAliasingMode:   AntiAliasingMode,   ///< Anti-aliasing mode (default: NONE)
    antiAliasingPreset: AntiAliasingPreset, ///< Anti-aliasing quality preset (default: MEDIUM)
    outputMode:         OutputMode,         ///< Buffer presented by R3D_End() (default: SCENE)
}

VIEWPORT_SETTINGS_BASE :: ViewportSettings {
    renderScale        = 1.0,
    renderWidth        = 0,
    renderHeight       = 0,
    aspectMode         = .EXPAND,
    upscaleMode        = .NEAREST,
    downscaleMode      = .NEAREST,
    antiAliasingMode   = .NONE,
    antiAliasingPreset = .MEDIUM,
    outputMode         = .SCENE,
}

@(default_calling_convention="c", link_prefix="R3D_")
foreign lib {
    /**
     * @brief Creates a viewport with the given capacity.
     *
     * The capacity is the maximum render size, it cannot be changed afterwards.
     * It may be slightly rounded up internally. Targets are allocated on first use.
     *
     * @return The new viewport, or nil on failure.
     */
    LoadViewport :: proc(capacityWidth: i32, capacityHeight: i32) -> ^Viewport ---

    /**
     * @brief Destroys a viewport and its render targets.
     *
     * Must not be called between R3D_Begin*() and R3D_End().
     * nil (the default viewport) is ignored.
     */
    UnloadViewport :: proc(viewport: ^Viewport) ---

    /**
     * @brief Gets the capacity of a viewport, in pixels.
     */
    GetViewportCapacity :: proc(viewport: ^Viewport, width: ^i32, height: ^i32) ---

    /**
     * @brief Gets a pointer to the settings of a viewport.
     *
     * Modifications take effect on the next R3D_End().
     */
    GetViewportSettings :: proc(viewport: ^Viewport) -> ^ViewportSettings ---

    /**
     * @brief Replaces all the settings of a viewport.
     */
    SetViewportSettings :: proc(viewport: ^Viewport, settings: ^ViewportSettings) ---

    /**
     * @brief Gets the render scale, relative to the output rectangle.
     */
    GetRenderScale :: proc(viewport: ^Viewport) -> f32 ---

    /**
     * @brief Sets the render scale, relative to the output rectangle (e.g. 0.5 or 2.0).
     *
     * Only used while no fixed render size is set.
     */
    SetRenderScale :: proc(viewport: ^Viewport, scale: f32) ---

    /**
     * @brief Gets the fixed render size, zero if the render scale is used.
     */
    GetRenderSize :: proc(viewport: ^Viewport, width: ^i32, height: ^i32) ---

    /**
     * @brief Sets a fixed render size, or zero to use the render scale again.
     */
    SetRenderSize :: proc(viewport: ^Viewport, width: i32, height: i32) ---

    /**
     * @brief Gets the anti-aliasing mode.
     */
    GetAntiAliasingMode :: proc(viewport: ^Viewport) -> AntiAliasingMode ---

    /**
     * @brief Sets the anti-aliasing mode.
     */
    SetAntiAliasingMode :: proc(viewport: ^Viewport, mode: AntiAliasingMode) ---

    /**
     * @brief Gets the anti-aliasing quality preset.
     */
    GetAntiAliasingPreset :: proc(viewport: ^Viewport) -> AntiAliasingPreset ---

    /**
     * @brief Sets the anti-aliasing quality preset.
     *
     * Changing the preset may trigger a shader compilation the first time.
     */
    SetAntiAliasingPreset :: proc(viewport: ^Viewport, preset: AntiAliasingPreset) ---

    /**
     * @brief Gets the aspect mode.
     */
    GetAspectMode :: proc(viewport: ^Viewport) -> AspectMode ---

    /**
     * @brief Sets the aspect mode, only used with a fixed render size.
     */
    SetAspectMode :: proc(viewport: ^Viewport, mode: AspectMode) ---

    /**
     * @brief Gets the upscaling filter.
     */
    GetUpscaleMode :: proc(viewport: ^Viewport) -> UpscaleMode ---

    /**
     * @brief Sets the upscaling filter.
     */
    SetUpscaleMode :: proc(viewport: ^Viewport, mode: UpscaleMode) ---

    /**
     * @brief Gets the downscaling filter.
     */
    GetDownscaleMode :: proc(viewport: ^Viewport) -> DownscaleMode ---

    /**
     * @brief Sets the downscaling filter.
     */
    SetDownscaleMode :: proc(viewport: ^Viewport, mode: DownscaleMode) ---

    /**
     * @brief Gets the output mode.
     */
    GetOutputMode :: proc(viewport: ^Viewport) -> OutputMode ---

    /**
     * @brief Sets the output mode.
     *
     * Nothing is presented if the requested buffer has not been rendered.
     */
    SetOutputMode :: proc(viewport: ^Viewport, mode: OutputMode) ---
}
