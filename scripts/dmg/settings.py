# dmgbuild settings for Koru.dmg: the app, a link to Applications and a branded background.
# Used by scripts/dmg/build-dmg.sh:
#   dmgbuild -s scripts/dmg/settings.py -D app=PATH -D background=PATH "Koru" Koru.dmg
# dmgbuild writes the Finder layout (.DS_Store) itself, so it runs headless: no Finder, no AppleScript.
# The window is 660 x 420 points; background.svg draws the arrow between the two icon positions.
import os.path

defines = globals()["defines"]  # dmgbuild runs this file with `defines` (the -D values) set
app = defines["app"]
app_name = os.path.basename(app)

format = "ULFO"  # LZFSE: smaller than zlib, opens on every macOS Koru supports
files = [app]
symlinks = {"Applications": "/Applications"}
hide_extensions = [app_name]

volume_icon = os.path.join(app, "Contents", "Resources", "AppIcon.icns")
if os.path.exists(volume_icon):
    icon = volume_icon

background = defines["background"]
window_rect = ((200, 160), (660, 420))
default_view = "icon-view"
show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False
show_icon_preview = False
arrange_by = None
icon_size = 128
text_size = 13
icon_locations = {
    app_name: (180, 210),
    "Applications": (480, 210),
}
