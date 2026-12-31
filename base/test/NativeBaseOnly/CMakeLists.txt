# Copyright (c) Microsoft Corporation.
# Licensed under the MIT License.
cmake_minimum_required(VERSION 3.31)
project(NativeBaseOnly LANGUAGES CXX)
option(BASE_TEST_SELF_CONTAINED "Use app-local Windows App SDK runtime support" ON)
find_package(Microsoft.WindowsAppSDK.Base CONFIG REQUIRED)
add_executable(NativeBaseOnly main.cpp)
target_compile_features(NativeBaseOnly PRIVATE cxx_std_20)
set_target_properties(NativeBaseOnly PROPERTIES
    WindowsPackageType None
    WindowsAppSDKSelfContained "${BASE_TEST_SELF_CONTAINED}"
    WindowsAppSdkCompatibilityInitialize TRUE)
target_link_libraries(NativeBaseOnly PRIVATE Microsoft.WindowsAppSDK.Base)
