// common.odin -- Small helpers shared by the r3d examples.
package common

import "core:fmt"
import "core:math"
import rl "vendor:raylib"

// ========================================
// SETTINGS PANEL
// ========================================

UI_WIDTH       :: 290
UI_ROW         :: 20
UI_MARGIN      :: 10
UI_LABEL_WIDTH :: 110

@(private)
Capture :: enum { NONE, PANEL, SCENE }

@(private)
ui: struct {
    bounds:  rl.Rectangle,
    y:       f32,
    height:  f32,
    capture: Capture,
    styled:  bool,
}

@(private)
ui_is_mouse_over :: proc() -> bool {
    return rl.CheckCollisionPointRec(rl.GetMousePosition(), ui.bounds)
}

@(private)
ui_update_capture :: proc() -> Capture {
    down := rl.IsMouseButtonDown(.LEFT) || rl.IsMouseButtonDown(.RIGHT) || rl.IsMouseButtonDown(.MIDDLE)

    if !down do ui.capture = .NONE
    else if ui.capture == .NONE do ui.capture = ui_is_mouse_over() ? .PANEL : .SCENE

    return ui.capture
}

ui_scene_has_mouse :: proc() -> bool {
    capture := ui_update_capture()
    return capture == .SCENE || (capture == .NONE && !ui_is_mouse_over())
}

@(private)
ui_setup_style :: proc() {
    style :: proc(property: rl.GuiControlProperty, color: u32) {
        rl.GuiSetStyle(.DEFAULT, i32(property), transmute(i32)color)
    }
    style(.BORDER_COLOR_NORMAL, 0x5a5f6aff)
    style(.BASE_COLOR_NORMAL, 0x2a2d34ff)
    style(.TEXT_COLOR_NORMAL, 0xd0d4dcff)
    style(.BORDER_COLOR_FOCUSED, 0x8ab4f8ff)
    style(.BASE_COLOR_FOCUSED, 0x343844ff)
    style(.TEXT_COLOR_FOCUSED, 0xffffffff)
    style(.BORDER_COLOR_PRESSED, 0x8ab4f8ff)
    style(.BASE_COLOR_PRESSED, 0x4a6fa5ff)
    style(.TEXT_COLOR_PRESSED, 0xffffffff)
    style(.BORDER_COLOR_DISABLED, 0x3a3d44ff)
    style(.BASE_COLOR_DISABLED, 0x24262bff)
    style(.TEXT_COLOR_DISABLED, 0x6a6e78ff)
    rl.GuiSetStyle(.DEFAULT, i32(rl.GuiDefaultProperty.LINE_COLOR), transmute(i32)u32(0x8ab4f8ff))
    rl.GuiSetStyle(.DEFAULT, i32(rl.GuiDefaultProperty.BACKGROUND_COLOR), transmute(i32)u32(0x1e2026ff))
    ui.styled = true
}

@(private)
ui_next_row :: proc(height: f32) -> rl.Rectangle {
    row := rl.Rectangle{ui.bounds.x + UI_MARGIN, ui.y, ui.bounds.width - 2 * UI_MARGIN, height}
    ui.y += height + 4
    return row
}

ui_begin :: proc(title: cstring) {
    if !ui.styled do ui_setup_style()

    ui.bounds = {10, 10, UI_WIDTH, ui.height}
    if ui.height > 0 do rl.DrawRectangleRounded(ui.bounds, 0.03, 8, rl.Fade({20, 22, 28, 255}, 0.85))

    ui.y = ui.bounds.y + UI_MARGIN
    if title != nil do rl.GuiLabel(ui_next_row(UI_ROW), title)

    if ui_update_capture() == .SCENE do rl.GuiLock()
}

ui_end :: proc() {
    rl.GuiLabel(ui_next_row(UI_ROW), fmt.ctprintf("%d FPS - %.2f ms", rl.GetFPS(), 1000 * rl.GetFrameTime()))
    ui.height = ui.y - ui.bounds.y + UI_MARGIN - 4
    rl.GuiUnlock()
}

ui_section :: proc(title: cstring) {
    ui.y += 4
    rl.GuiLine(ui_next_row(UI_ROW), title)
}

ui_text :: proc(text: cstring) {
    rl.GuiLabel(ui_next_row(UI_ROW), text)
}

ui_toggle :: proc(label: cstring, value: ^bool) -> bool {
    before := value^
    row := ui_next_row(UI_ROW)
    rl.GuiCheckBox({row.x, row.y + 3, 14, 14}, label, value)
    return value^ != before
}

