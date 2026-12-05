cmake_minimum_required(VERSION 3.22)
project(AthlonSmrpClient)

if(NOT EXISTS "${SMRP_CPP_ROOT}/CMakeLists.txt")
    message(FATAL_ERROR "SMRP native client source was not found")
endif()

# Keep the SMRP checkout intact while correcting its Windows-cased includes for Linux builds.
set(staged_source "${CMAKE_CURRENT_BINARY_DIR}/smrp-source")
file(COPY "${SMRP_CPP_ROOT}/" DESTINATION "${staged_source}")
file(GLOB_RECURSE client_inputs CONFIGURE_DEPENDS "${SMRP_CPP_ROOT}/*")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS ${client_inputs})

function(use_case_correct_include relative_path previous_include actual_include)
    set(file_path "${staged_source}/${relative_path}")
    file(READ "${file_path}" source)
    string(REPLACE "${previous_include}" "${actual_include}" updated_source "${source}")
    if(NOT source STREQUAL updated_source)
        file(WRITE "${file_path}" "${updated_source}")
    endif()
endfunction()

use_case_correct_include("samp/game/rgba.cpp" "\"RGBA.h\"" "\"rgba.h\"")
use_case_correct_include("samp/gui/gui.h" "\"samp_widgets/playerTabList.h\"" "\"samp_widgets/playertablist.h\"")
use_case_correct_include("samp/voice_new/Network.h" "\"../vendor/RakNet/" "\"../vendor/raknet/")

add_subdirectory("${staged_source}" "${CMAKE_CURRENT_BINARY_DIR}/smrp-client")
