# The indicator's own schema, plus a stand-in for the settings daemon's
configure_file(input: meson.project_source_root() / 'data' / 'power.gschema.xml', output: 'power.gschema.xml', copy: true)
configure_file(input: 'fixtures' / 'daemon.gschema.xml', output: 'daemon.gschema.xml', copy: true)

test_schemas = custom_target(
    'test-schemas',
    output: 'gschemas.compiled',
    command: [find_program('glib-compile-schemas'), '--strict', '--targetdir=@OUTDIR@', meson.current_build_dir()],
    build_by_default: true
)

test(
    'indicator',
    test_program,
    env: [
        'GSETTINGS_BACKEND=memory',
        'GSETTINGS_SCHEMA_DIR=' + meson.current_build_dir(),
    ],
    depends: test_schemas,
    protocol: 'tap',
    timeout: 60
)
