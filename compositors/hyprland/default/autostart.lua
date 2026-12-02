--  █    █▀▀█ █  █ █▀▀▄ █▀▀ █  █
--  █    █▄▄█ █  █ █  █ █   █▀▀█
--  █▄▄█ ▀  ▀  ▀▀▀ ▀  ▀ ▀▀▀ ▀  ▀
-- See https://wiki.hyprland.org/Configuring/Keywords/

hl.on("hyprland.start", function()
    -- Selion desktop shell & daemon
    hl.exec_cmd("serpantinumd start")
end)
