/* r3d_environment.odin -- R3D Environment Module.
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

/**
 * @brief How the bloom glow is blended with the scene.
 */
Bloom :: enum u32 {
    DISABLED = 0, ///< No bloom effect applied
    MIX      = 1, ///< Linear interpolation blend between scene and bloom
    ADDITIVE = 2, ///< Additive blending, intensifying bright regions
    SCREEN   = 3, ///< Screen blending for softer highlight enhancement
}

/**
 * @brief How the fog thickens with distance.
 */
Fog :: enum u32 {
    DISABLED = 0, ///< No fog effect
    LINEAR   = 1, ///< Linear density increase between start and end distances
    EXP2     = 2, ///< Exponential squared density (exp2), more realistic
    EXP      = 3, ///< Simple exponential density increase
}

/**
 * @brief Depth of field modes.
 */
DoF :: enum u32 {
    DISABLED = 0, ///< No depth of field effect
    ENABLED  = 1, ///< Depth of field enabled with focus point and blur
}

/**
 * @brief Tone mapping curves.
 */
Tonemap :: enum u32 {
    LINEAR   = 0, ///< Direct linear mapping (no compression)
    REINHARD = 1, ///< Reinhard operator, balanced HDR compression
    FILMIC   = 2, ///< Film-like response curve
    ACES     = 3, ///< Academy Color Encoding System (cinematic standard)
    AGX      = 4, ///< Modern algorithm preserving highlights and shadows
    COUNT    = 5, ///< Internal: number of tonemap modes
}

/**
 * @brief Background behind the scene: a color or a skybox.
 *
 * @note A transparent background works, but blurring effects like bloom or DoF
 * fade at the edges of objects instead of blending with what is behind.
 */
EnvBackground :: struct {
    color:    rl.Color,      ///< Background color, used when there is no skybox (default: GRAY)
    energy:   f32,           ///< Brightness of the background (default: 1.0)
    skyBlur:  f32,           ///< Blurs the skybox [0-1], cheap (default: 0.0)
    sky:      Cubemap,       ///< Skybox, none if zeroed (default: none)
    rotation: rl.Quaternion, ///< Skybox rotation (default: identity)
}

/**
 * @brief Ambient light, the base light received everywhere, even in shadow.
 *
 * @note An ambient map generated from the skybox gives much more natural lighting than a plain color.
 */
EnvAmbient :: struct {
    color:  rl.Color,   ///< Ambient color, used when there is no ambient map (default: BLACK)
    energy: f32,        ///< Brightness of the ambient light (default: 1.0)
    _map:   AmbientMap, ///< Lighting and reflections taken from an environment (default: none)
}

/**
 * @brief Screen space ambient occlusion (SSAO).
 *
 * Darkens corners, crevices and contacts between objects, where the ambient light hardly reaches.
 *
 * @note Only the ambient light is darkened, so the effect is subtle in scenes lit mostly by lights.
 */
EnvSSAO :: struct {
    sliceCount:       i32,  ///< Directions searched per pixel, more = less noise, slower (default: 4)
    stepCount:        i32,  ///< Samples per direction, more = catches small details, slower (default: 3)
    radius:           f32,  ///< Reach of the occlusion in world units (default: 1.0)
    thinCompensation: f32,  ///< Lightens the occlusion behind thin objects like poles or foliage [0-1] (default: 0.0)
    intensity:        f32,  ///< Strength of the darkening, 0 = none (default: 1.0)
    power:            f32,  ///< Contrast of the occlusion, higher = darker and tighter, but shows more noise (default: 1.0)
    denoisePasses:    i32,  ///< Smoothing passes, more = smoother but blurrier, 0 = none (default: 2)
    enabled:          bool, ///< Enables SSAO (default: false)
}

/**
 * @brief Screen space global illumination (SSGI).
 *
 * Light bouncing off visible surfaces onto their surroundings, like a red wall tinting
 * the floor, with the ambient occlusion that goes with it.
 *
 * @note Only what is on screen can bounce light. Can be combined with SSAO for small contact shadows.
 */
