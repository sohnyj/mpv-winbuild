# Only the library is built, and only the devel tag (library, header, .pc) is
# installed, as the psl tool is added unconditionally.
ExternalProject_Add(libpsl
    DEPENDS
        publicsuffix
    DOWNLOAD_COMMAND ""
    UPDATE_COMMAND ""
    SOURCE_DIR ${SOURCE_DIR}
    CONFIGURE_COMMAND ${MESON_EXECUTABLE} setup --reconfigure <BINARY_DIR> <SOURCE_DIR>
        --buildtype=release
        --cross-file=${MESON_CROSS_FILE}
        --native-file=${MESON_NATIVE_FILE}
        --default-library=static
        --prefix=${SYSROOT_DIR}
        --wrap-mode=nofallback
        -Db_lto=true
        -Db_lto_mode=${LTO_MODE}
        -Db_ndebug=true
        -Dpsl_file=${PUBLICSUFFIX_SOURCE_DIR}/public_suffix_list.dat
        -Druntime=no
        -Dtests=false
    BUILD_COMMAND ${MESON_EXECUTABLE} compile -C <BINARY_DIR> psl:static_library
    INSTALL_COMMAND ${MESON_EXECUTABLE} install -C <BINARY_DIR> --no-rebuild --tags devel
    LOG_DOWNLOAD 1 LOG_CONFIGURE 1 LOG_BUILD 1 LOG_INSTALL 1
    LOG_MERGED_STDOUTERR 1 LOG_OUTPUT_ON_FAILURE 1
)

add_git_steps(libpsl
    REPOSITORY https://github.com/rockdaboot/libpsl.git
    BRANCH master
    CLONE_FLAGS "--sparse --filter=tree:0"
    CLONE_POST_COMMAND "sparse-checkout set --no-cone
        /*
        !/fuzz/
        !/tests/"
    SUBMODULES ""
)
