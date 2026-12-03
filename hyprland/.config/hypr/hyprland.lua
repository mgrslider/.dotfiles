-- Hyprland pod Omarchy (quattro) — własny entry point.
-- Nadpisuje oryginalny ~/.config/hypr/hyprland.lua, więc musi załadować
-- wszystko, co ładuje domyślny, żeby Omarchy dalej działał.

-- Bootstrap Omarchy trzyma path setup poza tym plikiem.
dofile((os.getenv("OMARCHY_PATH") or "/usr/share/omarchy") .. "/default/hypr/bootstrap.lua")

-- Domyślne ustawienia Omarchy (bindings, gesty, look'n'feel itd.).
require("default.hypr.omarchy")

-- Własne nadpisania z plików użytkownika (dostarcza je Omarchy).
require("hypr.monitors")
require("hypr.input")
require("hypr.bindings")
require("hypr.looknfeel")
require("hypr.autostart")

-- Dynamiczne przełączniki Omarchy.
require("default.hypr.toggles")

-- ===================== WŁASNE NADPISANIA =====================
-- (ładowane po defaults, więc wygrywają z ustawieniami Omarchy)
-- Caps Lock zamienia się miejscami z Escape.
-- Nadpisuje domyślne kb_options Omarchy ("omarchy:shift_caps_compose"),
-- więc Shift+Caps przestaje być compose — celowo.
hl.config({
  input = {
    kb_options = "caps:swapescape",
  },
})
