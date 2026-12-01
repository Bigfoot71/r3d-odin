# r3d-odin

<img align="left" src="https://github.com/Bigfoot71/r3d/blob/master/logo.png" width="100" hspace="20">
<br>
Odin binding for <a href="https://github.com/Bigfoot71/r3d">r3d</a>, a library that extends <a href="https://www.raylib.com/">raylib</a>'s 3D capabilities with rendering, lighting, kinematics, mesh utilities, and more.
<br clear="left">

## Overview

This repository provides a complete Odin binding for `r3d`.

Feel free to open an issue to describe any problems you run into, pull requests are welcome too.

> [!NOTE]
> Examples in this repository are manually adapted. Skyboxes have been converted to PNG for compatibility with standard raylib builds, so visuals may be slightly simplified compared to the original `r3d` examples.

## Getting Started

- Include the `r3d` directory in your Odin project.
- Run your Odin project as usual.

```odin
package main

import rl "vendor:raylib"
import "r3d"

main :: proc() {
    rl.InitWindow(800, 600, "r3d quick start")
    defer rl.CloseWindow()
    rl.SetTargetFPS(60)

    r3d.Init()
    defer r3d.Close()

    // Create scene objects
    mesh := r3d.GenMeshSphere(1.0, 16, 32)
    defer r3d.UnloadMesh(mesh)

    // Setup lighting
    light := r3d.CreateDirLight({-1, -1, -1}, rl.WHITE, 4.0)

    // Camera setup
    camera := rl.Camera3D{
        position   = {3, 3, 3},
        target     = {0, 0, 0},
        up         = {0, 1, 0},
        fovy       = 60.0,
        projection = .PERSPECTIVE,
    }

    // Main loop
    for !rl.WindowShouldClose() {
        rl.UpdateCamera(&camera, .ORBITAL)
        rl.BeginDrawing()
        r3d.Begin(camera)
        r3d.PushLight(light)
        r3d.DrawMesh(mesh, r3d.MATERIAL_BASE, {}, 1.0)
        r3d.End()
        rl.EndDrawing()
    }
}
```

---

## License

Licensed under the **Zlib License** - see [LICENSE](LICENSE) for details.
