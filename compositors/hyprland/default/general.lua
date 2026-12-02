-- █░░ █▀▀█ █░░█ █▀▀█ █░░█ ▀▀█▀▀ █▀▀
-- █░░ █▄▄█ █▄▄█ █░░█ █░░█ ░░█░░ ▀▀█
-- ▀▀▀ ▀░░▀ ▄▄▄█ ▀▀▀▀ ░▀▀▀ ░░▀░░ ▀▀▀
-- See:
-- https://wiki.hyprland.org/Configuring/Dwindle-Layout/
-- https://wiki.hyprland.org/Configuring/Master-Layout/

hl.config({
    dwindle = {
        preserve_split = true,
    },
    master = {
        new_status = "master",
    },
    general = {
        layout = "dwindle",
    },

    -- █▀▄▀█  ▀  █▀▀ █▀▀
    -- █ ▀ █ ▀█▀ ▀▀█ █
    -- ▀   ▀ ▀▀▀ ▀▀▀ ▀▀▀
    -- See https://wiki.hyprland.org/Configuring/Variables/
    misc = {
        vrr = 0,
        disable_hyprland_logo = true,
        disable_splash_rendering = true,
        force_default_wallpaper = 0,
        anr_missed_pings = 5,
        allow_session_lock_restore = true,
        mouse_move_enables_dpms = true,
        key_press_enables_dpms = true,
    },
    xwayland = {
        force_zero_scaling = true,
    },
    cursor = {
        no_hardware_cursors = (_G.SELION_GPU_NO_HW_CURSOR == true),
        use_cpu_buffer = 2,
        enable_hyprcursor = false,
        warp_on_change_workspace = true,
    },
    render = {
        -- Keep desktop sRGB CM intact while blocking fullscreen HDR/OSD/KMS-bypass switches
        direct_scanout = 0,
        cm_auto_hdr = 0,
        send_content_type = false,
        non_shader_cm = 0,
    },
})

hl.env("XCURSOR_THEME", "Windows-11M-Dark")
hl.env("XCURSOR_SIZE", "32")
hl.env("HYPRCURSOR_THEME", "Windows-11M-Dark")
hl.env("HYPRCURSOR_SIZE", "32")
hl.exec_cmd("hyprctl setcursor Windows-11M-Dark 32")
