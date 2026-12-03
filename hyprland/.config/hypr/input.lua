-- Zgodnie z instrukcją Omarchy: tu tylko osobiste nadpisania wejścia.
-- Szablon (komentarze) z upstream: config/hypr/input.lua.

-- Keyboard layout and options.
-- See https://wiki.hypr.land/Configuring/Basics/Variables/#input
hl.config({
  input = {
    -- Caps Lock zamienia się miejscami z Escape.
    -- Nadpisuje domyślne kb_options Omarchy ("omarchy:shift_caps_compose"),
    -- więc Shift+Caps przestaje być compose — celowo.
    kb_options = "caps:swapescape",
  },
})

-- Kolejne przykłady z szablonu Omarchy:
-- hl.config({
--   input = {
--     -- Use multiple keyboard layouts and switch between them with Left Alt + Right Alt.
--     kb_layout = "us,dk,eu",
--     kb_variant = "intl",
--
--     -- Change speed of keyboard repeat.
--     repeat_rate = 40,
--     repeat_delay = 250,
--
--     -- Start with numlock on by default.
--     numlock_by_default = true,
--
--     -- Increase sensitivity for mouse/trackpad (default: 0).
--     sensitivity = 0.35,
--
--     -- Turn off mouse acceleration (default: adaptive).
--     accel_profile = "flat",
--
--     touchpad = {
--       natural_scroll = true,
--       clickfinger_behavior = true,
--       scroll_factor = 0.4,
--       disable_while_typing = false,
--       drag_3fg = 1,
--       tap_and_drag = false,
--     },
--   },
-- })