EnvSSGI :: struct {
    sliceCount:      i32,  ///< Directions searched per pixel, more = less noise, slower (default: 4)
    edgeFade:        f32,  ///< Fades the effect near the screen edges, where light sources leave the screen (default: 0.1)
    distanceFalloff: f32,  ///< How fast bounced light and occlusion fade with distance, higher = shorter reach (default: 1.0)
    normalRejection: f32,  ///< Stops light from passing through the back of surfaces, 0 = off, 1 = full (default: 0.0)
    intensity:       f32,  ///< Brightness of the bounced light, dark scenes may need much higher values (default: 1.0)
    aoIntensity:     f32,  ///< Strength of the ambient occlusion, 0 = none (default: 1.0)
    aoPower:         f32,  ///< Contrast of the occlusion, higher = darker and tighter (default: 1.0)
    blurPasses:      i32,  ///< Blur passes [0-8], more = softer, more natural light but blurrier occlusion, 0 = none (default: 4)
    enabled:         bool, ///< Enables SSGI (default: false)
}

/**
 * @brief Screen space reflections (SSR).
 *
 * Reflections of the visible scene on smooth surfaces, like wet floors or polished metal.
 *
 * @note Objects off screen or hidden behind others cannot appear in the reflections.
 */
EnvSSR :: struct {
    maxIterations: i32,  ///< Search steps per reflection, more = reaches further, slower (default: 64)
    thickness:     f32,  ///< Assumed thickness of objects, too low leaves holes, too high gives wrong reflections (default: 0.5)
    edgeFade:      f32,  ///< Fades the reflections near the screen edges [0-1] (default: 0.25)
    enabled:       bool, ///< Enables SSR (default: false)
}

/**
 * @brief Distance fog, objects fade into a color as they get farther.
 */
EnvFog :: struct {
    mode:      Fog,      ///< How the fog thickens with distance (default: .DISABLED)
    color:     rl.Color, ///< Fog color (default: WHITE)
    start:     f32,      ///< Linear mode: distance where the fog begins (default: 1.0)
    end:       f32,      ///< Linear mode: distance where the fog is full (default: 50.0)
    density:   f32,      ///< Exponential modes: fog thickness (default: 0.05)
    skyAffect: f32,      ///< How much the fog covers the sky [0-1] (default: 0.5)
}

/**
 * @brief Volumetric fog, fog lit by the scene lights, showing light shafts.
 *
 * @note More expensive than the distance fog, raise stepSize or lower length to speed it up.
 */
EnvVolumetricFog :: struct {
    scatteringDensity: f32,      ///< Light reflected by the fog, higher = brighter fog and more visible light shafts (default: 0.01)
    absorptionDensity: f32,      ///< Light absorbed by the fog, higher = darker and thicker fog (default: 0.03)
    scatteringColor:   rl.Color, ///< Color of the lit fog (default: WHITE)
    anisotropy:        f32,      ///< 0 = lit evenly, >0 = brighter when looking toward lights, <0 = away from them (default: 0.5)
    emissionColor:     rl.Color, ///< Color the fog glows by itself, without lights (default: WHITE)
    emissionEnergy:    f32,      ///< Brightness of that glow, 0 = none (default: 0.0)
    skyAffect:         f32,      ///< How much the fog covers the sky [0-1] (default: 0.5)
    length:            f32,      ///< Distance covered by the fog, in world units (default: 50.0)
    stepSize:          f32,      ///< Distance between samples, smaller = better quality, slower (default: 1.0)
    enabled:           bool,     ///< Enables the volumetric fog (default: false)
}

/**
 * @brief Depth of field (DoF), blurs what is out of focus, like a camera lens.
 */
EnvDoF :: struct {
    mode:        DoF, ///< Enables the depth of field (default: .DISABLED)
    focusPoint:  f32, ///< Distance in focus, from the camera (default: 10.0)
    focusScale:  f32, ///< Depth of the sharp zone, lower = shallower (default: 1.0)
    nearScale:   f32, ///< Blur in front of the focus, 0 = none, 1 = same as behind (default: 1.0)
    maxBlurSize: f32, ///< Maximum blur size, like the lens aperture (default: 20.0)
}

/**
 * @brief Bloom, glow around bright areas like lights, emissive objects or the sun.
 *
 * @note Works best with HDR values above 1, like emissive materials with a high energy.
 */