@(private)
ui_slider_row :: proc(label, text: cstring, value: ^f32, min, max: f32) {
    row := ui_next_row(UI_ROW)
    rl.GuiLabel({row.x, row.y, UI_LABEL_WIDTH, row.height}, label)
    bar := rl.Rectangle{row.x + UI_LABEL_WIDTH, row.y + 3, row.width - UI_LABEL_WIDTH - 45, row.height - 6}
    rl.GuiSlider(bar, nil, text, value, min, max)
}

ui_slider :: proc(label: cstring, value: ^f32, min, max: f32) -> bool {
    before := value^
    ui_slider_row(label, fmt.ctprintf("%.2f", value^), value, min, max)
    return value^ != before
}

ui_slider_int :: proc(label: cstring, value: ^i32, min, max: i32) -> bool {
    before := value^
    f := f32(value^)
    ui_slider_row(label, fmt.ctprintf("%d", value^), &f, f32(min), f32(max))
    value^ = i32(f + 0.5)
    return value^ != before
}

// Works with any enum, its values must be the item indices
ui_combo :: proc(label: cstring, active: ^$T, items: cstring) -> bool {
    before := active^
    index := i32(active^)
    row := ui_next_row(UI_ROW)
    rl.GuiLabel({row.x, row.y, UI_LABEL_WIDTH, row.height}, label)
    rl.GuiComboBox({row.x + UI_LABEL_WIDTH, row.y, row.width - UI_LABEL_WIDTH, row.height}, items, &index)
    active^ = T(index)
    return active^ != before
}

ui_hint :: proc(text: cstring) {
    width := rl.MeasureText(text, 20)
    x := (rl.GetScreenWidth() - width) / 2
    y := rl.GetScreenHeight() - 34
    rl.DrawRectangle(x - 10, y - 5, width + 20, 30, rl.Fade(rl.BLACK, 0.5))
    rl.DrawText(text, x, y, 20, rl.RAYWHITE)
}

// ========================================
// ORBIT CAMERA
// ========================================

Orbit_Camera :: struct {
    target:       rl.Vector3,
    distance:     f32,
    yaw:          f32, // Degrees around the vertical axis
    pitch:        f32, // Degrees above the horizon
    auto_speed:   f32, // Degrees per second when idle
    max_distance: f32, // Zoom limit, 0 for the default
}

orbit_camera_update :: proc(orbit: ^Orbit_Camera) -> rl.Camera3D {
    scene_mouse := ui_scene_has_mouse()
    dragging := rl.IsMouseButtonDown(.LEFT) && scene_mouse

    if dragging {
        delta := rl.GetMouseDelta()
        orbit.yaw -= delta.x * 0.3
        orbit.pitch = clamp(orbit.pitch + delta.y * 0.3, -10, 85)
    } else {
        orbit.yaw += orbit.auto_speed * rl.GetFrameTime()
    }

    if scene_mouse {
        max_distance := orbit.max_distance > 0 ? orbit.max_distance : 500
        orbit.distance = clamp(orbit.distance * (1 - 0.1 * rl.GetMouseWheelMove()), 0.5, max_distance)
    }

    yaw := orbit.yaw * rl.DEG2RAD
    pitch := orbit.pitch * rl.DEG2RAD

    offset := rl.Vector3{
        orbit.distance * math.cos(pitch) * math.sin(yaw),
        orbit.distance * math.sin(pitch),
        orbit.distance * math.cos(pitch) * math.cos(yaw),
    }

    return {
        position   = orbit.target + offset,
        target     = orbit.target,
        up         = {0, 1, 0},
        fovy       = 60,
        projection = .PERSPECTIVE,
    }
}

// ========================================
// FLY CAMERA
// ========================================

fly_camera_update :: proc(camera: ^rl.Camera3D, speed: f32) {
    if rl.IsMouseButtonPressed(.RIGHT) && ui_scene_has_mouse() do rl.DisableCursor()
    if rl.IsMouseButtonReleased(.RIGHT) do rl.EnableCursor()

    if !rl.IsCursorHidden() do return

    step := speed * rl.GetFrameTime() * (rl.IsKeyDown(.LEFT_SHIFT) ? 3 : 1)
    look := rl.GetMouseDelta() * 0.1

    axis :: proc(positive, negative: rl.KeyboardKey) -> f32 {
        return f32(int(rl.IsKeyDown(positive))) - f32(int(rl.IsKeyDown(negative)))
    }

    movement := rl.Vector3{axis(.W, .S) * step, axis(.D, .A) * step, axis(.E, .Q) * step}
    rl.UpdateCameraPro(camera, movement, {look.x, look.y, 0}, 0)
}
