/* r3d_lighting.odin -- R3D Lighting Module.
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
 * @brief Types of lights supported by the rendering engine.
 *
 * Each light type has different behaviors and use cases.
 */
LightType :: enum u32 {
    DIR        = 0, ///< Directional light, affects the entire scene with parallel rays.
    SPOT       = 1, ///< Spot light, emits light in a cone shape.
    OMNI       = 2, ///< Omni light, emits light in all directions from a single point.
    TYPE_COUNT = 3,
}

/**
 * @brief Describes a light source.
 */
Light :: struct {
    position:    rl.Vector3,   ///< Light position (spot/omni)
    direction:   rl.Vector3,   ///< Light direction (spot/dir)
    color:       rl.Color,     ///< Light color
    energy:      f32,       ///< Light intensity/brightness multiplier
    specular:    f32,       ///< Specular reflection intensity multiplier
    range:       f32,       ///< Maximum distance (spot/omni)
    falloff:     f32,       ///< Distance falloff factor (spot/omni)
    innerCutOff: f32,       ///< Spot light inner cutoff angle (degrees)
    outerCutOff: f32,       ///< Spot light outer cutoff angle (degrees)
    fogEnergy:   f32,       ///< Volumetric fog energy multiplier
    type:        LightType, ///< Light type (directional/spot/omni)
}

/**
 * @brief Represents an allocated shadow map for a light.
 */
ShadowMap :: struct {
    handle:    u32,       ///< Internal shadow map handle (read only)
    size:      i32,       ///< Size of the map in pixels, per face for omni lights (read only)
    softness:  f32,       ///< Blur radius of the shadow edges, in world units (default: 0.03)
    opacity:   f32,       ///< Shadow opacity factor (default: 1.0)
    depthBias: f32,       ///< Constant depth bias, in world units
    slopeBias: f32,       ///< Depth bias added on surfaces at grazing angles to the light, in world units
    cullMask:  Layer,     ///< Layers considered when culling shadow casters for this map
    type:      LightType, ///< Light type this shadow map was allocated for
}

@(default_calling_convention="c", link_prefix="R3D_")
foreign lib {
    /**
     * @brief Creates a directional light.
     */
    CreateDirLight :: proc(dir: rl.Vector3, color: rl.Color, energy: f32) -> Light ---

    /**
     * @brief Creates a spot light, with default inner/outer cutoff angles of 22.5/45 degrees.
     */
    CreateSpotLight :: proc(pos: rl.Vector3, dir: rl.Vector3, range: f32, color: rl.Color, energy: f32) -> Light ---

    /**
     * @brief Creates an omnidirectional (point) light.
     */
    CreateOmniLight :: proc(pos: rl.Vector3, range: f32, color: rl.Color, energy: f32) -> Light ---

    /**
     * @brief Loads a shadow map for a type of light.
     *
     * Shadow maps share texture pages, see R3D_HINT_SHADOW_PAGE_SIZE. Good starting points are
     * 4096 for directional lights, 2048 for spots, and 1024 for omni lights which use six faces.
     *
     * @param type Type of the lights it will be pushed with, see R3D_PushLightEx().
     * @param size Size in pixels, per face for omni lights. Rounded up to a power of two.
     * @return An invalid shadow map on failure (size not in the range of a page, or no more room),
     *         see R3D_IsShadowMapValid().
     */
    LoadShadowMap :: proc(type: LightType, size: i32) -> ShadowMap ---

    /**
     * @brief Unloads a shadow map.
     */
    UnloadShadowMap :: proc(shadowMap: ShadowMap) ---

    /**
     * @brief Returns whether the shadow map is loaded.
     */
    IsShadowMapValid :: proc(shadowMap: ShadowMap) -> bool ---

    /**
     * @brief Draws the area of influence of the light in 3D space.
     *
     * This function visualizes the area affected by a light in 3D space.
     * It draws the light's influence, such as the cone for spotlights or the volume for omni-lights.
     * This function is only relevant for spotlights and omni-lights.
     *
     * @note This function should be called while using the default 3D rendering mode of raylib,
     *       not with r3d's rendering mode. It uses raylib's 3D drawing functions to render the light's shape.
     *
     * @param light The light to visualize (see R3D_Light).
     */
    DrawLightDebug :: proc(light: Light) ---
}

