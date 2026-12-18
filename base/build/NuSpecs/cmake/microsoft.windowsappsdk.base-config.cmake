# Copyright (c) Microsoft Corporation.
# Licensed under the MIT License.
include_guard(GLOBAL)
if(CMAKE_VERSION VERSION_LESS 3.31)
    message(FATAL_ERROR "Microsoft.WindowsAppSDK.Base requires CMake 3.31 or later.")
endif()
include("${CMAKE_CURRENT_LIST_DIR}/wasdk-helpers.cmake")
find_package(Microsoft.WindowsAppSDK.Runtime CONFIG QUIET)

block(SCOPE_FOR VARIABLES)
    wasdk_detect_platform()
    get_filename_component(_root "${CMAKE_CURRENT_LIST_DIR}/../.." ABSOLUTE)
    set(_WASDK_BASE_SUPPORT_RUNTIME "${_root}/runtimes-framework/win-${PLATFORM_IDENTIFIER}/native/Microsoft.Internal.FrameworkUdk.dll" CACHE INTERNAL "")
    file(GLOB _metadata "${_root}/metadata/*.winmd")
    add_cppwinrt_projection(Microsoft.WindowsAppSDK.Base INPUTS ${_metadata} OPTIMIZE)
    target_include_directories(Microsoft.WindowsAppSDK.Base INTERFACE "${_root}/include")
    target_compile_features(Microsoft.WindowsAppSDK.Base INTERFACE cxx_std_17)
    target_link_libraries(Microsoft.WindowsAppSDK.Base INTERFACE
        "${_root}/lib/native/${PLATFORM_IDENTIFIER}/Microsoft.WindowsAppRuntime.lib" delayimp.lib)
    target_link_options(Microsoft.WindowsAppSDK.Base INTERFACE "/DELAYLOAD:Microsoft.WindowsAppRuntime.dll")
    add_library(Microsoft.WindowsAppSDK.Base_Framework INTERFACE)
    add_library(Microsoft.WindowsAppSDK.Base_SelfContained INTERFACE)
    wasdk_link_component_variant(Base)

    add_library(Microsoft.WindowsAppSDK.Base._Bootstrap SHARED IMPORTED GLOBAL)
    set_target_properties(Microsoft.WindowsAppSDK.Base._Bootstrap PROPERTIES
        IMPORTED_IMPLIB "${_root}/lib/native/${PLATFORM_IDENTIFIER}/Microsoft.WindowsAppRuntime.Bootstrap.lib"
        IMPORTED_LOCATION "${_root}/runtimes/win-${PLATFORM_IDENTIFIER}/native/Microsoft.WindowsAppRuntime.Bootstrap.dll")
    add_library(Microsoft.WindowsAppSDK.Base._Runtime SHARED IMPORTED GLOBAL)
    set_target_properties(Microsoft.WindowsAppSDK.Base._Runtime PROPERTIES
        IMPORTED_IMPLIB "${_root}/lib/native/${PLATFORM_IDENTIFIER}/Microsoft.WindowsAppRuntime.lib"
        IMPORTED_LOCATION "${_root}/runtimes-framework/win-${PLATFORM_IDENTIFIER}/native/Microsoft.WindowsAppRuntime.dll")

    set(_unpackaged "$<STREQUAL:$<TARGET_PROPERTY:WindowsPackageType>,None>")
    set(_manual "$<BOOL:$<TARGET_PROPERTY:WindowsAppSDKBootstrapManualInitialize>>")
    set(_bootstrap "$<IF:$<STREQUAL:$<TARGET_PROPERTY:WindowsAppSdkBootstrapInitialize>,>,$<AND:${_unpackaged},$<NOT:${_manual}>>,$<BOOL:$<TARGET_PROPERTY:WindowsAppSdkBootstrapInitialize>>>")
    set(_bootstrap_binary "$<OR:${_bootstrap},${_manual}>")
    set(_deployment "$<IF:$<STREQUAL:$<TARGET_PROPERTY:WindowsAppSdkDeploymentManagerInitialize>,>,$<NOT:${_unpackaged}>,$<BOOL:$<TARGET_PROPERTY:WindowsAppSdkDeploymentManagerInitialize>>>")
    set(_regfree "$<IF:$<STREQUAL:$<TARGET_PROPERTY:WindowsAppSdkUndockedRegFreeWinRTInitialize>,>,1,$<BOOL:$<TARGET_PROPERTY:WindowsAppSdkUndockedRegFreeWinRTInitialize>>>")
    set(_compat "$<OR:$<BOOL:$<TARGET_PROPERTY:WindowsAppSdkCompatibilityInitialize>>,$<BOOL:$<TARGET_PROPERTY:WindowsAppSDKRuntimePatchLevel1>>,$<BOOL:$<TARGET_PROPERTY:WindowsAppSDKRuntimePatchLevel2>>,$<BOOL:$<TARGET_PROPERTY:WindowsAppSDKDisabledChanges>>>")
    foreach(_variant IN ITEMS Framework SelfContained)
        target_sources(Microsoft.WindowsAppSDK.Base_${_variant} INTERFACE
            "${_root}/include/WindowsAppRuntimeAutoInitializer.cpp"
            "$<${_compat}:${_root}/include/WindowsAppSDKCompatibilityAutoInitializer.cpp>")
        target_compile_definitions(Microsoft.WindowsAppSDK.Base_${_variant} INTERFACE
            "$<${_compat}:MICROSOFT_WINDOWSAPPSDK_AUTOINITIALIZE_COMPATIBILITY=1>")
    endforeach()
    target_sources(Microsoft.WindowsAppSDK.Base_Framework INTERFACE
        "$<${_bootstrap}:${_root}/include/MddBootstrapAutoInitializer.cpp>"
        "$<${_deployment}:${_root}/include/DeploymentManagerAutoInitializer.cpp>")
    target_compile_definitions(Microsoft.WindowsAppSDK.Base_Framework INTERFACE
        "$<${_bootstrap}:MICROSOFT_WINDOWSAPPSDK_AUTOINITIALIZE_BOOTSTRAP=1>"
        "$<${_deployment}:MICROSOFT_WINDOWSAPPSDK_AUTOINITIALIZE_DEPLOYMENTMANAGER=1>")
    target_link_libraries(Microsoft.WindowsAppSDK.Base_Framework INTERFACE
        "$<${_bootstrap_binary}:Microsoft.WindowsAppSDK.Base._Bootstrap>")
    set_property(TARGET Microsoft.WindowsAppSDK.Base_Framework PROPERTY INTERFACE_WASDK_RUNTIME_FILES
        "$<${_bootstrap_binary}:$<TARGET_FILE:Microsoft.WindowsAppSDK.Base._Bootstrap>>")

    target_sources(Microsoft.WindowsAppSDK.Base_SelfContained INTERFACE
        "$<${_regfree}:${_root}/include/UndockedRegFreeWinRT-AutoInitializer.cpp>")
    target_compile_definitions(Microsoft.WindowsAppSDK.Base_SelfContained INTERFACE
        "$<${_regfree}:MICROSOFT_WINDOWSAPPSDK_AUTOINITIALIZE_UNDOCKEDREGFREEWINRT=1>"
        "$<${_regfree}:MICROSOFT_WINDOWSAPPSDK_UNDOCKEDREGFREEWINRT_AUTO_INITIALIZE=1>"
        "$<${_regfree}:MICROSOFT_WINDOWSAPPSDK_UNDOCKEDREGFREEWINRT_AUTO_INITIALIZE_LOADLIBRARY=1>")
    target_link_libraries(Microsoft.WindowsAppSDK.Base_SelfContained INTERFACE Microsoft.WindowsAppSDK.Base._Runtime)
    set_property(TARGET Microsoft.WindowsAppSDK.Base_SelfContained PROPERTY INTERFACE_WASDK_RUNTIME_FILES
        "$<TARGET_FILE:Microsoft.WindowsAppSDK.Base._Runtime>;${_root}/runtimes-framework/win-${PLATFORM_IDENTIFIER}/native/Microsoft.Internal.FrameworkUdk.dll")
    wasdk_transform_appxfragment(Microsoft.WindowsAppSDK.Base_SelfContained
        "${_root}/runtimes-framework/package.appxfragment"
        "${CMAKE_BINARY_DIR}/__manifests/Microsoft.WindowsAppSDK.Base.manifest")
    file(READ "${_root}/include/WindowsAppSDK-VersionInfo.json" _version)
    string(JSON _pfn GET "${_version}" Runtime Packages Framework PackageFamilyName)
    string(REGEX REPLACE "_[^_]+$" "" _name "${_pfn}")
    string(JSON _minimum GET "${_version}" Runtime Version DotQuadNumber)
    string(JSON _publisher GET "${_version}" Runtime Identity Publisher)
    set(WINDOWSAPPSDK_FRAMEWORK_PACKAGE_NAME "${_name}" CACHE INTERNAL "")
    set(WINDOWSAPPSDK_FRAMEWORK_MIN_VERSION "${_minimum}" CACHE INTERNAL "")
    set(WINDOWSAPPSDK_FRAMEWORK_PUBLISHER "${_publisher}" CACHE INTERNAL "")
endblock()
cmake_language(DEFER DIRECTORY "${CMAKE_SOURCE_DIR}" CALL _wasdk_configure_consumers "${CMAKE_SOURCE_DIR}")
