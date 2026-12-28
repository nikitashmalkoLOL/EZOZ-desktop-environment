project('ezoz-mini', 'vala', 'c', version: '0.1')

scanner = find_program('wayland-scanner')
xml = dependency('wlr-protocols').get_variable('pkgdatadir') / 'unstable/wlr-foreign-toplevel-management-unstable-v1.xml'
header = custom_target('toplevel-header', input: xml, output: 'toplevel-client.h',
  command: [scanner, 'client-header', '@INPUT@', '@OUTPUT@'])
code = custom_target('toplevel-code', input: xml, output: 'toplevel-protocol.c',
  command: [scanner, 'private-code', '@INPUT@', '@OUTPUT@'])

executable('ezoz-shell', 'src/main.vala', 'src/net.vala', 'src/tasks.c', 'src/tasks.vapi', header, code,
  include_directories: include_directories('src'),
  dependencies: [
    dependency('gtk4-layer-shell-0'),
    dependency('gtk4'),
    dependency('gtk4-wayland'),
    dependency('wayland-client'),
  ],
  install: true)

install_data('data/ezoz-session', install_dir: get_option('bindir'), install_mode: 'rwxr-xr-x')
install_data('data/ezoz-mini.desktop', install_dir: get_option('datadir') / 'wayland-sessions')
install_data('data/rc.xml', 'data/autostart', install_dir: get_option('datadir') / 'ezoz-mini')

install_data('data/ezoz-settings.desktop', 'data/ezoz-files.desktop', install_dir: get_option('datadir') / 'applications')
install_data('data/ezoz-settings.png', 'data/ezoz-files.png', install_dir: get_option('datadir') / 'icons/hicolor/64x64/apps')


executable('ezoz-apps', 'src/apps.vala',
  dependencies: [dependency('gtk4'), dependency('vte-2.91-gtk4')], install: true)
install_data('data/org.ezoz.Player.desktop', 'data/org.ezoz.Photos.desktop', 'data/org.ezoz.Editor.desktop', 'data/org.ezoz.Terminal.desktop', install_dir: get_option('datadir') / 'applications')
install_data('data/ezoz-player.png', 'data/ezoz-photos.png', 'data/ezoz-editor.png', 'data/ezoz-terminal.png', install_dir: get_option('datadir') / 'icons/hicolor/64x64/apps')
install_data('data/ezoz-mimeapps.list', install_dir: get_option('datadir') / 'applications')

import('gnome').post_install(gtk_update_icon_cache: true)
