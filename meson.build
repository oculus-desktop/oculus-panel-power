project(
    'power',
    'vala', 'c',
    version: '27.0',
    meson_version: '>=0.58.0'
)

gettext_name = 'com.oculusdesktop.panel.' + meson.project_name()
gnome = import('gnome')
i18n = import('i18n')

prefix = get_option('prefix')
datadir = prefix / get_option('datadir')
libdir = prefix / get_option('libdir')

add_global_arguments('-DGETTEXT_PACKAGE="@0@"'.format(gettext_name), language:'c')
add_project_arguments(['--vapidir', meson.current_source_dir() / 'vapi'], language: 'vala')
add_project_arguments('-DG_LOG_DOMAIN="io.elementary.panel.power"', language:'c')


indicator_resources = gnome.compile_resources (
    'indicator_resources',
    'data' / 'icons.gresource.xml',
    source_dir: 'data'
)

subdir('data')
subdir('po')
subdir('src')

gnome.post_install(glib_compile_schemas: true)

# The indicator's own sources, built into a program that runs it against fake services
test_program = executable(
    'test-indicator',
    files, indicator_resources, config_in,
    files('tests' / 'indicator-test.vala', 'tests' / 'Stall.vala', 'tests' / 'speed-test.vala'),
    dependencies: [dependencies, meson.get_compiler('c').find_library('m')],
    build_by_default: false
)

subdir('tests')