EnvBloom :: struct {
    mode:          Bloom, ///< How the glow is blended with the scene (default: .DISABLED)
    intensity:     f32,   ///< Strength of the glow (default: 0.25)
    radius:        f32,   ///< Reach of the widest glow, as a fraction of the image height (default: 0.25)
    scatter:       f32,   ///< Share of the light going to the wide glows [0-1], lower = tighter (default: 0.5)
    threshold:     f32,   ///< Brightness from which areas glow (default: 0.0)
    softThreshold: f32,   ///< Smoothness of that threshold [0-1] (default: 0.5)
}

/**
 * @brief Auto exposure, adjusts the brightness to the scene, like eyes adapting to light or darkness.
 *
 * @note The adaptation is tracked per viewport, render a viewport using it at most once per frame.
 */
EnvAutoExposure :: struct {
    minEV:                f32,  ///< Darkest scene brightness compensated, in EV stops (default: -1.0)
    maxEV:                f32,  ///< Brightest scene brightness compensated, in EV stops (default:  1.0)
    exposureCompensation: f32,  ///< Extra brightness in EV stops, +1 = twice as bright (default: 0.0)
    adaptationToBright:   f32,  ///< Time in seconds to adapt to a brighter scene (default: 0.5)
    adaptationToDark:     f32,  ///< Time in seconds to adapt to a darker scene, usually slower (default: 1.0)
    enabled:              bool, ///< Enables auto exposure (default: false)
}

/**
 * @brief Tone mapping, converts the scene colors to the range the screen can show.
 *
 * @note ACES or AGX are good choices for realistic rendering.
 */
EnvTonemap :: struct {
    mode:     Tonemap, ///< Tone mapping curve (default: .LINEAR)
    exposure: f32,     ///< Brightness multiplier applied before the curve (default: 1.0)
    white:    f32,     ///< Brightness shown as pure white, unused by AGX (default: 1.0)
}

/**
 * @brief Color grading, final color adjustments applied after all other effects.
 */
EnvColorGrading :: struct {
    brightness: f32, ///< Overall brightness, 1 = unchanged (default: 1.0)
    contrast:   f32, ///< Contrast between dark and bright areas, 1 = unchanged (default: 1.0)
    saturation: f32, ///< Color intensity, 0 = grayscale, 1 = unchanged (default: 1.0)
}

/**
 * @brief All the rendering settings of a viewport, start from ENVIRONMENT_BASE.
 */
Environment :: struct {
    background:    EnvBackground,    ///< Background color or skybox
    ambient:       EnvAmbient,       ///< Ambient light
    ssao:          EnvSSAO,          ///< Screen space ambient occlusion
    ssgi:          EnvSSGI,          ///< Screen space global illumination
    ssr:           EnvSSR,           ///< Screen space reflections
    fog:           EnvFog,           ///< Distance fog
    volumetricFog: EnvVolumetricFog, ///< Volumetric fog
    dof:           EnvDoF,           ///< Depth of field
    bloom:         EnvBloom,         ///< Bloom
    autoExposure:  EnvAutoExposure,  ///< Auto exposure
    tonemap:       EnvTonemap,       ///< Tone mapping
    colorGrading:  EnvColorGrading,  ///< Color grading
}

