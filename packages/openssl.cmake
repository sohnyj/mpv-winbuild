# Submodules are not checked out, as they are only for tests, fuzzing and
# external providers.
ExternalProject_Add(openssl
    DEPENDS
        brotli
        zlib-ng
        zstd
    DOWNLOAD_COMMAND ""
    UPDATE_COMMAND ""
    SOURCE_DIR ${SOURCE_DIR}
    CONFIGURE_COMMAND ${EXEC} <SOURCE_DIR>/Configure
        --cross-compile-prefix=${TARGET_TRIPLE}-
        --prefix=${SYSROOT_DIR}
        --libdir=lib
        -flto=thin
        CC=clang
        mingw64
        enable-brotli
        enable-ec_nistp_64_gcc_128
        enable-zlib
        enable-zstd
        no-apps
        no-aria
        no-ascon128
        no-async
        no-autoload-config
        no-bf
        no-blake2
        no-camellia
        no-cast
        no-cmac
        no-cmp
        no-cms
        no-ct
        no-des
        no-dh
        no-docs
        no-dsa
        no-dso
        no-ec2m
        no-filenames
        no-gost
        no-hmac-drbg-kdf
        no-http
        no-idea
        no-ikev2kdf
        no-integrity-only-ciphers
        no-kbkdf
        no-krb5kdf
        no-legacy
        no-md4
        no-multiblock
        no-nextprotoneg
        no-ocb
        no-psk
        no-quic
        no-rc2
        no-rc4
        no-rfc3779
        no-rmd160
        no-scrypt
        no-seed
        no-shared
        no-siphash
        no-slh-dsa
        no-sm3
        no-sm4
        no-snmpkdf
        no-srp
        no-srtpkdf
        no-sshkdf
        no-sskdf
        no-ssl-trace
        no-thread-pool
        no-tls1-method
        no-tls1_1-method
        no-ts
        no-turboshake
        no-ui-console
        no-whirlpool
        no-x942kdf
        no-x963kdf
    BUILD_COMMAND ${MAKE} build_sw
    INSTALL_COMMAND ${MAKE} install_sw
    LOG_DOWNLOAD 1 LOG_CONFIGURE 1 LOG_BUILD 1 LOG_INSTALL 1
    LOG_MERGED_STDOUTERR 1 LOG_OUTPUT_ON_FAILURE 1
)

add_git_steps(openssl
    REPOSITORY https://github.com/openssl/openssl.git
    BRANCH master
    CLONE_FLAGS "--sparse --filter=tree:0"
    CLONE_POST_COMMAND "sparse-checkout set --no-cone
        /*
        !/VMS/
        !/demos/
        !/dev/
        !/os-dep/
        !/test/"
    SUBMODULES ""
)
