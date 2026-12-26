# Настройки dmgbuild для dist/lanCast.dmg (см. scripts/build.sh).
app = defines["app"]  # noqa: F821
readme = defines["readme"]  # noqa: F821
format = "UDZO"
filesystem = "HFS+"
files = [app, readme]
symlinks = {"Программы": "/Applications"}
icon = defines["volicon"]  # noqa: F821
background = "builtin-arrow"
window_rect = ((200, 120), (640, 420))
default_view = "icon-view"
show_status_bar = show_tab_view = show_toolbar = show_pathbar = show_sidebar = False
arrange_by = None
icon_size = 112
text_size = 13
icon_locations = {"lanCast.app": (140, 120), "Программы": (500, 120), "Как установить.txt": (320, 290)}