@(default_calling_convention="c", link_prefix="R3D_")
foreign lib {
    /**
     * @brief Returns the environment of a viewport, for direct read/write access.
     *
     * Changes apply to the next renders of this viewport.
     *
     * @param viewport Viewport to access, nil for the default one.
     */
    GetEnvironment :: proc(viewport: ^Viewport) -> ^Environment ---

    /**
     * @brief Replaces the whole environment of a viewport.
     *
     * @param viewport Viewport to configure, nil for the default one.
     * @param env Environment to copy, ignored if nil.
     */
    SetEnvironment :: proc(viewport: ^Viewport, env: ^Environment) ---

    /** @brief Returns the background and skybox settings of a viewport (nil for the default one). */
    GetBackground :: proc(viewport: ^Viewport) -> EnvBackground ---

    /** @brief Sets the background and skybox settings of a viewport (nil for the default one). */
    SetBackground :: proc(viewport: ^Viewport, background: EnvBackground) ---

    /** @brief Returns the ambient lighting settings of a viewport (nil for the default one). */
    GetAmbient :: proc(viewport: ^Viewport) -> EnvAmbient ---

    /** @brief Sets the ambient lighting settings of a viewport (nil for the default one). */
    SetAmbient :: proc(viewport: ^Viewport, ambient: EnvAmbient) ---

    /** @brief Returns the screen space ambient occlusion settings of a viewport (nil for the default one). */
    GetSSAO :: proc(viewport: ^Viewport) -> EnvSSAO ---

    /** @brief Sets the screen space ambient occlusion settings of a viewport (nil for the default one). */
    SetSSAO :: proc(viewport: ^Viewport, ssao: EnvSSAO) ---

    /** @brief Returns the screen space global illumination settings of a viewport (nil for the default one). */
    GetSSGI :: proc(viewport: ^Viewport) -> EnvSSGI ---

    /** @brief Sets the screen space global illumination settings of a viewport (nil for the default one). */
    SetSSGI :: proc(viewport: ^Viewport, ssgi: EnvSSGI) ---

    /** @brief Returns the screen space reflections settings of a viewport (nil for the default one). */
    GetSSR :: proc(viewport: ^Viewport) -> EnvSSR ---

    /** @brief Sets the screen space reflections settings of a viewport (nil for the default one). */
    SetSSR :: proc(viewport: ^Viewport, ssr: EnvSSR) ---

    /** @brief Returns the fog settings of a viewport (nil for the default one). */
    GetFog :: proc(viewport: ^Viewport) -> EnvFog ---

    /** @brief Sets the fog settings of a viewport (nil for the default one). */
    SetFog :: proc(viewport: ^Viewport, fog: EnvFog) ---

    /** @brief Returns the volumetric fog settings of a viewport (nil for the default one). */
    GetVolumetricFog :: proc(viewport: ^Viewport) -> EnvVolumetricFog ---

    /** @brief Sets the volumetric fog settings of a viewport (nil for the default one). */
    SetVolumetricFog :: proc(viewport: ^Viewport, volumetricFog: EnvVolumetricFog) ---

    /** @brief Returns the depth of field settings of a viewport (nil for the default one). */
    GetDoF :: proc(viewport: ^Viewport) -> EnvDoF ---

    /** @brief Sets the depth of field settings of a viewport (nil for the default one). */
    SetDoF :: proc(viewport: ^Viewport, dof: EnvDoF) ---

    /** @brief Returns the bloom settings of a viewport (nil for the default one). */
    GetBloom :: proc(viewport: ^Viewport) -> EnvBloom ---

    /** @brief Sets the bloom settings of a viewport (nil for the default one). */
    SetBloom :: proc(viewport: ^Viewport, bloom: EnvBloom) ---

    /** @brief Returns the auto exposure settings of a viewport (nil for the default one). */
    GetAutoExposure :: proc(viewport: ^Viewport) -> EnvAutoExposure ---

    /** @brief Sets the auto exposure settings of a viewport (nil for the default one). */
    SetAutoExposure :: proc(viewport: ^Viewport, autoExposure: EnvAutoExposure) ---

    /** @brief Returns the tone mapping settings of a viewport (nil for the default one). */
    GetTonemap :: proc(viewport: ^Viewport) -> EnvTonemap ---

    /** @brief Sets the tone mapping settings of a viewport (nil for the default one). */
    SetTonemap :: proc(viewport: ^Viewport, tonemap: EnvTonemap) ---

    /** @brief Returns the color grading settings of a viewport (nil for the default one). */
    GetColorGrading :: proc(viewport: ^Viewport) -> EnvColorGrading ---

    /** @brief Sets the color grading settings of a viewport (nil for the default one). */
    SetColorGrading :: proc(viewport: ^Viewport, colorGrading: EnvColorGrading) ---
}

/** @brief Default background: gray color, no sky. */
ENV_BACKGROUND_BASE :: EnvBackground {
    color    = rl.GRAY,
    energy   = 1.0,
    skyBlur  = 0.0,
    sky      = {},
    rotation = quaternion(x=0.0, y=0.0, z=0.0, w=1.0),
}

