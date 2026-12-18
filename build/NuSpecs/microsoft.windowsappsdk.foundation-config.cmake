# Copyright (c) Microsoft Corporation.
# Licensed under the MIT License.
include_guard(GLOBAL)
if(CMAKE_VERSION VERSION_LESS 3.31)
    message(FATAL_ERROR "Microsoft.WindowsAppSDK.Foundation requires CMake 3.31 or later.")
endif()
find_package(Microsoft.WindowsAppSDK.Base CONFIG REQUIRED)
find_package(Microsoft.WindowsAppSDK.InteractiveExperiences CONFIG REQUIRED)

block(SCOPE_FOR VARIABLES)
    wasdk_detect_platform()
    get_filename_component(_root "${CMAKE_CURRENT_LIST_DIR}/../.." ABSOLUTE)
    file(GLOB _metadata "${_root}/metadata/*.winmd")
    add_cppwinrt_projection(Microsoft.WindowsAppSDK.Foundation INPUTS ${_metadata} OPTIMIZE
        DEPS Microsoft.WindowsAppSDK.Base Microsoft.WindowsAppSDK.InteractiveExperiences)
    target_include_directories(Microsoft.WindowsAppSDK.Foundation INTERFACE "${_root}/include")
    target_link_libraries(Microsoft.WindowsAppSDK.Foundation INTERFACE Microsoft.WindowsAppSDK.Base
        "${_root}/lib/native/${PLATFORM_IDENTIFIER}/Microsoft.WindowsAppRuntime.Foundation.lib")
    target_link_options(Microsoft.WindowsAppSDK.Foundation INTERFACE "/DELAYLOAD:Microsoft.WindowsAppRuntime.Foundation.dll")
    add_library(Microsoft.WindowsAppSDK.Foundation_Framework INTERFACE)
    target_link_libraries(Microsoft.WindowsAppSDK.Foundation_Framework INTERFACE
        Microsoft.WindowsAppSDK.Base_Framework Microsoft.WindowsAppSDK.InteractiveExperiences_Framework)
    add_library(Microsoft.WindowsAppSDK.Foundation._Runtime SHARED IMPORTED GLOBAL)
    set_target_properties(Microsoft.WindowsAppSDK.Foundation._Runtime PROPERTIES
        IMPORTED_IMPLIB "${_root}/lib/native/${PLATFORM_IDENTIFIER}/Microsoft.WindowsAppRuntime.Foundation.lib"
        IMPORTED_LOCATION "${_root}/runtimes-framework/win-${PLATFORM_IDENTIFIER}/native/Microsoft.WindowsAppRuntime.Foundation.dll")
    add_library(Microsoft.WindowsAppSDK.Foundation_SelfContained INTERFACE)
    target_link_libraries(Microsoft.WindowsAppSDK.Foundation_SelfContained INTERFACE
        Microsoft.WindowsAppSDK.Base_SelfContained Microsoft.WindowsAppSDK.InteractiveExperiences_SelfContained
        Microsoft.WindowsAppSDK.Foundation._Runtime)
    file(GLOB _runtime "${_root}/runtimes-framework/win-${PLATFORM_IDENTIFIER}/native/*.dll"
        "${_root}/runtimes-framework/win-${PLATFORM_IDENTIFIER}/native/*.exe"
        "${_root}/runtimes-framework/win-${PLATFORM_IDENTIFIER}/native/*.pri")
    set_property(TARGET Microsoft.WindowsAppSDK.Foundation_SelfContained PROPERTY INTERFACE_WASDK_RUNTIME_FILES "${_runtime}")
    wasdk_transform_appxfragment(Microsoft.WindowsAppSDK.Foundation_SelfContained
        "${_root}/runtimes-framework/package.appxfragment"
        "${CMAKE_BINARY_DIR}/__manifests/Microsoft.WindowsAppSDK.Foundation.manifest")
    wasdk_link_component_variant(Foundation)
endblock()
