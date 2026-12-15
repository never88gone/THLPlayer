# The Flutter tooling requires that developers have a version of Visual Studio
# installed that includes CMake 3.14 or later. You should not increase this
# version, as doing so will cause the plugin to fail to compile for some
# customers of the plugin.
cmake_minimum_required(VERSION 3.14)

# Project-level configuration.
set(PROJECT_NAME "thlplayer_flutter")
project(${PROJECT_NAME} LANGUAGES CXX)

# Explicitly opt in to modern CMake behaviors to avoid warnings with recent
# versions of CMake.
cmake_policy(VERSION 3.14...3.25)

# This value is used when generating builds using this plugin, so it must
# not be changed.
set(PLUGIN_NAME "thlplayer_flutter_plugin")

# Any new source files that you add to the plugin should be added here.
list(APPEND PLUGIN_SOURCES
  "thlplayer_plugin.cpp"
  "thlplayer_plugin.h"
  "thl_player_session.cpp"
  "thl_player_session.h"
)

# Define the plugin library target. Its name must not be changed.
add_library(${PLUGIN_NAME} SHARED
  "include/thlplayer_flutter/thlplayer_plugin_c_api.h"
  "thlplayer_plugin_c_api.cpp"
  ${PLUGIN_SOURCES}
)

# Apply standard Flutter Windows build settings.
apply_standard_settings(${PLUGIN_NAME})

# Symbols are hidden by default to reduce the chance of accidental conflicts
# between plugins.
set_target_properties(${PLUGIN_NAME} PROPERTIES
  CXX_VISIBILITY_PRESET hidden)
target_compile_definitions(${PLUGIN_NAME} PRIVATE
  FLUTTER_PLUGIN_IMPL
  NOMINMAX
  WIN32_LEAN_AND_MEAN
)

# Source include directories and library dependencies.
target_include_directories(${PLUGIN_NAME} INTERFACE
  "${CMAKE_CURRENT_SOURCE_DIR}/include")
target_link_libraries(${PLUGIN_NAME} PRIVATE
  flutter
  flutter_wrapper_plugin
  mf
  mfplat
  mfuuid
  d3d11
  dxgi
  ole32
  oleaut32
  shlwapi
  windowscodecs
  strmiids
  propsys
)

# List of absolute paths to libraries that should be bundled with the plugin.
set(thlplayer_flutter_bundled_libraries
  ""
  PARENT_SCOPE
)
