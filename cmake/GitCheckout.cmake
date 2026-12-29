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
#           delete the build directory and stamps when the source was patched
#           without a recorded commit or at another commit, bring submodules to
#           <STAMP_DIR>/<NAME>-gitsubmodules.cmake, and apply patches
#   update  fetch unless the checkout has TARGET_COMMIT, then reset, also
#           deleting the build directory and stamps of an unfinished build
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

# delete_build_directory(): deletes what an unfinished build left.
function(delete_build_directory)
    cmake_path(IS_PREFIX SOURCE_DIR "${BINARY_DIR}" build_in_checkout)
    if(build_in_checkout)
        execute_process(
            COMMAND "${GIT_EXECUTABLE}" clean -d --force --quiet -x
            WORKING_DIRECTORY "${SOURCE_DIR}"
            COMMAND_ERROR_IS_FATAL ANY
        )
    else()
        file(REMOVE_RECURSE "${BINARY_DIR}")
    endif()
endfunction()

# delete_stamps(): deletes stamps of the external project, so that all its
# steps run again. Stamps are the empty files of STAMP_DIR, since
# ExternalProject creates them by touching. An empty log there is deleted with
# them.
function(delete_stamps)
    file(GLOB files LIST_DIRECTORIES false "${STAMP_DIR}/*")
    foreach(file IN LISTS files)
        file(SIZE "${file}" size)
        if(size EQUAL 0)
            file(REMOVE "${file}")
        endif()
    endforeach()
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
    file(WRITE "${commit_file}" "${commit}\n")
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
    git_find_commit(commit "@{upstream}")
    if(commit STREQUAL "")
        git_output(commit rev-parse HEAD)
    endif()
else()
    git_find_commit(commit "${TARGET_COMMIT}")
    if(commit STREQUAL "")
        message(FATAL_ERROR "Commit not found for '${NAME}': ${TARGET_COMMIT}")
    endif()
endif()

# Steps after patch ran on the recorded commit as downloaded. They are invalid
# when no commit is recorded or the target commit differs, and deletion_reason
# names the case. A download that runs again, as the clone step makes it do when
# the repository, branch, source directory or submodules change, reruns them
# through their dependencies.
set(patch_stamp "${STAMP_DIR}/${NAME}-patch")
set(deletion_reason "")
if(EXISTS "${patch_stamp}")
    set(recorded_commit "")
    if(EXISTS "${commit_file}")
        file(STRINGS "${commit_file}" recorded_commit LIMIT_COUNT 1)
    endif()
    if(recorded_commit STREQUAL "")
        set(deletion_reason "no recorded commit")
    elseif(NOT recorded_commit STREQUAL commit)
        set(deletion_reason "commit changed ${recorded_commit} -> ${commit}")
    elseif(ACTION STREQUAL "update")
        # clean-after-install empties the build directory of a finished build.
        file(GLOB build_files "${BINARY_DIR}/*")
        if(build_files AND NOT BINARY_DIR STREQUAL SOURCE_DIR)
            set(deletion_reason "last build did not finish")
        endif()
    endif()
endif()

execute_process(
    COMMAND "${GIT_EXECUTABLE}" reset --hard --quiet "${commit}"
    WORKING_DIRECTORY "${SOURCE_DIR}"
    COMMAND_ERROR_IS_FATAL ANY
)
if(NOT deletion_reason STREQUAL "")
    message(STATUS "Deleting build directory and stamps for '${NAME}': ${deletion_reason}")
    delete_build_directory()
    delete_stamps()
endif()
file(WRITE "${commit_file}" "${commit}\n")
include("${CMAKE_CURRENT_LIST_DIR}/GitSubmodules.cmake")
include("${STAMP_DIR}/${NAME}-gitsubmodules.cmake")
git_update_submodules("${GIT_EXECUTABLE}" "${SOURCE_DIR}" ${init_submodules} ${submodules})
apply_patches()
