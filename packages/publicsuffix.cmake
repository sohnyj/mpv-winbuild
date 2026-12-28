# Source of the Public Suffix List from which libpsl generates built-in data.
ExternalProject_Add(publicsuffix
    DOWNLOAD_COMMAND ""
    UPDATE_COMMAND ""
    SOURCE_DIR ${SOURCE_DIR}
    CONFIGURE_COMMAND ""
    BUILD_COMMAND ""
    INSTALL_COMMAND ""
    LOG_DOWNLOAD 1
    LOG_MERGED_STDOUTERR 1 LOG_OUTPUT_ON_FAILURE 1
)

add_git_steps(publicsuffix
    REPOSITORY https://github.com/publicsuffix/list.git
    BRANCH main
    CLONE_FLAGS "--sparse --filter=tree:0"
    CLONE_POST_COMMAND "sparse-checkout set --no-cone
        /public_suffix_list.dat"
)

set(PUBLICSUFFIX_SOURCE_DIR ${SOURCE_DIR})
