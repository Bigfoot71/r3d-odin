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
    TAA  = 3, ///< Temporal AA. Accumulates jittered frames, smooths edges and shading aliasing, can ghost on fast motion. Upscales itself with UpscaleMode.NEAREST.
}

/**
 * @brief Quality presets for anti-aliasing.
 *
 * Presets adjust internal algorithm parameters (e.g. edge detection,
 * search steps, thresholds). Higher presets increase quality and GPU cost.
 *
 * @note Presets have no effect on the TAA.
 */
AntiAliasingPreset :: enum u32 {
    LOW    = 0, ///< Performance-oriented preset with reduced quality.
    MEDIUM = 1, ///< Balanced quality/performance preset.
    HIGH   = 2, ///< High quality preset with increased GPU cost.
    ULTRA  = 3, ///< Maximum quality preset, highest performance cost.
    COUNT  = 4, ///< Number of presets (not a valid preset value).
}

/**
 * @brief How the image is placed when the render size and the output rectangle have different shapes.
 *
 * Has no effect while the render size follows the output rectangle (0x0).
 */
AspectMode :: enum u32 {
    EXPAND = 0, ///< Fills the whole output rectangle. The camera uses the output shape, so the scene is not distorted, only the pixels are stretched.
    KEEP   = 1, ///< Keeps the shape of the render size, centered in the output rectangle with empty bars on the sides (letterboxing).
}

/**
 * @brief Upscaling/filtering methods for rendering output.
 *
 * Applied when the render size is smaller than the output rectangle.
 *
 * @note With the TAA, NEAREST is replaced by a temporal upscaling, the TAA accumulates
 *       at the output size and recovers its details. The other modes upscale after the TAA.
 */
UpscaleMode :: enum u32 {
    NEAREST = 0, ///< Nearest-neighbor upscaling: very fast, but produces blocky pixels. Temporal upscaling with the TAA.
    LINEAR  = 1, ///< Bilinear upscaling: very fast, smoother than nearest, but can appear blurry.
    BICUBIC = 2, ///< Bicubic upscaling: slower, smoother, and less blurry than linear.
    FSR     = 3, ///< AMD FSR 1 (EASU + RCAS): edge adaptive and sharpened.
}

/**
 * @brief Downscaling/filtering methods for rendering output.
 *
 * Applied when the render size is larger than the output rectangle.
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
    SSGI     = 7,
    SSR      = 8,
    BLOOM    = 9,
    DOF      = 10,
}

/**
 * @brief Opaque viewport handle.
 *
 * A viewport owns everything specific to one view of the scene:
 * its render targets, its history, its presentation settings and its environment.
 *
 * A default viewport is created by @ref R3D_Init(). Every function taking a
 * viewport accepts nil to refer to it. Create additional viewports when
 * rendering several independent views in the same frame (split-screen, etc).
 *
 * Three sizes are involved when rendering with a viewport:
 *
 * - Capacity: the memory allocated by @ref R3D_LoadViewport().
 *   It is the largest image the viewport can render, and never changes.
 * - Render size: the number of pixels actually rendered, set with
 *   @ref R3D_SetRenderSize(). It can change at any time, without reallocation.
 * - Output rectangle: the area of the screen or texture where the
 *   image is displayed, given to @ref R3D_BeginPro().
 *
 * By default the render size is 0x0, which means "same as the output rectangle":
 * the image is rendered at exactly the size it is displayed.
 *
 * When the render size is different, R3D_End() resizes the image to the output rectangle:
 * - Smaller render size: upscaled with the upscale mode (faster, less sharp).
 * - Larger render size: downscaled with the downscale mode (supersampling, sharper, slower).
 *
 * A render size larger than the capacity is reduced to fit in it, keeping its shape.
 */
Viewport :: struct {}

/**
 * @brief Presentation settings of a viewport.
 *
 * See the sizes section of the Viewport description for the render size.
 */
ViewportSettings :: struct {
    renderWidth:        i32,                ///< Rendered width in pixels, 0 with renderHeight to follow the output rectangle (default: 0)
    renderHeight:       i32,                ///< Rendered height in pixels, 0 with renderWidth to follow the output rectangle (default: 0)
    aspectMode:         AspectMode,         ///< Placement when the render size and the output have different shapes (default: EXPAND)
    upscaleMode:        UpscaleMode,        ///< Filter used when the render size is smaller than the output (default: NEAREST)
    downscaleMode:      DownscaleMode,      ///< Filter used when the render size is larger than the output (default: NEAREST)
    antiAliasingMode:   AntiAliasingMode,   ///< Anti-aliasing mode (default: NONE)
    antiAliasingPreset: AntiAliasingPreset, ///< Anti-aliasing quality preset (default: MEDIUM)
    outputMode:         OutputMode,         ///< Buffer presented by R3D_End() (default: SCENE)
    velocity:           bool,               ///< Renders the velocity buffer even without temporal effect (default: false)
}

VIEWPORT_SETTINGS_BASE :: ViewportSettings {
    renderWidth        = 0,
    renderHeight       = 0,
    aspectMode         = .EXPAND,
    upscaleMode        = .NEAREST,
    downscaleMode      = .NEAREST,
    antiAliasingMode   = .NONE,
    antiAliasingPreset = .MEDIUM,
    outputMode         = .SCENE,
    velocity           = false,
}

@(default_calling_convention="c", link_prefix="R3D_")
foreign lib {
    /**
     * @brief Creates a viewport with the given capacity.
     *
     * The capacity is the largest render size the viewport supports, it cannot be changed afterwards.
     * To render larger images, create a new viewport. It may be slightly rounded up internally.
     * Targets are allocated on first use.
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
     * @brief Gets the render size, 0x0 when it follows the output rectangle.
     */
    GetRenderSize :: proc(viewport: ^Viewport, width: ^i32, height: ^i32) ---

    /**
     * @brief Sets the number of pixels to render.
     *
     * Give 0x0 to render at the size of the output rectangle (default).
     * Otherwise both values must be greater than zero.
     *
     * To render at a fraction of the output, compute the size from it:
     * `r3d.SetRenderSize(viewport, i32(f32(outputWidth) * 0.75), i32(f32(outputHeight) * 0.75))`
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
     * @brief Sets the aspect mode, used when the render size and the output rectangle have different shapes.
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

    /**
     * @brief Tells if the velocity buffer is requested without temporal effect.
     */
    IsVelocityEnabled :: proc(viewport: ^Viewport) -> bool ---

    /**
     * @brief Renders the velocity buffer even without temporal effect.
     *
     * The velocity is the motion of each pixel since the previous frame, readable by the screen
     * shaders (e.g. for a motion blur) and with GetBufferVelocity().
     * The TAA always renders it, this setting is only needed without it.
     *
     * It costs an extra target written by the opaque surfaces, and keeps the previous state
     * of the skinned meshes, instance buffers and objects identified with SetMotionKey().
     * Disabled by default.
     */
    SetVelocityEnabled :: proc(viewport: ^Viewport, enabled: bool) ---
}