/** @brief Default ambient light: black, no ambient map. */
ENV_AMBIENT_BASE :: EnvAmbient {
    color  = rl.BLACK,
    energy = 1.0,
    _map   = {},
}

/** @brief Default SSAO settings, disabled. */
ENV_SSAO_BASE :: EnvSSAO {
    sliceCount       = 4,
    stepCount        = 3,
    radius           = 1.0,
    thinCompensation = 0.0,
    intensity        = 1.0,
    power            = 1.0,
    denoisePasses    = 2,
    enabled          = false,
}

/** @brief Default SSGI settings, disabled. */
ENV_SSGI_BASE :: EnvSSGI {
    sliceCount      = 4,
    edgeFade        = 0.1,
    distanceFalloff = 1.0,
    normalRejection = 0.0,
    intensity       = 1.0,
    aoIntensity     = 1.0,
    aoPower         = 1.0,
    blurPasses      = 4,
    enabled         = false,
}

/** @brief Default SSR settings, disabled. */
ENV_SSR_BASE :: EnvSSR {
    maxIterations = 64,
    thickness     = 0.5,
    edgeFade      = 0.25,
    enabled       = false,
}

/** @brief Default fog settings, disabled. */
ENV_FOG_BASE :: EnvFog {
    mode      = .DISABLED,
    color     = rl.WHITE,
    start     = 1.0,
    end       = 50.0,
    density   = 0.05,
    skyAffect = 0.5,
}

/** @brief Default volumetric fog settings, disabled. */
ENV_VOLUMETRIC_FOG_BASE :: EnvVolumetricFog {
    scatteringDensity = 0.01,
    absorptionDensity = 0.03,
    scatteringColor   = rl.WHITE,
    anisotropy        = 0.5,
    emissionColor     = rl.WHITE,
    emissionEnergy    = 0.0,
    skyAffect         = 0.5,
    length            = 50.0,
    stepSize          = 1.0,
    enabled           = false,
}

/** @brief Default depth of field settings, disabled. */
ENV_DOF_BASE :: EnvDoF {
    mode        = .DISABLED,
    focusPoint  = 10.0,
    focusScale  = 1.0,
    nearScale   = 1.0,
    maxBlurSize = 20.0,
}

/** @brief Default bloom settings, disabled. */
ENV_BLOOM_BASE :: EnvBloom {
    mode          = .DISABLED,
    intensity     = 0.25,
    radius        = 0.25,
    scatter       = 0.5,
    threshold     = 0.0,
    softThreshold = 0.5,
}

/** @brief Default auto exposure settings, disabled. */
ENV_AUTO_EXPOSURE_BASE :: EnvAutoExposure {
    minEV                = -1.0,
    maxEV                = 1.0,
    exposureCompensation = 0.0,
    adaptationToBright   = 0.5,
    adaptationToDark     = 1.0,
    enabled              = false,
}

/** @brief Default tone mapping: linear, exposure 1. */
ENV_TONEMAP_BASE :: EnvTonemap {
    mode     = .LINEAR,
    exposure = 1.0,
    white    = 1.0,
}

/** @brief Default color grading: neutral. */
ENV_COLOR_GRADING_BASE :: EnvColorGrading {
    brightness = 1.0,
    contrast   = 1.0,
    saturation = 1.0,
}

/**
 * @brief Default environment configuration.
 *
 * Every effect at its default value, used by new viewports.
 * Use this as a starting point for custom configurations.
 */
ENVIRONMENT_BASE :: Environment {
    background    = ENV_BACKGROUND_BASE,
    ambient       = ENV_AMBIENT_BASE,
    ssao          = ENV_SSAO_BASE,
    ssgi          = ENV_SSGI_BASE,
    ssr           = ENV_SSR_BASE,
    fog           = ENV_FOG_BASE,
    volumetricFog = ENV_VOLUMETRIC_FOG_BASE,
    dof           = ENV_DOF_BASE,
    bloom         = ENV_BLOOM_BASE,
    autoExposure  = ENV_AUTO_EXPOSURE_BASE,
    tonemap       = ENV_TONEMAP_BASE,
    colorGrading  = ENV_COLOR_GRADING_BASE,
}
