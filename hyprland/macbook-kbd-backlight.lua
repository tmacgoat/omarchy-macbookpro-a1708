-- MacBook keyboard backlight keys (F5 / F6)
-- Add these lines to ~/.config/hypr/bindings.lua
o.bind("XF86KbdBrightnessUp", "Keyboard brightness up", "brightnessctl -d 'spi::kbd_backlight' set +10%", { locked = true, repeating = true })
o.bind("XF86KbdBrightnessDown", "Keyboard brightness down", "brightnessctl -d 'spi::kbd_backlight' set 10%-", { locked = true, repeating = true })
