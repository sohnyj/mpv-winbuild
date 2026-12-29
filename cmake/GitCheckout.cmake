# cmake -D ACTION=<patch|record|reset|update> -D GIT_EXECUTABLE=<git>
#       -D NAME=<name> -D SOURCE_DIR=<directory> -D BINARY_DIR=<directory>
#       -D STAMP_DIR=<directory> [-D TARGET_COMMIT=<commit>]
#       -P GitCheckout.cmake
#
# Keeps the git checkout of external project NAME at its target commit, which is
# TARGET_COMMIT, or the tip of its upstream branch when TARGET_COMMIT is empty.
#   patch   discard changes to the checkout and apply patches of
#           <STAMP_DIR>/<NAME>-gitpatches.cmake with its patch flags
#   record  write the checked-out commit to <STAMP_DIR>/<NAME>-commit.txt
#   reset   discard changes to the checkout, check out the target commit,
#           empty the build directory and record the commit when it differs from
#           the recorded one, bring submodules to
#           <STAMP_DIR>/<NAME>-gitsubmodules.cmake, and apply patches
#   update  fetch unless the checkout has TARGET_COMMIT, then reset, also
#           emptying the build directory of an unfinished build
# Does nothing without a checkout, which the clone step makes.

if(NOT DEFINED TARGET_COMMIT)
    set(TARGET_COMMIT "")
endif()

if(NOT EXISTS "${SOURCE_DIR}/.git")
    return()
endif()

set(commit_file "${STAMP_DIR}/${NAME}-commit.txt")

# git_output(<variable> <git argument>...): trimmed output of git in the
# checkout. A failing git stops the script.
function(git_output variable)
    execute_process(
        COMMAND "${GIT_EXECUTABLE}" ${ARGN}
        WORKING_DIRECTORY "${SOURCE_DIR}"
        OUTPUT_VARIABLE output
        OUTPUT_STRIP_TRAILING_WHITESPACE
        COMMAND_ERROR_IS_FATAL ANY
    )
    set(${variable} "${output}" PARENT_SCOPE)
endfunction()

# git_find_commit(<variable> <revision>): the commit that the revision names in
# the checkout, or an empty string when it names none.
function(git_find_commit variable revision)
    execute_process(
        COMMAND "${GIT_EXECUTABLE}" rev-parse --verify --quiet "${revision}^{commit}"
        WORKING_DIRECTORY "${SOURCE_DIR}"
        OUTPUT_VARIABLE commit
        OUTPUT_STRIP_TRAILING_WHITESPACE
        ERROR_QUIET
        RESULT_VARIABLE result
    )
    if(NOT result EQUAL 0)
        set(commit "")
    endif()
    set(${variable} "${commit}" PARENT_SCOPE)
endfunction()

# empty_build_directory(): deletes what an unfinished build left.
function(empty_build_directory)
    cmake_path(IS_PREFIX SOURCE_DIR "${BINARY_DIR}" build_in_checkout)
    if(build_in_checkout)
        execute_process(
            COMMAND "${GIT_EXECUTABLE}" clean -d --force --quiet -x
            WORKING_DIRECTORY "${SOURCE_DIR}"
            COMMAND_ERROR_IS_FATAL ANY
        )
    else()
        file(REMOVE_RECURSE "${BINARY_DIR}")
        file(MAKE_DIRECTORY "${BINARY_DIR}")
    endif()
endfunction()

# apply_patches(): applies patches with patch flags, in order, to the checkout,
# which has no changes. They are also applied to the index, so resetting the
# checkout deletes the files they add.
function(apply_patches)
    include("${STAMP_DIR}/${NAME}-gitpatches.cmake")
    foreach(patch IN LISTS patches)
        execute_process(
            COMMAND "${GIT_EXECUTABLE}" apply --index ${patch_flags} "${patch}"
            WORKING_DIRECTORY "${SOURCE_DIR}"
            COMMAND_ERROR_IS_FATAL ANY
        )
    endforeach()
endfunction()

if(ACTION STREQUAL "patch")
    execute_process(
        COMMAND "${GIT_EXECUTABLE}" reset --hard --quiet
        WORKING_DIRECTORY "${SOURCE_DIR}"
        COMMAND_ERROR_IS_FATAL ANY
    )
    apply_patches()
    return()
endif()

if(ACTION STREQUAL "record")
    git_output(commit rev-parse HEAD)
    file(CONFIGURE OUTPUT "${commit_file}" CONTENT "${commit}\n" @ONLY)
    return()
endif()

if(ACTION STREQUAL "update")
    # In a partial clone, git would otherwise download a missing commit.
    execute_process(
        COMMAND "${GIT_EXECUTABLE}" --no-lazy-fetch rev-parse --verify --quiet "${TARGET_COMMIT}^{commit}"
        WORKING_DIRECTORY "${SOURCE_DIR}"
        OUTPUT_QUIET
        ERROR_QUIET
        RESULT_VARIABLE lookup_result
    )
    if(TARGET_COMMIT STREQUAL "" OR NOT lookup_result EQUAL 0)
        foreach(attempt RANGE 1 3)
            execute_process(
                COMMAND "${GIT_EXECUTABLE}" fetch --no-recurse-submodules
                WORKING_DIRECTORY "${SOURCE_DIR}"
                RESULT_VARIABLE result
            )
            if(result EQUAL 0)
                break()
            endif()
        endforeach()
        if(NOT result EQUAL 0)
            message(FATAL_ERROR "Failed to fetch repository for '${NAME}'")
        endif()
    endif()
elseif(NOT ACTION STREQUAL "reset")
    message(FATAL_ERROR "Unknown ACTION: ${ACTION}")
endif()

if(TARGET_COMMIT STREQUAL "")
    git_output(commit rev-parse --verify "@{upstream}")
else()
    git_find_commit(commit "${TARGET_COMMIT}")
    if(commit STREQUAL "")
        message(FATAL_ERROR "Commit not found for '${NAME}': ${TARGET_COMMIT}")
    endif()
endif()

# Steps from apply-patches on depend on the commit file, so writing it runs them
# again.
set(rebuild_reason "")
if(EXISTS "${commit_file}")
    file(STRINGS "${commit_file}" recorded_commit LIMIT_COUNT 1)
    if(NOT recorded_commit STREQUAL commit)
        set(rebuild_reason "commit changed ${recorded_commit} -> ${commit}")
    elseif(ACTION STREQUAL "update")
        # clean-after-install empties the build directory of a finished build.
        file(GLOB build_files "${BINARY_DIR}/*")
        if(build_files AND NOT BINARY_DIR STREQUAL SOURCE_DIR)
            set(rebuild_reason "last build did not finish")
        endif()
    endif()
endif()

execute_process(
    COMMAND "${GIT_EXECUTABLE}" reset --hard --quiet "${commit}"
    WORKING_DIRECTORY "${SOURCE_DIR}"
    COMMAND_ERROR_IS_FATAL ANY
)
if(NOT rebuild_reason STREQUAL "")
    message(STATUS "Emptying build directory for '${NAME}': ${rebuild_reason}")
    empty_build_directory()
    file(WRITE "${commit_file}" "${commit}\n")
endif()
include("${CMAKE_CURRENT_LIST_DIR}/GitSubmodules.cmake")
include("${STAMP_DIR}/${NAME}-gitsubmodules.cmake")
git_update_submodules("${GIT_EXECUTABLE}" "${SOURCE_DIR}" ${init_submodules} ${submodules})
apply_patches()
