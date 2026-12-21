/* r3d_probe.odin -- R3D Probe Module.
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
 * @brief How the capture of a probe is updated when it is pushed.
 *
 * Whatever the mode, a probe that was never captured is entirely captured first.
 */
ProbeUpdate :: enum u32 {
    NONE   = 0, ///< Keeps the last capture.
    FULL   = 1, ///< Captures everything during this frame.
    SLICED = 2, ///< Spreads the capture over several frames, one face per frame. Once started, it goes on by itself as long as the probe is pushed.
}

/**
 * @brief Captures the light around a point, used as ambient light and reflections inside a box.
 *
 * The box should match the room or the area seen by the probe. Where several boxes overlap
 * the smallest one takes over, so a large probe can cover what is left by more precise ones.
 * Elsewhere, the ambient light of the environment is used.
 */
Probe :: struct {
    flags:         AmbientFlags,  ///< Captured components, set by LoadProbe() (read only)
    handle:        u32,           ///< Internal probe handle (read only)
    position:      rl.Vector3,    ///< Center of the box, in world space
    rotation:      rl.Quaternion, ///< Orientation of the box (default: identity)
    size:          rl.Vector3,    ///< Full size of the box
    captureOffset: rl.Vector3,    ///< Offset from the center to the captured point, in the space of the box (default: zero)
    blend:         f32,           ///< Distance over which the light fades outside of the box (default: 0.5)
    energy:        f32,           ///< Brightness of the light given to the scene, ignored by the captures (default: 1.0)
    nearPlane:     f32,           ///< Nearest distance seen by the capture (default: 0.05)
    farPlane:      f32,           ///< Farthest distance seen by the capture (default: 1000.0)
    cullMask:      Layer,         ///< Layers visible to the capture (default: LAYER_ALL)
    bounces:       i32,           ///< Number of light bounces, each one costs a capture (default: 1)
    boxProjection: bool,          ///< Projects the reflections on the box, so that they match the walls of a room (default: true)
    interior:      bool,          ///< Leaves the background and the ambient map out of the capture (default: false)
    shadows:       bool,          ///< Includes the shadows in the capture (default: true)
}

@(default_calling_convention="c", link_prefix="R3D_")
foreign lib {
    /**
     * @brief Loads a probe, see Probe for the default values of its other settings.
     *
     * @param flags What the probe captures, a single capture is used for both components.
     * @param position Center of the box, in world space.
     * @param size Full size of the box.
     * @return An invalid probe on failure, see R3D_IsProbeValid(). Probes and ambient maps
     *         share the same limits: 1024 with illumination, 42 with reflections.
     */
    LoadProbe :: proc(flags: AmbientFlags, position: rl.Vector3, size: rl.Vector3) -> Probe ---

    /**
     * @brief Unloads a probe and its captured data.
     */
    UnloadProbe :: proc(probe: Probe) ---

    /**
     * @brief Returns whether the probe is loaded.
     */
    IsProbeValid :: proc(probe: Probe) -> bool ---
}
