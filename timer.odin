package test

import "core:fmt"
import "core:os"
import "core:mem"
import "core:strconv"
// import "core:sys/windows"  <-- REMOVE THIS to avoid the conflict
import rl "vendor:raylib"

// --- Manual Win32 Definitions ---
// We define only what we need to avoid pulling in 'CloseWindow' from user32.lib
foreign import user32 "system:user32.lib"

foreign user32 {
    SetWindowPos :: proc(
        hWnd: rawptr, 
        hWndInsertAfter: rawptr, 
        X, Y, cx, cy: i32, 
        uFlags: u32
    ) -> i32 ---
}

// Win32 Constants
HWND_TOPMOST   : rawptr : cast(rawptr)uintptr(-1)
SWP_SHOWWINDOW : u32    : 0x0040
// --------------------------------

print :: fmt.println
printf :: fmt.printf

DEBUG_MODE :: true

main :: proc() {

    when DEBUG_MODE {
        // tracking allocator
        track: mem.Tracking_Allocator
        mem.tracking_allocator_init(&track, context.allocator)
        context.allocator = mem.tracking_allocator(&track)

        defer {
            if len(track.allocation_map) > 0 {
                fmt.eprintf(
                    "=== %v allocations not freed: context.allocator ===\n",
                    len(track.allocation_map),
                )
                for _, entry in track.allocation_map {
                    fmt.eprintf("- %v bytes @ %v\n", entry.size, entry.location)
                }
            }
            if len(track.bad_free_array) > 0 {
                fmt.eprintf(
                    "=== %v incorrect frees: context.allocator ===\n",
                    len(track.bad_free_array),
                )
                for entry in track.bad_free_array {
                    fmt.eprintf("- %p @ %v\n", entry.memory, entry.location)
                }
            }
            mem.tracking_allocator_destroy(&track)
        }

        // tracking temp_allocator
        track_temp: mem.Tracking_Allocator
        mem.tracking_allocator_init(&track_temp, context.temp_allocator)
        context.temp_allocator = mem.tracking_allocator(&track_temp)

        defer {
            if len(track_temp.allocation_map) > 0 {
                fmt.eprintf(
                    "=== %v allocations not freed: context.temp_allocator ===\n",
                    len(track_temp.allocation_map),
                )
                for _, entry in track_temp.allocation_map {
                    fmt.eprintf("- %v bytes @ %v\n", entry.size, entry.location)
                }
            }
            if len(track_temp.bad_free_array) > 0 {
                fmt.eprintf(
                    "=== %v incorrect frees: context.temp_allocator ===\n",
                    len(track_temp.bad_free_array),
                )
                for entry in track_temp.bad_free_array {
                    fmt.eprintf("- %p @ %v\n", entry.memory, entry.location)
                }
            }
            mem.tracking_allocator_destroy(&track_temp)
        }
    }

    print("Hello from Odin!")

    win_width  : i32 = 400
    win_height : i32 = 200
    
    rl.InitWindow(win_width, win_height, "Timer")
    rl.SetTargetFPS(60)

    // --- WINDOW SETUP ---
    hwnd := rl.GetWindowHandle() // Returns rawptr, which matches our manual def
    
    screen_width := rl.GetMonitorWidth(0)
    
    // Calculate position (Top Right)
    x := screen_width - win_width
    y : i32 = 0

    SetWindowPos(
        hwnd, 
        HWND_TOPMOST, 
        x, y, // positions used here
        win_width, win_height,
        SWP_SHOWWINDOW
    )
    // --------------------

    // ----------------------------------------------------------------------------------
    // --- CHANGE 1: Load the custom font ---
    // We load it at size 64 so it looks crisp even if we scale it down slightly.
    // Ensure the string (e.g. "jungle.ttf") matches your actual filename path exactly.
    font := rl.LoadFontEx("fonts/JungleAdventurer.ttf", 64, nil, 0) 
    
    // Always define a filter style (Bilinear makes it smooth when scaling)
    rl.SetTextureFilter(font.texture, .BILINEAR) 

    // Make sure to unload the font when the program closes
    defer rl.UnloadFont(font) 
    // ----------------------------------------------------------------------------------

    minutes := 2
    if len(os.args) > 1 {
        val, ok := strconv.parse_int(os.args[1])
        if ok {
            minutes = val
        }
    }
    remaining := f32(minutes * 60)

    for !rl.WindowShouldClose() {
        dt := rl.GetFrameTime()
        if remaining > 0 {
            remaining -= dt
        }

        rl.BeginDrawing()
        rl.ClearBackground(rl.BLACK)

        secs := int(remaining)
        mins := secs / 60
        sec  := secs % 60
        
        // Use ctprintf for easy C-String formatting without leaks
        cstr := fmt.ctprintf("%02d:%02d", mins, sec)

        // ----------------------------------------------------------------------------------
        // --- CHANGE 2: Measure text using the custom font ---
        target_size : f32 = 50.0 // Desired font size on screen
        spacing     : f32 = 2.0  // Space between letters
        
        // MeasureTextEx returns a Vector2 (x, y)
        text_size_vec := rl.MeasureTextEx(font, cstr, target_size, spacing)
        // ----------------------------------------------------------------------------------

        // draw text to screen
        font_size : i32 = 40
        text_width := rl.MeasureText(cstr, font_size)

        // Center horizontally and vertically
        // _x := (win_width - text_width) / 2  // 156
        // _y :=(win_height / 2) - font_size   // 60

        _x := (win_width - i32(text_size_vec[0])) / 2
        _y := (win_height / 2) - i32(text_size_vec[1])

        // original text: uses deafult font in raylib
        // rl.DrawText(cstr, _x, _y, font_size, rl.RAYWHITE)

        // ----------------------------------------------------------------------------------
        // --- CHANGE 3: Draw using DrawTextEx ---
        // Takes: Font, Text, Position(Vector2), Size, Spacing, Color
        rl.DrawTextEx(font, cstr, {f32(_x), f32(_y)}, target_size, spacing, rl.RAYWHITE)
        // ----------------------------------------------------------------------------------

        rl.EndDrawing()
 
        free_all(context.temp_allocator)
    }

    rl.CloseWindow()
}

// Type into Terminal:
// odin build . -file -subsystem:windows -out:my_timer.exe -o:speed
